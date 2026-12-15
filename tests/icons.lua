package.path='addon/?.lua;'..package.path
local Items,S,P=require('items'),require('session'),require('profile')
local mq,reads,loads={TLO={}},0,{}
local name='Ring of Ice'
local function tag(k) return '\x120'..k..name..'\x12' end
local a,b,c=tag('A'),tag('B'),tag('C')
local ornament={[a]=0,[b]=535,[c]=572}
function mq.ParseItemLink(raw)
    if ornament[raw] then return {itemID=42,itemName=name,ornamentationIconID=ornament[raw]} end
end
local id='texture'
function mq.CreateTexture(file)
    loads[file]=(loads[file] or 0)+1
    if file=='uifiles/default/dragitem3.dds' then return nil end
    return {size={x=256,y=256},GetTextureID=function() return id end}
end
function mq.TLO.FindItem(n)
    reads=reads+1
    if n==42 or n=='='..name then
        return {ID=function() return 42 end,Name=function() return name end,Icon=function() return 507 end}
    end
end
local items=Items.new(mq)
local icons=items.icons
local function image(raw,now) return icons:get(name,raw,now or 1) end
for i=1,50 do assert(not image(a)) end
assert(reads==0 and #icons.pending==1 and not next(loads))
assert(not image(b) and not image(c) and not image(nil))
icons:poll(1)
assert(image(a).u0==40/256 and image(a).v0==40/256)
assert(image(b).u0==200/256 and image(b).v1==240/256)
assert(image(c).u0==40/256 and image(c).v0==40/256) -- unavailable ornament sheet
assert(image(nil).icon==507 and reads==4)
assert(loads['uifiles/default/dragitem1.dds']==1)
assert(not icons:get('Another name',a,1))
items:rememberDisplay(a,43,name,536)
items:rememberDisplay(a,42,'Wrong name',536)
items:rememberDisplay(a,42,name,499)
assert(image(a).icon==507)
items:rememberDisplay(a,42,name,536)
assert(not image(a))
icons:poll(2)
assert(image(a).u0==0 and image(a).v0==0 and loads['uifiles/default/dragitem2.dds']==1)
icons:learn(items:parse(a),507)
assert(image(a).icon==536 and image(b).icon==535)

-- The ImGui renderer reacquires each texture ID, and keeps drawing a
-- category placeholder when no sheet is available.
local draws,rects={},0
package.loaded.ImGui={
    DrawRectFilled=function() rects=rects+1 end,DrawRect=function() end,DrawCircleFilled=function() end,
    DrawImage=function(...) draws[#draws+1]={...} end
}
local art=require('art')
art(name,5,6,46,image(a))
id='replacement'
art(name,5,6,46,image(a))
assert(draws[1][1]=='texture' and draws[2][1]==id and draws[2][2]==8 and draws[2][4]==48)
assert(draws[2][6]==0 and draws[2][9]==40/256)
id=nil
art(name,5,6,46,image(a))
assert(#draws==2 and rects>4)

-- Queue, lot and history retain the icon after login with no TLO access.
local session=S.new('Rell',0,nil,{items=items})
assert(session:enqueue(name,nil,nil,a))
assert(session:open(name,nil,nil,nil,b))
assert(session:bid({sender='Mira',channel='raid',id=1,amount=35}))
assert(session:act('close',1) and session:act('award',1))
local saved=P.clone(session:save())
assert(saved.orders[1].icon==536 and saved.db.lots[1].icon==535 and saved.db.ledger[1].icon==535)
assert(saved.db.ledger[1].link==b)
local offline=Items.new({CreateTexture=mq.CreateTexture})
S.new('Rell',3,saved,{items=offline})
icons=offline.icons
assert(not image(a) and not image(b))
icons:poll(4)
assert(image(a).icon==536 and image(b).icon==535)
assert(not image(c))
icons:poll(4)
assert(not image(c) and #icons.pending==0)
assert(not image(c,35) and #icons.pending==1)
assert(not Items.new().icons:get(name,nil,0))

-- A restricted lookup or a same-name item with another ID must not
-- override the matching item in the bank. Do not retry misses every frame.
local bankReads=0
local isolated=Items.new({CreateTexture=mq.CreateTexture,ParseItemLink=mq.ParseItemLink,TLO={
    Corpse={Open=function() return true end,Item=function(q)
        assert(q=='='..name)
        return {ID=function() return 88 end,Name=function() return name end,Icon=function() return 510 end}
    end},
    FindItem=function() error('disabled') end,
    FindItemBank=function(q)
        bankReads=bankReads+1
        assert(q==42)
        return {ID=function() return 42 end,Name=function() return name end,Icon=function() return 608 end}
    end
}})
icons=isolated.icons
assert(not image(a))
icons:poll(1)
assert(image(a).icon==608 and bankReads==1)
assert(not icons:get('Ring',nil,1))
icons:poll(1)
assert(not icons:get('Ring',nil,2) and #icons.pending==0)
assert(not icons:get('Ring',nil,32) and #icons.pending==1)
print('icons: game sheets, exact links, ornaments, inspection, recovery and history passed')
