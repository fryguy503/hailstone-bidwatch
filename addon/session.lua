local E, P, C = require('engine'),require('profile'),require('chat')
local S = {}
S.__index=S

local function trim(s) return (s:gsub('^%s+',''):gsub('%s+$','')) end
local function bounded(t,v,max)
    if #t>=max then table.remove(t,1) end
    t[#t+1]=v
end

function S.new(name,now,saved)
    local self=setmetatable({
        name=name, now=now, page='Live', visible=true, viewCache={}, draft={}, queue={},
        audit={}, notices={}, parts={}, compare={}, orders={}, favorites={}, night=1, profiles={},
        incoming={}, invitations={}, p=P.preferences(), db=E.new(), message='', dirty=false
    }, S)
    if saved then
        assert(saved.version==1 and type(saved.db)=='table' and E.validate(saved.db.rules),
            'Unknown or damaged Bidwatch file')
        for k in pairs(self.p) do
            if type(saved.p[k])==type(self.p[k]) then self.p[k]=saved.p[k] end
        end
        for _,k in ipairs({'db','night','orders','profiles','favorites','audit','selected'}) do
            if saved[k]~=nil then self[k]=saved[k] end
        end
        -- A disconnected monitor may have missed a tell or withdrawal. Never
        -- resume accepting bids or preserve an approval across this gap.
        for _,l in pairs(self.db.lots) do
            if l.status=='live' then E.close(self.db,l.id,math.max(l.last,now)) end
            if l.status=='review' then
                l.approvals,l.closed,l.approvedRecord={},now,nil
                self.message='Restored to review. Reconcile missed bids before awarding.'
                self.dirty=true
            end
        end
        self.db.pending={}
    end
    self.visible=self.p.autoOpen
    if P.views[self.p.start] then self.p.view=self.p.start end
    self.draft=P.clone(self.db.rules)
    self:refresh()
    return self
end

function S:save()
    return {version=1,db=self.db,p=self.p,night=self.night,orders=self.orders,profiles=self.profiles,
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

function S:rules(r)
    local clean,err=E.validate(r)
    if not clean then return self:result(nil,err) end
    if clean.channels[self.p.officerChannel] or clean.output==self.p.officerChannel or clean.output=='tell' then
        return self:result(nil,'Choose a separate officer channel and a public announcement channel.')
    end
    self.db.rules,self.draft=clean,P.clone(clean)
    return self:result(true,nil,'Saved for future lots. Active rules are locked.')
end

function S:send(channel,text,target,expires)
    local cmd,err=C.send(channel,text,target,self.p.slots[channel])
    if not cmd or #self.queue>=40 then
        self.message=err or 'Chat queue full. Wait for pending messages.'
        return nil,self.message
    end
    self.queue[#self.queue+1]={cmd=cmd,expires=expires or self.now+40}
    return true
end

function S:drain()
    while self.queue[1] do
        local q=table.remove(self.queue,1)
        if q.expires>self.now then return q.cmd end
        self.message='A delayed chat message expired. Verify delivery.'
    end
end

local function lead(self,l)
    return not l.rules.dual or l.rules.lead:lower()==self.name:lower()
end

function S:announce(l,text,untilTime)
    if self.p.announce and lead(self,l) and l.rules.output~=self.p.officerChannel then
        return self:send(l.rules.output,text,nil,untilTime)
    end
end

function S:open(item,id,override)
    local r=override or self.db.rules
    if r.dual and self.name:lower()~=r.lead:lower() and self.name:lower()~=r.second:lower() then
        return self:result(nil,'Choose your own character as one of the two officers.')
    end
    if r.dual and (not P.channel(self.p.officerChannel) or not self.p.slots[self.p.officerChannel]) then
        return self:result(nil,'Set the joined officer channel and your local channel number first.')
    end
    if #self.ids>=100 and self.live>=100 then return self:result(nil,'Close a live lot first.') end
    local l,err=E.open(self.db,trim(item),self.now,r,id)
    if not l then return self:result(nil,err) end
    self.selected,self.page=l.id,'Live'
    self:result(l,nil,'Opened #'..l.id)
    self:log('Opened #'..l.id..' '..l.item)
    local source=r.channels.tell and 'tell' or P.keys(r.channels)[1]
    local floor=(r.routes[source] or {}).min or r.min
    local dest=source=='tell' and ('tell '..self.name..(r.dual and ' and '..r.second or '')) or source
    local example=E.kind(r.method)=='roll' and '/random 0 '..r.rollMax or
        ('!bid %d %d Main (or MT / Alt)'):format(l.id,floor)
    local announcement=('Bidwatch #%d | %s | %ds | %s | %s | %s'):format(
        l.id,r.method,r.duration,dest,example,l.item)
    self:announce(l,announcement,l.deadline)
    return l
end

function S:bid(b)
    local l=self.db.lots[b.id]
    if not l or l.status~='live' then return self:result(nil,'Unknown or closed lot.') end
    local ok,err
    if b.pass then ok,err=E.pass(self.db,b.id,b,self.now)
    else ok,err=E.bid(self.db,b.id,b,self.now) end
    if l.status~='live' then self:refresh() end
    local msg=('#%d %s via %s '):format(b.id,b.sender,b.channel)
    msg=msg..(ok and (b.pass and 'passed' or 'accepted') or 'declined')
    -- Private amounts and validation details stay out of the public-facing log.
    self:log(msg)
    if ok and self.p.focusNew then self.selected=b.id end
    return self:result(ok,err,msg)
end

function S:act(action,id,arg)
    local l=self.db.lots[id]
    if not l then return self:result(nil,'No lot selected.') end
    local ok,err
    if action=='extend' then ok,err=E.extend(self.db,id,arg,self.now)
    elseif action=='resolve' then ok,err=E.resolve(self.db,id,arg)
    elseif action=='close' or action=='cancel' or action=='reopen' or action=='award' or action=='rolloff' then
        ok,err=E[action](self.db,id,self.now)
    end
    if not ok then return self:result(nil,err) end
    self.compare[id],self.notices[id]=nil,nil
    self:log('#'..id..' '..action)
    self:result(ok,nil,'#'..id..' '..l.status)
    if action=='award' then
        local a=self.db.ledger[#self.db.ledger]
        a.night=self.night
        self.reportId,self.page=a.id,'Ledger'
        self:announce(l,('Award #%d %s to %s for %d %s'):format(a.id,a.item,a.winner,a.cost,a.currency))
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
        self:announce(lot,evt.text,evt.kind=='close' and now+10 or math.min(lot.deadline,now+2))
    end
    if changed then self:refresh() end
end

function S:nightReset()
    for _,l in pairs(self.db.lots) do
        if l.status=='live' or l.status=='review' then
            return self:result(nil,'Award or cancel outstanding lots first.')
        end
    end
    for _,p in pairs(self.db.players) do p.wins=0 end
    self.db.lots,self.favorites,self.orders,self.compare,self.notices={},{},{},{},{}
    self.night,self.reportId=self.night+1,nil
    self.db.night=self.night
    self.incoming,self.invite,self.queue={},nil,{}
    self.invitations,self.lastBid,self.roll={},nil,nil
    self:log('Started night '..self.night)
    return self:result(true,nil,'Balances and past awards kept.')
end

local reserved={raid=true,group=true,tell=true,say=true,auction=true,guild=true}
function S:channel(name,slot,officer)
    if #self.queue>0 then return self:result(nil,'Wait for pending chat before changing channel mappings.') end
    name=trim(name):lower()
    if not P.channel(name) or reserved[name] or not slot or slot%1~=0 or slot<1 or slot>10 then
        return self:result(nil,'Use a dedicated channel name and your local slot from 1 to 10.')
    end
    for n,id in pairs(self.p.slots) do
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
        self.parts,self.proposal={},nil
    end
    self.p.slots[name]=slot
    return self:result(true,nil,'Mapped '..name..' to /'..slot..'. Check your joined channels.')
end

local function peer(me,r)
    if me:lower()==r.lead:lower() then return r.second:lower() end
    if me:lower()==r.second:lower() then return r.lead:lower() end
end

function S:sync(kind,id)
    local l=id and self.db.lots[id]
    local r=l and l.rules or self.db.rules
    if not peer(self.name,r) or peer(self.name,r)=='' or r.lead:lower()==r.second:lower() then
        return self:result(nil,'Configure your own name and a different officer first.')
    end
    local room=self.p.officerChannel
    if not self.p.slots[room] then return self:result(nil,'Map a dedicated officer channel.') end
    local text, record
    if kind=='rules' then
        text=P.encode(r)
    elseif kind=='report' then
        text=P.report(self.db,self.p,self.reportId,self.night)
        if #text==0 or #text>4096 or text:lower():find('/api/webhooks/',1,true) then
            return self:result(nil,'Select a public report up to 4096 bytes, without webhook links.')
        end
    elseif kind=='lot' and l and l.status=='live' then
        text=C.digest(P.encode(r))..' '..l.item
    elseif kind=='approve' and l and l.status=='review' and r.dual and E.winner(self.db,id) then
        record=E.record(self.db,id)
        text=C.digest(record)
    else return self:result(nil,'Check the lot status and winner first.') end
    local parts,err=C.encode(kind,id or C.digest(text),text)
    if not parts then return self:result(nil,err) end
    if #self.queue+#parts>40 then return self:result(nil,'Wait for earlier messages first.') end
    for _,msg in ipairs(parts) do
        local ok,why=self:send(room,msg)
        if not ok then return self:result(nil,why) end
    end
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
            if l.status=='review' and peer(self.name,l.rules)==sender then known=true; break end
        end
    end
    if not known or msg.slot~=self.p.slots[msg.channel] then return end
    local data=C.receive(self.parts,msg.sender,msg.text,self.now)
    if not data then return end
    local id=tonumber(data.token)
    if data.kind=='approve' and id then
        local l=self.db.lots[id]
        if not l or not l.rules.dual or l.status~='review' or peer(self.name,l.rules)~=sender then return end
        if #data.text~=8 or not data.text:match('^%x+$') then return end
        self.compare[id]={name=msg.sender,code=data.text}
        l.approvals[sender]=nil
        self.dirty=true
        self.message='Officer comparison received for #'..id..'. Check the records.'
    elseif peer(self.name,self.db.rules)==sender then
        if data.kind=='report' and C.digest(data.text)==data.token then
            if data.text:find('[%z\1-\9\11-\31\127]') or data.text:lower():find('/api/webhooks/',1,true) then return end
            self.sharedReport={from=msg.sender,text=data.text}
            self.message='Public report received. Check Officers before exporting.'
        elseif data.kind=='rules' and C.digest(data.text)==data.token then
            local r=P.decode(data.text)
            if not r or peer(self.name,r)~=sender then return end
            self.proposal={rules=r,from=msg.sender,base=P.encode(self.db.rules),diff=P.diff(self.db.rules,r)}
            self.message='New proposal. Review it in Officers.'
        elseif data.kind=='lot' and id and id>=1 and id<=999999999 and id%1==0 then
            local code,item=data.text:match('^(%x+) ([^%c]+)$')
            if not code or #item>512 then return end
            self.invite={code=code,item=item,id=id,from=msg.sender}
            self.message='Check the lot invitation in Officers.'
        end
    end
end

function S:accept(which)
    if which=='rules' and self.proposal then
        local q=self.proposal
        if q.base~=P.encode(self.db.rules) then return self:result(nil,'Local defaults changed. Request a new proposal.') end
        if self:rules(q.rules) then self.proposal=nil; return true end
    elseif which=='lot' and self.invite then
        local v=self.invite
        if v.code~=C.digest(P.encode(self.db.rules)) or peer(self.name,self.db.rules)~=v.from:lower() then
            return self:result(nil,'Officer rules differ. Compare defaults first.')
        end
        if self:open(v.item,v.id) then self.invite=nil; return true end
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

function S:submit(id,amount,tag,char,channel,first,second)
    if channel==self.p.officerChannel then return self:result(nil,'Use a bid channel.') end
    local text,err=C.compose(id,amount,tag,char)
    if not text then return self:result(nil,err) end
    local commands={}
    if channel=='tell' and second~='' and first:lower()==second:lower() then
        return self:result(nil,'Enter two distinct officers.')
    end
    local targets=channel=='tell' and second~='' and {first,second} or {first}
    for _,name in ipairs(targets) do
        local line,why=C.send(channel,text,name,self.p.slots[channel])
        if not line then return self:result(nil,why) end
        commands[#commands+1]=line
    end
    if #self.queue+#commands>40 then return self:result(nil,'Wait for pending messages.') end
    -- Do not let a revision or withdrawal overtake either copy of an earlier bid.
    local at=1
    while self.queue[at] and self.queue[at].bidder do at=at+1 end
    if at+#commands>7 then return self:result(nil,'Wait for earlier bids before sending again.') end
    for i,cmd in ipairs(commands) do
        table.insert(self.queue,at+i-1,{cmd=cmd,expires=self.now+5,bidder=true})
    end
    self.lastBid={id=id,text=text,channel=channel,first=first,second=second}
    return self:result(true,nil,'Queued '..#commands..' message(s). Verify receipt in chat.')
end

local function attach(b,lookup)
    if lookup then b.inRaid,b.inZone,b.distance=lookup(b.sender) end
    return b
end

-- An opening announcement is only a suggestion for the local bid form. No
-- chat command runs until a player reviews the offer and chooses Send.
function S:opening(msg)
    local id,method,duration,dest,lot,amount,item=msg.text:match(
        '^Bidwatch #(%d+) | (%a+) | (%d+)s | ([%w_ %-]+) | !bid (%d+) (%d+) Main %(or MT / Alt%) | (.+)$')
    if not id or lot~=id or #id>9 or #amount>9 or not E.kind(method) or #duration>5 or #item>512 then return end
    local first,second=dest:match('^tell (%a+) and (%a+)$')
    first=first or dest:match('^tell (%a+)$')
    if first and first:lower()~=msg.sender:lower() then return end
    local channel=first and 'tell' or dest
    if not P.channel(channel) or channel==self.p.officerChannel or
        not (reserved[channel] or self.p.slots[channel]) or
        (channel=='tell' and not first) or (E.kind(method)=='private' and not first) then return end
    bounded(self.invitations,{id=tonumber(id),method=method,name=msg.sender,item=item,
        channel=channel,first=first or '',second=second or '',amount=tonumber(amount),
        untilTime=self.now+tonumber(duration)},20)
    if self.p.alertNew then self.message='New bid invitation from '..msg.sender..'. Check Bid.' end
end

function S:line(line,lookup)
    local roll=C.roll(line,self.now)
    if roll and roll.low==0 then
        local match
        for _,id in ipairs(self.ids) do
            local l=self.db.lots[id]
            if l.status=='live' and E.kind(l.rules.method)=='roll' and roll.high==l.rules.rollMax then
                if match then self.message='Roll range shared by two lots. Enter this roll manually.'; return end
                match=l
            end
        end
        if match then
            -- Rolls carry no recipient designation. Require an officer to confirm
            -- linked characters, Need/Greed, and the associated channel.
            self.roll={id=match.id,sender=roll.sender,amount=roll.amount}
            bounded(self.incoming,self.roll,100)
            self.message='New roll to verify in Intake.'
        end
        return
    end
    local msg=C.parse(line)
    if not msg then return end
    if msg.channel==self.p.officerChannel then return self:officer(msg) end
    if self.p.showIncoming and msg.text:sub(1,10)=='Bidwatch #' then return self:opening(msg) end
    local b=C.command(msg.text)
    if not b or not self.db.lots[b.id] then return end
    b.channel,b.sender=msg.channel,msg.sender
    return self:bid(attach(b,lookup))
end

return S
