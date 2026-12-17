local E, P, C = require('engine'),require('profile'),require('chat')
local Calls = require('calls')
local reserved={raid=true,group=true,tell=true,say=true,auction=true,guild=true}
local S = {}
S.__index=S

local function trim(s) return (s:gsub('^%s+',''):gsub('%s+$','')) end
local function bounded(t,v,max)
    if #t>=max then table.remove(t,1) end
    t[#t+1]=v
end

local function itemIcons(s,restore)
    local icons=s.items and s.items.icons
    if not icons then return end
    icons:transfer(s.db.ledger,restore)
    icons:transfer(s.db.lots,restore)
    icons:transfer(s.orders,restore)
    icons:transfer(s.inbox,restore)
end

function S.new(name,now,saved,services)
    local self=setmetatable({
        items=services and services.items, watch=services and services.watch,
        name=name, now=now, page='Live', visible=true, viewCache={}, draft={}, queue={},
        audit={}, notices={}, parts={}, compare={}, orders={}, favorites={}, night=1, profiles={}, restored={},
        ready={}, incoming={}, invitations={}, outgoing={}, inbox={}, invites={}, nextDrop=1, p=P.preferences(saved~=nil), db=E.new(), message='', dirty=false
    }, S)
    if saved then
        if saved.version==1 then
            saved=P.migrate(saved)
            self.message='Upgraded preferences and awards. Reopen outstanding legacy items as new lots.'
        end
        assert(saved.version==2 and type(saved.db)=='table' and E.validate(saved.db.rules),
            'Unknown or damaged Bidwatch file')
        for k in pairs(self.p) do
            if type(saved.p[k])==type(self.p[k]) then self.p[k]=saved.p[k] end
        end
        -- The old autoOpen checkbox defaulted to true even after closing.
        -- Only a new character or a recorded open window should pop up.
        if self.p.launch=='open' then self.visible=true
        elseif self.p.launch=='hidden' then self.visible=false
        else
            self.p.launch='last'
            self.visible=saved.visible==true
        end
        for _,k in ipairs({'db','night','orders','profiles','favorites','audit','selected','inbox','nextDrop'}) do
            if saved[k]~=nil then self[k]=saved[k] end
        end
        self.db.rules=assert(E.validate(self.db.rules))
        if self.p.extension<1 or self.p.extension>86400 or self.p.extension%1~=0 then self.p.extension=15 end
        -- A disconnected monitor may have missed a tell or withdrawal. Never
        -- resume accepting bids or preserve an approval across this gap.
        for _,l in pairs(self.db.lots) do
            if l.status=='live' then E.close(self.db,l.id,math.max(l.last,now)) end
            if l.status=='review' then
                l.approvals,l.closed,l.approvedRecord={},now,nil
                self.restored[l.id]=true
                self.message='Restored to review. Reconcile missed bids before awarding.'
                self.dirty=true
            end
        end
        self.db.pending={}
        itemIcons(self,true)
    end
    if P.views[self.p.start] then self.p.view=self.p.start end
    self.draft=P.clone(self.db.rules)
    self:refresh()
    return self
end

function S:save()
    itemIcons(self,false)
    return {version=2,visible=self.visible,inbox=self.inbox,nextDrop=self.nextDrop,db=self.db,p=self.p,night=self.night,orders=self.orders,profiles=self.profiles,
        favorites=self.favorites,audit=self.audit,selected=self.selected}
end

function S:refresh()
    local ids,n,rank={},0,{}
    for id,l in pairs(self.db.lots) do
        if l.status=='live' then n=n+1 end
        if l.status=='live' or l.status=='review' or not self.p.hideClosed then
            ids[#ids+1]=id
            rank[id]=E.rank(self.db,id)
        end
    end
    table.sort(ids,function(x,y)
        local a,b=self.db.lots[x],self.db.lots[y]
        if self.favorites[x]~=self.favorites[y] then return self.favorites[x]==true end
        if self.p.sort=='Deadline' and a.deadline~=b.deadline then return a.deadline<b.deadline end
        if self.p.sort=='Bids' and #rank[x]~=#rank[y] then return #rank[x]>#rank[y] end
        if self.p.sort=='Item' and a.item~=b.item then return a.item<b.item end
        return x<y
    end)
    if not rank[self.selected] then self.selected=ids[1] end
    self.ids,self.live,self.ranked=ids,n,rank
    self.viewCache={}
    self.dirty=true
end

function S:result(ok,err,success)
    if not ok then self.message=err or 'Action unavailable.'; return nil,self.message end
    self.message=success or ''
    self:refresh()
    return ok
end

function S:log(text)
    bounded(self.audit,{at=self.now,text=text},300)
    self.dirty=true
end

function S:view(which)
    local ok,err=P.use(self.p,which)
    if ok then self.page='Live' end
    return self:result(ok,err)
end

function S:validate(r)
    local clean,err=E.validate(r)
    if not clean then return self:result(nil,err) end
    if clean.channels[self.p.officerChannel] or clean.output==self.p.officerChannel or clean.output=='tell' then
        return self:result(nil,'Choose a separate officer channel and a public announcement channel.')
    end
    return clean
end

function S:rules(r)
    local clean,err=self:validate(r)
    if not clean then return nil,err end
    self.db.rules,self.draft=clean,P.clone(clean)
    self.ping,self.reply,self.checked=nil,nil,nil
    return self:result(true,nil,'Saved for future lots. Active rules are locked.')
end

function S:slots()
    if self.watch then return self.watch:slots(self.p.slots) end
    return self.p.slots,'manual'
end

function S:send(channel,text,target,expires,link)
    local q={channel=channel,text=text,target=target,link=link,expires=expires or self.now+40}
    local cmd,err=Calls.command(q,self:slots(),self.items)
    if not cmd or #self.queue>=40 then
        self.message=err or 'Chat queue full. Wait for pending messages.'
        return nil,self.message
    end
    self.queue[#self.queue+1]=q
    return true
end

local function monitored(s,id,channel)
    local l=s.db.lots[id]
    if l and l.status=='live' and l.rules.channels[channel] then return l end
end
local collision='Another auction uses this lot number and channel. Choose another bid channel or ask the lead to renumber.'

local function obsolete(s,q)
    if not q.lot then return false end
    local l=s.db.lots[q.lot]
    if not l or l.round~=q.round then return true end
    -- A monitor can accept the other record and award before their own
    -- comparison code leaves the queue. The award freezes the same record.
    if q.status and l.status~=q.status and not (q.approval and l.status=='awarded') then return true end
    if q.revision and q.revision~=l.revision then return true end
    if q.deadline and q.deadline~=l.deadline then return true end
    return q.automatic and not s.p.announce
end

function S:drain()
    while self.queue[1] do
        local q=table.remove(self.queue,1)
        if obsolete(self,q) then
            -- The lot changed while this message waited behind other chat.
        elseif q.remoteId and monitored(self,q.remoteId,q.channel) then
            self.message=collision
        elseif q.expires>self.now then
            -- Never keep a numbered command in the queue. Slots can move
            -- between two fragments of the same officer proposal.
            if q.opening then
                local l=self.db.lots[q.lot]
                q.text=Calls.opening(l,self.name,math.ceil(l.deadline-self.now))
            end
            local line,why=Calls.command(q,self:slots(),self.items)
            if line then return line end
            self.message='Did not send to '..q.channel..'. '..why
        else self.message='A delayed chat message expired. Verify delivery.' end
    end
end

function S:postResults(channel,selected)
    if channel=='tell' or channel==self.p.officerChannel then
        return self:result(nil,'Choose a public results channel.')
    end
    local batch={}
    local slots=self:slots()
    for _,a in ipairs(self.db.ledger) do
        if selected==a.id or (not selected and (not self.p.sessionOnly or self.night==(a.night or 1))) then
            local q={channel=channel,text=Calls.award(a),link=a.link,expires=self.now+60}
            local ok,reason=Calls.command(q,slots,self.items)
            if not ok then return self:result(nil,reason) end
            batch[#batch+1]=q
        end
    end
    if #batch==0 then return self:result(nil,'Select an award to post.') end
    if #batch+#self.queue>40 then return self:result(nil,'Too many lines for chat. Select one award or use the report.') end
    for _,q in ipairs(batch) do self.queue[#self.queue+1]=q end
    return self:result(true,nil,'Queued '..#batch..' award(s) in '..channel..'. Verify delivery in chat.')
end

local function lead(self,l)
    return not l.rules.dual or l.rules.lead:lower()==self.name:lower()
end

function S:announce(l,text,untilTime,link,kind)
    if not self.p.announce or not lead(self,l) or l.rules.output==self.p.officerChannel then return end
    local sent,why=self:send(l.rules.output,text,nil,untilTime,link)
    if not sent then return nil,why end
    local q=self.queue[#self.queue]
    q.lot,q.round,q.status,q.automatic=l.id,l.round,l.status,true
    if kind=='warning' or kind=='extension' then q.deadline=l.deadline end
    return true
end

function S:call(id,automatic)
    local l=self.db.lots[id]
    if not l or l.status~='live' or self.now>=l.deadline or not lead(self,l)
        or l.rules.output==self.p.officerChannel then
        return self:result(nil,'Only the lead can announce an open lot in a public channel.')
    end
    for _,q in ipairs(self.queue) do
        if q.opening and q.lot==id and q.round==l.round and q.expires>self.now then
            return self:result(nil,'An opening call is already queued.')
        end
    end
    local ok,why=self:send(l.rules.output,Calls.opening(l,self.name),nil,math.min(l.deadline,self.now+40),l.link)
    if not ok then return nil,why end
    local q=self.queue[#self.queue]
    q.lot,q.round,q.status,q.opening,q.automatic=id,l.round,'live',true,automatic
    if not automatic then self.message='Queued a call in '..l.rules.output..'. Check delivery in chat.' end
    return true
end

function S:sourceDrop(key)
    if not key then return end
    for _,d in ipairs(self.inbox) do if d.key==key then return d end end
end

-- Each physical link represents a separate copy, even when two identical
-- items occur on a single line. Capture never starts or announces an auction.
function S:collect(msg)
    if not self.p.autoCollect or msg.channel~=self.p.officerChannel or not msg.slot
        or msg.slot~=self:slots()[msg.channel] then return end
    local sender=msg.own and self.name or msg.sender
    local r=self.db.rules
    if self.p.pairOnly and sender:lower()~=r.lead:lower() and sender:lower()~=r.second:lower() then return end
    local collected,seen={},{}
    if self.p.skipDuplicates then
        for _,d in ipairs(self.inbox) do
            if d.status=='unrolled' then seen[d.itemId]=true end
        end
    end
    for _,v in ipairs(msg.items) do
        if not seen[v.id] then
            collected[#collected+1]=v
            if self.p.skipDuplicates then seen[v.id]=true end
        end
    end
    if #collected==0 then return 0 end
    if #self.inbox+#collected>500 then
        self.message='Item inbox full. Review this line manually.'
        return
    end
    for _,v in ipairs(collected) do
        self.inbox[#self.inbox+1]={key=self.nextDrop,item=v.name,itemId=v.id,link=v.link,
            sender=sender,channel=msg.channel,status='unrolled'}
        self.nextDrop=self.nextDrop+1
    end
    self.message=#collected..' item link(s) from '..sender..' added to Unrolled.'
    self.dirty=true
    return #collected
end

function S:release(key,restore)
    local d=self:sourceDrop(key)
    if not d or d.status~=(restore and 'released' or 'unrolled') then return self:result(nil,'Item already processed.') end
    d.status=restore and 'unrolled' or 'released'
    self:log(d.status..'   '..d.item..'   #'..d.key)
    return self:result(d,nil,restore and 'Returned to Unrolled.' or 'Released locally. No auction or chat message.')
end

function S:linkedItem(name,link)
    if C.hasWebhook(name) then return nil,'Remove webhook links from item names.' end
    if not link then
        if name:find('%c') then return nil,'Enter one item name or select a link.' end
        return {name=name}
    end
    local item=self.items and self.items:parse(link)
    if not item or name~=item.name then return nil,'Item name and link differ. Select the item again.' end
    return item
end

function S:enqueue(item,r,key,link)
    local d=self:sourceDrop(key)
    if key and (not d or d.status~='unrolled') then return self:result(nil,'Item already processed.') end
    if d then item,link=d.item,self.items and d.link end
    local ref,err=self:linkedItem(item,link)
    if not ref then return self:result(nil,err) end
    if not item:match('%S') or #item>512 or #self.orders>=50 then return self:result(nil,'Check the item or the 50-item limit.') end
    local rules,why=self:validate(r or self.db.rules)
    if not rules then return nil,why end
    self.orders[#self.orders+1]={item=item,rules=rules,key=key,link=ref.link,itemId=ref.id}
    if d then d.status='queued' end
    return self:result(true,nil,'Queued with its own auction rules.')
end

function S:dequeue(i,start)
    local q=self.orders[i]
    if not q then return self:result(nil,'Queue entry missing.') end
    if type(q)=='string' then q={item=q} end
    local d=self:sourceDrop(q.key)
    if d then d.status='unrolled' end
    if start then
        local l,why=self:open(q.item,nil,q.rules,q.key,q.link)
        if not l then
            if d then d.status='queued' end
            return nil,why
        end
    end
    table.remove(self.orders,i)
    self.dirty=true
    return true
end

function S:open(item,id,override,key,link)
    local d=self:sourceDrop(key)
    if key and (not d or d.status~='unrolled') then return self:result(nil,'Item already processed.') end
    if d then item,link=d.item,self.items and d.link end
    local ref,err=self:linkedItem(trim(item),link)
    if not ref then return self:result(nil,err) end
    local slots=self:slots()
    local r,why=self:validate(override or self.db.rules)
    if not r then return nil,why end
    for ch in pairs(r.channels) do
        if not reserved[ch] and not slots[ch] then return self:result(nil,'Map the '..ch..' bid channel first.') end
    end
    if not reserved[r.output] and not slots[r.output] then return self:result(nil,'Map the announcement channel first.') end
    if r.dual and self.name:lower()~=r.lead:lower() and self.name:lower()~=r.second:lower() then
        return self:result(nil,'Choose your own character as one of the two officers.')
    end
    if r.dual and (not P.channel(self.p.officerChannel) or not slots[self.p.officerChannel]) then
        return self:result(nil,'Set the joined officer channel and your local channel number first.')
    end
    if #self.ids>=100 and self.live>=100 then return self:result(nil,'Close a live lot first.') end
    local l,reason=E.open(self.db,ref.name,self.now,r,id)
    if not l then return self:result(nil,reason) end
    l.link,l.itemId=ref.link,ref.id
    if d then
        d.status,d.lot='auction',l.id
        l.dropKey,l.itemId=d.key,d.itemId
    end
    self.invites[l.id]=nil
    self.selected,self.page=l.id,'Live'
    self:result(l,nil,'Opened #'..l.id)
    self:log('Opened #'..l.id..' '..l.item)
    if self.p.announce and lead(self,l) then self:call(l.id,true) end
    return l
end

-- Chat is processed before the timer tick. Count from the actual close,
-- never from a delayed tick or a clock reset on profile restore.
local function watchingLate(s,l)
    if not s.p.recordLate or s.restored[l.id] then return false end
    if l.status=='live' and s.now>=l.deadline then s:tick(s.now) end
    return l.status=='review' and s.now>=l.closed and s.now-l.closed<30
end

local function recordLate(s,l,b,roll)
    local key=b.sender:lower()
    if l.excluded[key] or (roll and (l.bids[key] or l.passed[key])) then return end
    -- Separate from the decision log so repeats can't evict real bids.
    l.late=l.late or {}
    for _,old in ipairs(l.late) do
        if old.round==l.round and old.sender:lower()==key and
            (roll or (old.amount==b.amount and old.tag==b.tag and old.char:lower()==b.char:lower())) then return end
    end
    local action=roll and 'Late roll' or 'Late bid'
    bounded(l.late,{sender=b.sender,char=b.char,tag=b.tag,channel=b.channel,amount=b.amount,
        action=action,round=l.round,delay=s.now-l.closed},100)
    local msg=('#%d %s   %s (history only)'):format(l.id,b.sender,action)
    s:log(msg)
    return s:result(nil,msg)
end

function S:bid(b)
    local l=self.db.lots[b.id]
    if l and not b.pass and not b.roll and watchingLate(self,l) then
        local row=E.checkBid(self.db,l,b)
        if row then return recordLate(self,l,row) end
    end
    if not l or l.status~='live' then return self:result(nil,'Unknown or closed lot.') end
    local ok,err
    if b.pass then ok,err=E.pass(self.db,b.id,b,self.now)
    else ok,err=E.bid(self.db,b.id,b,self.now) end
    if l.status~='live' and not ok then self:refresh() end
    local msg=('#%d %s via %s '):format(b.id,b.sender,b.channel)
    msg=msg..(ok and (b.pass and 'passed' or 'accepted') or 'declined')
    -- Private amounts and validation details stay out of the public-facing log.
    self:log(msg)
    if ok and self.p.focusNew then self.selected=b.id end
    return self:result(ok,err,msg)
end

function S:verify(id,sender,accepted)
    local ok,err=E.verify(self.db,id,sender,accepted,self.now)
    if not ok then return self:result(nil,err) end
    local msg='#'..id..' '..sender..(accepted and ' verified' or ' excluded')
    self:log(msg)
    return self:result(ok,nil,msg)
end

function S:act(action,id,arg)
    local l=self.db.lots[id]
    if not l then return self:result(nil,'No lot selected.') end
    local approval=action=='award' and l.rules.dual and l.approvedRecord
    local ok,err
    if action=='extend' then ok,err=E.extend(self.db,id,arg,self.now)
    elseif action=='resolve' then ok,err=E.resolve(self.db,id,arg)
    elseif action=='cost' then ok,err=E.setCost(self.db,id,arg)
    elseif action=='close' or action=='cancel' or action=='reopen' or action=='award' or action=='rolloff' then
        ok,err=E[action](self.db,id,self.now)
    end
    if not ok then return self:result(nil,err) end
    local d=self:sourceDrop(l.dropKey)
    if d and action=='cancel' then d.status,d.lot='unrolled',nil end
    if action=='reopen' or action=='rolloff' then self.restored[id]=nil end
    if d and action=='award' then d.status='awarded' end
    self.compare[id],self.notices[id]=nil,nil
    if action~='extend' then self.ready[id]=nil end
    self:log('#'..id..' '..action)
    self:result(ok,nil,'#'..id..' '..l.status)
    if action=='award' then
        if approval then l.approvalCode=C.digest(approval) end
        local a=self.db.ledger[#self.db.ledger]
        a.night=self.night
        self.reportId,self.page=a.id,'Ledger'
        self:announce(l,Calls.award(a),nil,a.link)
    end
    return ok
end

function S:tick(now)
    self.now=now
    local changed=false
    for _,id in ipairs(self.ids) do
        local l=self.db.lots[id]
        if l.status=='live' then
            if now>=l.deadline then changed=true
            elseif self.p.alert>0 and (not self.p.pinnedOnly or self.favorites[id])
                and l.deadline-now<=self.p.alert and self.notices[id]~=l.deadline then
                self.notices[id]=l.deadline
                self.message='Closing soon  #'..id..' '..l.item
                if self.p.focusNew then self.selected=id end
            end
        end
    end
    for i=#self.invitations,1,-1 do
        if self.invitations[i].untilTime<=now then table.remove(self.invitations,i) end
    end
    for _,evt in ipairs(E.tick(self.db,now)) do
        if evt.kind=='close' then changed=true end
        local lot=self.db.lots[evt.id]
        self:log(evt.text)
        self:announce(lot,evt.text,evt.kind=='close' and now+10 or math.min(lot.deadline,now+2),nil,evt.kind)
    end
    if changed then self:refresh() end
end

function S:nightReset()
    for _,l in pairs(self.db.lots) do
        if l.status=='live' or l.status=='review' then
            return self:result(nil,'Award or cancel outstanding lots first.')
        end
    end
    for _,q in ipairs(self.queue) do
        if q.approval and q.expires>self.now and not obsolete(self,q) then
            return self:result(nil,'Wait for pending officer approval messages first.')
        end
    end
    self.db.lots,self.favorites,self.orders,self.compare,self.notices={},{},{},{},{}
    self.night,self.reportId=self.night+1,nil
    self.db.night=self.night
    self.incoming,self.queue,self.restored={},{},{}
    self.invitations,self.outgoing,self.roll,self.invites={},{},nil,{}
    self.inbox={}
    self:clearSync()
    self:log('Started night '..self.night)
    return self:result(true,nil,'New night started. Past awards kept.')
end

function S:clearSync()
    self.parts,self.proposal,self.invites={},nil,{}
    self.ping,self.reply,self.checked,self.ready=nil,nil,nil,{}
    self.compare,self.sharedReport={},nil
    -- Approval receipts belong to the channel where they were reviewed.
    for _,l in pairs(self.db.lots) do
        if l.status=='review' and l.rules.dual then l.approvals,l.approvedRecord={},nil end
    end
end

function S:channel(name,slot,officer)
    if #self.queue>0 then return self:result(nil,'Wait for pending chat before changing channel mappings.') end
    name=trim(name):lower()
    if not P.channel(name) or reserved[name] or not slot or slot%1~=0 or slot<1 or slot>10 then
        return self:result(nil,'Use a dedicated channel name and your local slot from 1 to 10.')
    end
    local slots,mode=self:slots()
    if mode~='manual' and slots[name]~=slot then
        return self:result(nil,'Select a currently joined channel.')
    end
    for n,id in pairs(slots) do
        if n~=name and slot==id then return self:result(nil,'That slot already maps to '..n..'.') end
    end
    if officer then
        if self.db.rules.channels[name] or self.db.rules.output==name then
            return self:result(nil,'The officer channel must be separate from bid intake and calls.')
        end
        for _,l in pairs(self.db.lots) do
            if (l.status=='live' or l.status=='review') and (l.rules.channels[name] or l.rules.output==name) then
                return self:result(nil,'An existing lot is using this channel.')
            end
        end
        self.p.officerChannel=name
        self:clearSync()
    end
    if mode=='manual' then self.p.slots[name]=slot end
    return self:result(true,nil,'Using '..name..' on /'..slot..'.')
end

local function peer(me,r)
    if me:lower()==r.lead:lower() then return r.second:lower() end
    if me:lower()==r.second:lower() then return r.lead:lower() end
end

-- A readiness receipt compares the item and frozen rules only. It can never
-- approve an award, which must compare the separate, closed bid records.
local function lotCode(l)
    return C.digest(l.id..' '..l.round..' '..P.encode(l.rules)..' '..(l.link or l.item))
end

function S:sync(kind,id)
    local l=id and self.db.lots[id]
    local r=l and l.rules or self.db.rules
    if not peer(self.name,r) or peer(self.name,r)=='' or r.lead:lower()==r.second:lower() then
        return self:result(nil,'Configure your own name and a different officer first.')
    end
    local room=self.p.officerChannel
    if not self:slots()[room] then return self:result(nil,'Map a dedicated officer channel.') end
    local text,record,token
    if kind=='check' then
        self.probe=(self.probe or 0)+1
        token=C.digest(self.name..' '..self.now..' '..self.probe)
        text=C.digest(P.encode(r))
    elseif kind=='reply' and self.reply and self.reply.untilTime>self.now then
        token,text=self.reply.token,C.digest(P.encode(r))
    elseif kind=='ready' and l and l.status=='live' and r.dual and not lead(self,l) then
        text=lotCode(l)
    elseif kind=='rules' then
        text=P.encode(r)
    elseif kind=='report' then
        text=P.report(self.db,self.p,self.reportId,self.night)
        if #text==0 or #text>4096 or C.hasWebhook(text) then
            return self:result(nil,'Select a public report up to 4096 bytes, without webhook links.')
        end
    elseif kind=='lot' and l and l.status=='live' and r.dual then
        if not lead(self,l) or peer(self.name,self.db.rules)~=peer(self.name,r) then
            return self:result(nil,'Save the same officer pair on both clients. Only the lead sends lot invitations.')
        end
        text=C.digest(P.encode(self.db.rules))..' '..P.encode(r)..' '..(l.link or l.item)
    elseif kind=='approve' and l and l.status=='awarded' and r.dual and l.approvals[self.name:lower()] then
        -- Only replay the original accepted code. Never create another
        -- award or validate an altered record from the ledger.
        text=l.approvalCode
        if not text then return self:result(nil,'No saved comparison code for this award.') end
    elseif kind=='approve' and l and l.status=='review' and r.dual and E.winner(self.db,id) then
        if E.pending(self.db,id)>0 then return self:result(nil,'Verify the declared bids first.') end
        if r.method=='percent' and not l.manualCost then return self:result(nil,'Enter the externally determined cost first.') end
        record=E.record(self.db,id)
        text=C.digest(record)
    else return self:result(nil,'Check the lot status and winner first.') end
    if C.hasWebhook(text) then return self:result(nil,'Remove webhook links before sending.') end
    local parts,err=C.encode(kind,token or id or C.digest(text),text)
    if not parts then return self:result(nil,err) end
    if #self.queue+#parts>40 then return self:result(nil,'Wait for earlier messages first.') end
    for _,msg in ipairs(parts) do
        local ok,why=self:send(room,msg)
        if not ok then return self:result(nil,why) end
        if l then
            local q=self.queue[#self.queue]
            q.lot,q.round,q.status=l.id,l.round,l.status
            if kind=='approve' then q.revision,q.approval=l.revision,true end
        end
    end
    if kind=='check' then
        self.ping={token=token,code=text,untilTime=self.now+90}
        self.checked=nil
    elseif kind=='reply' then self.reply=nil
    elseif kind=='lot' then self.ready[id]=nil end
    if record then
        local ok,why=E.approve(self.db,id,self.name,record)
        if not ok then return self:result(nil,why) end
    end
    return self:result(true,nil,'Queued for '..room..'. Verify receipt with the other officer.')
end

function S:officer(msg)
    local sender=msg.sender:lower()
    local known=peer(self.name,self.db.rules)==sender
    if not known then
        for _,l in pairs(self.db.lots) do
            if (l.status=='review' or l.status=='live') and peer(self.name,l.rules)==sender then known=true; break end
        end
    end
    if not known or msg.slot~=self:slots()[msg.channel] then return end
    local data,failure=C.receive(self.parts,msg.sender,msg.text,self.now)
    if failure then self.message=failure..'. Ask for a resend.'; return end
    if not data then return end
    local id=tonumber(data.token)
    if data.kind=='check' or data.kind=='reply' then
        if peer(self.name,self.db.rules)~=sender or not data.token:match('^%x%x%x%x%x%x%x%x$')
            or not data.text:match('^%x%x%x%x%x%x%x%x$') then return end
        local code=C.digest(P.encode(self.db.rules))
        local status={from=msg.sender,code=data.text,match=data.text==code,untilTime=self.now+90,token=data.token}
        if data.kind=='check' then
            self.reply=status
            self.message='Sync check from '..msg.sender..'. Reply in Settings > Inbox.'
        elseif self.ping and self.ping.untilTime>self.now and self.ping.token==data.token and self.ping.code==code then
            self.checked,self.ping=status,nil
            self.message=status.match and 'Officer rules matched.' or 'Different officer rules. Check settings.'
        end
    elseif data.kind=='ready' and id then
        local l=self.db.lots[id]
        if not l or not l.rules.dual or not lead(self,l) or l.status~='live'
            or peer(self.name,l.rules)~=sender or data.text~=lotCode(l) then return end
        self.ready[id]=msg.sender
        self.message=msg.sender..' confirmed the item and rules for #'..id..'.'
    elseif data.kind=='approve' and id then
        local l=self.db.lots[id]
        if not l or not l.rules.dual or l.status~='review' or peer(self.name,l.rules)~=sender then return end
        if #data.text~=8 or not data.text:match('^%x+$') then return end
        local previous=self.compare[id]
        if previous and previous.name:lower()==sender and previous.code==data.text
            and l.approvals[sender] then return end
        self.compare[id]={name=msg.sender,code=data.text}
        l.approvals[sender]=nil
        self.dirty=true
        self.message='Officer comparison received for #'..id..'. Check the records.'
    elseif peer(self.name,self.db.rules)==sender then
        if data.kind=='report' and C.digest(data.text)==data.token then
            if data.text:find('[%z\1-\9\11-\31\127]') or C.hasWebhook(data.text) then return end
            self.sharedReport={from=msg.sender,text=data.text}
            self.message='Public report received. Check Settings > Inbox before exporting.'
        elseif data.kind=='rules' and C.digest(data.text)==data.token then
            local r=P.decode(data.text)
            if not r then self.message='Incompatible officer rules. Check both versions.'; return end
            if peer(self.name,r)~=sender then return end
            self.proposal={rules=r,from=msg.sender,base=P.encode(self.db.rules),diff=P.diff(self.db.rules,r)}
            self.message='New proposal. Review it in Settings > Inbox.'
        elseif data.kind=='lot' and id and id>=1 and id<=999999999 and id%1==0 then
            local code,policy,item=data.text:match('^(%x+) (%S+) (.+)$')
            if not code or #code~=8 or #item>1024 or self.db.lots[id] then return end
            local ref
            if item:find('%c') then
                ref=self.items and self.items:parse(item)
                if not ref then return end
                item=ref.name
            end
            if #item>512 or not item:match('%S') then return end
            local r=P.decode(policy)
            if not r or not r.dual or r.lead:lower()~=sender or peer(self.name,r)~=sender then return end
            if not self.invites[id] and #P.keys(self.invites)>=50 then return end
            self.invites[id]={code=code,item=item,link=ref and ref.link,id=id,from=msg.sender,rules=r}
            self.message='Check the lot invitation in Settings > Inbox.'
        end
    end
end

function S:accept(which,lotId)
    if which=='rules' and self.proposal then
        local q=self.proposal
        if q.base~=P.encode(self.db.rules) then return self:result(nil,'Local defaults changed. Request a new proposal.') end
        if self:rules(q.rules) then self.proposal=nil; return true end
    elseif which=='lot' and self.invites[lotId] then
        local v=self.invites[lotId]
        if v.code~=C.digest(P.encode(self.db.rules)) or peer(self.name,self.db.rules)~=v.from:lower() then
            return self:result(nil,'Officer rules differ. Compare defaults first.')
        end
        -- The other monitor also saw the original link in officer chat.
        -- Associate only one identical, still-unrolled copy with this lot.
        local key
        if v.link then
            for _,d in ipairs(self.inbox) do
                if d.status=='unrolled' and d.link==v.link then key=d.key; break end
            end
        end
        if self:open(v.item,v.id,v.rules,key,v.link) then self.invites[lotId]=nil; return true end
    elseif which=='approval' then
        local id=self.selected
        local v,l=self.compare[id],self.db.lots[id]
        if not v or not l or peer(self.name,l.rules)~=v.name:lower() then return self:result(nil,'Awaiting officer review.') end
        local record=E.record(self.db,id)
        if C.digest(record)~=v.code then return self:result(nil,'Record mismatch. Reconcile bids with both officers.') end
        local ok,err=E.approve(self.db,id,v.name,record)
        return self:result(ok,err,'Verified the matching officer record.')
    end
end

function S:bidRules(id,invitation)
    if invitation and invitation.id==id then return invitation end
    local l=self.db.lots[id]
    if not l or l.status~='live' then return self.outgoing[id] or self.db.rules end
    -- Keep the preview tied to this lot without writing an id into the
    -- frozen rules (which also feed officer sync). Refresh clears this cache.
    local policy=self.viewCache.bidRules
    if not policy or policy.id~=id then
        local r=l.rules
        policy={id=id,bidWord=r.bidWord,passWord=r.passWord,canPass=r.canPass,
            alt=r.alt,ma=r.ma or 'disabled'}
        self.viewCache.bidRules=policy
    end
    return policy
end

function S:submit(id,amount,tag,char,channel,first,second,invitation)
    if channel==self.p.officerChannel then return self:result(nil,'Use a bid channel.') end
    first,second=first or '',second or ''
    if channel~='tell' then first,second='','' end
    local rules=self:bidRules(id,invitation)
    local text,err=C.compose(id,amount,tag,char,rules)
    if not text then return self:result(nil,err) end
    local commands={}
    if channel=='tell' and second~='' and first:lower()==second:lower() then
        return self:result(nil,'Enter two distinct officers.')
    end
    local targets=channel=='tell' and second~='' and {first,second} or {first}
    local localCopy=channel~='tell'
    for _,name in ipairs(targets) do
        local line,why=C.send(channel,text,name,self:slots()[channel])
        if not line then return self:result(nil,why) end
        if name:lower()==self.name:lower() then localCopy=true end
        commands[#commands+1]={channel=channel,target=name,text=text,expires=self.now+5,bidder=true}
    end
    if localCopy then
        -- An echo has no auctioneer field. Never send a selected remote bid
        -- into our own identically numbered lot, except for our paired lead.
        local l=monitored(self,id,channel)
        local remote=rules.name and rules.name:lower()~=self.name:lower()
        if l and remote and not (l.rules.dual and l.rules.lead:lower()==rules.name:lower()
            and l.item==rules.item) then return self:result(nil,collision) end
        for _,q in ipairs(commands) do
            if l then q.lot,q.round,q.status=id,l.round,'live'
            elseif remote then q.remoteId=id end
        end
    end
    if #self.queue+#commands>40 then return self:result(nil,'Wait for pending messages.') end
    -- Do not let a revision or withdrawal overtake either copy of an earlier bid.
    local at=1
    while self.queue[at] and self.queue[at].bidder do at=at+1 end
    if at+#commands>7 then return self:result(nil,'Wait for earlier bids before sending again.') end
    for i,q in ipairs(commands) do
        table.insert(self.queue,at+i-1,q)
    end
    if amount then
        local bid,pass=C.words(rules)
        local sent={id=id,text=text,channel=channel,first=first,second=second,bidWord=bid,passWord=pass}
        if rules.id==id then
            sent.canPass,sent.alt,sent.ma=rules.canPass,rules.alt,rules.ma
            sent.name,sent.item=rules.name,rules.item
        else
            -- A manually addressed bid has no known lot restrictions. Keep
            -- every declaration available for the bidder's next revision.
            sent.ma='free'
        end
        self.outgoing[id]=sent
    else
        self.outgoing[id]=nil
    end
    return self:result(true,nil,'Queued '..#commands..' message(s). Verify receipt in chat.')
end

function S:withdraw(id)
    local b=self.outgoing[id]
    if not b then return self:result(nil,'No outgoing bid for that lot.') end
    return self:submit(b.id,nil,nil,nil,b.channel,b.first,b.second,b)
end

local function attach(b,lookup)
    if lookup then b.inRaid,b.inZone,b.distance=lookup(b.sender) end
    return b
end

-- An opening announcement is only a suggestion for the local bid form. No
-- chat command runs until a player reviews the offer and chooses Send.
function S:opening(msg,link)
    if msg.sender:lower()==self.name:lower() then return end
    if msg.slot and msg.slot~=self:slots()[msg.channel] or msg.channel==self.p.officerChannel then return end
    local invite=Calls.invitation(msg,link,self.now,self:slots(),self.p.officerChannel)
    if not invite then return end
    for i=#self.invitations,1,-1 do
        local old=self.invitations[i]
        if old.id==invite.id and old.name:lower()==invite.name:lower() then table.remove(self.invitations,i) end
    end
    bounded(self.invitations,invite,20)
    if self.p.alertNew then self.message='New bid invitation from '..msg.sender..'. Check Bid.' end
end

function S:line(line,lookup,extract,parse)
    if line:find(string.char(18),1,true) then
        C.roll(nil)
        if self.p.showIncoming then
            local opening,link=Calls.linkedOpening(line,self.items)
            if opening then return self:opening(opening,link) end
        end
        if extract and parse and self.p.autoCollect and self.p.officerChannel~='' then
            local msg=C.items(line,extract,parse)
            if msg then return self:collect(msg) end
        end
        return
    end
    local roll=C.roll(line,self.now)
    if roll and roll.low==0 then
        local match,late,ambiguous
        for _,id in ipairs(self.ids) do
            local l=self.db.lots[id]
            if E.kind(l.rules.method)=='roll' and roll.high==l.rules.rollMax then
                if l.status=='live' and self.now<l.deadline then
                    if match then self.message='Roll range shared by two lots. Enter this roll manually.'; return end
                    match=l
                elseif watchingLate(self,l) then
                    if late then ambiguous=true end
                    late=l
                end
            end
        end
        if match then
            -- Rolls carry no recipient designation. Require an officer to confirm
            -- recipients, Need/Greed, and the associated channel.
            self.roll={id=match.id,sender=roll.sender,amount=roll.amount}
            bounded(self.incoming,self.roll,100)
            self.message='New roll to verify in Intake.'
        elseif ambiguous then
            self.message='Multiple closed lots share this range. Late roll skipped.'
        elseif late then
            return recordLate(self,late,roll,true)
        end
        return
    end
    -- Both typed and panel bids arrive here. Never count a queued command
    -- before the client actually echoes it (for instance after leaving raid).
    local msg=C.parse(line) or (self.live>0 or self.p.recordLate) and C.selfBid(line,self.name)
    if not msg then return end
    if msg.slot and msg.slot~=self:slots()[msg.channel] then return end
    local own=msg.sender:lower()==self.name:lower()
    if msg.channel==self.p.officerChannel then
        if not own then return self:officer(msg) end
        return
    end
    if self.p.showIncoming and msg.text:match('^Bidwatch #%d+ | ') then return self:opening(msg) end
    local l=self.db.lots[C.commandLot(msg.text)]
    if not l or (own and not l.rules.channels[msg.channel]) then return end
    if own and l.status~='live' and not watchingLate(self,l) then return end
    local b=C.command(msg.text,l.rules)
    if not b or b.id~=l.id then return end
    if own then
        -- A remote invitation can reuse a closed local lot number.
        if l.status~='live' or self.now>=l.deadline then
            local sent=self.outgoing[l.id]
            if sent and sent.name and sent.name:lower()~=self.name:lower() and sent.channel==msg.channel then return end
            -- Withdrawing clears outgoing even if the bid has yet to echo.
            for _,invite in ipairs(self.invitations) do
                if invite.id==l.id and invite.channel==msg.channel and invite.untilTime>self.now then return end
            end
        end
        -- A second copy (notably a self tell) must not turn an accepted
        -- bid into a decline in the audit log or restart the quiet period.
        local key=self.name:lower()
        local prev=l.bids[key]
        if b.pass and l.passed[key] then return end
        -- A claim stores the method's charge instead of the placeholder in chat.
        if prev and not b.pass and (prev.amount==b.amount or E.kind(l.rules.method)=='claim') and prev.tag==(b.tag or 'Main')
            and prev.char:lower()==(b.char or self.name):lower() then return end
        msg.sender=self.name
    end
    b.channel,b.sender=msg.channel,msg.sender
    local result,why=self:bid(attach(b,lookup))
    local sent=self.outgoing[l.id]
    if result and own and b.pass and sent and sent.channel==b.channel and not sent.name then
        self.outgoing[l.id]=nil
    end
    return result,why
end

return S
