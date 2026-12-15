local I,V,F=require('ImGui'),require('skin'),require('forms')
local P,C=require('profile'),require('chat')

-- Removing an officer channel invalidates pending comparisons even if its
-- local slot is kept for ordinary chat. Never redirect messages in flight.
local function clearChannel(s,name,forget)
    if #s.queue>0 then
        s.message='Wait for queued messages or clear the outgoing queue in Activity.'
        return
    end
    if forget then s.p.slots[name]=nil end
    if s.p.officerChannel==name then
        s.p.officerChannel=''
        s:clearSync()
    end
    s.dirty=true
    s.message=forget and 'Channel mapping removed.' or 'Officer channel cleared.'
end

local function channelRow(s,name,slot,manual)
    local selected=name==s.p.officerChannel
    local label=slot and ('/'..slot..'   '..name..(selected and '   (officers)' or ''))
        or (name..'   (offline)')
    local canForget=manual and slot~=nil
    local space=canForget and 225 or 150
    I.PushID(name)
    V.text(label,not slot and V.gold or selected and V.green or V.ink)
    if I.GetContentRegionAvail()>=I.CalcTextSize(label)+space+15 then
        I.SameLine()
        V.alignRight(space)
    end
    if selected then
        if V.button('Clear officer channel','quiet',150) then clearChannel(s,name,false) end
    elseif V.button('Use for officers',nil,150) then
        s:channel(name,slot,true)
    end
    if canForget then
        I.SameLine()
        if V.button('Forget','quiet',66) then clearChannel(s,name,true) end
    end
    I.PopID()
end

local function channels(ui)
    local s,p=ui.s,ui.s.p
    local slots,status=s:slots()
    if status=='manual' then
        F.section('Manual mapping','Check the local slot after joining or leaving a channel.')
        F.grid(2,function(col,w)
            if col==1 then F.field(ui,'room','Channel name',w)
            else F.number(ui,'slot','Local slot (1-10)',w) end
        end)
        F.check(ui,'officer','Use for officer communication')
        if I.GetContentRegionAvail()>380 then I.SameLine() end
        if F.action('Save mapping','primary') then s:channel(ui.room,tonumber(ui.slot),ui.officer) end
    end

    F.section('Officer channel')
    if status=='live' then
        F.hint('Joined channels update automatically. Reserve a private channel for officers.')
        if not next(slots) then V.text('Join a named channel in game to select it here.') end
    elseif status=='waiting' then
        F.hint('Reading joined channels...')
    elseif status=='stale' then
        V.text('Joined channels unavailable. Named chat is paused.',V.gold)
    elseif not next(slots) then
        F.hint('Save a channel mapping above to get started.')
    end
    local active=p.officerChannel
    if active~='' then channelRow(s,active,slots[active],status=='manual') end
    for _,name in ipairs(P.keys(slots)) do
        if name~=active then channelRow(s,name,slots[name],status=='manual') end
    end

    F.section('Unrolled items','Item links from the officer channel wait in Unrolled until you choose what to do.')
    if F.check(p,'autoCollect','Collect item links in Unrolled') then s.dirty=true end
    if F.check(p,'pairOnly','Only from named officers') then s.dirty=true end
    if F.check(p,'skipDuplicates','Skip duplicate unrolled item IDs') then s.dirty=true end
    if p.autoCollect and p.pairOnly and s.db.rules.lead=='' and s.db.rules.second=='' then
        V.text('Save officer names in Officer sync to start collecting links.',V.gold)
    end
end

-- Session replaces saved rules on save, and each invitation has fixed rules.
-- A busy inbox should not re-encode every proposal on each frame.
local function policy(ui)
    local saved=ui.s.db.rules
    if not ui.officerPolicy or ui.officerPolicy.rules~=saved then
        ui.officerPolicy={rules=saved,code=C.digest(P.encode(saved)),diffs=setmetatable({},{__mode='k'})}
    end
    return ui.officerPolicy
end

