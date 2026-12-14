-- One controller owns every layout. Views only reference the selected lot ID.
local I = require('ImGui')
local E, C, P = require('engine'),require('chat'),require('profile')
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
    fixed='Highest available balance wins and pays the minimum.',
    percent='Highest available balance wins. Charge a percentage, rounded up, with the minimum as a floor.',
    attendance='Rank by available DKP multiplied by attendance. Charge the minimum.',
    epgp='Highest effort / gear ratio wins. Add the minimum to gear points.',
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
local pages={'Live','New lot','Bid','Intake','Rules','Roster','Officers','Ledger','My view'}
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
local function channels(p,public)
    local a={}
    for _,v in ipairs(common) do if not public or v~='tell' then a[#a+1]=v end end
    for _,v in ipairs(P.keys(p.slots)) do if v~=p.officerChannel then a[#a+1]=v end end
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
        roster={owner='',mains='',alts='',balance=0,ep=0,gp=1,attendance=100,bonus=0,priority=0,reserve=false},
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

function UI:officers()
    local s,r,p=self.s,self.s.draft,self.s.p
    self:heading('My chat channels')
    text('Join the channel in game first. Verify its number before using it. Channel numbers are local.')
    field(self,'room','Channel name')
    num(self,'slot','Local slot (1-10)')
    check(self,'officer','Use for officer communication')
    if btn('Save mapping') then s:channel(self.room,self.slot,self.officer) end
    for _,name in ipairs(P.keys(p.slots)) do
        text('/'..p.slots[name]..'   '..name..(p.officerChannel==name and '   (officers)' or ''))
        I.SameLine()
        if btn('Forget##'..name) then
            p.slots[name]=nil
            if p.officerChannel==name then p.officerChannel='';s.parts={};s.proposal=nil end
            s.queue={};s.dirty=true
        end
    end
    I.Separator()
    self:heading('Officer pair')
    if check(r,'dual','Require two independent tell records and approvals') and r.dual then r.channels={tell=true} end
    field(r,'lead','Lead')
    field(r,'second','Second officer')
    text('Each bidder sends to both officers. The underlying tells remain readable. Verify the sender and records privately.')
    if btn('Save pair & draft rules') then s:rules(r) end
    if btn('Propose saved rules') then s:sync('rules') end
    I.SameLine(); note('Policy '..C.digest(P.encode(s.db.rules)))
    if s.proposal then
        self:heading('Proposal from '..s.proposal.from)
        for _,change in ipairs(s.proposal.diff) do text(change) end
        if #s.proposal.diff==0 then text('All saved rules match.') end
        if btn('Apply to future lots') and s:accept('rules') then self.warnings=table.concat(s.draft.warnings,',') end
        if btn('Decline',true) then s.proposal=nil end
    end
    if s.invite then
        local v=s.invite
        text(v.from..' wants a second monitor for #'..v.id..' '..v.item)
        if btn('Start independent record') then s:accept('lot') end
        if btn('Dismiss',true) then s.invite=nil end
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
    if selected and not selected.picked and btn('Mark picked up') then selected.picked=true; s.dirty=true end
    local report,n=P.report(s.db,p,s.reportId,s.night)
    if n==0 then text('Confirm an award to add it to the ledger.'); return end
    I.Separator()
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
    text('These preferences stay on this character. Manual layout selection turns off automatic switching.')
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
    edit(check,'showRules','Show Main Trio and Alt rules')
    edit(check,'showOwner','Show account owners')
    edit(check,'showSource','Show bid channels')
    edit(check,'showTimers','Show countdowns')
    edit(check,'showCounts','Display bid counts')
    edit(check,'focusNew','Select lots with new bids or time warnings')
    edit(check,'hideClosed','Hide cancelled and awarded lots')
    edit(check,'autoOpen','Show window on launch')
    edit(check,'simple','Use compact navigation in all views')
    if btn('Lead preset') then
        p.view,p.start,p.simple,p.compactAt,p.boardAt,p.showOwner='desk','desk',false,0,3,true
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
        for _,k in ipairs({'view','start','theme','density','sort','hideClosed','showOwner','showSource',
            'showTimers','showCounts','compactAt','boardAt','columns','alert','focusNew','simple','quickStep','autoOpen',
            'confirmBids','confirmPass','pinnedOnly','quick','showIncoming','alertNew','lastAward','showRules'}) do
            p[k]=defaults[k]
        end
        s:refresh()
    end
end

function UI:openLot()
    local s=self.s
    field(self,'item','Item name',255)
    num(self,'lotId','Lot number (0 = next)')
    local r=s.db.rules
    text(methods[r.method]..'   /   minimum '..r.min..'   /   '..r.duration..'s')
    text(r.quiet==0 and 'Fixed deadline' or ('Allow '..r.quiet..'s after the last valid bid'))
    if r.dual then text('Private tells to '..r.lead..' and '..r.second) end
    if btn('Open bidding') then
        if s:open(self.host.plain(self.item),self.lotId~=0 and self.lotId or nil) then self.item=''; self.lotId=0 end
    end
    if btn('Queue',true) then
        if self.item:match('%S') and #s.orders<50 then
            s.orders[#s.orders+1]=self.host.plain(self.item)
            self.item=''; s.dirty=true
        else s.message='Enter an item. Queue limit is 50.' end
    end
    if btn('Edit defaults',true) then s.page='Rules' end
    I.Separator()
    self:heading('Up next   /   '..#s.orders)
    text('Queued items use the defaults in effect when you open them.')
    for i,item in ipairs(s.orders) do
        I.PushID(i)
        local remove=false
        if btn('Start') then remove=s:open(item)~=nil end
        if btn('Remove',true) then remove=true end
        if i>1 and btn('Up',true) then s.orders[i-1],s.orders[i]=item,s.orders[i-1]; s.dirty=true end
        I.SameLine(); text(item)
        I.PopID()
        if remove then table.remove(s.orders,i); s.dirty=true; break end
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
        if s.p.showOwner and b.owner~=b.char then more=more..'  /  '..b.owner end
        local score=b.score~=b.amount and ('  score %.2f'):format(b.score) or ''
        text(b.char..'  '..b.tag..'  '..(private and 'received' or tostring(b.amount)..score)..more)
    end
    if not compact and n>self.limit and btn('More bids') then self.limit=self.limit+20 end
end

function UI:compare(l)
    local s,id=self.s,l.id
    if self.reviewLot~=l or self.reviewRound~=l.round or self.choice~=l.resolved then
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
    text(l.item)
    if not compact then
        text(methods[r.method]..'   /   minimum '..r.min..'   /   '..(r.quiet==0 and 'Fixed' or 'Rolling'))
        if s.p.showRules then note((r.trio and 'Main Trio' or 'Main')..'   /   Alt '..r.alt) end
        if btn(s.favorites[id] and 'Unpin' or 'Pin') then s.favorites[id]=not s.favorites[id] or nil; s:refresh() end
        if btn('Intake',true) then s.page='Intake' end
        if r.dual and l.status=='live' and btn('Invite monitor',true) then s:sync('lot',id) end
    end
    self:standings(l,compact and l.status=='live')
    I.Separator()
    if l.status=='live' then
        if btn('+'..self.extension..'s') then s:act('extend',id,self.extension) end
        if btn('Close & review',true) then s:act('close',id) end
        if btn('Bid',true) then self.number=id; s.page='Bid' end
    elseif l.status=='review' then
        for _,b in ipairs(E.ties(s.db,id)) do
            if btn('Choose '..b.char) then s:act('resolve',id,b.char) end
        end
        local winner=E.winner(s.db,id)
        if winner then
            self:heading(('Award   %s   /   %d %s'):format(winner.char,E.price(s.db,id),winner.currency))
            if r.dual then self:compare(l) end
            if self:confirm('award'..id,'Award') then s:act('award',id) end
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
        if btn('New lot##empty') then s.page='New lot' end
        if btn('Place a bid',true) then s.page='Bid' end
        if #s.orders>0 then note(#s.orders..' queued') end
        return
    end
    local l=s.db.lots[s.selected]
    if view=='board' then
        local cols=math.min(s.p.columns,math.max(1,math.floor(width/260)))
        local w=math.floor((width-24)/cols)-9
        local pos=0
        for _,id in ipairs(s.ids) do
            local a=s.db.lots[id]
            if pos%cols~=0 then I.SameLine() end
            I.PushID(id)
            if I.BeginChild('card',w,196,true) then
                self:heading('#'..id..'   '..remaining(a,s))
                text(short(a.item,28))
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
    local split=view=='desk' and width>665
    if split then I.BeginChild('queue',230,0,true) end
    if split or view=='desk' then
        for _,id in ipairs(s.ids) do
            local a=s.db.lots[id]
            local label=(s.favorites[id] and '* ' or '')..'#'..id..'  '..short(a.item,18)..'  '..remaining(a,s)
            local _,picked=I.Selectable(label..'###pick'..id,s.selected==id,0,0,height[s.p.density])
            if picked then s.selected=id; l=a; self.limit=20; self.tab='Standings'; s.dirty=true end
        end
        local last=s.db.ledger[#s.db.ledger]
        if split and s.p.lastAward and last then I.Separator(); note('Last award'); text(last.item..' / '..last.winner) end
        if split then I.EndChild(); I.SameLine(); I.BeginChild('detail',0,0,false) end
    else
        if choose(s,'selected','Lot',s.ids,nil,122) then l=s.db.lots[s.selected]; s.dirty=true end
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
                self.number,self.amount=v.id,v.amount
                p.outChannel,p.receiver,p.witness=v.channel,v.first,v.second
                s.dirty=true
            end
            I.SameLine(); text('#'..v.id..' '..v.item..'   /   '..v.name)
        end
    end
    num(self,'number','Announced lot number')
    if choose(p,'outChannel','Bid channel',channels(p)) then s.dirty=true end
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
    local balance=E.available(s.db,s.name,self.number)
    if balance then
        if btn('Max '..balance,p.quick) then self.amount=balance end
        note('Local balance estimate. Officers verify the final amount.')
    end
    local command,err=C.compose(self.number,self.amount,p.tag,self.char)
    local dest=p.outChannel=='tell' and p.witness~='' and {p.receiver,p.witness} or {p.receiver}
    I.Separator()
    if command then
        for _,who in ipairs(dest) do
            local line,why=C.send(p.outChannel,command,who,p.slots[p.outChannel])
            text(line or why)
        end
    else text(err) end
    local label=#dest==2 and 'Bid to both' or 'Send bid'
    local key=table.concat({command or '',p.outChannel,p.receiver,p.witness},' ')
    if (p.confirmBids and self:confirm(key,label)) or (not p.confirmBids and btn(label)) then
        if command then s:submit(self.number,self.amount,p.tag,self.char,p.outChannel,p.receiver,p.witness)
        else s.message=err end
    end
    if (p.confirmPass and self:confirm('pass'..self.number..key,'Pass',true)) or
        (not p.confirmPass and btn('Pass',true)) then
        s:submit(self.number,nil,nil,nil,p.outChannel,p.receiver,p.witness)
    end
    if s.lastBid then
        text('Last queued   '..s.lastBid.text)
        if s.lastBid.text:match('^!bid') and self:confirm('lastpass','Withdraw last bid') then
            local b=s.lastBid
            s:submit(b.id,nil,nil,nil,b.channel,b.first,b.second)
        end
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
    choose(self,'area','##section',{'Bidding','Channels','Timers','Eligibility','Passing','Profiles'})
    I.SameLine()
    if btn('Save rules') then
        if s:rules(r) then self.warnings=table.concat(s.draft.warnings,',') end
    end
    if btn('Revert',true) then s.draft=P.clone(s.db.rules); self.warnings=table.concat(s.draft.warnings,','); return end
    I.Separator()
    if self.area=='Bidding' then
        if choose(r,'method','Method',E.methods,methods,215) then
            if E.kind(r.method)=='private' or r.dual then r.channels={tell=true}
            elseif E.kind(r.method)=='public' then r.channels={raid=true} end
        end
        text(hints[r.method])
        pricing(r)
        if r.method=='percent' then num(r,'percent','Spend (%)') end
        if E.kind(r.method)=='roll' or r.method=='dkproll' then num(r,'rollMax','Roll ceiling') end
        if r.method=='hardreserve' then field(r,'recipient','Reserved character') end
        choose(r,'edits','Revisions',{'higher','first','latest'})
        choose(r,'tie','Tie resolution',{'review','earliest','attendance'})
    elseif self.area=='Channels' then
        text('Enable sources. Private or dual-officer bidding requires tells.')
        local list=channels(s.p)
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
        choose(r,'output','Announcement channel',channels(s.p,true))
        if check(s.p,'announce','Send opening, timer and award messages to chat on this character') then s.dirty=true end
        num(self,'extension','Manual extension button (seconds)')
    elseif self.area=='Eligibility' then
        check(r,'registered','Require a registered account')
        check(r,'trio','Main Trio shares priority and balance')
        choose(r,'alt','Alt bidding',{'cap','penalty','free','disabled'})
        if r.alt=='cap' then num(r,'cap','Maximum alt offer') end
        if r.alt=='penalty' then num(r,'penalty','Alt ranking penalty (%)') end
        check(r,'mainFirst','Rank mains ahead of alts')
        num(r,'attendance','Minimum attendance (%)')
        num(r,'winLimit','Wins per night (0 = unlimited)')
        text('Players mark their own bids Main, MT or Alt. Link the characters in Roster.')
    elseif self.area=='Passing' then
        check(r,'canPass','Allow a pass after bidding')
        check(r,'leaderPass','Allow the public leader to withdraw')
        check(r,'rejoin','Allow another bid after passing')
        num(r,'cutoff','Lock withdrawals in final seconds (0 = off)')
        text('Withdrawing releases held DKP and removes the offer from standings.')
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

function UI:roster()
    local s,t=self.s,self.roster
    self:heading('Player accounts   /   '..#P.keys(s.db.players))
    field(t,'owner','Owner')
    field(t,'mains','One main or three names')
    field(t,'alts','Alts (comma separated)')
    num(t,'balance','Shared DKP')
    num(t,'attendance','Attendance (%)')
    if I.CollapsingHeader('Other loot systems') then
        num(t,'ep','Effort points')
        num(t,'gp','Gear points')
        num(t,'priority','Priority (1 = first)')
        num(t,'bonus','Roll bonus')
        check(t,'reserve','Soft reserve')
    end
    if btn('Save account') then
        local edit=P.clone(t)
        edit.mains,edit.alts=names(t.mains),names(t.alts)
        local ok,err=E.register(s.db,t.owner,edit)
        s:result(ok,err,'Updated '..t.owner)
    end
    if btn('Clear form',true) then
        self.roster={owner='',mains='',alts='',balance=0,attendance=100,ep=0,gp=1,priority=0,bonus=0,reserve=false}
    end
    I.Separator()
    if I.CollapsingHeader('Paste roster or balances') then
        text('One player per line, no header. Commas or tabs separate owner, DKP, mains, alts and attendance. Blank optional fields keep prior values.')
        note('Mira,160,Mira Kestrel Thorne,Tavi Nox,95')
        self.sheet=I.InputTextMultiline('##roster',self.sheet or '',32768,-1,120)
        if self:confirm('import'..C.digest(self.sheet),'Import balances') then
            local n,err=P.import(s.db,self.sheet)
            if n then self.sheet=''; s:log('Imported '..n..' accounts') end
            s:result(n,err,'Updated '..(n or 0)..' accounts.')
        end
    end
    field(self,'search','Find character')
    for _,name in ipairs(P.keys(s.db.players)) do
        local p=s.db.players[name]
        local mains,alts=table.concat(p.mains,', '),table.concat(p.alts,', ')
        if (name..' '..mains..' '..alts):lower():find(self.search:lower(),1,true) then
            if btn('Edit##'..name) then
                self.roster=P.clone(p);self.roster.mains=mains;self.roster.alts=alts
            end
            I.SameLine()
            text(('%s  /  %d of %d available   /   %s   %s'):format(p.owner,
                E.available(s.db,name),p.balance,mains,alts~='' and '(Alt '..alts..')' or ''))
        end
    end
end

local draw={Live=UI.live,['New lot']=UI.openLot,Bid=UI.bid,Intake=UI.intake,Rules=UI.rules,
    Roster=UI.roster,Officers=UI.officers,Ledger=UI.ledger,['My view']=UI.personal}
local sizes={mini={420,390},desk={844,565},board={904,625}}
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
        self.layout=view
        if choose(self,'layout','##layout',views,P.views,154) then s:view(self.layout) end
        I.SameLine()
        if width<740 or s.p.simple then
            choose(s,'page','##page',pages,nil,126)
        else
            self:heading(s.live..' live   /   '..s.name..'   /   Night '..s.night)
            for i,page in ipairs(pages) do
                if btn(page,i>1) then s.page=page end
            end
        end
        I.Separator()
        if s.message~='' then text(s.message) end
        I.PushID(s.page)
        draw[s.page](self,view,width)
        I.PopID()
    end
    I.End()
end
return UI
