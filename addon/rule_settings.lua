local I,V,F=require('ImGui'),require('skin'),require('forms')
local E,P,C=require('engine'),require('profile'),require('chat')

local raises={fixed='Fixed amount',percent='Percentage',tiered='Tiered',match='Allow matching'}
local places={any='Anywhere',raid='Raid member',zone='In zone',range='Within range'}
local revisions={higher='Higher only',first='First only',latest='Latest offer'}
local ties={review='Officer review',earliest='Earliest bid',attendance='Attendance'}
local routeFields={'min','step','multiple','raise','place','distance','high','threshold'}

local function pricing(t)
    F.grid(3,function(i,w)
        if i==1 then F.number(t,'min','Minimum / cost',w)
        elseif i==2 then F.choose(t,'raise','Raise type',{'fixed','percent','tiered','match'},raises,w)
        else F.number(t,'step',t.raise=='percent' and 'Increase (%)' or 'Raise / price step',w) end
    end,145)
    if t.raise=='tiered' then
        F.grid(2,function(i,w)
            if i==1 then F.number(t,'threshold','Higher tier starts at',w)
            else F.number(t,'high','Higher tier raise',w) end
        end)
    end
    F.grid(t.place=='range' and 3 or 2,function(i,w)
        if i==1 then F.number(t,'multiple','Bid multiples',w)
        elseif i==2 then F.choose(t,'place','Location',{'any','raid','zone','range'},places,w)
        else F.number(t,'distance','Max distance',w) end
    end,145)
end

local function bidding(ui,r)
    F.section('Auction format')
    F.grid(2,function(i,w)
        if i==1 then F.method(r,'Method',ui.methods,w)
        else
            F.choose(r,'output','Announcement channel',ui.channels(ui.s,true),nil,w)
        end
    end)
    F.hint(ui.hints[r.method])
    F.review(r)
    if r.dual and V.button('Set up officers') then ui:settings('Officers','Sync') end
    if r.method=='percent' then F.number(r,'percent','Spend (%)') end
    if E.kind(r.method)=='roll' or r.method=='dkproll' then F.number(r,'rollMax','Roll ceiling') end
    if r.method=='hardreserve' then F.field(r,'recipient','Reserved character') end
    F.section('Amounts and location')
    pricing(r)
    F.section('Bid handling')
    F.grid(2,function(i,w)
        if i==1 then F.choose(r,'edits','Revisions',{'higher','first','latest'},revisions,w)
        else F.choose(r,'tie','Tie resolution',{'review','earliest','attendance'},ties,w) end
    end)
    if V.button('Load simple defaults') then
        ui.s.draft=E.simpleRules()
        ui.s.message='Open DKP in raid chat. Save rules to use these defaults.'
    end
end

local function triggers(ui,r)
    F.section('Chat commands','Use 1 to 16 letters or digits, starting with a letter. The ! is optional. Case does not matter.')
    F.grid(2,function(i,w)
        if i==1 then F.field(r,'bidWord','Bid word',w)
        else F.field(r,'passWord','Pass word',w) end
    end)
    local bid,pass,why=C.words(r)
    if bid then
        F.section('Example for lot 1')
        V.total('Main Trio bid','!'..bid..' 1 50 MT')
        if E.maEnabled(r) then V.total('Main Alt bid','!'..bid..' 1 50 MA') end
        if r.canPass then V.total('Withdraw','!'..pass..' 1')
        else F.hint('Passing is off. You can enable it in Passing.') end
    else V.text(why,V.gold) end
    if V.button('Restore bid and pass') then r.bidWord,r.passWord='bid','pass' end
    F.hint('Save rules before sharing your trigger words through Officer sync.')
end

