-- One controller owns every layout. Views only reference the selected lot ID.
local I = require('ImGui')
local E, C, P = require('engine'),require('chat'),require('profile')
local V=require('skin')
local Practice=require('practice')
local UI={}
UI.__index=UI

local methods={
    second='Sealed - second price',first='Sealed - first price',open='Open DKP',proxy='Proxy maximum',
    platinum='Platinum auction',fixed='Fixed cost',percent='Percentage DKP',attendance='Attendance DKP',
    epgp='EPGP',priority='Priority list',suicide='Suicide Kings',council='Loot council',
    roll='Open roll',weighted='Weighted roll',plusone='Main > alt +1',reserve='Soft reserve',needgreed='Need / greed',
    hardreserve='Hard reserve',dkproll='DKP then roll',
}
local hints={
    second='Pay the runner-up score plus the step, up to your bid. A sole eligible bidder pays the floor.',
    first='Highest valid offer pays the full bid.', open='Public raises compete against the leading score.',
    proxy='Submit a private maximum. Pay the next qualifying price above the runner-up.',
    fixed='Officers choose a claimant using the external standings. The minimum is the fixed price.',
    percent='Choose a claimant and enter the final price from your guild DKP site.',
    attendance='Review external attendance and DKP, then choose a claimant. The minimum is the price.',
    epgp='Highest effort / gear ratio wins. The result records the gear cost.',
    platinum='Public raises in platinum. No currency is transferred by Bidwatch.',
    priority='Lowest positive position wins. The winner leaves the list.',
    suicide='Lowest positive position wins and moves to the bottom.',
    council='Choose the recipient from the claims at close.',
    roll='Confirm the server result in Intake. Highest roll wins.',
    weighted='Add the registered roll bonus up to one full roll range.',
    plusone='Mains before alts, then fewer wins this night, then highest roll.',
    reserve='Reserved players roll first. Winning consumes their reserve.',
    needgreed='Choose Need when verifying the result. Greed is the default.',
    hardreserve='Only the named recipient may claim this item.',
    dkproll='Open DKP first. If no offers survive, start a separate free roll at review.',
}
local accents={Gold={1,.79,.36},Ice={.47,.83,1},Mint={.5,.94,.69},Rose={1,.59,.69}}
local tags={'Main','MT','Alt'}
local views={'desk','board','mini'}
local common={'tell','raid','group','guild','say','auction'}
local pages={'Live','Unrolled','New lot','Bid','Intake','Review','Rules','Officers','Ledger','My view'}
local morePages={'Review','Intake','Ledger','Rules','Officers','My view','Practice tour'}
local height={Compact=49,Normal=60,Large=70}
local function text(t) I.TextWrapped('%s',tostring(t)) end
local function note(t) I.TextDisabled('%s',tostring(t)) end
local function short(t,n)
    t=t:gsub('##','# #')
    return #t>n and t:sub(1,n-3)..'...' or t
end
local function btn(name,same)
    if same then I.SameLine() end
    return I.Button(name)
end
local function check(t,k,label)
    local v,c=I.Checkbox(label,t[k] or false)
    if c then t[k]=v end
    return c
end
local function choose(t,k,label,values,names,w)
    local old=t[k]
    I.SetNextItemWidth(w or 185)
    if I.BeginCombo(label,tostring(names and names[old] or old or '-')) then
        for _,x in ipairs(values) do
            local _,hit=I.Selectable(tostring(names and names[x] or x),old==x)
            if hit then t[k]=x end
        end
        I.EndCombo()
    end
    return old~=t[k]
end
local function field(t,k,label,w)
    I.SetNextItemWidth(w or 195)
    local val,changed=I.InputText(label,tostring(t[k] or ''))
    if changed then t[k]=val end
    return changed
end
local function num(t,k,label)
    I.SetNextItemWidth(94)
    local v,changed=I.InputText(label,tostring(t[k] or 0))
    if changed and #v<=9 and v:match('^%d*$') then t[k]=tonumber(v) or 0; return true end
