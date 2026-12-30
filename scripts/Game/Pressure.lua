-- One wind reading at the cape, two signal sails, three discharge valves.
local V,Q=Vector3,Quaternion
local cos,min,max=math.cos,math.min,math.max
local Meadow=require "Game.Meadow"
local lens=require("Game.Links").lens
local sites={V(-26,2.09,185),V(-36,2.09,196),V(-16,2.09,202)}
-- Put both echoes on the dry side of the steam perimeter, within sight of the wheel.
local west=V(-32,2.031,190.2)
local east={V(-22.3,2.031,195.8),V(-18.1,2.031,194.2),V(-13.9,2.031,195.8)}
local amber,cyan=Color(1,.366,.061),Color(.094,.84,1.)
local function ease(x)
    local t=min(1,max(0,x))
    return t*t*(3.-2.*t)
end

---@class DockValve
---@field center Vector3
---@field base Node
---@field wheel Node
---@field indicator Node
---@field lamp Light
---@field opened boolean
---@field lift number
---@field badge Node|nil
---@field flood number|nil

---@class TidePlate
---@field at Vector3
---@field radius number
---@field glass StaticModel
---@field seed Node
---@field light Light
---@field charge number
---@field flight number

---@class Pressure
---@field valves DockValve[]
---@field wakes Node[]
---@field plates TidePlate[][]
---@field contact TidePlate|nil
---@field leading TidePlate|nil
---@field steps integer
---@field wind number
---@field count integer
---@field pending integer
---@field lead integer
---@field last Vector3|nil
---@field wetPass Material
local B={}
B.__index=B
B.radius=4.6

---@param scene Scene
function B.new(scene)
    local self=setmetatable({wakes={},valves={},plates={},steps=0,wind=0.,count=0,pending=0,lead=2},B)
    local wake=assert(cache:GetResource("XMLFile","Prefabs/Breakwind.prefab"))
    for i=1,2 do
        local n=scene:InstantiateXML(wake:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL)
        local mesh=n:GetComponent("StaticModel")
        mesh.material=mesh.material:Clone()
        mesh.material:SetShaderParameter("handed",Variant(i==1 and -1. or 1.))
        n.enabled=false
        self.wakes[i]=n
    end
    return self
end

---@param g ArkSession
function B:prime(g)
    if #self.valves>0 then return end
    self.wetPass=g.weather.wetPass
    self.lead=g.dial.first==2 and 3 or 2
    local spec=assert(cache:GetResource("XMLFile","Prefabs/Capstan.prefab"))
    for i,center in ipairs(sites) do
        local base=g.scene:InstantiateXML(spec:GetRoot(),center,Q.IDENTITY,LOCAL)
        local wheel=base:GetChild("Handwheel")
        local indicator=wheel:GetChild("PilotLight")
        indicator.enabled=false
        -- The wheel stands above the collider of its base, and higher still once open. Keep
        -- the camera out of it. Sight lines and arrows pass between the spokes.
        local guard=wheel:CreateComponent("RigidBody",LOCAL)
        guard:SetCollisionLayerAndMask(lens,lens)
        wheel:CreateComponent("CollisionShape",LOCAL):SetCylinder(1.5,.5,V.UP*1.26)
        -- The handwheel pivot is flush with the wet floor. Light the dial from
        -- its lens instead, including during the amber cue before it opens.
        local socket=wheel:CreateChild("LensLight",LOCAL)
        socket.position=indicator.position+V.UP*.41
        local lamp=socket:CreateComponent("Light",LOCAL)
        lamp.lightType=LIGHT_POINT
        lamp.color=amber
        lamp.range=4.75
        if GetPlatform()=="Windows" then
            lamp.punctualLight=false
            lamp.radius,lamp.softRadius=.33,.18
        end
        lamp.volumetricFogIntensity=.16
        self.valves[i]={center=center,base=base,wheel=wheel,indicator=indicator,lamp=lamp,opened=false,lift=0.}
    end
    local sounder=assert(cache:GetResource("XMLFile","Prefabs/Sounder.prefab"))
    for i=2,3 do
        local valve=self.valves[i]
        local radius=i==2 and 2.03 or 1.71
        self.plates[i]={}
        for k,at in ipairs(i==2 and {west} or east) do
            local lid=g.scene:InstantiateXML(sounder:GetRoot(),at,Q.IDENTITY,LOCAL)
            valve.base:AddChild(lid)
            lid.name="Tread"..k
            -- The radial floor lights rise 75 mm above the slab. Keep the glass above them.
            lid:SetWorldTransform(at+V.UP*.027,Q.IDENTITY,V(radius,1.,radius))
            local seed=g.network:spark()
            valve.base:AddChild(seed)
            seed.name="Drop"..i..k
            local light=seed:CreateComponent("Light",LOCAL)
            light.lightType=LIGHT_POINT
            light.range,light.radius,light.volumetricFogIntensity=3.4,.24,.18
            self.plates[i][k]={at=at,radius=radius,glass=lid:GetComponent("StaticModel"),
                seed=seed,light=light,charge=0.,flight=0.}
        end
    end
