-- Formatted mq.event lines can be relayed or produced locally. They are
-- observations for review, never authorization to apply settings or award.
local C = {}
C.words = require("engine").words

local function name(s)
    return type(s) == "string" and #s <= 63 and s:match("^[A-Za-z]+$") and s:lower() ~= "you"
end

local function plain(s, max)
    return type(s) == "string" and #s > 0 and #s <= max and not s:find("%c")
end

local function integer(s, low, high)
    if type(s) == "string" and #s <= 10 and s:match("^%d+$") then s = tonumber(s) end
    if type(s) == "number" and s >= low and s <= high then return math.tointeger(s) end
end

-- English common-language templates in Hailstone docs/protocol/rof2-packets.md.
-- Raid (5112) may leave two spaces before the opening quote. Joined UCS
-- (6723) includes the recipient's own channel number.
local incoming = {
    ["tells you"] = "tell", ["tells the raid"] = "raid",
    ["tells the group"] = "group", ["tells the guild"] = "guild",
    says = "say", auctions = "auction",
}
local outgoing = {
    tell = "/tell", raid = "/rsay", group = "/gsay",
    guild = "/guildsay", say = "/say", auction = "/auction",
}
local echoes = {
    ["tell your raid"] = "raid", ["tell your party"] = "group",
    ["say to your guild"] = "guild", say = "say", auction = "auction",
}

local function named(channel)
    return #channel <= 63 and channel:match("^[a-z][a-z0-9_%-]*$") and not outgoing[channel]
end

function C.parse(line)
    if not plain(line, 2047) then return end
    local who, verb, body = line:match("^([A-Za-z]+) ([^,]+), +'(.+)'$")
    if not name(who) then return end
    local channel, slot = incoming[verb]
    if not channel then
        local room, n = verb:match("^tells ([A-Za-z][A-Za-z0-9_%-]*):([1-9]%d?)$")
        if not room then return end
        channel, slot = room:lower(), tonumber(n)
        if slot > 10 or not named(channel) then return end
    end
    return {sender = who, channel = channel, slot = slot, text = body}
end

-- Keep the local echo path out of the incoming invitation and officer parsers.
-- Hailstone echoes ordinary chat locally. Joined channels (6722) and tells
-- (1400) come back from the server. A tell to someone else is not our bid.
function C.selfBid(line, me)
    if type(line)~="string" or line:sub(1,4)~="You " or not plain(line,2047) or not name(me) then return end
    local verb, body = line:match("^You ([^,]+), +'(.+)'$")
    if not verb then return end
    local channel, slot = echoes[verb]
    if not channel then
        local target = verb:match("^told ([A-Za-z]+)$")
        if target and target:lower()==me:lower() then
            channel = "tell"
        else
            local room, n = verb:match("^tell ([A-Za-z][A-Za-z0-9_%-]*):([1-9]%d?)$")
            if not room then return end
            channel, slot = room:lower(), tonumber(n)
            if slot>10 or not named(channel) then return end
        end
    end
    return {sender=me, channel=channel, slot=slot, text=body}
end

