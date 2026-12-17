-- The three existing entry points share one editor and one auction draft.
-- Only the content area scrolls. Save and Revert remain in reach.
local I,V,F=require('ImGui'),require('skin'),require('forms')
local P=require('profile')
local personal,rules,officers=require('personal_settings'),require('rule_settings'),require('officer_settings')
local Settings={}
local groups={
    {page='Settings',name='Personal',draw=personal,
        {'Layout','Layout','\u{f009}','Choose your base view and when to switch layouts.','interface desk simple board mini columns startup login sort lot order auto window on launch show open hidden remember last state visibility'},
        {'Display','Display','\u{f06e}','Choose the details you want to see while bidding.','color accent theme spacing density countdown timer bar sender visibility hide closed channel counts award'},
        {'Alerts','Bids & alerts','\u{f0f3}','Customize bidder shortcuts, confirmations and local alerts.','quick step increment incoming notify pass warnings pinned focus'},
        {'Character','Character','\u{f007}','Manage personal presets and your guild reference.','presets lead monitor bidder dkp site link https practice tour restore reset defaults'}},
    {page='Rules',name='Auction defaults',draw=rules,
        {'Bidding','Bids & raises','\u{f201}','Choose how offers compete and how the winner pays.','method format raise increment minimum cost step tier price revision tie location distance multiples roll limit open dkp simple reserve sealed blind proxy two-officer review'},
        {'Channels','Bid channels','\u{f086}','Choose where bids count and where announcements go.','overrides sources route chat raid guild group location zone range price floor tell mapping'},
        {'Timers','Timers','\u{f017}','Set the bidding window and countdown calls.','deadline fixed hard quiet duration rolling extend extension seconds announcement chat send warning record late bids rolls history'},
        {'Triggers','Trigger words','\u{f120}','Set the chat commands bidders use.','triggers commands bid pass aliases keyword'},
        {'Eligibility','Eligibility','\u{f0c0}','Control priority and who may bid.','main trio mt main alt ma bidding rank tier attendance epgp cap penalty reserve player character bonus priority effort points win limit'},
        {'Passing','Passing','\u{f05e}','Set the withdrawal and re-entry rules.','pass leader lock cutoff rejoin withdraw'},
        {'Profiles','Rule presets','\u{f1de}','Reuse auction rules across raid nights.','profile store load delete saved templates'}},
    {page='Officers',name='Officers',draw=officers,
        {'Channels','Officer channel','\u{f0ac}','Manage joined channels and collect linked loot.','channels joined chat map mapping unrolled intake drops links duplicate manual slots'},
        {'Sync','Officer sync','\u{f021}','Coordinate saved settings with another officer.','names lead second pair blind review check share proposals approval'},
        {'Inbox','Inbox','\u{f01c}','Review incoming requests before accepting them.','sync reply status invitations report proposal accept discord'},
        {'Activity','Activity','\u{f03a}','Review the outgoing queue and recent activity.','history audit messages log queue clear'}}
}
local lookup={}
for _,group in ipairs(groups) do
    lookup[group.page]=group
    for _,item in ipairs(group) do
        item.tokens=(group.name..' '..item[2]..' '..item[4]..' '..item[5]):lower()
        group[item[1]]=item
    end
end
function Settings.is(page) return lookup[page]~=nil end
function Settings.open(ui,page,id)
    local s=ui.s
    local group=lookup[page]
    if not group then return false end
    if not lookup[s.page] then ui.returnTo=s.page end
    ui.previousMessage,ui.settingsMessage=s.message,nil
    s.page=page
    ui.area=group[id] and id or group[1][1]
    ui.settingsQuery=''
    ui.confirmId=nil
    return true
end

local function count(s)
    local n=(s.proposal and 1 or 0)+(s.sharedReport and 1 or 0)
    if s.reply and s.reply.untilTime>s.now then n=n+1 end
    for _ in pairs(s.invites) do n=n+1 end
    return n
end
local function matches(item,query)
    if query=='' then return true end
    for term in query:gmatch('%S+') do
        if not item.tokens:find(term,1,true) then return false end
    end
    return true
end
local function filter(ui)
    local query=ui.settingsQuery or ''
    local w=I.GetContentRegionAvail()
    I.SetNextItemWidth(w-(query~='' and 39 or 0))
    ui.settingsQuery=I.InputTextWithHint('##findSetting','Search settings',query)
    if query~='' then
        I.SameLine()
        if V.button('x##clear','quiet',29,29) then ui.settingsQuery='' end
    end
    return ui.settingsQuery:lower()
end

