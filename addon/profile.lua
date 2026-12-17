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

-- A missing preference in an older save must not change where bids go or
-- interrupt a returning officer with first-use instructions.
function P.preferences(existing)
    return {
        view='desk', start='last', theme='Gold', density='Normal', sort='Number',
        hideClosed=true, showSender=false, dkpSite="", showSource=true, showTimers=true, bars=true, showCounts=true,
        compactAt=0, boardAt=0, columns=3, alert=10, extension=15, focusNew=false, simple=not existing,
        tourDone=existing or false, announce=false, recordLate=false, officerChannel='', slots={}, outChannel=existing and 'tell' or 'raid',
        receiver='', witness='', tag='Main', quickStep=5, label='Raid night',
        format='Discord', detail=false, sessionOnly=true, launch='last', minimized=false,
        confirmBids=false, confirmPass=true, pinnedOnly=false, showIncoming=true, quick=true,
        lastAward=true, showRules=true, alertNew=false, autoCollect=true, pairOnly=false, skipDuplicates=false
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
    local d, fields = E.defaults(), {'BW2'}
    local bid,pass=E.words(r)
    for _,k in ipairs(P.keys(d)) do
        local v = r[k]
        -- An officer who turned MA off can still share ordinary auctions
        -- with older monitors. Keep any unused MA controls local.
        if (k=='maCap' or k=='maPenalty' or k=='maPriority') and not E.maEnabled(r) then v=nil end
        if k=='bidWord' then v=bid or v or d[k] end
        if k=='passWord' then v=pass or v or d[k] end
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
        elseif v~=nil and v~=d[k] then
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
    assert(type(text)=='string' and #text<=4096 and text:sub(1,4)=='BW2;')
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
        -- Show actual values even when BW2 omits them. The wire baseline
        -- and a new officer's default bidding method are different.
        for k,v in pairs(E.defaults()) do
            if out[k]==nil and type(v)~='table' then out[k]=tostring(v) end
        end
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
    local lines={format=='CSV' and 'Night,Lot,Item,Recipient,Sender,Designation,Price,Currency,Method,Pickup'
        or (format=='Discord' and '**' or '')..display(p.label,format)..(format=='Discord' and '**' or '')}
    for _,a in ipairs(state.ledger) do
        if selected and selected==a.id or not selected and (not p.sessionOnly or night==(a.night or 1)) then
            items[#items+1]=a
            local currency=a.currency or 'DKP'
            local who=(a.sender or a.winner)..' / '..currency
            total[currency]=(total[currency] or 0)+a.cost
            players[who]=(players[who] or 0)+a.cost
            local pickup=a.picked and 'Collected' or 'Pending'
            if format=='CSV' then
                lines[#lines+1]=table.concat({a.night or 1,a.id,cell(a.item),cell(a.winner),
                    cell(a.sender),cell(a.tag),a.cost,cell(currency),cell(a.method),pickup},',')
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

-- Version one grouped characters by account. Only carry forward public
-- award data, future settings and UI preferences. Unsettled legacy bids
-- need to be rebid because their identity and ranking model has changed.
function P.migrate(file)
    local old=assert(file.db)
    local function rules(raw)
        local r={}
        for k in pairs(E.defaults()) do r[k]=raw[k] end
        return assert(E.validate(r))
    end
    local db=E.new()
    db.rules=rules(old.rules)
    db.night=file.night or 1
    db.nextId=old.nextId or 1
    for _,a in ipairs(old.ledger or {}) do
        local entry={}
        for _,k in ipairs({'id','item','winner','cost','currency','method','tag','picked','time','night','phase'}) do
            entry[k]=a[k]
        end
        entry.currency,entry.method,entry.night=entry.currency or 'DKP',entry.method or 'legacy',entry.night or 1
        db.ledger[#db.ledger+1]=entry
    end
    local profiles={}
    for name,r in pairs(file.profiles or {}) do profiles[name]=rules(r) end
    local preferences=P.preferences(true)
    for k,v in pairs(file.p or {}) do
        if type(preferences[k])==type(v) then preferences[k]=P.clone(v) end
    end
    preferences.announce=false
    return {version=2,db=db,night=db.night,orders=file.orders or {},profiles=profiles,p=preferences}
end

return P
