-- Shared kinetic scenery. Light propagation is evaluated from the requested time,
-- so stepping the film, replaying the finale and restarting the level give the same network.
local V,Q=Vector3,Quaternion
local max,min,sin=math.max,math.min,math.sin
local function sat(t) return max(0.,min(1.,t)) end
local function ramp(a,b,t)
    local u=sat((t-a)/(b-a))
    return u*u*(3.-2.*u)
end
local function get(n,part) return assert(n:GetChild(part,true),part) end

---@class SignalNetwork
---@field stage Node
---@field pilot XMLFile
---@field light Node[]
---@field order integer[]|nil
---@field firstLight integer|nil
---@field shafts Node[]
---@field scale Vector3[]
---@field gears Node[]
---@field impellers Node[]
---@field primary Node
---@field flares Node
---@field corona Light
---@field trails Material
---@field column Material
---@field beam Material
---@field sky Material
---@field lift Node
---@field pad RigidBody
---@field ember Light
---@field delta number
---@field count integer
---@field height number
---@field start Vector3
---@field eye Vector3
---@field aim Vector3
---@field clock number
---@field phase number
---@field network number
---@field signed boolean
---@field position Vector3
local M={}
M.__index=M

---@param scene Scene
---@param weather ArkWeather
function M.new(scene,weather)
    local stage=scene:GetChild("Chorus")
    local lift=get(scene,"Lift")
    local primary=get(stage,"Spindle")
    local flares=get(stage,"Dispersal")
    local self=setmetatable({stage=stage,light={},shafts={},scale={},gears={},impellers={},lift=lift,
        pilot=assert(cache:GetResource("XMLFile","Prefabs/TideMote.prefab")),
        start=lift.worldPosition,pad=lift:GetComponent("RigidBody"),clock=0.,phase=0.,network=-1.,
        flares=flares,trails=flares:GetComponent("StaticModel").material,
        corona=get(stage,"Corona"):GetComponent("Light"),primary=primary,height=0.,count=0,delta=0.,eye=V.ZERO,aim=V.ZERO,signed=false,
        column=primary:GetComponent("StaticModel").material,sky=weather.sky,
        beam=get(stage,"Ray1"):GetComponent("StaticModel").material,
        ember=get(scene,"Igniter"):GetComponent("Light"),position=lift.worldPosition},M)
    for i=1,100 do
        self.light[i]=get(stage,"Signal"..i)
        self.shafts[i]=get(stage,"Ray"..i)
        self.scale[i]=self.shafts[i].scale
    end
    local mill=get(scene,"TidalRings")
    for j=1,3 do
        self.gears[j]=get(scene,"Rotor"..j)
        self.impellers[j]=get(mill,"Impeller"..j)
    end
    local sparks=assert(cache:GetResource("CascadeParticleSystem","Effects/Pour.effect"))
    for side=-1,1,2 do
        local cup=get(scene,"Runner"..side)
        CascadeParticle.SpawnEmitterAtLocation(scene,sparks,cup.worldPosition-V.UP*.38,Q.IDENTITY,V.ONE)
    end
    return self
end

function M:spark()
    return self.stage.scene:InstantiateXML(self.pilot:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL)
end

function M:turn(t,activation)
    self.clock=t
    for i,n in ipairs(self.impellers) do
        n.rotation=Q(t*(18+3*i)+11*i,V.FORWARD)
    end
    -- Index one jaw per stroke, then dwell while the cast turns inside the dies.
    local cycle=t*.46
    local index=90*(math.floor(cycle)+ramp(.1,.81,cycle%1))+activation*135
    self.gears[1].rotation=Q(index,V.UP)
    self.gears[2].rotation=Q(45-index,V.UP)
    self.gears[3].rotation=Q(t*34+activation*280,V.UP)
    self.ember.brightness=17+sin(t*2.57)*2+activation*29
    self.ember.color=Color(1.-.871*activation,.207+.63*activation,.051+.86*activation)
end

function M:elevate(y)
    self.height=y
    -- Let the two rim lamps carry the passenger through the unlit shaft.
    local fill=ramp(3.,38.,y)*4.38+18.*ramp(10.,28.,y)*(1.-ramp(58.,81.,y))
    for s=-1,1,2 do self.lift:GetChild("Skywell"..s):GetComponent("Light").brightness=fill end
    self.position=self.start+V(0,y,0)
    self.pad:SetTransform(self.position,Q.IDENTITY)
    self.lift.worldPosition=self.position
end

