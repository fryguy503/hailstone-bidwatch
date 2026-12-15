package.path='addon/?.lua;'..package.path
local P,E,S=require('profile'),require('engine'),require('session')
local function upgrade()
    local r=E.defaults()
    r.trio,r.registered=true,true
    local p=P.preferences()
    p.view,p.announce,p.tourDone,p.simple,p.outChannel='board',true,nil,false,'tell'
    local old={version=1,db={rules=r,players={mira={mains={'Mira','Kestrel','Thorne'},balance=160}},
        ledger={{id=3,item='Boots',owner='Mira',winner='Kestrel',cost=80,method='second'}},
        nextId=6,lots={{id=5,status='live',bids={mira={hold=75}}}}},p=p,night=2,profiles={raid=r}}
    local migrated=S.new('Rell',0,old)
    local saved=migrated:save()
    assert(saved.version==2 and saved.db.nextId==6 and saved.night==2)
    assert(saved.db.ledger[1].cost==80 and not saved.db.ledger[1].owner)
    assert(saved.db.ledger[1].currency=='DKP' and saved.db.ledger[1].night==1)
    assert(migrated:postResults('raid',3) and migrated:drain():find('80 DKP',1,true))
    assert(not next(saved.db.players) and not next(saved.db.lots))
    assert(not saved.profiles.raid.trio and not saved.db.rules.registered)
    assert(saved.p.view=='board' and not saved.p.announce)
    assert(saved.p.tourDone and not saved.p.simple and saved.p.outChannel=='tell')
    assert(saved.db.rules.method=='second' and saved.profiles.raid.quiet==15)
    assert(old.db.players.mira.balance==160 and old.db.lots[1].bids.mira.hold==75)
    assert(not P.decode('BW1;channels=tell;warnings=30,10,5'))
end

local function existingProfile()
    local s=S.new('Rell',0)
    s.p.tourDone,s.p.simple,s.p.outChannel=nil,false,'guild'
    assert(s:rules(E.defaults()))
    assert(s:enqueue('Ring'))
    local saved=P.clone(s:save())
    local upgraded=S.new('Rell',10,saved)
    assert(upgraded.p.tourDone and not upgraded.p.simple and upgraded.p.outChannel=='guild')
    assert(upgraded.db.rules.method=='second' and upgraded.draft.quiet==15)
    assert(upgraded:rules(E.simpleRules()))
    assert(upgraded:dequeue(1,true))
    local rule=upgraded.db.lots[1].rules
    assert(rule.method=='second' and rule.channels.tell and rule.quiet==15)
end

local function policies()
    -- BW2 is still used by previously issued officer invites. Preserve
    -- both the omitted fields and the fingerprint of a sealed policy.
    local old='BW2;channels=tell;warnings=30,10,5'
    local sealed=assert(P.decode(old))
    assert(sealed.method=='second' and sealed.quiet==15 and sealed.channels.tell)
    assert(P.encode(sealed)==old and require('chat').digest(P.encode(sealed))=='48e42d3f')
    local legacy=P.clone(sealed)
    legacy.bidWord,legacy.passWord=nil,nil
    assert(P.encode(legacy)==old and #P.diff(legacy,sealed)==0)
    local custom=P.clone(legacy)
    custom.bidWord,custom.passWord='!Loot2','Out'
    local encoded=P.encode(custom)
    assert(encoded=='BW2;bidWord=loot2;channels=tell;passWord=out;warnings=30,10,5')
    local decoded=assert(P.decode(encoded))
    assert(decoded.bidWord=='loot2' and decoded.passWord=='out' and #P.diff(custom,decoded)==0)
    local words=table.concat(P.diff(legacy,decoded),' ')
    assert(words:find('bidWord  bid  ->  loot2',1,true))
    assert(words:find('passWord  pass  ->  out',1,true))
    assert(not P.decode((encoded:gsub('passWord=out','passWord=loot2'))))
    assert(not P.decode((encoded:gsub('passWord=out','passWord=o_ut'))))
    assert(not P.decode((encoded:gsub('passWord=out','passWord=Out'))))
    assert(not P.decode((encoded:gsub('bidWord=loot2','bidWord=1bid'))))
    local simple='BW2;channels=raid;method=open;quiet=0;warnings=30,10,5'
    assert(P.encode(E.simpleRules())==simple)
    local open=assert(P.decode(simple))
    assert(open.method=='open' and open.quiet==0 and open.channels.raid)
    local changes=table.concat(P.diff(open,sealed),' ')
    assert(changes:find('method  open  ->  second',1,true))
    assert(changes:find('quiet  0  ->  15',1,true))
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
    assert(s:rules({alt='disabled',canPass=false,bidWord='offer',passWord='out'}))
    assert(s:open('Crown'))
    line=s:drain():match('^/rsay (.+)$')
    assert(not line:find('Alt') and line:find('!out disabled',1,true))
    t:line("Rell tells the raid,  '"..line.."'")
    local restricted=t.invitations[2]
    assert(restricted.id==3 and restricted.alt=='disabled' and restricted.canPass==false)
    assert(not t:submit(3,40,'Alt',nil,'tell','Rell','',restricted) and not t:drain())
    assert(t:submit(3,40,'MT',nil,'tell','Rell','',restricted))
    assert(t:drain()=='/tell Rell !offer 3 40 MT')
    assert(not t:withdraw(3) and not t:drain())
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
existingProfile()
policies()
announcements()
print('profile: all 19 policy round trips, profile migration and bidder invitations passed')