end

---@param keeper WildMachine
function B:signal(keeper,i)
    local socket=keeper.bone["Plate"..i]
    local indicator=self.valves[i].indicator:Clone(LOCAL)
    socket:AddChild(indicator)
    local scale=keeper.spec.plates[i][4]
    indicator.position=V(0,.076,.16)*scale
    indicator.rotation=Q.IDENTITY
    indicator.scale=V.ONE*(scale*.92)
    indicator.enabled=true
    return indicator
end

function B:save() return {count=self.count} end
-- Valves open in a fixed order, so their number is enough. Call after prime.
function B:load(g,data)
    for _=1,data.count or 0 do
        local i=self:nextValve()
        local v=self.valves[i]
        v.opened,v.indicator.enabled,v.lift=true,true,1.
        v.badge=self:signal(g.herd[3],i)
        v.lamp.color=cyan
        for _,plate in ipairs(self.plates[i] or {}) do plate.charge,plate.flight=1.,1. end
        if i==3 then
            self.steps=3
            g.duel.severed={true,true,true}
        end
        self.count=self.count+1
    end
end

function B:clear()
    for i,v in ipairs(self.valves) do
        self.wetPass:SetShaderParameter("spill"..i,Variant(Vector4(0,0,0,0)))
        v.base:Remove()
        if v.badge then v.badge:Remove() end
    end
    for _,wake in ipairs(self.wakes) do wake.enabled=false end
    self.plates,self.steps,self.contact,self.leading={},0,nil,nil
    self.valves,self.last,self.pending,self.count,self.wind={},nil,0,0,0.
end

---@param g ArkSession
---@param q Vector3
function B:sample(g,q)
    local prev=self.last
    self.last=q
    if not prev or g.player.submerged or not g.player.walk.onGround or not Meadow.cover(q) then return end
    local step=math.sqrt((q.x-prev.x)^2+(q.z-prev.z)^2)
    if step>1.5 then return end
    local before=math.floor(self.wind*5)
    self.wind=min(1.,self.wind+step/4.8)
    if math.floor(self.wind*5)>before then
        g.fx:burst("Winnow",q+V.UP*.74,.93)
        if g.sound then g.sound:emit("reed",q,.39,.85+.11*before) end
    end
end

-- The first surveyed channel is upstream. Drain its side before the other.
function B:nextValve()
    if self.count==0 then return 1 end
    return self.count==1 and self.lead or 5-self.lead
end

---@param q Vector3
function B:nextPlate(i,q)
    local pick,dist,score=self.plates[i][1],math.huge,math.huge
    for _,plate in ipairs(self.plates[i]) do
        local gap=(plate.at-q).length
        local rank=gap-(plate==self.leading and .35 or 0.)
        if plate.charge<1 and rank<score then pick,dist,score=plate,gap,rank end
    end
    self.leading=pick
    return pick,dist
