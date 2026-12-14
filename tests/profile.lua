package.path='addon/?.lua;'..package.path
local P,E,S=require('profile'),require('engine'),require('session')
local function upgrade()
    local r=E.defaults()
    r.trio,r.registered=true,true
    local p=P.preferences()
    p.view,p.announce='board',true
    local old={version=1,db={rules=r,players={mira={mains={'Mira','Kestrel','Thorne'},balance=160}},
        ledger={{id=3,item='Boots',owner='Mira',winner='Kestrel',cost=80,method='second'}},
        nextId=6,lots={{id=5,status='live',bids={mira={hold=75}}}}},p=p,night=2,profiles={raid=r}}
    local migrated=S.new('Rell',0,old)
    local saved=migrated:save()
    assert(saved.version==2 and saved.db.nextId==6 and saved.night==2)
    assert(saved.db.ledger[1].cost==80 and not saved.db.ledger[1].owner)
    assert(not next(saved.db.players) and not next(saved.db.lots))
    assert(not saved.profiles.raid.trio and not saved.db.rules.registered)
    assert(saved.p.view=='board' and not saved.p.announce)
    assert(old.db.players.mira.balance==160 and old.db.lots[1].bids.mira.hold==75)
    assert(not P.decode('BW1;channels=tell;warnings=30,10,5'))
end

local function policies()
    for _,m in ipairs(E.methods) do
        local r=assert(E.validate({method=m,recipient='Rell',warnings={11,4},
            routes={tell={place='zone',raise='tiered',step=2,high=11}},alt='penalty',rejoin=false}))
        local code=P.encode(r)
        local copy=assert(P.decode(code))
        assert(copy.rejoin==false and copy.routes.tell.high==11 and copy.method==m)
        assert(P.encode(copy)==code)
        assert(not P.decode(code..';slots=2'))
        assert(not P.decode(code..';boardAt=3'))
        assert(not P.decode(code..';lead=abc/def'))
    end
end

local function announcements()
    local s,t=S.new('Rell',0),S.new('Tavi',0)
    assert(s:channel('LootCouncil',2,true))
    assert(s:rules({lead='Rell',second='Nara',dual=true}))
    s.p.announce=true
    assert(s:open('Ring of Snow'))
    local line=s:drain():match('^/rsay (.+)$')
    t:line("Stranger tells the raid,  '"..line.."'")
    assert(#t.invitations==0)
    t:line("Rell tells the raid,  '"..line.."'")
    local inv=t.invitations[1]
    assert(inv and inv.item=='Ring of Snow' and inv.amount==20 and inv.id==1)
    assert(inv.first=='Rell' and inv.second=='Nara' and inv.channel=='tell')
    assert(not t:drain() and not next(t.db.lots))
    t:tick(60)
    assert(#t.invitations==0)
    assert(s:rules({method='open',channels={raid=true},routes={raid={min=35}}}))
    assert(s:open("Thorn's Eye"))
    line=s:drain():match('^/rsay (.+)$')
    t:line("Rell tells the raid,  '"..line.."'")
    assert(t.invitations[1].channel=='raid' and t.invitations[1].amount==35)
end

local function order()
    local s=S.new('Mira',0)
    assert(s:send('raid','Hello'))
    assert(s:submit(1,25,'Main',nil,'tell','Rell','Nara'))
    assert(s:submit(1,nil,nil,nil,'tell','Rell','Nara'))
    assert(s:drain()=='/tell Rell !bid 1 25 Main')
    assert(s:drain()=='/tell Nara !bid 1 25 Main')
    assert(s:drain()=='/tell Rell !pass 1')
    assert(s:drain()=='/tell Nara !pass 1')
    assert(s:drain()=='/rsay Hello')
end

order()
upgrade()
policies()
announcements()
print('profile: all 19 policy round trips, profile migration and bidder invitations passed')
