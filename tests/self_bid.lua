package.path='addon/?.lua;'..package.path
local C,E,S,Calls=require('chat'),require('engine'),require('session'),require('calls')

-- The same bid can originate in the Bid page or the player's chat box.
-- Only process the observed echo, with the actual character as sender.
for _,route in ipairs({
    {'raid','You tell your raid','/rsay'},
    {'group','You tell your party','/gsay'},
    {'guild','You say to your guild','/guildsay'},
    {'say','You say','/say'},
    {'auction','You auction','/auction'},
    {'raidbids','You tell RaidBids:2','/2'},
    {'tell','You told rELL','/tell Rell'},
}) do
    local channel,prefix,cmd=table.unpack(route)
    local s,r=S.new('Rell',0),E.simpleRules()
    s.p.slots.raidbids=2
    r.channels,r.quiet,r.ma={[channel]=true},15,'free'
    local l=assert(s:open('Crown',9,r))
    local function echo(body)
        return s:line(prefix..", '"..body.."'")
    end
    s:tick(55)
    assert(s:submit(9,35,'MA','Vale',channel,'Rell'))
    assert(s:drain()==cmd..' !bid 9 35 MA for Vale')
    assert(not next(l.bids) and l.deadline==60)
    local row=assert(echo('!bid 9 35 MA for Vale'))
    assert(row.sender=='Rell' and row.tag=='MA' and row.char=='Vale' and not row.verified)
    assert(row.channel==channel and l.deadline==70)
    s:tick(56)
    local audit=#s.audit
    assert(not echo('!bid 9 35 MA for Vale'))
    assert(#s.audit==audit and #l.log==1 and l.deadline==70)
    assert(echo('!bid ma #9 40 for Vale'))
    assert(l.bids.rell.amount==40 and #l.log==2 and l.deadline==71)
    assert(s:withdraw(9) and s:drain()==cmd..' !pass 9' and l.bids.rell)
    assert(echo('!pass 9') and not echo('!pass 9'))
    assert(not l.bids.rell and l.passed.rell and #l.log==3)
end

-- For claims the server can show a second copy with the sender's name.
do
    local s,r=S.new('Rell',0),E.simpleRules()
    r.method,r.channels='fixed',{tell=true}
    local l=assert(s:open('Ring',1,r))
    assert(s:line("You told Rell, '!bid 1 1 Main'"))
    local audit=#s.audit
    assert(not s:line("Rell tells you, '!bid 1 1 Main'"))
    assert(#s.audit==audit and #l.log==1 and l.bids.rell.amount==20)
end

-- Validation and officer workflows stay separate from ordinary chat echoes.
do
    local s,r=S.new('Rell',0),E.simpleRules()
    s.p.slots,s.p.officerChannel={bids=3,officers=1},'officers'
    r.channels={bids=true}
    r.routes={bids={min=40,step=10,place='range',distance=25}}
    r.bidWord,r.passWord='Offer','Out'
    local l=assert(s:open('Ring',3,r))
    for _,line in ipairs({
        "You tell your raid, '!offer 3 40'", "You tell Bids:2, '!offer 3 40'",
        "You tell Bids:3, '!bid 3 40'", "You tell Bids:3, '!offer 3 40 Main MA'",
        "You tell Bids:3, '!offer 3 40\18'", "You tell Officers:1, '!offer 3 40'",
        "You tell Bids:3, '!offer 3 40'\nYou say, 'Hi'", "You tells Bids:3, '!offer 3 40'",
        "You tell Bids:3, '!offer 4 40'", "You tell Bids:3, '!offer 3 40 for You'",
    }) do
        assert(not s:line(line),line)
    end
    assert(not next(l.bids) and #l.log==0 and #s.audit==1)
    local function echo(body,distance)
        return s:line("You tell Bids:3, '"..body.."'",function(who)
            assert(who=='Rell')
            return true,true,distance or 10
        end)
    end
    assert(not echo('!offer 3 40',26))
    assert(not echo('!offer 3 30') and not echo('!offer 3 40 MA'))
    assert(echo('!offer 3 40') and not echo('!offer 3 45'))
    assert(l.bids.rell.amount==40)
    assert(echo('out 3'))
    s:tick(61)
    assert(not echo('!offer 3 50') and not l.bids.rell)
end

do
    local lead,peer=S.new('Rell',0),S.new('Nara',0)
    local r=E.defaults()
    r.dual,r.lead,r.second=true,'Rell','Nara'
    for _,s in ipairs({lead,peer}) do
        assert(s:channel('Officers',1,true))
        assert(s:open('Ring',4,r))
    end
    assert(lead:submit(4,65,'Main',nil,'tell','Rell','Nara'))
    assert(lead:drain()=='/tell Rell !bid 4 65 Main')
    assert(lead:drain()=='/tell Nara !bid 4 65 Main')
    assert(not lead:line("You told Nara, '!bid 4 65 Main'") and not next(lead.db.lots[4].bids))
    assert(lead:line("You told Rell, '!bid 4 65 Main'"))
    assert(not lead:line("Rell tells you, '!bid 4 65 Main'"))
    assert(not lead:line("You told Nara, '!pass 4'"))
    assert(peer:line("Rell tells you, '!bid 4 65 Main'"))
    assert(#lead.db.lots[4].log==1 and E.record(lead.db,4)==E.record(peer.db,4))
    local opening=Calls.opening(lead.db.lots[4],'Rell')
    peer:line("Rell tells the raid, '"..opening:gsub('Ring$','Other item').."'")
    assert(not peer:submit(4,75,'Main',nil,'tell','Rell','Nara',peer.invitations[1]) and not peer:drain())
    peer:line("Rell tells the raid, '"..opening.."'")
    assert(peer:submit(4,75,'Main',nil,'tell','Rell','Nara',peer.invitations[1]))
    assert(peer:drain()=='/tell Rell !bid 4 75 Main' and peer:drain()=='/tell Nara !bid 4 75 Main')
    assert(peer:withdraw(4))
    assert(peer:act('close',4) and not peer:drain())
end

-- The selected invitation carries its own MA policy. A manually entered
-- bid for another officer is not constrained by the bidder's local defaults.
do
    assert(C.command('!bid 9 50 mA').tag=='MA' and C.commandLot('!bid MA 9 50')==9)
    assert(C.command('!bid 9 MA 50').tag=='MA' and not C.command('!bid 9 50 Main Alt'))
    local s=S.new('Rell',0)
    local l=assert(s:open('Local ring',9))
    assert(not s:submit(9,50,'MA',nil,'raid') and s.message:find('Main Alt'))
    assert(not s:drain())
    assert(s:submit(10,50,'ma',nil,'raid') and s:drain()=='/rsay !bid 10 50 MA')
    assert(E.maEnabled(s:bidRules(10)) and s:submit(10,55,'MA',nil,'raid'))
    assert(s:drain()=='/rsay !bid 10 55 MA')
    local call=Calls.opening(l,'Rell')
    s:line("You tell your raid, '"..call.."'")
    s:line("Rell tells the raid, '"..call.."'")
    assert(#s.invitations==0)
    s:line("Other tells the raid, '"..call.."'")
    local inv=assert(s.invitations[1])
    assert(not s:submit(9,50,'Main',nil,'raid',nil,nil,inv) and s.message:find('Another auction'))
    assert(not s:drain() and not next(l.bids))
    assert(s:act('close',9))
    assert(not s:submit(9,50,'MA',nil,'raid',nil,nil,inv))
    local r=E.simpleRules()
    r.ma='free'
    local remote=S.new('Other',0)
    local other=assert(remote:open('Pendant',11,r))
    s:line("Other tells the raid, '"..Calls.opening(other,'Other').."'")
    inv=assert(s.invitations[2])
    assert(s:submit(11,50,'MA',nil,'raid',nil,nil,inv) and s.outgoing[11].ma=='free')
    assert(s:open('Local boots',11))
    assert(not s:drain() and s.message:find('Another auction'))
    assert(not s:withdraw(11) and not s:drain())
end
print('self bids: seven echoes, validation, MA, passes, private recipients and overlapping invitations passed')
