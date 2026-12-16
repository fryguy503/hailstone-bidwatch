package.path='addon/?.lua;'..package.path
local Channels=require('channels')
local now=0
local function clock() return now end
local manual={loot=3}

local function check(watch,mode,expected)
    local slots,status=watch:slots(manual)
    assert(status==mode,status..' ~= '..mode)
    for k,v in pairs(expected or {}) do assert(slots[k]==v,k) end
    for k,v in pairs(slots) do assert(expected and expected[k]==v,k) end
    assert(manual.loot==3)
    return slots
end

check(Channels.new({},clock),'manual',manual)
local function connect()
    local receive
    local watch=Channels.new({ui_function=function(k,fn)
        assert(k=='joined_channels')
        receive=fn
    end},clock)
    return watch,receive
end

local watch,update=connect()
check(watch,'waiting')
now=3
check(watch,'manual',manual)
assert(update({[4]='Loot',[10]='Trade-2',[2]='RAID'}))
local map=check(watch,'live',{loot=4,['trade-2']=10})
now=4
assert(update({[4]='loot',[10]='TRADE-2'}))
assert(map==check(watch,'live',map))
now=7
check(watch,'stale')
for _,bad in ipairs({false, {[0]='Loot'}, {[11]='Loot'}, {[4.5]='Loot'}, {12}, {'Loot','loot'}, {'A B'}, {'Oops:discard'}}) do
    assert(not update(bad))
    check(watch,'stale')
end
assert(update({'Market'}))
check(watch,'live',{market=1})
now=6
check(watch,'stale')

-- Exercise both actual pack adapters with the documented revision/snapshot
-- shape. Ordinary chat traffic never supplies membership or channel numbers.
local function packTest(pack,withDisplays)
    local watch,receive=connect()
    local revision,rows=1,{{id=15,index=0,name='Raid'},{id=20,index=9,name='Loot'},
        {id=20,index=3,name='RaidBids'},{id=20,index=2,name='Invalid:discard'}}
    local draw,requested,last,opened
    local calls,snapshot=0,nil
    local displays,reads,remembered={},0,nil
    local env=setmetatable({
        hs={UI={
            Supports=function(k,v)
                if k=='inventory' then return withDisplays and v=='DisplayItemData' end
                assert(k=='chat' and (v=='ManagerState' or v=='Link')); return true
            end,
            inventory=withDisplays and {DisplayItemData=function(i)
                assert(i>=1 and i<=6)
                reads=reads+1
                return displays[i]
            end},
            chat={Link=function(slot,message,data)
                assert(slot==1 and message==27)
                opened=data
            end, ManagerState=function(old,into)
                assert(type(into)=='table' and (not snapshot or snapshot==into))
                snapshot=into
                if old==revision then return revision end
                into.channels,into.windows=rows,{{name='Unrelated'}}
                return revision,into
            end},
            plugins={Get=function(owner)
                assert(owner=='script:bidwatch')
                return {joined_channels=function(t,canInspect,changed)
                    last=t; calls=calls+1
                    return receive(t,canInspect,changed)
                end}
            end}
        }},
        ui={Clock=clock,RedrawIn=function(t) requested=t end,
            window=function(_,fn) assert(not draw);draw=fn end}
    },{__index=_G})
    local file='addon/ui/'..pack..'/bidwatch_channels.lua'
    assert(loadfile(file,'t',env))()
    draw()
    assert(calls==1 and last[10]=='Loot' and last[4]=='RaidBids' and not last[3] and not last.windows)
    check(watch,'live',{loot=10,raidbids=4})
    now=now+0.25
    draw()
    assert(calls==1 and requested==0.25)
    now=now+0.25
    draw()
    assert(calls==2 and requested==0.5)
    local raw='\x1200002A'..('0'):rep(50)..'Ring\x12'
    local items=require('items').new({ParseItemLink=function(tag)
        if tag==raw then return {itemID=42,itemName='Ring'} end
    end})
    function items:rememberDisplay(tag,id,name,icon)
        assert(tag==raw and id==42 and name=='Ring' and not remembered)
        remembered=icon
    end
    displays[2]={id=42,name='Ring',icon=530}
    assert(reads==0)
    assert(not opened and not watch:inspect(items,raw..raw))
    assert(watch:inspect(items,raw))
    now=now+0.5; draw()
    assert(opened==raw:sub(2,-2))
    opened=nil
    displays[1],displays[2]=displays[2],{id=42,name='Other',icon=531}
    displays[3]={id=43,name='Ring',icon=532}
    now=now+0.5; draw()
    assert(not opened and not remembered)
    displays[6]={id=42,name='Ring',icon=533}
    now=now+0.5; draw()
    assert(remembered==(withDisplays and 533 or nil))
    local done=reads
    now=now+0.5; draw()
    assert(reads==done)
    remembered=nil
    assert(watch:inspect(items,raw))
    now=now+0.5; draw()
    assert(opened==raw:sub(2,-2))
    opened=nil
    displays[4]={id=42,name='Ring',icon=534}
    now=now+10; draw()
    assert(not opened and not remembered)
    assert(watch:inspect(items,raw))
    now=now+0.5; draw()
    assert(opened==raw:sub(2,-2))
    opened=nil
    displays[4],displays[5]={id=42,name='Ring',icon=535},{id=42,name='Ring',icon=536}
    now=now+0.5; draw()
    assert(not remembered and not watch.request)
    assert(watch:inspect(items,raw))
    now=now+2; draw()
    assert(not opened)
    revision,rows=2,{{id=20,index=1,name='Loot'}}
    draw()
    check(watch,'live',{loot=2})
    revision,rows=3,{}
    draw()
    check(watch,'live')
    now=now+4
    check(watch,'stale')
    draw()
    check(watch,'live')
    -- No client global alias exists in current Hailstone.
    assert(env.eq==nil)
    env.hs.UI.Supports=function() return false end
    draw=nil
    assert(loadfile(file,'t',env))()
    assert(not draw)
    env.hs=false
    assert(loadfile(file,'t',env))()
    assert(not draw)
