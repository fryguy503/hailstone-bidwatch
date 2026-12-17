-- One controller owns every layout. Views only reference the selected lot ID.
local I = require('ImGui')
local E, C, P = require('engine'),require('chat'),require('profile')
local V=require('skin')
local Practice=require('practice')
local F,Settings=require('forms'),require('settings')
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
UI.methods,UI.hints=methods,hints
local mainTags,altTags,maTags,allTags={'Main','MT'},{'Main','MT','Alt'},{'Main','MT','MA'},{'Main','MT','MA','Alt'}
local function availableTags(r)
    if not r then return allTags end
    if E.maEnabled(r) then return r.alt=='disabled' and maTags or allTags end
    return r.alt=='disabled' and mainTags or altTags
end

local function maPolicy(r)
    if r.ma=='cap' then return 'MA cap '..r.maCap..' DKP' end
    if r.ma=='penalty' then return 'MA penalty '..r.maPenalty..'%' end
    return 'MA unrestricted'
end
local views={'desk','board','mini'}
local common={'tell','raid','group','guild','say','auction'}
local pages={'Live','Unrolled','New lot','Bid','Intake','Review','Rules','Officers','Ledger','Settings'}
local morePages={'Review','Intake','Ledger','Rules','Officers','Settings','Practice tour'}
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
local function num(t,k,label,width)
    I.SetNextItemWidth(width or 94)
    local v,changed=I.InputText(label,tostring(t[k] or 0))
    if changed and #v<=9 and v:match('^%d*$') then t[k]=tonumber(v) or 0; return true end
