-- WorldTerrain sheets, baked by tools/tideforge.py --strata. All distances are metres.
local Graph=require "urhox-libs/Rendering/TextureBaker/Graph"
local R=require "urhox-libs/Rendering/TextureBaker/GraphRecipes"
local K=require "_proc.Kit"
local opt=require "_proc.Flags"
local tile=1/assert(tonumber(opt.strata)) -- WTDetail.x is repeats per metre.

-- The two WorldTerrain arrays have no AO slot. Bake only short-range contact
-- into linear colour, leaving directional light and rain to the scene.
local function finish(g,c,h,rough,mm,radius)
    local ao=g:AmbientOcclusion("occlusion",{height=h,radius_m=radius,directions=8,steps=10,strength=1.8})
    local shade=g:Blend("contact",{a=c,b=ao,mode="multiply",opacity=.76})
    g:Output{basecolor=shade,height=h,roughness=rough,height_mm=mm}
end

-- Match the break in the boundary, facet colour and crown of each stone.
local function fracture(g,info,name,spacing,warp,offset)
    local cell=R.Cells(g,name,{info=info,cell_m=spacing})
    local function bend(suffix,port)
        return g:Warp(name..suffix,{input=port,by=warp,mode="direction",angle_deg=63,intensity_m=offset})
    end
    return bend("_edge",cell.border),bend("_face",cell.value),bend("_core",cell.f1)
end

-- Broken quartz and darker beach gravel settle in groups. HeightBlend sinks
-- the rim into the substrate instead of painting a dark circle around it.
local function gravel(g,info,base,c,rough,patch,grain,sand)
    local warp=R.Wobble(g,"chips",{cell_m=.043})
    local edge,id,core=fracture(g,info,"talus",sand and .087 or {.124,.096},warp,.008)
    local bevel=g:Levels("shoulder",{input=edge,in_low=.022,in_high=.30,gamma=1.75})
    local crown=g:Levels("crown",{input=core,in_high=.54,invert=true,gamma=.66})
    local shape=g:Blend("broken",{a=bevel,b=crown,mode="min"})
    local size=g:Blend("burial",{a=patch,b=id,opacity=.34})
    local bars=g:Levels("bars",{input=size,in_low=.39,in_high=.71,out_low=.12,out_high=sand and .46 or .655})
    local relief=g:Blend("relief",{a=bars,b=shape,mode="multiply"})
    local bed=g:HeightBlend("bed",{a=base,b=relief,offset=.089,contrast=.875})
    -- The largest exposed faces should not all be white. Vary the minerals
    -- independently of how much of the stone protrudes above the soil.
    local flecks=g:Blend("veins",{a=warp,b=grain,opacity=.46})
    local pigment=g:Blend("patina",{a=id,b=flecks,opacity=.25})
    local colour=g:GradientMap("flint",{input=pigment,stops={
        {0,"#675140"},{.28,"#BC9A6F"},{.44,"#615651"},{.60,"#8C8171"},{.73,"#BFA887"},{.89,"#675D53"},{1,"#A78865"}}})
    local grit=g:Scatter("grit",{cell_m=.035,size_m=.0095,size_jitter=.89,height_jitter=.67,
        aspect_jitter=.84,density=sand and .25 or .72})
    local chipped=g:Warp("chipped",{input=grit.height,by=warp,mode="direction",angle_deg=27,intensity_m=.004})
    local sit=g:Blend("scatter",{a=chipped,b=patch,mode="multiply"})
    local amount=g:Levels("particles",{input=sit,in_low=.059,in_high=.39})
    local shard=g:GradientMap("spar",{input=grit.id,stops={
        {0,"#513E33"},{.34,"#7D6654"},{.73,"#C4A58B"},{1,"#EAD2A7"}}})
    c=g:Blend("fleck",{a=c,b=shard,mask=amount,opacity=sand and .68 or .9})
    c=g:Blend("mineral",{a=c,b=colour,mask=bed.mask,opacity=sand and .81 or .95})
    local gloss=g:Levels("polish",{input=flecks,out_low=.51,out_high=.81})
    rough=g:Blend("gloss",{a=rough,b=gloss,mask=bed.mask})
    local h=g:Blend("pebbles",{a=bed.height,b=sit,mode="add",opacity=.18})
    return c,h,rough
end

