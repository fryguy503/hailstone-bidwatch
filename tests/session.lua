package.path = "addon/?.lua;" .. package.path
local S, E, P = require("session"), require("engine"), require("profile")

-- Use separate state, clocks, rosters and local channel slots. The transport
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
    assert(E.register(s.db, "Mira", {
        mains = {"Mira", "Kestrel", "Thorne"}, alts = {"Tavi"}, balance = 160,
    }))
    assert(E.register(s.db, "Lyra", {balance = 200}))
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
changed.registered, changed.cap, changed.duration, changed.quiet = true, 70, 90, 12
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
assert(witness.proposal and #witness.proposal.diff > 0 and witness.db.rules.cap == 75)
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
assert(witness.invite and not witness.db.lots[6])
assert(witness:rules(localEdit) and not witness:accept("lot"))
assert(witness:rules(changed) and witness:accept("lot"))
assert(witness.db.lots[6].item == lead.db.lots[6].item)
assert(not lead:nightReset())
assert(not lead:sync("approve", 6))

local function nearby() return true, true, 32 end
local bidder = S.new("Mira", 100)
assert(not bidder:submit(6, 65, "Alt", "Tavi", "tell", "Rell", "rell"))
assert(not bidder:drain())
local function both(amount, tag, who, shouldPass)
    assert(bidder:submit(6, amount, tag, who, "tell", "Rell", "Nara"))
    for _, officer in ipairs(officers) do
        local recipient, text = bidder:drain():match("^/tell (%a+) (.+)$")
        assert(recipient == officer.name)
        local accepted = officer:line("Mira tells you, '" .. text .. "'", nearby)
        assert((accepted ~= nil) == shouldPass, officer.message)
    end
    assert(not bidder:drain())
end
both(65, "Alt", "Tavi", true)
both(70, "MT", "Tavi", false)
assert(E.available(lead.db, "Mira") == 95)
both(nil, nil, nil, true)
assert(E.available(lead.db, "Mira") == 160)
both(125, "MT", "Kestrel", true)
for _, officer in ipairs(officers) do
    assert(officer.db.lots[6].bids.mira.char == "Kestrel")
    assert(not officer:line("Lyra tells the raid,  '!bid 6 105 Main'", nearby))
    assert(not officer:line("Lyra tells you, '!bid 6 105 Main'"))
end
assert(lead:line("Lyra tells you, '!bid 6 90 Main'", nearby))
assert(witness:line("Lyra tells you, '!bid 6 100 Main'", nearby))
for _, officer in ipairs(officers) do
    assert(officer:act("close", 6))
    assert(not officer:act("award", 6))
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
assert(lead:act("close", 6) and lead:sync("approve", 6))
dispatch(lead, witness)
assert(not witness.compare[6])
assert(witness:act("close", 6))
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
assert(lead.db.players.mira.balance == 45 and lead.db.players.lyra.balance == 200)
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
assert(lead:nightReset() and lead.db.players.mira.balance == 45)
assert(P.report(lead.db, lead.p, nil, lead.night) == "")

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
print("session: officer sync, approval gates, layouts, reports, timers, routes and roll review passed")