local function sidebar(ui)
    local s=ui.s
    local q=filter(ui)
    I.PushStyleVar(ImGuiStyleVar.ItemSpacing,5,2)
    local found=false
    for _,group in ipairs(groups) do
        local title=false
        for _,item in ipairs(group) do
            if matches(item,q) then
                if not title then
                    I.Dummy(0,5)
                    V.text(group.name:upper(),V.dim,13)
                    I.Dummy(0,2)
                    title,found=true,true
                end
                local active=s.page==group.page and ui.area==item[1]
                if V.settingLink(item[2],item[3],active,item[1]=='Inbox' and count(s)) then
                    Settings.open(ui,group.page,item[1])
                end
            end
        end
    end
    if not found then F.hint('No matching settings. Try a shorter search.') end
    I.PopStyleVar()
end

local function compact(ui)
    local s=ui.s
    local group=lookup[s.page]
    local current=group[ui.area] or group[1]
    local w=I.GetContentRegionAvail()
    if w>=450 then
        I.SetNextItemWidth(w-242)
        ui.settingsQuery=I.InputTextWithHint('##findSetting','Search settings',ui.settingsQuery)
        I.SameLine()
    end
    local q=w>=450 and ui.settingsQuery:lower() or ''
    I.SetNextItemWidth(w>=450 and 232 or w)
    if I.BeginCombo('##section',current[2]) then
        local any=false
        for _,g in ipairs(groups) do
            local title=false
            for _,item in ipairs(g) do
                if matches(item,q) then
                    if not title then V.text(g.name:upper(),V.gold,13);title,any=true,true end
                    local _,hit=I.Selectable(item[2],item==current)
                    if hit then Settings.open(ui,g.page,item[1]) end
                end
            end
        end
        if not any then F.hint('No matches. Clear the search.') end
        I.EndCombo()
    end
end

-- The draft may contain partial text or invalid edits. Compare its values
-- directly without serializing it as if it were a valid sync proposal.
local function equal(a,b)
    if a==b then return true end
    if type(a)~='table' or type(b)~='table' then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function footer(ui,group)
    local s=ui.s
    local changed=not equal(s.db.rules,s.draft)
    local edit=group.page=='Rules' or (group.page=='Officers' and ui.area=='Sync')
    local w=I.GetContentRegionAvail()
    local actions=edit or changed
    if ui.previousMessage~=s.message then
        ui.previousMessage=s.message
        ui.settingsMessage=s.message~='' and s.message or nil
        ui.messageUntil=s.now+8
    end
    local status=changed and 'Unsaved rules   /   New lots only'
        or edit and 'Saved rules   /   New lots only'
        or group.page=='Settings' and (ui.area=='Character' and 'Local to '..s.name or 'Saved automatically for '..s.name)
        or 'Officer tools   /   '..s.name
    local message=ui.settingsMessage and s.now<ui.messageUntil and ui.settingsMessage or nil
    local beside=actions and w>=488
    V.settingStatus(status,message,changed,beside and w-234 or w)
    if actions then
        if beside then I.SameLine() end
        V.alignRight(222)
        if V.button('Revert','quiet',84,34) then
            s.draft=P.clone(s.db.rules)
            s.message='Restored saved rules.'
        end
        I.SameLine()
        if V.button('Save rules','primary',128,34) then
            ui.previousMessage=nil
            if ui.warningDraft==s.draft and ui.rolling and s.draft.quiet==0 then
                s.message='Set a quiet period or choose Fixed deadline in Timers.'
            else s:rules(s.draft) end
        end
    end
end

function Settings.draw(ui,width)
    local s=ui.s
    local done,minimize=V.settingsHeader(s.name,s.live)
    if minimize then return true end
    if done then
        if not equal(s.db.rules,s.draft) then s.message='Unsaved rules kept in Settings for this session.' end
        s.page=ui.returnTo or 'Live'
        ui.returnTo=nil
        return
    end
    if ui.warningDraft~=s.draft then
        ui.warningDraft=s.draft
        ui.warnings=table.concat(s.draft.warnings,',')
        ui.lastQuiet,ui.rolling=nil,s.draft.quiet>0
    end
    local wide=width>=685
    I.PushStyleVar(ImGuiStyleVar.ItemSpacing,10,10)
    if wide then
        I.PushStyleColor(ImGuiCol.ChildBg,{0,0,0,0})
        if I.BeginChild('sections',209,0,false) then sidebar(ui) end
        I.EndChild()
        I.PopStyleColor()
        I.SameLine()
    else compact(ui) end
    local group=lookup[s.page]
    local item=group[ui.area] or group[1]
    local w,h=I.GetContentRegionAvail()
    I.BeginGroup()
    I.PushStyleVar(ImGuiStyleVar.WindowPadding,width>=490 and 20 or 12,15)
    if I.BeginChild(group.page..item[1],0,math.max(86,h-(w<488 and 94 or 50)),true) then
        V.text(item[2],V.ink,23)
        F.hint(item[4])
        I.Dummy(0,1)
        group.draw(ui,item[1])
    end
    I.EndChild()
    I.PopStyleVar()
    footer(ui,group)
    I.EndGroup()
    I.PopStyleVar()
end
return Settings
