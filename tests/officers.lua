-- Separate Lua sessions, item lookups, channel snapshots and clocks. The
-- transport below only delivers text each client actually queued for chat.
package.path="addon/?.lua;"..package.path
local S,C,E,P=require("session"),require("chat"),require("engine"),require("profile")
local Items,Channels=require("items"),require("channels")
local name="Officer's Signet"
local link="\x1200002A"..("0"):rep(50)..name.."\x12"
local mq={}
function mq.ParseItemLink(raw)
    if raw==link then return {itemID=42,itemName=name,sockets={0,0,0,0,0,0}} end
end
function mq.ExtractLinks(text)
    if text==link then return {{type=0,link=link,text=name}} end
    return {}
end
local function client(who,now,officer,report,saved)
    local receive,s
    local hs={ui_function=function(key,fn)
        assert(key=="joined_channels")
        receive=fn
    end}
    local watch=Channels.new(hs,function() return s and s.now or now end)
    s=S.new(who,now,saved,{items=Items.new(mq,hs),watch=watch})
    local function joined(a,b)
        local rows={}
        if a then rows[a]="OfficerTalk" end
        if b then rows[b]="RaidLoot" end
        assert(receive(rows))
    end
    joined(officer,report)
    if officer then assert(s:channel("OfficerTalk",officer,true)) end
    return s,joined
end

local lead,rejoin=client("Rell",10,1,3)
local witness=client("Nara",40,7,4)
local player=client("Mira",90,nil,9)
local officers={lead,witness}
local function sendFrame(to,from,body,slot)
    to:line(("%s tells OfficerTalk:%d, '%s'"):format(from,slot or to:slots().officertalk,body))
end
local function relay(from,to,move)
    local n=0
    while true do
        local command=from:drain()
        if not command then break end
        n=n+1
        local slot,body=command:match("^/(%d+) (!bw1 .+)$")
        assert(tonumber(slot)==from:slots().officertalk and not body:find("\x12",1,true))
        sendFrame(to,from.name,body)
        if n==1 and move then move() end
    end
    assert(n>0)
    return n
end

for _,s in ipairs(officers) do
    s.p.announce=true
    assert(s:rules({lead="Rell",second="Nara",dual=true,output="raidloot"}))
end
local custom=P.clone(lead.db.rules)
custom.bidWord,custom.passWord="!Offer2","Out"
local function checkPair(matches)
    assert(lead:sync("check"))
    relay(lead,witness)
    assert(witness.reply and witness.reply.match==matches and not lead.checked)
    assert(witness:sync("reply"))
    relay(witness,lead)
    assert(lead.checked and lead.checked.match==matches and not lead.ping)
end
assert(lead:rules(custom))
checkPair(false)
assert(lead:sync("rules"))
relay(lead,witness)
assert(witness.proposal and witness.db.rules.bidWord=="bid")
assert(witness:accept("rules"))
assert(witness.db.rules.bidWord=="offer2" and witness.db.rules.passWord=="out")
assert(witness:slots().officertalk==7 and witness:slots().raidloot==4)
checkPair(true)
-- A reply can arrive after the lead has already asked again. Preserve the
-- newer request even when both messages carry the same policy hash.
assert(lead:sync("check"))
relay(lead,witness)
assert(witness:sync("reply"))
local delayed=assert(witness:drain():match("^/7 (!bw1 reply .+)$"))
local previous=lead.ping.token
assert(lead:sync("check") and lead.ping.token~=previous)
local current=lead.ping.token
relay(lead,witness)
sendFrame(lead,witness.name,delayed)
assert(not lead.checked and lead.ping.token==current)
assert(witness:sync("reply"))
relay(witness,lead)
assert(lead.checked and lead.checked.match and lead.checked.token==current)
assert(lead:sync("check"))
relay(lead,witness)
assert(witness:sync("reply"))
local expired=assert(witness:drain():match("^/7 (!bw1 reply .+)$"))
lead:tick(lead.ping.untilTime)
rejoin(1,3)
sendFrame(lead,witness.name,expired)
assert(not lead.checked)

