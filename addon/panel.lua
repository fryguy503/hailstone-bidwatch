-- One controller owns every layout. Views only reference the selected lot ID.
local I = require('ImGui')
local E, C, P = require('engine'),require('chat'),require('profile')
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
local height={Compact=21,Normal=27,Large=35}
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
    if #s.ids>0 then
        local pending=0
        for _,id in ipairs(s.ids) do
            if s.db.lots[id].status=='review' then pending=pending+1 end
        end
        if s.live+pending>0 then
            text(('Real auctions   /   %d live   /   %d in review'):format(s.live,pending))
            if btn('Return to live') then self:leaveTour(); s.page='Live'; return end
        end
    end
    if t.step==4 then
        local a=t.db.ledger[1]
        self:heading('Practice complete')
        text(a.item..'   /   '..a.winner..'   /   '..a.cost..' DKP')
        text('Real awards appear in Ledger. This example stays out of your raid records.')
        text('Use New lot to start an auction or Bid to join one. You can replay this with /bidwatch tour.')
        if btn('Finish') then self:leaveTour() end
        if btn('Practice again',true) then self:startTour() end
        return
    end
    self:heading('Practice   /   '..t.step..' of 3   /   '..({'Pick an item','Watch the bids','Check the winner'})[t.step])
    text('This practice sends no chat and saves no awards.')
    I.Separator()
    if t.step==1 then
        self:heading('Your first auction')
        text('Pick a drop from Unrolled or type a name in New lot. Try this example from officer chat.')
        text(t.item..'   /   Unrolled')
        text('Open DKP in raid chat. The highest valid bidder pays their bid.')
        text('20 DKP minimum   /   +5 minimum raise   /   60 seconds')
        if btn('Open practice bidding') then action(t:advance()) end
    else
        self:heading('#1   '..t.item..(t.step==2 and '   /   00:45' or '   /   Closed'))
        for _,b in ipairs(E.rank(t.db,1)) do
            text(b.char..'   /   '..b.tag..'   /   '..b.amount..' DKP')
        end
        if t.step==2 then
            text('Kestrel sent !bid 1 50 MT. The next bid is at least 55 DKP. A bidder can send !pass 1 to withdraw.')
            text('The practice timer is paused. Close early to review the result.')
            if btn('Close & review') then action(t:advance()) end
        elseif E.pending(t.db,1)>0 then
            text("Check Kestrel's Main Trio claim with the guild and the bid on your DKP site. Alts also need review.")
            if btn('Verify Kestrel') then action(t:verify(true)) end
            if btn('Exclude Kestrel',true) then action(t:verify(false)) end
        else
            local winner=E.winner(t.db,1)
            text('Winner   '..winner.char..'   /   '..E.price(t.db,1)..' DKP')
            if btn('Award practice item') then action(t:advance()) end
        end
    end
    if self.tourError then text(self.tourError) end
    I.Separator()
    if t.step>1 and btn('Back') then action(t:back()) end
    if btn('Skip tour',t.step>1) then self:leaveTour() end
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
    self:heading('Loot ledger   /   Night '..s.night)
    if field(p,'label','Report heading') then s.dirty=true end
    if choose(p,'format','Format',{'Discord','Plain text','CSV','By player'}) then s.dirty=true end
    if check(p,'sessionOnly','This night only') then s.reportId=nil; self.history=1; s.dirty=true end
    if check(p,'detail','Include method and pickup status') then s.dirty=true end
    if btn('Whole tally') then s.reportId=nil end
    if self:confirm('night','Start next night',true) then
        if s:nightReset() then self.history=1 end
    end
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
    if btn('Copy report') then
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
            and not self.site:lower():find('/api/webhooks/',1,true)) then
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
            'showTimers','showCounts','compactAt','boardAt','columns','alert','focusNew','simple','quickStep','autoOpen',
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

