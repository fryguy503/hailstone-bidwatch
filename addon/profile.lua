-- Local display preferences and officer policy have deliberately disjoint schemas.
local E = require('engine')
local P = {}
function P.clone(t)
    if type(t) ~= 'table' then return t end
    local copy = {}
    for k,v in pairs(t) do copy[k] = P.clone(v) end
    return copy
end

function P.keys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys+1] = k end
    table.sort(keys)
    return keys
end

function P.preferences()
    return {
        view='desk', start='last', theme='Gold', density='Normal', sort='Number',
        hideClosed=true, showOwner=false, showSource=true, showTimers=true, showCounts=true,
        compactAt=0, boardAt=0, columns=2, alert=10, focusNew=false, simple=false,
        announce=false, officerChannel='', slots={}, outChannel='tell',
        receiver='', witness='', tag='Main', quickStep=5, label='Raid night',
        format='Discord', detail=false, sessionOnly=true, autoOpen=true,
        confirmBids=false, confirmPass=true, pinnedOnly=false, showIncoming=true, quick=true,
        lastAward=true, showRules=true, alertNew=false
    }
end

P.views = {desk='Auction desk', board='Multi-lot board', mini='Raid mini'}
function P.view(p, live)
    if p.boardAt > 0 and live >= p.boardAt then return 'board' end
    if p.compactAt > 0 and live <= p.compactAt then return 'mini' end
    return p.view
end

function P.use(p, id)
    if not P.views[id] then return nil, 'Choose desk, board or mini.' end
    p.view, p.compactAt, p.boardAt = id, 0, 0
    return true
end

local routeKeys = {min=true,step=true,raise=true,multiple=true,threshold=true,high=true,place=true,distance=true}
local function channel(s)
    return type(s)=='string' and #s<=24 and s:match('^[a-z][a-z0-9_%-]*$') ~= nil
end
P.channel = channel

