-- Offline GPU pass. Run with tools/tideforge.py, never from the player.
local baker=require "urhox-libs/Rendering/TextureBaker"
local Graph=require "urhox-libs/Rendering/TextureBaker/Graph"
local R=require "urhox-libs/Rendering/TextureBaker/GraphRecipes"
local opt=require "_proc.Flags"
local K=require "_proc.Kit"

-- Independent of the weathering UVs. All three stencils use the same code:
-- 0 for untouched stock, .32 for a recessed bed, 1 for inlaid brass.
local function dial(g,tile)
    local r=tile/2
    local rings,ticks={{r,r,.982*tile,.982*tile,0,.32}},{}
    for _,pair in ipairs({{.959,.944},{.915,.907},{.693,.681},{.63,.603}}) do
        rings[#rings+1]={r,r,pair[1]*tile,pair[1]*tile,0,.68}
        rings[#rings+1]={r,r,pair[2]*tile,pair[2]*tile,0,-.68}
    end
    for i=0,71 do
        local a=i*math.pi/36
        local major=i%6==0
        local len=major and .156 or (i%3==0 and .093 or .047)
        local d=r*(.873-.5*len)
        ticks[#ticks+1]={r+d*math.cos(a),r+d*math.sin(a),len*r,(major and .039 or .014)*r,i/72}
        if major then
            local x,y=.791*r*math.cos(a),.791*r*math.sin(a)
            ticks[#ticks+1]={r+x,r+y,.081*r,.081*r,i/72+.125}
        end
    end
    local grooves=g:FxSplat("turning",{layout="list",pattern="disc",splats=rings,blend="add",opacity=1})
    local marks=g:FxSplat("marks",{layout="list",pattern="box",splats=ticks,bevel=.18,blend="max"})
    return g:Blend("tide_clock",{a=grooves,b=marks,mode="max"})
end

-- Seedbank seal: three buds above the waterline, pressed into the porcelain cap.
local function crest(g,tile)
    local r=tile/2
    local rounds,lines={},{}
    local function stamp(dst,x,y,w,h,turn,v)
        dst[#dst+1]={(1+x)*r,(1+y)*r,w*r,h*r,turn,v}
    end
    for _,ring in ipairs({{.778,.32},{.747,-.32},{.696,.32},{.646,.68},{.61,-.68}}) do
        stamp(rounds,0,0,ring[1]*2,ring[1]*2,0,ring[2])
    end
    stamp(rounds,0,.321,.407,.155,.25,.68)
    stamp(lines,0,-.046,.045,.373,0,1)
    for s=-1,1,2 do
        stamp(rounds,s*.259,.079,.491,.168,s*.119,.68)
        stamp(lines,s*.082,-.086,.205,.042,s*.119,1)
        stamp(lines,s*.23,-.208,.27,.033,0,1)
    end
    stamp(lines,0,-.302,.512,.045,0,1)
    stamp(lines,0,-.444,.099,.099,.125,1)
    local leaves=g:FxSplat("seed",{layout="list",pattern="disc",splats=rounds,blend="add",opacity=1})
    local stem=g:FxSplat("stem",{layout="list",pattern="box",splats=lines,bevel=.1,blend="max"})
    return g:Blend("seal",{a=leaves,b=stem,mode="max"})
end

-- Chased brass and recessed blue enamel. The five crests meet their neighbours
-- across the wrap; ten crests fit one turn of the tide gauge.
local function collar(g,tile)
    local bars={}
    local function stamp(x,y,w,h,angle,value)
        bars[#bars+1]={x*tile,(.5+y)*tile,w*tile,h*tile,angle,value}
    end
    stamp(.5,0,1.1,.146,0,.34)
    for s=-1,1,2 do
        stamp(.5,s*.084,1.1,.004,0,.32)
        stamp(.5,s*.065,1.1,.009,0,.94)
        stamp(.5,s*.047,1.1,.003,0,.82)
    end
    for i=0,4 do
        local x=i/5
        stamp(x,0,.026,.026,.125,1)
        for s=-1,1,2 do
            for k=-1,1,2 do stamp(x+s*.022,k*.016,.056,.005,-s*k*.1,.95) end
            stamp(x+.1,s*.018,.04,.004,0,.91)
            for j=0,3 do stamp(x+s*(.056+j*.011),0,.005,.017-j*.003,0,.86) end
        end
    end
    return g:FxSplat("collar",{layout="list",pattern="box",splats=bars,blend="max"})
end

-- Short bunches from individual passes of a tool, not one grain over the whole tile.
local function scuffs(g,info)
    local rand=K.stream(info.seed)
    local tile=info.tile.x
    local lines={}
    for i=1,76 do
        local x,y,turn=rand()*tile,rand()*tile,rand(-.09,.09)+(i%4==0 and .31 or 0)
        local span=rand(.014,.138)
        for j=1,math.floor(rand(2,6)) do
            lines[#lines+1]={x+rand(-.015,.015),y+rand(-.004,.004),span*rand(.33,1.3),
                rand(.0009,.0031),turn+rand(-.007,.007),rand(.27,1)}
        end
    end
    return g:FxSplat("scores",{layout="list",pattern="paraboloid",splats=lines,blend="max"})
end

local function weather(g,info)
    local cloud=g:Noise("salt_air",{cells=5,octaves=6,gain=.59})
    local rain=g:Noise("runoff",{cells={48,4},octaves=4})
    local flakes=g:Noise("flake",{cells=32,octaves=5,gain=.61})
    local grist=g:Noise("crystals",{cells=285,octaves=2})
    local brush=g:Noise("brushing",{cells={7,454},octaves=2})
    local flow=g:Warp("drain",{input=rain,by=cloud,mode="direction",intensity_m=.02})
    local stain=g:Blend("leaching",{a=cloud,b=flow,opacity=.26})
    local skin=g:SlopeBlur("blister",{input=stain,slope=flakes,distance_m=.004,mode="max",samples=8})
    local pits=R.BowlPits(g,"pits",{info=info,cell_m=.012,empty=.74,radius=.21,wall=.15})
    local hollows=g:Blend("cluster",{a=pits,b=skin,mode="multiply"})
    local wash=g:Blend("wash",{a=flakes,b=flow,opacity=.29})
    return {stain=skin,flake=flakes,grain=grist,brush=brush,pits=hollows,cuts=scuffs(g,info),wash=wash}
end

local function surface(g,w,c,h,rough,metal,mask,mm)
    local polished=g:Blend("nick",{a=w.cuts,b=w.flake,mode="multiply"})
    c=g:Blend("bright",{a=c,b="#FFE8BF",mask=polished,opacity=.61})
    c=g:Blend("hollow",{a=c,b="#221917",mask=w.pits,opacity=.79})
    h=g:Blend("cut",{a=h,b=w.cuts,mode="subtract",opacity=.115})
    h=g:Blend("porous",{a=h,b=w.pits,mode="subtract",opacity=.34,clamp=true})
    local ao=g:AmbientOcclusion("contact",{height=h,radius_m=.013,directions=8,steps=8,strength=2.1})
    rough=g:Blend("detritus",{a=rough,b=.92,mask=w.pits})
    rough=g:Blend("polished",{a=rough,b=.23,mask=polished})
    g:Output{basecolor=c,height=h,roughness=rough,metallic=metal,ao=ao,mask=mask,height_mm=mm}
end

local bronze=Graph.Define("TideBronze",function(g,info)
    local w=weather(g,info)
    local tide=g:Blend("tide",{a=w.stain,b=w.flake,opacity=.2})
    local rub=g:Blend("rub",{a=.627,b=w.cuts,mode="add",opacity=.21})
    local film=R.WearThrough(g,"patina",{coat=tide,wear=rub,ragged=w.grain,ragged_amount=.114,band=.075,soft=.042})
    local verdigris=g:Blend("mineral",{a=w.flake,b=w.grain,opacity=.38})
    local salt=g:GradientMap("malachite",{input=verdigris,stops={
        {0,"#112226"},{.3,"#193F3B"},{.51,"#336F63"},{.69,"#63997F"},{.92,"#BBC6A6"}}})
    local bloom=g:Blend("cuprite",{a=salt,b="#523926",mask=film.thin})
    local lustre=g:Blend("lathe",{a=w.wash,b=w.brush,opacity=.23})
    local plate=g:GradientMap("alloy",{input=lustre,stops={
        {0,"#854A2B"},{.28,"#B87544"},{.57,"#D89E61"},{.93,"#F3C99A"}}})
    local c=g:Blend("exposed",{a=bloom,b=plate,mask=film.bare})
    local oxide=g:Levels("scale",{input=verdigris,out_low=.419,out_high=.805})
    local base=g:Levels("rolled",{input=lustre,out_low=.348,out_high=.41})
    local h=g:Blend("lift",{a=oxide,b=base,mask=film.bare})
    local gloss=g:Levels("buff",{input=lustre,out_low=.465,out_high=.245})
    local rough=g:Blend("rough",{a=.774,b=gloss,mask=film.bare})
    local metal=g:Blend("conductive",{a=.047,b=.91,mask=film.bare})
    surface(g,w,c,h,rough,metal,collar(g,info.tile.x),2.85)
end)

-- A phosphate primer under the paint becomes visible before the sheet metal.
local function paint(name,white)
    return Graph.Define(name,function(g,info)
        local w=weather(g,info)
        local damage=g:Blend("abraded",{a=w.stain,b=w.flake,opacity=.33})
        local chips=g:Scatter("spalls",{cell_m=.061,size_m=.009,size_jitter=.89,aspect_jitter=.94,
            shape="triangle",density=.47})
        local wear=g:Blend("impact",{a=damage,b=chips,mode="add",opacity=.43})
        local film=R.WearThrough(g,"coating",{coat=white and .601 or .592,wear=wear,ragged=w.grain,
            ragged_amount=.137,band=.037,soft=.032})
        local pigment=g:Blend("mill",{a=w.wash,b=w.grain,opacity=.41})
        local coat=g:GradientMap("vitreous",{input=pigment,stops=white and {
            {0,"#8D8378"},{.26,"#C8C0AC"},{.53,"#E3DFCD"},{.94,"#FFFBEF"}} or {
            {0,"#26313B"},{.32,"#414D55"},{.59,"#526573"},{.92,"#748997"}}})
        local rim=g:Blend("primer",{a=coat,b=white and "#99562F" or "#895638",mask=film.thin})
        local iron=g:GradientMap("iron",{input=w.flake,stops={
            {.08,"#241F21"},{.42,"#393638"},{.66,"#685245"},{.94,"#A87D56"}}})
        local c=g:Blend("exposed",{a=rim,b=iron,mask=film.bare})
        local paintHeight=g:Levels("peel",{input=pigment,out_low=.57,out_high=.654})
        local core=g:Levels("pitted",{input=w.grain,out_low=.12,out_high=.52})
        local h=g:Blend("lift",{a=paintHeight,b=core,mask=film.bare})
        local gloss=g:Levels("buff",{input=white and pigment or w.brush,out_low=.53,out_high=.265})
        local rough=g:Blend("rough",{a=gloss,b=.8,mask=film.bare})
        local metal=g:Blend("conductive",{a=white and .045 or .724,b=.39,mask=film.bare})
        local mask=white and crest(g,info.tile.x) or dial(g,info.tile.x)
        surface(g,w,c,h,rough,metal,mask,white and 2.6 or 3.4)
    end)
end

-- One metre of bark. Both the split cambium and the cork flecks follow
-- the bend of the grain. Lichen is a mask so it can favour damp, upward faces.
local bast=Graph.Define("Bast",function(g,info)
    local tide=g:Noise("drift",{cells={4,3},octaves=4,gain=.44})
    local curl=g:Noise("curl",{cells={22,12},octaves=4})
    local by=g:Blend("growth",{a=tide,b=curl,opacity=.18})
    local function wind(name,input)
        return g:Warp(name,{input=input,by=by,mode="direction",angle_deg=6,intensity_m=.094})
    end
    local edge=g:Noise("furrows",{kind="edges",cells={25,4}})
    local strips=g:Noise("strips",{cells={43,5},octaves=4,gain=.61})
    local fibers=g:Noise("threads",{cells={195,23},octaves=2})
    local wood=wind("wood",g:Blend("fibrous",{a=strips,b=fibers,opacity=.39}))
    local crack=g:Levels("crack",{input=wind("split",edge),in_low=.118,in_high=.003})
    local pores=g:Noise("pits",{cells={191,119},octaves=3})
    local gap=g:Levels("ragged",{input=curl,in_low=.34,in_high=.56})
    local cut=g:Blend("incisions",{a=crack,b=gap,mode="multiply"})
    local grain=g:Blend("grain",{a=wood,b=pores,opacity=.23})
    local h=g:Blend("h",{a=grain,b=cut,mode="subtract",opacity=.29,clamp=true})
    local pigment=g:Blend("pigment",{a=h,b=tide,opacity=.23})
    local c=g:GradientMap("bark",{input=pigment,stops={
        {0,"#291915"},{.26,"#48332B"},{.406,"#71513D"},{.52,"#9B8063"},{.69,"#C4AF8C"},{1,"#D4C5A1"}}})
    local island=g:Noise("island",{cells=9,octaves=6,gain=.64})
    local patch=g:Blend("patch",{a=island,b=pores,opacity=.28})
    local moss=g:Levels("lichen",{input=patch,in_low=.44,in_high=.69})
    local rough=g:Levels("dry",{input=h,out_low=.96,out_high=.56})
    local ao=g:AmbientOcclusion("shade",{height=h,radius_m=.017,directions=8,steps=9,strength=1.64})
    g:Output{basecolor=c,height=h,roughness=rough,ao=ao,mask=moss,height_mm=13.6}
end)

-- Calcareous cups: the same eroded cell field drives the lip, polyp and cavity.
local calyx=Graph.Define("Calyx",function(g,info)
    local stain=g:Noise("stain",{cells=5,octaves=5})
    local grain=g:Noise("grain",{cells=197,octaves=3})
    local pits=R.Cells(g,"cups",{info=info,cell_m=.028})
    local pull=R.Wobble(g,"pull",{cell_m=.093})
    local d=g:Warp("curl",{input=pits.f1,by=pull,mode="direction",angle_deg=62,intensity_m=.026})
    local rim=g:Levels("lip",{input=d,in_low=.13,in_high=.27})
    local bowl=g:Levels("bowl",{input=d,in_low=.26,in_high=.52})
    local ring=g:Blend("ring",{a=rim,b=bowl,mode="subtract",opacity=.57})
    local bud=g:Levels("bud",{input=d,in_low=.18,in_high=.04})
    local structure=g:Blend("skeleton",{a=ring,b=grain,opacity=.29})
    local h=g:Blend("slope",{a=structure,b=stain,opacity=.39})
    local fleck=g:Blend("fleck",{a=pits.value,b=grain,opacity=.55})
    local tint=g:Blend("tint",{a=h,b=fleck,opacity=.29})
    local c=g:GradientMap("shell",{input=tint,stops={
        {0,"#26132B"},{.28,"#792D39"},{.46,"#CC7853"},{.54,"#E8A974"},{.66,"#FFDFA1"},{1,"#FFF6DD"}}})
    local ao=g:AmbientOcclusion("pores",{height=h,radius_m=.012,directions=8,steps=9,strength=2.4})
    local rough=g:Levels("surface",{input=h,out_low=.86,out_high=.31})
    g:Output{basecolor=c,height=h,roughness=rough,ao=ao,mask=bud,height_mm=8.3}
end)

-- Ground shell in a lime binder. Keep the salt field in colour alpha: the
-- deck uses it at a second scale to erode the edges of the brass inlay.
local slipway=Graph.Define("Slipway",function(g,info)
    local wash=g:Noise("wash",{cells={8,4},octaves=6,gain=.61})
    local grit=g:Noise("grit",{cells=245,octaves=2})
    local pores=R.BowlPits(g,"pores",{info=info,cell_m=.021,empty=.68,radius=.24,wall=.17})
    local shell=g:Scatter("shell",{cell_m=.026,size_m=.012,size_jitter=.87,aspect_jitter=.94,
        shape="triangle",density=.64})
    local function erode(name,input)
        return g:Warp(name,{input=input,by=grit,mode="direction",angle_deg=37,intensity_m=.007})
    end
    local cut=g:Levels("cut",{input=erode("broken",shell.height),in_low=.041,in_high=.29})
    local gritmix=g:Blend("gritmix",{a=wash,b=grit,opacity=.35})
    local salt=g:Levels("salt",{input=gritmix,in_low=.26,in_high=.72})
    local lime=g:GradientMap("lime",{input=gritmix,stops={
        {0,"#847461"},{.32,"#B6AD9B"},{.52,"#CBC6B7"},{.68,"#DCDACF"},{1,"#EAE2CD"}}})
    local chips=g:GradientMap("chips",{input=erode("fragment",shell.id),stops={
        {0,"#49474A"},{.22,"#897566"},{.42,"#EFE3C7"},{.87,"#FFF8E6"},{1,"#76756C"}}})
    local stone=g:Blend("stone",{a=lime,b=chips,mask=cut,opacity=.79})
    local c=g:Blend("cavity",{a=stone,b="#554839",mask=pores,opacity=.83})
    local h=g:Levels("binder",{input=gritmix,out_low=.28,out_high=.65})
    h=g:Blend("pearl",{a=h,b=.51,mask=cut})
    h=g:Blend("pock",{a=h,b=pores,mode="subtract",opacity=.34,clamp=true})
    local ao=g:AmbientOcclusion("contact",{height=h,radius_m=.011,directions=8,steps=8,strength=2.1})
    local rough=g:Levels("dry",{input=salt,out_low=.48,out_high=.78})
    rough=g:Blend("honed",{a=rough,b=.34,mask=cut})
    g:Output{basecolor=c,height=h,roughness=rough,ao=ao,mask=salt,height_mm=5.4}
end)

local sheets=opt.deck and {{graph=slipway,seed=618,tile=2.4,size=1024}} or
    opt.reef and {{graph=calyx,seed=371,tile=.85,size=1024}} or
    opt.bark and {{graph=bast,seed=2947,tile=1.,size=1024}} or opt.strata and require "_proc.Strata" or {
    {graph=bronze,seed=635,tile=.85,size=1024},
    {graph=paint("TideSteel",false),seed=946,tile=1.36,size=1024},
    {graph=paint("TideEnamel",true),seed=593,tile=1.7,size=1024},
}
local index,settled=1,0
local set,receipt
local function step()
    if not set then
        set=assert(baker.Bake(sheets[index]))
        settled=0
    end
    assert(not set:GetError(),set:GetError())
    if not set:IsReady() then return end
    settled=settled+1
    if settled<3 then return end -- IsReady covers submission, not completion on the GPU.
    local graph=set.graph
    for _,map in ipairs({"albedo","orm","normal"}) do
        local image=assert(set[map]:GetImage(),map)
        assert(image.width==sheets[index].size and image.height==image.width,map)
        assert(image:SavePNG(opt.root.."/.cache/play/"..graph.name.."_"..map..".png"))
    end
    receipt:WriteLine(string.format("VH/TILE %s nodes=%d dispatches=%d",graph.name,graph.nodes,graph.dispatches))
    set=nil
    index=index+1
    if index>#sheets then
        receipt:WriteLine("VH/TIDEFORGE_OK")
        receipt:Close()
        engine:Exit()
    end
end

function Start()
    receipt=File(assert(opt.log),FILE_WRITE)
    SubscribeToEvent("Update","BakeTideforge")
end

function BakeTideforge()
    local ok,err=pcall(step)
    if not ok then
        receipt:WriteLine("VH/TIDEFORGE_ERROR "..tostring(err))
        receipt:Close()
        log:Write(LOG_ERROR,tostring(err))
        engine:Exit()
    end
end
