-- Joined-channel numbers are local to this client. The pack UI can read
-- Chat Manager, whereas ordinary MQ scripts can only receive the snapshot.
local P=require('profile')
local Channels={}
Channels.__index=Channels
local reserved={raid=true,group=true,guild=true,say=true,tell=true,auction=true}
local timeout=3
local displayTimeout=10

local function receive(self,rows)
    if type(rows)~='table' then return false end
    local slots,changed={},false
    for slot,name in pairs(rows) do
        if type(slot)~='number' or slot%1~=0 or slot<1 or slot>10 or
            type(name)~='string' or #name>24 then return false end
        name=name:lower()
        if not P.channel(name) or slots[name] then return false end
        if not reserved[name] then
            slots[name]=slot
            if self.joined[name]~=slot then changed=true end
        end
    end
    if not changed then
        for name in pairs(self.joined) do
            if not slots[name] then changed=true; break end
        end
    end
    if changed then self.joined=slots end
    self.last=self.now()
    return true
end

local function inspectPulse(self,changed)
    local p=self.request
    if not p then return true end
    local age=self.last-p.at
    self.request=nil
    if not self.canInspect or age<0 then return true end
    if not p.sent then
        if age>=2 then return true end
        -- DisplayItemData omits the full tag. Keep every outstanding native
        -- inspection until it resolves or expires, even across other IDs.
        -- Always open the link, but don't learn from overlapping variants.
        local ambiguous=false
        for prior in pairs(self.pending) do
            local elapsed=self.last-prior.at
            if elapsed<0 or elapsed>=displayTimeout then self.pending[prior]=nil
            elseif prior.id==p.id and prior.raw~=p.raw then ambiguous=true end
        end
        p.sent,p.at,self.pending[p]=true,self.last,true
        if not ambiguous then self.request=p end
        return p.raw:sub(2,-2)
    end
    if age>=displayTimeout or type(changed)~='table' then return true end
    local icon
    for i=1,6 do
        local d=changed[i]
        if type(d)=='table' and d.id==p.id and d.name==p.name and type(d.icon)=='number' then
            if icon and icon~=d.icon then return true end -- ambiguous variants
            icon=d.icon
        end
    end
    if icon then
        self.pending[p]=nil
        p.items:rememberDisplay(p.raw,p.id,p.name,icon)
        return true
    end
    self.request=p
    return 'watching'
end

function Channels.new(hs,now)
    local self=setmetatable({now=now,joined={},empty={},pending={}},Channels)
    if hs and type(hs.ui_function)=='function' then
        self.started=now()
        hs.ui_function('joined_channels',function(rows,canInspect,changed)
            if not receive(self,rows) then
                self.last,self.request=false,nil
                return false
            end
            self.canInspect=canInspect==true
            return inspectPulse(self,changed)
        end)
    end
    return self
end

-- Never resurrect a saved slot after seeing live data. A silent pack, a
-- clock reset or a disconnected chat server can mean a different occupant.
function Channels:slots(manual)
    if self.last~=nil then
        local age=self.last and self.now()-self.last
        if age and age>=0 and age<timeout then return self.joined,'live' end
        return self.empty,'stale'
    end
    if self.started and self.now()-self.started<timeout then return self.empty,'waiting' end
    return manual or self.empty,'manual'
end

-- The native UI takes the inner tag (including the item-type digit).
-- Only an explicit inspection queues a tag, after full parsing by Items.
function Channels:inspect(items,raw)
    local _,mode=self:slots()
    if mode~='live' or not self.canInspect then return false end
    local row=items:parse(raw)
    if not row then return false end
    self.request={at=self.now(),raw=raw,id=row.id,name=row.name,items=items}
    return true
end

return Channels