function UI:itemPicker()
    local s=self.s
    if self.link or self.dropKey then
        self:heading(self.item)
        self:showLink(self.link)
        if btn('Change item',self.link~=nil) then self:setItem('') end
        if self.dropKey and btn('Back to Unrolled') then s.page='Unrolled'; return false end
    else
        if field(self,'item','Item name',204) then self:setItem(self.item) end
        if self.lookupError then text(self.lookupError) end
        if not self.link then
            text('Search loot, inventory or bank by name or #ID. Select a match to include its link.')
            if self.matches then
                for i,row in ipairs(self.matches) do
                    I.PushID(i)
                    local selected=btn('Use '..short(row.name,22))
                    I.SameLine()
                    self:showLink(row.link)
                    if I.GetContentRegionAvail()>500 then I.SameLine() end
                    text(row.source..'   /   #'..row.id..(row.key and '   /   drop '..row.key or ''))
                    I.PopID()
                    if selected then self:setItem(row.name,row.key,row.link); break end
                end
                if not self.link and self.item~='' then text('Name only until you select a link.') end
                if btn('Refresh items') then self.lookupAt=0 end
            end
        end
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
    self:heading('Unrolled   /   '..(p.officerChannel~='' and p.officerChannel or 'Choose a channel in Officers'))
    if check(p,'autoCollect','Collect officer item links') then s.dirty=true end
    if check(p,'skipDuplicates','Skip duplicate unrolled item IDs') then s.dirty=true end
    if btn('Channel settings') then s.page='Officers' end
    I.SameLine()
    choose(self,'inboxFilter','##drops',{'unrolled','queued','auction','awarded','released','all'},nil,123)
    local count=0
    for _,d in ipairs(s.inbox) do
        if self.inboxFilter=='all' or self.inboxFilter==d.status then
            count=count+1
            I.PushID(d.key)
            I.Separator()
            self:heading(d.item)
            self:showLink(d.link)
            text(('#%d   /   %s in %s   /   %s'):format(d.itemId,d.sender,d.channel,d.status))
            if d.status=='unrolled' then
                if btn('Bid setup') then self:prepare(d.item,d.key) end
                if btn('Queue',true) then s:enqueue(d.item,nil,d.key) end
                if btn('Release',true) then s:release(d.key,false) end
            elseif d.status=='released' then
                if btn('Restore') then s:release(d.key,true) end
            elseif d.status=='queued' then
                if btn('Open queue') then self:prepare('') end
            elseif d.lot and btn('View lot #'..d.lot) then
                if d.status=='awarded' then s.page='Ledger'; s.reportId=d.lot
                else s.selected=d.lot; self.sourceFilter='All'; s:view('desk') end
            end
            I.PopID()
        end
    end
    if count==0 then text('No items here. Each item link in your mapped officer channel creates a separate entry.') end
    text('Release sets this copy aside locally. It never sends a pass or announces a result.')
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

function UI:openLot()
    local s=self.s
    if not self.plan then self:prepare(self.item) end
    local r=self.plan
    self:heading(self.advanced and 'New lot' or 'Simple bidding')
    if not self:itemPicker() then return end
    if self.advanced then
        self:advancedLot(r)
        local compatible=simpleChannel(r) and self.lotId==0
        if btn(compatible and 'Simple bidding' or 'Reset to simple rules') then
            if not compatible then self.plan,self.lotId=E.simpleRules(),0 end
            self.advanced=false
            return
        end
        if btn('Use defaults',true) then self:prepare(self.item,self.dropKey,self.link); return end
    else
        if choose(r,'output','Bid channel',channels(s,true),nil,150) then
            r.channels={[r.output]=true}
        end
        num(r,'min','Minimum (DKP)')
        num(r,'step','Minimum raise (DKP)')
        num(r,'duration','Time (seconds)')
        text('Open DKP   /   The highest valid bidder pays their bid.')
        local bid,pass=C.words(r)
        if bid and (bid~='bid' or pass~='pass') then text('Triggers   !'..bid..'   /   !'..pass) end
        if s.p.announce then text('Automatic calls in '..r.output)
        else text('Automatic chat is off. Announce the item from Live when ready.') end
        if btn('Advanced options') then self.advanced=true; return end
    end
    I.Separator()
    local started
    if btn('Open bidding') then
        started=s:open(self.item,self.lotId~=0 and self.lotId or nil,r,self.dropKey,self.link)
    end
    if btn('Queue',true) then started=s:enqueue(self.item,r,self.dropKey,self.link) end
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

