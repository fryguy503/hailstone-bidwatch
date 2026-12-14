package.path='addon/?.lua;'..package.path
local Items=require('items')
local mq,hs,rawData,localLines={TLO={}},{},{},{}
local items=Items.new(mq,hs)

-- Synthetic opaque tags. The host parser decides their identity and format.
local function link(id,name,wide,aug)
    local raw='\x120'..string.format('%08X',id)..(aug or 0)..('0'):rep(wide and 67 or 46)..name..'\x12'
    rawData[raw]={itemID=id,itemName=name,sockets={0,aug or 0,0,0,0,0}}
    return raw
end
local a=link(12,'Ring of Dusk')
local b=link(2000042,'Ring of Mist',true,75)
local c=link(12,'Ring of Dusk',false,156)
local d=link(14,'Orb [Test]')
local e=link(15,'Band of Dawn')
function mq.ParseItemLink(raw) return rawData[raw] end
function mq.cmd() error('No commands expected for item lookup or display') end
function hs.chat(line) localLines[#localLines+1]=line end
assert(items:read('  '..a..' ').name=='Ring of Dusk')
local wide=assert(items:parse(b))
assert(wide.id==2000042 and wide.link==b and wide.sockets[2]==75)
assert(items:show(b))
assert(#localLines==1 and localLines[1]:sub(-#b)==b)
for _,raw in ipairs({'',a:sub(2),a:sub(1,-2),a..b,' '..a,a..' ',a..' junk',a..'\n',
    '\x121Someone\x12',link(0,'Unknown'),link(10,'   '),link(15,'Bad\0name'),
    link(17,'Bad\x12name'),link(18,'Bad\nname'),link(19,'Bad%T'),link(20,'${Me.Name}'),
    link(21,'Bad\127name'),link(22,('x'):rep(513))}) do
    assert(not items:parse(raw) and not items:show(raw))
end
assert(#localLines==1 and not items:read('received '..a))
assert(not Items.new():read(b))
assert(not Items.new(mq,{chat=function() error('offline') end}):show(b))
assert(not Items.new({ParseItemLink=function() error('disabled') end}):parse(b))
assert(not Items.new({ParseItemLink=function() return {itemID=42,itemName='wrong'} end}):parse(b))
assert(not Items.new({ParseItemLink=function() return {itemID=12,itemName='Ring of Dusk',sockets={-1}} end}):parse(a))

local function item(raw,child)
    local v=rawData[raw]
    return {
        Name=function() return v.itemName end,
        ID=function() return v.itemID end,
        Container=function() return child and 4 or 0 end,
        Item=function(n) if n==4 then return child end end,
        ItemLink=function(which)
            assert(which=='CLICKABLE')
            return function() return raw end
        end
    }
end
local function drop(index,raw,status)
    local v=rawData[raw]
    return {key=index,status=status or 'unrolled',item=v.itemName,itemId=v.itemID,link=raw}
end
local inbox={drop(1,a),drop(2,d,'released'),drop(3,a),drop(4,b,'queued'),drop(5,c),drop(6,d)}
inbox[5].itemId=40
inbox[6].item='Changed name'
local corpse,bag,bank={[2]=item(a),[34]=item(b)},item(d,item(c)),item(e)
mq.TLO.Corpse={Open=function() return true end,Item=function(n) return corpse[n] end}
local count=0
mq.TLO.Me={
    Inventory=function(n) count=count+1; if n==23 then return bag end end,
    Bank=function(n) count=count+1; if n==26 then return bank end end
}
mq.TLO.FindItem=function(q)
    if q=='ring' or q==12 then return item(a) end
    if q=='[test]' then return bag end
end
mq.TLO.FindItemBank=function(q) if q=='band' then return bank end end
local rows=items:search('',inbox)
assert(#rows==3 and rows[1].key==3 and rows[2].key==1 and rows[3].source=='Open loot')
assert(rows[1].link==a and rows[3].link==b)
assert(#items:search('Ring',inbox,1)==1 and count==0)
assert(#items:search('No match',inbox)==0 and count==0)
rows=items:search('rING',inbox)
assert(#rows==4 and rows[4].link==c and rows[4].source=='Inventory')
assert(rows[4].sockets[2]==156 and rows[4].key==nil)
assert(#items:search('#12',inbox)==3 and #items:search('2000042',inbox)==1)
assert(items:search('[Test]',inbox)[1].link==d)
assert(items:search('BAND',inbox)[1].source=='Bank')
assert(#items:search('Dusk',inbox,0)==0)
mq.TLO.Me=nil
mq.TLO.Corpse.Open=function() error('unavailable') end
assert(items:search('band',inbox)[1].link==e)
mq.TLO=nil
assert(#items:search('ring',inbox)==2 and #items:search('ring',nil)==0)
print('items: original links, local display, duplicate drops, sparse loot, bag and bank lookup passed')
