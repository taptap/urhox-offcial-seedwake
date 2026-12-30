-- Builder's plates and analogue pressure dials, printed at the shipyard.
local DA=require "urhox-libs/Rendering/DecalAtlas"
local P=require "Game.Interface.Pen"
---@type table<string,any>
local data=require "Game.Species"
local V,Q=Vector3,Quaternion
local M={}
local atlas=DA.new({size=2048})
M.atlas=atlas
local function stamp(c,key)
    local ground=key=="Sailhart" and P.slate or key=="Caiman" and P.ocean or P.oxide
    P.band(c,6,9,500,238,ground,255,68)
    P.box(c,19,22,474,212,P.amber,239,6,56)
    for _,x in ipairs({69,443}) do
        P.kite(c,x,128,21,34,P.amber)
        P.dot(c,x,128,8,ground)
        P.dot(c,x,67,6,P.amber)
        P.dot(c,x,189,6,P.amber)
    end
    if key=="Sailhart" then P.crest(c,256,128,181,P.sand)
    elseif key=="Caiman" then P.capsule(c,256,128,141,P.aqua)
    else
        for _,x in ipairs({197,315}) do P.kite(c,x,128,50,76,P.amber,255,18) end
    end
end

local function manometer(c,i)
    local pigment=({{160,86,21},{15,85,101},P.oxide})[i]
    P.dot(c,256,128,124,pigment)
    P.arc(c,256,128,108,0,math.pi*2,P.amber,255,6)
    for j=-10,10 do
        local angle=j*.218-1.57
        local r=j%5==0 and 63 or 82
        P.line(c,256+r*math.cos(angle),128+r*math.sin(angle),256+98*math.cos(angle),128+98*math.sin(angle),P.sand,255,6)
    end
    P.line(c,256,128,192,94,P.foam,255,12)
    P.dot(c,256,128,18,P.amber)
    for _,x in ipairs({65,447}) do
        P.kite(c,x,128,48,18,pigment)
        for k=1,i do P.dot(c,x+24*(k-(i+1)/2),182,9,pigment) end
    end
end

local function scorch(c,w,h)
    local seed=10547
    local function rand()
        seed=seed*48271%2147483647
        return seed/2147483647
    end
    local x,y=.5*w,.5*h
    local coal=nvgRGBA(23,17,14,252)
    for j=1,2 do
        nvgBeginPath(c)
        for k=0,174 do
            local a=k*.035904
            local r=(.139+.121*rand()+.089*math.sin(a*7)^2)*w*(1.25-j*.19)
            local u,v=x+math.cos(a)*r,y+math.sin(a)*r
            if k==0 then nvgMoveTo(c,u,v) else nvgLineTo(c,u,v) end
        end
        nvgClosePath(c)
        nvgFillColor(c,j==1 and nvgRGBA(58,37,23,223) or coal)
        nvgFill(c)
    end
    for k=1,1270 do
        local a=rand()*math.pi*2
        local r=(.072+.408*rand())*w
        local co,si=math.cos(a),math.sin(a)
        nvgBeginPath(c)
        nvgMoveTo(c,x+co*r,y+si*r)
        local k2=math.min(.489*w,r+rand()^4*w*.277)
        nvgLineTo(c,x+co*k2,y+si*k2)
        nvgLineTo(c,x+co*r+rand()*8,y+si*r+rand()*3)
        nvgClosePath(c)
        nvgFillColor(c,rand()>.29 and coal or nvgRGBA(87,59,35,245))
        nvgFill(c)
    end
end

---@type table<string,Model>
local meshes={}
function M.prepare()
    local keys={"Sailhart","Caiman","Pursuer","K1","K2","K3","Impact"}
    for _,key in ipairs({"Sailhart","Caiman","Pursuer"}) do
        atlas:Add(key,512,256,function(c) stamp(c,key) end,{distress=.047,seed=11})
    end
    for i=1,3 do
        atlas:Add("K"..i,512,256,function(c) manometer(c,i) end,{distress=.041+i*.022,seed=6+i})
    end
    atlas:Add("Impact",768,768,scorch,{distress=.163,roughness=.94})
    atlas:Bake()
    for _,key in ipairs(keys) do
        meshes[key]=atlas:MapUV(atlas:Plane(key,1),key):ToModel()
    end
    M.ink=atlas:CreateSharedMaterial()
end
---@param n Node
function M.print(n,key,pos,rot,h,limit)
    local plane=n:CreateChild("Transfer",LOCAL)
    plane.position=pos
    plane.rotation=rot
    plane.scale=V.ONE*h
    local sm=plane:CreateComponent("StaticModel",LOCAL)
    sm.model=meshes[key]
    sm.material=M.ink
    sm.castShadows=false
    sm.drawDistance=limit or 97
    sm.viewMask=1
    return plane
end

---@param n Node
function M.clad(n,key)
    local spec=data[key]
    for i,v in ipairs(spec.plates) do
        M.print(n:GetChild("Plate"..i,true),key=="Keeper" and "K"..i or key,V(0,.081,.154)*v[4],Q(180,V.UP),.243*v[4],67)
    end
end
return M