-- Fans of flattened blades interleaved with fallen straw. Place whole fans
-- across the wrap so no clump is clipped at the boundary of a terrain tile.
local function litter(g,info,meadow)
    local rand=K.stream(info.seed)
    local blades={}
    for i=1,meadow and 1840 or 174 do
        local x,y,turn=rand()*tile,rand()*tile,rand()
        local n=meadow and 5 or 3
        for j=1,n do
            local angle=turn+rand(-.18,.18)
            local len=rand(.037,.156)
            local width=meadow and rand(.008,.024) or rand(.005,.013)
            local d=len*.42
            blades[#blades+1]={x+d*math.cos(angle*2*math.pi),y+d*math.sin(angle*2*math.pi),
                len,width,angle,rand(.36,1)}
        end
    end
    local bladesIn=g:FxSplat("blades",{layout="list",pattern="paraboloid",splats=blades,blend="max"})
    local curl=R.Wobble(g,"curl",{cell_m=.17})
    return g:Warp("blown",{input=bladesIn,by=curl,mode="direction",angle_deg=38,intensity_m=.014})
end

local clay=Graph.Define("Clay",function(g,info)
    local drift=g:Noise("drift",{cell_m={.39,.86},octaves=5,gain=.56})
    local clods=g:Noise("clods",{cell_m=.085,octaves=4,gain=.61})
    local grain=g:Noise("sand",{cells=447,octaves=2})
    local soil=g:Blend("soil",{a=drift,b=clods,opacity=.46})
    local weathered=g:SlopeBlur("runoff",{input=soil,slope=clods,mode="min",distance_m=.004,samples=8})
    local dust=g:Blend("dust",{a=weathered,b=grain,opacity=.29})
    local c=g:GradientMap("laterite",{input=dust,stops={
        {.11,"#432C25"},{.32,"#71503A"},{.51,"#9F7650"},{.7,"#BA986F"},{.95,"#D8BE93"}}})
    -- Dust stains the clay more than it raises the surface.
    local tread=g:Blend("tread",{a=weathered,b=grain,opacity=.088})
    local h=g:Levels("packed",{input=tread,out_low=.257,out_high=.645})
    -- Only the exposed clay splits. Damp patches interrupt the crack network.
    local edges=g:Noise("fissures",{kind="edges",cell_m={.242,.174}})
    local split=g:Warp("branches",{input=edges,by=clods,mode="direction",intensity_m=.059,angle_deg=49})
    local cracks=g:Levels("cracks",{input=split,in_low=.075,in_high=.006})
    local dry=g:Levels("dry",{input=drift,in_low=.46,in_high=.68})
    local open=g:Blend("open",{a=cracks,b=dry,mode="multiply"})
    h=g:Blend("crust",{a=h,b=open,mode="subtract",opacity=.14})
    c=g:Blend("silt",{a=c,b="#543923",mask=open,opacity=.84})
    local rough=g:Levels("moist",{input=soil,out_low=.56,out_high=1})
    local bars=g:Noise("shoals",{cell_m={.32,.57},octaves=4})
    c,h,rough=gravel(g,info,h,c,rough,bars,grain,false)
    local straw=litter(g,info,false)
    c=g:Blend("stubble",{a=c,b="#DEAC5F",mask=straw})
    h=g:Blend("stalks",{a=h,b=straw,mode="add",opacity=.13})
    finish(g,c,h,rough,36,.036)
end)

local loam=Graph.Define("Loam",function(g,info)
    local under=g:Noise("moss",{cell_m=.47,octaves=6,gain=.61})
    local tuft=g:Noise("tuft",{cell_m=.061,kind="billow",octaves=4})
    local roots=g:Blend("roots",{a=under,b=tuft,opacity=.43})
    local c=g:GradientMap("sward",{input=roots,stops={
        {.02,"#3C2A1C"},{.27,"#584D24"},{.44,"#5C7029"},{.61,"#74883C"},{.88,"#AFAD55"}}})
    local h=g:Levels("bank",{input=roots,out_low=.16,out_high=.72})
    local density=g:Levels("density",{input=under,in_low=.28,in_high=.56,out_low=.075})
    local blades=g:Blend("clumps",{a=litter(g,info,true),b=density,mode="multiply"})
    local leaf=g:GradientMap("tips",{input=blades,stops={
        {0,"#383919"},{.37,"#506326"},{.71,"#91A341"},{1,"#CBC576"}}})
    local cover=g:Levels("cover",{input=blades,in_high=.28})
    c=g:Blend("green",{a=c,b=leaf,mask=cover})
    h=g:Blend("mat",{a=h,b=blades,mode="add",opacity=.26})
    local rough=g:Blend("wax",{a=.89,b=.59,mask=blades})
    finish(g,c,h,rough,21,.022)
end)