local function sync(ui)
    local s,r=ui.s,ui.s.draft
    local saved=s.db.rules
    F.section('Officer names','For sync, enter your name ('..s.name..') and the other officer on each client.')
    F.grid(2,function(col,w)
        if col==1 then F.field(r,'lead','Lead',w)
        else F.field(r,'second','Second officer',w) end
    end)
    F.review(r)
    if r.dual then
        V.text('Pair method   /   '..ui.methods[r.method],V.gold)
        F.hint('Bidders send the same tell to each officer. Compare records privately before approving the award.')
    end
    F.section('Share saved rules','Save changes first. The other officer reviews a proposal before applying it.')
    local room=s.p.officerChannel
    local me,lead,second=s.name:lower(),saved.lead:lower(),saved.second:lower()
    if room=='' or not s:slots()[room] then
        V.text('Select a private channel before sharing rules.',V.gold)
        if F.action('Choose officer channel') then
            ui.officer=true
            ui:settings('Officers','Channels')
        end
    elseif lead=='' or second=='' then
        V.text('Save both officer names to use '..room..'.',V.gold)
    elseif lead==second or (me~=lead and me~=second) then
        V.text('Save your own name and one other officer to use '..room..'.',V.gold)
    else
        V.text(saved.lead..' + '..saved.second..'   /   '..room,V.green)
    end
    F.hint('Saved rule code   '..policy(ui).code)
    if F.action('Check sync') then s:sync('check') end
    if I.GetContentRegionAvail()>=285 then I.SameLine() end
    if F.action('Propose saved rules') then s:sync('rules') end
    if s.ping then
        local left=math.ceil(s.ping.untilTime-s.now)
        if left>0 then F.hint('Waiting for a reply   /   '..left..'s left')
        else V.text('No reply. Check the channel and try again.',V.gold) end
    elseif s.checked and s.checked.untilTime>s.now then
        local checked=s.checked
        V.text(checked.from..'   /   '..(checked.match and 'Saved rules match' or 'Saved rules differ')
            ..'   /   '..checked.code,checked.match and V.green or V.gold)
    end
    if s.reply and s.reply.untilTime>s.now then
        V.text('Open Inbox to reply to '..s.reply.from..'.',V.gold)
    end
end

local function inbox(ui)
    local s=ui.s
    local reply=s.reply and s.reply.untilTime>s.now and s.reply
    if not (reply or s.proposal or next(s.invites) or s.sharedReport) then
        F.section('No pending requests','Sync checks, rule changes, lot invitations and shared reports appear here.')
        return
    end
    if reply then
        F.section('Sync check from '..reply.from)
        V.text(reply.match and 'Saved rules match' or 'Saved rules differ',reply.match and V.green or V.gold)
        F.hint('Reply within '..math.ceil(reply.untilTime-s.now)..' seconds.')
        if F.action('Reply with status','primary') then s:sync('reply') end
    end
    if s.proposal then
        F.section('Proposal from '..s.proposal.from,'Applying replaces the current draft and saves these rules for future lots.')
        for _,change in ipairs(s.proposal.diff) do V.text(change) end
        if #s.proposal.diff==0 then F.hint('All saved rules match.') end
        if F.action('Apply to future lots','primary') and s:accept('rules') then
            ui.warnings=table.concat(s.draft.warnings,',')
        end
        if I.GetContentRegionAvail()>=260 then I.SameLine() end
        if F.action('Decline','quiet') then s.proposal=nil end
    end
    for _,id in ipairs(P.keys(s.invites)) do
        local v=s.invites[id]
        I.PushID(id)
        F.section('Lot #'..id..' from '..v.from)
        V.text(v.item,V.purple)
        ui:showLink(v.link)
        local saved=policy(ui)
        if v.code~=saved.code then V.text('Sync rules before accepting.',V.gold) end
        saved.diffs[v]=saved.diffs[v] or P.diff(saved.rules,v.rules)
        for _,change in ipairs(saved.diffs[v]) do F.hint('Lot only   '..change) end
        if F.action('Start independent record','primary') then s:accept('lot',id) end
        if I.GetContentRegionAvail()>=300 then I.SameLine() end
        if F.action('Dismiss','quiet') then s.invites[id]=nil end
        I.PopID()
    end
    if s.sharedReport then
        local report=s.sharedReport
        F.section('Public report from '..report.from,'Verify with the sender. Export saves a local file for the webhook owner.')
        I.InputTextMultiline('##incomingReport',report.text,4097,-1,135,ImGuiInputTextFlags.ReadOnly)
        if ui:confirm('share'..C.digest(report.text),'Export received report') then ui.host.export(report.text) end
        if I.GetContentRegionAvail()>=350 then I.SameLine() end
        if F.action('Discard','quiet') then s.sharedReport=nil end
    end
end

local function activity(ui)
    local s=ui.s
    F.section('Outgoing chat')
    if #s.queue==0 then F.hint('No messages waiting to send.')
    else
        F.hint('Clearing cancels all unsent messages, including bids and announcements.')
        if F.action('Clear outgoing queue ('..#s.queue..')') then s.queue={} end
    end
    F.section('Recent activity')
    if #s.audit==0 then F.hint('Lot activity will appear here.') end
    for i=#s.audit,math.max(#s.audit-19,1),-1 do V.text(s.audit[i].text) end
end

local sections={Channels=channels,Sync=sync,Inbox=inbox,Activity=activity}
return function(ui,section) sections[section](ui) end
