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
local function packTest(pack)
    local watch,receive=connect()
    local revision,rows=1,{{id=15,index=0,name='Raid'},{id=20,index=9,name='Loot'},
        {id=20,index=3,name='RaidBids'},{id=20,index=2,name='Invalid:discard'}}
    local draw,requested,last,opened
    local calls=0
    local env=setmetatable({
        hs={UI={
            Supports=function(k,v) assert(k=='chat' and (v=='ManagerState' or v=='Link')); return true end,
            chat={Link=function(slot,message,data)
                assert(slot==1 and message==27)
                opened=data
            end, ManagerState=function(old)
                if old==revision then return revision end
                return revision,{channels=rows,windows={{name='Unrelated'}}}
            end},
            plugins={Get=function(owner)
                assert(owner=='script:bidwatch')
                return {joined_channels=function(t,canInspect)
                    last=t; calls=calls+1
                    return receive(t,canInspect)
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
    assert(not opened and not watch:inspect(items,raw..raw))
    assert(watch:inspect(items,raw))
    now=now+0.5; draw()
    assert(opened==raw:sub(2,-2))
    opened=nil
    now=now+0.5; draw()
    assert(not opened)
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
    env.hs.UI.Supports=function() return false end
    draw=nil
    assert(loadfile(file,'t',env))()
    assert(not draw)
end

packTest('modern')
packTest('gamepad')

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
print('channels: pack snapshots, remaps, heartbeats, disconnects and manual fallback passed')
