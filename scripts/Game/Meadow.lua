-- Region-local GPU grass. No spawning on the sea or on the footprint of the causeway.
local V=Vector2
local Brush=require "Game.Brush"
---@type BrushField
local bank
---@type BrushField
local reef
local M={count=0}
---@type Material
local skipper
---@type Material[]
local canopy={}
---@type table<number,GrassField[]>
local active={}
---@type table<GrassField,table>
local kinds={}
---@type table<number,Vector3>
local positions={}
---@type table<number,number>
local radii={}
---@type number|nil
local lastWind
-- Distances of the current quality level, as a share of the authored ones.
local shape,spread=1.,1.
-- The two western regions also have dense path-only layers. They retain the
-- same interactors and trample history as the surrounding grass.
local function layer(x,z,trail)
    local slot=(trail and 4 or (x-3)*2)+(z-2)
    return 1<<(slot+8)
end
---@class SeedCell
---@field x number
---@field z number
---@field box BoundingBox
---@class SeedPatch
---@field cells SeedCell[]
---@field minX number
---@field maxX number
---@field minZ number
---@field maxZ number
---@type table<number,SeedPatch>
local coverage={}
local plants={
    {"Rush",263,V(.223,.743),V(.0029,.0074),.362,1.33,0,0},
    {"Scarlet",134,V(1.13,1.54),V(.0097,.019),.614,1.082,0,0},
    {"Poppy",13,V(.47,.79),V(.0049,.0079),1.34,.46,.044,6},
    {"Wisp",18,V(.37,.72),V(.0037,.0062),.84,.52,.029,8},
    {"Clover",109,V(.033,.115),V(.0018,.0033),.15,1.14,.014,3},
    {"Rush",886,V(.051,.149),V(.0012,.0031),.097,1.96,0,0},
}
local function reach(g,groundCover,idx)
    g.viewDistance=(groundCover and (idx==5 and 45 or 40) or 110)*(.4+.6*spread)
    g.lodDistance=17*shape
    g.farLodDistance=(groundCover and 32 or 44)*shape
    g.densityFalloffDistance=(groundCover and 17 or 26)*spread
