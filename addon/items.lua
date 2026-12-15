-- A name alone never supplies a link. Keep the complete tag from the client,
-- including its hash, augment, evolution and ornament data.
local Icons=require('icons')
local Items={}
Items.__index=Items

function Items.new(mq,hs)
    local self=setmetatable({mq=mq or {},hs=hs or {}},Items)
    self.icons=Icons.new(self)
    return self
end

local function uint32(n)
    return type(n)=='number' and math.tointeger(n) and n>=0 and n<=0xffffffff
end

function Items:parse(raw)
    -- ParseItemLink also accepts a bare body or the first tag in a longer line.
    -- Only one complete item tag may be reused in a chat command.
    if type(raw)~='string' or #raw>1024 or not raw:match('^\x120[^%c]+\x12$')
        or raw:find('${',1,true) or raw:find('%%[TtMmSsOoPpRr]') then
        return nil,'Use one unmodified item link.'
    end
    if type(self.mq.ParseItemLink)~='function' then return nil,'Item link parsing is unavailable.' end
    local ok,v=pcall(self.mq.ParseItemLink,raw)
    if not ok or type(v)~='table' or not uint32(v.itemID) or v.itemID==0 or
        type(v.itemName)~='string' or #v.itemName>512 or not v.itemName:find('%S') or
        raw:sub(-#v.itemName-1)~=v.itemName..'\x12' then
        return nil,'Unable to read this item link.'
    end
    local sockets={}
    if v.sockets~=nil then
        if type(v.sockets)~='table' then return nil,'Invalid item sockets.' end
        for i=1,6 do
            if not uint32(v.sockets[i]) then return nil,'Invalid item sockets.' end
            sockets[i]=v.sockets[i]
        end
    end
    return {id=v.itemID,name=v.itemName,link=raw,sockets=sockets,ornament=v.ornamentationIconID}
end

function Items:rememberDisplay(raw,id,name,icon)
    local row=self:parse(raw)
    if row and row.id==id and row.name==name then self.icons:learn(row,icon,true) end
end

function Items:read(text)
    if type(text)~='string' or #text>2047 then return nil,'Use one item link.' end
    return self:parse(text:match('^ *(.-) *$'))
end

function Items:show(raw)
    local row,why=self:parse(raw)
    if not row then return nil,why end
    -- hailstone.chat is a local system line. Click its original tag to open
    -- the native item display without requesting the actions capability.
    if type(self.hs.chat)~='function' or not pcall(self.hs.chat,'Bidwatch   '..row.link) then
        return nil,'Local item display is unavailable.'
    end
    return true
end

-- Call on a changed query or refresh, not every frame. Only the result
-- strings are kept, never TLO objects referring to a movable inventory slot.
function Items:search(text,inbox,limit)
    local rows,seen={},{}
    if type(text)~='string' or #text>512 or text:find('%c') then return rows end
    limit=math.min(32,math.tointeger(limit or 8) or 8)
    local q=text:match('^ *(.-) *$'):lower()
    local id=tonumber(q:match('^#?(%d+)$'))
    local function matches(name,itemId)
        if id then return itemId==id end
        return type(name)=='string' and name:lower():find(q,1,true)
    end
    local function add(raw,name,itemId,source,key,it)
        if not raw then return end
        local row=self:parse(raw)
        if not row or row.name~=name or row.id~=itemId then return end
        if it then
            local ok,n=pcall(function() return it.Icon() end)
            if ok then self.icons:learn(row,n) end
        end
        if not key and seen[raw] then return end
        seen[raw]=true
        row.source,row.key=source,key
        rows[#rows+1]=row
    end
    inbox=inbox or {}
    for i=#inbox,1,-1 do
        if #rows>=limit then return rows end
        local d=inbox[i]
        if d.status=='unrolled' and matches(d.item,d.itemId) then
            add(d.link,d.item,d.itemId,'Unrolled',d.key)
        end
    end
    local tlo=self.mq.TLO
    if #rows>=limit or not tlo then return rows end
    local function visit(it,source)
        if not it then return end
        local name=it.Name()
        if not name or (not id and not matches(name)) then return end
        local itemId=it.ID()
        if not id or id==itemId then add(it.ItemLink('CLICKABLE')(),name,itemId,source,nil,it) end
    end
    -- Optional TLO permissions are independent. Loot slots are one-based
    -- and may have holes after a pickup. RoF2 exposes 34 slots in this window.
    pcall(function()
        if not tlo.Corpse.Open() then return end
        for i=1,34 do
            visit(tlo.Corpse.Item(i),'Open loot')
            if #rows>=limit then return end
        end
    end)
    if q=='' then return rows end
    local function find(root,member,first,last,source)
        if #rows>=limit then return end
        -- The native search includes bags. Avoid walking all their slots on
        -- a miss. After a hit, Me can supply more matches and socket variants.
        local hit=tlo[root](id or q)
        if not hit or not hit.Name() then return end
        visit(hit,source)
        for i=first,last do
            if #rows>=limit then return end
            local it=tlo.Me[member](i)
            if it then
                visit(it,source)
                for j=1,math.min(it.Container() or 0,255) do
                    if #rows>=limit then return end
                    visit(it.Item(j),source)
                end
            end
        end
    end
    pcall(find,'FindItem','Inventory',0,33,'Inventory')
    pcall(find,'FindItemBank','Bank',1,26,'Bank')
    return rows
end

return Items