function UI:standings(l,compact)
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
        note('Sealed until close')
    end
    if n==0 then note('No eligible bids') end
    for i=1,math.min(n,compact and 2 or self.limit) do
        local b=rows[i]
        local more=s.p.showSource and '  /  '..b.channel or ''
        if s.p.showSender and b.sender~=b.char then more=more..'  /  '..b.sender end
        local score=b.score~=b.amount and ('  score %.2f'):format(b.score) or ''
        text(b.char..'  '..b.tag..'  '..(private and 'received' or tostring(b.amount)..score)..more)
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
    self:heading('#'..id..'   '..remaining(l,s))
    text('Bids   '..sources(r)..'   /   Calls   '..r.output)
    text(l.item)
    self:showLink(l.link)
    if s.p.simple and simpleChannel(r) then
        if l.status=='live' then
            local leader=s.ranked[id][1]
            local nextAmount=leader and leader.amount+r.step or r.min
            local bid,pass=C.words(r)
            text(('Next bid   %d DKP   /   !%s %d %d   /   !%s %d'):format(nextAmount,bid,id,nextAmount,pass,id))
            if not s.p.announce then note('Automatic chat off') end
        end
    elseif not compact then
        local bid,pass=C.words(r)
        text('Bid   !'..bid..' '..id..' <amount>'..(r.canPass and '   /   !'..pass..' '..id or ''))
        text(methods[r.method]..'   /   minimum '..r.min..'   /   '..(r.quiet==0 and 'Fixed' or 'Rolling'))
        if s.p.showRules then note('MT and Alt require review   /   Alt policy   '..r.alt) end
    end
    if not compact and (not s.p.simple or I.CollapsingHeader('Lot tools')) then
        if btn(s.favorites[id] and 'Unpin' or 'Pin') then s.favorites[id]=not s.favorites[id] or nil; s:refresh() end
        if btn('Intake',true) then s.page='Intake' end
    end
    if r.dual and l.status=='live' then
        if s.name:lower()==r.lead:lower() then
            if btn('Invite monitor') then s:sync('lot',id) end
            if s.ready[id] then text(s.ready[id]..' confirmed this item and its rules.')
            else text('Waiting for '..r.second..' to confirm this lot.') end
        elseif btn('Send ready') then s:sync('ready',id) end
    end
    if l.status=='live' and (not r.dual or s.name:lower()==r.lead:lower()) then
        if self:confirm('call'..id..'/'..l.round,'Announce in '..r.output) then s:call(id) end
    end
    self:standings(l,compact and l.status=='live')
    I.Separator()
    if l.status=='live' then
        if btn('+'..self.extension..'s') then s:act('extend',id,self.extension) end
        if btn('Close & review',true) then s:act('close',id) end
        if btn('Bid',true) then
            self.number,self.invitation=id,nil
            if simpleChannel(r) then
                local leader=s.ranked[id][1]
                self.amount=leader and leader.amount+r.step or r.min
            end
            s.p.outChannel=P.keys(r.channels)[1]
            if s.p.outChannel=='tell' then
                s.p.receiver=r.dual and r.lead or s.name
                s.p.witness=r.dual and r.second or ''
            end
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

