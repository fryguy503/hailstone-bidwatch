-- Shared controls for a lot and its defaults. The field IDs are local to
-- the section, so switching panels won't retarget a focused input.
local I,V=require('ImGui'),require('skin')
local P,E=require('profile'),require('engine')
local F={action=V.button}
local spacing=10
local function avail() return (I.GetContentRegionAvail()) end
function F.hint(label) V.text(label,V.dim,14) end

function F.section(title,hint)
    local x,y=I.GetCursorScreenPos()
    local w=avail()
    local caption=title:upper()
    local offset=I.CalcTextSize(caption)+13
    V.text(caption,V.gold,14)
    if offset<w-5 then I.DrawLine(x+offset,y+7,x+w,y+7,.28,.28,.31,1,1) end
    if hint then F.hint(hint) end
end

-- Groups provide the row height, including context-dependent controls.
-- Use explicit column offsets so a short label cannot pull its neighbor left.
function F.grid(n,cell,minWidth)
    if n<1 then return end
    local width=avail()
    local count=math.max(1,math.min(n,math.floor((width+spacing)/((minWidth or 175)+spacing))))
    local w=math.max(1,math.floor((width+spacing)/count)-spacing)
    local left=I.GetCursorPosX()
    for i=1,n do
        local col=(i-1)%count
        if col>0 then I.SameLine(); I.SetCursorPosX(left+col*(w+spacing)) end
        I.BeginGroup()
        I.PushTextWrapPos(I.GetCursorPosX()+w)
        cell(i,w)
        I.PopTextWrapPos()
        I.EndGroup()
    end
end

function F.caption(label,w)
    w=w or avail()
    -- SameLine inherits the previous input's text baseline. Reserve a
    -- caption line explicitly so every control in the row starts level.
    I.PushStyleVar(ImGuiStyleVar.ItemSpacing,spacing,4)
    if I.CalcTextSize(label)<=w then
        local x,y=I.GetCursorScreenPos()
        I.DrawText(x,y,V.dim[1],V.dim[2],V.dim[3],1,label,14)
        I.Dummy(w,14)
    else
        F.hint(label)
    end
    I.PopStyleVar()
    I.SetNextItemWidth(math.max(1,w))
    return '##'..label
end
function F.number(t,key,label,w)
    local v,changed=I.InputText(F.caption(label,w),tostring(t[key] or 0))
    if changed and #v<=9 and v:match('^%d*$') then
        t[key]=tonumber(v) or 0
        return true
    end
    return false
end
function F.field(t,key,label,w)
    local v,changed=I.InputText(F.caption(label,w),tostring(t[key] or ''))
    if changed then t[key]=v end
    return changed
end
function F.choose(t,key,label,values,names,w)
    local old=t[key]
    if I.BeginCombo(F.caption(label,w),tostring(names and names[old] or old or '-')) then
        for _,value in ipairs(values) do
            local _,hit=I.Selectable(tostring(names and names[value] or value),old==value)
            if hit then t[key]=value end
        end
        I.EndCombo()
    end
    return old~=t[key]
end
function F.check(t,key,label,width)
    local wrap=I.CalcTextSize(label)+42>(width or avail())
    local value,changed=I.Checkbox(wrap and '##'..label or label,t[key] or false)
    if wrap then
        I.SameLine()
        V.text(label,V.ink,14)
    end
    if changed then t[key]=value end
    return changed
end

-- The auction method controls the review options, never the reverse.
function F.method(r,label,names,w)
    if not F.choose(r,'method',label,E.methods,names,w) then return end
    local kind=E.kind(r.method)
    if kind~='private' then r.dual=false end
    if kind=='public' then r.channels={raid=true}
    elseif kind=='private' then r.channels={tell=true} end
end
function F.review(r)
    -- Allow an older preset with two records to opt out without changing its method.
    if E.kind(r.method)~='private' and not r.dual then return end
    if F.check(r,'dual','Two-officer review') and r.dual then r.channels={tell=true} end
end

local modes={'disabled','free','cap','penalty'}
local policies={free='Unrestricted',cap='Maximum bid',penalty='Ranking penalty',disabled='Disabled'}
local priorities={middle='Between Main and Alt',main='Same as Main',alt='Same as Alt'}

function F.priority(r)
    local ma,alt=E.maEnabled(r),r.alt~='disabled'
    local split=r.mainFirst or r.method=='plusone'
    if ma and r.maPriority=='middle' then return alt and 'Main / MT > MA > Alt' or 'Main / MT > MA' end
    if not split then return 'All eligible bids together' end
    if ma and r.maPriority=='alt' then return alt and 'Main / MT > MA / Alt' or 'Main / MT > MA' end
    if not alt then return 'All eligible bids together' end
    return ma and 'Main / MT / MA > Alt' or 'Main / MT > Alt'
end

-- The saved defaults and one-lot overrides use identical declaration rules.
function F.designations(r)
    local bounded=r.ma=='cap' or r.ma=='penalty'
    F.grid(bounded and 3 or E.maEnabled(r) and 2 or 1,function(i,w)
        if i==1 then F.choose(r,'ma','Main Alt (MA) bidding',modes,policies,w)
        elseif i==2 then F.choose(r,'maPriority','MA priority',{'middle','main','alt'},priorities,w)
        elseif r.ma=='cap' then F.number(r,'maCap','Maximum MA offer',w)
        elseif r.ma=='penalty' then F.number(r,'maPenalty','MA ranking penalty (%)',w) end
    end,192)
    F.grid((r.alt=='cap' or r.alt=='penalty') and 2 or 1,function(i,w)
        if i==1 then F.choose(r,'alt','Alt bidding',modes,policies,w)
        elseif r.alt=='cap' then F.number(r,'cap','Maximum alt offer',w)
        elseif r.alt=='penalty' then F.number(r,'penalty','Alt ranking penalty (%)',w) end
    end)
    if r.method~='plusone' and not (E.maEnabled(r) and r.maPriority=='middle') then
        F.check(r,'mainFirst','Rank mains ahead of alts')
    end
    V.total('Bid priority',F.priority(r))
end

-- An officer may have left a channel since these rules were saved. Keep
-- that channel visible until they remove it from this draft or rejoin.
function F.sources(selected,list)
    local seen,cell={},155
    for _,name in ipairs(list) do
        seen[name]=true
        cell=math.max(cell,I.CalcTextSize(name)+45)
    end
    F.grid(#list,function(i,w)
        local name=list[i]
        if F.check(selected,name,name,w) and not selected[name] then selected[name]=nil end
    end,cell)
    for _,name in ipairs(P.keys(selected)) do
        if selected[name] and not seen[name] then
            if F.check(selected,name,name..' (unavailable)') then selected[name]=nil end
        end
    end
    if not next(selected) then V.text('Select at least one bid channel.',V.gold) end
    return seen
end
return F