end
local function channels(s,public)
    local a={}
    for _,v in ipairs(common) do if not public or v~='tell' then a[#a+1]=v end end
    for _,v in ipairs(P.keys(s:slots())) do if v~=s.p.officerChannel then a[#a+1]=v end end
    return a
end
UI.channels=channels
UI.settings=Settings.open
local function remaining(l,s)
    if l.status~='live' or not s.p.showTimers then return l.status end
    local t=math.max(0,math.ceil(l.deadline-s.now))
    return ('%02d:%02d'):format(t//60,t%60)
end
function UI.new(s,host)
    return setmetatable({s=s,host=host,item='',lotId=0,number=1,amount=20,char='',sender='',
        area='Bidding',route='raid',channel='tell',slot=1,room='',officer=true,search='',label='',
        stats={name='',ep=0,gp=1,attendance=100,bonus=0,priority=0,reserve=false},
        resultChannel=s.db.rules.output, inboxFilter='unrolled',sourceFilter='All',manual={},site=s.p.dkpSite,
        tour=not s.p.tourDone and Practice.new() or nil,
        extension=s.p.extension,settingsQuery='',tag='Main',history=1,need=false,
        limit=20,filter='',tab='Standings'},UI)
end

function UI:heading(t)
    local c=V.gold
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

function UI:image(name,link)
    local items=self.s.items
    if items and items.icons then return items.icons:get(name,link,self.s.now) end
end

function UI:inspect(link)
    local s=self.s
    if not link or not s.items then return end
    if s.watch and s.watch:inspect(s.items,link) then
        s.message='Requested item display.'
    else
        local ok,why=s.items:show(link)
        s.message=ok and 'Click the item link in your local chat to inspect it.' or why
    end
end

function UI:cardItem(name,sub,link)
    if V.cardItem(name,sub,self:image(name,link),link) then self:inspect(link) end
end

function UI:smallItem(name,link,size)
    if V.smallItem(name,size,self:image(name,link),link) then self:inspect(link) end
    I.SameLine()
end

function UI:pick(l,sub,h)
    local hit,inspect=V.pick(l.id,l.item,sub,remaining(l,self.s),self.s.selected==l.id,h,
        self:image(l.item,l.link),l.link)
    if inspect then self:inspect(l.link) end
    return hit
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
            self:smallItem(a.item,a.link,24)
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
        r.quiet~=0 or r.hard~=0 or r.mainFirst or r.alt~='free' or E.maEnabled(r) or r.attendance~=0 or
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
    if not s.items then return end
    if s.items.icons and s.items.icons:poll(s.now) then s.dirty=true end
    if self.tour or not s.visible or s.p.minimized or s.page~='New lot' or self.link or self.dropKey then return end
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
                self:smallItem(row.name,row.link,31)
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

function UI:prepare(item,dropKey,link)
    self:setItem(item,dropKey,link)
    self.lotId=0
    self.lotSection='Auction'
    self.plan=P.clone(self.s.db.rules)
    self.advanced=not (self.s.p.simple and simpleChannel(self.plan))
    self.sourceFilter='All'
    self.s.page='New lot'
end

function UI:showLink(link)
    if not link or not self.s.items then return end
    local s=self.s
    local inspect=s.watch and s.watch.canInspect and select(2,s:slots())=='live'
    if btn(inspect and 'Inspect' or 'Show link') then self:inspect(link) end
end

function UI:unrolled()
    local s,p=self.s,self.s.p
    V.title('Unrolled',p.officerChannel~='' and 'Linked drops from '..p.officerChannel..'.' or 'Choose your officer channel to collect linked drops.')
    choose(self,'inboxFilter','##drops',{'unrolled','queued','auction','awarded','released','all'},nil,142)
    if btn('Channel settings',true) then self:settings('Officers','Channels') end
    local count=0
    for _,d in ipairs(s.inbox) do
        if self.inboxFilter=='all' or self.inboxFilter==d.status then
            count=count+1
            I.PushID(d.key)
            I.Separator()
            local wide=I.GetContentRegionAvail()>570
            if not wide or I.BeginChild('drop',I.GetContentRegionAvail()-350,47,false) then
                self:cardItem(d.item,d.sender..'  /  '..d.channel..'  /  #'..d.itemId,d.link)
            end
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
                if btn('Open queue',wide and d.link) then self:prepare(''); self.lotSection='Queue' end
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

local function inputGroup(caption,w,same,fn)
    if same then I.SameLine() end
    I.BeginGroup()
    F.caption(caption,w)
    fn(w)
    I.EndGroup()
end
local function numberField(t,k,caption,id,w,same)
    inputGroup(caption,w,same,function()
        local val,changed=I.InputText('##'..id,tostring(t[k] or ''))
        if changed and #val<=9 and val:match('^%d*$') then t[k]=tonumber(val) or '' end
    end)
end

-- Both editors use the same item selection. Switching sections keeps the
-- link and the specific Unrolled copy attached to this draft.
local function lotItem(ui,r)
    local w=I.GetContentRegionAvail()
    local locked=ui.link or ui.dropKey
    local wide=w>=450 and not locked
    local last=wide and math.max(165,math.floor((w-18)/3)) or w
    if locked then
        ui:cardItem(ui.item,ui.dropKey and 'From Unrolled' or 'Selected item',ui.link)
        ui:showLink(ui.link)
        if btn('Change item',ui.link~=nil) then ui:setItem('') end
        if ui.dropKey and btn('Back to Unrolled',w>=380) then ui.s.page='Unrolled'; return false end
    else
        I.BeginGroup()
        if F.field(ui,'item','Item name',wide and w-last-9 or w) then ui:setItem(ui.item) end
        I.EndGroup()
    end
    if wide then I.SameLine() end
    I.BeginGroup()
    if ui.advanced then
        F.number(ui,'lotId','Lot number (0 = next)',last)
    elseif F.choose(r,'output','Bid channel',channels(ui.s,true),nil,last) then
        r.channels={[r.output]=true}
    end
    I.EndGroup()
    if not locked then ui:suggestions() end
    return true
end

local function lotChannels(s,r)
    F.section('Accept bids from')
    if E.kind(r.method)=='private' or r.dual then
        F.hint('Private tells')
    else
        F.sources(r.channels,channels(s))
    end
    F.choose(r,'output','Announce in',channels(s,true))
    F.section('Trigger words for this lot')
    F.grid(2,function(i,w)
        if i==1 then F.field(r,'bidWord','Bid word',w)
        else F.field(r,'passWord','Pass word',w) end
    end)
    local bid,pass,why=C.words(r)
    if bid then
        F.hint('Use !'..bid..' to bid'..(r.canPass and ' and !'..pass..' to withdraw.' or '. Passing is disabled.'))
    else V.text(why,V.gold) end
end

local function lotTiming(r)
    F.section('Closing time','All times are in seconds. Zero turns off the quiet period or hard stop.')
    F.grid(3,function(i,w)
        if i==1 then F.number(r,'duration','Opening time (s)',w)
        elseif i==2 then F.number(r,'quiet','Quiet period',w)
        else F.number(r,'hard','Hard stop',w) end
    end,120)
    if r.hard>0 and r.hard<r.duration then
        V.text('The hard stop must cover the opening time.',V.gold)
    elseif r.quiet==0 then
        F.hint('Fixed timer. New bids leave the deadline unchanged.')
    else
        F.hint('Each valid bid keeps the lot open for '..r.quiet..' more seconds, up to the hard stop if set.')
    end
    F.section('Countdown calls')
    F.check(r,'announce','Generate timer calls')
    if r.announce then
        F.hint(#r.warnings>0 and 'Calls at '..table.concat(r.warnings,', ')..' seconds left.' or 'No countdown times set.')
        F.check(r,'repeatWarnings','Repeat calls after extensions')
        F.check(r,'announceExtension','Announce extra time')
        F.check(r,'announceClose','Announce closing')
    end
end

function UI:advancedLot(r)
    local s=self.s
    if self.lotSection=='Channels' then lotChannels(s,r); return true end
    if self.lotSection=='Timing' then lotTiming(r); return true end
    if not lotItem(self,r) then return false end
    F.grid(2,function(i,w)
        if i==1 then F.method(r,'Lot method',methods,w)
        else F.choose(r,'output','Announce in',channels(s,true),nil,w) end
    end)
    local kind=E.kind(r.method)
    local step=kind=='public' and r.raise~='match'
    F.grid(step and 3 or 2,function(i,w)
        if i==1 then F.number(r,'min','Minimum / cost',w)
        elseif i==2 and step then F.number(r,'step',r.raise=='percent' and 'Increase (%)' or 'Minimum raise',w)
        else F.number(r,'duration','Opening time (s)',w) end
    end,137)
    if r.method=='hardreserve' then F.field(r,'recipient','Reserved character') end
    if kind=='roll' or r.method=='dkproll' then F.number(r,'rollMax','Roll ceiling') end
    F.review(r)
    if r.dual then
        F.grid(2,function(i,w)
            if i==1 then F.field(r,'lead','Lead officer',w)
            else F.field(r,'second','Second officer',w) end
        end)
        F.hint('Send bids to both officers. Set the officer channel in Settings before opening.')
    elseif kind=='private' then F.hint('Private tells') end
    if I.CollapsingHeader('Bid designations') then F.designations(r) end
    if self.lotId~=0 then F.hint('Queued items receive a number when they start.') end
    return true
end

function UI:simpleForm(r)
    if not lotItem(self,r) then return false end
    local col=math.floor((I.GetContentRegionAvail()-18)/3)
    numberField(r,'min','Min. DKP','Minimum (DKP)',col)
    numberField(r,'step','Min. raise','Minimum raise (DKP)',col,true)
    numberField(r,'duration','Time (sec)','Time (seconds)',col,true)
    F.hint('Open DKP. The highest valid bidder pays their bid.')
    local bid,pass=C.words(r)
    if bid and (bid~='bid' or pass~='pass') then text('Triggers   !'..bid..'   /   !'..pass) end
    return true
end

local function lotSummary(ui,r,wide)
    local s=ui.s
    if wide then
        F.section('This lot only')
        if ui.item=='' or ui.lookupAt then
            V.cardItem(ui.item~='' and ui.item or 'Choose an item',methods[r.method])
        else ui:cardItem(ui.item,methods[r.method],ui.link) end
        F.hint(hints[r.method])
        V.total('Opening time',r.duration..'s')
        V.total('Quiet period',r.quiet==0 and 'Off' or r.quiet..'s')
        if E.maEnabled(r) then V.total('Bid priority',F.priority(r)) end
        F.section('Chat')
    end
    if wide or ui.advanced then
        local src=sources(r)
        text('Bids in '..(src~='' and src or 'no channels')..'   /   Calls in '..r.output)
        if E.maEnabled(r) then F.hint(maPolicy(r)..(wide and '' or '   /   '..F.priority(r))) end
        if next(r.routes) then F.hint('Channel overrides still apply.') end
    end
    if not s.p.announce then F.hint('Automatic chat is off. Announce the item from Live when ready.')
    elseif r.dual and s.name:lower()~=r.lead:lower() then F.hint('Only the lead officer can announce this lot.')
    else V.text('Automatic opening call in '..r.output,V.gold) end
end

local function lotQueue(ui)
    local s=ui.s
    F.section('Queued items','Each item keeps the auction rules saved with it.')
    for i,q in ipairs(s.orders) do
        I.PushID(i)
        local item,rule
        if type(q)=='string' then item,rule=q,s.db.rules else item,rule=q.item,q.rules end
        local details=methods[rule.method]..'   /   '..sources(rule)..'   /   '..rule.output..' calls'
        local link=type(q)=='table' and q.link or nil
        if #s.orders>8 then
            ui:smallItem(item,link,24)
            V.text(i..'   '..item,V.ink,16)
            F.hint(details)
        else ui:cardItem(item,i..'   /   '..details,link) end
        local done=false
        if V.button('Start','primary') then done=s:dequeue(i,true); ui.sourceFilter='All' end
        if btn('Remove',true) then done=s:dequeue(i,false) end
        if i>1 and btn('Up',true) then s.orders[i-1],s.orders[i]=q,s.orders[i-1]; s.dirty=true; done=true end
        if type(q)=='table' and q.link then
            if I.GetContentRegionAvail()>=340 then I.SameLine() end
            ui:showLink(q.link)
        end
        I.PopID()
        if done then break end
        if i<#s.orders then I.Separator() end
    end
end

local function lotTabs(ui,w)
    local count=#ui.s.orders
    local queue='Queue ('..count..')'
    if not ui.lotSection or (ui.lotSection=='Queue' and count==0) then ui.lotSection='Auction' end
    V.text(ui.advanced and 'New lot' or 'Simple bidding',V.ink,21)
    if not ui.advanced then
        if count>0 and ui.lotSection~='Queue' then
            I.SameLine(); V.alignRight(108)
            if V.button(queue,nil,108) then ui.lotSection='Queue' end
        end
        return
    end
    local tabs={'Auction','Channels','Timing'}
    if count>0 then tabs[4]='Queue' end
    I.SameLine()
    if w<510 then
        local span=math.min(190,w-106)
        V.alignRight(span)
        choose(ui,'lotSection','##Lot section',tabs,{Queue=queue},span)
    else
        V.alignRight(#tabs*100-9)
        for i,key in ipairs(tabs) do
            if i>1 then I.SameLine() end
            if V.button(key=='Queue' and queue or key,ui.lotSection==key and 'selected' or 'tab',91) then
                ui.lotSection=key
            end
        end
    end
end

function UI:openLot()
    local s=self.s
    if not self.plan then self:prepare(self.item) end
    local r=self.plan
    local w=I.GetContentRegionAvail()
    lotTabs(self,w)
    if self.lotSection=='Queue' then
        if I.BeginChild('lotQueue',0,-47,true) then lotQueue(self) end
        I.EndChild()
        if V.button('Return to setup','primary') then self.lotSection='Auction' end
        return
    end

    -- Reserve the action row even when search results or channel lists grow.
    local wide=w>=810
    local stack=w<(self.advanced and 550 or 410)
    local bottom=stack and -90 or -50
    local ok=true
    local id=self.advanced and self.lotSection or 'simple'
    if I.BeginChild('lotEditor-'..id,wide and w-287 or 0,bottom,true) then
        if self.advanced then ok=self:advancedLot(r) else ok=self:simpleForm(r) end
        if ok and not wide then
            if self.advanced then F.section('This lot only') end
            lotSummary(self,r,false)
        end
    end
    I.EndChild()
    if not ok then return end
    if wide then
        I.SameLine()
        if I.BeginChild('lotSummary',0,bottom,true) then lotSummary(self,r,true) end
        I.EndChild()
    end

    if self.advanced then
        local compatible=simpleChannel(r) and self.lotId==0
        if btn(compatible and 'Simple bidding' or 'Reset to simple rules') then
            if not compatible then self.plan,self.lotId=E.simpleRules(),0 end
            self.advanced,self.lotSection=false,'Auction'
            return
        end
        if btn('Use defaults',true) then self:prepare(self.item,self.dropKey,self.link); return end
    elseif V.button('Advanced options','quiet') then
        for _,k in ipairs({'min','step','duration'}) do if r[k]=='' then r[k]=0 end end
        self.advanced=true
        return
    end
    if not stack then I.SameLine() end
    V.alignRight(237)
    local started
    if V.button('Queue',nil,80,37) and s:enqueue(self.item,r,self.dropKey,self.link) then
        self:prepare('')
        self.lotSection='Queue'
        return
    end
    I.SameLine()
    if V.button('Open bidding','primary',148,37) then
        started=s:open(self.item,self.lotId~=0 and self.lotId or nil,r,self.dropKey,self.link)
    end
    if started then self:setItem(''); self.lotId=0; self.plan=nil; self.sourceFilter='All' end
end

-- Cache the formatted history until the newest entry or sealed state changes.
local function lateHistory(s,l,private)
    local cached=s.viewCache.late
    local latest=l.late[#l.late]
    if cached and cached.latest==latest and cached.private==private then return cached end
    cached={latest=latest,private=private}
    for i=#l.late,1,-1 do
        local e=l.late[i]
        local who=e.sender
        if e.char and e.char~=who then who=who..' for '..e.char end
        local via=e.tag and e.tag..' via '..e.channel or 'unverified'
        cached[#cached+1]=('%s   %s   %s   %s   /   Round %d +%.1fs'):format(
            e.action,who,via,private and 'sealed' or e.amount,e.round,e.delay)
    end
    s.viewCache.late=cached
    return cached
end

function UI:standings(l,compact,board)
    local s=self.s
    local private=l.status=='live' and (l.rules.dual or E.kind(l.rules.method)=='private')
    local rows=s.ranked[l.id] or {}
    local n=#rows
    if not compact then
        choose(self,'tab','##standings',{'Standings','History','Lot rules'},nil,146)
        if s.p.showCounts then I.SameLine(); note(n..' active bids') end
        if l.late then note(#l.late..' late in History (excluded)') end
        if self.tab=='Lot rules' then
            local r=l.rules
            text(hints[r.method])
            text(('Minimum %d   /   %s raise %d   /   %ds + %ds quiet'):format(r.min,r.raise,r.step,r.duration,r.quiet))
            text('Sources   '..table.concat(P.keys(r.channels),', '))
            text('Alts   '..r.alt..'   /   Pass   '..(r.canPass and 'allowed' or 'locked after bidding'))
            if E.maEnabled(r) then text(maPolicy(r)..'   /   '..F.priority(r)) end
            text('Officer policy   '..C.digest(P.encode(r)))
            return
        elseif self.tab=='History' then
            if l.late then
                self:heading('Late entries   /   Excluded from results')
                for _,line in ipairs(lateHistory(s,l,private)) do text(line) end
                self:heading('Lot activity')
            end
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
    if V.hero(l.item,sub,remaining(l,s),false,false,self:image(l.item,l.link),l.link) then self:inspect(l.link) end
    V.clock(l,s)
    if not simple then
        text('Bids   '..sources(r)..'   /   Calls   '..r.output)
        if not compact then
            local bid,pass=C.words(r)
            V.text('Min '..r.min..'   /   '..(r.quiet==0 and 'Fixed' or 'Rolling')..' '..r.duration..'s'..
                (r.quiet>0 and ' + '..r.quiet..'s quiet' or '')..'   /   !'..bid..' '..id..' <amount>'..
                (r.canPass and '   /   !'..pass..' '..id or ''),V.dim,14)
            if s.p.showRules then
                local priority=E.maEnabled(r) and F.priority(r)..'   /   '..maPolicy(r) or 'Officer review for MT and Alt'
                V.text(priority..'   /   Alt policy   '..r.alt,V.gold,14)
            end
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
        if btn('+'..s.p.extension..'s') then s:act('extend',id,s.p.extension) end
        if btn('Close & review',true) then s:act('close',id) end
        if not r.dual or s.name:lower()==r.lead:lower() then
            if self:confirm('call'..id..'/'..l.round,'Announce in '..r.output,wide) then s:call(id) end
        end
        if E.kind(r.method)~='roll' then
            if wide or I.GetContentRegionAvail()>=320 then I.SameLine() end
            V.alignRight(79)
            if V.button('Bid','primary',79) then
                self:fillLot(l)
                s.page='Bid'
            end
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
            self:cardItem(a.item,methods[r.method]..'  /  '..sources(r),a.link)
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
                if btn('+'..s.p.extension..'s',true) then s:act('extend',id,s.p.extension) end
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
        if not wide or I.BeginChild('queueItem',I.GetContentRegionAvail()-160,48,false) then
            self:cardItem(item,'Queued  /  '..sources(r)..'  /  '..methods[r.method]..'  /  Min '..r.min,
                type(q)=='table' and q.link or nil)
        end
        if wide then I.EndChild(); I.SameLine() end
        local started=V.button('Open bidding',nil,150,37) and s:dequeue(i,true)
        I.PopID()
        if started then self.sourceFilter='All'; break end
    end
end

-- The wide mini layout keeps the officer's selection separate from a
-- bidder's outgoing form. Only an explicit selection changes its destination.
local function exceedsCap(r,tag,amount)
    if amount and r.method~='platinum' then
        local cap=tag=='MA' and r.ma=='cap' and r.maCap or tag=='Alt' and r.alt=='cap' and r.cap
        if cap and amount>cap then return cap end
    end
end

local function suggestedOffer(s,l)
    local floor=E.nextOffer(l,s.p.outChannel,s.name,s.p.tag)
    if exceedsCap(l.rules,s.p.tag,floor) then return 0 end
    return floor or l.rules.min
end

function UI:fillLot(l)
    local s,r=self.s,l.rules
    self.number,self.invitation,self.manualBid,self.char=l.id,nil,nil,''
    local mine=l.bids[s.name:lower()]
    if mine then
        s.p.outChannel,s.p.tag=mine.channel,mine.tag
        if mine.char:lower()~=s.name:lower() then self.char=mine.char end
    else
        s.p.outChannel=P.keys(r.channels)[1]
    end
    self.amount=suggestedOffer(s,l)
    self.suggested=self.amount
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
            if self:pick(l,sub,58) then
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
                if btn('+'..s.p.extension..'s',true) then s:act('extend',l.id,s.p.extension) end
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
            local picked=self:pick(a,sub,height[s.p.density])
            if picked then s.selected=id; l=a; self.limit=20; self.tab='Standings'; s.dirty=true end
        end
        local last=s.db.ledger[#s.db.ledger]
        if split and s.p.lastAward and last then
            I.Separator();note('LAST AWARD');self:cardItem(last.item,last.winner..'  /  '..last.cost..' '..last.currency,last.link)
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
            self:smallItem(v.item,v.link,30)
            if btn('Fill##invite'..i) then
                self.number,self.amount,self.invitation=v.id,v.amount,v
                self.char,self.suggested,self.manualBid='',v.amount,nil
                p.tag='Main'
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
        self:cardItem(self.invitation.item,'Lot #'..self.invitation.id..'  /  '..self.invitation.channel..'  /  '..self.invitation.name,self.invitation.link)
    elseif lot then
        self:cardItem(lot.item,'Lot #'..lot.id..'  /  '..sources(lot.rules)..'  /  '..remaining(lot,s),lot.link)
    end
    local half=math.floor((I.GetContentRegionAvail()-9)/2)
    inputGroup('Lot number',half,false,function(size)
        if num(self,'number','##Announced lot number',size) then self.invitation,self.suggested,self.manualBid=nil,nil,true end
    end)
    inputGroup('Bid channel',half,true,function(size)
        if choose(p,'outChannel','##Bid channel',channels(s),nil,size) then s.dirty=true; self.invitation=nil end
    end)
    local policy=s:bidRules(self.number,self.invitation)
    lot=s.db.lots[self.number]
    if self.invitation or not lot or lot.status~='live' then lot=nil end
    if lot and E.kind(lot.rules.method)=='roll' then
        V.text('Roll in game with /random 0 '..lot.rules.rollMax,V.gold)
        F.hint('Check the server result and confirm the declaration in Intake.')
        if btn('Open Intake') then s.selected,s.page=lot.id,'Intake' end
        return
    end
    if p.outChannel=='tell' then
        if field(p,'receiver','Lead officer') then s.dirty=true end
        if field(p,'witness','Second officer (optional)') then s.dirty=true end
    end
    inputGroup('Your offer',half,false,function()
        I.SetNextItemWidth(half)
        local value,changed=I.InputText('##Your offer',self.amount==0 and '' or tostring(self.amount))
        if changed and #value<=9 and value:match('^%d*$') then self.amount=tonumber(value) or 0; self.manualBid=true; self.suggested=nil end
    end)
    inputGroup('Designation',half,true,function(size)
        if choose(p,'tag','##Designation in message',availableTags(policy.id==self.number and policy),nil,size) then
            s.dirty=true
            if lot and self.suggested==self.amount then
                self.amount=suggestedOffer(s,lot)
                self.suggested=self.amount
            elseif self.invitation and self.suggested==self.amount and E.kind(self.invitation.method)=='public' then
                -- Announcements quote the Main floor only. Other tiers can be much lower.
                self.amount=(p.tag=='MA' or p.tag=='Alt') and 0 or self.invitation.amount
                self.suggested=self.amount
            end
        end
    end)
    inputGroup('For character (blank = self)',wide and half or I.GetContentRegionAvail(),false,function(size)
        field(self,'char','##For character (blank = self)',size)
    end)
    if p.quick then
        for i,step in ipairs({-p.quickStep,p.quickStep,p.quickStep*2}) do
            if btn(('%+d'):format(step),i>1) then self.amount=math.max(1,self.amount+step); self.suggested=nil end
        end
    end
    if lot and lot.rules.channels[p.outChannel] and E.kind(lot.rules.method)=='public' then
        local cache=s.viewCache.nextOffer
        if not cache or cache.id~=lot.id or cache.channel~=p.outChannel or cache.tag~=p.tag then
            cache={id=lot.id,channel=p.outChannel,tag=p.tag,floor=E.nextOffer(lot,p.outChannel,s.name,p.tag)}
            s.viewCache.nextOffer=cache
        end
        local floor,r=cache.floor,lot.rules
        local cap=exceedsCap(r,p.tag,floor)
        if cap then
            F.hint('The next '..p.tag..' bid of '..floor..' exceeds the '..cap..' DKP cap.')
        elseif floor and V.button('Use next '..p.tag..' bid   '..floor,'quiet') then
            self.amount,self.suggested=floor,floor
        end
    end
    V.text('Check DKP on your guild site. Officers verify declared characters.',V.dim,14)
    if p.dkpSite~='' then I.InputText('##site',p.dkpSite,ImGuiInputTextFlags.ReadOnly) end
    local command,err=C.compose(self.number,self.amount,p.tag,self.char,policy)
    local dest=p.outChannel=='tell' and p.witness~='' and {p.receiver,p.witness} or {p.receiver}
    local direct=lot and lot.rules.channels.tell and p.outChannel=='tell' and not lot.rules.dual
        and p.witness=='' and p.receiver:lower()==s.name:lower()
    I.Separator()
    if direct then
        V.text('Record directly for '..s.name..'. No tell will be sent.',V.gold,14)
        if not command then text(err) end
    elseif command then
        for _,who in ipairs(dest) do
            local line,why=C.send(p.outChannel,command,who,s:slots()[p.outChannel])
            V.text(line or why,V.gold)
        end
        if lot and p.outChannel~='tell' and lot.rules.channels[p.outChannel] then
            F.hint('Bidwatch checks your bid when it appears in '..p.outChannel..' chat. Check the standings after sending.')
        elseif lot and lot.rules.dual then
            F.hint('Verify both receipts. If the server blocks your own tell, use Intake to record your copy.')
        end
    else text(err) end
    local function submit(pass)
        if direct then
            local raid,zone,distance=self.host.locate(s.name)
            s:bid({id=lot.id,channel='tell',sender=s.name,amount=self.amount,tag=p.tag,char=self.char,
                inRaid=raid,inZone=zone,distance=distance,pass=pass})
        elseif pass then s:submit(self.number,nil,nil,nil,p.outChannel,p.receiver,p.witness,self.invitation)
        else s:submit(self.number,self.amount,p.tag,self.char,p.outChannel,p.receiver,p.witness,self.invitation) end
    end
    local label=direct and 'Record my bid' or #dest==2 and 'Bid to both' or 'Send bid'
    local key=table.concat({command or '',p.outChannel,p.receiver,p.witness},' ')
    if (p.confirmBids and self:confirm(key,label)) or (not p.confirmBids and V.button(label,'primary',131,36)) then
        if command then submit(false)
        else s.message=err end
    end
    local passLabel=direct and 'Record my pass' or 'Pass'
    if (p.confirmPass and self:confirm('pass'..self.number..key,passLabel,true)) or
        (not p.confirmPass and btn(passLabel,true)) then
        submit(true)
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
    text('Pass withdraws the current offer, subject to the lot rules.'..(#dest==2 and ' Verify both tells in chat.' or ''))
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
    if btn('Use my name',I.GetContentRegionAvail()>=390) then self.sender,self.char=s.name,'' end
    field(self,'char','Recipient (blank = sender)')
    choose(self,'tag','Declared as',availableTags(l.rules))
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

local draw={Live=UI.live,['New lot']=UI.openLot,Bid=UI.bid,Intake=UI.intake,
    Review=UI.review,Unrolled=UI.unrolled,Ledger=UI.ledger}
local sizes={paired={992,749},mini={488,513},desk={665,552},board={992,652},tour={665,515},
    wide={992,716},settings={970,734}}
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
        if page=='Ledger' then
            on=on and (sub=='Discord')==(self.discordTab==true)
        end
        if i>1 then I.SameLine() end
        local label=page=='Unrolled' and ('Unrolled '..n) or name
        if width>=915 then label=tab[4]..'  '..label end
        if V.button(label..'##page'..i,on and 'selected' or 'tab') then
            if not self:settings(page,sub) then s.page=page end
            self.discordTab=sub=='Discord'
            if page=='Unrolled' then self.inboxFilter='unrolled' end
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
            if self.more=='Practice tour' then self:startTour()
            elseif not self:settings(self.more) then s.page=self.more end
        end
        I.SameLine()
        V.alignRight(152)
        if choose(self,'layout','##layout',views,P.views,152) then s:view(self.layout) end
    elseif width>=885 then
        self:tabs(n,width)
    else
        if choose(self,'layout','##layout',views,P.views,149) then s:view(self.layout) end
        I.SameLine()
        self.nextPage=s.page
        if choose(self,'nextPage','##page',pages,nil,123) and not self:settings(self.nextPage) then s.page=self.nextPage end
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
    V.alignRight(284)
    if V.button('Settings##head',nil,88) then self:settings('Settings') end
    I.SameLine()
    if V.button('New lot##head','primary',99) and s.page~='New lot' then self:prepare('') end
end

-- A separate ImGui window remembers the bar's position without moving or
-- resizing the page underneath. Keep the page's form and selection intact.
function UI:strip()
    local s=self.s
    local io=I.GetIO()
    local w=math.min(530,io.width-16)
    V.push(s.p.theme)
    I.PushStyleVar(ImGuiStyleVar.WindowPadding,11,10)
    I.SetNextWindowPos((io.width-w)/2,math.min(68,io.height-54),ImGuiCond.FirstUseEver)
    I.SetNextWindowSize(w,54,ImGuiCond.Always)
    local flags=ImGuiWindowFlags
    local open,visible=I.Begin('Bidwatch###Bidwatch-minimized',true,
        flags.NoTitleBar | flags.NoResize | flags.NoScrollbar | flags.NoScrollWithMouse)
    local restore=false
    if visible then
        -- refresh() resets the view cache on each auction change. Countdown
        -- ticks alone need neither a sort nor a scan of the night's lots.
        local cache=s.viewCache
        if not cache.reviews then
            local nextLot,reviews=nil,0
            for _,id in ipairs(s.ids) do
                local l=s.db.lots[id]
                if l.status=='live' and (not nextLot or l.deadline<nextLot.deadline or
                    (l.deadline==nextLot.deadline and id<nextLot.id)) then
                    nextLot=l
                elseif l.status=='review' then reviews=reviews+1 end
            end
            cache.nextLot,cache.reviews=nextLot,reviews
        end
        local l=cache.nextLot
        I.PushFont(3,15)
        local hide,expand=V.strip(s,l,cache.reviews,l and self:image(l.item,l.link))
        I.PopFont()
        if hide then open=false end
        restore=expand
    end
    I.End()
    I.PopStyleVar()
    V.pop()
    return open,not restore
end

function UI:render()
    local s=self.s
    if s.p.minimized then return self:strip() end
    local view=P.view(s.p,s.live)
    local layout=self.tour and 'tour' or (view=='desk' and (not s.p.simple or #s.ids>1) and 'wide' or view)
    if layout=='mini' and not s.p.simple then layout='paired' end
    local configuring=not self.tour and Settings.is(s.page)
    if configuring then layout='settings' end
    local size=sizes[layout]
    local io=I.GetIO()
    local w,h=math.min(size[1],io.width-24),math.min(size[2],io.height-48)
    local flags=ImGuiWindowFlags.NoTitleBar
    local tour=self.tour
    if tour then
        h=({490,540,515,420})[tour.step]
        flags=flags | ImGuiWindowFlags.AlwaysAutoResize
    end
    V.push(s.p.theme)
    I.SetNextWindowPos(math.max(0,(io.width-w)/2),math.max(0,(io.height-h)*.21),ImGuiCond.FirstUseEver)
    I.SetNextWindowSize(w,tour and 0 or h,tour and ImGuiCond.Always or ImGuiCond.FirstUseEver)
    I.SetNextWindowSizeConstraints(340,240,math.max(340,io.width),math.max(240,io.height-20))
    local open,visible=I.Begin('Bidwatch###Bidwatch-'..layout,true,flags)
    local minimize=false
    if visible then
        I.PushFont(3,15)
        local width=I.GetContentRegionAvail()
        local tools=not tour and not s.p.simple and width>=885 and function() self:layoutBar(view) end
        if configuring then
            minimize=Settings.draw(self,width)
        else
            local exit
            exit,minimize=V.brand(tour,tour and tour.step==4,tools,not tour and function() self:settings('Settings') end)
            if exit then
                if tour then self:leaveTour() else open=false end
            elseif tour then
                I.PushID('practice')
                self:walkthrough()
                I.PopID()
            else
                self:navigation(view,width)
                if not Settings.is(s.page) then self:body(view,width) end
            end
        end
        I.PopFont()
    end
    I.End()
    V.pop()
    return open,minimize
end

function UI:body(view,width)
    local s=self.s
    if s.message~='' then V.text(s.message,V.gold,14) end
    if s.page~='Ledger' then self.discordTab=nil end
    if s.page~='New lot' then self.plan=nil; self.dropKey=nil; self.link=nil; self.item=''; self.matches=nil end
    I.PushID(s.page)
    draw[s.page](self,view,width)
    I.PopID()
end
return UI