end

---@param g ArkSession
---@param c ArkCommand
function B:operate(g,c,dt)
    local p=g.player
    if self.pending~=0 or p.submerged then return end
    local w=g.sentries[3]
    local i=self:nextValve()
    local q=p:point()
    local gap=(self.valves[i].center-q).length
    if i==1 then
        if g.signals:countPair("valve")<2 or gap>4.6 then return end
        g:feedback("engage",self.valves[i].center+V.UP*1.39)
    else
        local plate,dist=self:nextPlate(i,q)
        if not p.walk.onGround or p.jumping or dist>plate.radius then return end
        if i==2 then
            if c.x~=0 or c.z~=0 or p.speed>.65 or not g.hero.carry.blocking then return end
            plate.charge=min(1.,plate.charge+dt/.94)
            if plate.charge<1 then return end
        else
            local cut=false
            for k,item in ipairs(self.plates[i]) do
                if item==plate and g.duel.severed[k] then cut=true break end
            end
            if not cut then return end
            plate.charge=1.
            self.steps=self.steps+1
        end
        g.fx:disc(plate.at+V.UP*.09,V(.14,1.4,1.87),plate.radius*1.5,.6)
        g.fx:flash(plate.at+V.UP*.74,false,4.6,7.2,.55)
        g:feedback("engage",plate.at+V.UP*.29)
        if g.sound then g.sound:emit("spring",plate.at,.5,i==2 and .8 or .82+.18*self.steps) end
        g.report("VH/TREAD side="..i.." at="..plate.at:ToString())
        if i==3 and self.steps<3 then return end
        self.contact=plate
    end
    self.pending=i
    g.journey.visible=0.
    w.aimAt=self.valves[i].center
    w.stage=1.32
    w.winding,w.freeze=w.stage,0.
    g:effect("windup",w.animal.node.worldPosition,V.UP,3)
    g.report("VH/PRESSURE valve="..i.." gap="..gap)
end

-- Recalling during a stroke releases only its last contact. Lit neighbours stay lit.
function B:cancel()
    if self.contact then self.contact.charge=0. end
    if self.pending==3 then self.steps=self.steps-1 end
    self.pending,self.contact=0,nil
end

---@param q Vector3
function B:outside(q)
    local d=q-self.valves[self.pending].center
    return d.x*d.x+d.z*d.z>=B.radius^2
end

---@param g ArkSession
function B:discharge(g)
    local i=self.pending
    local v=self.valves[i]
    self.pending,self.contact=0,nil
    v.flood=0.
    local at=v.center+V.UP*.37
    g.fx:burst("Relief",at,1.)
    g.fx:flash(at+V.UP*.8,false,7.2,8.9,.61)
    g.fx:disc(v.center+V.UP*.046,V(.17,.84,1.24),B.radius/.88,.76)
    if g.sound then
        g.sound:emit("plunge",at,1.13,.72)
        g.sound:emit("clang",at,.75,.83,.096)
    end
    self.count=self.count+1
    v.opened,v.indicator.enabled=true,true
    v.badge=self:signal(g.herd[3],i)
    v.lamp.color=cyan
    g:feedback("resolve",at)
    if g.sound then g.sound:emit("sounding",at,.48,.78+self.count*.17,.31) end
    g.journey:notify({"toast.vent","valve."..i,self.count},2.35)
    g.report("VH/VENT valve="..i.." count="..self.count)
end

