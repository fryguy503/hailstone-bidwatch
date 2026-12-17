-- Bidwatch's own palette and original line icons. All style changes are scoped
-- to this window. Native widgets keep keyboard focus, navigation and hit tests.
local I=require('ImGui')
local art=require('art')
local V={}
local function rgb(n)
    return {n//65536/255,n//256%256/255,n%256/255,1}
end
local bg,shelf,well,rule=rgb(0x202126),rgb(0x28292f),rgb(0x191a1f),rgb(0x414147)
local ink,dim,gold,tint=rgb(0xf2eee7),rgb(0xbbb8bf),rgb(0xf1ca83),rgb(0x393126)
local green,purple,hot,dark=rgb(0x97d5b3),rgb(0xd5afff),rgb(0xedc476),rgb(0x2d210d)
local hover,clear,edge=rgb(0x393a43),{0,0,0,0},rgb(0x685d49)
local colors={Text=ink,TextDisabled=dim,WindowBg=bg,ChildBg=shelf,Border=rule,PopupBg=bg,
    FrameBg=well,FrameBgHovered=shelf,FrameBgActive=well,Button=shelf,ButtonHovered=hover,
    ButtonActive=tint,Header=tint,HeaderHovered=hover,HeaderActive=edge,CheckMark=gold,Separator=rule,
    ScrollbarBg=well,ScrollbarGrab=rule,ScrollbarGrabHovered=edge,ScrollbarGrabActive=gold,
    ResizeGrip=rule,ResizeGripHovered=gold,ResizeGripActive=hot,TextSelectedBg=edge,NavCursor=gold}
local styles={{'WindowPadding',20,14},{'FramePadding',10,8},{'ItemSpacing',9,10},{'FrameRounding',6},
    {'FrameBorderSize',1},{'WindowRounding',10},{'WindowBorderSize',1},{'ChildRounding',7},
    {'ScrollbarSize',10},{'PopupRounding',6}}
local highlight=rgb(0xffda93)
local primary={Button=hot,ButtonHovered=highlight,ButtonActive=gold,Border=hot,Text=dark}
local palettes={
    Gold={rgb(0xf1ca83),rgb(0x393126),rgb(0x685d49),rgb(0xedc476),rgb(0xffda93)},
    Ice={rgb(0x89d6ff),rgb(0x213544),rgb(0x45647a),rgb(0x80cef6),rgb(0xb4e6ff)},
    Mint={rgb(0x93e6b7),rgb(0x233a33),rgb(0x476b59),rgb(0x89dbae),rgb(0xb2f4cf)},
    Rose={rgb(0xffabc1),rgb(0x422c37),rgb(0x775661),rgb(0xf7a7bd),rgb(0xffc5d4)}
}
local current='Gold'
local accents={gold,tint,edge,hot,highlight}
local quiet={Button=clear,Border=clear,Text=dim}
local selected={Button=tint,ButtonHovered=tint,Border=clear,Text=gold}
local default={Button=clear,Border=clear,Text=ink}
local kinds={primary=primary,quiet=quiet,selected=selected,tab=default}
local function push(cols)
    local n=0
    for k,c in pairs(cols) do
        if ImGuiCol[k] then I.PushStyleColor(ImGuiCol[k],c); n=n+1 end
    end
    return n
end
local count
function V.push(theme)
    if not palettes[theme] then theme='Gold' end
    if current~=theme then
        -- Keep the style tables and drawn widgets on the same palette.
        for i,dst in ipairs(accents) do
            local src=palettes[theme][i]
            dst[1],dst[2],dst[3]=src[1],src[2],src[3]
        end
        current=theme
    end
    count=push(colors)
    for _,v in ipairs(styles) do
        if v[3] then I.PushStyleVar(ImGuiStyleVar[v[1]],v[2],v[3])
        else I.PushStyleVar(ImGuiStyleVar[v[1]],v[2]) end
    end
end
function V.pop()
    I.PopStyleVar(#styles)
    I.PopStyleColor(count)
end
function V.text(label,c,px)
    if px and px>=20 then I.PushChatFont(px>=24 and 6 or 5,'Georgia')
    elseif px then I.PushFont(3,px) end
    I.PushStyleColor(ImGuiCol.Text,c or ink)
    I.TextWrapped('%s',label)
    I.PopStyleColor()
    if px then I.PopFont() end
end
function V.title(label,sub)
    V.text(label,ink,25)
    if sub then V.text(sub,dim) end
    I.Dummy(0,1)
end
V.ink,V.dim,V.gold,V.green,V.purple=ink,dim,gold,green,purple
local function paint(x,y,w,h,c,r)
    I.DrawRectFilled(x,y,x+w,y+h,c[1],c[2],c[3],c[4],r or 0)
end
local function border(x,y,w,h,c,r)
    I.DrawRect(x,y,x+w,y+h,c[1],c[2],c[3],1,r or 0)
end
local function line(x,y,x2,y2,c,thick)
    I.DrawLine(x,y,x2,y2,c[1],c[2],c[3],1,thick or 1)
end
local function label(x,y,s,c,px)
    if px>=17 then I.PushChatFont(5,px>=18 and 'Georgia' or nil) end
    I.DrawText(x,y,c[1],c[2],c[3],1,s,px)
    if px>=17 then I.PopFont() end
end
local function measure(s,px)
    local w,h=I.CalcTextSize(s)
    return math.ceil(w*px/math.max(1,h))
end
local function fit(s,px,space)
    if measure(s,px)<=space then return s end
    local n=math.max(0,math.floor(#s*space/math.max(1,measure(s,px)))-2)
    while n>0 and measure(s:sub(1,n)..'...',px)>space do n=n-1 end
    -- A truncated item label must end on a full character.
    while n>0 and n<#s and s:byte(n+1)&0xc0==0x80 do n=n-1 end
    return s:sub(1,n)..'...'
end
local function right(x,y,s,c,px)
    label(x-measure(s,px),y,s,c,px)
end
local function badge(x,y,s,c)
    local w=measure(s,13)+18
    paint(x-w,y,w,24,tint,5)
    label(x-w+9,y+5,s,c or gold,13)
    return w
end
local function tick(x,y,c)
    line(x,y+5,x+4,y+9,c,1.5)
    line(x+4,y+9,x+12,y+1,c,1.5)
end
local function gavel(x,y,c)
    line(x,y+15,x+9,y+6,c,2)
    line(x+5,y+3,x+12,y+10,c,2)
    line(x+9,y,x+16,y+7,c,2)
    line(x+5,y+3,x+9,y,c)
    line(x+12,y+10,x+16,y+7,c)
end
local function emblem(x,y,size)
    paint(x,y,size,size,well,7)
    I.DrawCircleFilled(x+size/2,y+size/2,size*.46,tint[1],tint[2],tint[3],.76)
    border(x,y,size,size,edge,7)
    local cx,cy=x+size/2,y+size/2
    for _,d in ipairs({-1,1}) do
        line(cx,cy-10,cx+5*d,cy-2,gold,1.7)
        line(cx+5*d,cy-2,cx+12*d,cy-7,gold,1.7)
        line(cx+12*d,cy-7,cx+8*d,cy+6,gold,1.7)
    end
    line(cx-8,cy+6,cx+8,cy+6,gold,1.7)
    line(cx-8,cy+10,cx+8,cy+10,gold,1.7)
end
function V.button(name,kind,w,h)
    local n=kinds[kind] and push(kinds[kind]) or 0
    local hit=I.Button(name,w or 0,h or 0)
    if n>0 then I.PopStyleColor(n) end
    return hit
end
function V.alignRight(space)
    local w=I.GetContentRegionAvail()
    if w>=space then I.SetCursorPosX(I.GetCursorPosX()+w-space) end
end
function V.divider()
    local x,y=I.GetCursorScreenPos()
    line(x-19,y,x+I.GetContentRegionAvail()+19,y,rule)
    I.Dummy(0,1)
end
local function minimizeButton()
    local x,y=I.GetCursorScreenPos()
    local hit=V.button('##minimize','quiet',33,30)
    line(x+11,y+16,x+22,y+16,dim,1.7)
    if I.IsItemHovered() then I.SetTooltip('%s','Minimize Bidwatch') end
    return hit
end
function V.brand(tour,complete,tools,settings)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    paint(x-19,y-13,w+38,54,shelf,9)
    gavel(x+1,y+8,gold)
    label(x+26,y+4,'Bidwatch',gold,22)
    local exit,minimize=false,false
    if tools then
        I.SetCursorPosX(I.GetCursorPosX()+math.floor((w-465)/2))
        tools()
        I.SameLine()
    elseif settings then
        V.alignRight(179)
        if V.button('Settings##head','tab',95,30) then settings() end
        I.SameLine()
    end
    if complete then
        right(x+w,y+8,'Practice',dim,14)
        I.Dummy(0,30)
    else
        V.alignRight(tour and 96 or 75)
        if not tour then
            minimize=minimizeButton()
            I.SameLine()
        end
        exit=V.button(tour and 'Skip tour' or 'x##hide','quiet',tour and 96 or 33,30)
    end
    V.divider()
    return exit,minimize
end
function V.settingsHeader(character,live)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    paint(x-19,y-13,w+38,54,shelf,9)
    gavel(x+1,y+8,gold)
    label(x+26,y+4,'Bidwatch',gold,22)
    if w>=370 then
        line(x+128,y+5,x+128,y+26,rule)
        label(x+146,y+7,'Settings',ink,17)
    end
    if w>545 then
        local info=live>0 and (character..'     /     '..live..' live') or character
        right(x+w-168,y+8,fit(info,14,w-437),dim,14)
    end
    V.alignRight(146)
    local back=V.button('Done',nil,104,31)
    I.SameLine()
    local minimize=minimizeButton()
    V.divider()
    return back,minimize
end

-- Leave the painted area free of buttons so it doubles as a drag handle.
local urgent=rgb(0xff9489)
function V.strip(s,lot,reviews,image)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    local wide=w>=422
    local split=x+(wide and 107 or 61)
    local left=split+12
    local limit=x+w-82
    if wide then
        gavel(x+2,y+9,gold)
        label(x+27,y,'Bidwatch',gold,15)
    else gavel(x+17,y+1,gold) end
    label(x+(wide and 27 or 6),y+19,s.live..' live',lot and green or dim,13)
    line(split,y+1,split,y+33,rule)
    if lot then
        if wide then
            art(lot.item,left,y+1,32,image)
            left=left+42
        end
        local seconds=math.max(0,math.ceil(lot.deadline-s.now))
        local c=seconds<=math.max(10,s.p.alert) and urgent or green
        if s.p.showTimers then
            local clock=('%02d:%02d'):format(seconds//60,seconds%60)
            local span=measure(clock,16)+18
            paint(limit-span,y+2,span,30,well,6)
            label(limit-span+9,y+9,clock,c,16)
            limit=limit-span-12
        end
        label(left,y,fit(lot.item,15,limit-left),ink,15)
        local number='Lot #'..lot.id
        label(left,y+19,number,dim,13)
        local start=left+measure(number,13)+12
        if s.p.showTimers and s.p.bars and limit-start>28 then
            local progress=math.min(1,seconds/math.max(1,lot.deadline-lot.started))
            paint(start,y+24,limit-start,3,rule,2)
            paint(start,y+24,(limit-start)*progress,3,c,2)
        end
    elseif reviews>0 then
        label(left,y+9,fit(reviews..' in review',15,limit-left),gold,15)
    else
        label(left,y+9,fit('No live auctions',15,limit-left),dim,15)
    end
    V.alignRight(71)
    local bx,by=I.GetCursorScreenPos()
    local restore=V.button('##restore','selected',34,32)
    line(bx+11,by+16,bx+23,by+16,gold,1.7)
    line(bx+17,by+10,bx+17,by+22,gold,1.7)
    if I.IsItemHovered() then I.SetTooltip('%s','Restore Bidwatch') end
    I.SameLine()
    local hide=V.button('x##hide','quiet',28,32)
    if I.IsItemHovered() then I.SetTooltip('%s','Hide Bidwatch') end
    return hide,restore
end

function V.settingStatus(status,message,changed,w)
    local x,y=I.GetCursorScreenPos()
    local c=changed and gold or dim
    local dot=changed and gold or green
    I.DrawCircleFilled(x+5,y+(message and 8 or 17),3,dot[1],dot[2],dot[3],1)
    label(x+16,y+(message and 1 or 10),fit(status,14,w-18),c,14)
    if message then label(x+16,y+19,fit(message,14,w-18),ink,14) end
    I.Dummy(w,35)
    if message and I.IsItemHovered() then I.SetTooltip('%s',message) end
end

function V.settingLink(name,icon,active,count)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    local hit=V.button('##nav-'..name,active and 'selected' or 'quiet',w,29)
    local c=active and gold or dim
    if active then paint(x,y+4,3,21,gold,2) end
    label(x+13,y+7,icon,c,14)
    label(x+39,y+7,name,active and gold or ink,15)
    if count and count>0 then right(x+w-12,y+7,tostring(count),gold,14) end
    return hit
end

-- Small schematics reflect the real list, board and compact views. The
-- full preview is a keyboard-navigable button, including the caption.
function V.viewOption(id,title,active,w)
    local accent=gold
    local x,y=I.GetCursorScreenPos()
    local hit=V.button('##view-'..id,active and 'selected' or nil,w,103)
    if active then border(x,y,w,103,accent,6) end
    local base=x+13
    local span=w-26
    local function stripe(left,top,width,c,h)
        paint(base+left,y+top,width,h or 4,c,2)
    end
    paint(base,y+12,span,51,well,4)
    if id=='board' then
        local cell=math.floor((span-22)/3)
        for col=0,2 do
            local left=7+(cell+4)*col
            stripe(left,18,cell,shelf,39)
            stripe(left+4,23,cell-8,col==0 and accent or green,3)
            for i=1,3 do stripe(left+4,23+8*i,cell-8,rule) end
        end
    elseif id=='desk' then
        local pane=math.floor(span*.34)
        for i=0,2 do stripe(6,18+i*14,pane,i==0 and edge or shelf,11) end
        stripe(pane+13,19,span-pane-20,accent)
        for i=1,3 do stripe(pane+13,19+10*i,span-pane-20,rule,6) end
    else
        for i=0,2 do
            stripe(8,19+i*14,7,i==0 and accent or dim,7)
            stripe(22,20+i*14,span-57,rule,5)
            stripe(span-27,20+i*14,18,i==0 and green or dim,5)
        end
    end
    label(base,y+74,title,active and accent or ink,15)
    if active and w>measure(title,15)+43 then tick(x+w-26,y+77,accent) end
    return hit
end

function V.swatch(name,selected,w)
    local c=palettes[name][1]
    local x,y=I.GetCursorScreenPos()
    local hit=V.button('##accent-'..name,selected and 'selected' or nil,w,32)
    I.DrawCircleFilled(x+16,y+16,5,c[1],c[2],c[3],1)
    label(x+30,y+8,name,ink,15)
    if selected then border(x,y,w,32,c,6) end
    return hit
end
function V.steps(step)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    local narrow=w<380
    local span=(w-(narrow and 24 or 78))/2
    for k,name in ipairs({'Pick an item','Watch bids','Review'}) do
        local dx=x+(k-1)*span
        local c=step>k and tint or step==k and hot or shelf
        I.DrawCircleFilled(dx+12,y+14,12,c[1],c[2],c[3],1)
        if step>k then tick(dx+6,y+9,gold)
        else label(dx+8,y+7,tostring(k),step==k and dark or dim,14) end
        if not narrow then label(dx+33,y+7,name,step==k and gold or dim,14) end
        if k<3 then
            local left=dx+(narrow and 32 or 42+measure(name,14))
            if left<dx+span-10 then line(left,y+14,dx+span-10,y+14,rule) end
        end
    end
    I.Dummy(0,36)
    if narrow then V.text(({'Pick an item','Watch bids','Review'})[math.min(3,step)],gold) end
end
-- Limit inspection to the icon. The rest of a selectable row still selects
-- the auction, and an unlinked preview is never treated as an item link.
local function iconHit(name,sub,x,y,size,link)
    if not I.IsItemHovered() then return false end
    if link and I.IsMouseHoveringRect and I.IsMouseHoveringRect(x,y,x+size,y+size) then
        I.SetTooltip('%s','Inspect '..name)
        return I.IsItemClicked(0)
    end
    I.SetTooltip('%s',sub and name..'  /  '..sub or name)
    return false
end
function V.smallItem(name,size,image,link)
    local x,y=I.GetCursorScreenPos()
    art(name,x,y,size,image)
    I.Dummy(size,size)
    return iconHit(name,nil,x,y,size,link)
end
function V.hero(item,sub,status,practice,won,image,link)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    local small=w<410
    local h=small and 68 or 80
    local size=small and 38 or 48
    paint(x,y,w,h,shelf,8)
    border(x,y,w,h,rule,8)
    if practice then emblem(x+15,y+16,size) else art(item,x+15,y+16,size,image) end
    local sx=x+size+28
    local badgeWidth=0
    if status and status~='' then
        if won then
            badgeWidth=measure(status,15)+10
            right(x+w-14,y+h/2-7,status,green,15)
        else badgeWidth=badge(x+w-14,y+h/2-12,status) end
    end
    local space=math.max(36,x+w-22-badgeWidth-sx)
    local sz=small and 16 or 19
    label(sx,y+h/2-21,fit(item,sz,space),purple,sz)
    label(sx,y+h/2+5,fit(sub,13,space),dim,13)
    I.Dummy(w,h)
    return iconHit(item,sub,x+15,y+16,size,link)
end
function V.stats()
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    y=y-10
    paint(x,y,w,76,well,7)
    border(x,y,w,76,rule,7)
    for i,name in ipairs({'Minimum','Min. raise','Fixed timer'}) do
        local dx=x+(i-1)*w/3
        if i>1 then line(dx,y+16,dx,y+60,rule) end
        label(dx+12,y+18,name,dim,13)
        label(dx+12,y+40,({'20 DKP','+5 DKP','60 sec'})[i],ink,16)
    end
    I.Dummy(w,67)
end
function V.row(name,tag,amount,meta,lead)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    local rhs=measure(amount,15)+24
    local chip=measure(tag,13)+18
    local title=fit(name,15,math.max(30,w-rhs-chip-38))
    local tx=x+measure(title,15)+24
    paint(x,y,w,38,well,4)
    label(x+13,y+11,title,lead and gold or ink,15)
    badge(tx+chip,y+7,tag)
    if meta and meta~='' and w>430 then
        label(tx+chip+10,y+12,fit(meta,13,w-rhs-(tx+chip+15-x)),dim,13)
    end
    right(x+w-14,y+11,amount,ink,15)
    I.Dummy(w,38)
end
function V.footer(s)
    local totals={}
    local count=0
    for _,row in ipairs(s.db.ledger) do
        if row.night==s.night then
            count=count+1
            totals[row.currency]=(totals[row.currency] or 0)+row.cost
        end
    end
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    line(x,y,x+w,y,rule)
    label(x,y+13,s.name..'    /    Night '..s.night..'    /    '..s.live..' live',dim,14)
    local summary=count..' awarded'
    if totals.DKP then summary=summary..'   /   '..totals.DKP..' DKP' end
    right(x+w,y+13,summary,gold,14)
    I.Dummy(w,29)
end
function V.clock(l,s)
    if l.status~='live' or not s.p.showTimers or s.p.bars==false then return end
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    local secs=math.max(0,l.deadline-s.now)
    local fraction=math.min(1,secs/math.max(1,l.deadline-l.started))
    local c=secs<=math.max(10,s.p.alert) and hot or green
    paint(x,y,w,3,rule,2)
    if fraction>0 then paint(x,y,w*fraction,3,c,2) end
    I.Dummy(w,3)
end
function V.cardTitle(id,mode,clock,private)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    label(x,y+4,('#%02d'):format(id),dim,13)
    label(x+47,y+4,mode,private and purple or green,14)
    right(x+w,y,clock,gold,19)
    I.Dummy(w,22)
end
function V.cardItem(name,sub,image,link)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    art(name,x,y,46,image)
    label(x+55,y+2,fit(name,17,w-56),ink,17)
    label(x+55,y+27,fit(sub,13,w-56),dim,13)
    I.Dummy(w,46)
    return iconHit(name,sub,x,y,46,link)
end
function V.total(name,value)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    paint(x,y,w,40,well,5)
    local valueWidth=measure(value,17)
    local space=w-valueWidth-42
    if space<measure(name,13) then
        label(x+11,y+4,fit(name,12,w-22),dim,12)
        label(x+11,y+19,fit(value,15,w-22),gold,15)
    else
        label(x+11,y+13,name,dim,13)
        right(x+w-17,y+11,value,gold,17)
    end
    I.Dummy(w,40)
end
function V.pick(id,item,sub,time,on,h,image,link)
    local x,y=I.GetCursorScreenPos()
    local w=I.GetContentRegionAvail()
    local hit=V.button('##pick'..id,on and 'selected' or 'quiet',w,h)
    if on then border(x,y,w,h,edge,5); paint(x,y,3,h,gold,2) end
    local size=math.min(40,h-12)
    art(item,x+8,y+(h-size)/2,size,image)
    local dx=x+size+19
    label(dx,y+h/2-19,fit(item,15,w-size-28),on and gold or ink,15)
    label(dx,y+h/2+3,fit(sub,13,w-size-77),dim,13)
    right(x+w-9,y+h/2+3,time,on and gold or green,13)
    if link and I.IsItemHovered() and I.IsMouseHoveringRect
        and I.IsMouseHoveringRect(x+8,y+(h-size)/2,x+8+size,y+(h+size)/2) then
        I.SetTooltip('%s','Inspect '..item)
        return false,hit
    end
    if I.IsItemHovered() then I.SetTooltip('%s',item) end
    return hit
end
return V