local function channels(ui,r)
    local s=ui.s
    local list=ui.channels(s)
    local restricted=E.kind(r.method)=='private' or r.dual
    F.section('Accept bids from')
    local available
    if restricted then
        F.hint('This method uses tells only.')
        available={}
        for _,name in ipairs(list) do available[name]=true end
    else
        available=F.sources(r.channels,list)
    end
    F.choose(r,'output','Announce results and timers in',ui.channels(s,true))
    if not available[r.output] then V.text('Choose an available announcement channel.',V.gold) end
    if V.button('Map a named channel') then ui.officer=false;ui:settings('Officers','Channels') end

    F.section('Channel overrides','Replace global pricing or location rules for a single source.')
    for _,name in ipairs(P.keys(r.routes)) do
        if not available[name] then list[#list+1]=name end
    end
    if not available[ui.route] and not r.routes[ui.route] then ui.route='tell' end
    F.choose(ui,'route','Source',list)
    local channel=ui.route
    local route=r.routes[channel]
    if route then
        -- Older profiles may override only some values. Show inherited terms
        -- without turning them into explicit overrides on a read.
        local edit=setmetatable({}, {__index=function(_,k) return route[k] or r[k] end})
        I.PushID(channel)
        pricing(edit)
        for key,value in pairs(edit) do route[key]=value end
        if V.button('Use global rules') then r.routes[channel]=nil end
        I.PopID()
    elseif V.button('Add channel override') then
        local t={}
        for _,key in ipairs(routeFields) do t[key]=r[key] end
        r.routes[channel]=t
    end
    if not r.channels[channel] then F.hint('Overrides take effect only when this source is enabled.') end
end

local function timers(ui,r)
    local s=ui.s
    F.section('Closing time')
    local wide=I.GetContentRegionAvail()>=315
    if V.button('Fixed deadline',not ui.rolling and 'selected' or nil,145) then
        if r.quiet>0 then ui.lastQuiet=r.quiet end
        ui.rolling,r.quiet=false,0
    end
    if wide then I.SameLine() end
    if V.button('Rolling deadline',ui.rolling and 'selected' or nil,155) and r.quiet==0 then
        ui.rolling,r.quiet=true,ui.lastQuiet or 15
    end
    F.grid(ui.rolling and 3 or 2,function(i,w)
        if i==1 then F.number(r,'duration','Opening time (s)',w)
        elseif i==2 and ui.rolling then F.number(r,'quiet','Quiet period (s)',w)
        else F.number(r,'hard','Hard stop (0 = none)',w) end
    end,148)
    if ui.rolling and r.quiet==0 then
        V.text('Enter a quiet period above zero or choose Fixed deadline.',V.gold)
    elseif r.quiet==0 then
        F.hint('Bids leave the deadline fixed. The hard stop limits manual extensions.')
    else
        F.hint('Keep bidding open for at least '..r.duration..'s, then close after '..r.quiet..'s without a valid bid. Passes do not extend it.')
    end
    if r.hard>0 and r.hard<r.duration then V.text('The hard stop must cover the opening time.',V.gold) end
    F.section('Countdown announcements')
    F.check(r,'announce','Generate automatic timer calls')
    if r.announce then
        F.grid(2,function(i,w)
            if i==1 then
                if F.field(ui,'warnings','Seconds left (comma separated)',w) then
                    local values={}
                    for v in ui.warnings:gmatch('[^,%s]+') do values[#values+1]=tonumber(v) or -1 end
                    r.warnings=values
                end
            else F.choose(r,'output','Announcement channel',ui.channels(s,true),nil,w) end
        end,226)
        F.check(r,'repeatWarnings','Repeat warnings after extensions')
        F.grid(2,function(i)
            if i==1 then F.check(r,'announceExtension','Call extra time')
            else F.check(r,'announceClose','Call close') end
        end,154)
    else F.choose(r,'output','Announcement channel',ui.channels(s,true)) end
    F.section('This character only')
    if F.check(s.p,'announce','Send automatic chat messages') then s.dirty=true end
    F.hint(s.p.announce and 'Sending is on for openings, awards and enabled timer calls. This switch takes effect immediately.'
        or 'Sending is off for openings, awards and timer calls. You can still announce manually.')
    if F.check(s.p,'recordLate','Record late bids and rolls') then s.dirty=true end
    F.hint('For 30 seconds after close, keep late entries in lot History during review. They cannot win or change the price.')
    if F.number(ui,'extension','Manual extension button (seconds)') then
        if ui.extension>=1 and ui.extension<=86400 then s.p.extension=ui.extension; s.dirty=true end
    end
    if ui.extension~=s.p.extension then V.text('Use 1 to 86400 seconds. The previous value is still active.',V.gold) end
end

local function eligibility(ui,r)
    local s=ui.s
    F.section('Bid designations','Main and Main Trio (MT) share priority. Officers verify MT, MA, Alt and bids for another character at close.')
    F.designations(r)
    if E.maEnabled(r) then
        F.hint('Each priority tier has its own minimum raise. A pass or exclusion moves the next eligible bid up.')
    end
    F.section('Raid limits')
    F.grid(2,function(i,w)
        if i==1 then F.number(r,'attendance','Minimum attendance (%)',w)
        else F.number(r,'winLimit','Wins per night (0 = unlimited)',w) end
    end,200)
    if I.CollapsingHeader('Optional player settings') then
        F.hint('Local settings for attendance, priority, EPGP and rolls are saved separately.')
        local t=ui.stats
        F.field(t,'name','Character')
        local fields={{'attendance','Attendance (%)'},{'ep','Effort points'},{'gp','Gear points'},
            {'priority','Priority (1 = first)'},{'bonus','Roll bonus'}}
        F.grid(6,function(i,w)
            if i==6 then F.check(t,'reserve','Soft reserve')
            else F.number(t,fields[i][1],fields[i][2],w) end
        end)
        if V.button('Save character settings') then
            local ok,why=E.metadata(s.db,t.name,t)
            s:result(ok,why,'Updated character settings.')
        end
        for _,k in ipairs(P.keys(s.db.players)) do
            local v=s.db.players[k]
            if V.button('Edit '..v.name) then ui.stats=P.clone(v) end
        end
    end
end

local function passing(ui,r)
    F.section('Withdrawals','A pass removes the active offer on this lot only.')
    F.check(r,'canPass','Allow a pass after bidding')
    if not r.canPass then F.hint('Players cannot withdraw an offer.'); return end
    F.check(r,'leaderPass','Allow the leader to withdraw')
    F.check(r,'rejoin','Allow a new bid after passing')
    F.section('Final seconds')
    F.number(r,'cutoff','Lock withdrawals with this many seconds left (0 = off)')
    local _,pass=C.words(r)
    if pass then V.total('Withdraw on lot 1','!'..pass..' 1') end
end

local function profiles(ui)
    local s=ui.s
    local keys=P.keys(s.profiles)
    F.section('Create a preset','Store the last saved rules. Save pending edits first to include them.')
    F.field(ui,'label','Profile name')
    if V.button('Store saved rules') then
        if ui.label:match('%S') and #ui.label<=32 and (#keys<24 or s.profiles[ui.label]) then
            s.profiles[ui.label]=P.clone(s.db.rules); s.dirty=true; s.message='Profile saved.'
        else s.message='Use a short name. Limit 24 profiles.' end
    end
    F.section('Saved presets   /   '..#keys..' of 24')
    if #keys==0 then F.hint('Save a preset to reuse a set of rules on another raid night.') end
    for _,name in ipairs(keys) do
        local r=s.profiles[name]
        I.PushID(name)
        V.text(name,V.ink,17)
        F.hint(ui.methods[r.method]..'   /   '..r.duration..'s   /   '..r.output)
        if V.button('Load') then
            local draft,why=E.validate(r)
            if draft then s.draft=draft end
            s.message=why or 'Loaded as a draft. Review and save to use it.'
        end
        if ui:confirm('remove'..name,'Delete',true) then s.profiles[name]=nil; s.dirty=true end
        I.PopID()
    end
end

local sections={Bidding=bidding,Channels=channels,Timers=timers,Triggers=triggers,
    Eligibility=eligibility,Passing=passing,Profiles=profiles}
return function(ui,id) sections[id](ui,ui.s.draft) end