end
---@param region WorldTerrainRegion
local function attach(region)
    local n=region.node
    local r=region.region
    if (r.x~=3 and r.x~=4) or (r.y~=2 and r.y~=3) or active[n.ID] then return end
    local name=string.format("Textures/Habitat/Meadow%d%d.png",r.x,r.y)
    local texture=assert(cache:GetResource("Texture2D",name),name)
    ---@type GrassField[]
    local fields={}
    active[n.ID]=fields
    -- The new region has no slots yet, even if the rider has not moved.
    positions,radii,lastWind={},{},nil
    -- Smaller initial fields trigger earlier buffer growth on the fixed Web heap.
    local web=GetPlatform()=="Web"
    for idx,def in ipairs(plants) do
        local carpet=idx>4
        if r.x==3 or (idx~=2 and not carpet) then
            local g=n:CreateComponent("GrassField",LOCAL)
            g.viewMask=layer(r.x,r.y,idx==2 or carpet)
            assert(g.supported,"GPU grass unsupported")
            if def[7]>0 then
                g.plantType=GRASS_PLANT_FLOWER
                g.flowerSize=def[7]
                g.flowerCup=carpet and .159 or idx==3 and .48 or .27
                g.petalCount=def[8]
            end
            g.material=assert(cache:GetResource("Material","Materials/"..def[1]..".xml"))
            local mask=idx==2 and "Carmine" or "Sward"
            local control=string.format("Textures/Habitat/%s%d%d.png",mask,r.x,r.y)
            local sward=assert(cache:GetResource("Texture2D",control),control)
            -- The carpet takes density from Sward.b and follows the same
            -- worn-down height on R as the taller grasses.
            g.densityMap=carpet and sward or texture
            g.controlMap=sward
            g.densityChannel=carpet and 2 or idx-1
            g.densityRange=carpet and (def[7]>0 and V(.41,.94) or V(.067,.71))
                or idx==1 and V(.387,.789) or V(.035,.953)
            g.density=def[2]
            g.bladeHeight=def[3]
            g.bladeWidth=def[4]
            g.lean=def[6]
            g.clumpSize=def[5]
            g.clumpPointing=idx==2 and .64 or .87
            -- Keep the flowers just above the leaves, even on the high side of a clump.
            g.clumpHeightVariation=idx>2 and .207 or idx==2 and .318 or .407
            g.maxSlope=47
            -- Keep the full curved mesh at original density throughout the near band.
            reach(g,carpet and not web,idx)
            g.windDirection=V(.85,-.53)
            g.gustSize=8.3
            g.windSpeed=3.74
            g.windStrength=.394
            g.flutter=idx>2 and .22 or .37
            g.castShadows=true
            g.shadowDistance=29
            g.trampleRecoveryTime=7
            g.trampleAreaSize=73
            g.interactionStrength=1.81
            fields[#fields+1]=g
            kinds[g]={carpet and not web,idx}
            M.count=M.count+1
        end
    end
end

-- See Quality.lua.
function M.detail(finer,wider)
    shape,spread=finer,wider
    for g,kind in pairs(kinds) do reach(g,kind[1],kind[2]) end
end

---@param scene Scene
function M.init(scene)
    local function material(k)
        return assert(cache:GetResource("Material","Materials/"..k..".xml"))
    end
    skipper=material("Mariposa")
    bank=Brush.new({material("Marsh"),material("Tidegrass"),material("Rosette"),material("Heliconia")})
    reef=Brush.new({material("Ribbon")})
    for i,k in ipairs({"Verdure","Frond"}) do
        canopy[i]=material(k)
    end
    SubscribeToEvent(scene,"NodeAdded",function(_,data)
        local node=data["Node"]:GetPtr("Node")
        if node then
            for _,r in ipairs(node:GetComponents("WorldTerrainRegion",true)) do attach(r) end
        end
    end)
    SubscribeToEvent(scene,"NodeRemoved",function(_,data)
        local node=data["Node"]:GetPtr("Node")
        if node and active[node.ID] then
            for _,g in ipairs(active[node.ID]) do kinds[g]=nil end
            M.count=M.count-#active[node.ID]
            active[node.ID]=nil
        end
    end)
end
-- Reject distant patches using the same radius as the individual cell test.
local cellRange=132
local function indexPatch(cells)
    local x0,x1,z0,z1=math.huge,-math.huge,math.huge,-math.huge
    for _,cell in ipairs(cells) do
        x0,x1=math.min(x0,cell.x),math.max(x1,cell.x)
        z0,z1=math.min(z0,cell.z),math.max(z1,cell.z)
    end
    return {cells=cells,minX=x0-cellRange,maxX=x1+cellRange,minZ=z0-cellRange,maxZ=z1+cellRange}
end
---@param scene Scene
function M.readBounds(scene)
    local coast=scene:GetChild("Caldera")
    for i=3,4 do
        for j=2,3 do
            local data=coast:GetVar(string.format("Meadow%d%d",i,j)):GetString()
            assert(#data==64,"Missing grass bounds in baked world")
            ---@type SeedCell[]
            local list={}
            ---@type SeedCell[]
            local trail={}
            for row=0,15 do
                local flags=tonumber(data:sub(row*4+1,row*4+4),16) or 0
                for col=0,15 do
                    if flags&(1<<col)~=0 then
                        local x=(i-4)*256+col*16+8
                        local z=(j-3)*256-row*16-8
                        -- 8 m cell half extent, plus 6 m for bilinear sampling, stems, lean and gusts.
                        local box=BoundingBox(Vector3(x-14,-32,z-14),Vector3(x+14,188,z+14))
                        local cell={x=x,z=z,box=box}
                        list[#list+1]=cell
                        -- Habitat.flowers verifies the trail envelope before writing the maps.
                        if i==3 and x>-80 and z>-320 and z< -112 then trail[#trail+1]=cell end
                    end
                end
            end
            coverage[layer(i,j,false)]=indexPatch(list)
            if i==3 then coverage[layer(i,j,true)]=indexPatch(trail) end
        end
    end
end

---@param patch SeedPatch
---@param x number
---@param z number
---@param view Frustum
local function intersects(patch,x,z,view)
    if x<patch.minX or x>patch.maxX or z<patch.minZ or z>patch.maxZ then return false end
    local cells=patch.cells
    for i,cell in ipairs(cells) do
        local dx,dz=x-cell.x,z-cell.z
        local r=dx*dx+dz*dz
        -- The padded cell radius is <20 m. Always admit the full trample area
        -- and potential shadow casters (29 m), even behind the camera.
        if r<76*76 or (r<cellRange*cellRange and view:IsInside(cell.box)~=OUTSIDE) then
            -- Test the last hit first next time, never reuse an old visibility result.
            if i>1 then cells[1],cells[i]=cell,cells[1] end
            return true
        end
    end
    return false
end

---@param camera Camera
function M.cull(camera)
    local p=camera.node.worldPosition
    local mask=math.floor(camera.viewMask)
    local view=camera.frustum
    for bit,patch in pairs(coverage) do
        -- No blade shows from below the waves.
        if p.y>-3. and intersects(patch,p.x,p.z,view) then mask=mask|bit else mask=mask&(~bit) end
    end
    if mask~=camera.viewMask then camera.viewMask=mask end
end

---@param scene Scene
function M.refresh(scene)
    for _,r in ipairs(scene:GetComponents("WorldTerrainRegion",true)) do attach(r) end
end

---@param slot integer
---@param p Vector3
local function trample(slot,p,radius)
    local last=positions[slot]
    if radii[slot]==radius and (radius==0 or (last.x==p.x and last.y==p.y and last.z==p.z)) then return end
    positions[slot],radii[slot]=p,radius
    for _,fields in pairs(active) do
        for _,g in ipairs(fields) do g:SetInteractor(slot,p,radius) end
    end
end

-- Sample after the mount, the swimmer and the rider have all settled. The
-- root of a pitched dive is not the waist, and the saddle is not a footfall.
---@param hero ExpeditionPose
---@param herd WildMachine[]
function M.brush(dt,hero,herd)
    local actor,b=hero.actor,hero.bones
    local p=actor.worldPosition
    local walking=actor.enabled and hero.state~="Saddle" and hero.state~="Dive"
    local diver=Vector4.ZERO
    local pass=walking and p or herd[1].node.worldPosition
    skipper:SetShaderParameter("pathfinder",Variant(Vector4(pass.x,pass.y,pass.z,.792)))
    trample(0,p,walking and .68 or 0.)
    trample(3,b.AnkleL.worldPosition,walking and .38 or 0.)
    trample(4,b.AnkleR.worldPosition,walking and .38 or 0.)
    if walking then
        bank:touch("walker",p+Vector3.UP*.43,1.36,1.29,1.55)
        bank:touch("left",b.AnkleL.worldPosition,.49,.47,.74)
        bank:touch("right",b.AnkleR.worldPosition,.49,.47,.74)
    elseif actor.enabled and hero.state=="Dive" then
        local waist=actor:LocalToWorld(Vector3(0,.918,.032))
        diver=Vector4(waist.x,waist.y,waist.z,1.)
        reef:touch("swimmer",waist,1.96,1.06,2.54)
        reef:touch("left",b.HandL.worldPosition,1.13,.39,1.36)
        reef:touch("right",b.HandR.worldPosition,1.13,.39,1.36)
        reef:touch("kick",(b.AnkleL.worldPosition+b.AnkleR.worldPosition)*.5,1.22,.43,1.75)
    end
    reef.materials[1]:SetShaderParameter("diver",Variant(diver))
    for _,a in ipairs(herd) do
        local moving=a.node.enabled and not a.defeated and not a.wreck
        if a.kind=="Sailhart" or a.kind=="Pursuer" then
            local feet=a.node.worldPosition+Vector3.UP*.28
            trample(a.slot,feet,moving and (a.kind=="Sailhart" and 1.176 or 1.24) or 0.)
            if moving then bank:touch(a.kind,feet,1.59,1.24,1.62) end
            if a.kind=="Sailhart" then
                local bite=moving and a.activity=="graze" and a.weight or 0.
                local muzzle=bite>0. and a:cuePoint("graze") or feet
                trample(5,muzzle,bite*1.06)
                if bite>.5 then bank:touch("graze",muzzle,1.28,1.14,.95) end
            end
        elseif moving and a.kind=="Caiman" then
            reef:touch("ray",a.bone.Hull.worldPosition,2.22,1.16,2.82)
            reef:touch("port",a.bone.Paddle1:LocalToWorld(Vector3(-1.6,.2,.1)),1.63,.91,2.37)
            reef:touch("starboard",a.bone.Paddle2:LocalToWorld(Vector3(1.6,.2,.1)),1.63,.91,2.37)
        end
    end
    bank:advance(dt)
    reef:advance(dt)
end

---@param p Vector3
function M.cover(p)
    if p.z> -120 or p.z< -320 or p.x>0 then return false end
    for _,a in ipairs({{-31,-239,5.7,10},{-36,-230,6.5,11},{-24,-225,4.5,7.2},{-40,-249,11.2,6.5},
        {-14,-211,6.1,9.7},{-52,-223,7.4,13},{-27,-195,5,7},{-35,-168,7,15},
        {-48,-181,8,5},{-19,-258,4,7},{-11,-151,3.,8.}}) do
        if ((p.x-a[1])/a[3])^2+((p.z-a[2])/a[4])^2<.89 then return true end
    end
    return false
end
function M.wind(intensity)
    if intensity==lastWind then return end
    lastWind=intensity
    local rain=Variant(intensity)
    skipper:SetShaderParameter("rain",rain)
    for _,m in ipairs(bank.materials) do m:SetShaderParameter("rain",rain) end
    for _,m in ipairs(canopy) do m:SetShaderParameter("rain",rain) end
    for _,fields in pairs(active) do
        for _,g in ipairs(fields) do
            g.windSpeed=3.74+intensity*4.52
            g.windStrength=.394+intensity*.828
        end
    end
end
return M
