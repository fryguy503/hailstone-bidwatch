-- Chat calls carry a real item tag only as the last field. All other text,
-- including the visible name, passes the normal single-line command checks.
local C,E,P=require('chat'),require('engine'),require('profile')
local A={}

function A.command(q,slots,items)
    local cmd,why=C.send(q.channel,q.text,q.target,slots[q.channel])
    if not cmd or not q.link then return cmd,why end
    local item=items and items:parse(q.link)
    if not item or q.text:sub(-#item.name)~=item.name then return nil,'Check the selected item link.' end
    if #q.text-#item.name+#item.link>512 then return nil,'Shorten the item announcement.' end
    return cmd:sub(1,-#item.name-1)..item.link
end

function A.opening(l,officer,seconds)
    local r=l.rules
    local source=r.channels.tell and 'tell' or P.keys(r.channels)[1]
    local floor=E.nextOffer(l,source)
    local dest=source=='tell' and ('tell '..officer..(r.dual and ' and '..r.second or '')) or source
    local example
    if E.kind(r.method)=='roll' then
        example='/random 0 '..r.rollMax
    else
        local bid,pass=C.words(r)
        local tags='or MT'..(E.maEnabled(r) and ' / MA' or '')..(r.alt~='disabled' and ' / Alt' or '')
        example=('!%s %d %d Main (%s)'):format(bid,l.id,floor,tags)
        -- Keep the old format for the standard pair. Invitations for custom
        -- words carry both so an invited bidder can withdraw later.
        if not r.canPass then example=example..' / !'..pass..' disabled'
        elseif bid~='bid' or pass~='pass' then example=example..' / !'..pass..' '..l.id end
    end
    return ('Bidwatch #%d | %s | %ds | %s | %s | %s'):format(l.id,r.method,seconds or r.duration,dest,example,l.item)
end

function A.award(a)
    return ('Award #%d to %s for %d %s | %s'):format(a.id,a.winner,a.cost,a.currency,a.item)
end

-- An opening announcement only fills a form after the player chooses it.
function A.invitation(msg,link,now,slots,officerChannel)
    local id,method,duration,dest,example,item=msg.text:match(
        '^Bidwatch #(%d+) | (%a+) | (%d+)s | ([%w_ %-]+) | ([^|]+) | (.+)$')
    if not id or #id>9 or tonumber(id)<1 or #duration>5 or tonumber(duration)<1 or tonumber(duration)>86400
        or not E.kind(method) or E.kind(method)=='roll' or #item>512 or not item:match('%S')
        or (link and item~=link.name) then return end
    local bid,lot,amount,tags,suffix=example:match('^!(%w+) (%d+) (%d+) Main %(([^()]+)%)(.*)$')
    if lot~=id or #amount>9 or tonumber(amount)<1 or tonumber(amount)>100000000 then return end
    local ma=tags=='or MT / MA' or tags=='or MT / MA / Alt'
    if not ma and tags~='or MT' and tags~='or MT / Alt' then return end
    local disabled=suffix:match('^ / !(%w+) disabled$')
    local canPass=not disabled
    local pass=disabled or 'pass'
    if canPass and suffix~='' then
        local word,n=suffix:match('^ / !(%w+) (%d+)$')
        if n~=id then return end
        pass=word
    end
    bid,pass=C.words({bidWord=bid,passWord=pass})
    if not bid then return end
    local first,second=dest:match('^tell (%a+) and (%a+)$')
    first=first or dest:match('^tell (%a+)$')
    if first and (first:lower()~=msg.sender:lower() or (second and first:lower()==second:lower())) then return end
    if second and not C.send('tell','check',second) then return end
    local channel=first and 'tell' or dest
    if not P.channel(channel) or channel==officerChannel or
        not C.send(channel,'check',first,slots[channel]) or
        (E.kind(method)=='private' and not first) then return end
    return {id=tonumber(id),method=method,name=msg.sender,item=item,link=link and link.link,
        channel=channel,first=first or '',second=second or '',amount=tonumber(amount),
        bidWord=bid,passWord=pass,canPass=canPass,ma=ma and 'free' or 'disabled',
        alt=(tags=='or MT' or tags=='or MT / MA') and 'disabled' or nil,
        untilTime=now+tonumber(duration)}
end

-- Do not strip arbitrary links from a line and accidentally create a bid,
-- pass or officer command. Only allow the final tag on an opening call.
function A.linkedOpening(line,items)
    if not items or #line>2047 or not line:find(", +'Bidwatch #%d+ | ") then return end
    local prefix,raw=line:match("^([^\x12]+ | )(\x12[^\x12]+\x12)'$")
    if not raw then return end
    local item=items:parse(raw)
    if item then return C.parse(prefix..item.name.."'"),item end
end

return A
