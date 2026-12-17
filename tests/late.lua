package.path='addon/?.lua;'..package.path
local S,E,P=require('session'),require('engine'),require('profile')

local function roll(s,who,n)
    s:line('**A Magic Die is rolled by '..who..'.')
    s:line('**It could have been any number from 0 to 100, but this time it turned up a '..n..'.')
end

-- Old and new profiles start off. No expired result can enter Intake on
-- the frame between the deadline and the next timer tick.
do
    local s,r=S.new('Rell',0),E.simpleRules()
    assert(s.p.recordLate==false)
    local save=P.clone(s:save())
    save.p.recordLate=nil
    assert(S.new('Rell',0,save).p.recordLate==false)
    save.version=1
    assert(S.new('Rell',0,save).p.recordLate==false)
    local a=assert(s:open('Brooch'))
    r.method='roll'
    local b=assert(s:open('Gloves',2,r))
    s.now=60
    roll(s,'Nara',88)
    assert(not s:line("Nara tells the raid, '!bid 1 50'"))
    s:tick(61)
    assert(not a.late and not b.late and #s.incoming==0)
end

do
    local s,r=S.new('Rell',0),E.simpleRules()
    s.p.recordLate,s.p.slots=true,{offers=3}
    r.channels,r.bidWord,r.quiet={offers=true},'offer',15
    local l=assert(s:open('Mantle',1,r))
    local function bid(word)
        assert(not s:line("Mira tells Offers:3, '"..word.."'"))
    end
    assert(s:line("Mira tells Offers:3, '!offer 1 35'"))
    s:tick(55)
    assert(s:line("Nara tells Offers:3, '!offer 1 45'") and l.deadline==70)
    s.now=70
    bid('!offer 1 65 MT for Kestrel')
    assert(l.status=='review' and l.late[1].delay==0 and l.late[1].char=='Kestrel')
    bid('!offer 1 65 MT for Kestrel')
    bid('!offer 1 45')
    bid('!offer 1 90 MA')
    bid('!bid 1 80')
    bid('!pass 1')
    s:line("Nara tells Offers:2, '!offer 1 95'")
    s:line("Nara tells the raid, '!offer 1 95'")
    assert(#l.late==1 and l.late[1].action=='Late bid' and l.bids.mira.amount==35)
    assert(#l.log==2 and E.pending(s.db,1)==0 and E.price(s.db,1)==45 and not s:drain())
    s:tick(99.9)
    s:line("You tell Offers:3, '!offer 1 80'")
    s:line("Rell tells Offers:3, '!offer 1 80'")
    assert(#l.late==2 and l.late[2].sender=='Rell' and math.abs(l.late[2].delay-29.9)<0.001)
    s:tick(100)
    bid('!offer 1 100')
    assert(#l.late==2 and s:act('award',1).winner=='Nara')
end

-- A local observation neither changes sealed second price nor invalidates
-- the comparison code or approvals. Never expose the offer in activity.
do
    local s,r=S.new('Rell',0),E.defaults()
    s.p.recordLate=true
    r.dual,r.lead,r.second=true,'Rell','Nara'
    assert(s:channel('Council',1,true))
    local l=assert(s:open('Ring',1,r))
    assert(s:line("Mira tells you, '!bid 1 45'"))
    assert(s:act('close',1))
    local record=E.record(s.db,1)
    assert(E.approve(s.db,1,'Rell',record) and E.approve(s.db,1,'Nara',record))
    s:tick(2)
    s:line("Lyra tells you, '!bid 1 999'")
    assert(l.late[1].amount==999 and l.late[1].delay==2 and E.record(s.db,1)==record)
    assert(not s.audit[#s.audit].text:find('999') and not s:drain())
    local loaded=S.new('Rell',0,P.clone(s:save()))
    assert(s:act('award',1).cost==20)
    s:line("Tavi tells you, '!bid 1 100'")
    assert(#l.late==1)
    local restored=loaded.db.lots[1]
    assert(loaded.p.recordLate)
    loaded:line("Tavi tells you, '!bid 1 100'")
    assert(#restored.late==1 and loaded:act('reopen',1))
    assert(loaded:line("Lyra tells you, '!bid 1 999'") and loaded:act('close',1))
    loaded:line("Tavi tells you, '!bid 1 100'")
    assert(#restored.late==2 and restored.late[2].round==2)
    assert(loaded:act('cancel',1))
    loaded:line("Kestrel tells you, '!bid 1 90'")
    assert(#restored.late==2)
end

-- No roll carries a lot number. Preserve the live Intake path and skip
-- ambiguous closed ranges, including a DKP lot in its free-roll round.
do
    local s,r=S.new('Rell',0),E.simpleRules()
    s.p.recordLate,r.method=true,'dkproll'
    local a=assert(s:open('Band',1,r))
    assert(s:act('close',1) and s:act('rolloff',1))
    s.now=61
    roll(s,'Mira',0)
    roll(s,'Mira',95)
    roll(s,'Orla',101)
    assert(#s.incoming==0 and #a.late==1 and a.late[1].amount==0 and a.late[1].action=='Late roll')
    assert(not E.winner(s.db,1) and not s:act('award',1))
    r.method='weighted'
    local b=assert(s:open('Boots',2,r))
    roll(s,'Nara',80)
    assert(#s.incoming==1 and s.roll.id==2 and #a.late==1)
    assert(s:act('close',2))
    roll(s,'Lyra',75)
    assert(not b.late and #a.late==1 and #s.incoming==1)
    assert(s:act('cancel',1))
    roll(s,'Lyra',75)
    assert(b.late[1].amount==75 and not next(b.bids))
end

-- Local recording is independent of the existing timer switches. Closing
-- on a chat event ahead of the next tick should still send one close.
do
    local s,r=S.new('Rell',0),E.simpleRules()
    r.warnings={20,10}
    s.p.announce,s.p.recordLate=true,true
    local l=assert(s:open('Crown',13,r))
    assert(s:drain())
    for _,n in ipairs({20,10}) do
        s:tick(60-n)
        assert(s:drain()=='/rsay Lot #13 [Crown] closes in '..n..'s')
    end
    s.now=60
    s:line("Mira tells the raid, '!bid 13 60'")
    s:tick(60)
    assert(s:drain()=='/rsay Lot #13 [Crown] bidding closed' and not s:drain())
    s.p.recordLate=false
    s:line("Tavi tells the raid, '!bid 13 65'")
    local restored=S.new('Rell',0,P.clone(s:save()))
    assert(#l.late==1 and restored.p.announce and not restored.p.recordLate)
    assert(table.concat(restored.db.lots[13].rules.warnings,',')=='20,10')
end

-- Reusing a remote invitation cannot produce a false late self-bid. A
-- flood of distinct offers cannot push ordinary bids out of History.
do
    local s=S.new('Rell',0)
    s.p.recordLate=true
    local l=assert(s:open('Gem'))
    assert(s:line("Tavi tells the raid, '!bid 1 35'") and s:act('close',1))
    s:line("Lyra tells the raid, 'Bidwatch #1 | open | 60s | raid | !bid 1 50 Main (or MT / Alt) | Helm'")
    assert(s:submit(1,50,'Main',nil,'raid',nil,nil,assert(s.invitations[1])))
    assert(s:submit(1,60,'Main',nil,'raid',nil,nil,s.invitations[1]))
    for _=1,2 do
        local text=assert(s:drain()):match('^/rsay (.*)')
        s:line("You tell your raid, '"..text.."'")
        s:line("Rell tells the raid, '"..text.."'")
    end
    assert(s:withdraw(1))
    s:line("You tell your raid, '!bid 1 60 Main'")
    assert(not l.late)
    for n=100,200 do s:line("Mira tells the raid, '!bid 1 "..n.."'") end
    assert(#l.late==100 and l.late[1].amount==101 and #l.log==1 and l.log[1].sender=='Tavi')
end

print('late: timers, manual close, eligibility, private review, reload, duplicate echoes and ambiguous rolls passed')
