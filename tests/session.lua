package.path = "addon/?.lua;" .. package.path
local S, E, P = require("session"), require("engine"), require("profile")

-- Old profiles stored a startup checkbox, never the last window state.
-- Existing users should not get a surprise window on the first upgrade.
do
    local s=S.new("Rell",0)
    assert(s.visible)
    local old=P.clone(s:save())
    old.visible,old.p.launch,old.p.tourDone=nil,nil,true
    for _,flag in ipairs({true,false}) do
        old.p.autoOpen=flag
        local restored=S.new("Rell",1,P.clone(old))
        assert(not restored.visible and restored.p.tourDone and restored.p.launch=="last")
        restored.visible=true
        assert(S.new("Rell",2,P.clone(restored:save())).visible)
    end
end

-- The live extension shortcut stays local, including after loading an
-- older profile. It is never part of the shared auction rules.
do
    local s=S.new("Rell",0)
    local saved=s:save()
    saved.p.extension=nil
    assert(S.new("Rell",0,saved).p.extension==15)
    saved.p.extension=25
    local restored=S.new("Rell",0,saved)
    assert(restored.p.extension==25 and not restored.db.rules.extension)
    for _,v in ipairs({0,1.5,86401,"bad"}) do
        saved.p.extension=v
        assert(S.new("Rell",0,saved).p.extension==15)
    end
end

-- A fresh character can run an auction locally without joining extra
-- channels or sending automatic chat. Save the tour separately per character.
do
    local s = S.new("Rell", 0)
    assert(s.p.simple and not s.p.tourDone and s.p.outChannel == "raid" and not s.p.announce)
    assert(s.draft.method == "open" and s.draft.channels.raid and s.draft.quiet == 0)
    assert(not S.new("Rell", 1, P.clone(s:save())).p.tourDone)
    s.p.tourDone = true
    s = S.new("Rell", 5, P.clone(s:save()))
    assert(s.p.simple and s.p.tourDone and not S.new("Mira", 5).p.tourDone)
    local l = assert(s:open("Moonstone"))
    assert(not s:drain() and not s:line("Mira tells you, '!bid 1 25'"))
    assert(s:line("Mira tells the raid,  '!bid 1 25'"))
    assert(s:line("Lyra tells the raid,  '!bid 1 50 MT'"))
    assert(s:line("Lyra tells the raid,  '!pass 1'"))
    s:tick(60)
    assert(l.status == "live" and not s:drain())
    s:tick(65)
    assert(l.status == "review" and not s:drain())
    assert(s:act("award", 1) and s.db.ledger[1].cost == 25 and not s:drain())
end

-- Use separate state, clocks and local channel slots. The transport
-- below only turns outgoing slash commands into the other client's chat.
local lead, witness = S.new("Rell", 100), S.new("Nara", 250)
local officers = {lead, witness}
local function configure(s, slot)
    assert(not s:channel("raid", slot, true))
    assert(s:channel("LootCouncil", slot, true))
    assert(not s:channel("RaidBids", slot, false))
    local rules = E.defaults()
    rules.lead, rules.second, rules.dual = "Rell", "Nara", true
    assert(s:rules(rules))
    assert(next(s.db.players) == nil)
end
configure(lead, 1)
configure(witness, 7)

local function dispatch(from, to, sender, room, slot)
    local count = 0
    while true do
        local command = from:drain()
        if not command then break end
        local localSlot, frame = command:match("^/(%d+) (.+)$")
        assert(tonumber(localSlot) == from.p.slots.lootcouncil, command)
        local line = ("%s tells %s:%d, '%s'"):format(sender or from.name, room or "LootCouncil",
            slot or to.p.slots.lootcouncil, frame)
        to:line(line)
        count = count + 1
    end
    assert(count > 0)
    return count
end

