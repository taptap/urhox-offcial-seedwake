-- Cascade resources are immutable. Moving emitters live under their own nodes, so a
-- shower drifts in world space and the simulation can finish when the explorer dives.
local V,Q,C=Vector3,Quaternion,Color
local Ink=require "Game.InkStroke"
local Pressure=require "Game.Pressure"
local Links=require "Game.Links"
local Swell=require "Game.Swell"
local max,min=math.max,math.min
local function mat(name) return assert(cache:GetResource("Material","Materials/"..name..".xml")) end

---@class SurgeLight
---@field bulb Light
---@field age number
---@field length number
---@field strength number

---@class SurgeDisc
---@field node Node
---@field ink Material|nil
---@field brush number|nil
---@field load number|nil
---@field time number
---@field radius number
---@field length number

---@class ArkSurge
---@field scene Scene
---@field storm ArkWeather
---@field effects table<string,CascadeParticleSystem>
---@field active table<string,CascadeParticleSystemInstance>
---@field flashes SurgeLight[]
---@field rings SurgeDisc[]
---@field plane Model
---@field cursor Node
---@field warn Material
---@field shoal Material
---@field power number|nil
---@field justSent boolean|nil
---@field arrow boolean
---@field trail Node
---@field tip Node
---@field send Vector3
---@field destination Vector3
---@field duration number
---@field time number
---@field age number
---@field births number
---@field breath number
---@field planted boolean[]
---@field soakedUntil number
---@field hemUntil number
---@field marks Vector4[]
---@field smear Vector3|nil
local S={}
S.__index=S

---@param n Node
---@param model Model
---@param material Material
local function glyph(n,model,material)
    local m=n:CreateComponent("StaticModel",LOCAL)
    m.model=model
    m.material=material
    m.viewMask=1
    m.castShadows=false
    m.drawDistance=114
    return m
end

---@param scene Scene
---@param w ArkWeather
---@param arrow? Node
function S.new(scene,w,arrow)
    local plane=PlaneGeometry(2,2,1,1):ToModel()
    local cursor=scene:CreateChild("Fault",LOCAL)
    cursor.rotation=Q(90,V.RIGHT)
    local warn=mat("Warning")
    glyph(cursor,plane,warn)
    cursor.enabled=false
    local ray=arrow and Ink.new(scene,plane,"ArrowStroke") or scene:CreateChild("LightChord",LOCAL)
    local tip=arrow or scene:CreateChild("Photon",LOCAL)
    if not arrow then glyph(ray,CylinderGeometry(.019,.0027,1,9):ToModel(),mat("Beam")) end
    if not arrow then glyph(tip,OctahedronGeometry(.098,1):Scale(.66,2.78,.66):ToModel(),mat("Gold")) end
    ray.enabled=false
    tip:SetDeepEnabled(false)
    local self=setmetatable({
        scene=scene,storm=w,effects={},active={},flashes={},rings={},plane=plane,cursor=cursor,warn=warn,shoal=mat("Shoal"),
        trail=ray,tip=tip,arrow=arrow~=nil,send=V.ZERO,destination=V.ZERO,age=0.,duration=0.,time=0.,
        births=0,breath=0.,planted={false,false},soakedUntil=0.,hemUntil=0.,marks={}
    },S)
    for _,name in ipairs({"Blowout","Crack","Hiss","Spray","Rush","Wash","Gills","Noctiluca","Splice","Charge","Sand",
        "Winnow","Relief","Sounding","Backwash","Scuff","Skid","Undertow","Slip","Footfall","Runoff","Slipway","Relay","InkSpatter"}) do
        self.effects[name]=assert(cache:GetResource("CascadeParticleSystem","Effects/"..name..".effect"),name)
    end
    return self
end

---@param p Vector3
function S:burst(key,p,scale)
    self.births=self.births+1
    return assert(CascadeParticle.SpawnEmitterAtLocation(self.scene,self.effects[key],p,Q.IDENTITY,V.ONE*scale,
        true,CASCADE_POOL_AUTO_RELEASE),key)
end

