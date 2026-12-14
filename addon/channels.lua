-- Joined-channel numbers are local to this client. The pack UI can read
-- Chat Manager, whereas ordinary MQ scripts can only receive the snapshot.
local P=require('profile')
local Channels={}
Channels.__index=Channels
local reserved={raid=true,group=true,guild=true,say=true,tell=true,auction=true}
local timeout=3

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

function Channels.new(hs,now)
    local self=setmetatable({now=now,joined={},empty={}},Channels)
    if hs and type(hs.ui_function)=='function' then
        self.started=now()
        hs.ui_function('joined_channels',function(rows,canInspect)
            if not receive(self,rows) then
                self.last,self.request=false,nil
                return false
            end
            self.canInspect=canInspect==true
            local pending=self.request
            self.request=nil
            if self.canInspect and pending and self.last>=pending.at and self.last-pending.at<2 then
                return pending.tag
            end
            return true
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
-- Only the Inspect button queues a tag, after full parsing by Items.
function Channels:inspect(items,raw)
    local _,mode=self:slots()
    if mode~='live' or not self.canInspect or not items:parse(raw) then return false end
    self.request={at=self.now(),tag=raw:sub(2,-2)}
    return true
end

return Channels