-- The two players need not use the same layout. Changes to rules are
-- explicit proposals and can only be applied against the expected base.
assert(lead:view("board") and witness:view("mini"))
local changed = P.clone(lead.db.rules)
local original = P.encode(witness.db.rules)
changed.alt, changed.cap, changed.duration, changed.quiet = "cap", 70, 90, 12
changed.routes.tell = {step = 5, min = 20, multiple = 5, place = "raid", distance = 140}
assert(lead:rules(changed))
assert(lead:sync("rules"))
assert(dispatch(lead, witness, "Stranger") > 1)
assert(lead:sync("rules"))
dispatch(lead, witness, nil, "General")
assert(lead:sync("rules"))
dispatch(lead, witness, nil, nil, 1)
assert(not witness.proposal and next(witness.parts) == nil)
assert(lead:sync("rules"))
dispatch(lead, witness)
assert(witness.proposal and #witness.proposal.diff > 0 and P.encode(witness.db.rules) == original)
local localEdit = P.clone(witness.db.rules)
localEdit.cap = 68
assert(witness:rules(localEdit) and not witness:accept("rules"))
assert(witness.db.rules.cap == 68)
assert(lead:sync("rules"))
dispatch(lead, witness)
assert(witness:accept("rules"))
assert(P.encode(witness.db.rules) == P.encode(lead.db.rules))
assert(witness.p.view == "mini" and lead.p.view == "board")
assert(witness.p.slots.lootcouncil == 7 and lead.p.slots.lootcouncil == 1)

-- An invitation is bound to the rule set. An officer's acceptance must
-- never add the lot silently or apply a new policy from the invitation.
assert(lead:open("Crown of Starlight", 6))
assert(lead:sync("lot", 6))
dispatch(lead, witness)
assert(witness.invites[6] and not witness.db.lots[6])
local perLot=P.clone(lead.db.rules)
perLot.output, perLot.duration='guild', 160
assert(lead:open('Amulet', 8, perLot))
assert(lead:sync('lot', 8))
dispatch(lead, witness)
assert(witness.invites[6] and witness.invites[8])
assert(witness:accept('lot',8))
assert(witness.db.lots[8].rules.output=='guild' and witness.db.lots[8].rules.duration==160)
assert(witness.db.rules.output=='raid' and witness.invites[6] and not witness.invites[8])
assert(lead:act('cancel',8) and witness:act('cancel',8))
assert(witness:rules(localEdit) and not witness:accept("lot",6))
assert(witness:rules(changed) and witness:accept("lot",6))
assert(witness.db.lots[6].item == lead.db.lots[6].item)
assert(not lead:nightReset())
assert(not lead:sync("approve", 6))

local function nearby() return true, true, 32 end
local bidder = S.new("Mira", 100)
assert(not bidder:submit(6, 65, "Alt", "Tavi", "tell", "Rell", "rell"))
assert(not bidder:drain())
local function both(amount, tag, who, expected)
    assert(bidder:submit(6, amount, tag, who, "tell", "Rell", "Nara"))
    for _, officer in ipairs(officers) do
        local recipient, text = bidder:drain():match("^/tell (%a+) (.+)$")
        assert(recipient == officer.name)
        local accepted = officer:line("Mira tells you, '" .. text .. "'", nearby)
        assert((accepted ~= nil) == expected, officer.message)
    end
    assert(not bidder:drain())
end
-- An optional cap constrains a declared Alt offer. A later MT declaration
-- from the same sender must go to review, even for the same character.
both(65, "Alt", "Tavi", true)
both(75, "Alt", "Tavi", false)
for _, officer in ipairs(officers) do
    local row = officer.db.lots[6].bids.mira
    assert(row.amount == 65 and row.tag == "Alt" and row.char == "Tavi")
end
both(70, "Alt", "Tavi", true)
both(75, "MT", "Tavi", true)
for _, officer in ipairs(officers) do
    assert(#officer.ranked[6] == 1 and officer.ranked[6][1].tag == "MT")
    assert(not officer:verify(6, "Mira", true))
end
both(nil, nil, nil, true)
for _, officer in ipairs(officers) do
    assert(#officer.ranked[6] == 0 and E.pending(officer.db, 6) == 0)
end
both(125, "MT", "Kestrel", true)
for _, officer in ipairs(officers) do
    assert(next(officer.db.players) == nil)
    assert(officer.db.lots[6].bids.mira.char == "Kestrel")
    assert(not officer:line("Lyra tells the raid,  '!bid 6 105 Main'", nearby))
    assert(not officer:line("Lyra tells you, '!bid 6 105 Main'"))
end
assert(lead:line("Lyra tells you, '!bid 6 90 Main'", nearby))
assert(witness:line("Lyra tells you, '!bid 6 100 Main'", nearby))
for _, officer in ipairs(officers) do
    assert(officer:act("close", 6))
    assert(E.pending(officer.db, 6) == 1)
    assert(not officer:act("award", 6))
    assert(not officer:sync("approve", 6) and not officer:drain())
    assert(not officer:verify(6, "Kestrel", true)) -- review by sender
    assert(officer:verify(6, "Mira", true) and E.pending(officer.db, 6) == 0)
    assert(officer:sync("approve", 6))
    assert(not officer:act("award", 6))
end
dispatch(lead, witness)
dispatch(witness, lead)
for _, officer in ipairs(officers) do
    assert(not officer:accept("approval") and officer.message:find("mismatch"))
    assert(not officer:act("award", 6) and #officer.db.ledger == 0)
    assert(officer:act("reopen", 6))
    assert(not next(officer.db.lots[6].approvals))
    assert(officer:line("Lyra tells you, '!bid 6 110 Main'", nearby))
end

-- A comparison sent before the second close has no authority. A fresh
-- transmission of the same record after the second close should work.
assert(lead:act("close", 6) and E.pending(lead.db, 6) == 1)
assert(lead:verify(6, "Mira", true) and lead:sync("approve", 6))
dispatch(lead, witness)
assert(not witness.compare[6])
assert(witness:act("close", 6) and E.pending(witness.db, 6) == 1)
assert(lead:sync("approve", 6))
dispatch(lead, witness)
assert(not witness:accept("approval") and not witness:act("award", 6))
assert(not witness:sync("approve", 6) and not witness:drain())
assert(witness:verify(6, "Mira", true))
assert(lead:sync("approve", 6))
dispatch(lead, witness)
assert(witness.compare[6] and not witness:act("award", 6))
assert(witness:accept("approval") and not witness:act("award", 6))
assert(witness:sync("approve", 6))
dispatch(witness, lead)
assert(not lead:act("award", 6))
assert(lead:accept("approval"))
local restored = S.new("Rell", 3, P.clone(lead:save()))
assert(restored.p.view == "board" and not restored:act("award", 6))
assert(lead:act("award", 6) and not lead:act("award", 6))
assert(#lead.db.ledger == 1 and lead.db.ledger[1].winner == "Kestrel")
local text, n = P.report(lead.db, lead.p, nil, lead.night)
assert(n == 1 and text:find("Kestrel") and text:find("115 DKP"))
assert(not text:find("Lyra") and not text:find("125") and not text:find("!bid"))
assert(lead:sync("report"))
dispatch(lead,witness)
assert(witness.sharedReport.text==P.report(lead.db,lead.p,6,lead.night))
lead.reportId=nil
assert(lead:sync("report"))
dispatch(lead,witness)
assert(witness.sharedReport.from=="Rell" and witness.sharedReport.text==text)
assert(not witness:drain() and #witness.db.ledger==0)
assert(lead:nightReset() and #lead.db.ledger == 1)
assert(P.report(lead.db, lead.p, nil, lead.night) == "")

-- An explicit decision on a losing offer matters even when it has no
-- effect on the visible winner or second price. One monitor cannot accept
-- the other monitor's code in place of checking the declaration.
local left, right = S.new("Rell", 0), S.new("Nara", 10)
configure(left, 5)
configure(right, 3)
for _, monitor in ipairs({left, right}) do
    assert(monitor:open("Band", 8))
    assert(monitor:line("Mira tells you, '!bid 8 120 Main'"))
    assert(monitor:line("Lyra tells you, '!bid 8 90 Main'"))
    assert(monitor:line("Torren tells you, '!bid 8 45 Alt'"))
    assert(monitor:act("close", 8))
    assert(E.pending(monitor.db, 8) == 1)
    assert(not monitor:sync("approve", 8) and not monitor:drain())
    assert(not monitor:act("award", 8))
end
assert(left:verify(8, "Torren", true))
assert(right:verify(8, "Torren", false))
assert(#left.ranked[8] == 3 and #right.ranked[8] == 2)
for _, monitor in ipairs({left, right}) do
    assert(E.pending(monitor.db, 8) == 0)
    assert(E.winner(monitor.db, 8).char == "Mira" and E.price(monitor.db, 8) == 95)
    assert(monitor:sync("approve", 8))
end
dispatch(left, right)
dispatch(right, left)
for _, monitor in ipairs({left, right}) do
    assert(not monitor:accept("approval") and monitor.message:find("mismatch"))
    assert(not monitor:act("award", 8))
end

-- Ordinary main bids for somebody else also require review. In a
-- single-officer auction the review gate is independent of comparison.
local solo = S.new("Rell", 0)
local soloRules = E.defaults()
soloRules.alt = "free"
assert(solo:rules(soloRules))
assert(solo:open("Amulet", 2))
assert(solo:line("Mira tells you, '!bid 2 4500 Main for Kestrel'"))
assert(solo:line("Kestrel tells you, '!bid 2 3200 Alt'"))
assert(solo:line("Lyra tells you, '!bid 2 500 Main'"))
assert(next(solo.db.players) == nil)
assert(solo:act("close", 2) and E.pending(solo.db, 2) == 2)
assert(not solo:act("award", 2))
assert(solo:verify(2, "Mira", false) and E.pending(solo.db, 2) == 1)
assert(not solo:act("award", 2))
assert(solo:verify(2, "Kestrel", true) and E.pending(solo.db, 2) == 0)
assert(solo:act("award", 2))
assert(solo.db.ledger[1].winner == "Kestrel" and solo.db.ledger[1].cost == 505)

-- A different officer channel requires fresh review and approval.
do
    local a,b=S.new("Rell",0),S.new("Nara",10)
    configure(a,1)
    configure(b,3)
    for _,o in ipairs({a,b}) do
        assert(o:open("Emerald"))
        assert(o:line("Mira tells you, '!bid 1 45'"))
        assert(o:act("close",1))
        assert(o:sync("approve",1))
    end
    dispatch(a,b)
    dispatch(b,a)
    assert(a:accept("approval") and a:channel("NewCouncil",2,true))
    assert(not a:act("award",1) and not a:accept("approval"))
end

-- Do not leave a late close announcement after an award or new night.
do
    local s=S.new("Rell",0)
    s.p.announce=true
    assert(s:open("Emerald") and s:drain())
    assert(s:line("Mira tells the raid,  '!bid 1 45'"))
    assert(s:act("close",1) and s:act("award",1))
    assert(s:drain():find("Award #1",1,true))
    assert(s:nightReset())
    s:tick(1)
    assert(not s:drain())
    configure(s,1)
    for _,path in ipairs({"/api/webhooks/","/api/v10/webhooks/","/API/V10/WEBHOOKS/"}) do
        assert(not s:open(path) and not s:send("raid",path))
        s.p.label,s.p.sessionOnly=path,false
        assert(not s:sync("report") and not s:drain())
    end
end

-- Two-officer mode should never duplicate public countdown calls.
local timer = S.new("Rell", 0)
configure(timer, 3)
timer.p.announce = true
local lot = assert(timer:open("Fireglass Loop", 6))
assert(timer:drain():find("^/rsay "))
timer:tick(55)
assert(timer:drain():find("5s"))
assert(timer:line("Mira tells you, '!bid 6 50 MT'", nearby))
timer:tick(55)
assert(lot.deadline == 70 and timer:drain():find("extended"))
timer:tick(60)
assert(timer:drain():find("10s"))
assert(timer:line("Mira tells you, '!pass 6'", nearby))
timer:tick(70)
assert(lot.status == "review" and timer:drain():find("closed"))
assert(not timer:act("award", 6) and not timer:drain())
witness.p.announce = true
assert(witness:open("Fireglass Loop", 7))
witness:tick(340)
assert(not witness:drain())

-- Restore interrupted auctions to review, retaining display preferences
-- but no stale commands or peer authorizations.
local open = S.new("Sol", 60)
assert(open:open("Amulet"))
assert(open:view("mini") and open:send("raid", "Reminder"))
local resumed = S.new("Sol", 0, P.clone(open:save()))
assert(resumed.db.lots[1].status == "review" and resumed.p.view == "mini" and not resumed:drain())
-- View switching is local. Auto switch by live count until an explicit
-- selection. The same lot and bids survive both kinds of transition.
local public = S.new("Orla", 10)
public.p.compactAt, public.p.boardAt = 1, 2
assert(public:channel("RaidBids", 2, false))
local openRules = E.defaults()
openRules.method, openRules.channels = "open", {raidbids = true, raid = true}
openRules.routes.raidbids = {min = 25, step = 10, place = "range", distance = 50}
assert(public:rules(openRules))
assert(public:open("Signet") and P.view(public.p, public.live) == "mini")
assert(not public:line("Mira tells RaidBids:2, 'bid 1 25 Main'"))
assert(public:line("Mira tells RaidBids:2, 'bid 1 25 Main'", nearby))
assert(not public:line("Lyra tells RaidBids:2, '!bid 1 30 Main'", nearby))
assert(public:line("Lyra tells the raid,  '!bid 1 30 Main'"))
assert(public:open("Mantle") and P.view(public.p, public.live) == "board")
assert(public:view("desk") and P.view(public.p, public.live) == "desk")
assert(public.live == 2 and #public.ranked[1] == 2)
assert(public:line("Lyra tells the raid,  '!pass 1'"))
assert(public.ranked[1][1].char == "Mira" and #public.ranked[1] == 1)
assert(public:send("raidbids", "Bids open") and public:drain() == "/2 Bids open")
assert(public:send("raid", "Expired", nil, public.now + 2))
public:tick(13)
assert(not public:drain())

-- Three lots overlap. The bidder and officer use different slots for the
-- same joined channel. Changes to future rules cannot retarget an open lot.
do
    local officer, sender = S.new("Rell", 100), S.new("Mira", 100)
    assert(officer:channel("RaidBids", 3, false))
    assert(sender:channel("RaidBids", 2, false))
    officer.p.announce = true
    local function openLot(id, item, channel, output, duration, quiet, warning, command)
        local r = E.defaults()
        r.method = channel == "tell" and "second" or "open"
        r.channels, r.output = {[channel] = true}, output
        r.duration, r.quiet, r.warnings = duration, quiet, {warning}
        local l = assert(officer:open(item, id, r))
        local call = assert(officer:drain())
        assert(call:find(command .. " Bidwatch #" .. id, 1, true) == 1, call)
        return l
    end
    local raid = openLot(12, "Public", "raid", "raid", 60, 0, 15, "/rsay")
    local named = openLot(13, "Named", "raidbids", "raidbids", 30, 10, 5, "/3")
    local sealed = openLot(14, "Sealed", "tell", "guild", 90, 0, 10, "/guildsay")
    assert(officer.live == 3)
    local newRules = E.defaults()
    newRules.method, newRules.channels, newRules.output = "open", {group = true}, "group"
    assert(officer:rules(newRules))

    local function deliver(prefix, via, expected)
        local cmd = assert(sender:drain())
        assert(cmd == prefix .. " " .. expected, cmd)
        assert(officer:line("Mira " .. via .. ", '" .. expected .. "'"), officer.message)
    end
    assert(sender:submit(12, 40, "Main", nil, "raid", "", ""))
    assert(sender:submit(13, 60, "Main", nil, "raidbids", "", ""))
    assert(sender:submit(14, 90, "Main", nil, "tell", "Rell", "Nara"))
    deliver("/rsay", "tells the raid", "!bid 12 40 Main")
    deliver("/2", "tells RaidBids:3", "!bid 13 60 Main")
    deliver("/tell Rell", "tells you", "!bid 14 90 Main")
    assert(sender:drain() == "/tell Nara !bid 14 90 Main")
    assert(not sender:drain())
    assert(sender.outgoing[12].channel == "raid" and sender.outgoing[13].channel == "raidbids")
    assert(sender.outgoing[14].first == "Rell" and sender.outgoing[14].second == "Nara")
    assert(not officer:line("Mira tells the group, '!bid 12 100 Main'"))
    assert(not officer:line("Mira tells you, '!bid 12 100 Main'"))
    assert(not officer:line("Mira tells the raid, '!bid 13 100 Main'"))
    assert(not officer:line("Mira tells RaidBids:2, '!bid 13 100 Main'"))
    assert(not officer:line("Mira tells RaidBids:2, '!pass 13'"))
    assert(not officer:line("Mira tells the raid, '!pass 14'"))
    assert(not officer:line("Mira tells the group, '!pass 12'"))
    assert(raid.bids.mira.amount == 40 and named.bids.mira.amount == 60 and sealed.bids.mira.amount == 90)

    -- Withdraw older offers out of sequence using their original destinations.
    sender.p.outChannel, sender.p.receiver, sender.p.witness = "guild", "Orla", ""
    assert(not sender:withdraw(99))
    assert(sender:withdraw(12))
    deliver("/rsay", "tells the raid", "!pass 12")
    assert(not raid.bids.mira and named.bids.mira and sealed.bids.mira)
    assert(sender:withdraw(14))
    deliver("/tell Rell", "tells you", "!pass 14")
    assert(sender:drain() == "/tell Nara !pass 14")
    assert(not sealed.bids.mira and named.bids.mira)
    assert(sender:withdraw(13))
    deliver("/2", "tells RaidBids:3", "!pass 13")
    assert(not named.bids.mira and not sender:drain())
    assert(officer:line("Mira tells RaidBids:3, '!bid 13 65 Main'"))

    local function callAt(t, prefix, id, details)
        officer:tick(t)
        local line = assert(officer:drain())
        assert(line:find(prefix .. " Lot #" .. id .. " ", 1, true) == 1, line)
        assert(line:find(details, 1, true) and not officer:drain(), line)
    end
    callAt(125, "/3", 13, "5s")
    assert(officer:line("Mira tells RaidBids:3, '!bid 13 70 Main'"))
    callAt(125, "/3", 13, "extended")
    assert(raid.deadline == 160 and named.deadline == 135 and sealed.deadline == 190)
    callAt(130, "/3", 13, "5s")
    callAt(135, "/3", 13, "closed")
    assert(officer.live == 2 and named.status == "review")
    callAt(145, "/rsay", 12, "15s")
    callAt(160, "/rsay", 12, "closed")
    assert(officer.live == 1 and raid.status == "review")
    callAt(180, "/guildsay", 14, "10s")
    callAt(190, "/guildsay", 14, "closed")
    assert(officer.live == 0 and sealed.status == "review")
end

-- Link capture is local to the selected officer channel. A copy can be
-- released, restored, queued or opened exactly once until cancelled.
do
    local s = S.new("Rell", 0)
    configure(s, 6)
    s.p.pairOnly, s.p.autoCollect = true, false
    local raw = "\x1200002A" .. ("0"):rep(50) .. "Moonstone\x12"
    local function extract(body)
        local links = {}
        for link in body:gmatch("\x12[^\x12]+\x12") do
            links[#links + 1] = {type = 0, link = link, text = "Moonstone"}
        end
        return links
    end
    local function parse(link)
        if link == raw then return {itemID = 42, itemName = "Moonstone"} end
    end
    local function receive(header, body)
        return s:line(header .. ", '" .. (body or raw) .. "'", nil, extract, parse)
    end
    local peer = "Nara tells LootCouncil:6"
    assert(not receive(peer))
    s.p.autoCollect = true
    assert(not receive("Nara tells LootCouncil:1"))
    assert(not receive("Nara tells General:6"))
    assert(not receive("Lyra tells LootCouncil:6"))
    assert(not receive("Nara tells you"))
    assert(#s.inbox == 0)
    assert(receive(peer, raw .. " and " .. raw) == 2)
    assert(receive("You tell LootCouncil:6") == 1)
    assert(#s.inbox == 3 and s.inbox[3].sender == "Rell")
    s.p.skipDuplicates = true
    assert(receive(peer) == 0 and #s.inbox == 3)
    s.p.skipDuplicates = false
    assert(s.live == 0 and #s.orders == 0 and not s:drain())
    local a, b = s.inbox[1], s.inbox[2]
    assert(a.key ~= b.key and a.itemId == 42 and b.sender == "Nara" and b.link == raw)
    assert(s:release(a.key) and a.status == "released" and b.status == "unrolled")
    assert(not s:enqueue("", nil, a.key) and not s:drain())
    assert(s:release(a.key, true) and a.status == "unrolled")

    local r = E.defaults()
    r.duration = 43
    assert(s:enqueue("", r, a.key) and a.status == "queued")
    r.duration = 20
    assert(not s:enqueue("", r, a.key))
    assert(s:dequeue(1, true) and a.status == "auction")
    local l = s.db.lots[a.lot]
    assert(l.item == "Moonstone" and l.itemId == 42 and l.rules.duration == 43)
    assert(not s:open("", nil, r, a.key))
    assert(not receive("Mira tells you", "!bid " .. l.id .. " 55 Main " .. raw))
    assert(not next(l.bids))
    assert(s:act("cancel", l.id) and a.status == "unrolled")
    assert(s:enqueue("", r, b.key) and s:dequeue(1, false) and b.status == "unrolled")
    local again = assert(s:open("", nil, r, b.key))
    assert(s:line("Mira tells you, '!bid " .. again.id .. " 55 Main'"))
    assert(s:act("close", again.id) and s:act("award", again.id))
    assert(b.status == "awarded" and a.status == "unrolled")
    local loaded = S.new("Rell", 8, P.clone(s:save()))
    assert(loaded:sourceDrop(b.key).status == "awarded")
    assert(loaded:sourceDrop(a.key).link == raw and loaded.nextDrop == s.nextDrop)
end

-- A matching displayed roll can be reviewed, never applied automatically.
-- Without a unique range there is no reliable link to a specific item.
local rolls = S.new("Judge", 0)
local rollRules = E.defaults()
rollRules.method = "roll"
assert(rolls:rules(rollRules) and rolls:open("Trinket"))
local function rolled()
    rolls:line("**A Magic Die is rolled by Tavi -- RNJesus be with you.")
    rolls:line("**It could have been any number from 0 to 100, but this time it turned up a 90.")
end
rolled()
assert(#rolls.incoming == 1 and rolls.roll.sender == "Tavi" and rolls.roll.amount == 90)
assert(rolls.roll.id == 1 and not next(rolls.db.lots[1].bids))
assert(rolls:open("Bracelet"))
rolled()
assert(#rolls.incoming == 1 and not next(rolls.db.lots[2].bids))
print("session: officer sync, manual tag decisions, approvals, layouts, reports, timers, routes, inbox and rolls passed")
