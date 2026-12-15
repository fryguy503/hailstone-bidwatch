-- Original category artwork for samples and items without available game art.
local I=require('ImGui')
local art={
    crown={
        '....................',
        '.........w..........',
        '........wgy.........',
        '..w....wgwgy.....w..',
        '..gw...ygygy....wg..',
        '..ygw..bgogb...wgy..',
        '..bowg..yoy...wgob..',
        '..byygwggggg.wgyyb..',
        '...yogggwgwggggoy...',
        '...gyogwspswggoyg...',
        '...gpyysppdsyypyg...',
        '...ydpgydpdygpdyb...',
        '...byoygydygoyoyb...',
        '...bgyyyygyyyyygb...',
        '....wggggggggggw....',
        '....yobbyyobboyy....',
        '....bgyyyyyyyggb....',
        '.....bbbbbbbbbb.....',
        '....................',
        '....................',
    },
    ring={
        '....................',
        '.......bgygyb.......',
        '......ygwggggy......',
        '.....bgwspswggb.....',
        '....bgwspppswgyb....',
        '....yypspppdpbyy....',
        '....yygdpddpgyoy....',
        '...wggbypdpggbgwg...',
        '...yoyyyggygyyyoy...',
        '..bggoyyyyyyyyoggb..',
        '..ygbybbbbbbbbybgy..',
        '..wgb..........bgw..',
        '..ygb..........bgy..',
        '..bgob........bogb..',
        '...ygyb......bygy...',
        '...byyybbbbbbgyyb...',
        '....bggyyyyyyggb....',
        '.....byggggggyb.....',
        '.......bbbbbb.......',
        '....................',
    },
    cape={
        '....................',
        '.......wsssw........',
        '......wspppsw.......',
        '.....wspdddpsw......',
        '....wspddbddpsw.....',
        '....spdbbbbbdps.....',
        '...wgspdbbbdpsgw....',
        '...ygypdgggdpygy....',
        '...spygggwgggyps....',
        '..wspdpsygysppdsw...',
        '..sdpdpdspsdpdpds...',
        '..spdpdpspppspdds...',
        '..sdpddsppsdpppds...',
        '..sppdspdpdsppdps...',
        '..ppdsppdddpppsdpw..',
        '.wgspspddpddpsppgg..',
        '.ygwgssppdppsgggyy..',
        '..bbgyggggggyybb....',
        '.....bbbbbbbb.......',
        '....................',
    },
    book={
        '....................',
        '............bggb....',
        '.........byygggy....',
        '......byyppppggyb...',
        '...byysppppppdpgy...',
        '..yggspppsgdppogy...',
        '..ggppppgywgppogy...',
        '..bgdppygwgyppogy...',
        '..bypppgwgypppogy...',
        '..bypdpygyppppogy...',
        '..bgppppppppgggyb...',
        '..bgdppppgggybbwb...',
        '..byppgggybbwsswb...',
        '..yggybbwwsswggyb...',
        '..bgbwssswygybb.....',
        '...yywggyypdb.......',
        '....bgybb.ddb.......',
        '.....b....pdb.......',
        '..........p.........',
        '....................',
    },
    gem={
        '....................',
        '.........g..........',
        '........ygy.........',
        '.......ygwgy........',
        '......ygwswgy.......',
        '.....ygwspswgy......',
        '....ygwsppspsgy.....',
        '...bgwspppsppsgb....',
        '..bygspppppppdgyb...',
        '..ggypppppppddygg...',
        '..bygdpppppdddgyb...',
        '...bygdpppdddgby....',
        '....bygdppddgyb.....',
        '.....bygdddgyb......',
        '......bygddyb.......',
        '.......bygyb........',
        '........bgb.........',
        '.........b..........',
        '....................',
        '....................',
    },
}
local palettes={
    crown={'37225e','dac8ff','ad76ee','6438ab'},ring={'681e2e','ffb692','ef5244','9d202e'},
    cape={'153958','aff5ff','4295d8','29549d'},book={'15433d','a5ffdc','40bd99','157662'},
    gem={'562430','ffd99d','ee8e52','b94834'}
}
local function color(hex)
    local v=tonumber(hex,16)
    return {v//65536/255,v//256%256/255,v%256/255}
end

-- Store horizontal runs once so drawing an icon never decodes a bitmap.
local function runs(kind)
    local shades=palettes[kind]
    local pal={w='fffbe9',g='ffdc84',y='cc8d3b',o='975726',b='4d2b24',s=shades[2],p=shades[3],d=shades[4]}
    for k,c in pairs(pal) do pal[k]=color(c) end
    local lines={base=color(shades[1])}
    for y,line in ipairs(art[kind]) do
        local x=1
        while x<=#line do
            local k=line:sub(x,x)
            local last=x+1
            while line:sub(last,last)==k do last=last+1 end
            if pal[k] then lines[#lines+1]={x+1,y+1,last+1,pal[k]} end
            x=last
        end
    end
    return lines
end
local icons={}
for kind in pairs(art) do icons[kind]=runs(kind) end

local function iconFor(name)
    local n=name:lower()
    if n:find('crown') or n:find('helm') or n:find('circlet') then return icons.crown end
    if n:find('ring') or n:find('band') or n:find('signet') then return icons.ring end
    if n:find('cloak') or n:find('mantle') or n:find('cape') then return icons.cape end
    if n:find('codex') or n:find('book') or n:find('tome') then return icons.book end
    return icons.gem
end
return function(name,x,y,size,image)
    if image and I.DrawImage then
        -- The host may replace a cached GPU texture between frames.
        local ok,tex=pcall(image.texture.GetTextureID,image.texture)
        if ok and tex then
            local inset=math.max(1,math.floor((size-40)/2))
            I.DrawRectFilled(x,y,x+size,y+size,.065,.069,.085,1,5)
            I.DrawImage(tex,x+inset,y+inset,x+size-inset,y+size-inset,image.u0,image.v0,image.u1,image.v1)
            I.DrawRect(x,y,x+size,y+size,1,.92,.74,.35,5)
            return
        end
    end
    local icon=iconFor(name)
    local b=icon.base
    local step=size/24
    I.DrawRectFilled(x,y,x+size,y+size,.07,.06,.1,1,5)
    I.DrawCircleFilled(x+size/2,y+size/2,size*.45,b[1],b[2],b[3],.88)
    for _,r in ipairs(icon) do
        local c=r[4]
        I.DrawRectFilled(x+r[1]*step,y+r[2]*step,x+r[3]*step,y+(r[2]+1)*step,c[1],c[2],c[3],1)
    end
    I.DrawRect(x,y,x+size,y+size,1,.92,.74,.35,5)
end
