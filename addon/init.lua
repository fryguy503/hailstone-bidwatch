-- Hailstone script entry point. Install this folder as scripts/lua/Bidwatch.
local mq=require('mq')
local hs=require('hailstone')
local fs=require('lfs')
local C=require('chat')
local S=require('session')
local UI=require('panel')
local Items,Channels=require('items'),require('channels')

local function identity()
    local me,realm=hs.player(),hs.server()
    if me and me.name and me.name:match('^%a+$') and realm then
        local world=realm.world~='' and realm.world or realm.name
        if world and world~='' then return me.name, C.digest(world:lower()),me.in_zone end
    end
end
local name,world=identity()
while not name do mq.delay(500); name,world=identity() end
local path=mq.configDir..'/'..name:lower()..'-'..world
local config=path..'-v2.lua'
local source=fs.attributes(config) and config or path..'.lua'
local saved
if fs.attributes(source) then
    local data,reason=loadfile(source)
    if not data then error('Cannot read the Bidwatch profile. Preserving it. '..tostring(reason)) end
    saved=data()
    assert(type(saved)=='table','Invalid Bidwatch profile')
end

local function now() return mq.gettime()/1000 end
local s=S.new(name,now(),saved,{items=Items.new(mq,hs),watch=Channels.new(hs,now)})
if not s.visible or s.p.launch~='last' then s.p.minimized=false end
local function locate(sender)
    local party=hs.raid()
    if party and party.active then
        for i=1,party.count do
            if party.name[i]:lower()==sender:lower() then
                local present=(party.flags[i] & hs.RAID_PRESENT)~=0
                local d=present and party.distance[i] or nil
                return true,present,d and d>=0 and d or nil
            end
        end
    end
    return false,false,nil
end

local function export(text)
    if #text==0 or #text>4000000 then s.message='Select a smaller public report.'; return end
    local hex=text:gsub('.',function(c) return ('%02x'):format(c:byte()) end)
    local ok,why=pcall(mq.pickle,path..'-report.lua',{report=hex})
    s.message=ok and 'Exported '..path..'-report.lua' or tostring(why)
end

local panel=UI.new(s,{locate=locate,export=export})
local function save()
    if not s.dirty then return end
    s.dirty=false
    local ok,why=pcall(mq.pickle,config,s:save())
    if not ok then s.dirty=true; s.message='Save failed. '..tostring(why) end
end

-- The script can stop before the next autosave. Save each real transition
-- while the host still accepts writes, including a close from the UI.
local function setVisible(open,minimized)
    minimized=open and minimized or false
    if s.visible==open and s.p.minimized==minimized then return end
    s.visible,s.p.minimized,s.dirty=open,minimized,true
    save()
end

local pages={live='Live',bid='Bid',rules='Rules',ledger='Ledger',officers='Officers',
    review='Review',unrolled='Unrolled',intake='Intake',settings='Settings',new='New lot'}
local function navigate(verb,...)
    if verb=='tour' then panel:startTour(); return end
    if panel.tour and (pages[verb] or verb=='view' or verb=='desk' or verb=='board' or verb=='mini') then
        panel:leaveTour()
    end
    if verb=='start' then
        local i=tonumber((...)) or (select('#',...)==0 and 1)
        if i and s.orders[i] then
            panel:leaveTour()
            if s:dequeue(i,true) then panel.sourceFilter='All' end
        else s.message='Choose a valid queue position in New lot.' end
    elseif verb=='view' then s:view((... or ''):lower())
    elseif verb=='desk' or verb=='board' or verb=='mini' then s:view(verb)
    elseif pages[verb] then
        if panel:settings(pages[verb]) then return end
        s.page=pages[verb]
        if verb=='new' then panel:prepare(table.concat({...},' ')) end
        if verb=='bid' and tonumber((...)) then
            local id=tonumber((...))
            local lot=s.db.lots[id]
            if lot and lot.status=='live' then panel:fillLot(lot)
            else panel.number,panel.invitation,panel.manualBid=id,nil,true end
        end
    else s.message='Use /bidwatch minimize, restore, tour, desk, board, mini, new, start, bid, intake, rules, review, unrolled, officers, ledger or settings.' end
end

mq.bind('/bidwatch',function(verb,...)
    verb=(verb or ''):lower()
    if verb=='' then return setVisible(not s.visible) end
    if verb=='hide' then return setVisible(false) end
    if verb=='minimize' then return setVisible(true,true) end
    if verb=='restore' then return setVisible(true) end
    if verb=='save' then s.dirty=true; return save() end
    navigate(verb,...)
    setVisible(true)
end)
mq.imgui.init('Bidwatch',function()
    if s.visible then setVisible(panel:render()) end
end)
mq.event('BidwatchIncoming','#*#',function(line)
    s.now=now()
    s:line(line,locate,mq.ExtractLinks,mq.ParseItemLink)
end,{keepLinks=true})

local checkAt,saveAt,sendAt=0,0,0
while true do
    local t=now()
    if t>=checkAt then
        local who,realm=identity()
        if who~=name or realm~=world then save(); break end
        checkAt=t+1
    end
    mq.doevents('BidwatchIncoming')
    t=now()
    s:tick(t)
    panel:pollItems()
    if t>=sendAt and s.queue[1] then
        local who,realm,inZone=identity()
        if who~=name or realm~=world then save(); break end
        local line=inZone~=false and s:drain()
        if line then
            local ok=pcall(mq.cmd,line)
            if not ok then s.message='Chat was unavailable. Check permissions and resend.' end
            sendAt=t+0.75
        end
    end
    if t>=saveAt and s.dirty then save(); saveAt=t+1 end
    mq.delay(100)
end
mq.unevent('BidwatchIncoming')
mq.unbind('/bidwatch')
mq.imgui.destroy('Bidwatch')