local slate=Graph.Define("Slate",function(g,info)
    local warp=R.Wobble(g,"heave",{cell_m=.36})
    local edge,id,core=fracture(g,info,"fault",{.94,.39},warp,.056)
    local strata=g:Noise("beds",{cell_m={.43,.084},octaves=5,gain=.58})
    local seam=g:Warp("fold",{input=strata,by=warp,mode="direction",angle_deg=90,intensity_m=.026})
    local flake=g:Noise("flake",{cell_m={.085,.047},octaves=4})
    local plates=g:SlopeBlur("erosion",{input=edge,slope=flake,distance_m=.014,samples=8,mode="min"})
    local shoulder=g:Levels("shoulder",{input=plates,in_low=.009,in_high=.29,gamma=1.9})
    local mineral=g:Blend("mineral",{a=seam,b=flake,opacity=.41})
    local rock=g:Blend("depth",{a=mineral,b=id,opacity=.22})
    local c=g:GradientMap("schist",{input=rock,stops={
        {0,"#262125"},{.27,"#454547"},{.47,"#656B6B"},{.62,"#8D897C"},{.81,"#BDA78A"},{1,"#D0C5AF"}}})
    -- Silt interrupts the joints. The filled stretches lose both the dark
    -- seam and the groove, while the striations continue through them.
    local wash=g:Noise("wash",{cell_m={.46,.23},octaves=5})
    local exposed=g:Levels("exposed",{input=wash,in_low=.31,in_high=.58,out_low=.065})
    local gap=g:Levels("gap",{input=plates,in_low=.084,in_high=.004})
    local fissure=g:Blend("fissure",{a=gap,b=exposed,mode="multiply"})
    c=g:Blend("shadow",{a=c,b="#30282A",mask=fissure,opacity=.76})
    local slab=g:Blend("slab",{a=rock,b=shoulder,mask=exposed,opacity=.46})
    local worn=g:Blend("round",{a=slab,b=core,mode="subtract",opacity=.092})
    local h=g:Levels("h",{input=worn,out_low=.116,out_high=.866})
    local pits=R.BowlPits(g,"salt",{info=info,cell_m=.03,empty=.8,radius=.28,wall=.27})
    h=g:Blend("sockets",{a=h,b=pits,mode="subtract",opacity=.067})
    local rough=g:Levels("rough",{input=rock,out_low=.94,out_high=.54})
    finish(g,c,h,rough,84,.069)
end)

local coral=Graph.Define("Coral",function(g,info)
    -- Two currents meet: the crests split and fade where the tide changes.
    local drift=g:Noise("drift",{cell_m={.86,.42},octaves=3})
    local current=R.Wobble(g,"tide",{cell_m={1.17,.66}})
    local a=R.LineFamily(g,"in",{normal={3,18}})
    local b=R.LineFamily(g,"out",{normal={-2,23}})
    local lines=g:Blend("tideLines",{a=a,b=b,mask=drift})
    local waves=g:Warp("waves",{input=lines,by=current,mode="direction",angle_deg=90,intensity_m=.148})
    local crest=g:Levels("crest",{input=waves,in_high=.49,gamma=.65})
    local grain=g:Noise("grains",{cells=466,octaves=2})
    local shoal=g:Blend("shoal",{a=crest,b=grain,opacity=.39})
    local sand=g:Blend("hollows",{a=shoal,b=drift,opacity=.35})
    local c=g:GradientMap("sand",{input=sand,stops={
        {0,"#846849"},{.24,"#BC9C72"},{.47,"#DAC090"},{.76,"#E9D7AF"},{1,"#F1E7CA"}}})
    local packed=g:Blend("packed",{a=crest,b=grain,opacity=.094})
    local h=g:Levels("ripple",{input=packed,out_low=.34,out_high=.616})
    local rough=g:Levels("wet",{input=crest,out_low=.46,out_high=.91})
    local trough=g:Levels("trough",{input=waves,in_low=.33,in_high=.08})
    local tidepool=g:Levels("tidemark",{input=drift,in_low=.34,in_high=.57,out_low=.18})
    local bank=g:Blend("bank",{a=trough,b=tidepool,mode="multiply"})
    c,h,rough=gravel(g,info,h,c,rough,bank,grain,true)
    local shells=g:FxSplat("shells",{cells=26,pattern="crescent",size=.47,jitter={.1,1.5},
        amplitude={-.74,1.34},blend="max"})
    local shell=g:Blend("strand",{a=shells,b=bank,mode="multiply"})
    c=g:Blend("nacre",{a=c,b="#FFF3DD",mask=shell})
    h=g:Blend("shell",{a=h,b=shell,mode="add",opacity=.24})
    finish(g,c,h,rough,29,.028)
end)

return {
    {graph=loam,seed=439,tile=tile,size=1024},
    {graph=slate,seed=672,tile=tile,size=1024},
    {graph=coral,seed=253,tile=tile,size=1024},
    {graph=clay,seed=173,tile=tile,size=1024},
}