end
local function names(s)
    local a={}
    for v in s:gmatch('[^,%s]+') do a[#a+1]=v end
    return a
end
local function channels(s,public)
    local a={}
    for _,v in ipairs(common) do if not public or v~='tell' then a[#a+1]=v end end
    for _,v in ipairs(P.keys(s:slots())) do if v~=s.p.officerChannel then a[#a+1]=v end end
    return a
end
local function remaining(l,s)
    if l.status~='live' or not s.p.showTimers then return l.status end
    local t=math.max(0,math.ceil(l.deadline-s.now))
    return ('%02d:%02d'):format(t//60,t%60)
end
function UI.new(s,host)
    return setmetatable({s=s,host=host,item='',lotId=0,number=1,amount=20,char='',sender='',
        area='Bidding',route='tell',channel='tell',slot=1,room='',officer=true,search='',label='',
        stats={name='',ep=0,gp=1,attendance=100,bonus=0,priority=0,reserve=false},
        resultChannel=s.db.rules.output, inboxFilter='unrolled',sourceFilter='All',manual={},site=s.p.dkpSite,
        tour=not s.p.tourDone and Practice.new() or nil,
        extension=15,warnings=table.concat(s.draft.warnings,','),tag='Main',history=1,need=false,
        limit=20,filter='',tab='Standings'},UI)
end

function UI:heading(t)
    local c=accents[self.s.p.theme] or accents.Gold
    I.TextColored(c[1],c[2],c[3],1,'%s',t)
end

function UI:confirm(key,label,same)
    local pending=self.confirmId==key and self.confirmUntil>=self.s.now
    if btn(pending and 'Confirm '..label or label,same) then
        if pending then self.confirmId=nil; return true end
        self.confirmId,self.confirmUntil=key,self.s.now+6
        self.s.message='Click again within 6 seconds to confirm.'
    end
end

-- The tour owns a separate auction. It never swaps out the real session,
-- including when an officer replays it while another auction is running.
function UI:startTour()
    self.tour,self.tourError,self.confirmId=Practice.new(),nil,nil
end

function UI:leaveTour()
    self.tour,self.tourError=nil,nil
    self.s.p.tourDone,self.s.dirty=true,true
end

function UI:walkthrough()
    local t,s=self.tour,self.s
    local function action(ok,why)
        self.tourError=not ok and why or nil
    end
    local pending=0
    for _,id in ipairs(s.ids) do
        if s.db.lots[id].status=='review' then pending=pending+1 end
    end
    if s.live+pending>0 then
        text(('Real auctions   /   %d live   /   %d in review'):format(s.live,pending))
        if btn('Return to live') then self:leaveTour(); s.page='Live'; return end
    end
    local step=t.step
    V.steps(step)
    local verify=step==3 and E.pending(t.db,1)>0
    if step==4 then
        local a=t.db.ledger[1]
        V.title('Practice complete','Real awards appear in Ledger. This sample stays out of your raid records.')
        V.hero(a.item,'Practice award',a.winner..'   /   '..a.cost..' DKP',true,true)
        text('Choose New lot to start an auction or Bid to join one. Replay the tour with /bidwatch tour.')
    elseif step==1 then
        V.title('Your first auction','Start with a drop from officer chat. You can also type an item name in New lot.')
        V.hero(t.item,'Linked by Nara in officer chat','Unrolled',true)
        V.stats()
        text('Open DKP in raid chat. The highest valid bidder pays their bid.')
    else
        if step==2 then
            V.title('Watch the bids','Kestrel leads with 50 DKP. The next bid must be at least 55 DKP.')
        else
            V.title('Check the winner','Verify Main Trio and Alt claims with your guild. Check points on your usual DKP site.')
        end
        V.hero(t.item,step==2 and 'Lot #1  /  Raid chat' or 'Lot #1  /  Bidding closed',
            step==2 and '00:45 left' or (verify and '1 to check' or 'Reviewed'),true)
        for _,b in ipairs(E.rank(t.db,1)) do V.row(b.char,b.tag,b.amount..' DKP') end
        if step==2 then
            text('Kestrel typed !bid 1 50 MT for Main Trio. A bidder can withdraw with !pass 1.')
            V.text('The practice timer is paused. Close early to review the result.',V.dim)
        elseif verify then
            text('For this example, decide whether Kestrel qualifies for Main Trio.')
        else
            V.text('Winner   '..E.winner(t.db,1).char..'   /   '..E.price(t.db,1)..' DKP',V.green)
        end
    end
    if self.tourError then text(self.tourError) end
    I.Dummy(0,1)
    V.divider()
    local w=I.GetContentRegionAvail()
    if step==1 then
        V.text('Practice only. No chat or saved awards.',V.dim,13)
        if w>=490 then I.SameLine() end
        V.alignRight(201)
        if V.button('Open practice bidding','primary',201,39) then action(t:advance()) end
    elseif step==4 then
        if V.button('Practice again','quiet',125,39) then self:startTour() end
        I.SameLine()
        V.alignRight(96)
        if V.button('Finish','primary',96,39) then self:leaveTour() end
    else
        if V.button('Back','quiet',65,39) then action(t:back());return end
        if not verify or w>=380 then I.SameLine() end
        if step==2 then
            V.alignRight(155)
            if V.button('Close & review','primary',155,39) then action(t:advance()) end
        elseif verify then
            V.alignRight(279)
            if V.button('Exclude Kestrel',nil,133,39) then action(t:verify(false)) end
            I.SameLine()
            if V.button('Verify Kestrel','primary',137,39) then action(t:verify(true)) end
        else
            V.alignRight(182)
            if V.button('Award practice item','primary',182,39) then action(t:advance()) end
        end
    end
end

function UI:officers()
    local s,r,p=self.s,self.s.draft,self.s.p
    self:heading('My chat channels')
    local slots,status=s:slots()
    if status=='live' then
        text('Joined channels update automatically. Choose one private channel for officer communication.')
        if not next(slots) then note('No named channels joined. Join one in the game first.') end
    elseif status=='manual' then
        text('Manual mapping. Check the local slot after joining or leaving a channel.')
        field(self,'room','Channel name')
        num(self,'slot','Local slot (1-10)')
        check(self,'officer','Use for officer communication')
        if btn('Save mapping') then s:channel(self.room,self.slot,self.officer) end
    else
        text(status=='waiting' and 'Reading joined channels...' or 'Joined channels unavailable. Named chat paused.')
    end
    if p.officerChannel~='' and not slots[p.officerChannel] then
        text('Officer channel offline   /   '..p.officerChannel)
    end
    for _,name in ipairs(P.keys(slots)) do
        I.PushID(name)
        text('/'..slots[name]..'   '..name..(p.officerChannel==name and '   (officers)' or ''))
        if name~=p.officerChannel and btn('Use for officers',true) then s:channel(name,slots[name],true) end
        if status=='manual' and btn('Forget',true) then
            if #s.queue>0 then s.message='Wait for queued messages or clear the outgoing queue.'
            else
                p.slots[name]=nil
                if p.officerChannel==name then p.officerChannel='';s:clearSync() end
                s.dirty=true
            end
        end
        I.PopID()
    end
    if p.officerChannel~='' and status~='manual' and btn('Clear officer channel') then
        if #s.queue>0 then s.message='Wait for queued messages or clear the outgoing queue.'
        else p.officerChannel='';s:clearSync();s.dirty=true end
    end
    I.Separator()
    if check(p,'autoCollect','Collect item links in Unrolled') then s.dirty=true end
    if check(p,'pairOnly','Only collect links from the named officers') then s.dirty=true end
    self:heading('Officer pair')
    if s.db.rules.lead~='' and s.db.rules.second~='' then
        note('Saved pair   /   '..s.db.rules.lead..' + '..s.db.rules.second)
    end
    if check(r,'dual','Require two independent tell records and approvals') and r.dual then
        r.channels={tell=true}
        if E.kind(r.method)=='public' then r.method='first' end
    end
    if r.dual then text('Pair method   /   '..methods[r.method]) end
    field(r,'lead','Lead')
    field(r,'second','Second officer')
    text('Each bidder sends to both officers. The underlying tells remain readable. Verify the sender and records privately.')
    if btn('Save pair & draft rules') then s:rules(r) end
    if btn('Check sync') then s:sync('check') end
    if btn('Propose saved rules',true) then s:sync('rules') end
    I.SameLine(); note('Policy '..C.digest(P.encode(s.db.rules)))
    if s.ping then
        text(s.ping.untilTime>s.now and 'Waiting for the other officer to reply.' or 'No reply. Check the channel and try again.')
    elseif s.checked and s.checked.untilTime>s.now then
        text(s.checked.from..'   /   '..(s.checked.match and 'Saved rules match' or 'Saved rules differ')..'   /   '..s.checked.code)
    end
    if s.reply and s.reply.untilTime>s.now then
        text('Check from '..s.reply.from..'   /   '..(s.reply.match and 'Saved rules match' or 'Saved rules differ'))
        if btn('Reply with status') then s:sync('reply') end
    end
    if s.proposal then
        self:heading('Proposal from '..s.proposal.from)
        for _,change in ipairs(s.proposal.diff) do text(change) end
        if #s.proposal.diff==0 then text('All saved rules match.') end
        if btn('Apply to future lots') and s:accept('rules') then self.warnings=table.concat(s.draft.warnings,',') end
        if btn('Decline',true) then s.proposal=nil end
    end
    for _,id in ipairs(P.keys(s.invites)) do
        local v=s.invites[id]
        I.PushID(id)
        text(v.from..' wants a second monitor for #'..v.id..' '..v.item)
        self:showLink(v.link)
        if v.code~=C.digest(P.encode(s.db.rules)) then text('Different defaults. Sync rules before accepting.') end
        for _,change in ipairs(P.diff(s.db.rules,v.rules)) do text('Lot only   '..change) end
        if btn('Start independent record') then s:accept('lot',id) end
        if btn('Dismiss',true) then s.invites[id]=nil end
        I.PopID()
    end
    if s.sharedReport then
        self:heading('Public report from '..s.sharedReport.from)
        text('Verify with the sender. Exporting prepares a separate local file for the webhook owner.')
        I.InputTextMultiline('##incomingReport',s.sharedReport.text,4097,-1,135,ImGuiInputTextFlags.ReadOnly)
        if self:confirm('share'..C.digest(s.sharedReport.text),'Export received report') then self.host.export(s.sharedReport.text) end
        if btn('Discard',true) then s.sharedReport=nil end
    end
    if #s.queue>0 and btn('Clear outgoing queue ('..#s.queue..')') then s.queue={} end
    I.Separator()
    self:heading('Recent activity')
    for i=#s.audit,math.max(#s.audit-19,1),-1 do text(s.audit[i].text) end
end

function UI:ledger()
    local s,p=self.s,self.s.p
    local entries=s.db.ledger
    V.text((self.discordTab and 'Discord report' or 'Loot ledger')..'   /   Night '..s.night,V.ink,21)
    if self.discordTab then
        V.text('Select an award or the whole tally. Export the public report for the separate Discord helper.',V.dim)
    end
    if I.CollapsingHeader('Report options') then
        if field(p,'label','Report heading') then s.dirty=true end
        if check(p,'sessionOnly','This night only') then s.reportId=nil; self.history=1; s.dirty=true end
        if check(p,'detail','Include method and pickup status') then s.dirty=true end
        if self:confirm('night','Start next night') then
            if s:nightReset() then self.history=1 end
        end
    end
    if choose(p,'format','Format',{'Discord','Plain text','CSV','By player'}) then s.dirty=true end
    if btn('Whole tally',true) then s.reportId=nil end
    local list={}
    for i=#entries,1,-1 do
        local a=entries[i]
        if not p.sessionOnly or a.night==s.night then list[#list+1]=a end
    end
    if self.history>#list then self.history=1 end
    if self.history>1 and btn('Newer') then self.history=self.history-10 end
    if #list>=self.history+10 and btn('Older') then self.history=self.history+10 end
    local selected
    for i,a in ipairs(list) do
        if a.id==s.reportId then selected=a end
        if i>=self.history and i<self.history+10 then
            local label=('#%d  %s  /  %s  /  %d %s'):format(a.id,short(a.item,26),a.winner,a.cost,a.currency)
            local _,hit=I.Selectable(label..'###award'..a.id,a.id==s.reportId)
            if hit then s.reportId=a.id;selected=a end
        end
    end
    if selected then self:showLink(selected.link) end
    if selected and not selected.picked and btn('Mark picked up') then selected.picked=true; s.dirty=true end
    local awarded=selected and s.db.lots[selected.id]
    if awarded and awarded.approvalCode and btn('Resend approval') then s:sync('approve',selected.id) end
    local report,n=P.report(s.db,p,s.reportId,s.night)
    if n==0 then text('Confirm an award to add it to the ledger.'); return end
    I.Separator()
    if I.CollapsingHeader('Post awards in game') then
        choose(self,'resultChannel','Results channel',channels(s,true))
        local target=self.resultChannel
        text('Public awards only. Sends one line per item, including its link when available.')
        local label='Post '..n..(n==1 and ' award to ' or ' awards to ')..target
        if self:confirm('post/'..target..'/'..C.digest(report),label) then s:postResults(target,s.reportId) end
    end
    if V.button('Copy report','primary') then
        local ok=pcall(I.SetClipboardText,report)
        s.message=ok and 'Copied.' or 'Clipboard access restricted. Select the report and use Ctrl+A, Ctrl+C.'
    end
    if btn('Export for Discord helper',true) then self.host.export(report) end
    if s.p.officerChannel~='' and self:confirm('handoff'..C.digest(report),'Send report to '..s.p.officerChannel) then
        s:sync('report')
    end
    text('Only public results are exported. The optional helper previews the report before posting.')
    if #report>65533 then text('Report too long for this text box. Export to view all entries.')
    else I.InputTextMultiline('##report',report,math.max(2048,#report+1),-1,150,ImGuiInputTextFlags.ReadOnly) end
end

function UI:personal()
    local s,p=self.s,self.s.p
    self:heading('Personal settings   /   '..s.name)
    if btn('Practice tour') then self:startTour() end
    I.SameLine()
    if check(p,'simple','Simple interface') then s.dirty=true end
    text('These preferences stay on this character. Manual layout selection turns off automatic switching.')
    field(self,'site','Guild DKP site (optional)')
    if btn('Save site address') then
        if self.site=='' or (#self.site<=200 and self.site:match('^https://[%w%.%-]+[/%.%w_%-]*$')
            and not C.hasWebhook(self.site)) then
            p.dkpSite=self.site
            s.dirty=true
            s.message='Local reference saved. No data is fetched.'
        else s.message='Use a public HTTPS address without query parameters.' end
    end
    local changed=false
    local function edit(fn,...) if fn(p,...) then changed=true end end
    edit(choose,'start','At login',{'last','desk','board','mini'},
        {last='Last view',desk=P.views.desk,board=P.views.board,mini=P.views.mini})
    edit(choose,'compactAt','Mini at or below (0 = off)',{0,1,2,3})
    edit(choose,'boardAt','Board at or above (0 = off)',{0,2,3,4,5,6,8})
    edit(choose,'columns','Board columns',{1,2,3,4})
    edit(choose,'sort','Lot order',{'Number','Item','Deadline','Bids'})
    edit(choose,'theme','Accent',{'Gold','Ice','Mint','Rose'})
    edit(choose,'density','Queue spacing',{'Compact','Normal','Large'})
    edit(choose,'alert','Local warning (seconds)',{0,3,5,10,15,20,30,60})
    edit(choose,'quickStep','Bid button increment',{1,2,5,10,20,25,50,100})
    edit(check,'confirmBids','Confirm bids and revisions')
    edit(check,'confirmPass','Confirm passing')
    edit(check,'pinnedOnly','Warn on pinned lots only')
    edit(check,'quick','Show quick bid buttons')
    edit(check,'showIncoming','List announced items in Bid')
    edit(check,'alertNew','Notify me about incoming items')
    edit(check,'lastAward','Show last award in Auction desk')
    edit(check,'showRules','Show declaration rules')
    edit(check,'showSender','Show senders for other recipients')
    edit(check,'showSource','Show bid channels')
    edit(check,'showTimers','Show countdowns')
    edit(check,'bars','Show timer bars')
    edit(check,'showCounts','Display bid counts')
    edit(check,'focusNew','Select lots with new bids or time warnings')
    edit(check,'hideClosed','Hide cancelled and awarded lots')
    edit(check,'autoOpen','Show window on launch')
    if btn('Lead preset') then
        p.view,p.start,p.simple,p.compactAt,p.boardAt,p.showSender='desk','desk',false,0,3,true
        changed=true
    end
    if btn('Monitor preset',true) then
        p.view,p.start,p.simple,p.compactAt,p.boardAt,p.showSource='board','board',false,1,2,true
        changed=true
    end
    if btn('Bidder preset',true) then
        p.view,p.start,p.simple,p.compactAt,p.boardAt,p.alertNew,p.confirmBids='mini','mini',true,0,0,true,true
        changed=true
    end
    if changed then s:refresh() end
    if self:confirm('display','Restore display defaults') then
        local defaults=P.preferences()
        for _,k in ipairs({'view','start','theme','density','sort','hideClosed','showSender','showSource',
            'showTimers','bars','showCounts','compactAt','boardAt','columns','alert','focusNew','simple','quickStep','autoOpen',
            'confirmBids','confirmPass','pinnedOnly','quick','showIncoming','alertNew','lastAward','showRules'}) do
            p[k]=defaults[k]
        end
        s:refresh()
    end
end

local function sources(r)
    local list={}
    for _,key in ipairs(P.keys(r.channels)) do if r.channels[key] then list[#list+1]=key end end
    return table.concat(list,', ')
end

-- Only collapse a setup whose terms can all be represented in the short form.
-- A saved private, routed or otherwise customized policy stays visible.
local function simpleChannel(r)
    if r.method~='open' or r.dual or r.output=='tell' or not r.channels[r.output] or
        next(r.routes) or r.raise~='fixed' or r.multiple~=1 or r.place~='any' or
        r.quiet~=0 or r.hard~=0 or r.mainFirst or r.alt~='free' or r.attendance~=0 or
        r.winLimit~=0 or r.edits~='higher' or not (r.canPass and r.rejoin and r.leaderPass) or
        r.cutoff~=0 then return end
    for k,on in pairs(r.channels) do if on and k~=r.output then return end end
    return r.output
end

function UI:setItem(item,dropKey,link)
    local s=self.s
    self.matches,self.lookupAt,self.lookupError=nil,nil,nil
    self.item,self.dropKey,self.link=item or '',dropKey,link
    if dropKey then
        local d=s:sourceDrop(dropKey)
        self.link=d and d.link
    elseif self.item:find('%c') then
        local ref=s.items and s.items:read(self.item)
        if ref then self.item,self.link=ref.name,ref.link
        else self.item=''; self.lookupError='Paste a single intact item link or type its name.' end
    end
    if not self.link and not self.dropKey then self.lookupAt=s.now+0.15 end
end

-- TLO reads belong in the yielding script loop, outside the draw callback.
-- Search once typing settles and refresh empty queries for a newly opened corpse.
function UI:pollItems()
    local s=self.s
    if not s.items or self.tour or not s.visible or s.page~='New lot' or self.link or self.dropKey then return end
    if self.lookupAt and s.now<self.lookupAt then return end
    if not self.lookupAt and self.foundIn==s.nextDrop and (self.item~='' or s.now<self.refreshAt) then return end
    local query,seq=self.item,s.nextDrop
    local found=s.items:search(query,s.inbox,6)
    if self.item==query and not self.link and not self.dropKey then
        self.matches,self.foundIn,self.refreshAt,self.lookupAt=found,seq,s.now+2,nil
    end
end

function UI:suggestions()
    if self.lookupError then text(self.lookupError) end
    if self.link then return end
    local matches=self.matches
    if matches and #matches>0 then
        if I.BeginChild('suggestions',0,math.min(#matches,3)*44+20,true) then
            for i,row in ipairs(matches) do
                I.PushID(i)
                local selected=btn('Use '..short(row.name,22))
                I.SameLine()
                self:showLink(row.link)
                if I.GetContentRegionAvail()>160 then I.SameLine() end
                text(row.source..'   /   #'..row.id..(row.key and '   /   drop '..row.key or ''))
                I.PopID()
                if selected then self:setItem(row.name,row.key,row.link); break end
            end
        end
        I.EndChild()
    end
    if not self.link then
        if matches and V.button('Refresh items','quiet') then self.lookupAt=0 end
        if matches and I.GetContentRegionAvail()>=520 then I.SameLine() end
        V.text(self.item=='' and 'Search loot, bags or bank by name or #ID.' or 'Name only until you select a link.',V.dim,13)
    end
end

function UI:itemPicker()
    local s=self.s
    if self.link or self.dropKey then
        self:heading(self.item)
        self:showLink(self.link)
        if btn('Change item',self.link~=nil) then self:setItem('') end
        if self.dropKey and btn('Back to Unrolled') then s.page='Unrolled'; return false end
    else
        if field(self,'item','Item name',204) then self:setItem(self.item) end
        self:suggestions()
    end
    return true
end

function UI:prepare(item,dropKey,link)
    self:setItem(item,dropKey,link)
    self.lotId=0
    self.plan=P.clone(self.s.db.rules)
    self.advanced=not (self.s.p.simple and simpleChannel(self.plan))
    self.sourceFilter='All'
    self.s.page='New lot'
end

function UI:showLink(link)
    if not link or not self.s.items then return end
    local s=self.s
    local inspect=s.watch and s.watch.canInspect and select(2,s:slots())=='live'
    if btn(inspect and 'Inspect' or 'Show link') then
        if inspect and s.watch:inspect(s.items,link) then
            s.message='Requested item display.'
        else
            local ok,why=s.items:show(link)
            s.message=ok and 'Click the item link in your local chat to inspect it.' or why
        end
    end
end

function UI:unrolled()
    local s,p=self.s,self.s.p
    V.title('Unrolled',p.officerChannel~='' and 'Linked drops from '..p.officerChannel..'.' or 'Choose your officer channel to collect linked drops.')
    choose(self,'inboxFilter','##drops',{'unrolled','queued','auction','awarded','released','all'},nil,142)
    if btn('Channel settings',true) then s.page='Officers' end
    local count=0
    for _,d in ipairs(s.inbox) do
        if self.inboxFilter=='all' or self.inboxFilter==d.status then
            count=count+1
            I.PushID(d.key)
            I.Separator()
            local wide=I.GetContentRegionAvail()>570
            if wide then I.BeginChild('drop',I.GetContentRegionAvail()-350,47,false) end
            V.cardItem(d.item,d.sender..'  /  '..d.channel..'  /  #'..d.itemId)
            if wide then I.EndChild(); I.SameLine() end
            self:showLink(d.link)
            if d.status=='unrolled' then
                if wide and d.link then I.SameLine() end
                if V.button('Release','quiet') then s:release(d.key,false) end
                if btn('Queue',true) then s:enqueue(d.item,nil,d.key) end
                I.SameLine()
                if V.button('Bid setup','primary',96) then self:prepare(d.item,d.key) end
            elseif d.status=='released' then
                if btn('Restore',wide and d.link) then s:release(d.key,true) end
            elseif d.status=='queued' then
                if btn('Open queue',wide and d.link) then self:prepare('') end
            elseif d.lot and btn('View lot #'..d.lot,wide and d.link) then
                if d.status=='awarded' then s.page='Ledger'; s.reportId=d.lot
                else s.selected=d.lot; self.sourceFilter='All'; s:view('desk') end
            end
            I.PopID()
        end
    end
    if count==0 then text('No items here. Each item link in your mapped officer channel creates a separate entry.') end
    V.text('Release sets a drop aside locally. Find it again under released.',V.dim)
    if I.CollapsingHeader('Collection options') then
        if check(p,'autoCollect','Collect officer item links') then s.dirty=true end
        if check(p,'skipDuplicates','Skip duplicate unrolled item IDs') then s.dirty=true end
    end
end

function UI:advancedLot(r)
    local s=self.s
    num(self,'lotId','Lot number (0 = next)')
    if choose(r,'method','Lot method',E.methods,methods,200) then
        if E.kind(r.method)=='private' then r.channels={tell=true}
        elseif E.kind(r.method)=='public' then r.channels={raid=true}; r.dual=false end
    end
    if E.kind(r.method)~='public' or r.dual then
        if check(r,'dual','Two-officer review') and r.dual then r.channels={tell=true} end
    end
    local restricted=E.kind(r.method)=='private' or r.dual
    if r.dual then
        field(r,'lead','Lead officer')
        field(r,'second','Second officer')
        text('Both officers receive private tells. Map the officer channel in Officers before opening.')
    elseif restricted then
        text('Private tells')
    else
        self:heading('Accept bids from')
        for _,name in ipairs(channels(s)) do check(r.channels,name,name) end
    end
    choose(r,'output','Announce in',channels(s,true))
    num(r,'min','Minimum / cost')
    if r.method=='open' then num(r,'step',r.raise=='percent' and 'Increase (%)' or 'Minimum raise') end
    num(r,'duration','Opening time (s)')
    num(r,'quiet','Quiet period (0 = fixed)')
    if r.method=='hardreserve' then field(r,'recipient','Reserved character') end
    if E.kind(r.method)=='roll' or r.method=='dkproll' then num(r,'rollMax','Roll ceiling') end
    if I.CollapsingHeader('Trigger words for this lot') then
        field(r,'bidWord','Bid word',132)
        field(r,'passWord','Pass word',132)
    end
    text('Bids in '..sources(r)..'   /   Calls in '..r.output..(s.p.announce and '' or ' (sending off)'))
    note('Channel overrides still apply. Settings here affect this lot only.')
end

local function inputGroup(label,width,same,fn)
    if same then I.SameLine() end
    I.BeginGroup()
    V.text(label,V.dim,14)
    fn(width)
    I.EndGroup()
end
local function numberField(t,k,caption,id,w,same)
    inputGroup(caption,w,same,function()
        I.SetNextItemWidth(w)
        local val,changed=I.InputText('##'..id,tostring(t[k] or ''))
        if changed and #val<=9 and val:match('^%d*$') then t[k]=tonumber(val) or '' end
    end)
end

function UI:simpleForm(r)
    local s=self.s
    local w=I.GetContentRegionAvail()
    local col=math.floor((w-18)/3)
    local wide=w>=470
    local locked=self.link or self.dropKey
    if locked then
        V.cardItem(self.item,'Selected item')
        self:showLink(self.link)
        if btn('Change item',self.link~=nil) then self:setItem('') end
        if self.dropKey and btn('Back to Unrolled',true) then s.page='Unrolled';return false end
    else
        inputGroup('Item name',wide and w-col-9 or w,false,function(size)
            if field(self,'item','##Item name',size) then self:setItem(self.item) end
        end)
    end
    inputGroup('Bid channel',wide and col or w,wide and not locked,function(size)
        if choose(r,'output','##Bid channel',channels(s,true),nil,size) then
            r.channels={[r.output]=true}
        end
    end)
    if not locked then self:suggestions() end
    numberField(r,'min','Min. DKP','Minimum (DKP)',col)
    numberField(r,'step','Min. raise','Minimum raise (DKP)',col,true)
    numberField(r,'duration','Time (sec)','Time (seconds)',col,true)
    text('Open DKP. The highest valid bidder pays their bid.')
    local bid,pass=C.words(r)
    if bid and (bid~='bid' or pass~='pass') then text('Triggers   !'..bid..'   /   !'..pass) end
    if s.p.announce then V.text('Automatic calls in '..r.output,V.gold)
    else V.text('Automatic chat is off. Announce the item from Live when ready.',V.dim) end
    return true
end

function UI:openLot()
    local s=self.s
    if not self.plan then self:prepare(self.item) end
    local r=self.plan
    V.title(self.advanced and 'New lot' or 'Simple bidding','These settings apply to this item.')
    if self.advanced then
        if not self:itemPicker() then return end
        self:advancedLot(r)
        local compatible=simpleChannel(r) and self.lotId==0
        if btn(compatible and 'Simple bidding' or 'Reset to simple rules') then
            if not compatible then self.plan,self.lotId=E.simpleRules(),0 end
            self.advanced=false
            return
        end
        if btn('Use defaults',true) then self:prepare(self.item,self.dropKey,self.link); return end
    elseif not self:simpleForm(r) then return end
    V.divider()
    if not self.advanced then
        if V.button('Advanced options','quiet') then
            for _,k in ipairs({'min','step','duration'}) do if r[k]=='' then r[k]=0 end end
            self.advanced=true;return
        end
        if I.GetContentRegionAvail()>=426 then I.SameLine() end
    end
    local started
    V.alignRight(237)
    if V.button('Queue',nil,80,37) then started=s:enqueue(self.item,r,self.dropKey,self.link) end
    I.SameLine()
    if V.button('Open bidding','primary',148,37) then
        started=s:open(self.item,self.lotId~=0 and self.lotId or nil,r,self.dropKey,self.link)
    end
    if started then self:setItem(''); self.lotId=0; self.plan=nil; self.sourceFilter='All' end
    if started or #s.orders==0 then return end
    I.Separator()
    self:heading('Queue   /   '..#s.orders)
    for i,q in ipairs(s.orders) do
        I.PushID(i)
        local item,rule
        if type(q)=='string' then item,rule=q,s.db.rules else item,rule=q.item,q.rules end
        text(item..'   /   '..sources(rule)..'   /   '..rule.output..' calls')
        if type(q)=='table' then self:showLink(q.link) end
        local done=false
        if btn('Start') then done=s:dequeue(i,true); self.sourceFilter='All' end
        if btn('Remove',true) then done=s:dequeue(i,false) end
        if i>1 and btn('Up',true) then s.orders[i-1],s.orders[i]=q,s.orders[i-1]; s.dirty=true end
        I.PopID()
        if done then break end
    end
end

function UI:standings(l,compact,board)
    local s=self.s
    local private=l.status=='live' and (l.rules.dual or E.kind(l.rules.method)=='private')
    local rows=s.ranked[l.id] or {}
    local n=#rows
    if not compact then
        choose(self,'tab','##standings',{'Standings','History','Lot rules'},nil,146)
        if s.p.showCounts then I.SameLine(); note(n..' active bids') end
        if self.tab=='Lot rules' then
            local r=l.rules
            text(hints[r.method])
            text(('Minimum %d   /   %s raise %d   /   %ds + %ds quiet'):format(r.min,r.raise,r.step,r.duration,r.quiet))
            text('Sources   '..table.concat(P.keys(r.channels),', '))
            text('Alts   '..r.alt..'   /   Pass   '..(r.canPass and 'allowed' or 'locked after bidding'))
            text('Officer policy   '..C.digest(P.encode(r)))
            return
        elseif self.tab=='History' then
            for i=#l.log,1,-1 do
                local e=l.log[i]
                text(('%s   %s   %s   %s'):format(e.char,e.action,e.tag,private and 'sealed' or e.amount or ''))
            end
            return
        end
    end
    if private then
        -- Sorting by score would disclose the leader even with the amounts hidden.
        if not s.viewCache[l.id] then
            local alphabetical={}
            for i,b in ipairs(rows) do alphabetical[i]=b end
            table.sort(alphabetical,function(a,b) return a.char:lower()<b.char:lower() end)
            s.viewCache[l.id]=alphabetical
        end
        rows=s.viewCache[l.id]
        if not board then note('Sealed until close') end
    end
    if n==0 then note('No eligible bids') end
    for i=1,math.min(n,board and 3 or compact and 2 or self.limit) do
        local b=rows[i]
        local more=s.p.showSource and '  /  '..b.channel or ''
        if s.p.showSender and b.sender~=b.char then more=more..'  /  '..b.sender end
        local score=b.score~=b.amount and ('  score %.2f'):format(b.score) or ''
        local value=private and 'received' or (tostring(b.amount)..score)
        if not private and not compact and b.currency=='DKP' then value=value..' DKP' end
        V.row(b.char,b.tag,value,compact and '' or more:gsub('^  /  ',''),not private and i==1)
    end
    if not compact and n>self.limit and btn('More bids') then self.limit=self.limit+20 end
end

function UI:compare(l)
    local s,id=self.s,l.id
    if self.reviewLot~=l or self.reviewRound~=l.round or self.choice~=l.resolved or self.revision~=l.revision then
        self.revision=l.revision
        self.reviewLot,self.reviewRound,self.choice=l,l.round,l.resolved
        self.code=C.digest(E.record(s.db,id))
    end
    local code=self.code
    local other=s.compare[id]
    I.Separator()
    self:heading('Review   /   '..code)
    text('Compare the bidder records privately with the other officer.')
    if btn(l.approvals[s.name:lower()] and 'Resend my approval' or 'Approve and send code') then s:sync('approve',id) end
    if other then
        if other.code~=code then text('Mismatch with '..other.name..'. Reconcile before awarding.')
        elseif l.approvals[other.name:lower()] then text('Verified with '..other.name)
        elseif btn('I verified '..other.name..' and the records') then s:accept('approval') end
    else note('Waiting for officer code') end
end

function UI:detail(l,compact)
    local s,r,id=self.s,l.rules,l.id
    local simple=s.p.simple and simpleChannel(r)
    local sub=('Lot #%d  /  %s  /  %s'):format(id,methods[r.method],sources(r))
    V.hero(l.item,sub,remaining(l,s))
    V.clock(l,s)
    if not simple then
        text('Bids   '..sources(r)..'   /   Calls   '..r.output)
        if not compact then
            local bid,pass=C.words(r)
            V.text('Min '..r.min..'   /   '..(r.quiet==0 and 'Fixed' or 'Rolling')..' '..r.duration..'s'..
                (r.quiet>0 and ' + '..r.quiet..'s quiet' or '')..'   /   !'..bid..' '..id..' <amount>'..
                (r.canPass and '   /   !'..pass..' '..id or ''),V.dim,14)
            if s.p.showRules then V.text('Officer review for MT and Alt   /   Alt policy   '..r.alt,V.gold,14) end
        end
    end
    if r.dual and l.status=='live' then
        if s.name:lower()==r.lead:lower() then
            if btn('Invite monitor') then s:sync('lot',id) end
            if s.ready[id] then text(s.ready[id]..' confirmed this item and its rules.')
            else text('Waiting for '..r.second..' to confirm this lot.') end
        elseif btn('Send ready') then s:sync('ready',id) end
    end
    self:standings(l,compact and l.status=='live')
    if simple and l.status=='live' then
        local nextAmount=E.nextOffer(l,r.output)
        local bid,pass=C.words(r)
        text(('Next bid   %d DKP   /   !%s %d %d   /   !%s %d'):format(nextAmount,bid,id,nextAmount,pass,id))
    end
    self:showLink(l.link)
    if not compact and (not s.p.simple or I.CollapsingHeader('Lot tools')) then
        if btn(s.favorites[id] and 'Unpin' or 'Pin') then s.favorites[id]=not s.favorites[id] or nil; s:refresh() end
        if btn('Intake',true) then s.page='Intake' end
    end
    I.Separator()
    if l.status=='live' then
        local wide=I.GetContentRegionAvail()>=505
        if btn('+'..self.extension..'s') then s:act('extend',id,self.extension) end
        if btn('Close & review',true) then s:act('close',id) end
        if not r.dual or s.name:lower()==r.lead:lower() then
            if self:confirm('call'..id..'/'..l.round,'Announce in '..r.output,wide) then s:call(id) end
        end
        if wide or I.GetContentRegionAvail()>=320 then I.SameLine() end
        V.alignRight(79)
        if V.button('Bid','primary',79) then
            self:fillLot(l)
            s.page='Bid'
        end
    elseif l.status=='review' then
        if I.CollapsingHeader('Exclude an ineligible bid') then
            for _,b in ipairs(s.ranked[id]) do
                if b.verified and self:confirm('disallow'..id..b.sender,'Exclude verified '..b.sender) then
                    s:verify(id,b.sender,false)
                    return
                end
            end
        end
        local winner
        if E.pending(s.db,id)>0 then
            self:decisions(l)
        else
            for _,b in ipairs(E.ties(s.db,id)) do
                if btn('Choose '..b.char..' from '..b.sender) then s:act('resolve',id,b.sender) end
            end
            winner=E.winner(s.db,id)
            if winner and r.method=='percent' then
                text('Confirm '..r.percent..'% cost on your guild DKP site.')
                num(self.manual,id,'Final DKP price')
                if btn('Record price') then s:act('cost',id,self.manual[id]) end
                if not l.manualCost then winner=nil end
            end
            if winner then
                self:heading(('Award   %s   /   %d %s'):format(winner.char,E.price(s.db,id),winner.currency))
                if r.dual then self:compare(l) end
                if not r.dual or (l.approvals[r.lead:lower()] and l.approvals[r.second:lower()]) then
                    if self:confirm('award'..id..'/'..tostring(l.revision),'Award') then s:act('award',id) end
                end
            end
        end
        if r.method=='dkproll' and not next(l.bids) and btn('Start free roll') then s:act('rolloff',id) end
        if btn('Reopen',winner~=nil) then s:act('reopen',id) end
        if self:confirm('cancel'..id,'Cancel lot',true) then s:act('cancel',id) end
    end
end

function UI:board(ids,width)
    local s=self.s
    local cols=math.min(#ids,s.p.columns,math.max(1,math.floor((width+9)/297)))
    local w=math.floor((width+9)/cols)-9
    for pos,id in ipairs(ids) do
        local a=s.db.lots[id]
        local r=a.rules
        local private=a.status=='live' and (r.dual or E.kind(r.method)=='private')
        if (pos-1)%cols~=0 then I.SameLine() end
        I.PushID(id)
        I.PushStyleVar(ImGuiStyleVar.WindowPadding,13,13)
        if I.BeginChild('card',w,398,true) then
            V.cardTitle(id,a.status=='live' and (private and 'Sealed' or 'Open') or a.status,remaining(a,s),private)
            V.clock(a,s)
            V.cardItem(a.item,methods[r.method]..'  /  '..sources(r))
            local rows=s.ranked[id]
            V.text((s.p.showCounts and #rows..' bids    /    ' or '')..'Min '..r.min,V.dim,14)
            if I.BeginChild('leaders',0,138,false) then
                self:standings(a,true,true)
            end
            I.EndChild()
            local winner=not private and E.winner(s.db,id)
            local price=private and 'Hidden' or (winner and E.price(s.db,id)..' '..winner.currency or 'Pending')
            if r.method=='percent' and not a.manualCost then price='Review' end
            V.total('PAYABLE',price)
            local avail=I.GetContentRegionAvail()
            if V.button('Inspect',nil,math.floor(avail*.34)) then s.selected=id; s:view('desk') end
            if a.status=='live' then
                if btn('+'..self.extension..'s',true) then s:act('extend',id,self.extension) end
                I.SameLine()
                if V.button('Close','primary',-1) then s.selected=id; s:act('close',id) end
            elseif a.status=='review' then
                I.SameLine()
                if V.button('Review','primary',-1) then s.selected=id; s:view('desk') end
            end
        end
        I.EndChild()
        I.PopStyleVar()
        I.PopID()
    end
    self:queued()
    if width>=500 then V.footer(s) end
end

function UI:queued()
    local s=self.s
    for i,q in ipairs(s.orders) do
        local item,r
        if type(q)=='string' then item,r=q,s.db.rules else item,r=q.item,q.rules end
        I.PushID('waiting'..i)
        I.Separator()
        local wide=I.GetContentRegionAvail()>460
        if wide then I.BeginChild('queueItem',I.GetContentRegionAvail()-160,48,false) end
        V.cardItem(item,'Queued  /  '..sources(r)..'  /  '..methods[r.method]..'  /  Min '..r.min)
        if wide then I.EndChild(); I.SameLine() end
        local started=V.button('Open bidding',nil,150,37) and s:dequeue(i,true)
        I.PopID()
        if started then self.sourceFilter='All'; break end
    end
end

-- The wide mini layout keeps the officer's selection separate from a
-- bidder's outgoing form. Only an explicit selection changes its destination.
function UI:fillLot(l)
    local s,r=self.s,l.rules
    self.number,self.invitation,self.manualBid=l.id,nil,nil
    s.p.outChannel=P.keys(r.channels)[1]
    self.amount=E.nextOffer(l,s.p.outChannel,s.name,s.p.tag) or r.min
    if s.p.outChannel=='tell' then
        s.p.receiver=r.dual and r.lead or s.name
        s.p.witness=r.dual and r.second or ''
    end
end

function UI:splitMini(width)
    local s=self.s
    local w=math.floor((width-10)/2)
    I.PushStyleVar(ImGuiStyleVar.WindowPadding,13,13)
    if I.BeginChild('officerQueue',w,-44,true) then
        V.text('Officer queue   /   '..s.live..' live',V.ink,20)
        I.Separator()
        for _,id in ipairs(s.ids) do
            local l=s.db.lots[id]
            local r=l.rules
            local blind=l.status=='live' and (r.dual or E.kind(r.method)=='private')
            local top=not blind and s.ranked[id][1]
            local status=blind and 'sealed' or top and top.char..'  /  '..top.amount or l.status
            local sub='#'..id..'  /  '..sources(r)..'  /  '..status
            if V.pick(id,l.item,sub,remaining(l,s),s.selected==id,58) then
                s.selected=id
                s.dirty=true
                if l.status=='live' then self:fillLot(l) end
            end
        end
        local l=s.db.lots[s.selected]
        if l then
            I.Separator()
            local private=l.status=='live' and (l.rules.dual or E.kind(l.rules.method)=='private')
            local win=not private and E.winner(s.db,l.id)
            local value=private and 'Hidden' or win and (win.char..'  /  '..E.price(s.db,l.id)..' '..win.currency) or 'Review'
            if l.rules.method=='percent' and not l.manualCost then value='Review' end
            V.total('IF CLOSED NOW',value)
            if btn('Inspect') then s:view('desk') end
            if l.status=='live' then
                if btn('+'..self.extension..'s',true) then s:act('extend',l.id,self.extension) end
                I.SameLine()
                V.alignRight(145)
                if V.button('Close & review','primary',145) then s:act('close',l.id);s:view('desk') end
            elseif l.status=='review' and btn('Review',true) then s:view('desk') end
        else
            text('No lots are running on this character.')
            if btn('New lot') then self:prepare('') end
        end
        self:queued()
    end
    I.EndChild()
    I.SameLine()
    if I.BeginChild('bidder',0,-44,true) then
        V.text('Incoming bids   /   '..s.name,V.ink,20)
        local l=s.db.lots[s.selected]
        local prior=s.db.lots[self.number]
        if l and l.status=='live' and not self.invitation and prior and prior.status~='live' and not self.manualBid then
            self:fillLot(l)
        end
        if l and l.status=='live' and (self.number~=l.id or self.invitation) then
            if btn('Use lot #'..l.id) then self:fillLot(l) end
            I.SameLine();text(short(l.item,25))
        end
        self:bid(true)
    end
    I.EndChild()
    I.PopStyleVar()
    V.footer(s)
end

function UI:live(view,width)
    local s=self.s
    if view=='mini' and width>=885 then return self:splitMini(width) end
    if #s.ids==0 then
        V.title('Ready for the next drop','Choose an item in Unrolled or start a new lot. Use Bid to join an auction.')
        V.divider()
        if V.button('Practice tour','quiet') then self:startTour() end
        I.SameLine()
        V.alignRight(112)
        if V.button('New lot##empty','primary',112,38) then self:prepare('') end
        if width<570 and btn('Place a bid') then s.page='Bid' end
        self:queued()
        return
    end
    local ids=s.ids
    local routes={All=true}
    for _,id in ipairs(ids) do
        for name in pairs(s.db.lots[id].rules.channels) do routes[name]=true end
    end
    if not routes[self.sourceFilter] then self.sourceFilter='All' end
    if view=='board' then
        V.text('Live auctions',V.ink,21)
        if #ids>1 and width>500 then I.SameLine();V.alignRight(280) end
    end
    if #ids>1 and view~='mini' then choose(self,'sourceFilter','Filter by channel',P.keys(routes),nil,140) end
    if view=='mini' then self.sourceFilter='All' end
    if self.sourceFilter~='All' then
        ids={}
        for _,id in ipairs(s.ids) do
            if s.db.lots[id].rules.channels[self.sourceFilter] then ids[#ids+1]=id end
        end
        if not s.db.lots[s.selected].rules.channels[self.sourceFilter] then s.selected=ids[1] end
    end
    local l=s.db.lots[s.selected]
    if view=='board' then return self:board(ids,width) end
    local solo=view=='desk' and s.p.simple and #ids==1
    local split=view=='desk' and width>665 and not solo
    if split then I.BeginChild('queue',width>830 and 267 or 224,-43,true) end
    if view=='desk' and not solo then
        for _,id in ipairs(ids) do
            local a=s.db.lots[id]
            local sub=(s.favorites[id] and '* ' or '')..'#'..id..'  /  '..sources(a.rules)
            local picked=V.pick(id,a.item,sub,remaining(a,s),s.selected==id,height[s.p.density])
            if picked then s.selected=id; l=a; self.limit=20; self.tab='Standings'; s.dirty=true end
        end
        local last=s.db.ledger[#s.db.ledger]
        if split and s.p.lastAward and last then
            I.Separator();note('LAST AWARD');V.cardItem(last.item,last.winner..'  /  '..last.cost..' '..last.currency)
        end
        if split then I.EndChild(); I.SameLine(); I.PushStyleColor(ImGuiCol.ChildBg,{0,0,0,0}); I.BeginChild('detail',0,-43,false); I.PopStyleColor() end
    elseif #ids>1 then
        local names={}
        for _,id in ipairs(ids) do names[id]='#'..id..'  '..short(s.db.lots[id].item,20) end
        if choose(s,'selected','Lot',ids,names,211) then l=s.db.lots[s.selected]; s.dirty=true end
    end
    I.PushID(l.id)
    self:detail(l,view=='mini')
    I.PopID()
    if split then I.EndChild(); V.footer(s) end
end

function UI:bid(embedded)
    local s,p=self.s,self.s.p
    if embedded~=true then V.text('Place a bid',V.ink,24) end
    if p.showIncoming and #s.invitations>0 then
        note('Incoming  /  Verify the sender and recipients before bidding.')
        for i,v in ipairs(s.invitations) do
            if btn('Fill##invite'..i) then
                self.number,self.amount,self.invitation=v.id,v.amount,v
                p.outChannel,p.receiver,p.witness=v.channel,v.first,v.second
                s.dirty=true
            end
            I.SameLine(); text('#'..v.id..' '..v.item..'   /   '..v.name..'   /   '..v.channel)
            I.PushID(i); self:showLink(v.link); I.PopID()
        end
    end
    local lot=s.db.lots[self.number]
    if lot and lot.status~='live' then lot=nil end
    local wide=I.GetContentRegionAvail()>455
    if self.invitation then
        V.cardItem(self.invitation.item,'Lot #'..self.invitation.id..'  /  '..self.invitation.channel..'  /  '..self.invitation.name)
    elseif lot then
        V.cardItem(lot.item,'Lot #'..lot.id..'  /  '..sources(lot.rules)..'  /  '..remaining(lot,s))
        V.text('Monitoring this lot? Use Intake to record your own entry. Your outgoing chat is ignored.',V.dim,13)
    end
    local half=math.floor((I.GetContentRegionAvail()-9)/2)
    inputGroup('Lot number',half,false,function()
        if num(self,'number','##Announced lot number') then self.invitation=nil;self.manualBid=true end
    end)
    inputGroup('Bid channel',half,true,function(size)
        if choose(p,'outChannel','##Bid channel',channels(s),nil,size) then s.dirty=true; self.invitation=nil end
    end)
    if p.outChannel=='tell' then
        if field(p,'receiver','Lead officer') then s.dirty=true end
        if field(p,'witness','Second officer (optional)') then s.dirty=true end
    end
    inputGroup('Your offer',half,false,function()
        I.SetNextItemWidth(half)
        local value,changed=I.InputText('##Your offer',self.amount==0 and '' or tostring(self.amount))
        if changed and #value<=9 and value:match('^%d*$') then self.amount=tonumber(value) or 0; self.manualBid=true end
    end)
    inputGroup('Designation',half,true,function(size)
        if choose(p,'tag','##Designation in message',tags,nil,size) then s.dirty=true end
    end)
    field(self,'char','For character (blank = self)',wide and half or 114)
    if p.quick then
        for i,step in ipairs({-p.quickStep,p.quickStep,p.quickStep*2}) do
            if btn(('%+d'):format(step),i>1) then self.amount=math.max(1,self.amount+step) end
        end
    end
    V.text('Check DKP on your guild site. Officers verify MT and Alt.',V.dim,14)
    if p.dkpSite~='' then I.InputText('##site',p.dkpSite,ImGuiInputTextFlags.ReadOnly) end
    local policy=s:bidRules(self.number,self.invitation)
    local command,err=C.compose(self.number,self.amount,p.tag,self.char,policy)
    local dest=p.outChannel=='tell' and p.witness~='' and {p.receiver,p.witness} or {p.receiver}
    I.Separator()
    if command then
        for _,who in ipairs(dest) do
            local line,why=C.send(p.outChannel,command,who,s:slots()[p.outChannel])
            V.text(line or why,V.gold)
        end
    else text(err) end
    local label=#dest==2 and 'Bid to both' or 'Send bid'
    local key=table.concat({command or '',p.outChannel,p.receiver,p.witness},' ')
    if (p.confirmBids and self:confirm(key,label)) or (not p.confirmBids and V.button(label,'primary',131,36)) then
        if command then s:submit(self.number,self.amount,p.tag,self.char,p.outChannel,p.receiver,p.witness,self.invitation)
        else s.message=err end
    end
    if (p.confirmPass and self:confirm('pass'..self.number..key,'Pass',true)) or
        (not p.confirmPass and btn('Pass',true)) then
        s:submit(self.number,nil,nil,nil,p.outChannel,p.receiver,p.witness,self.invitation)
    end
    if next(s.outgoing) then self:heading('Sent this session   /   Check receipts in chat') end
    for _,id in ipairs(P.keys(s.outgoing)) do
        local b=s.outgoing[id]
        local destLabel=b.channel=='tell' and (b.first..(b.second~='' and ' + '..b.second or '')) or b.channel
        text(b.text..'   /   '..destLabel)
        I.PushID(id)
        if self:confirm('sent'..id..b.text,'Withdraw #'..id) then s:withdraw(id) end
        I.PopID()
    end
    text('Pass withdraws the current offer, subject to the lot rules. Verify both tells in chat.')
end

function UI:intake()
    local s=self.s
    local l=s.db.lots[s.selected]
    self:heading('Officer entry')
    if not l or l.status~='live' then text('Select a live lot first.'); return end
    text('#'..l.id..'  '..l.item)
    local roll=E.kind(l.rules.method)=='roll'
    if roll then
        note('Verify results against the original die message.')
        for i,v in ipairs(s.incoming) do
            if v.id==l.id and btn(v.sender..'   '..v.amount..'##roll'..i) then
                self.sender,self.amount=v.sender,v.amount
                table.remove(s.incoming,i)
                break
            end
        end
        if l.rules.method=='needgreed' then check(self,'need','Need (off = greed)') end
    end
    if not l.rules.channels[self.channel] then self.channel=P.keys(l.rules.channels)[1] end
    choose(self,'channel','Received via',P.keys(l.rules.channels))
    field(self,'sender','Sender')
    field(self,'char','Recipient (blank = sender)')
    choose(self,'tag','Declared as',tags)
    num(self,'amount',roll and 'Verified roll' or 'Offer')
    local function record(pass)
        local raid,zone,dist=self.host.locate(self.sender)
        return s:bid({id=l.id,channel=self.channel,amount=self.amount,tag=self.tag,
            sender=self.sender,char=self.char~='' and self.char or nil,roll=roll,need=self.need,
            inRaid=raid,inZone=zone,distance=dist,pass=pass})
    end
    if btn(roll and 'Record roll' or 'Record bid') then record(false) end
    if self:confirm('withdraw'..l.id..self.sender,'Record pass',true) then record(true) end
    if btn('Return to lot',true) then s.page='Live' end
    text('A correction must meet the same rules as an incoming chat message.')
end

local function pricing(t)
    num(t,'min','Minimum / cost')
    choose(t,'raise','Raise type',{'fixed','percent','tiered','match'})
    num(t,'step',t.raise=='percent' and 'Increase (%)' or 'Raise / second-price step')
    num(t,'multiple','Bid multiples')
    if t.raise=='tiered' then num(t,'threshold','Higher tier starts at'); num(t,'high','Higher tier raise') end
    choose(t,'place','Location',{'any','raid','zone','range'})
    if t.place=='range' then num(t,'distance','Max distance from monitor') end
end

function UI:rules()
    local s,r=self.s,self.s.draft
    self:heading('Defaults for new auctions')
    choose(self,'area','##section',{'Bidding','Triggers','Channels','Timers','Eligibility','Passing','Profiles'})
    I.SameLine()
    if V.button('Save rules','primary') then
        if s:rules(r) then self.warnings=table.concat(s.draft.warnings,',') end
    end
    if btn('Revert',true) then s.draft=P.clone(s.db.rules); self.warnings=table.concat(s.draft.warnings,','); return end
    I.Separator()
    if self.area=='Bidding' then
        if btn('Load simple defaults') then
            s.draft=E.simpleRules()
            self.warnings=table.concat(s.draft.warnings,',')
            s.message='Open DKP in raid chat. Save rules to use this draft for future lots.'
            return
        end
        if choose(r,'method','Method',E.methods,methods,215) then
            if E.kind(r.method)=='public' then r.channels={raid=true}; r.dual=false
            elseif E.kind(r.method)=='private' or r.dual then r.channels={tell=true} end
        end
        text(hints[r.method])
        pricing(r)
        if r.method=='percent' then num(r,'percent','Spend (%)') end
        if E.kind(r.method)=='roll' or r.method=='dkproll' then num(r,'rollMax','Roll ceiling') end
        if r.method=='hardreserve' then field(r,'recipient','Reserved character') end
        choose(r,'edits','Revisions',{'higher','first','latest'})
        choose(r,'tie','Tie resolution',{'review','earliest','attendance'})
    elseif self.area=='Triggers' then
        self:heading('Bid and pass words')
        text('Use up to 16 letters or digits, starting with a letter. Players can omit the ! and use either case.')
        r.bidWord,r.passWord=r.bidWord or 'bid',r.passWord or 'pass'
        field(r,'bidWord','Bid word',132)
        field(r,'passWord','Pass word',132)
        local bid,pass,why=C.words(r)
        if bid then
            text('Examples    !'..bid..' 1 50 MT   /   !'..pass..' 1')
            text('Save rules for new auctions. Propose saved rules in Officers to share the words.')
        else text(why) end
        if btn('Restore bid and pass') then r.bidWord,r.passWord='bid','pass' end
    elseif self.area=='Channels' then
        text('Enable sources. Private or dual-officer bidding requires tells.')
        local list=channels(s)
        for _,name in ipairs(list) do check(r.channels,name,name) end
        I.Separator()
        self:heading('Channel overrides')
        choose(self,'route','Source',list)
        local route=r.routes[self.route]
        if route then
            pricing(route)
            if btn('Use global rules') then r.routes[self.route]=nil end
        elseif btn('Add channel override') then
            local t={}
            for _,k in ipairs({'min','step','multiple','raise','place','distance','high','threshold'}) do t[k]=r[k] end
            r.routes[self.route]=t
        end
        if btn('Map a named channel') then self.officer=false; s.page='Officers' end
    elseif self.area=='Timers' then
        num(r,'duration','Opening duration (seconds)')
        num(r,'quiet','Quiet period (0 = fixed deadline)')
        num(r,'hard','Absolute limit (0 = none)')
        text(r.quiet==0 and 'Bids leave the deadline fixed.' or
            'Only valid bids can extend the deadline. A pass leaves it unchanged.')
        check(r,'announce','Generate automatic timer calls')
        if field(self,'warnings','Seconds left (comma separated)') then
            local values={}
            for _,v in ipairs(names(self.warnings)) do values[#values+1]=tonumber(v) or -1 end
            r.warnings=values
        end
        check(r,'repeatWarnings','Repeat warnings after extensions')
        check(r,'announceExtension','Call extra time')
        check(r,'announceClose','Call close')
        choose(r,'output','Announcement channel',channels(s,true))
        if check(s.p,'announce','Send opening, timer and award messages to chat on this character') then s.dirty=true end
        num(self,'extension','Manual extension button (seconds)')
    elseif self.area=='Eligibility' then
        text('Bidders declare Main, MT or Alt on each offer. Officers verify MT, Alt and on-behalf bids at close.')
        choose(r,'alt','Alt bidding',{'cap','penalty','free','disabled'})
        if r.alt=='cap' then num(r,'cap','Maximum alt offer') end
        if r.alt=='penalty' then num(r,'penalty','Alt ranking penalty (%)') end
        check(r,'mainFirst','Rank mains ahead of alts')
        num(r,'attendance','Minimum attendance (%)')
        num(r,'winLimit','Wins per night (0 = unlimited)')
        if I.CollapsingHeader('Optional attendance, EPGP and roll settings') then
            local t=self.stats
            field(t,'name','Character')
            num(t,'attendance','Attendance (%)')
            num(t,'ep','Effort points')
            num(t,'gp','Gear points')
            num(t,'priority','Priority (1 = first)')
            num(t,'bonus','Roll bonus')
            check(t,'reserve','Soft reserve')
            if btn('Save character settings') then
                local ok,why=E.metadata(s.db,t.name,t)
                s:result(ok,why,'Updated character settings.')
            end
            for _,k in ipairs(P.keys(s.db.players)) do
                local v=s.db.players[k]
                if btn('Edit '..v.name) then self.stats=P.clone(v) end
            end
        end
    elseif self.area=='Passing' then
        check(r,'canPass','Allow a pass after bidding')
        check(r,'leaderPass','Allow the public leader to withdraw')
        check(r,'rejoin','Allow another bid after passing')
        num(r,'cutoff','Lock withdrawals in final seconds (0 = off)')
        text('A pass removes the active offer on this lot only.')
    else
        field(self,'label','Profile name')
        if btn('Store saved rules') then
            if self.label:match('%S') and #self.label<=32 and (#P.keys(s.profiles)<24 or s.profiles[self.label]) then
                s.profiles[self.label]=P.clone(s.db.rules); s.dirty=true; s.message='Profile saved.'
            else s.message='Use a short name. Limit 24 profiles.' end
        end
        for _,name in ipairs(P.keys(s.profiles)) do
            I.PushID(name)
            if btn('Load') then
                s.draft=P.clone(s.profiles[name]); self.warnings=table.concat(s.draft.warnings,',')
                s.message='Review the draft and save to use it.'
            end
            if self:confirm('remove'..name,'Delete',true) then s.profiles[name]=nil; s.dirty=true end
            I.SameLine(); text(name); I.PopID()
        end
    end
end

function UI:decisions(l)
    local s=self.s
    self:heading('Officer checks   /   '..E.pending(s.db,l.id)..' pending')
    text('Check the sender, declared tag and recipient with your guild. Excluding a bid recalculates the result.')
    if s.p.dkpSite~='' then I.InputText('##site',s.p.dkpSite,ImGuiInputTextFlags.ReadOnly) end
    for _,b in ipairs(s.ranked[l.id]) do
        if not b.verified then
            I.PushID(b.sender)
            text(b.sender..'   /   '..b.tag..' for '..b.char..'   /   '..b.amount..'   /   '..b.channel)
            if btn('Verify '..b.sender) then s:verify(l.id,b.sender,true) end
            if self:confirm('exclude'..l.id..b.sender,'Exclude '..b.sender,true) then s:verify(l.id,b.sender,false) end
            I.PopID()
        end
    end
end

function UI:review()
    local s,found=self.s,false
    self:heading('Officer review')
    for _,id in ipairs(s.ids) do
        local l=s.db.lots[id]
        if l.status=='review' then
            found=true
            I.PushID(id); I.Separator()
            text('#'..id..'   '..l.item..'   /   '..sources(l.rules))
            if E.pending(s.db,id)>0 then self:decisions(l) else note('Ready for final review') end
            if btn('Review lot #'..id) then
                self.sourceFilter='All';s.selected=id; s:view('desk')
            end
            I.PopID()
        end
    end
    if not found then text('Closing a lot puts it here for review. No lots are waiting.') end
end

local draw={Live=UI.live,['New lot']=UI.openLot,Bid=UI.bid,Intake=UI.intake,Rules=UI.rules,
    Review=UI.review,Unrolled=UI.unrolled,Officers=UI.officers,Ledger=UI.ledger,['My view']=UI.personal}
local sizes={paired={992,749},mini={488,513},desk={665,552},board={992,652},tour={665,515},wide={992,716}}
local fullTabs={
    {'Live bids','Live',nil,'\u{f09e}'},{'Unrolled','Unrolled',nil,'\u{f01c}'},
    {'Bidder','Bid',nil,'\u{f0d6}'},{'Bid review','Review',nil,'\u{f046}'},
    {'Bids & raises','Rules','Bidding','\u{f201}'},{'Timers','Rules','Timers','\u{f017}'},
    {'Officers','Officers',nil,'\u{f0c0}'},{'Ledger','Ledger',nil,'\u{f02d}'},
    {'Presets','Rules','Profiles','\u{f1de}'},{'Discord','Ledger','Discord','\u{f1d8}'}
}
function UI:tabs(n,width)
    local s=self.s
    I.PushStyleVar(ImGuiStyleVar.FramePadding,6,8)
    I.PushStyleVar(ImGuiStyleVar.ItemSpacing,3,9)
    for i,tab in ipairs(fullTabs) do
        local name,page,sub=tab[1],tab[2],tab[3]
        local on=page==s.page
        if page=='Rules' then
            on=on and (self.area==sub or sub=='Bidding' and self.area~='Timers' and self.area~='Profiles')
        elseif page=='Ledger' then
            on=on and (sub=='Discord')==(self.discordTab==true)
        end
        if i>1 then I.SameLine() end
        local label=page=='Unrolled' and ('Unrolled '..n) or name
        if width>=915 then label=tab[4]..'  '..label end
        if V.button(label..'##page'..i,on and 'selected' or 'tab') then
            s.page=page
            self.discordTab=sub=='Discord'
            if page=='Unrolled' then self.inboxFilter='unrolled' end
            if page=='Rules' then self.area=sub end
            if self.discordTab then s.p.format='Discord'; s.dirty=true end
        end
    end
    I.PopStyleVar(2)
end

function UI:navigation(view,width)
    local s=self.s
    self.layout=view
    local n=0
    for _,d in ipairs(s.inbox) do if d.status=='unrolled' then n=n+1 end end
    if width>=570 and (s.p.simple or width<885) then
        for i,label in ipairs({'Live','Unrolled ('..n..')','New lot','Bid##nav'}) do
            if i>1 then I.SameLine() end
            local page=pages[i]
            if V.button(label,s.page==page and 'selected' or 'tab') then
                if i==2 then self.inboxFilter='unrolled' end
                if i==3 and s.page~=page then self:prepare('') end
                s.page=page
            end
        end
        I.SameLine()
        self.more='More'
        if choose(self,'more','##more',morePages,nil,90) then
            if self.more=='Practice tour' then self:startTour() else s.page=self.more end
        end
        I.SameLine()
        V.alignRight(152)
        if choose(self,'layout','##layout',views,P.views,152) then s:view(self.layout) end
    elseif width>=885 then
        self:tabs(n,width)
    else
        if choose(self,'layout','##layout',views,P.views,149) then s:view(self.layout) end
        I.SameLine()
        choose(s,'page','##page',pages,nil,123)
        if n>0 and s.page=='Live' and btn('Unrolled ('..n..')',width>415) then
            self.inboxFilter='unrolled'; s.page='Unrolled'
        end
    end
    V.divider()
end

function UI:layoutBar(view)
    local s=self.s
    for i,key in ipairs(views) do
        if i>1 then I.SameLine() end
        if V.button(P.views[key],view==key and 'selected' or 'tab') then s:view(key) end
    end
    I.SameLine()
    V.alignRight(242)
    if V.button('My view##head',s.page=='My view' and 'selected' or nil,88) then s.page='My view' end
    I.SameLine()
    if V.button('New lot##head','primary',99) and s.page~='New lot' then self:prepare('') end
end

function UI:render()
    local s=self.s
    if not s.visible then return end
    local view=P.view(s.p,s.live)
    local layout=self.tour and 'tour' or (view=='desk' and (not s.p.simple or #s.ids>1) and 'wide' or view)
    if layout=='mini' and not s.p.simple then layout='paired' end
    local size=sizes[layout]
    local io=I.GetIO()
    local w,h=math.min(size[1],io.width-24),math.min(size[2],io.height-48)
    local flags=ImGuiWindowFlags.NoTitleBar
    local tour=self.tour
    if tour then
        h=({490,540,515,420})[tour.step]
        flags=flags | ImGuiWindowFlags.AlwaysAutoResize
    end
    V.push()
    I.SetNextWindowPos(math.max(0,(io.width-w)/2),math.max(0,(io.height-h)*.21),ImGuiCond.FirstUseEver)
    I.SetNextWindowSize(w,tour and 0 or h,tour and ImGuiCond.Always or ImGuiCond.FirstUseEver)
    I.SetNextWindowSizeConstraints(340,240,math.max(340,io.width),math.max(240,io.height-20))
    local visible
    s.visible,visible=I.Begin('Bidwatch###Bidwatch-'..layout,true,flags)
    if visible then
        I.PushFont(3,15)
        local width=I.GetContentRegionAvail()
        local tools=not tour and not s.p.simple and width>=885 and function() self:layoutBar(view) end
        if V.brand(tour,tour and tour.step==4,tools) then
            if tour then self:leaveTour() else s.visible=false end
        elseif tour then
            I.PushID('practice')
            self:walkthrough()
            I.PopID()
        else
            self:navigation(view,width)
            if s.message~='' then V.text(s.message,V.gold,14) end
            if s.page~='Ledger' then self.discordTab=nil end
            if s.page~='New lot' then self.plan=nil; self.dropKey=nil; self.link=nil; self.item=''; self.matches=nil end
            I.PushID(s.page)
            draw[s.page](self,view,width)
            I.PopID()
        end
        I.PopFont()
    end
    I.End()
    V.pop()
end
return UI