-- Send a compact delta against versioned built-in defaults. Never send characters,
-- balances, the local chat slot, private bids, or a URL. Parsing is data-only.
function P.encode(r)
    local d, fields = E.defaults(), {'BW1'}
    for _,k in ipairs(P.keys(d)) do
        local v = r[k]
        if k=='channels' then
            local a = {}
            for _,name in ipairs(P.keys(v)) do if v[name] then a[#a+1]=name end end
            fields[#fields+1] = 'channels=' .. table.concat(a, ',')
        elseif k=='warnings' then
            fields[#fields+1]='warnings=' .. table.concat(v, ',')
        elseif k=='routes' then
            for _,name in ipairs(P.keys(v)) do
                for _,key in ipairs(P.keys(v[name])) do
                    fields[#fields+1]=name..'.'..key..'='..tostring(v[name][key])
                end
            end
        elseif v~=d[k] then
            fields[#fields+1]=k..'='..tostring(v)
        end
    end
    return table.concat(fields, ';')
end

local function scalar(example, s)
    if type(example)=='boolean' then
        if s=='true' then return true end
        if s=='false' then return false end
    elseif type(example)=='number' then
        if s:match('^%d+$') and #s<=10 then return tonumber(s) end
    elseif type(example)=='string' and #s<=48 and s:match('^[%w_%-]*$') then
        return s
    end
end

local function decode(text)
    assert(type(text)=='string' and #text<=4096 and text:sub(1,4)=='BW1;')
    local r,seen=E.defaults(),{}
    for pair in text:sub(5):gmatch('[^;]+') do
        local k,v=pair:match('^([%w_.%-]+)=(.*)$')
        assert(k and not seen[k])
        seen[k]=true
        if k=='channels' then
            r.channels={}
            for name in v:gmatch('[^,]+') do assert(channel(name)); r.channels[name]=true end
        elseif k=='warnings' then
            r.warnings={}
            for n in v:gmatch('[^,]+') do r.warnings[#r.warnings+1]=assert(scalar(0,n)) end
        else
            local name,key=k:match('^([^.]+)%.([^.]+)$')
            local target=r
            if name then
                assert(channel(name) and routeKeys[key])
                r.routes[name]=r.routes[name] or {}
                target,k=r.routes[name],key
            end
            local value=scalar(r[k],v)
            assert(value~=nil)
            target[k]=value
        end
    end
    assert(P.encode(r)==text)
    return E.validate(r)
end

function P.decode(text)
    local ok,r,e=pcall(decode,text)
    if ok and r then return r end
    return nil,e or 'Incompatible or incomplete policy. Both officers need the same version.'
end

function P.diff(old,new)
    local function flat(r)
        local out={}
        for k,v in P.encode(r):gmatch(';([^=;]+)=([^;]*)') do out[k]=v end
        return out
    end
    local a,b,changes=flat(old),flat(new),{}
    for k in pairs(a) do if b[k]==nil then b[k]='(default)' end end
    for _,k in ipairs(P.keys(b)) do
        if a[k]~=b[k] then
            changes[#changes+1]=k..'  '..(a[k] or '(default)')..'  ->  '..b[k]
        end
    end
    return changes
end

local function cell(s)
    s=tostring(s or '')
    if s:match('^%s*[=+@%-]') then s="'"..s end
    return '"'..s:gsub('"','""')..'"'
end
local function display(s,format)
    if format~='Discord' then return s end
    return s:gsub('@','@\226\128\139'):gsub('([*_~|>])','\\%1')
end

function P.report(state,p,selected,night)
    local format,items,players,total=p.format,{}, {}, {}
    local lines={format=='CSV' and 'Night,Lot,Item,Recipient,Owner,Price,Currency,Method,Pickup'
        or (format=='Discord' and '**' or '')..display(p.label,format)..(format=='Discord' and '**' or '')}
    for _,a in ipairs(state.ledger) do
        if selected and selected==a.id or not selected and (not p.sessionOnly or night==(a.night or 1)) then
            items[#items+1]=a
            local currency=a.currency or 'DKP'
            local who=(a.owner or a.winner)..' / '..currency
            total[currency]=(total[currency] or 0)+a.cost
            players[who]=(players[who] or 0)+a.cost
            local pickup=a.picked and 'Collected' or 'Pending'
            if format=='CSV' then
                lines[#lines+1]=table.concat({a.night or 1,a.id,cell(a.item),cell(a.winner),
                    cell(a.owner),a.cost,cell(currency),cell(a.method),pickup},',')
            elseif format~='By player' or selected then
                lines[#lines+1]=string.format('#%d %s -> %s | %s %s%s',a.id,display(a.item,format),
                    a.winner,a.cost,currency,p.detail and ' | '..a.method..' | '..pickup or '')
            end
        end
    end
    if #items==0 then return '',0 end
    if format=='By player' and not selected then
        for _,name in ipairs(P.keys(players)) do lines[#lines+1]=name..'  '..players[name] end
    end
    if format~='CSV' and not selected then
        local totals={#items..(#items==1 and ' award' or ' awards')}
        for _,k in ipairs(P.keys(total)) do totals[#totals+1]=total[k]..' '..k end
        lines[#lines+1]=table.concat(totals,' | ')
    end
    return table.concat(lines,'\n'),#items
end

-- A deliberately small import format for pasting a sheet. Validate the entire
-- batch against a temporary roster before replacing any live player record.
function P.import(db,raw)
    local scratch={players=P.clone(db.players),lots=db.lots}
    local seen,count={},0
    for line in raw:gmatch('[^\r\n]+') do
        if line:match('%S') then
            local row={}
            for field in (line:gsub('\t',',')..','):gmatch('(.-),') do
                row[#row+1]=field:match('^%s*(.-)%s*$')
            end
            count=count+1
            local owner=row[1]
            if count>200 or #row<2 or #row>5 or seen[owner:lower()] or not row[2]:match('^%d+$')
                or (row[5] and row[5]~='' and not row[5]:match('^%d+$')) then
                return nil,'Check columns and unique owners on row '..count..' (max 200).'
            end
            local rec={balance=tonumber(row[2]),attendance=tonumber(row[5])}
            for idx,k in ipairs({'mains','alts'}) do
                local cellText=row[idx+2]
                if cellText and cellText~='' then
                    rec[k]={}
                    for n in cellText:gmatch('[^ +]+') do rec[k][#rec[k]+1]=n end
                end
            end
            local ok,err=E.register(scratch,owner,rec)
            if not ok then return nil,'Row '..count..'  '..err end
            seen[owner:lower()]=true
        end
    end
    if count==0 then return nil,'Paste at least one row.' end
    db.players=scratch.players
    return count
end

return P
