-- Each setting here belongs to the current character. Neither a layout
-- change nor a role preset should touch the auction rules being edited.
local I,V,F=require('ImGui'),require('skin'),require('forms')
local P,C=require('profile'),require('chat')
local layouts={'desk','board','mini'}
local tones={'Gold','Ice','Mint','Rose'}
local atLogin={last='Last used',desk=P.views.desk,board=P.views.board,mini=P.views.mini}
local launchModes={last='Remember last state',open='Always open',hidden='Always hidden'}
local limits={[0]='Off'}
local defaults={'view','start','theme','density','sort','hideClosed','showSender','showSource','showTimers',
    'bars','showCounts','compactAt','boardAt','columns','alert','focusNew','simple','quickStep','launch',
    'confirmBids','confirmPass','pinnedOnly','quick','showIncoming','alertNew','lastAward','showRules'}

local function layout(ui,change)
    local s,p=ui.s,ui.s.p
    local width=I.GetContentRegionAvail()
    local active=P.view(p,s.live)
    F.section('Default layout')
    if width>=465 then
        F.grid(3,function(i,w)
            local id=layouts[i]
            if V.viewOption(id,P.views[id],p.view==id,w) then
                p.view=id
                change(true)
            end
        end,140)
    else
        change(F.choose(p,'view','Base view',layouts,P.views))
    end
    F.grid(3,function(i,w)
        if i==1 then change(F.choose(p,'start','Layout at login',{'last','desk','board','mini'},atLogin,w))
        elseif i==2 then change(F.choose(p,'columns','Board columns',{1,2,3,4},nil,w))
        else change(F.choose(p,'sort','Lot order',{'Number','Item','Deadline','Bids'},nil,w)) end
    end,148)
    F.grid(2,function(i,w)
        if i==1 then change(F.check(p,'simple','Simple interface'))
        else change(F.choose(p,'launch','Window on launch',{'last','open','hidden'},launchModes,w)) end
    end,202)

    F.section('Automatic switching')
    F.grid(2,function(i,w)
        if i==1 then change(F.choose(p,'compactAt','Raid mini at or below (lots)',{0,1,2,3},limits,w))
        else change(F.choose(p,'boardAt','Board at or above (lots)',{0,2,3,4,5,6,8},limits,w)) end
    end,195)
    if p.boardAt>0 and p.compactAt>=p.boardAt then
        V.text('These ranges overlap. The board takes priority.',V.gold,14)
    else
        F.hint('Outside these ranges, Bidwatch uses your base view. Switching views from Live turns both limits off.')
    end
    V.total('Active view   /   '..s.live..' live',P.views[active])
end

local function display(ui,change)
    local p=ui.s.p
    F.section('Accent')
    F.grid(#tones,function(i,w)
        local name=tones[i]
        if V.swatch(name,name==p.theme,w) then p.theme=name; change(true) end
    end,99)
    change(F.choose(p,'density','Queue spacing',{'Compact','Normal','Large'}))
    F.section('Live auctions')
    local flags={{'showTimers','Show countdowns'},{'bars','Show timer bars'},
        {'showCounts','Display bid counts'},{'showSource','Show bid channels'},
        {'showRules','Show declaration rules'},{'lastAward','Show last award in Auction desk'},
        {'showSender','Show senders for other recipients'},{'hideClosed','Hide cancelled and awarded lots'}}
    F.grid(#flags,function(i,w) change(F.check(p,flags[i][1],flags[i][2],w)) end,265)
    F.section('Preview')
    V.cardItem('Crown of Starlight','Open DKP'..(p.showSource and '   /   raid' or '')..
        (p.showCounts and '   /   3 bids' or '')..(p.showTimers and '   /   00:36' or ''))
    V.clock({status='live',started=0,deadline=60},{now=24,p=p})
    V.row('Kestrel','MT','85 DKP',p.showSender and 'Mira' or nil,true)
end

local function alerts(ui,change)
    local p=ui.s.p
    F.section('Quick bids')
    change(F.check(p,'quick','Show quick bid buttons'))
    if p.quick then change(F.choose(p,'quickStep','Bid button increment',{1,2,5,10,20,25,50,100})) end
    F.grid(2,function(i)
        if i==1 then change(F.check(p,'confirmBids','Confirm bids and revisions'))
        else change(F.check(p,'confirmPass','Confirm passing')) end
    end,217)
    F.section('Incoming items')
    change(F.check(p,'showIncoming','List announced items in Bid'))
    change(F.check(p,'alertNew','Notify me about incoming items'))
    F.section('Local alerts','These alerts stay on your screen. Set public calls in Timers.')
    change(F.choose(p,'alert','Warn with this many seconds left',{0,3,5,10,15,20,30,60},limits))
    change(F.check(p,'pinnedOnly','Warn on pinned lots only'))
    change(F.check(p,'focusNew','Focus new bids and warnings'))
end

local function character(ui,change)
    local s,p=ui.s,ui.s.p
    F.section('Role presets','Apply a starting layout and switching rules to this character.')
    F.grid(3,function(i,w)
        if i==1 and V.button('Lead preset',nil,w) then
            p.view,p.start,p.simple,p.compactAt,p.boardAt,p.showSender='desk','desk',false,0,3,true
        elseif i==2 and V.button('Monitor preset',nil,w) then
            p.view,p.start,p.simple,p.compactAt,p.boardAt,p.showSource='board','board',false,1,2,true
        elseif i==3 and V.button('Bidder preset',nil,w) then
            p.view,p.start,p.simple,p.compactAt,p.boardAt,p.alertNew,p.confirmBids='mini','mini',true,0,0,true,true
        else return end
        s.message='Applied '..P.views[p.view]..' preferences for '..s.name..'.'
        change(true)
    end,133)
    F.section('Guild DKP site','Optional reference for bids and reviews. Your guild manages all balances.')
    F.field(ui,'site','Public HTTPS address')
    if V.button('Save site address') then
        if ui.site=='' or (#ui.site<=200 and ui.site:match('^https://[%w%.%-]+[/%.%w_%-]*$')
            and not C.hasWebhook(ui.site)) then
            p.dkpSite=ui.site
            s.dirty=true
            s.message='Local reference saved. No data is fetched.'
        else s.message='Use a public HTTPS address without query parameters.' end
    end
    F.section('Getting started','Practice uses sample bids. It never sends chat or records awards.')
    if V.button('Practice tour') then ui:startTour() end
    F.section('Reset display','Restore layout, alerts and confirmations. Keep your lots, rules and channel settings.')
    if ui:confirm('display','Restore display defaults') then
        local d=P.preferences()
        for _,k in ipairs(defaults) do p[k]=d[k] end
        change(true)
        s.message='Display defaults restored.'
    end
end

local sections={Layout=layout,Display=display,Alerts=alerts,Character=character}
return function(ui,id)
    local changed=false
    sections[id](ui,function(edited) if edited then changed=true end end)
    if changed then ui.s:refresh() end
end
