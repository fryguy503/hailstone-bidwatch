package.path='addon/?.lua;'..package.path
local S,E,Calls,C=require('session'),require('engine'),require('calls'),require('chat')

-- Verify the actual chat command including route, item and time.
local s=S.new('Rell',0)
assert(s:open('Frostweave Crown',9))
local r=E.simpleRules()
r.channels,r.output,r.quiet={guild=true},'guild',15
assert(s:open('Band of Echoes',10,r))
s.p.announce=true
s:tick(30)
local calls={[s:drain()]=true,[s:drain()]=true}
assert(calls['/rsay Lot #9 [Frostweave Crown] closes in 30s'])
assert(calls['/guildsay Lot #10 [Band of Echoes] closes in 30s'])
assert(s:act('extend',9,88))
s:tick(30)
assert(s:drain()=='/rsay Lot #9 [Frostweave Crown] extended, 118s left')
s:tick(58)
assert(s:line("You say to your guild, '!bid 10 45'"))
s:tick(58)
assert(s:drain()=='/guildsay Lot #10 [Band of Echoes] extended, 15s left')
assert(not s:drain())
s:tick(73)
assert(s:drain()=='/guildsay Lot #10 [Band of Echoes] bidding closed')
s:tick(148)
assert(s:drain()=='/rsay Lot #9 [Frostweave Crown] bidding closed')

local function closeCall(name,roll)
    local session,rule=S.new('Rell',0),E.simpleRules()
    if roll then rule.method='dkproll' end
    assert(session:open(name,4,rule))
    session.p.announce=true
    assert(session:act('close',4))
    if roll then assert(session:act('rolloff',4)) end
    session:tick(0)
    local command=assert(session:drain())
    assert(not session:drain())
    return command
end
assert(closeCall('Moonstone',true)=='/rsay Lot #4 [Moonstone] free roll open, /random 0 100 for 60s')
assert(closeCall('Ring of %t')=='/rsay Lot #4 bidding closed')
local long=closeCall(('é'):rep(256))
assert(#long<=512+#'/rsay ' and utf8.len(long) and long:find('...] bidding closed',1,true))

for _,ma in ipairs({'free','disabled'}) do
    for _,alt in ipairs({'free','disabled'}) do
        local a,rule=S.new('Rell',0),E.simpleRules()
        rule.ma,rule.alt,rule.bidWord,rule.passWord=ma,alt,'offer','out'
        local l=assert(a:open('Moonstone',7,rule))
        local text=Calls.opening(l,'Rell')
        local v=assert(Calls.invitation({sender='Rell',text=text},nil,0,{},''))
        assert(v.item=='Moonstone' and v.ma==ma and (v.alt=='disabled')==(alt=='disabled'))
        assert(C.compose(7,nil,nil,nil,v)=='!out 7')
        assert((C.compose(7,50,'MA',nil,v)=='!offer 7 50 MA')==(ma=='free'))
    end
end
print('notices: simultaneous lots, countdowns, extensions, close, roll-off, safe item names and invitations passed')
