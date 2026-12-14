-- Bidwatch auction state. All times use caller-supplied seconds.
-- No host dependencies. An auction keeps the settings it had when opened.
local E = {}

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end

local function integer(n, lo, hi)
    return type(n) == "number" and n >= lo and n <= hi and n % 1 == 0
end

local function nameKey(name)
    if type(name) == "string" and name:match("^%a+$") and #name <= 63 then
        return name:lower()
    end
end

local methods = {
    private = {"second", "first", "proxy"},
    public = {"open", "platinum", "dkproll"},
    claim = {"fixed", "percent", "attendance", "epgp", "priority", "suicide", "council", "hardreserve"},
    roll = {"roll", "weighted", "plusone", "reserve", "needgreed"},
}
local kinds = {}
E.methods = {}
for _, kind in ipairs({"private", "public", "claim", "roll"}) do
    for _, name in ipairs(methods[kind]) do
        E.methods[#E.methods+1], kinds[name] = name, kind
    end
end

function E.kind(method)
    return kinds[method]
end

function E.defaults()
    return {
        method="second", min=20, step=5, duration=60, quiet=15, hard=0,
        warnings={30,10,5}, repeatWarnings=true, announce=true,
        announceExtension=true, announceClose=true, output="raid",
        dual=false, lead="", second="", channels={tell=true}, routes={},
        place="any", distance=150, raise="fixed", multiple=1, threshold=100, high=10,
        canPass=true, rejoin=true, leaderPass=true, cutoff=0,
        registered=false, trio=true, alt="cap", cap=75, penalty=20, mainFirst=false,
        tie="review", edits="higher", attendance=0, winLimit=0, percent=10, rollMax=100, recipient="",
    }
end

local maxPoints = 100000000
local limits = {
    min={1,maxPoints}, step={0,maxPoints}, duration={1,86400}, quiet={0,86400},
    hard={0,86400}, distance={1,100000}, multiple={1,maxPoints},
    threshold={1,maxPoints}, high={1,maxPoints}, cutoff={0,86400},
    cap={1,maxPoints}, penalty={0,99}, attendance={0,100}, winLimit={0,10000},
    percent={1,100}, rollMax={1,maxPoints},
}
local options = {
    place={any=true,raid=true,zone=true,range=true},
    raise={fixed=true,percent=true,tiered=true,match=true},
    alt={cap=true,penalty=true,disabled=true,free=true},
    tie={review=true,earliest=true,attendance=true},
    edits={higher=true,first=true,latest=true},
    method=kinds,
}
local routable = {
    min=true, step=true, raise=true, multiple=true, threshold=true, high=true,
    place=true, distance=true,
}

local function channel(v)
    return type(v)=="string" and #v<=24 and v:match("^[a-z][a-z0-9_%-]*$")
end

local function validField(k, value)
    if limits[k] then return integer(value,limits[k][1],limits[k][2]) end
    if options[k] then return options[k][value] end
    if k=="lead" or k=="second" or k=="recipient" then return value=="" or nameKey(value) end
    if k=="output" then return channel(value) end
    return type(value)=="boolean"
end

local function routeFor(r, ch)
    local route = r.routes[ch]
    if not route then return r end
    local combined = {}
    for k in pairs(routable) do combined[k]=route[k] or r[k] end
    return combined
end

-- Check nested input before copying it. Imported profiles may be malformed.
function E.validate(raw)
    if type(raw)~="table" then return nil,"Rules must be a table" end
    local r = E.defaults()
    for k,v in pairs(raw) do
        if r[k]==nil then return nil,"Unknown rule: "..tostring(k) end
        if type(r[k])~="table" then
            if not validField(k,v) then return nil,"Invalid rule: "..k end
            r[k]=v
        elseif type(v)~="table" then return nil,"Invalid table: "..k end
    end
    local seen = {}
    if raw.warnings then
        r.warnings={}
        local count,last=0,0
        for i,v in pairs(raw.warnings) do
            if not integer(i,1,12) or not integer(v,0,86400) then return nil,"Invalid warnings" end
            count,last=count+1,math.max(last,i)
            if v>0 and not seen[v] then
                r.warnings[#r.warnings+1]=v
                seen[v]=true
            end
        end
        if last~=count then return nil,"Warnings must be a list" end
        table.sort(r.warnings,function(a,b) return a>b end)
    end
    local count=0
    for ch,route in pairs(raw.routes or {}) do
        count=count+1
        if not channel(ch) or type(route)~="table" or count>32 then return nil,"Invalid route" end
        for k,v in pairs(route) do
            if not routable[k] or not validField(k,v) then return nil,"Invalid override for "..ch end
        end
        if next(route) then r.routes[ch]=copy(route) end
    end
    local channels=raw.channels or r.channels
    r.channels={}
    local enabled=0
    count=0
    for ch,on in pairs(channels) do
        count=count+1
        if not channel(ch) or type(on)~="boolean" or count>32 then return nil,"Invalid channel" end
        if on then
            r.channels[ch]=true
            enabled=enabled+1
            if (kinds[r.method]=="private" or r.dual) and ch~="tell" then
                return nil,"Private and two-officer auctions require tells"
            end
            local route=routeFor(r,ch)
            if route.step==0 and route.raise~="match" and kinds[r.method]=="public" then
                return nil,"Use match to allow equal bids"
            end
        end

    end
    if enabled==0 then return nil,"Enable a bid channel" end
    if r.dual and (r.lead=="" or r.second=="" or r.lead:lower()==r.second:lower()) then
        return nil,"Choose two different officers"
    end
    if r.method=="hardreserve" and r.recipient=="" then return nil,"Enter a hard reserve character" end
    if r.method=="dkproll" and r.dual then return nil,"DKP then roll requires a single officer" end
    if r.hard~=0 and r.hard<r.duration then return nil,"Hard stop must cover the opening duration" end
    return r
end

function E.new()
    return {rules=E.defaults(), players={}, lots={}, ledger={}, nextId=1, pending={}, night=1}
end

function E.player(s, name)
    local key=nameKey(name)
    if not key then return end
    for _,p in pairs(s.players) do
        for _,n in ipairs(p.mains) do
            if key==n:lower() then return p,#p.mains==3 and "MT" or "Main" end
        end
        for _,n in ipairs(p.alts) do
            if key==n:lower() then return p,"Alt" end
        end
    end
end

function E.register(s, owner, input)
    local key=nameKey(owner)
    if not key or type(input)~="table" then return nil,"Invalid player" end
    local old=s.players[key]
    local p={owner=owner,mains={},alts={},balance=0,attendance=100,wins=0,ep=0,gp=1,priority=0,bonus=0,reserve=false}
    for k,value in pairs(p) do
        if type(value)~="table" and k~="owner" then
            if input[k]~=nil then p[k]=input[k] elseif old then p[k]=old[k] end
            if k=="reserve" then
                if type(p[k])~="boolean" then return nil,"Invalid reserve" end
            elseif not integer(p[k],k=="gp" and 1 or 0,k=="attendance" and 100 or maxPoints) then
                return nil,"Invalid "..k
            end
        end
    end
    local names={}
    for _,part in ipairs({"mains","alts"}) do
        local list=input[part]
        if list==nil then list=old and old[part] or (part=="mains" and {owner} or {}) end
        if type(list)~="table" then return nil,"Invalid "..part end
        local n=0
        for i,char in pairs(list) do
            local c=nameKey(char)
            if not integer(i,1,128) or not c or names[c] then return nil,"Invalid or duplicate character" end
            local prev=E.player(s,char)
            if (prev and prev~=old) or (s.players[c] and c~=key) then return nil,"Character already linked" end
            names[c]=true
            p[part][i]=char
            n=n+1
        end
        for i=1,n do if not p[part][i] then return nil,"Invalid "..part end end
    end
    if #p.mains~=1 and #p.mains~=3 then return nil,"Choose one main or a complete Main Trio" end
    local linked=E.player(s,owner)
    if linked and linked~=old then return nil,"Owner already linked" end
    for _,lot in pairs(s.lots) do
        if lot.status=="live" or lot.status=="review" then
            if lot.bids[key] or lot.passed[key] then return nil,"Player already participated in this lot" end
            for character in pairs(names) do
                if lot.bids[character] or lot.passed[character] then return nil,"Character already participated in this lot" end
            end
        end
    end
    s.players[key]=p
    return p
end

function E.available(s,name,exceptId)
    local p=s.players[nameKey(name)] or E.player(s,name)
    if not p then return nil end
    local available=p.balance
    for id,l in pairs(s.lots) do
        if id~=exceptId and (l.status=="live" or l.status=="review") then
            local bid=l.bids[p.owner:lower()]
            if bid then available=available-bid.hold end
        end
    end
    return available
end

local function validTime(now)
    return type(now)=="number" and now>=0 and now<=1e12
end

local function clock(l,now)
    l.round=(l.round or 0)+1
    l.started,l.last,l.deadline=now,now,now+l.rules.duration
    l.status="live"
    l.called,l.approvals,l.resolved,l.approvedRecord={},{},nil,nil
end

function E.open(s,item,now,rules,id)
    if not validTime(now) then return nil,"Invalid time" end
    if type(item)~="string" or #item>512 or not item:match("%S") or item:find("[\r\n%z]") then
        return nil,"Enter an item"
    end
    -- Reports and officer invitations refer to absolute IDs across raid nights.
    -- A peer may have selected the largest ID. Keep local numbering usable.
    local function occupied(key)
        if s.lots[key] then return true end
        for _,a in ipairs(s.ledger) do
            if a.id==key then return true end
        end
        return false
    end
    if id==nil then
        id=s.nextId
        while occupied(id) do id=id+1 end
    end
    if not integer(id,1,999999999) or occupied(id) then return nil,"Invalid or duplicate lot number" end
    if rules==nil then rules=s.rules end
    local r,err=E.validate(rules)
    if not r then return nil,err end
    local lot={id=id,item=item,rules=r,bids={},passed={},log={},seq=0}
    if r.method=="dkproll" then lot.phase="open" end
    clock(lot,now)
    s.lots[id]=lot
    if id>=s.nextId and id<999999999 then s.nextId=id+1 end
    return lot
end

local function event(s,l,kind,text)
    if not l.rules.announce then return end
    s.pending[#s.pending+1]={id=l.id,kind=kind,channel=l.rules.output,text="Lot #"..l.id.." "..text}
end

-- Multiple state changes can arrive before the host drains the next tick.
-- Never broadcast a countdown or close for a superseded deadline.
local function supersede(s,l)
    for i=#s.pending,1,-1 do
        if s.pending[i].id==l.id then table.remove(s.pending,i) end
    end
end

local function close(s,l,now)
    supersede(s,l)
    l.status="review"
    l.closed=now
    if l.rules.announceClose then event(s,l,"close","bidding closed") end
    return l
end

local function advance(s,l,now)
    if not l or l.status~="live" then return nil,"Lot is not open" end
    if not validTime(now) or now<l.last then return nil,"Invalid time" end
    local before,remaining=l.deadline-l.last,l.deadline-now
    if remaining<=0 then
        close(s,l,l.deadline)
        return nil,"Bidding closed"
    end
    l.last=now
    local call
    for _,seconds in ipairs(l.rules.warnings) do
        local key=tostring(seconds)
        if before>seconds and remaining<=seconds and not l.called[key] then
            l.called[key]=true
            call=seconds
        end
    end
    -- Only the last applicable warning remains relevant after a slow frame.
    if call then event(s,l,"warning","closes in "..math.ceil(remaining).."s") end
    return l
end

function E.tick(s,now)
    for _,l in pairs(s.lots) do
        if l.status=="live" then advance(s,l,now) end
    end
    local pending=s.pending
    s.pending={}
    return pending
end

local function extend(s,l,at,now)
    local r=l.rules
    if r.hard>0 then at=math.min(at,l.started+r.hard) end
    if at<=l.deadline then return nil,"Deadline unchanged" end
    supersede(s,l)
    l.deadline=at
    if r.repeatWarnings then
        for _,n in ipairs(r.warnings) do
            if n<at-now then l.called[tostring(n)]=nil end
        end
    end
    if r.announceExtension then event(s,l,"extension","extended, "..math.ceil(at-now).."s left") end
    return l
end

function E.extend(s,id,seconds,now)
    local l,err=advance(s,s.lots[id],now)
    if not l then return nil,err end
    if not integer(seconds,1,86400) then return nil,"Invalid extension" end
    return extend(s,l,l.deadline+seconds,now)
end

function E.close(s,id,now)
    local l=s.lots[id]
    if not l or l.status~="live" then return nil,"Lot is not open" end
    if not validTime(now) or now<l.last then return nil,"Invalid time" end
    return close(s,l,math.min(l.deadline,now))
end

function E.cancel(s,id,now)
    local l=s.lots[id]
    if not l or (l.status~="review" and l.status~="live") then return nil,"No active lot" end
    if not validTime(now) or now<(l.closed or l.last) then return nil,"Invalid time" end
    supersede(s,l)
    l.status,l.closed="cancelled",now
    return l
end

function E.reopen(s,id,now)
    local l=s.lots[id]
    if not l or l.status~="review" then return nil,"Only a closed lot can reopen" end
    if not validTime(now) or now<l.closed then return nil,"Invalid time" end
    supersede(s,l)
    l.closed=nil
    clock(l,now)
    return l
end

-- An unsold DKP lot can enter a separate free-roll round at the officer's
-- request. Passes on the paid round stay in history but do not bar free rolls.
function E.rolloff(s,id,now)
    local l=s.lots[id]
    if not l or l.status~="review" or l.rules.method~="dkproll" or next(l.bids) then
        return nil,"Close the DKP round without eligible offers first"
    end
    if not validTime(now) or now<l.closed then return nil,"Invalid time" end
    supersede(s,l)
    l.initialRules=l.rules
    l.rules=copy(l.initialRules)
    l.rules.method="roll"
    l.phase,l.closed,l.passed="roll",nil,{}
    clock(l,now)
    event(s,l,"roll","free roll open, /random 0 "..l.rules.rollMax.." for "..l.rules.duration.."s")
    return l
end

local function mainTag(p,key,r)
    if not p then return "Main" end
    for _,name in ipairs(p.mains) do
        if name:lower()==key then
            if #p.mains==3 and r.trio then return "MT" end
            return p.mains[1]:lower()==key and "Main" or "Alt"
        end
    end
    return "Alt"
end

local function identify(s,l,input,pass)
    if type(input)~="table" then return nil,"Invalid bid" end
    local sender=nameKey(input.sender)
    local char=nameKey(input.char or input.sender)
    if not sender or not char then return nil,"Invalid character" end
    local r=l.rules
    local p=E.player(s,input.sender)
    if not p and (r.registered or s.players[sender]) then return nil,"Registration required" end
    if sender~=char and (not p or p~=E.player(s,input.char)) then
        return nil,"The recipient must belong to the sender"
    end
    if not l.rules.channels[input.channel] then return nil,"Channel not enabled" end
    local owner=p and p.owner or input.sender
    local tag=mainTag(p,char,r)
    if not pass then
        local declared=input.tag
        if declared==nil or declared=="" then declared="Main" end
        if type(declared)~="string" or declared:lower()~=tag:lower() then
            return nil,"Declare this character as "..tag
        end
        if tag=="Alt" and r.alt=="disabled" then return nil,"Alt bidding is off" end
        if r.attendance>0 and (not p or p.attendance<r.attendance) then
            return nil,"Attendance below minimum"
        end
    end
    return {owner=owner,tag=tag,sender=input.sender,char=input.char or input.sender,
        channel=input.channel,attendance=p and p.attendance or 0},p
end

local function hasLocation(r,b)
    if r.place=="raid" then return b.inRaid==true end
    if r.place=="zone" then return b.inZone==true end
    if r.place=="range" then
        return b.inZone==true and type(b.distance)=="number" and b.distance>=0 and b.distance<=r.distance
    end
    return true
end

local function wins(s,owner)
    local p=s.players[owner]
    if p then return p.wins end
    local n=0
    for _,a in ipairs(s.ledger) do
        if (a.night or 1)==(s.night or 1) and a.owner:lower()==owner then n=n+1 end
    end
    return n
end

local function bonusFactor(r,tag)
    return r.alt=="penalty" and tag=="Alt" and r.method~="platinum" and 100-r.penalty or 100
end

local function unweight(r,tag,points)
    return math.ceil(points*100/bonusFactor(r,tag))
end

local function tier(r,tag)
    return tag=="Alt" and (r.mainFirst or r.method=="plusone") and 1 or 0
end

local function tied(r,a,b)
    if a.tier~=b.tier or a.group~=b.group or a.score~=b.score then return false end
    if r.method=="council" then return true end
    if r.tie=="attendance" then return a.attendance==b.attendance end
    return r.tie~="earliest"
end

function E.rank(s,id)
    local l=s.lots[id]
    local rows={}
    if not l then return rows end
    for _,row in pairs(l.bids) do rows[#rows+1]=row end
    table.sort(rows,function(a,b)
        if a.tier~=b.tier then return a.tier<b.tier end
        if a.group~=b.group then return a.group<b.group end
        if a.score~=b.score then return a.score>b.score end
        if l.rules.tie=="attendance" and a.attendance~=b.attendance then
            return a.attendance>b.attendance
        end
        return a.seq<b.seq
    end)
    return rows
end

function E.ties(s,id)
    local l=s.lots[id]
    if not l or l.resolved then return {} end
    local rows=E.rank(s,id)
    if not rows[2] or not tied(l.rules,rows[1],rows[2]) then return {} end
    local matches={rows[1]}
    for i=2,#rows do
        if not tied(l.rules,rows[1],rows[i]) then break end
        matches[#matches+1]=rows[i]
    end
    return matches
end

function E.resolve(s,id,char)
    local l=s.lots[id]
    if not l or l.status~="review" then return nil,"Close bidding before settling ties" end
    local key=nameKey(char)
    for _,bid in ipairs(E.ties(s,id)) do
        if bid.char:lower()==key then
            l.resolved=bid.owner:lower()
            l.approvals={}
            return bid
        end
    end
    return nil,"Choose a tied character"
end

function E.winner(s,id)
    local l=s.lots[id]
    if not l then return nil end
    if l.resolved then return l.bids[l.resolved] end
    local rows=E.rank(s,id)
    if rows[2] and tied(l.rules,rows[1],rows[2]) then return nil end
    return rows[1]
end

function E.price(s,id)
    local l=s.lots[id]
    local winner=E.winner(s,id)
    if not winner then return 0 end
    local r=l.rules
    if r.method=="second" or r.method=="proxy" then
        local rows=E.rank(s,id)
        local runner=rows[1]
        if runner==winner then runner=rows[2] end
        if runner and runner.tier==winner.tier then
            local price=unweight(r,winner.tag,runner.score+r.step)
            return math.min(winner.amount,math.max(winner.floor,price))
        end
        return winner.floor
    end
    return winner.cost
end

local function stepAt(route,amount)
    if route.raise=="match" then return 0 end
    if route.raise=="tiered" and amount>=route.threshold then return route.high end
    if route.raise=="percent" then return math.ceil(amount*route.step/100) end
    return route.step
end

function E.nextBid(s,id,ch,character)
    local l=s.lots[id]
    if not l or not l.rules.channels[ch] then return nil,"Channel not enabled" end
    local r,route=l.rules,routeFor(l.rules,ch)
    local kind=kinds[r.method]
    if kind=="roll" then return 0 end
    if kind=="claim" then return route.min end
    local p=E.player(s,character)
    local key=nameKey(character)
    local owner=p and p.owner:lower() or key
    local required=route.min
    if kind=="public" then
        -- A main-first opening has independent public floors for the two tiers.
        local tag=mainTag(p,key,r)
        for _,row in ipairs(E.rank(s,id)) do
            if row.tier==tier(r,tag) then
                required=math.max(required,unweight(r,tag,row.score+stepAt(route,row.score)))
                break
            end
        end
    elseif r.edits=="higher" and l.bids[owner] then
        local prev=l.bids[owner].amount
        required=math.max(required,prev+stepAt(route,prev))
    end
    return math.ceil(required/route.multiple)*route.multiple
end

-- Ranking points, reserved DKP and actual prices are separate quantities.
-- Claims snapshot their priority, so a later award cannot change a closed lot.
local function qualify(s,l,row,p,input,route,winCount)
    local r=l.rules
    local method,kind=r.method,kinds[r.method]
    local amount=input.amount
    local floor=route.min
    local score,cost,group=amount,amount,0
    local balance=E.available(s,row.owner,l.id)
    local currency="DKP"
    if kind=="roll" then
        if input.roll~=true or not integer(amount,0,r.rollMax) then return nil,"Require a server roll in range" end
        if method=="weighted" and p then score=amount+math.min(r.rollMax,p.bonus) end
        if method=="plusone" then group=winCount end
        if method=="reserve" then group=p and p.reserve and 0 or 1 end
        if method=="needgreed" then group=input.need==true and 0 or 1 end
        cost,currency=0,"free"
    elseif kind=="claim" then
        if method~="council" and method~="hardreserve" and not p then
            return nil,"This method requires registration"
        end
        if method=="hardreserve" and row.char:lower()~=r.recipient:lower() then
            return nil,"Reserved for "..r.recipient
        end
        if method=="council" or method=="hardreserve" then
            score,cost,currency=0,0,"free"
        elseif method=="epgp" then
            score,cost,currency=p.ep/p.gp,r.min,"GP"
        elseif method=="priority" or method=="suicide" then
            if p.priority==0 then return nil,"Not on the priority list" end
            score,cost,currency=maxPoints+1-p.priority,0,"free"
        else
            score,cost=balance,r.min
            if method=="attendance" then score=math.floor(balance*p.attendance/100) end
            if method=="percent" then cost=math.max(r.min,math.ceil(balance*r.percent/100)) end
        end
        amount=cost
    else
        if not integer(amount,1,maxPoints) then return nil,"Invalid bid amount" end
        local nextBid=E.nextBid(s,l.id,row.channel,row.char)
        if amount<nextBid then return nil,"Minimum bid is "..nextBid end
        if amount%route.multiple~=0 then return nil,"Bid in multiples of "..route.multiple end
        if method=="platinum" then currency="pp" end
    end
    if row.tag=="Alt" and r.alt=="cap" and currency=="DKP" and amount>r.cap then
        return nil,"Alt cap is "..r.cap
    end
    local hold=currency=="DKP" and amount or 0
    if balance and hold>balance then return nil,"Only "..balance.." DKP available" end
    if row.tag=="Alt" and r.alt=="penalty" and currency=="DKP" then
        score=math.floor(score*bonusFactor(r,row.tag)/100)
    end
    row.amount,row.score,row.cost,row.group=amount,score,cost,group
    row.tier,row.hold,row.floor,row.currency=tier(r,row.tag),hold,floor,currency
    return row
end

local function log(l,row,action,now)
    l.log[#l.log+1]={time=now,sender=row.sender,char=row.char,tag=row.tag,
        channel=row.channel,amount=row.amount,action=action}
    if #l.log>512 then table.remove(l.log,1) end
end

function E.bid(s,id,input,now)
    local l,err=advance(s,s.lots[id],now)
    if not l then return nil,err end
    local row,p=identify(s,l,input,false)
    if not row then return nil,p end
    local key=row.owner:lower()
    local r=l.rules
    local prev=l.bids[key]
    if prev and (r.edits=="first" or kinds[r.method]=="roll" or kinds[r.method]=="claim") then
        return nil,"One bid per player"
    end
    if l.passed[key] and (not r.rejoin or kinds[r.method]=="roll") then return nil,"Re-entry disabled" end
    local route=routeFor(r,row.channel)
    if not hasLocation(route,input) then return nil,"Location requirement not met" end
    local count=wins(s,key)
    if r.winLimit>0 and count>=r.winLimit then return nil,"Win limit reached" end
    local ok,reason=qualify(s,l,row,p,input,route,count)
    if not ok then return nil,reason end
    if prev and row.amount==prev.amount and row.char:lower()==prev.char:lower() then
        return nil,"Duplicate bid"
    end
    l.seq=l.seq+1
    row.time,row.seq=now,l.seq
    l.bids[key],l.passed[key]=row,nil
    log(l,row,prev and "revise" or "bid",now)
    if r.quiet>0 then extend(s,l,now+r.quiet,now) end
    return row
end

function E.pass(s,id,input,now)
    local l,err=advance(s,s.lots[id],now)
    if not l then return nil,err end
    local row,reason=identify(s,l,input,true)
    if not row then return nil,reason end
    local key=row.owner:lower()
    local prev,r=l.bids[key],l.rules
    if l.passed[key] then return nil,"Already passed" end
    if prev then
        if not r.canPass then return nil,"Withdrawals disabled" end
        if l.deadline-now<=r.cutoff then return nil,"Withdrawals locked" end
        if not r.leaderPass and kinds[r.method]=="public" and E.rank(s,id)[1]==prev then
            return nil,"Leader cannot pass"
        end
    end
    l.bids[key],l.passed[key]=nil,true
    log(l,prev or row,"pass",now)
    return prev or row
end

-- Local comparison uses a deterministic, length-prefixed representation. Numeric
-- local clocks and arrival order are excluded. An order-dependent decision
-- (earliest tie) must still agree on the winner. Never announce this record.
local function canonical(v)
    if type(v)=="string" then return #v..":"..v end
    if type(v)=="number" then return "#"..string.format("%.17g",v)..";" end
    if type(v)=="boolean" then return v and "T" or "F" end
    local keys,parts={},{"{"}
    for k in pairs(v) do keys[#keys+1]=k end
    table.sort(keys)
    for _,k in ipairs(keys) do
        parts[#parts+1]=canonical(k)
        parts[#parts+1]=canonical(v[k])
    end
    parts[#parts+1]="}"
    return table.concat(parts)
end

function E.record(s,id)
    local l=s.lots[id]
    if not l then return nil,"Unknown lot" end
    local rows={}
    for key,row in pairs(l.bids) do
        rows[key]={row.sender:lower(),row.char:lower(),row.tag,row.amount,row.channel,
            row.tier,row.group,row.score,row.cost,row.currency,row.attendance}
    end
    local winner=E.winner(s,id)
    -- A delayed approval from a previous close must not match a reopened lot.
    return canonical({l.id,l.round,l.item,l.rules,rows,l.passed,
        winner and winner.char:lower() or "",E.price(s,id)})
end

function E.approve(s,id,officer,record)
    local l=s.lots[id]
    if not l or l.status~="review" then return nil,"Close bidding before approval" end
    local name=nameKey(officer)
    if not l.rules.dual or (name~=l.rules.lead:lower() and name~=l.rules.second:lower()) then
        return nil,"Not a designated officer"
    end
    if not E.winner(s,id) then return nil,"No confirmed winner" end
    if record~=E.record(s,id) then
        l.approvals,l.approvedRecord={},nil
        return nil,"Officer records differ"
    end
    if l.approvedRecord~=record then l.approvals={} end
    l.approvedRecord=record
    l.approvals[name]=true
    return true
end

local function rotate(s,p)
    local last=p.priority
    for _,other in pairs(s.players) do
        if other.priority>p.priority then
            last=math.max(last,other.priority)
            other.priority=other.priority-1
        end
    end
    p.priority=last
end

function E.award(s,id,now)
    local l=s.lots[id]
    if not l or l.status~="review" then return nil,"Review this lot before awarding" end
    if not validTime(now) or now<l.closed then return nil,"Invalid time" end
    local winner=E.winner(s,id)
    if not winner then return nil,next(l.bids) and "Resolve the tie" or "No eligible bids" end
    local r=l.rules
    if r.dual and not (l.approvals[r.lead:lower()] and l.approvals[r.second:lower()]
        and l.approvedRecord==E.record(s,id)) then
        return nil,"Both officers must approve matching records"
    end
    local key=winner.owner:lower()
    local p=s.players[key]
    local cost=E.price(s,id)
    if r.winLimit>0 and wins(s,key)>=r.winLimit then return nil,"Win limit reached" end
    if p then
        if winner.currency=="DKP" then
            if E.available(s,p.owner,id)<cost then return nil,"Insufficient DKP" end
            p.balance=p.balance-cost
        elseif winner.currency=="GP" then
            if p.gp+cost>maxPoints then return nil,"Gear points would exceed limit" end
            p.gp=p.gp+cost
        elseif r.method=="priority" then
            p.priority=0
        elseif r.method=="suicide" then
            rotate(s,p)
        elseif r.method=="reserve" then
            p.reserve=false
        end
        p.wins=p.wins+1
    end
    local award={id=id,item=l.item,winner=winner.char,owner=winner.owner,tag=winner.tag,
        amount=winner.amount,cost=cost,currency=winner.currency,method=(l.initialRules or r).method,
        time=now,night=s.night or 1,phase=l.phase}
    l.status,l.approvedRecord="awarded",nil
    s.ledger[#s.ledger+1]=award
    return award
end

return E
