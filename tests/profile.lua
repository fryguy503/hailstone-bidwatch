package.path='addon/?.lua;'..package.path
local P,E,S=require('profile'),require('engine'),require('session')
local function imports()
    local db=E.new()
    assert(P.import(db,'Mira,150,Mira Kestrel Thorne,Tavi Nox,95\nLyra\t250')==2)
    assert(E.player(db,'nox').balance==150)
    assert(E.player(db,'lyra').balance==250)
    local old=db.players
    assert(not P.import(db,'Mira,99\nLyra,110,Lyra,Tavi'))
    assert(not P.import(db,'Mira,99\nMIRA,100'))
    assert(not P.import(db,'Mira,99\nLyra,0,,,101'))
    assert(not P.import(db,'Mira,99\nLyra,2.5'))
    assert(db.players==old and E.player(db,'Mira').balance==150)
    assert(P.import(db,'Mira,199')==1 and E.player(db,'Tavi').attendance==95)
    assert(E.open(db,'Test',0))
    assert(E.bid(db,1,{sender='Mira',tag='MT',amount=100,channel='tell'},10))
    assert(not P.import(db,'Lyra,1\nMira,2'))
    assert(E.player(db,'Lyra').balance==250)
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
imports()
policies()
announcements()
print('profile: all 19 policy round trips, roster transactions and bidder invitations passed')