end

for _,pack in ipairs({'modern','gamepad'}) do
    packTest(pack,true)
    packTest(pack,false)
end

-- Native displays report the ID and name, but omit the full variant tag.
-- An earlier inspection may finish after another item's window opens.
do
    local watch,pulse=connect()
    local a='\x1200002A'..('0'):rep(50)..'Ring\x12'
    local b='\x1200002A'..('0'):rep(49)..'1Ring\x12'
    local c='\x1200002B'..('0'):rep(50)..'Ring\x12'
    local items=require('items').new({ParseItemLink=function(tag)
        return {itemID=tag==c and 43 or 42,itemName='Ring'}
    end})
    local learned={}
    function items:rememberDisplay(tag,id,name,icon)
        assert(id==(tag==c and 43 or 42) and name=='Ring')
        learned[tag]=icon
    end
    local function open(tag)
        assert(watch:inspect(items,tag))
        now=now+0.5
        assert(pulse({},true,{})==tag:sub(2,-2))
    end
    local function display(id,icon)
        now=now+0.5
        pulse({},true,{{id=id,name='Ring',icon=icon}})
    end
    assert(pulse({},true))
    open(a)
    local start=now
    open(c)
    display(43,533)
    assert(learned[c]==533)
    open(b)
    display(42,511)
    display(42,522)
    assert(not learned[a] and not learned[b])
    now=start+10
    assert(pulse({},true))
    open(b)
    display(42,522)
    assert(learned[b]==522)
    open(a)
    display(42,511)
    assert(learned[a]==511)
    -- Replacing a queued click before it reached the native API is safe.
    assert(watch:inspect(items,a))
    open(b)
    display(42,524)
    assert(learned[b]==524)
end

-- A queued command is addressed by channel name. Re-resolve its current
-- slot when draining it, even when a previous manual slot is still saved.
do
    local S=require('session')
    local watch,sync=connect()
    local s=S.new('Rell',now,nil,{watch=watch})
    s.p.slots={loot=3}
    assert(not s:send('loot','Result'))
    assert(sync({[3]='General',[7]='Loot',[10]='Officers'}))
    assert(not s:channel('Officers',3,true))
    assert(s:channel('Officers',10,true))
    assert(s:save().p.slots.loot==3 and not s:save().p.slots.officers)
    local r=s.draft
    r.channels,r.output={loot=true},'loot'
    s.p.announce=true
    assert(s:open('Moonstone',nil,r))
    assert(sync({[2]='Loot',[7]='General',[10]='Officers'}))
    assert(s:drain():match('^/2 Bidwatch #1'))
    assert(not s:line("Mira tells Loot:7, '!bid 1 25'"))
    assert(s:line("Mira tells Loot:2, '!bid 1 25'"))
    assert(s:send('officers','Review'))
    assert(sync({[2]='Loot',[10]='General'}))
    assert(not s:drain() and not s:send('officers','Review'))
    assert(s:submit(1,30,'Main',nil,'loot'))
    now=now+3
    assert(not s:drain())
    assert(not s:line("Mira tells Loot:2, '!pass 1'"))
    assert(sync({[4]='Loot'}))
    assert(s:line("Mira tells Loot:4, '!pass 1'"))
end
print('channels: pack snapshots, inspections, remaps, heartbeats, disconnects and manual fallback passed')