function M:illuminate(t,axis)
    self.network=t
    if axis then
        self.sky:SetShaderParameter("moon_axis",Variant(axis))
        self.signed=true
    elseif not self.signed then
        self.sky:SetShaderParameter("moon_axis",Variant(V(-.138,.193,-1.)))
        self.signed=true
    end
    local count=math.floor(100*ramp(0.,4.37,t))
    if self.order and t>=0 then count=max(1,count) end
    if count~=self.count then
        for i=min(count,self.count)+1,max(count,self.count) do
            local id=self.order and self.order[i] or i
            self.light[id].enabled=i<=count
            self.shafts[id].enabled=i<=count
        end
        self.count=count
    end
    self.flares.enabled=t>=.07
    self.corona.node.enabled=t>=0
    if t>=0 then self.corona.brightness=ramp(-.05,.87,t)*(98.26+9.12*sin(t*4.36)+58.16*(1.-ramp(.82,2.76,t))) end
    if t>=0 then
        self.trails:SetShaderParameter("elapsed",Variant(t))
        self.primary.enabled=true
        self.primary.scale=V(12.4+sin(t*1.41)*1.36,98.+1791*ramp(0.,2.12,t),13.58)
        self.column:SetShaderParameter("amplitude",Variant(1.62*ramp(-.05,.88,t)))
        self.column:SetShaderParameter("elapsed",Variant(t))
        self.beam:SetShaderParameter("elapsed",Variant(t))
        self.column:SetShaderParameter("response",Variant(0.))
        self.beam:SetShaderParameter("response",Variant(0.))
        self.trails:SetShaderParameter("response",Variant(0.))
        for i=1,count do
            local u=ramp(i-1,i+9,t>4.37 and count+9 or count)
            local id=self.order and self.order[i] or i
            local s=self.scale[id]
            -- The outer lighthouses sweep in banks; the channel markers stay upright.
            local sweep=(id%4==0 or self.order and i<=3) and 0. or ramp(1.4,5.3,t-i*.023)
            local yaw=i*137.51+t*(i%2==0 and 13. or -9.)
            self.shafts[id].rotation=Q(yaw,V.UP)*Q((31+6*(i%5))*sweep,V.FORWARD)
            self.shafts[id].scale=V(s.x*(1.+sweep),s.y*(.074+u*.926),s.z*(1.+sweep))
        end
    else self.primary.enabled=false end
end

-- Answer the three calls with the same beacon network that lit the channel.
-- illuminate() restores the ordinary sweep before each new pulse.
function M:answer(t,passage)
    if t>=2.04 then return end
    local wave=sin(math.pi*(t%.68)/.68)^2
    self.corona.brightness=self.corona.brightness+wave*156.
    self.column:SetShaderParameter("response",Variant(wave))
    self.beam:SetShaderParameter("response",Variant(wave))
    self.trails:SetShaderParameter("response",Variant(passage=="灯鳐印" and -wave or wave))
    for i,shaft in ipairs(self.shafts) do
        local s=shaft.scale
        local side=i%2==0 and -1 or 1
        local width=1.+wave*1.9
        if passage=="灯鳐印" then
            shaft.rotation=shaft.rotation*Q(36.*side*wave,V.FORWARD)
        else
            width=width+wave*(1.+sin(t*9.24-i*.36))
        end
        shaft.scale=V(s.x*width,s.y,s.z*width)
    end
end

-- Carry light around the breakwater, then send a wave from the safe
-- channel into the islands. Never permute the scene or its animated shafts.
function M:lead(index,channel)
    local order,delay={},{}
    for i,n in ipairs(self.light) do
        local p=n.worldPosition
        local nearest,along=math.huge,0.
        for k,sample in ipairs(channel) do
            local distance=(p.x-sample.x)^2+(p.z-sample.z)^2
            if distance<nearest then nearest,along=distance,(k-1)/(#channel-1) end
        end
        order[i]=i
        delay[i]=i==index and -1. or math.sqrt(nearest)+along*14.
    end
    table.sort(order,function(i,k)
        if delay[i]==delay[k] then return i<k end
        return delay[i]<delay[k]
    end)
    self.order,self.firstLight=order,order[1]
end
function M:reset()
    self:illuminate(-1,V(.085,.257,1.))
    self.order,self.firstLight=nil,nil
    self.signed=false
    self:elevate(0)
    self:turn(0.,0.)
end

function M:check()
    local lit=0
    for i,n in ipairs(self.light) do
        if n.enabled and n:GetComponent("Light").enabled and self.shafts[i].enabled then lit=lit+1 end
    end
    return string.format("VH/CHOIR t=%.2f height=%.2f signals=%d spindle=%s",self.network,
        self.position.y,lit,tostring(self.primary.enabled)).." dispersal="..tostring(self.flares.enabled).." corona="..tostring(self.corona.node.enabled)
end
return M