function UI:live(view,width)
    local s=self.s
    if #s.ids==0 then
        self:heading('Ready for the next drop')
        text('Open a lot to track bids, or send a bid using the number announced by your raid.')
        if width<585 or (not s.p.simple and width<800) then
            if btn('New lot##empty') then self:prepare('') end
            if btn('Place a bid',true) then s.page='Bid' end
        end
        if #s.orders>0 then note(#s.orders..' queued') end
        if btn('Practice tour') then self:startTour() end
        return
    end
    local ids=s.ids
    local routes={All=true}
    for _,id in ipairs(ids) do
        for name in pairs(s.db.lots[id].rules.channels) do routes[name]=true end
    end
    if not routes[self.sourceFilter] then self.sourceFilter='All' end
    if #ids>1 then choose(self,'sourceFilter','Filter by channel',P.keys(routes),nil,140) end
    if self.sourceFilter~='All' then
        ids={}
        for _,id in ipairs(s.ids) do
            if s.db.lots[id].rules.channels[self.sourceFilter] then ids[#ids+1]=id end
        end
        if not s.db.lots[s.selected].rules.channels[self.sourceFilter] then s.selected=ids[1] end
    end
    local l=s.db.lots[s.selected]
    if view=='board' then
        local cols=math.min(s.p.columns,math.max(1,math.floor(width/260)))
        local w=math.floor((width-24)/cols)-9
        local pos=0
        for _,id in ipairs(ids) do
            local a=s.db.lots[id]
            if pos%cols~=0 then I.SameLine() end
            I.PushID(id)
            if I.BeginChild('card',w,222,true) then
                self:heading('#'..id..'   '..remaining(a,s))
                text(short(a.item,28))
                text('Bids   '..sources(a.rules))
                self:standings(a,true)
                if btn('Inspect') then s.selected=id; s:view('desk') end
                if a.status=='live' and btn('Close',true) then s.selected=id; s:act('close',id) end
                if a.status=='review' and btn('Review',true) then s.selected=id; s:view('desk') end
            end
            I.EndChild(); I.PopID()
            pos=pos+1
        end
        return
    end
    local solo=view=='desk' and s.p.simple and #ids==1
    local split=view=='desk' and width>665 and not solo
    if split then I.BeginChild('queue',230,0,true) end
    if view=='desk' and not solo then
        for _,id in ipairs(ids) do
            local a=s.db.lots[id]
            local label=(s.favorites[id] and '* ' or '')..'#'..id..' '..short(sources(a.rules),10)..' '..remaining(a,s)..' '..short(a.item,11)
            local _,picked=I.Selectable(label..'###pick'..id,s.selected==id,0,0,height[s.p.density])
            if picked then s.selected=id; l=a; self.limit=20; self.tab='Standings'; s.dirty=true end
        end
        local last=s.db.ledger[#s.db.ledger]
        if split and s.p.lastAward and last then I.Separator(); note('Last award'); text(last.item..' / '..last.winner) end
        if split then I.EndChild(); I.SameLine(); I.BeginChild('detail',0,0,false) end
    elseif #ids>1 then
        if choose(s,'selected','Lot',ids,nil,122) then l=s.db.lots[s.selected]; s.dirty=true end
    end
    I.PushID(l.id)
    self:detail(l,view=='mini')
    I.PopID()
    if split then I.EndChild() end
end

function UI:bid()
    local s,p=self.s,self.s.p
    self:heading('Send a bid   /   '..s.name)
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
    if num(self,'number','Announced lot number') then self.invitation=nil end
    if choose(p,'outChannel','Bid channel',channels(s)) then s.dirty=true; self.invitation=nil end
    if p.outChannel=='tell' then
        if field(p,'receiver','Lead officer') then s.dirty=true end
        if field(p,'witness','Second officer (optional)') then s.dirty=true end
    end
    field(self,'char','For character (blank = self)')
    if choose(p,'tag','Designation in message',tags) then s.dirty=true end
    num(self,'amount','Your offer')
    if p.quick then
        for i,step in ipairs({-p.quickStep,p.quickStep,p.quickStep*2}) do
            if btn(('%+d'):format(step),i>1) then self.amount=math.max(1,self.amount+step) end
        end
    end
    text('Check your DKP on the guild site. Officers verify MT and Alt declarations.')
    if p.dkpSite~='' then I.InputText('##site',p.dkpSite,ImGuiInputTextFlags.ReadOnly) end
    local policy=s:bidRules(self.number,self.invitation)
    local command,err=C.compose(self.number,self.amount,p.tag,self.char,policy)
    local dest=p.outChannel=='tell' and p.witness~='' and {p.receiver,p.witness} or {p.receiver}
    I.Separator()
    if command then
        for _,who in ipairs(dest) do
            local line,why=C.send(p.outChannel,command,who,s:slots()[p.outChannel])
            text(line or why)
        end
    else text(err) end
    local label=#dest==2 and 'Bid to both' or 'Send bid'
    local key=table.concat({command or '',p.outChannel,p.receiver,p.witness},' ')
    if (p.confirmBids and self:confirm(key,label)) or (not p.confirmBids and btn(label)) then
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
    if btn('Save rules') then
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
local sizes={mini={420,390},desk={844,565},board={904,625}}
function UI:navigation(view,width)
    local s=self.s
    self.layout=view
    local n=0
    for _,d in ipairs(s.inbox) do if d.status=='unrolled' then n=n+1 end end
    if s.p.simple and width>=585 then
        if btn('Live') then s.page='Live' end
        if btn('Unrolled ('..n..')',true) then self.inboxFilter='unrolled'; s.page='Unrolled' end
        if btn('New lot',true) and s.page~='New lot' then self:prepare('') end
        if btn('Bid##nav',true) then s.page='Bid' end
        I.SameLine()
        self.more='More'
        if choose(self,'more','##more',morePages,nil,99) then
            if self.more=='Practice tour' then self:startTour()
            else s.page=self.more end
        end
        I.SameLine()
        if choose(self,'layout','##layout',views,P.views,154) then s:view(self.layout) end
    else
        if choose(self,'layout','##layout',views,P.views,154) then s:view(self.layout) end
        I.SameLine()
        if width<800 then
            choose(s,'page','##page',pages,nil,126)
        else
            self:heading(s.live..' live   /   '..n..' unrolled   /   '..s.name..'   /   Night '..s.night)
            for i,page in ipairs(pages) do
                if btn(page,i>1) then s.page=page end
            end
        end
        if n>0 and s.page=='Live' and btn('Unrolled ('..n..')') then
            self.inboxFilter='unrolled'; s.page='Unrolled'
        end
    end
    I.Separator()
end

function UI:render()
    local s=self.s
    if not s.visible then return end
    local view=P.view(s.p,s.live)
    local size=sizes[view]
    I.SetNextWindowSize(size[1],size[2],ImGuiCond.FirstUseEver)
    I.SetNextWindowSizeConstraints(340,270,3200,2400)
    local visible
    s.visible,visible=I.Begin('Bidwatch###Bidwatch-'..view,true,0)
    if visible then
        local width=I.GetContentRegionAvail()
        if not self.tour then self:navigation(view,width) end
        if self.tour then
            I.PushID('practice')
            self:walkthrough()
            I.PopID()
        else
            if s.message~='' then text(s.message) end
            if s.page~='New lot' then self.plan=nil; self.dropKey=nil; self.link=nil; self.item=''; self.matches=nil end
            I.PushID(s.page)
            draw[s.page](self,view,width)
            I.PopID()
        end
    end
    I.End()
end
return UI
