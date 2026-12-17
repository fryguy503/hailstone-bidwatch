package.path='addon/?.lua;'..package.path
local E,P,C,S=require('engine'),require('profile'),require('chat'),require('session')

local function auction(r)
    local s=E.new()
    local l=assert(E.open(s,'Frostweave Crown',0,r))
    return s,l
end
local function bid(s,sender,amount,tag,ch)
    return E.bid(s,1,{sender=sender,amount=amount,tag=tag,channel=ch or 'tell',roll=true},1)
end
local function pass(s,sender)
    return E.pass(s,1,{sender=sender,channel='tell'},1)
end

-- The recorded 1.1.2 policy and approval fingerprints also apply to a
-- restored auction whose original rules predate the Main Alt fields.
do
    local s,l=auction({method='open',channels={raid=true},mainFirst=true})
    assert(not E.maEnabled(l.rules) and not bid(s,'Rell',20,'MA','raid'))
    assert(bid(s,'Nara',85,'Alt','raid') and bid(s,'Rell',30,'MT','raid'))
    local function checkLegacy()
        assert(C.digest(P.encode(l.rules))=='f27dc1c8')
        assert(C.digest(E.record(s,1))=='8c157ac8')
        assert(not E.nextBid(s,1,'raid','Nara','MA'))
    end
    checkLegacy()
    l.rules.maPriority,l.rules.maCap,l.rules.maPenalty='alt',120,8
    checkLegacy()
    l.rules.ma,l.rules.maPriority,l.rules.maCap,l.rules.maPenalty=nil,nil,nil,nil
    checkLegacy()
    assert(not bid(s,'Kestrel',105,'ma','raid'))
    local restored=assert(P.decode(P.encode(l.rules)))
    assert(#P.diff(l.rules,restored)==0 and restored.ma=='disabled')
    for _,r in ipairs({{ma=true},{ma='no'},{maPriority='other'},{maCap=0},
        {maCap=100000001},{maCap=4.2},{maPenalty=-1},{maPenalty=100}}) do
        assert(not E.validate(r))
    end
end

-- Public offers compete within their own tier. Changing designation
-- cannot reset the sender's personal raise requirement.
do
    local s,l=auction({method='open',ma='free',channels={tell=true,raid=true},
        routes={raid={step=8,multiple=5}}})
    assert(bid(s,'Kestrel',200,'Alt'))
    assert(bid(s,'Mira',100,'ma').tag=='MA')
    assert(bid(s,'Nara',30,'MT'))
    assert(E.nextOffer(l,'tell',nil,'Alt')==205)
    assert(E.nextOffer(l,'tell',nil,'MA')==105)
    assert(E.nextOffer(l,'raid',nil,'MA')==110)
    assert(E.nextOffer(l,'tell',nil,'Main')==35)
    assert(E.nextOffer(l,'tell','Mira','Main')==105)
    assert(not bid(s,'Mira',40,'Main') and not bid(s,'Rell',104,'MA'))
    assert(E.winner(s,1).tag=='MT' and pass(s,'Nara'))
    assert(E.winner(s,1).tag=='MA' and pass(s,'Mira'))
    assert(E.winner(s,1).tag=='Alt' and E.pending(s,1)==1)
    assert(bid(s,'Mira',25,'MA') and E.close(s,1,2))
    assert(not E.award(s,1,3))
    assert(E.verify(s,1,'Mira',false) and E.verify(s,1,'Kestrel',true))
    assert(E.award(s,1,3).tag=='Alt')
end

-- Shared tiers use the existing main-first switch. A +1 roll always
-- separates tiers, then considers previous wins within the same tier.
do
    for _,priority in ipairs({'main','alt'}) do
        for _,split in ipairs({false,true}) do
            local s=auction({ma='free',maPriority=priority,mainFirst=split})
            assert(bid(s,'Mira',90,'MA') and bid(s,'Sol',40,'Main') and bid(s,'Nara',80,'Alt'))
            assert(E.winner(s,1).sender==((split and priority=='alt') and 'Sol' or 'Mira'))
        end
    end
    local s=auction({method='plusone',ma='cap',maCap=20})
    s.ledger={{id=3,sender='Mira',night=1}}
    assert(bid(s,'Mira',80,'MA') and bid(s,'Nara',100,'Alt'))
    assert(E.winner(s,1).sender=='Mira')
    assert(bid(s,'Rell',3,'MA') and E.winner(s,1).sender=='Rell')
    assert(bid(s,'Sol',1,'Main') and E.winner(s,1).sender=='Sol')
end

-- Costs, thresholds and penalties are independent of ordinary Alt rules.
do
    local s=auction({ma='cap',maCap=65,alt='cap',cap=45})
    assert(not bid(s,'Mira',66,'MA') and bid(s,'Mira',65,'MA'))
    assert(not bid(s,'Nara',46,'Alt') and bid(s,'Nara',45,'Alt'))
    assert(E.price(s,1)==20)
    s=auction({method='percent',ma='cap',maCap=45,alt='disabled'})
    assert(bid(s,'Mira',1,'MA') and E.close(s,1,2))
    assert(E.verify(s,1,'Mira',true) and not E.setCost(s,1,46))
    assert(E.setCost(s,1,45) and E.award(s,1,3).cost==45)
    s=auction({method='fixed',ma='cap',maCap=19})
    assert(not bid(s,'Mira',1,'MA'))
    s=auction({method='platinum',ma='penalty',maPenalty=75})
    assert(bid(s,'Mira',100,'MA').score==100)
    s=auction({method='open',ma='penalty',maPenalty=25,alt='penalty',penalty=50})
    assert(bid(s,'Mira',100,'MA').score==75)
    assert(bid(s,'Sol',100,'Alt').score==50)
    assert(E.nextBid(s,1,'tell','Nara','MA')==107)
    assert(E.nextBid(s,1,'tell','Nara','Alt')==110)
    for _,method in ipairs({'second','proxy'}) do
        s=auction({method=method,ma='penalty',maPenalty=25})
        assert(bid(s,'Mira',100,'MA') and bid(s,'Nara',60,'MA') and bid(s,'Sol',500,'Alt'))
        assert(E.price(s,1)==67) -- ceil((45 + 5) / 0.75)
        assert(bid(s,'Rell',25,'Main') and E.price(s,1)==20)
    end
end

-- All methods retain the designation in the award. A tie in a lower
-- tier cannot displace the winning tier, even with higher raw amounts.
do
    for _,method in ipairs(E.methods) do
        local s=auction({method=method,ma='free',recipient='Mira'})
        assert(E.metadata(s,'Mira',{priority=1,ep=200,gp=10,reserve=true}))
        assert(bid(s,'Mira',50,'MA') and E.pending(s,1)==1,method)
        assert(E.close(s,1,2) and E.verify(s,1,'Mira',true))
        if method=='percent' then assert(E.setCost(s,1,25)) end
        local award=assert(E.award(s,1,3))
        assert(award.tag=='MA' and award.method==method)
    end
    local s=auction({ma='free'})
    assert(bid(s,'Mira',50,'MA') and bid(s,'Sol',50,'MA'))
    assert(bid(s,'Reese',70,'Alt') and bid(s,'Ian',70,'Alt'))
    assert(E.close(s,1,2) and not E.winner(s,1) and #E.ties(s,1)==2)
    assert(not E.resolve(s,1,'Ian') and E.resolve(s,1,'Sol'))
    assert(E.winner(s,1).sender=='Sol' and E.price(s,1)==50)
end

-- A proposal, queued snapshot, lot invitation and paired review must
-- preserve the same terms, even if defaults change after queueing.
do
    local lead,peer=S.new('Rell',0),S.new('Nara',0)
    local function send(kind,id)
        assert(lead:sync(kind,id))
        while #lead.queue>0 do
            local frame=assert(lead:drain()):match('^/1 (.+)$')
            peer:line("Rell tells Council:3, '"..frame.."'")
        end
    end
    assert(lead:channel('Council',1,true) and peer:channel('Council',3,true))
    local r={dual=true,lead='Rell',second='Nara'}
    assert(peer:rules(r))
    r.ma,r.maPriority,r.maCap,r.maPenalty='cap','main',90,30
    assert(lead:rules(r))
    send('rules')
    assert(peer.proposal and #peer.proposal.diff==4 and peer.db.rules.ma=='disabled')
    assert(peer:accept('rules') and peer.db.rules.maCap==90 and peer.db.rules.maPriority=='main')
    lead.profiles.Raid=P.clone(lead.db.rules)
    assert(lead:enqueue('Boots'))
    lead=S.new('Rell',1,P.clone(lead:save()))
    assert(lead.profiles.Raid.ma=='cap' and lead.profiles.Raid.maPenalty==30)
    r.ma='disabled'
    assert(lead:rules(r) and peer:rules(r))
    assert(lead:dequeue(1,true))
    send('lot',1)
    assert(peer:accept('lot',1))
    for _,s in ipairs({lead,peer}) do
        assert(not s:bid({id=1,sender='Mira',amount=91,channel='tell',tag='MA'}))
        assert(s:bid({id=1,sender='Mira',amount=90,channel='tell',tag='MA'}))
        assert(s:act('close',1) and not s:sync('approve',1))
        assert(s:verify(1,'Mira',true))
    end
    assert(E.record(lead.db,1)==E.record(peer.db,1))
    send('approve',1)
    assert(peer:accept('approval') and peer:sync('approve',1))
    assert(peer:act('award',1) and peer.db.ledger[1].tag=='MA')
    peer.p.format='CSV'
    assert(P.report(peer.db,peer.p,1):find('"MA"',1,true))
end

print('Main Alt: tiers, raises, limits, prices, reviews, presets, migration and sync passed')