-- keepLinks preserves 0x12-delimited tags. Only look for item suggestions
-- in joined channels (6722 self echo or 6723 incoming). C.parse intentionally
-- rejects these lines, including any apparent command in an item label.
-- Let Hailstone's parsers handle RoF2 and wide bodies, sockets and labels.
function C.items(line, extractLinks, parseItemLink)
    if type(line) ~= "string" or #line > 2047 or not line:find("\x120", 1, true)
        or line:find("[\x00-\x11\x13-\x1f\x7f]") or type(extractLinks) ~= "function"
        or type(parseItemLink) ~= "function" then return end
    local who, verb, room, n, body = line:match(
        "^([A-Za-z]+) (tells?) ([A-Za-z][A-Za-z0-9_%-]*):([1-9]%d?), '(.+)'$")
    if not room or tonumber(n) > 10 or not named(room:lower()) then return end
    local own = who == "You" and verb == "tell"
    if not own and (not name(who) or verb ~= "tells") then return end

    local ok, links = pcall(extractLinks, body)
    if not ok or type(links) ~= "table" then return end
    local items = {}
    for i = 1, math.min(#links, 11) do
        local entry = links[i]
        local raw = type(entry) == "table" and entry.type == 0 and entry.link
        if type(raw) == "string" and raw:match("^\x120[^\x12]+\x12$") and body:find(raw, 1, true) then
            local valid, item = pcall(parseItemLink, raw)
            if valid and type(item) == "table" and type(item.itemID) == "number"
                and integer(item.itemID, 1, 0xffffffff) and plain(item.itemName, 512)
                and item.itemName:find("%S") then
                items[#items + 1] = {id = item.itemID, name = item.itemName, link = raw}
            end
        end
    end
    if #items > 0 then
        return {sender = who, own = own, channel = room:lower(), slot = tonumber(n), items = items}
    end
end

-- Match the paths rejected by the external report helper, including
-- versioned Discord API URLs. Reject before officer messages are encoded.
function C.hasWebhook(text)
    local lower=text:lower()
    return lower:find('/api/webhooks/',1,true) or lower:find('/api/v%d+/webhooks/')
end

-- Use a freshly resolved slot for a joined channel. Never fall back to
-- the selected chat window or interpolate user text into a command name.
function C.send(channel, text, target, slot)
    if type(channel) ~= "string" then return nil, "Choose a channel" end
    channel = channel:lower()
    if not plain(text, 512) or not text:find("%S") or text:find("^ *[/;]")
        or text:find("${", 1, true) or text:find("%%[TtMmSsOoPpRr]") then
        return nil, "Use one plain line up to 512 bytes without chat substitutions"
    end
    if C.hasWebhook(text) then return nil,"Remove webhook links before sending." end
    local cmd = outgoing[channel]
    if cmd then
        if slot ~= nil then return nil, "Choose a distinct channel name" end
        if channel == "tell" then
            if not name(target) then return nil, "Choose a player for the tell" end
            cmd = cmd .. " " .. target
        end
    else
        slot = integer(slot, 1, 10)
        if not named(channel) or not slot then return nil, "Select a joined chat channel" end
        cmd = "/" .. slot
    end
    return cmd .. " " .. text
end

local tags = {mt = "MT", main = "Main", ma = "MA", alt = "Alt"}
local function tag(s)
    return type(s) == "string" and tags[s:lower()] or nil
end

function C.compose(id, amount, designation, char, rules)
    id = integer(id, 1, 999999999)
    if not id then return nil, "Invalid lot number" end
    local bid, pass, why = C.words(rules)
    if not bid then return nil, why end
    -- Bidders can have their own unrelated default rules. Only apply
    -- restrictions from a live local lot, invitation or its withdrawal shortcut.
    if rules and rules.id==id then
        if rules.canPass==false and amount==nil then return nil, "Withdrawals are disabled for this lot." end
        if amount and rules.alt=="disabled" and tag(designation)=="Alt" then
            return nil, "Alt bidding is disabled for this lot."
        end
        if amount and (not rules.ma or rules.ma=="disabled") and tag(designation)=="MA" then
            return nil, "Main Alt bidding is disabled for this lot."
        end
    end
    if amount == nil then return "!" .. pass .. " " .. id end
    amount = integer(amount, 1, 100000000)
    if not amount then return nil, "Enter a positive whole bid" end
    local text = "!" .. bid .. " " .. id .. " " .. amount
    if designation ~= nil and designation ~= "" then
        local t = tag(designation)
        if not t then return nil, "Choose Main, MT, MA or Alt" end
        text = text .. " " .. t
    end
    if char ~= nil and char ~= "" then
        if not name(char) then return nil, "Invalid character name" end
        text = text .. " for " .. char
    end
    return text
end

local function commandStart(text)
    if not plain(text, 160) then return end
    local verb, args = text:match("^ *!?([A-Za-z][A-Za-z0-9]*) +(.+)$")
    if verb and #verb <= 16 then return verb:lower(), args end
end

local function lotId(word)
    return integer((word:gsub("^#", "")), 1, 999999999)
end

-- Resolve a possible lot before checking its own frozen trigger pair. Never
-- accept a bid or withdrawal until C.command has checked the entire message.
function C.commandLot(text)
    local _, args = commandStart(text)
    if not args then return end
    local first, second = args:match("^([^ ]+) *([^ ]*)")
    if first then return lotId(tag(first) and second or first) end
end

function C.command(text, rules)
    local verb, args = commandStart(text)
    if not verb then return end
    local bidWord, passWord = C.words(rules)
    if verb ~= bidWord and verb ~= passWord then return end
    local words = {}
    for word in args:gmatch("[^ ]+") do
        if #words >= 5 then return end
        words[#words + 1] = word
    end
    -- Recipient is an explicit suffix. The tag can precede or follow the
    -- amount, or come first. Reject unknown or duplicate tags.
    local pass, char, designation = verb == passWord
    if not pass and #words >= 2 and words[#words - 1]:lower() == "for" then
        char = table.remove(words)
        table.remove(words)
        if not name(char) then return end
    end
    if not pass then
        for i = #words, 1, -1 do
            local t = tag(words[i])
            if t then
                if designation then return end
                designation = t
                table.remove(words, i)
            end
        end
    end
    if #words ~= (pass and 1 or 2) then return end
    local id = lotId(words[1])
    local amount = integer(words[2], 1, 100000000)
    if not id or (not pass and not amount) then return end
    return {id = id, amount = amount, tag = designation, char = char, pass = pass}
end

-- RandomReply produces adjacent system lines (1086 then 1087). Feed all
-- lines in order and clear at session boundaries. A later template combines
-- both, so accept it only with all four substitutions present.
local pendingRoll
local header = "^%*%*A Magic Die is rolled by ([A-Za-z]+)"
local result = "It could have been any number from (%d+) to (%d+), but this time it turned up a (%d+)%.$"

function C.roll(line, now)
    local previous = pendingRoll
    pendingRoll = nil
    if not plain(line, 256) or line:sub(1, 2) ~= "**" then return end
    local who = line:match(header .. " %-%- RNJesus be with you%.$") or line:match(header .. "%.$")
    if name(who) then
        pendingRoll = {sender = who, at = now}
        return
    end
    local sender, low, high, amount = line:match(header .. "%. " .. result)
    if not sender and previous then
        if previous.at and now and (now < previous.at or now - previous.at > 1) then return end
        sender = previous.sender
        low, high, amount = line:match("^%*%*" .. result)
    end
    if not name(sender) then return end
    low, high = integer(low, 0, 100000000), integer(high, 0, 100000000)
    if not low or not high or low >= high then return end
    amount = integer(amount, low, high)
    if amount then return {sender = sender, amount = amount, low = low, high = high} end
end

-- FNV-1a for comparing deterministic local summaries and detecting
-- truncated or altered chunks. This is not a signature or encryption.
function C.digest(text)
    local hash = 0x811c9dc5
    for i = 1, #text do
        hash = ((hash ~ text:byte(i)) * 0x01000193) & 0xffffffff
    end
    return ("%08x"):format(hash)
end

-- Unpadded base64url avoids both chat substitutions and delimiter quoting.
-- 128 raw bytes yield at most 171 characters per chunk.
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local codes = {}
for i = 1, #alphabet do codes[alphabet:byte(i)] = i - 1 end

local function encode64(text)
    local out, bits, n = {}, 0, 0
    for i = 1, #text do
        bits, n = (bits << 8) | text:byte(i), n + 8
        while n >= 6 do
            n = n - 6
            local k = ((bits >> n) & 63) + 1
            out[#out + 1] = alphabet:sub(k, k)
        end
    end
    if n > 0 then
        local k = ((bits << (6 - n)) & 63) + 1
        out[#out + 1] = alphabet:sub(k, k)
    end
    return table.concat(out)
end

local function decode64(data)
    local out, bits, n = {}, 0, 0
    for i = 1, #data do
        bits, n = (bits << 6) | codes[data:byte(i)], n + 6
        if n >= 8 then
            n = n - 8
            out[#out + 1] = string.char((bits >> n) & 255)
        end
    end
    if n < 6 and (bits & ((1 << n) - 1)) == 0 then return table.concat(out) end
end

local function identifier(s, max)
    return type(s) == "string" and #s <= max and s:match("^[A-Za-z0-9_%-]+$")
end

local function checksum(kind, token, text)
    return C.digest(kind .. ":" .. token .. ":" .. text)
end

function C.encode(kind, token, text)
    if type(token) == "number" and token > 0 and math.tointeger(token) then
        token = tostring(math.tointeger(token))
    end
    if not identifier(kind, 12) or not identifier(token, 32) then
        return nil, "Invalid message type or reference"
    end
    if type(text) ~= "string" or #text < 1 or #text > 4096 then
        return nil, "Officer message must contain 1 to 4096 bytes"
    end
    local frames, total = {}, math.ceil(#text / 128)
    local digest = checksum(kind, token, text)
    for i = 1, total do
        local data = encode64(text:sub(128 * (i - 1) + 1, 128 * i))
        frames[i] = ("!bw1 %s %s %d/%d %s %s"):format(kind, token, i, total, digest, data)
    end
    return frames
end

-- Call only for a configured peer in the designated officer channel.
-- Keep cache local to that channel and raid. The caller must validate
-- the assembled proposal fields and request confirmation before use.
function C.receive(cache, sender, text, now)
    if type(cache) ~= "table" or not name(sender) or type(now) ~= "number"
        or not plain(text, 244) then return end
    local kind, token, part, total, hash, data = text:match(
        "^!bw1 ([A-Za-z0-9_%-]+) ([A-Za-z0-9_%-]+) ([1-9]%d?)/([1-9]%d?) ([a-f0-9]+) ([A-Za-z0-9_%-]+)$")
    if not kind or #kind > 12 or #token > 32 or #hash ~= 8 or #data > 171 then return end
    part, total = tonumber(part), tonumber(total)
    if part > total or total > 32 then return end
    local bytes = decode64(data)
    if not bytes or #bytes == 0 or (part < total and #bytes ~= 128) then return end

    local key = table.concat({sender:lower(), kind, token, hash}, ":")
    local count = 0
    for k, row in pairs(cache) do
        if now < row.at or now - row.at >= 90 then
            cache[k] = nil
        else
            count = count + 1
        end
    end
    local row = cache[key]
    if not row then
        if count >= 16 then return nil, "Too many pending officer messages" end
        row = {at = now, parts = {}, total = total, received = 0}
        cache[key] = row
    end
    if row.total ~= total or (row.parts[part] and row.parts[part] ~= bytes) then
        cache[key] = nil
        return nil, "Conflicting officer message fragments"
    end
    if row.parts[part] then return end
    row.parts[part] = bytes
    row.received = row.received + 1
    if row.received ~= total then return end
    local payload = table.concat(row.parts)
    -- Allow a full resend if the other officer missed the review window.
    cache[key] = nil
    if checksum(kind, token, payload) ~= hash then
        return nil, "Officer message checksum mismatch"
    end
    return {kind = kind, token = token, text = payload}
end

return C