---@param p Vector3
---@param effect? string
function S:loop(key,p,enabled,effect)
    local fx=self.active[key]
    if not enabled then
        if fx then fx:Deactivate() self.active[key]=nil end
        return
    end
    -- A recall/respawn must not draw a ribbon across the intervening scenery.
    if fx and (fx.node.position-p).length>3. then
        fx:Deactivate()
        fx=nil
    end
    if fx then fx.node.position=p
    else
        self.active[key]=self:burst(effect or key,p,1)
    end
end

---@param point Vector3
function S:flash(point,hot,size,strength,duration)
    local n=self.scene:CreateChild("Ionic",LOCAL)
    n.position=point
    local l=n:CreateComponent("Light",LOCAL)
    l.lightType=LIGHT_POINT
    l.brightness=strength
    l.color=hot and C(1,.331,.046) or C(.098,.79,1.)
    l.range=size
    l.castShadows=false
    l.volumetricFogIntensity=.531
    self.flashes[#self.flashes+1]={bulb=l,age=0.,length=duration,strength=strength}
    return l
end

---@param p Vector3
---@param normal? Vector3
function S:disc(p,color,size,duration,normal)
    local n=self.scene:CreateChild("Aftershock",LOCAL)
    n:SetWorldTransform(p,normal and Q(V.UP,normal) or Q(90,V.RIGHT))
    local ink=self.warn:Clone()
    ink:SetShaderParameter("impulse",Variant(1.0))
    ink:SetShaderParameter("spectrum",Variant(color))
    local mesh=glyph(n,self.plane,ink)
    if normal and size>8. then mesh.drawDistance=950 end
    self.rings[#self.rings+1]={node=n,ink=ink,time=0.,radius=size,length=duration}
end

-- Weapon impacts share the disc lifetime and cleanup, but never modify
-- the material or visibility of a warning, a sluice marker or a light path.
function S:imprint(at,normal,radius,duration,kind,load)
    local n=Ink.new(self.scene,self.plane,"InkBloom")
    n:SetWorldTransform(at,Q(V.FORWARD,normal))
    self.rings[#self.rings+1]={node=n,brush=kind,time=0.,radius=radius,length=duration,load=load}
end

---@param pos Vector3
---@param target Vector3
function S:play(kind,pos,target,value)
    if kind=="approach" then
        self:flash(pos,false,3.2,3.4,.42)
        self:disc(pos,V(.17,1.12,.87),1.1,.48)
    elseif kind=="engage" then
        self:flash(pos,true,2.7,4.3,.24)
        self:disc(pos,V(1.56,.82,.21),1.42,.31)
    elseif kind=="resolve" then
        self:disc(pos+V.UP*.06,V(.32,1.86,1.52),2.72,.66)
        self:burst(pos.y<0 and "Sounding" or "Splice",pos,.43)
    elseif kind=="plate" then
        self:burst("Crack",pos,.39+.39*value)
        self:flash(pos,false,7,14,.492)
    elseif kind=="tank" and pos.y<0 then
        self:burst("Crack",pos,.86)
        self:flash(pos,false,8,15,.41)
        self:disc(pos,V(.21,1.84,2.76),5.3,.49)
    elseif kind=="unfurl" then
        for side=-1,1,2 do
            local shoe=pos+V(side*2.57,-2.32,.13)
            self:burst("Splice",pos+V(side*2.36,.61,0),.92)
            self:burst("Relief",shoe,.72)
            self:flash(shoe+V.UP,true,6.4,12.61,.58)
        end
    elseif kind=="lock" or kind=="tank" then
        local seal=kind=="lock"
        self:burst("Blowout",pos,seal and 1.139 or .17+.21*value)
        local light=self:flash(pos,true,seal and 15.4 or 11,17.84,.721)
        -- The wet viaduct reflects the whole broken seal. Give its short flash
        -- a finite emitting surface. Other platforms keep their point light.
        if seal and GetPlatform()=="Windows" then
            light.punctualLight=false
            light.radius,light.softRadius=.47,.22
        end
        self:disc(pos,V(2.6,.686,.12),seal and 11.2 or 5.3*value,.543)
        if seal then self:disc(V(pos.x,12.123,pos.z),V(1.6,.617,.19),12.4,.74) end
    elseif kind=="weak" or kind=="stone" or kind=="hull" then
        self:burst("Hiss",pos,1)
    elseif kind=="release" then
        self.send,self.destination=pos,target
        self.duration,self.time,self.justSent=value,0.,true
        self.trail.enabled=false
        self.tip:SetDeepEnabled(false)
        local force=self.power or 0.
        self:flash(pos,true,1.35+.74*force,1.25+2.8*force,.119).color=C(1.,.62,.24)
    elseif kind=="splash" then
        local ocean=self.storm.ocean
        local clock=ocean:GetTime()
        local level,known=Swell.height(ocean,{},pos,clock)
        local at=known and V(pos.x,level,pos.z) or pos
        self:burst("Spray",at,1)
        self.storm.water:SetShaderParameter("entry",Variant(V(at.x,at.z,clock)))
    elseif kind=="remember" and pos.y<0 then
        self:burst("Sounding",pos,1.)
        self:flash(pos,false,7.3,13.2,1.72)
    elseif kind=="filter" then self:burst("Sounding",pos,.53)
    elseif kind=="graze" then self:burst("Winnow",pos,.38)
    elseif kind=="tap" or kind=="retap" then self:burst("Skid",pos,.57)
    elseif kind=="vent" or kind=="purge" then self:burst("Relief",pos,.81)
    elseif kind=="mount" then
        self:burst("Winnow",pos,.82)
    elseif kind=="remember" then
        self:burst("Winnow",pos,.68)
        self:flash(pos,true,3.6,3.8,1.14)
    elseif kind=="splice" then
        self:burst("Splice",pos,1)
        self:flash(pos,true,8.41,11,.72)
    elseif kind=="impact" then
        self:burst("Hiss",pos,1.69)
        self:disc(pos,V(2.94,.063,.012),value,.462)
        self:flash(pos,true,7.6,21,.28)
    elseif kind=="scan" and self.storm.scanFX then
        if pos.y<-.18 then
            self:burst("Sounding",pos-V.UP*.61,.42)
        elseif pos.z< -128.34 and self.storm.wet<.36 then
            self:burst("Winnow",pos-V(.69,.46,-.43),.81)
        end
        self:flash(pos,pos.y>=-.18 and self.storm.wet<.36,3.64,3.1,.436)
    end
end

---@param position Vector3
function S:warnAt(position,radius,progress)
    self.cursor.position=position
    self.cursor.scale=V.ONE*radius
    self.cursor.enabled=progress>=0
    self.warn:SetShaderParameter("ratio",Variant(max(0.,progress)))
    self.warn:SetShaderParameter("energy",Variant(.84+.12*math.sin(self.age*9.46)))
end

-- One more mark for attacks that cover several places at once. They all fill at
-- the same pace, so they share one material.
function S:spot()
    local n=self.scene:CreateChild("FaultSpot",LOCAL)
    n.rotation=Q(90,V.RIGHT)
    self.spotInk=self.spotInk or self.warn:Clone()
    local ink=self.spotInk
    glyph(n,self.plane,ink)
    n.enabled=false
    return {node=n,set=function(_,at,radius,progress)
        n.position,n.scale=at,V.ONE*radius
        ink:SetShaderParameter("ratio",Variant(progress))
        ink:SetShaderParameter("energy",Variant(.92))
    end}
end

function S:endShot()
    self.trail.enabled=false
    self.tip:SetDeepEnabled(false)
    self.time,self.duration,self.justSent=0.,0.,false
end

function S:flight(dt)
    if self.time<self.duration then
        local force=self.power or 0.
        if self.justSent then self.justSent=false else self.time=min(self.duration,self.time+dt) end
        local t=self.time/self.duration
        local displacement=self.destination-self.send
        local length=displacement.length
        if length>.001 then
            local axis=displacement:Normalized()
            local tip=self.send+displacement*t
            if not self.tip.enabled then self.tip:SetDeepEnabled(true) end
            if self.arrow then
                -- The brush is rolled toward the final camera in BowLight:tick.
                self.tip:SetWorldTransform(tip,Q(V.FORWARD,axis))
            else
                local span=min(length*t+.82,1.68+min(length,48.)*(.095+.12*force))
                local rot=Q(V.UP,axis)
                local width=(.84+.68*force)*(.38+.62*min(1.,length*t/5.))
                self.trail.enabled=true
                self.trail:SetWorldTransform(tip-axis*(span*.5),rot,V(width,span,width))
                self.tip:SetWorldTransform(tip,rot,.76+.53*force)
            end
        end
    elseif self.tip.enabled then self:endShot() end
end

function S:lights(dt,holdShot)
    self.age=self.age+dt
    if not holdShot then self:flight(dt) end
    for i=#self.flashes,1,-1 do
        local f=self.flashes[i]
        f.age=f.age+dt
        if f.age>=f.length then f.bulb.node:Remove() table.remove(self.flashes,i)
        else f.bulb.brightness=f.strength*(1.-f.age/f.length)^2 end
    end
    for i=#self.rings,1,-1 do
        local r=self.rings[i]
        r.time=r.time+dt
        if r.time>=r.length then r.node:Remove() table.remove(self.rings,i)
        else
            local u=r.time/r.length
            if r.brush then
                local echo=r.brush==Ink.echo
                local v=echo and max(0.,(u-.13)/.87) or u
                local radius=r.radius*(.17+.83*(1.-(1.-v)^3))
                local opacity=(echo and .86 or 1.)*min(1.,v*16.)*(1.-v*v)
                Ink.expand(r.node,radius,r.brush,v,opacity,r.load)
            else
                r.node.scale=V.ONE*(r.radius*(1.-(1.-u)^2))
                r.ink:SetShaderParameter("ratio",Variant(u))
                r.ink:SetShaderParameter("energy",Variant((1.-u)^2))
            end
        end
    end
end

---@param at Vector3
---@param eye Node
---@param pose? ExpeditionPose
function S:weather(at,eye,rain,climbing,diving,pose)
    local storm=self.storm.rainFX and rain>.143 and eye.worldPosition.y>-.16 and eye.worldPosition.z<103 and at.z<103 and at.y> -1.7
    local f=eye.worldDirection
    local delta=V(f.x,0,f.z)*5.2
    self:loop("Rush",eye.worldPosition+V(-2,7.86,0)+delta,storm)
    -- A jump, deck collapse or detached camera must not lift the impact plane.
    local surface
    if storm and at.y>.127 then
        local ray=Ray(at+V.UP*.63,V.DOWN)
        local hit=self.scene:GetComponent("PhysicsWorld"):RaycastSingle(ray,6.,CollisionLayerStatic)
        if hit.body and hit.normal.y>.61 and hit.position.y>.06 then surface=hit.position end
    end
    self:loop("Wash",(surface or at)+V.UP*.039,surface~=nil)
    self:loop("Sand",at+V.UP*.058,climbing and at.z< -129 and self.storm.wet<.36)
    local bones=diving and pose and pose.state=="Dive" and pose.bones
    local mouth=bones and bones.Head:LocalToWorld(V(0,.027,.115)) or at+V(0,1.34,0)
    local exhale=self.breath<.26 or (self.breath>.32 and self.breath<.39)
    self:loop("Gills",mouth,diving and mouth.y<-.24 and exhale)
    -- Each wrist disturbs its own volume. The audio system owns the pull event.
    if bones and pose.speed>1.2 then
        local l,r=bones.HandL.worldPosition,bones.HandR.worldPosition
        self:loop("HandL",l,l.y<-.53,"Noctiluca")
        self:loop("HandR",r,r.y<-.53,"Noctiluca")
    else
        self:loop("HandL",at,false)
        self:loop("HandR",at,false)
    end
    self.shoal:SetShaderParameter("swimmer",Variant(at+V(0,.94,0)))
end

-- Store in world metres: the water stays on the grating as the foot leaves it.
-- Two vec4s per contact, paired with Monsoon.shader. A long sole is a slide.
---@param sole Vector3
---@param forward Vector3
function S:printWet(sole,forward,length,load)
    local marks=self.marks
    if #marks==40 then table.remove(marks,1) table.remove(marks,1) end
    marks[#marks+1]=Vector4(sole.x,sole.y,sole.z,self.age)
    marks[#marks+1]=Vector4(forward.x,forward.z,length,load)
    local buffer=VectorBuffer()
    local left,near,right,far=sole.x,sole.z,sole.x,sole.z
    for i=1,#marks,2 do
        local v=marks[i]
        left,near=min(left,v.x),min(near,v.z)
        right,far=max(right,v.x),max(far,v.z)
        buffer:WriteVector4(v)
        buffer:WriteVector4(marks[i+1])
    end
    for _=#marks+1,40 do buffer:WriteVector4(Vector4.ZERO) end
    local surface=self.storm.wetPass
    -- The shader rejects squared distances above .42 for both soles and slides.
    surface:SetShaderParameter("boot_bounds",Variant(Vector4(left-.65,near-.65,right+.65,far+.65)))
    surface:SetShaderParameter("boot_marks",Variant(buffer))
    surface:SetShaderParameter("boot_count",Variant(#marks//2))
end

-- Plant transitions come from the IK solver. A planted foot does not keep
-- spraying while the other leg swings or when the player stops.
---@param pose ExpeditionPose
---@param pressure Pressure
function S:footfalls(pose,pressure)
    local now=self.age
    local foot=pose.actor.worldPosition
    local forward=pose.actor.worldDirection
    local sliding=pose.touching and pose.state=="Slide"
    if pose.state=="Dive" then
        self.hemUntil=now+2.4
        self.soakedUntil=now+3.1
    end
    local shedding=now<self.hemUntil and foot.y>-.27 and pose.touching
    self:loop("Runoff",shedding and pose.bones.M2_5.worldPosition or foot,shedding)
    if not sliding then self.smear=nil end
    for i=1,2 do
        local down=pose.touching and pose.state=="Ground" and pose.striding and pose.anchors[i]~=nil
        local skid=sliding and i==1 and (not self.smear or (self.smear-foot).length>.36)
        if skid or (down and not self.planted[i] and pose.speed>1.08) then
            local sole=skid and foot or pose.bones[i==1 and "AnkleL" or "AnkleR"]:LocalToWorld(V(0,-.082,.028))
            sole=V(sole.x,pose:support(sole),sole.z)
            local force=.39+.52*min(1.,pose.speed/6.)
            local wet=sole.z<103. and self.storm.rainFX and self.storm.wet>.36 or (sole.z>=103. and sole.z<168.31 and sole.y<2.56)
            -- Match the expanding footprint of Monsoon.runout, including its dry-down.
            for _,valve in ipairs(pressure.valves) do
                local t=valve.flood
                if t and t<10. then
                    local d=sole-valve.center
                    local r=.54+3.82*(1.-math.exp(-t*2.67))
                    if math.abs(d.y)<.23 and d.x*d.x+d.z*d.z<r*r then wet=true end
                end
            end
            if wet then self.soakedUntil=now+2.7 end
            local load=min(1.,(self.soakedUntil-now)*.53)
            if load>0. then
                local delta=skid and self.smear and foot-self.smear or V.ZERO
                local span=delta.length
                if span>.85 then span=0. end
                local axis=span>0. and delta:Normalized() or forward
                self:printWet(sole-axis*(span*.5),axis,span,load)
                if not skid and load>.32 then self:burst("Footfall",sole+V.UP*.035,force*load) end
            elseif not skid and sole.z< -128.34 then
                self:burst("Scuff",sole,force*.63)
            end
            if skid then self.smear=foot end
        end
        self.planted[i]=down
    end
    self:loop("Slipway",foot+V.UP*.047,sliding and self.soakedUntil>now+.42)
    if #self.marks>0 then
        if now-self.marks[#self.marks-1].w>=4. then
            self.marks={}
            self.storm.wetPass:SetShaderParameter("boot_count",Variant(0))
        end
        self.storm.wetPass:SetShaderParameter("boot_time",Variant(now))
    end
end

-- Sample after the pose solver so contact and exhaust do not lag behind the rig.
---@param a WildMachine
---@param at Vector3
function S:motion(a,at,dt)
    local near=not a.defeated and (a.node.worldPosition-at).length<51
    local striking=a.strike>=.14 and a.strike-dt<.14
    if a.kind=="Sailhart" then
        for s=-1,1,2 do
            local tip=a.bone[s<0 and "PinnaL" or "PinnaR"]:LocalToWorld(a.spec.sailTip(s))
            self:loop("Slip"..s,tip,near and a.gait>10. and tip.y>0.,"Slip")
        end
    end
    if a.kind=="Caiman" then
        for i=1,2 do
            local endPlate=a.bone["Paddle"..i]:LocalToWorld(a.spec.spar(i==1 and -1 or 1,1))
            self:loop("Fin"..i,endPlate,near and endPlate.y<-.5 and (a.speed>1. or a.strike<.82),"Undertow")
        end
        if near and striking then self:burst("Sounding",a.bone.Lantern.worldPosition,.67) end
        return
    end
    if not near then return end
    if a.kind=="Pursuer" and striking then
        local jaw=(a.bone.PinnaL:LocalToWorld(a.spec.jaw(-1,1))+a.bone.PinnaR:LocalToWorld(a.spec.jaw(1,1)))*.5
        self:burst("Hiss",jaw,.81)
        self:flash(jaw,true,2.24,4.2,.113)
    end
    local heavy=a.kind=="Keeper"
    if a.gait<(heavy and 1.23 or 4.86) then return end
    for i,foot in pairs(a.feet) do
        if foot.landed then
            local shoe=a.bone["Hoof"..i].worldPosition-V.UP*(heavy and .19 or .14)
            if Links.deck(shoe) and self.storm.wet>.23 then
                self:burst("Footfall",shoe,1.21)
            elseif heavy or Links.deck(shoe) then
                self:burst("Skid",shoe,heavy and 1.28 or .64)
            else
                self:burst("Scuff",shoe,.61+.38*min(1.,a.gait/14.))
            end
        end
    end
end

---@param p ArkPilot
---@param watch WildSentry
---@param holdShot? boolean
function S:update(dt,p,watch,holdShot)
    self:lights(dt,holdShot)
    local at=p:point()
    self.breath=p.submerged and (self.breath+dt*(.38+.28*min(1.,p.speed/5.)))%1. or 0.
    self:weather(at,p.orbit.camera.node,self.storm.storm,p.pose.touching and (p.speed>6. or p.slide>0),p.submerged and p.depth>1.01,p.pose)
    local center=watch.aimAt
    local on=watch.winding>0
    local stroke=on and (1.-watch.winding/watch.stage) or -1.
    self:warnAt(center+V.UP*.034,Pressure.radius/.95,stroke)
    local a=watch.animal
    local nearby=not a.defeated and (a.node.worldPosition-at).length<51
    for s=-1,1,2 do
        local arm=a.bone[s<0 and "RuffL" or "RuffR"]
        local idling=math.sin(math.rad(a.crank)+s*1.57)>.76
        if a.activity=="vent" then
            idling=a.weight>.7 and math.abs(a.progress-(s<0 and .33 or .64))<.082
        end
        self:loop("Stack"..s,arm:LocalToWorld(a.spec.funnel(s,0)),nearby and (on or idling),"Charge")
        self:loop("Bleed"..s,arm:LocalToWorld(a.spec.funnel(s,1)),nearby and a.strike<.48,"Charge")
    end
end

function S:check()
    local live=0
    for _,fx in pairs(self.active) do live=live+fx:GetNumActiveParticles() end
    return "VH/SURGE spawned="..self.births.." live="..live.." flashes="..#self.flashes
end

function S:clear()
    for key in pairs(self.active) do self:loop(key,V.ZERO,false) end
    self.planted[1],self.planted[2]=false,false
    self.marks,self.smear,self.soakedUntil,self.hemUntil={},nil,0.,0.
    self.storm.wetPass:SetShaderParameter("boot_count",Variant(0))
    self.storm.water:SetShaderParameter("entry",Variant(V(0,0,-10)))
    self.breath=0.
    self:endShot()
    self:lights(10.)
    self.cursor.enabled=false
end
return S