---@param g ArkSession
function B:deck(g,dt)
    local t=g.age
    for i=2,3 do
        local v=self.valves[i]
        local active=not v.opened and self:nextValve()==i
        for k,pad in ipairs(self.plates[i]) do
            local lit=pad.charge==1
            pad.flight=lit and min(1.,pad.flight+dt/.74) or 0.
            pad.glass:SetInstanceShaderParameter("tide",Vector4(t,i==2 and 0 or k,pad.charge,active and pad.flight or 1.))
            pad.seed.enabled=active and pad.flight<1
            if pad.seed.enabled then
                local beat=cos(4.7*t-k*1.7)
                local u=ease(pad.flight)
                local a=pad.at+V.UP*(.72+beat*.13+pad.charge*.42)
                if i==2 then
                    local angle=66*t+240*pad.charge
                    a=a+Q(angle,V.UP)*V.RIGHT*1.55
                end
                local pos=a:Lerp(v.center+V.UP*1.5,u)+V.UP*(u*(1-u)*7.2)
                local bank=Q(8*beat+56*u,24*cos(t*2.3+k),13*beat+(v.center.x-a.x)*6*u)
                pad.seed:SetWorldTransform(pos,bank,.21+.042*pad.charge+.018*beat)
                pad.light.color=lit and cyan or amber
                pad.light.brightness=2.4+.72*beat+2.46*pad.charge
            end
            g.fx:loop(pad.seed.name,pad.seed.worldPosition,pad.seed.enabled and (i==2 or lit),"Relay")
        end
    end
end

---@param g ArkSession
function B:update(g,dt)
    local j,w=g.journey,g.sentries[3]
    if j.step==12 or j.step==13 and j.timer==0 then self:deck(g,dt) end
    local pumping=self.pending~=0
    local charge=pumping and (1.-w.winding/w.stage) or 0.
    local phase=pumping and charge or j.step==3 and j.timer/1.54 or j.gust
    for i,v in ipairs(self.valves) do
        local active=self.pending==i
        local target=v.opened and 1. or active and .78*ease(charge*1.31) or 0.
        v.lift=v.lift+(target-v.lift)*(1.-math.exp(-dt*9.))
        v.wheel.position=V.UP*(v.lift*.47)
        v.wheel.rotation=Q(760*v.lift,V.UP)
        v.lamp.enabled=v.opened or i==self:nextValve()
        v.lamp.brightness=v.opened and 1.35 or active and 2.8+charge*1.76 or 1.62+.88*cos(g.age*4.37)
        if v.flood then
            local t=v.flood+dt
            local at=v.center
            self.wetPass:SetShaderParameter("spill"..i,Variant(Vector4(at.x,at.y,at.z,min(12.,t))))
            v.flood=t<12. and t or nil
        end
    end
    for i,n in ipairs(self.wakes) do
        n.enabled=phase>0 and phase<1
        local contact=V.ZERO
        if n.enabled then
            local side=i==1 and -1 or 1
            local source,dest
            if pumping then
                source=w.animal.bone.Hull:LocalToWorld(V(1.39*side,.014,2.01))
                local wheel=self.valves[self.pending].wheel
                dest=wheel.worldPosition+V.UP*1.22+w.animal.node.worldRight*(.62*side)
                contact=dest
            else
                local sail=g.herd[1].bone[i==1 and "PinnaL" or "PinnaR"]
                local tip=sail:LocalToWorld(g.herd[1].spec.sailTip(side))
                if j.step==3 then source,dest=g.hero.bones.HandR.worldPosition,tip
                else source,dest=tip,g.damage.lock:LocalToWorld(V(0,2.65,-1.24)) end
            end
            n.position=source
            local ink=n:GetComponent("StaticModel").material
            ink:SetShaderParameter("span",Variant(dest-source))
            ink:SetShaderParameter("clock_s",Variant(g.age))
            ink:SetShaderParameter("phase",Variant(phase))
            ink:SetShaderParameter("hydraulic",Variant(pumping and 1. or 0.))
            ink:SetShaderParameter("hoist",Variant(j.gust>0 and 1. or 0.))
        end
        g.fx:loop("Wheel"..i,contact,pumping and charge>.376 and charge<1.,"Backwash")
    end
end
return B
