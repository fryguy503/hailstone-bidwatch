-- Resolve game art in the script loop, outside the ImGui draw callback.
-- A full tag identifies one variant. A name-only preview never creates a tag.
local Icons={}
Icons.__index=Icons

function Icons.new(items)
    local sheets=setmetatable({},{__mode='v'})
    return setmetatable({items=items,entries={},order={},sheets=sheets,pending={}},Icons)
end

local function valid(n)
    return type(n)=='number' and n%1==0 and n>=500 and n<=0xffffffff
end

local function entry(self,name,link)
    local key=link or name
    local e=self.entries[key]
    if not e then
        -- A long night can contain hundreds of drops and typed searches.
        if #self.order>=1024 then self.entries[table.remove(self.order,1)]=nil end
        self.order[#self.order+1]=key
        e={name=name,link=link}
        self.entries[key]=e
    end
    if e.name==name then return e end
end

function Icons:learn(row,icon,inspected)
    if not valid(icon) then return end
    local e=entry(self,row.name,row.link)
    if not e or (e.inspected and not inspected) then return end
    if not inspected and valid(row.ornament) then
        e.base=icon
        icon=row.ornament
    end
    if inspected then e.inspected=true; e.base=nil end
    if e.icon~=icon then
        e.icon,e.drawn,e.texture,e.retry=icon,nil,nil,nil
        if inspected then self.changed=true end
    end
end

-- Only retain the icon number on the existing local record. Textures,
-- unlinked name matches and lookup failures never enter the saved profile.
function Icons:transfer(rows,restore)
    for _,row in pairs(rows) do
        if type(row)=='table' and row.link then
            if restore then
                if valid(row.icon) then
                    local e=entry(self,row.item,row.link)
                    -- An explicit inspection may have corrected an ornament
                    -- in the tag. A fresh inspection can still supersede it.
                    if e then e.icon,e.inspected=row.icon,true end
                end
            else
                local e=self.entries[row.link]
                if e and row.item==e.name and e.icon then row.icon=e.drawn or e.icon end
            end
        end
    end
end

-- Corpse.Item accepts an exact name. FindItem and FindItemBank also accept
-- numeric IDs and search inside bags. Each can be restricted independently.
local function lookup(tlo,source,name,id)
    local it
    if source=='Corpse' then
        if not tlo.Corpse.Open() then return end
        it=tlo.Corpse.Item('='..name)
    else
        it=tlo[source](id or '='..name)
    end
    if it and (not id or it.ID()==id) and (it.Name() or ''):lower()==name:lower() then
        return it.Icon()
    end
end
local sources={'Corpse','FindItem','FindItemBank'}
local function resolve(self,e)
    local row=e.link and self.items:parse(e.link)
    if e.link and (not row or row.name~=e.name) then return end
    local tlo=self.items.mq.TLO
    if tlo then
        for _,source in ipairs(sources) do
            local ok,n=pcall(lookup,tlo,source,e.name,row and row.id)
            if ok and valid(n) then e.base=n; break end
        end
    end
    -- The link carries an optional ornament, never the base icon. A later
    -- inspection supplies the actual display icon even for a disabled ornament.
    e.icon=row and valid(row.ornament) and row.ornament or e.base
    if e.link and e.icon then self.changed=true end
end

-- Match Hailstone's ui::icon_cell and UiTextures::grid. The cell order is
-- down each column. The sheet may contain padding after its 6x6 cells.
local function prepare(self,e,n,now)
    local index=math.tointeger(n)-500
    local sheet=index//36+1
    local t=self.sheets[sheet]
    if not t or (t.retry and t.retry<=now) then
        local ok,img=pcall(self.items.mq.CreateTexture,'uifiles/default/dragitem'..sheet..'.dds')
        if ok and img and img.size and type(img.GetTextureID)=='function'
            and (img.size.x or 0)>=240 and (img.size.y or 0)>=240 then
            t=img
        else
            t={retry=now+30}
        end
        self.sheets[sheet]=t
    end
    if t.retry then return end
    local x,y=(index%36//6)*40,(index%6)*40
    local w,h=t.size.x,t.size.y
    e.u0,e.v0,e.u1,e.v1=x/w,y/h,(x+40)/w,(y+40)/h
    e.texture,e.drawn=t,n
    return true
end

function Icons:get(name,link,now)
    if name=='' or type(self.items.mq.CreateTexture)~='function' then return end
    local e=entry(self,name,link)
    if not e then return end
    if e.texture then return e end
    if not e.queued and (not e.retry or now>=e.retry) and #self.pending<512 then
        e.queued=true
        self.pending[#self.pending+1]=e
    end
end

function Icons:poll(now)
    -- Bound both successful lookups and misses when a large queue opens.
    for _=1,math.min(4,#self.pending) do
        local e=table.remove(self.pending,1)
        e.queued=nil
        if not e.icon then resolve(self,e) end
        if not (e.icon and prepare(self,e,e.icon,now)) then
            if e.base and e.base~=e.icon then prepare(self,e,e.base,now) end
            e.retry=now+30
        end
    end
    local changed=self.changed
    self.changed=nil
    return changed
end

return Icons
