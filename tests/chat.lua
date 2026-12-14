package.path = "addon/?.lua;" .. package.path
local C = require("chat")

-- Incoming common-language templates, including the double space in RoF2 raid.
local incoming = {
    {"Mira tells the raid,  '!bid 6 125 MT for Kestrel'", "raid", "/rsay"},
    {"Mira tells the raid, '!bid 6 125 MT for Kestrel'", "raid", "/rsay"},
    {"Mira tells you, '!bid 6 125 MT for Kestrel'", "tell", "/tell Nara"},
    {"Mira tells the group, '!bid 6 125 MT for Kestrel'", "group", "/gsay"},
    {"Mira tells the guild, '!bid 6 125 MT for Kestrel'", "guild", "/guildsay"},
    {"Mira says, '!bid 6 125 MT for Kestrel'", "say", "/say"},
    {"Mira auctions, '!bid 6 125 MT for Kestrel'", "auction", "/auction"},
    {"Mira tells RaidBids:10, '!bid 6 125 MT for Kestrel'", "raidbids", "/10", 10},
}
local expected = "!bid 6 125 MT for Kestrel"
assert(C.compose(6, 125, "mt", "Kestrel") == expected)
for _, row in ipairs(incoming) do
    local msg = assert(C.parse(row[1]))
    assert(msg.sender == "Mira" and msg.channel == row[2] and msg.text == expected and msg.slot == row[4])
    assert(C.send(msg.channel, msg.text, "Nara", msg.slot) == row[3] .. " " .. expected)
end

for _, line in ipairs({
    "You told Nara, '!bid 6 125'", "You tell RaidBids:1, '!pass 1'", "You tells you, '!bid 6 125'",
    "Other.Mira tells you, '!bid 6 125'", "Mira told you, '!pass 1'", "Mira tells you, in Orcish, '!pass 1'",
    "You tell your raid, '!bid 6 125'", "Mira tells #Loot, '!pass 1'", "Mira tells raid:1, '!pass 1'",
    "Mira tells Loot:0, '!pass 1'", "Mira tells Loot:11, '!pass 1'", "Mira tells Loot:1, 'abc'xyz",
    "Mira says, '!bid 6 125'\nMira tells you, '!pass 6'", "Mira says, '\18!bid 6 125\18'",
}) do assert(not C.parse(line), line) end

for _, body in ipairs({expected, " bid #06 MT 125 FOR Kestrel ", " !BID   mT 6  125 for Kestrel"}) do
    local bid = assert(C.command(body))
    assert(bid.id == 6 and not bid.pass and bid.amount == 125 and bid.tag == "MT" and bid.char == "Kestrel")
end
assert(C.command("!bid 6 70 alt").tag == "Alt")
assert(C.command("!bid 6 70").tag == nil)
assert(C.command("bid 6 main 70").tag == "Main")
assert(C.compose(6, nil) == "!pass 6" and C.command("PASS #06").pass)
for _, cmd in ipairs({
    "pass 6 alt", "bid 6 0", "!pass 0", "bid 2 -2", "bid 2 4.2", "bid 2 1e4", "bid 4 100000001",
    "bid 3 20 alt MT", "bid 3 20 for Foo for Bar", "bid 3 20 mt for", "bid 3 20 x", "bid 3 20\n",
    "Mira says, '!bid 1 23'", "!bid 2 34;!pass 4", "bid 4 50 for A;B", "view 1", "!!bid 6 20",
}) do assert(not C.command(cmd), cmd) end
assert(not C.compose(5, 2.5) and not C.compose(1, 5, "Alt", "Tavi\n"))
assert(not C.send("tell", expected, "Rell hi") and not C.send("raidbids", expected, nil, 11))
assert(not C.send("raidbids", expected) and not C.send("raid", expected, nil, 1))
for _, bad in ipairs({"a\nb", "/" .. "tell", "%T", " $" .. "{Me.Name}", ("a"):rep(513), " "}) do
    assert(not C.send("raid", bad))
end

local first = "**A Magic Die is rolled by Mira -- RNJesus be with you."
local second = "**It could have been any number from 0 to 100, but this time it turned up a 0."
assert(not C.roll(second, 9) and not C.roll(first, 10))
local roll = assert(C.roll(second, 10))
assert(roll.sender == "Mira" and roll.low == 0 and roll.high == 100 and roll.amount == 0)
assert(not C.roll(second, 10))
assert(not C.roll(first, 10) and not C.roll(second, 12))
assert(not C.roll(first, 13) and not C.roll("unrelated", 13) and not C.roll(second, 13))
assert(not C.roll(first, 14) and not C.roll(second:gsub("a 0", "a 101"), 14))
local single = "**A Magic Die is rolled by Mira. " .. second:sub(3)
assert(C.roll(single).amount == 0 and not C.roll("Mira says, '" .. single .. "'"))

assert(C.digest("hello") == "4f9f2cab")
local bytes = {}
for i = 0, 255 do bytes[#bytes + 1] = string.char(i) end
local all = table.concat(bytes):rep(16)
for _, size in ipairs({1, 2, 3, 127, 128, 129, 256, 257, 4096}) do
    local source, cache = all:sub(1,size), {}
    local frames = assert(C.encode(("a"):rep(12), ("b"):rep(32), source))
    assert(#frames == math.ceil(size / 128))
    local msg
    for i = #frames, 1, -1 do
        assert(#frames[i] < 245 and C.send("loot", frames[i], nil, 5))
        assert(msg == nil)
        msg = C.receive(cache, "Rell", frames[i], 12)
        if i > 1 then assert(not C.receive(cache, "Rell", frames[i], 13)) end
    end
    assert(msg and msg.text == source and msg.kind == ("a"):rep(12) and msg.token == ("b"):rep(32))
    assert(next(cache) == nil)
end

local chunks = assert(C.encode("lot", 6, ("a"):rep(129)))
local cache = {}
assert(not C.receive(cache, "Rell", chunks[1], 1))
assert(not C.receive(cache, "Nara", chunks[2], 1))
assert(C.receive(cache, "rell", chunks[2], 2).token == "6")
assert(not C.receive(cache, "Nara", chunks[1], 91)) -- stale second fragment
local _, err = C.receive(cache, "Nara", chunks[2]:gsub("YQ$", "Yg"), 91)
assert(err and err:find("checksum"))
assert(not C.encode("rules", "bad tok", "x"))
assert(not C.encode("a", "b", all .. "a"))
assert(not C.receive({}, "Rell", "!bw1 lot 4 1/1 12345678 _", 1))
assert(not C.receive({}, "Rell", "!bw1 lot 4 1/1 12345678 Yf", 1)) -- trailing bits
for i = 1, 16 do
    assert(not C.receive(cache, "Nara", C.encode("lot", i, all:sub(1,129))[1], 92))
end
local _, limit = C.receive(cache, "Nara", C.encode("lot", 17, all:sub(1,129))[1], 93)
assert(limit and limit:find("pending"))
print("chat: channels, bids, passes, rolls, message framing and corruption checks passed")