-- Error recovery cannot invent a tag for a manually typed item name.
assert(not lead:open("Unrelated ring",nil,nil,nil,link))
assert(not lead:enqueue(name,nil,nil,link..link))
assert(not lead:open(name,nil,nil,nil,"\x120not-an-item\x12"))
assert(not lead:drain() and lead.db.nextId==1 and #lead.orders==0)
assert(lead:line("Nara tells OfficerTalk:1, '"..link.."'",nil,mq.ExtractLinks,mq.ParseItemLink)==1)
local drop=lead.inbox[1]
assert(drop.itemId==42 and drop.link==link)
assert(lead:enqueue(name,nil,drop.key))
assert(lead.orders[1].link==link and lead.orders[1].itemId==42)
assert(lead:dequeue(1,true) and drop.status=="auction" and not lead.orders[1])
local l=lead.db.lots[1]
assert(l.link==link and l.item==name and l.itemId==42)
local opening=assert(lead:drain())
local call=assert(opening:match("^/3 (.+)$"))
assert(call=="Bidwatch #1 | second | 60s | tell Rell and Nara | !offer2 1 20 Main (or MT / Alt) / !out 1 | "..link)
assert(not lead:drain())

-- Reject proposals with an unparseable or concatenated link, or from
-- another sender or local slot, even if the transport checksum is valid.
local policy=P.encode(l.rules)
local prefix=C.digest(policy).." "..policy.." "
local function invite(raw,sender,slot)
    for _,frame in ipairs(assert(C.encode("lot",8,prefix..raw))) do
        sendFrame(witness,sender or "Rell",frame,slot)
    end
    assert(not witness.invites[8] and not witness.db.lots[8])
end
invite(link.." extra")
invite(link..link)
invite("\x120bogus\x12")
invite(link,"Stranger")
invite(link,"Rell",1)
assert(lead:sync("lot",1))
assert(relay(lead,witness,function() rejoin(6,3) end)>1)
assert(witness.invites[1] and witness.invites[1].link==link and not witness.db.lots[1])
for i=1,2 do
    assert(witness:line("Rell tells OfficerTalk:7, '"..link.."'",nil,mq.ExtractLinks,mq.ParseItemLink)==1)
end
assert(witness:accept("lot",1))
assert(witness.inbox[1].status=="auction" and witness.inbox[2].status=="unrolled")
assert(witness.db.lots[1].itemId==42 and witness.db.lots[1].link==link)
assert(not witness:drain()) -- Only the lead makes the opening call.
assert(not lead:sync("ready",1) and not witness:sync("lot",1))
assert(not witness:call(1) and not witness:drain())
assert(witness:sync("ready",1))
relay(witness,lead)
assert(lead.ready[1]=="Nara" and not next(l.approvals))
assert(witness:sync("ready",1))
local oldReady=assert(witness:drain():match("^/7 (!bw1 ready .+)$"))
for _,s in ipairs(officers) do
    assert(s:act("close",1) and s:act("reopen",1))
end
assert(not lead.ready[1])
sendFrame(lead,witness.name,oldReady)
assert(not lead.ready[1] and not next(l.approvals))
assert(witness:sync("ready",1))
relay(witness,lead)
assert(lead.ready[1]=="Nara" and not next(l.approvals))

local function announce(body,sender,slot)
    player:line(("%s tells RaidLoot:%d, '%s'"):format(sender or "Rell",slot or 9,body))
end
announce(call,"Stranger")
announce(call,"Rell",3)
announce(call..link)
announce(call.." extra")
announce((call:gsub("!out 1","!out 2")))
announce((call:gsub("!out 1","!offer2 1")))
announce((call:gsub("!offer2 1","!offer2 3")))
announce((call:gsub("and Nara","and Rell")))
announce((call:gsub("and Nara","and You")))
announce((call:gsub("and Nara","and "..("x"):rep(64))))
announce((call:gsub("tell Rell and Nara","raid")))
announce((call:gsub("!offer2 1 20","!offer2 1 0")))
announce((call:gsub("!offer2 1 20","!offer2 1 100000001")))
announce(call:sub(1,-#link-1).."\x120unknown\x12")
announce(call:sub(1,-#link-1).."   ")
assert(#player.invitations==0)
announce(call)
local inv=player.invitations[1]
assert(#player.invitations==1 and inv.item==name and inv.link==link and inv.amount==20)
assert(inv.first=="Rell" and inv.second=="Nara" and inv.channel=="tell")
assert(inv.bidWord=="offer2" and inv.passWord=="out" and inv.id==1)
assert(not player:drain() and not next(player.db.lots))
local function tellBoth(expected)
    for _,s in ipairs(officers) do
        local command=assert(player:drain())
        assert(command=="/tell "..s.name.." "..expected)
        assert(s:line("Mira tells you, '"..command:match("^/tell %a+ (.+)$").."'"))
    end
    assert(not player:drain())
end
assert(player:submit(inv.id,50,"Alt","Tavi",inv.channel,inv.first,inv.second,inv))
tellBoth("!offer2 1 50 Alt for Tavi")
for _,s in ipairs(officers) do
    assert(s.db.lots[1].bids.mira.char=="Tavi")
    assert(not s:line("Mira tells you, '!bid 1 95'"))
    assert(not s:line("Mira tells you, '!pass 1'"))
    assert(not s:line("Mira tells you, '!out 1 "..link.."'"))
    assert(not s:line("Mira tells the raid,  '!out 1'"))
    assert(s.db.lots[1].bids.mira.amount==50)
end
-- Preserve the original destination and verbs even if the bidder switches
-- profile. The two officers' own future defaults can also change mid-bid.
assert(player:rules({bidWord="give",passWord="drop"}))
for _,s in ipairs(officers) do
    assert(s:rules({lead="Rell",second="Nara",dual=true,bidWord="take",passWord="leave"}))
end
assert(player:withdraw(1))
tellBoth("!out 1")
assert(not player:withdraw(1))
assert(player:submit(1,65,"MT","Kestrel",inv.channel,inv.first,inv.second,inv))
tellBoth("!offer2 1 65 MT for Kestrel")
for _,s in ipairs(officers) do
    assert(s:line("Lyra tells you, 'OfFeR2 Main #1 45'"))
    assert(s:act("close",1))
    assert(not s:sync("approve",1) and not s:act("award",1))
end
assert(lead:verify(1,"Mira",true) and lead:sync("approve",1))
relay(lead,witness)
assert(not witness:accept("approval") and E.pending(witness.db,1)==1)
assert(witness:verify(1,"Mira",true) and not witness:act("award",1))
assert(witness:sync("approve",1))
relay(witness,lead)
assert(not lead:act("award",1) and lead:accept("approval"))
assert(lead:sync("approve",1))
relay(lead,witness)
assert(not witness:act("award",1) and witness:accept("approval"))
for _,s in ipairs(officers) do
    assert(s:act("award",1))
    local a=s.db.ledger[1]
    assert(a.item==name and a.itemId==42 and a.link==link and a.winner=="Kestrel" and a.cost==50)
    local public=P.report(s.db,s.p,1,s.night)
    assert(public:find(name,1,true) and not public:find("\x12",1,true))
end
local result="Award #1 to Kestrel for 50 DKP | "..link
assert(lead:drain()=="/3 "..result and not witness:drain())
assert(drop.status=="awarded")
assert(witness.inbox[1].status=="awarded" and witness.inbox[2].status=="unrolled")
assert(not lead:postResults("tell",1) and not lead:postResults("officertalk",1))
assert(not lead:postResults("raidloot",99))
assert(lead:postResults("raidloot",1))
rejoin(6,8)
assert(lead:drain()=="/8 "..result)
assert(lead:postResults("raidloot"))
rejoin(6,nil)
assert(not lead:drain()) -- No fallback to the old result slot.
local restored=client("Rell",130,2,5,P.clone(lead:save()))
assert(restored:postResults("raidloot") and restored:drain()=="/5 "..result)
assert(not restored:drain())
-- A guild can choose the add-on name as a trigger. Disambiguate an offer
-- with a # number from an actual opening call. Keep typed item names plain.
restored.p.announce=false
local rules=E.simpleRules()
rules.bidWord="bidwatch"
assert(restored:open("Band",2,rules))
assert(restored:line("Mira tells the raid,  'Bidwatch #2 35'"))
assert(restored:act("close",2) and restored:act("award",2))
assert(restored:postResults("raidloot"))
assert(restored:drain()=="/5 "..result)
assert(restored:drain()=="/5 Award #2 to Mira for 35 DKP | Band")
assert(not restored:drain())

-- A cancelled or already closed auction cannot issue a stale linked call
-- while a different live auction is still waiting its turn in the queue.
restored.p.announce=true
assert(restored:open(name,3,rules,nil,link))
assert(restored:open(name,4,rules,nil,link))
assert(restored:open(name,5,rules,nil,link))
assert(restored:act("cancel",3) and restored:act("close",4))
local live=assert(restored:drain())
assert(live:find("/rsay Bidwatch #5 | ",1,true)==1 and live:sub(-#link)==link)
assert(not restored:drain())
assert(restored:call(5) and not restored:call(5))
assert(restored:act('close',5) and restored:act('reopen',5))
assert(not restored:drain())
assert(restored:call(5) and restored:drain())
-- Suppress a queued countdown invalidated by an intervening extension.
local timer=S.new('Mira',0)
timer.p.announce=true
assert(timer:open('Emerald'))
assert(timer:drain())
timer:tick(30)
assert(timer:act('extend',1,15))
assert(not timer:drain())
timer:tick(31)
assert(timer:drain():find('extended'))
-- An officer can finish a review before the next 750 ms send slot. Their
-- peer still needs the original comparison code after the local award.
do
    local a,b=client("Rell",0,3),client("Nara",3,4)
    for _,s in ipairs({a,b}) do
        assert(s:rules({lead="Rell",second="Nara",dual=true}))
        assert(s:open("Topaz"))
        assert(s:line("Mira tells you, '!bid 1 50'"))
        assert(s:act("close",1) and s:sync("approve",1))
    end
    relay(a,b)
    assert(b:accept("approval"))
    assert(a:sync("approve",1))
    relay(a,b) -- duplicate of an already verified comparison
    assert(b:act("award",1))
    assert(not b:nightReset())
    local lost=assert(b:drain()) -- dropped in transit
    assert(not a:act("award",1))
    assert(b:sync("approve",1) and b:drain()==lost)
    assert(b:sync("approve",1))
    relay(b,a)
    assert(a:accept("approval") and a:act("award",1))
    assert(#b.db.ledger==1 and #a.db.ledger==1)
    assert(b:nightReset())
    assert(not b:sync("approve",1))
end

-- Use a legal offer in the invitation even if the minimum is off the
-- configured increment. Refresh it at send time when bids arrived first.
do
    local s=S.new("Rell",0)
    local r=E.simpleRules()
    r.routes.raid={min=21,multiple=5,step=8}
    assert(s:open("Sapphire",nil,r) and s:call(1))
    local buyer=S.new("Rey",0)
    local function receive(call)
        buyer:line("Rell tells the raid,  '"..call:match("^/rsay (.+)$").."'")
    end
    receive(assert(s:drain()))
    assert(#buyer.invitations==1 and buyer.invitations[1].amount==25)
    assert(s:call(1))
    assert(s:line("Mira tells the raid,  '!bid 1 45'"))
    receive(assert(s:drain()))
    assert(#buyer.invitations==1 and buyer.invitations[1].amount==55)
end
print("officers: linked lots, synchronized triggers, two tells, independent approval and result delivery passed")
