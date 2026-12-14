-- Drive init.lua through the documented MQ / ImGui entry points without a game.
package.path='addon/?.lua;'..package.path
local P,E=require('profile'),require('engine')
local now,who,click,choice,width,draw,receive,bind=0,'Rell',nil,nil,880
local output,chat,files,fields={}, {}, {}, {}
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
ImGuiCond={FirstUseEver=4}
ImGuiInputTextFlags={ReadOnly=1}
local depth=0
img.PushID=function() depth=depth+1 end
img.PopID=function() depth=depth-1;assert(depth>=0) end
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
    if img.Button(k) then return not v,true end
    return v,false
end
function img.InputText(k,v)
    if fields[k] then local r=fields[k];fields[k]=nil;return r,true end
    return v,false
end
function img.InputTextMultiline(_,s) text('%s',s); return s,false end
function img.SetClipboardText() error('No clipboard capability') end
function img.BeginCombo(k) return choice and k==choice[1] end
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
    click,choice,output=k,config,{}
    draw()
    assert(not click,'No button '..tostring(click))
    assert(not choice,'No combo option '..tostring(config and config[2]))
    assert(depth==0)
    return table.concat(output,'\n')
end
local function has(str,word) assert(str:find(word,1,true),word..' absent in '..str) end
start()
has(press(),'Ready for the next drop')
bind('new','Crown','of','Starlight')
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
local filename='sandbox/rell-'..require('chat').digest('test')
assert(files[filename..'-report.lua'].report:match('^%x+$'))
bind('intake')
press()
bind('roster')
fields={Owner='Mira',['One main or three names']='Mira Kestrel Thorne',['Alts (comma separated)']='Tavi',['Shared DKP']='145'}
press('Save account')
has(press(),'145 of 145')
bind('rules')
for _,v in ipairs({'Bidding','Channels','Timers','Eligibility','Passing','Profiles'}) do
    press(nil,{'##section',v})
end
press(nil,{'##section','Bidding'})
for _,label in ipairs({'Sealed - first price','Proxy maximum','Open DKP','Percentage DKP',
    'Need / greed','DKP then roll','Hard reserve','Sealed - second price'}) do
    press(nil,{'Method',label})
end
press('Save rules')
bind('officers')
fields={['Channel name']='LootCouncil',['Local slot (1-10)']='2'}
press('Save mapping')
bind('settings')
press('Show account owners')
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
fields={['Lead officer']='Rell',['Second officer (optional)']='Nara',['For character (blank = self)']='Tavi',
    ['Your offer']='60'}
press(nil,{'Designation in message','Alt'})
press('Bid to both')
frame(1000)
frame(1000)
assert(chat[1]=='/tell Rell !bid 2 60 Alt for Tavi' and chat[2]=='/tell Nara !bid 2 60 Alt for Tavi')
bind('board')
frame(1500)
local saved=files[filename..'.lua']
assert(saved.p.view=='board' and saved.p.showOwner and not saved.db.lots[2].bids.mira)
who='Other';frame(1100)
assert(coroutine.status(script)=='dead')
who='Rell';now=0;start()
has(press(),'Restored to review')
assert(files[filename..'.lua'].db.lots[2].status=='review')
press('Review')
press('Reopen')
receive("Mira tells you, '!bid 2 70 MT for Kestrel'")
frame(61000)
has(press(),'Kestrel')
press('Award');press('Confirm Award')
press('Whole tally')
has(press(),'2 awards')
assert(#chat==2)
print('host: script startup, views, roster, intake, dual tells, restore, expiry, report and award passed')
