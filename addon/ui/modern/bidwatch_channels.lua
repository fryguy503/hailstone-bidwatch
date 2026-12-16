-- The Modern and Gamepad packs load separate add-on folders. Keep these
-- adapters identical. Watch item displays only after a requested inspection.
local api=hs and hs.UI
if not (api and api.Supports and api.Supports('chat','ManagerState')
    and api.plugins and api.plugins.Get and ui.Clock and ui.RedrawIn) then return end

local canInspect=api.Supports('chat','Link')
local display=api.inventory and api.Supports('inventory','DisplayItemData') and api.inventory.DisplayItemData
local seen
local function newDisplays()
    local changed={}
    for i=1,6 do
        local ok,d=pcall(display,i)
        if not ok then return nil end
        if type(d)=='table' and type(d.id)=='number' and type(d.icon)=='number'
            and type(d.name)=='string' and #d.name<=512 then
            -- Closing a display may move a different instance into its slot.
            local key=d.id..':'..d.icon..':'..d.name
            if not seen[key] then
                seen[key]=true
                changed[#changed+1]={id=d.id,name=d.name,icon=d.icon}
            end
        end
    end
    return changed
end

local revision,slots,notify
local snapshot={}
local nextPulse=0
ui.window('Bidwatch channel discovery',function()
    local now=ui.Clock()
    local rev,state=api.chat.ManagerState(revision or -1,snapshot)
    if state and state.channels then
        -- ChatManagerState uses channel 20 with a zero-based joined index.
        revision,slots=rev,{}
        for _,row in ipairs(state.channels) do
            if row.id==20 and type(row.name)=='string' and #row.name<=24
                and row.name:match('^[A-Za-z][A-Za-z0-9_%-]*$')
                and type(row.index)=='number' and row.index%1==0 and row.index>=0 and row.index<10 then
                slots[row.index+1]=row.name
            end
        end
    elseif not rev or rev~=revision then
        revision,slots=nil,nil
    end
    if state or now>=nextPulse then
        nextPulse=now+0.5
        if not notify then
            local owner=api.plugins.Get('script:bidwatch')
            notify=owner and owner.joined_channels
        end
        if notify then
            local response=notify(slots,canInspect,seen and newDisplays())
            if response~='watching' then seen=nil end
            if not response then notify=nil
            elseif canInspect and type(response)=='string' and response:match('^0[^%c]+$') then
                if type(display)=='function' then
                    seen={}
                    if not newDisplays() then seen=nil end
                end
                api.chat.Link(1,27,response)
            end
        end
    end
    ui.RedrawIn(math.max(0,nextPulse-now))
end)
