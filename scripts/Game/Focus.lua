-- The scan projects onto a slightly raised copy of each service plate. Geometry masks keep
-- those shells out of the skeletal picking pass. No toon surface is active in the normal view.
local V,Q=Vector3,Quaternion
---@class SpectralMark
---@field node Node
---@field point Node
---@field subject WildMachine|nil
---@field index integer
---@field size number
---@field tank boolean
---@field remaining number

---@class FocusProjector
---@field marks SpectralMark[]
---@field amber Material
---@field cyan Material
---@field age number
---@field pulse number
---@field weather ArkWeather
---@field studied boolean[]
---@field study number[]
---@field count integer
---@field framed integer|nil
local F={}
F.__index=F

---@param host Node
---@param position Vector3
---@param model Model
---@param ratio Vector3
---@param subject? WildMachine
function F:mark(host,position,model,ratio,subject,slot,isTank)
    local shell=host:CreateChild("SonarPlate",LOCAL)
    shell.position=position
    shell.scale=ratio
    shell.enabled=false
    local mesh=shell:CreateComponent("StaticModel",LOCAL)
    mesh.model=model
    mesh.viewMask=1
    mesh.drawDistance=92
    mesh.castShadows=false
    mesh.material=isTank and self.cyan or self.amber
    mesh:SetOutlineEnabled(true)
    mesh:SetOutlineThickness(.00227)
    mesh:SetOutlineColor(isTank and Color(.021,1.,.888,1) or Color(1.,.71,.209,1.))
    mesh:SetOutlineZBias(.012)
    self.marks[#self.marks+1]={node=shell,point=host,subject=subject,index=slot or 0,
        size=ratio.x,tank=isTank==true,remaining=0.}
    return shell
end

---@param weather ArkWeather
function F.field(weather)
    return setmetatable({marks={},weather=weather,age=0.,pulse=0.,
        studied={false,false,false,false},study={0.,0.,0.,0.},count=0},F)
end

-- Raised shells belong to the archived cinematic, never the field journal.
---@param scene Scene
---@param herd WildMachine[]
---@param weather ArkWeather
function F.new(scene,herd,weather)
    local a=assert(cache:GetResource("Material","Materials/Auric.xml"))
    local crystal=a:Clone()
    crystal:SetShaderParameter("amber",Variant(V(.039,1.42,1.074)))
    local self=F.field(weather)
    self.amber,self.cyan=a,crystal
    local sample=scene:GetChild("PlateSample",true):GetComponent("StaticModel").model
    local cell=CylinderGeometry(.342,.342,.89,18):ToModel()
    for _,animal in ipairs(herd) do
        for i,part in ipairs(animal.spec.plates) do
            local sc=part[4]
            self:mark(animal.bone["Plate"..i],V(0,0,sc*.021),sample,V.ONE*(sc*1.036),animal,i)
            self:mark(animal.bone["Tank"..i],V.ZERO,cell,V.ONE*sc,animal,i,true)
        end
    end
    for i=1,2 do
        local bell=scene:GetChild("Bell"..i,true):GetChild("Resonator")
        self:mark(bell,V.ZERO,OctahedronGeometry(.59,0):ToModel(),V(.52,1.24,.52),nil,0,true)
    end
    local lock=scene:GetChild("Lock",true)
    local key=scene:GetChild("Keystone",true)
    local desk=scene:GetChild("Armature",true)
    local button=CylinderGeometry(.726,.726,.25,48):ToModel()
    self:mark(lock,V(0,2.65,-1.167),button,V.ONE).rotation=Q(90,V.RIGHT)
    self:mark(key,V.ZERO,key:GetComponent("StaticModel").model,V.ONE*1.078,nil,0,true)
    self:mark(desk,V(0,1.533,14.1),OctahedronGeometry(.62,0):ToModel(),V.ONE,nil,0,true)
    return self
end

function F:resetJournal()
    self.studied={false,false,false,false}
    self.study={0.,0.,0.,0.}
    self.count=0
    self.framed=nil
end

function F:save() return self.studied end
function F:load(_,data)
    for i=1,4 do
        if data[i] then self.studied[i],self.study[i],self.count=true,1.,self.count+1 end
    end
end

-- A sketch needs sustained framing, independent of the signal pulse.
---@param g ArkSession
function F:observe(g,dt)
    local cam=g.orbit.camera.node
    local eye=cam.worldPosition
    self.framed=nil
    local best=.957
    for i=1,4 do
        local watch=g.watchers[i]
        local a=watch.animal
        if not a.rider and not a.defeated then
            local at=a.node.worldPosition+V.UP*(a.spec.height*.5)
            local d=at-eye
            -- Pulling the camera back should not put a nearby subject out of range.
            local dot=g.player.aiming and d.length>.01 and d:Normalized():DotProduct(cam.worldDirection) or -1.
            local focused=dot>.957 and (at-g.player:point()).lengthSquared<32^2 and watch:visible(eye,at)
            if focused and dot>best then best,self.framed=dot,i end
            if focused and not self.studied[i] then
                self.study[i]=math.min(1.,self.study[i]+dt*.61*(g.player.bonuses.sketch or 1.))
                if self.study[i]>=1 then
                    self.studied[i]=true
                    self.count=self.count+1
                    if g.hp>0 then g.hp=math.min(100.,g.hp+12.) end
                    g.journey:notify({"toast.sketch",self.count,"beast."..a.kind},3.16)
                    g:feedback("resolve",at)
                    g.report("VH/OBSERVED "..a.kind.." total="..self.count)
                end
            elseif not self.studied[i] then self.study[i]=math.max(0.,self.study[i]-dt*.15) end
        end
    end
end

function F:clear()
    self.framed=nil
    self.pulse=0.
    self.weather.pulseTime=99.
    for _,m in ipairs(self.marks) do m.remaining=0. m.node.enabled=false end
end

function F:update(dt)
    local w=self.weather
    self.pulse=math.max(0.,self.pulse-dt)
    self.age=self.age+dt
    if w.energy>0 then self.pulse=7.6 end
    if #self.marks==0 then return end
    if w.scanFX and self.pulse>.0 then
        self.amber:SetShaderParameter("seconds",Variant(self.age))
        self.cyan:SetShaderParameter("seconds",Variant(self.age))
    end
    for _,m in ipairs(self.marks) do
        local a=m.subject
        if w.energy>.0 and (m.node.worldPosition-w.origin).length<w.radius then
            m.remaining=6.59
        else m.remaining=math.max(0.,m.remaining-dt) end
        local allowed=(not a and m.point.enabled) or (a~=nil and not a.rider and not a.defeated and not a.spent[m.index] and
            (a.unclad[m.index]==true)==m.tank)
        if allowed and m.point.name=="Resonator" then allowed=m.point:GetComponent("StaticModel").enabled end
        local lit=w.scanFX and m.remaining>0 and allowed
        if lit~=m.node.enabled then m.node.enabled=lit end
    end
end
return F
