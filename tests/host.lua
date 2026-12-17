-- Drive init.lua through the documented MQ / ImGui entry points without a game.
package.path='addon/?.lua;'..package.path
local P,E=require('profile'),require('engine')
local now,who,click,choice,width,draw,receive,bind=0,'Rell',nil,nil,880
local output,chat,files,fields={}, {}, {}, {}
local controls={}
local mq={configDir='sandbox',imgui={}}
local function noop() end
function mq.bind(name,f) assert(name=='/bidwatch');bind=f end
mq.unbind=noop
function mq.imgui.init(name,f) assert(name=='Bidwatch'); draw=f end
mq.imgui.destroy=noop
function mq.event(name,pattern,f,config)
    assert(name=='BidwatchIncoming' and pattern=='#*#' and config.keepLinks)
    receive=f
end
mq.doevents,mq.unevent=noop,noop
mq.cmd=function(line) chat[#chat+1]=line end
mq.gettime=function() return now end
mq.StripTextLinks=function(s) return s end
mq.pickle=function(path,t) files[path]=P.clone(t) end
mq.delay=coroutine.yield
local hs={RAID_PRESENT=16}
function hs.player() return {name=who} end
function hs.server() return {world='Test'} end
function hs.raid() return {active=true,count=1,name={'Mira'},flags={16},distance={32}} end
local img={}
ImGuiCond={Always=1,FirstUseEver=4}
ImGuiInputTextFlags={ReadOnly=1}
local depth=0
ImGuiStyleVar=setmetatable({},{__index=function(_,key) return key end})
ImGuiCol=ImGuiStyleVar
ImGuiWindowFlags={NoTitleBar=1,NoResize=2,NoScrollbar=8,NoScrollWithMouse=16,AlwaysAutoResize=64}
function img.GetIO() return {width=1440,height=900} end
function img.GetCursorScreenPos() return 20,15 end
function img.GetCursorPosX() return 20 end
function img.CalcTextSize(label) return #label*7,15 end
function img.DrawText(_,_,_,_,_,_,label) output[#output+1]=label end
for _,k in ipairs({'SetNextWindowPos','SetCursorPosX','DrawLine','DrawRect','DrawRectFilled','Dummy',
    'DrawCircleFilled','IsItemHovered','SetTooltip','SetCursorScreenPos'}) do img[k]=noop end
img.PushID=function() depth=depth+1 end
img.PopID=function() depth=depth-1;assert(depth>=0) end
for _,k in ipairs({'StyleVar','StyleColor','Font'}) do
    img['Push'..k]=img.PushID
    img['Pop'..k]=function(n) for _=1,n or 1 do img.PopID() end end
end
img.PushChatFont=img.PushFont
img.BeginGroup,img.EndGroup=img.PushID,img.PopID
img.PushTextWrapPos,img.PopTextWrapPos=img.PushID,img.PopID
img.Begin=function() return true,true end
img.BeginChild=function() depth=depth+1;return true end
img.EndChild=img.PopID
img.GetContentRegionAvail=function() return width,565 end
for _,k in ipairs({'SameLine','End','SetNextWindowSize','SetNextWindowSizeConstraints','Separator',
        'SetNextItemWidth','EndCombo'}) do img[k]=noop end
local function text(fmt,...) output[#output+1]=string.format(fmt,...) end
img.TextWrapped,img.TextDisabled=text,text
function img.TextColored(_,_,_,_,...) text(...) end
function img.Button(k)
    if click==k then click=nil;return true end
    return false
end
function img.Checkbox(k,v)
    controls[k]=true
    if img.Button(k) then return not v,true end
    return v,false
end
function img.InputText(k,v)
    k=k:gsub('^##','')
    if fields[k] then local r=fields[k];fields[k]=nil;return r,true end
    return v,false
end
function img.InputTextWithHint(k,_,v) return img.InputText(k,v) end
function img.InputTextMultiline(_,s) text('%s',s); return s,false end
function img.SetClipboardText() error('No clipboard capability') end
function img.BeginCombo(k) return choice and (k==choice[1] or k=='##'..choice[1]) end
function img.Selectable(k,selected)
    if choice and k==choice[2] then choice=nil;return true,true end
    return selected,false
end
function img.CollapsingHeader() return true end
package.loaded.mq=mq
package.loaded.hailstone=hs
package.loaded.ImGui=img
package.loaded.lfs={attributes=function(path) return files[path] and {mode='file'} end}
local load=loadfile
function loadfile(path)
    if files[path] then return function() return P.clone(files[path]) end end
    return load(path)
end

local script
local function frame(step)
    now=now+step
    local ok,err=coroutine.resume(script)
    assert(ok,tostring(err))
end
local function start()
    script=coroutine.create(assert(load('addon/init.lua')))
    frame(0)
    assert(bind and draw and receive)
end
local function press(k,config)
    controls={}
    click,choice,output=k,config,{}
    draw()
    assert(not click,'No button '..tostring(click))
    assert(not choice,'No combo option '..tostring(config and config[2]))
    assert(depth==0)
    return table.concat(output,'\n')
end
local function has(str,word) assert(str:find(word,1,true),word..' absent in '..str) end
start()
local filename='sandbox/rell-'..require('chat').digest('test')
has(press(),'Your first auction')
press('Open practice bidding')
has(press(),'!bid 1 50 MT')
press('Back')
has(press(),'Unrolled')
press('Open practice bidding')
press('Close & review')
has(press(),'Main Trio')
press('Exclude Kestrel')
has(press(),'Mira   /   35 DKP')
press('Award practice item')
has(press(),'Practice complete')
press('Practice again')
press('Open practice bidding')
press('Close & review')
press('Verify Kestrel')
press('Award practice item')
has(press(),'Kestrel   /   50 DKP')
press('Finish')
has(press(),'Ready for the next drop')
frame(1100)
local first=files[filename..'-v2.lua']
assert(first.p.tourDone and first.p.simple and first.db.nextId==1 and not next(first.db.lots)
    and #first.db.ledger==0 and #first.audit==0 and #chat==0 and #first.inbox==0)
press(nil,{'##more','Practice tour'})
press('Skip tour')
bind('tour')
has(press(),'Your first auction')
-- A direct command leaves practice and follows the requested action.
bind('new','Crown','of','Starlight')
has(press(),'Simple bidding')
press('Advanced options')
press(nil,{'Lot method','Sealed - second price'})
press('Open bidding')
receive("Mira tells you, '!bid 1 125 Main'")
receive("Lyra tells you, '!bid 1 85 Main'")
local screen=press()
has(screen,'Crown of Starlight')
has(screen,'Mira')
assert(not screen:find('125'))
press(nil,{'##layout','Multi-lot board'})
has(press(),'Mira')
bind('mini')
width=391
has(press(),'received')
width=880
bind('desk')
press('Pin')
press('Close & review')
has(press(),'90 DKP')
press('Award')
press('Confirm Award')
has(press(),'Crown of Starlight')
press('Copy report')
has(press(),'Clipboard access restricted')
press('Export for Discord helper')
assert(files[filename..'-report.lua'].report:match('^%x+$'))
bind('intake')
press()
bind('review')
has(press(),'No lots are waiting')
bind('rules')
for _,v in ipairs({'Bid channels','Timers','Eligibility','Passing','Rule presets','Bids & raises'}) do
    press('##nav-'..v)
end
for _,label in ipairs({'Sealed - first price','Proxy maximum','Open DKP','Percentage DKP',
    'Need / greed','DKP then roll','Hard reserve','Sealed - second price'}) do
    press(nil,{'Method',label})
end
press('Save rules')
bind('officers')
fields={['Channel name']='LootCouncil',['Local slot (1-10)']='2'}
press('Save mapping')
bind('settings')
press('##nav-Display')
press('Show senders for other recipients')
bind('new','Rune')
press('Open bidding')
receive("Mira tells you, '!bid 2 65 Alt for Tavi'")
has(press(),'Tavi')
bind('intake')
fields={Sender='Mira'}
press()
press('Record pass')
press('Confirm Record pass')
bind('live')
has(press(),'No eligible bids')
bind('bid','2')
press(nil,{'Bid channel','tell'})
fields={['Lead officer']='Rell',['Second officer (optional)']='Nara',['For character (blank = self)']='Tavi',
    ['Your offer']='60'}
press(nil,{'Designation in message','Alt'})
press('Bid to both')
frame(1000)
frame(1000)
assert(chat[1]=='/tell Rell !bid 2 60 Alt for Tavi' and chat[2]=='/tell Nara !bid 2 60 Alt for Tavi')
bind('board')
frame(1500)
local saved=files[filename..'-v2.lua']
assert(saved.p.view=='board' and saved.p.showSender and not saved.db.lots[2].bids.mira)
who='Other';frame(1100)
assert(coroutine.status(script)=='dead')
who='Rell';now=0;start()
has(press(),'Restored to review')
assert(files[filename..'-v2.lua'].db.lots[2].status=='review')
press(nil,{'##more','Review'})
press('Review lot #2')
press('Reopen')
receive("Mira tells you, '!bid 2 70 MT for Kestrel'")
frame(61000)
has(press(),'Kestrel')
has(press(),'1 pending')
bind('review')
press('Verify Mira')
press('Review lot #2')
press('Award');press('Confirm Award')
press('Whole tally')
has(press(),'2 awards')
assert(#chat==2)
local raw='\x1200002A'..('0'):rep(50)..'Ring of Ice\x12'
function mq.ExtractLinks(body)
    assert(body==raw)
    return {{type=0,link=raw,text='Ring of Ice'}}
end
function mq.ParseItemLink(link) assert(link==raw);return {itemID=42,itemName='Ring of Ice'} end
receive("Nara tells LootCouncil:2, '"..raw.."'")
bind('unrolled')
has(press(),'Ring of Ice')
press('Release')
press(nil,{'##drops','released'})
press('Restore')
press(nil,{'##drops','unrolled'})
press('Bid setup')
press(nil,{'Lot method','Open DKP'})
press(nil,{'Announce in','guild'})
press('Open bidding')
has(press(),'Bids   raid   /   Calls   guild')
receive("Mira tells the raid,  '!bid 3 40 Alt'")
bind('new','Amulet')
press('Open bidding')
receive("Mira tells you, '!bid 4 200 MT for Kestrel'")
frame(1500)
local db=files[filename..'-v2.lua'].db
assert(db.lots[3].itemId==42 and db.lots[3].bids.mira.tag=='Alt')
assert(db.lots[4].rules.output=='raid' and db.lots[4].bids.mira.amount==200)
press(nil,{'Filter by channel','raid'})
has(press(),'Ring of Ice')
press('Close & review')
press('Exclude Mira');press('Confirm Exclude Mira')
has(press(),'No eligible bids')
assert(#chat==2)
-- Existing saved rules survive. Deliberately load the open preset and exercise
-- simple setup, the bid shortcut and the walkthrough during an active auction.
bind('rules')
press('Load simple defaults')
press('Save rules')
press('Done')
press('New lot')
fields={['Item name']='Moonstone',['Minimum (DKP)']='25',['Minimum raise (DKP)']='10',['Time (seconds)']='40'}
press(nil,{'Bid channel','group'})
press('Advanced options')
press('Simple bidding')
press('Open bidding')
has(press(),'!bid 5 25')
receive("Mira tells the raid, '!bid 5 65'")
has(press(),'!bid 5 25')
receive("Mira tells the group, '!bid 5 35'")
has(press(),'!bid 5 45')
press('Bid')
has(press(),'/gsay !bid 5 45')
bind('live')
bind('tour')
press('Open practice bidding')
receive("Lyra tells the group, '!bid 5 50'")
press('Skip tour')
has(press(),'!bid 5 60')
frame(1200)
local profile=files[filename..'-v2.lua']
local lot=profile.db.lots[5]
assert(lot.rules.output=='group' and lot.rules.channels.group and not lot.rules.channels.raid)
assert(lot.rules.min==25 and lot.rules.step==10 and lot.rules.duration==40 and lot.rules.quiet==0)
assert(profile.db.rules.channels.raid and profile.db.rules.min==20 and #profile.db.ledger==2 and #chat==2)
bind('new','Mask')
press('Advanced options')
press(nil,{'Lot method','Sealed - second price'})
press('Reset to simple rules')
has(press(),'Simple bidding')
press('Open bidding')
frame(1200)
assert(files[filename..'-v2.lua'].db.lots[6].rules.method=='open')
width=341
bind('settings')
press(nil,{'##section','Character'})
press('Practice tour')
has(press(),'Pick an item')
press('Skip tour')
bind('live')
press(nil,{'##page','New lot'})
has(press(),'Simple bidding')
who='Shale';frame(1100);start()
press('Skip tour')
frame(1100)
who='Other';frame(1100)
who='Shale';now=0;start()
has(press(),'Ready for the next drop')
bind('new','Opal'); press('Open bidding')
bind('tour'); press('Open practice bidding')
bind('hide')
receive("Mira tells the raid, '!bid 1 60'")
frame(61000)
assert(press()=='')
bind()
has(press(),'1 in review')
press('Return to live')
has(press(),'60 DKP')
bind('officers')
press(nil,{'##section','Officer sync'})
press()
assert(not controls['Two-officer review'])
press('Choose officer channel')
has(press(),'UNROLLED ITEMS')
bind('rules')
press(nil,{'Method','Sealed - first price'})
press('Two-officer review')
press(nil,{'Method','Open roll'})
press()
assert(not controls['Two-officer review'])
press(nil,{'Method','Sealed - first price'})
press('Two-officer review')
press('Set up officers')
fields={Lead='Shale',['Second officer']='Nara'}
has(press(),'Pair method   /   Sealed - first price')
press('Save rules')
bind('new','Blanket')
press('Two-officer review')
has(press(),'Private tells')
press(nil,{'Lot method','Fixed cost'})
press()
assert(not controls['Two-officer review'])
frame(1100)
local pair=files['sandbox/shale-'..require('chat').digest('test')..'-v2.lua'].db.rules
assert(pair.dual and pair.method=='first' and pair.channels.tell and #chat==2)
-- Drive the actual panel through live channel discovery, suggestion selection,
-- custom triggers, display of clickable loot and a confirmed public result.
who='Thane'; frame(1100)
local bridge,localLine
function hs.ui_function(k,f) assert(k=='joined_channels');bridge=f end
function hs.chat(line) localLine=line end
local images,iconClick=0,false
function mq.CreateTexture(file)
    assert(file=='uifiles/default/dragitem1.dds')
    return {size={x=256,y=256},GetTextureID=function() return 'game' end}
end
function img.DrawImage(tex,_,_,_,_,u,v)
    assert(tex=='game' and u==0 and v==80/256)
    images=images+1
end
function img.IsItemHovered() return iconClick end
function img.IsMouseHoveringRect() return iconClick end
function img.IsItemClicked(button)
    assert(button==0)
    iconClick=false
    return true
end
start()
press('Skip tour')
assert(bridge({[4]='OfficerTalk',[6]='RaidLoot',[9]='Winners'}))
bind('officers')
has(press(),'Joined channels update automatically')
press('Use for officers')
has(press(),'officertalk   (officers)')
receive("Nara tells OfficerTalk:4, '"..raw.."'")
bind('unrolled')
assert(bridge({[4]='OfficerTalk',[6]='RaidLoot',[9]='Winners'},true))
iconClick=true
press()
assert(not iconClick and images==0 and not localLine)
local slots={[4]='OfficerTalk',[6]='RaidLoot',[9]='Winners'}
assert(bridge(slots,true)==raw:sub(2,-2))
assert(bridge(slots,true,{{id=42,name='Ring of Ice',icon=502}})==true)
press()
frame(110)
press()
assert(images==1 and bridge(slots,false)==true)
bind('rules')
press(nil,{'##section','Trigger words'})
fields={['Bid word']='!Offer',['Pass word']='Drop'}
press()
has(press(),'!offer 1 50 MT')
has(press(),'!drop 1')
press('Save rules')
bind('new')
fields={['Item name']='ring'}
press()
frame(210)
has(press(),'Unrolled   /   #42')
press('Use Ring of Ice')
images=0
press('Show link')
assert(images>0)
assert(localLine=='Bidwatch   '..raw and #chat==2)
press(nil,{'Bid channel','raidloot'})
press('Open bidding')
has(press(),'!offer 1 20   /   !drop 1')
receive("Mira tells RaidLoot:6, '!bid 1 70 MT'")
has(press(),'No eligible bids')
receive("Mira tells RaidLoot:6, '!offer 1 65 MT'")
local offer=press()
has(offer,'Mira')
has(offer,'MT')
has(offer,'65 DKP')
receive("Mira tells RaidLoot:6, '!drop 1'")
has(press(),'No eligible bids')
receive("Mira tells RaidLoot:6, 'OFFER 1 50 MT'")
press('Close & review')
press('Verify Mira');press('Award');press('Confirm Award')
images=0
press()
assert(images>0)
press(nil,{'Results channel','winners'})
press('Post 1 award to winners')
press('Confirm Post 1 award to winners')
assert(bridge({[4]='OfficerTalk',[6]='RaidLoot',[9]='General',[7]='Winners'}))
frame(1200)
assert(#chat==3 and chat[3]=='/7 Award #1 to Mira for 50 DKP | '..raw)
bind('new',raw)
press('Show link')
press('Queue')
press('Start')
has(press(),'Ring of Ice')
has(press(),'!offer 2 20')
bind('new',raw..raw)
has(press(),'Paste a single intact item link')
press('Open bidding')
has(press(),'Enter an item')
frame(1100)
local state=files['sandbox/thane-'..require('chat').digest('test')..'-v2.lua']
assert(state.db.ledger[1].link==raw and state.db.lots[2].link==raw and not state.db.lots[3])
assert(state.db.ledger[1].icon==502 and state.db.lots[2].icon==502 and state.inbox[1].icon==502)
assert(not next(state.p.slots) and state.p.officerChannel=='officertalk')
bind('bid')
receive("Rell tells RaidLoot:6, 'Bidwatch #12 | first | 60s | tell Rell and Nara | !dkp 12 20 Main (or MT / Alt) / !fold 12 | "..raw.."'")
press('Fill##invite1')
has(press(),'/tell Rell !dkp 12 20 Main')
press('Bid to both'); frame(900); frame(900)
assert(chat[4]=='/tell Rell !dkp 12 20 Main' and chat[5]=='/tell Nara !dkp 12 20 Main')
press('Withdraw #12');press('Confirm Withdraw #12'); frame(900);frame(900)
assert(chat[6]=='/tell Rell !fold 12' and chat[7]=='/tell Nara !fold 12')
bind('live')
press('Announce in raid');press('Confirm Announce in raid')
frame(1100)
local seconds=assert(chat[8]:match('^/rsay Bidwatch #2 | open | (%d+)s | raid | !offer 2 20'))
assert(tonumber(seconds)<60 and chat[8]:sub(-#raw)==raw)
assert(not files['sandbox/thane-'..require('chat').digest('test')..'-v2.lua'].p.announce)
bind('new','Sunfire Band');press('Queue')
bind('start','bogus');has(press(),'valid queue position')
bind('start')
has(press(),'Sunfire Band')
-- Full navigation, queue and bidder controls share the same auction state.
bind('settings')
press('Simple interface')
width=950
bind('board')
local board=press()
has(board,'Live auctions')
has(board,'Sunfire Band')
has(board,'Ring of Ice')
press('Raid mini')
local two=press()
has(two,'Officer queue')
has(two,'Incoming bids')
press('Use lot #3')
has(press(),'/rsay !offer 3 20 Main')
press('Auction desk')
press('##pick2')
has(press(),'Ring of Ice')
press('\u{f017}  Timers##page6')
has(press(),'Bids leave the deadline fixed.')
press('Done')
press('\u{f1d8}  Discord##page10')
has(press(),'Discord report')
press('New lot##head')
press('Simple bidding')
has(press(),'Simple bidding')
width=360
bind('mini')
has(press(),'Ring of Ice')
assert(#chat==8)
-- Settings use a dedicated window. Changing personal preferences should
-- neither apply edited auction defaults nor discard an unfinished lot.
width=950
local path='sandbox/thane-'..require('chat').digest('test')..'-v2.lua'
local function persisted()
    frame(1120)
    return files[path]
end
bind('new',raw)
fields={['Minimum / cost']='55'}
press()
press('Settings##head')
has(press(),'DEFAULT LAYOUT')
fields={findSetting='quiet'}
local filtered=press()
has(filtered,'Timers')
assert(not filtered:find('Rule presets',1,true))
press('##nav-Timers')
fields={['Hard stop (0 = none)']='90'}
press('Save rules')
assert(persisted().db.rules.hard==90)
fields={['Hard stop (0 = none)']='0'}
press('Save rules')
assert(persisted().db.rules.hard==0)
press('Rolling deadline')
fields={['Opening time (s)']='80',['Quiet period (s)']='12',['Hard stop (0 = none)']='100',
    ['Seconds left (comma separated)']='20.0,10,5',['Manual extension button (seconds)']='23'}
has(press(),'Unsaved rules')
press('##nav-Display')
press('##accent-Mint')
press('##nav-Layout')
press('##view-board')
press(nil,{'Board columns','4'})
press('##nav-Bids & alerts')
press('Confirm bids and revisions')
local edited=persisted()
assert(edited.p.theme=='Mint' and edited.p.view=='board' and edited.p.columns==4 and edited.p.confirmBids)
assert(edited.p.extension==23 and edited.db.rules.duration==60 and edited.db.rules.quiet==0)
press('Done')
has(press(),'Ring of Ice')
press('Timing')
fields={['Quiet period']='9',['Hard stop']='120'}
press()
press('Channels')
fields={['Bid word']='buy',['Pass word']='skip'}
press()
press('Queue')
has(press(),'Ring of Ice')
local queued=persisted().orders[1]
assert(queued.link==raw and queued.rules.min==55 and queued.rules.quiet==9 and queued.rules.bidWord=='buy')
bind('rules')
press('##nav-Timers')
has(press(),'12s without a valid bid')
press('Save rules')
local after=persisted()
assert(after.db.rules.duration==80 and after.db.rules.quiet==12 and after.db.rules.warnings[1]==20)
assert(P.decode(P.encode(after.db.rules)).warnings[1]==20)
assert(after.db.lots[2].rules.duration==60 and after.orders[1].rules.quiet==9)
press('Fixed deadline')
press('Revert')
has(press(),'12s without a valid bid')
press('##nav-Trigger words')
fields={['Pass word']='offer'}
press('Save rules')
has(press(),'different')
press('Revert')
has(press(),'!drop 1')
press('##nav-Bid channels')
assert(bridge({[4]='OfficerTalk',[6]='RaidLoot',[9]='General',[7]='Winners'}))
press('general')
press(nil,{'Source','general'})
press('Add channel override')
assert(bridge({[4]='OfficerTalk',[6]='RaidLoot',[7]='Winners'}))
press('general (unavailable)')
press('Use global rules')
press('Save rules')
local savedRules=persisted().db.rules
assert(not savedRules.routes.general and not savedRules.channels.general and savedRules.channels.raid)
press('##nav-Officer sync')
press('##nav-Inbox')
has(press(),'NO PENDING REQUESTS')
press('##nav-Activity')
has(press(),'RECENT ACTIVITY')
press('##nav-Character')
fields={['Public HTTPS address']='https://example.org/dkp'}
press('Save site address')
assert(persisted().p.dkpSite=='https://example.org/dkp')
fields={findSetting='no-such-section'}
has(press(),'No matching settings')
press('x##clear')
press('##nav-Layout')
width=322
press(nil,{'##section','Timers'})
has(press(),'12s without a valid bid')
press('Done')
assert(#chat==8)

-- Relaunch immediately, before another timer tick or a clean shutdown.
-- A real close must survive, while ImGui skipping the content must not hide it.
do
    local world='Test'
    function hs.server() return {world=world} end
    local function launch(character,server)
        who,world,now,width=character or 'Vale',server or 'Test',0,880
        start()
        return press()
    end
    local function hidden()
        assert(launch()=='','Bidwatch reopened on restart')
    end
    has(launch(),'Your first auction')
    press('Skip tour')
    press('x##hide')
    hidden()
    bind('save')
    assert(press()=='')
    hidden()
    bind()
    has(launch(),'Ready for the next drop')
    bind()
    hidden()
    bind('settings')
    has(press(),'DEFAULT LAYOUT')
    has(launch(),'Ready for the next drop')
    bind('hide')
    hidden()
    has(launch('Vale','Second'),'Your first auction')
    has(launch('Pine'),'Your first auction')
    hidden()
    bind('live')
    local begin=img.Begin
    img.Begin=function() return true,false end
    press()
    img.Begin=begin
    has(launch(),'Ready for the next drop')
    img.Begin=function() return false,false end
    press()
    img.Begin=begin
    hidden()

    -- Closing before completing practice should not mark it complete.
    has(launch('Pine'),'Your first auction')
    bind('hide')
    assert(launch('Pine')=='')
    bind()
    has(press(),'Your first auction')

    hidden()
    bind('settings')
    press(nil,{'Window on launch','Always open'})
    press('Done')
    press('x##hide')
    has(launch(),'Ready for the next drop')
    bind('settings')
    press(nil,{'Window on launch','Always hidden'})
    frame(1100)
    hidden()
    bind('settings')
    press(nil,{'Window on launch','Remember last state'})
    frame(1100)
    has(launch(),'Ready for the next drop')
    press('x##hide')
    hidden()

    -- A failed immediate save is retried by the existing autosave loop.
    bind()
    local pickle=mq.pickle
    mq.pickle=function() error('temporarily unavailable') end
    bind('hide')
    mq.pickle=pickle
    frame(1100)
    hidden()
end
-- The minimized bar is a visible state independent of the Raid mini layout.
do
    who,now,width='Oak',0,508
    local config='sandbox/oak-'..require('chat').digest('test')..'-v2.lua'
    start()
    press('Skip tour')
    bind('board')
    press('##minimize')
    local saved=files[config]
    assert(saved.visible and saved.p.minimized and saved.p.view=='board')
    has(press(),'No live auctions')
    press()
    assert(files[config]==saved,'Redrawing the bar should not write the profile')
    start()
    has(press(),'No live auctions')
    press('##restore')
    assert(files[config].p.view=='board' and not files[config].p.minimized)
    bind('new','Band of Echoes')
    press('Open bidding')
    bind('new','Frostweave Crown')
    fields={['Time (seconds)']='8'}
    press('Open bidding')
    bind('new','Moonstone')
    fields={['Minimum (DKP)']='45'}
    press('##minimize')
    local drawText,urgent=img.DrawText,nil
    function img.DrawText(x,y,r,g,b,a,label,px)
        if label:match('^%d+:%d%d$') then urgent=r>g end
        drawText(x,y,r,g,b,a,label,px)
    end
    local bar=press()
    has(bar,'2 live')
    has(bar,'Lot #2')
    has(bar,'Frostweave Crown')
    has(bar,'00:08')
    assert(urgent==true)
    receive("Nara tells the raid, '!bid 2 55 Main'")
    frame(9000)
    bar=press()
    has(bar,'1 live')
    has(bar,'Lot #1')
    has(bar,'Band of Echoes')
    has(bar,'00:51')
    assert(urgent==false)
    img.DrawText=drawText
    assert(files[config].db.lots[2].bids.nara.amount==55)
    press('##restore')
    press('Open bidding')
    bind('save')
    local third=files[config].db.lots[3]
    assert(third.item=='Moonstone' and third.rules.min==45)
    bind('minimize')
    width=298
    frame(61000)
    has(press(),'3 in review')
    press('x##hide')
    assert(press()=='' and not files[config].visible)
    start()
    assert(press()=='')
    width=930
    bind('minimize')
    bind('settings')
    has(press(),'DEFAULT LAYOUT')
    press('##nav-Timers')
    press('##minimize')
    has(press(),'3 in review')
    bind('restore')
    has(press(),'Opening time (s)')
    press('##nav-Layout')
    press(nil,{'Window on launch','Always open'})
    bind('minimize')
    start()
    assert(not files[config].p.minimized and files[config].visible)
    bind('settings')
    press(nil,{'Window on launch','Always hidden'})
    bind('minimize')
    start()
    assert(press()=='')
    bind('mini')
    bind('save')
    assert(files[config].p.view=='mini' and not files[config].p.minimized)
end
do
    who,now,width='Cedar',0,940
    local path='sandbox/cedar-'..require('chat').digest('test')..'-v2.lua'
    start()
    press('Skip tour')
    bind('rules')
    press('##nav-Eligibility')
    press(nil,{'Main Alt (MA) bidding','Maximum bid'})
    fields={['Maximum MA offer']='80'}
    press('Save rules')
    bind('new','Crown')
    press('Open bidding')
    bind('minimize')
    receive("You tell your raid, '!bid 1 35 MA for Lark'")
    bind('bid','1')
    has(press(),'/rsay !bid 1 40 MA for Lark')
    press('Send bid')
    frame(1100)
    assert(chat[#chat]=='/rsay !bid 1 40 MA for Lark')
    receive("You tell your raid, '!bid 1 40 MA for Lark'")
    bind('save')
    local lot=files[path].db.lots[1]
    assert(lot.rules.maCap==80 and #lot.log==2 and lot.bids.cedar.tag=='MA')
    receive("You tell your raid, '!bid 1 80 MA for Lark'")
    bind('bid','1')
    has(press(),'exceeds the 80 DKP cap')
    receive("You tell your raid, '!pass 1'")
    assert(not press():find('Sent this session',1,true))
    receive("Rell tells the raid, 'Bidwatch #7 | open | 60s | raid | !bid 7 205 Main (or MT / MA / Alt) | Gem'")
    press('Fill##invite1')
    has(press(),'/rsay !bid 7 205 Main')
    press(nil,{'Designation in message','MA'})
    has(press(),'Enter a positive whole bid')
    fields={['Your offer']='35'}
    has(press(),'/rsay !bid 7 35 MA')
    bind('new','Rune')
    press(nil,{'Lot method','Sealed - first price'})
    press('Open bidding')
    bind('bid','2')
    local count=#chat
    press('Record my bid')
    bind('save')
    assert(files[path].db.lots[2].bids.cedar)
    press('Record my pass')
    press('Confirm Record my pass')
    bind('save')
    assert(files[path].db.lots[2].passed.cedar and #chat==count)
    bind('settings')
    press('##nav-Timers')
    press('Record late bids and rolls')
    bind('desk')
    press('Close & review')
    receive("Lyra tells you, '!bid 2 979 MT for Mira'")
    local history=press(nil,{'##standings','History'})
    has(history,'Late bid')
    has(history,'Lyra for Mira')
    has(history,'979')
    has(history,'0 active bids')
    press('Reopen')
    assert(not press():find('979'))
    bind('save')
    assert(files[path].p.recordLate and #chat==count)
    bind('settings')
    press('##nav-Timers')
    press('Record late bids and rolls')
    bind('save')
    assert(not files[path].p.recordLate and #files[path].db.lots[2].late==1)
end
print('host: tour, window restoration, minimized auctions, auctioneer bids, Main Alt, views, linked suggestions, dynamic channels, custom triggers, review and reports passed')
