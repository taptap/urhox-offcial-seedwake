-- Shared brass signal fittings. One merged model per finish, instanced by all
-- the beacons. These are mechanical targets in world space, not HUD hit boxes.
local Prop=require "urhox-libs/Geometry/PropBuilder"
local V,Q=Vector3,Quaternion
local sin,rad=math.sin,math.rad
local L={}
L.__index=L

local function add(b,finish,shape,pos,rot)
    b:Push(pos or V.ZERO,rot or Q.IDENTITY):Add(finish,shape,{castShadows=false}):Pop()
end
local function hoop(b,finish,r,thick,depth,angle,start)
    add(b,finish,TorusGeometry(r,thick,7,48,rad(angle or 360)),V(0,0,depth),Q(start or 0,V.FORWARD))
end
local function rim()
    local b=Prop.new()
    for i=0,2 do
        local a=120*i
        hoop(b,"Alloy",.643,.069,0,101,a+9.5)
        hoop(b,"Amber",.644,.031,-.053,100,a+10)
        hoop(b,"Chrome",.518,.017,-.017,91,a+14.5)
        for _,t in ipairs({a+11,a+109}) do
            local q=Q(t,V.FORWARD)
            add(b,"Chrome",CylinderGeometry(.05,.05,.16,9),q*V(.64,0,-.015),q*Q(90,V.RIGHT))
            add(b,"Ivory",ChamferBoxGeometry(.17,.073,.072,.018),q*V(.643,0,.048),q)
        end
    end
    for i=1,12 do
        local a=Q(i*30,V.FORWARD)
        local long=i%3==0
        add(b,"Nacre",ChamferBoxGeometry(long and .19 or .061,.032,.035,.01),
            a*V(long and .741 or .544,0,-.047),a)
    end
    return b:Build()
end
local function spark()
    local b=Prop.new()
    add(b,"Lit",OctahedronGeometry(.296,0):Scale(.79,1.38,.79))
    for side=-1,1,2 do
        add(b,"Lit",TorusGeometry(.432,.018,6,28,rad(137)),V.ZERO,Q(side*90-68.5,V.FORWARD))
    end
    for i=1,3 do
        local q=Q(i*120,V.FORWARD)
        add(b,"Lit",OctahedronGeometry(.065,0),q*V(.66,0,-.02))
    end
    return b:Build()
end
-- With legs, the frame can stand next to a pedestal and still hold its load at
-- the height of the table.
local function reliquary(legs)
    local b=Prop.new()
    if legs then
        for side=-1,1,2 do
            add(b,"Alloy",ChamferBoxGeometry(.11,legs,.13,.028),V(side*.43,-legs*.5,.095))
            add(b,"Amber",ChamferBoxGeometry(.03,legs*.82,.036,.01),V(side*.43,-legs*.5,.024))
            add(b,"Alloy",ChamferBoxGeometry(.24,.13,1.02,.04),V(side*.43,-legs+.065,.095))
            add(b,"Chrome",CylinderGeometry(.09,.105,.11,12),V(side*.43,-legs+.18,.095))
        end
        for i=1,3 do add(b,"Alloy",ChamferBoxGeometry(.86,.07,.07,.02),V(0,-legs*i/3.4,.095)) end
    end
    for side=-1,1,2 do
        add(b,"Alloy",ChamferBoxGeometry(.095,1.52,.15,.028),V(side*.43,.78,.095))
        add(b,"Amber",ChamferBoxGeometry(.037,1.20,.043,.01),V(side*.43,.84,.015))
        add(b,"Chrome",CylinderGeometry(.075,.084,.238,12),V(side*.43,.21,.092))
    end
    for _,y in ipairs({.07,.59,1.46}) do
        add(b,"Alloy",ChamferBoxGeometry(1.11,.099,.22,.027),V(0,y,.085))
        add(b,"Amber",ChamferBoxGeometry(.95,.029,.028,.01),V(0,y,-.024))
    end
    for x=-1,1 do
        add(b,"Gold",OctahedronGeometry(.041,0),V(.14*x,1.46,-.051))
    end
    return b:Build()
end
local function jewel()
    local b=Prop.new()
    add(b,"Lit",OctahedronGeometry(.113,1):Scale(.96,1.35,.96))
    hoop(b,"Amber",.176,.014,0)
    add(b,"Alloy",CylinderGeometry(.121,.056,.082,10),V(0,-.165,0))
    add(b,"Chrome",CylinderGeometry(.071,.115,.073,10),V(0,.154,0))
    for side=-1,1,2 do
        add(b,"Nacre",ChamferBoxGeometry(.047,.22,.043,.017),V(side*.139,.097,0),Q(side*32,V.FORWARD))
    end
    return b:Build()
end

local function attach(self,host,prop,lit,range)
    self.mats.Lit=self.mats[lit or "Gold"]
    for _,m in ipairs(Prop.Attach(host,prop,self.mats)) do
        m.drawDistance=range or 95
        m.viewMask=1
    end
end
function L.new(scene)
    local self=setmetatable({scene=scene,mats={},rim=rim(),spark=spark(),jewel=jewel(),rack=reliquary(),
        strand=CylinderGeometry(1,1,1,9):ToModel(),beadModel=OctahedronGeometry(1,1):ToModel()},L)
    for _,key in ipairs({"Gold","Nacre","Chrome","Amber","Alloy","Cerulean","Carbon","Ivory","Zest"}) do
        self.mats[key]=assert(cache:GetResource("Material","Materials/"..key..".xml"))
    end
    return self
end

function L:threshold(name,position,radius)
    local b=Prop.new()
    for i=0,7 do
        hoop(b,"Gold",radius,.021,0,36,i*45+4.5)
        local q=Q(i*45,V.FORWARD)
        add(b,"Cerulean",OctahedronGeometry(.099,0):Scale(1.8,1.,.65),q*V(radius,0,0),q)
    end
    local n=self.scene:CreateChild(name,LOCAL)
    attach(self,n,b:Build())
    n:SetWorldTransform(position,Q(90,V.RIGHT))
    n.enabled=false
    return n
end

-- A shock running across the floor. Built at one metre, scaled by its radius.
function L:ring(name)
    if not self.ringProp then
        local b=Prop.new()
        for i=0,11 do hoop(b,"Amber",1.,.021,0,25,i*30+2.5) end
        add(b,"Gold",TorusGeometry(.955,.006,5,96))
        self.ringProp=b:Build()
    end
    local n=self.scene:CreateChild(name,LOCAL)
    attach(self,n,self.ringProp)
    n.enabled=false
    return n
end

function L:stand(name,at,rot,legs)
    local n=self.scene:CreateChild(name,LOCAL)
    attach(self,n,legs and reliquary(legs) or self.rack)
    n:SetWorldTransform(at,rot or Q.IDENTITY)
    return n
end

function L:charm(name,colour)
    local n=self.scene:CreateChild(name,LOCAL)
    attach(self,n,self.jewel,colour,55)
    n.enabled=false
    return n
end

-- The jewel is gone. Leave a shallow, open brass setting with a jade notch.
-- This uses one shared mesh, no collision, shadow or light source.
local function emptyClasp()
    local b=Prop.new()
    hoop(b,"Alloy",.142,.022,0.,236,152)
    hoop(b,"Copper",.136,.009,.018,226,157)
    for side=-1,1,2 do
        local q=Q(side*29,V.FORWARD)
        add(b,"Copper",OctahedronGeometry(.034,0):Scale(.69,1.95,.72),
            V(side*.127,.061,0.),q)
    end
    add(b,"Alloy",ChamferBoxGeometry(.075,.075,.039,.012),V(0,-.137,0),Q(45,V.FORWARD))
    add(b,"Cerulean",OctahedronGeometry(.022,0):Scale(.85,1.46,.7),V(0,-.134,.027))
    return b:Build()
end

function L:clasp(name)
    if not self.emptyClasp then
        self.mats.Copper=assert(cache:GetResource("Material","Materials/Copper.xml"))
        self.emptyClasp=emptyClasp()
    end
    local n=self.scene:CreateChild(name,LOCAL)
    attach(self,n,self.emptyClasp,nil,24)
    n.enabled=false
    return n
end

-- What Mum's parasol used to sit in: two open rings and a cup on a spine, the strap
-- undone. Y runs along the parasol. The rings open away from the spine, towards -Z.
local function cradle()
    local b=Prop.new()
    add(b,"Alloy",ChamferBoxGeometry(.052,.62,.034,.012),V(0,.02,.121))
    add(b,"Copper",ChamferBoxGeometry(.018,.54,.014,.004),V(0,.02,.141))
    for _,y in ipairs({-.12,.27}) do
        b:Push(V(0,y,0),Q(90,V.RIGHT))
        hoop(b,"Copper",.104,.0155,0.,262,-41)
        hoop(b,"Alloy",.107,.008,.021,250,-35)
        b:Pop()
        add(b,"Chrome",CylinderGeometry(.013,.013,.044,10),V(0,y,.151),Q(90,V.RIGHT))
    end
    add(b,"Copper",CylinderGeometry(.093,.067,.10,24),V(0,-.31,0))
    add(b,"Carbon",CylinderGeometry(.079,.079,.012,24),V(0,-.262,0))
    b:Push(V(0,-.262,0),Q(90,V.RIGHT))
    hoop(b,"Alloy",.093,.010,0.)
    b:Pop()
    add(b,"Saddlery",ChamferBoxGeometry(.034,.30,.008,.003),V(.104,.13,-.052),Q(-9,V.FORWARD)*Q(7,V.RIGHT))
    add(b,"Saddlery",ChamferBoxGeometry(.034,.13,.008,.003),V(-.106,.215,-.050),Q(13,V.FORWARD)*Q(4,V.RIGHT))
    add(b,"Chrome",ChamferBoxGeometry(.050,.034,.012,.004),V(-.121,.155,-.052),Q(13,V.FORWARD))
    add(b,"Alloy",CylinderGeometry(.018,.024,.24,12),V(.115,-.03,.128),Q(90,V.FORWARD))
    return b:Build()
end

function L:cradle(name)
    for _,key in ipairs({"Copper","Saddlery"}) do
        self.mats[key]=assert(cache:GetResource("Material","Materials/"..key..".xml"))
    end
    local n=self.scene:CreateChild(name,LOCAL)
    attach(self,n,cradle(),nil,60)
    return n
end

function L:flare(name,group)
    self.flarePrefab=self.flarePrefab or assert(cache:GetResource("XMLFile","Prefabs/Songlight.prefab"))
    local n=self.scene:InstantiateXML(self.flarePrefab:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL)
    n.name=name
    local tone=group==1 and Vector4(3.52,1.51,.24,1.) or
        group==2 and Vector4(.09,2.58,3.19,1.) or Vector4(2.13,1.88,3.62,1.)
    n:GetComponent("StaticModel"):SetInstanceShaderParameter("signal_tone",tone)
    return n
end

function L:bead(name,finish,range)
    local n=self.scene:CreateChild(name,LOCAL)
    local m=n:CreateComponent("StaticModel",LOCAL)
    m.model,m.material=self.beadModel,assert(self.mats[finish])
    m.castShadows,m.viewMask,m.drawDistance=false,1,range or 100
    n.enabled=false
    return n
end

function L:lamp(name,at,size)
    local n=self.scene:CreateChild(name,LOCAL)
    local bearing=n:CreateChild("Gimbal",LOCAL)
    local heart=n:CreateChild("Signal",LOCAL)
    local lit=n:CreateChild("Answer",LOCAL)
    local range=size>3 and 950 or 96
    attach(self,bearing,self.rim,nil,range)
    attach(self,heart,self.spark,"Gold",range)
    attach(self,lit,self.spark,"Cerulean",range)
    local l
    if size<=3 then
        l=n:CreateComponent("Light",LOCAL)
        l.lightType=LIGHT_POINT
        l.range=2.88*size
        l.castShadows=false
        l.volumetricFogIntensity=.12
    end
    n:SetWorldTransform(at,Q.IDENTITY,size)
    n:SetDeepEnabled(false)
    return {node=n,bearing=bearing,core=heart,answer=lit,bulb=l,at=at,size=size,id=name}
end

local gold,jade=Color(1,.404,.087),Color(.085,.88,1.)
function L.show(a,visible,eye,t,lit,aimed)
    if a.visible~=visible then
        a.node:SetDeepEnabled(visible)
        a.lit=nil
        a.visible=visible
    end
    if not visible then return end
    local d=eye-a.at
    if d.lengthSquared>.001 then a.node:SetWorldTransform(a.at,Q(V.FORWARD,d:Normalized()),a.size) end
    local wave=.5+.5*sin(t*4.28)
    lit=lit==true
    if a.lit~=lit then
        a.lit=lit
        a.core.enabled=not lit
        a.answer.enabled=lit
        if a.bulb then a.bulb.color=lit and jade or gold end
    end
    a.bearing.rotation=Q(lit and 0 or 14*t,V.FORWARD)
    a.core.scale=V.ONE*(aimed and .77 or (.92+.17*wave))
    a.core.rotation=Q(0,t*67,0)
    if a.bulb then a.bulb.brightness=lit and 3.7 or (aimed and 12. or 5.+3.*wave) end
end

-- A finite span is hidden by passing nil. Reuse the node when the cable moves.
function L:line(name,key)
    local n=self.scene:CreateChild(name,LOCAL)
    local m=n:CreateComponent("StaticModel",LOCAL)
    m.model,m.material=self.strand,self.mats[key or "Cerulean"]
    m.castShadows,m.viewMask,m.drawDistance=false,1,128
    n.enabled=false
    return n
end
function L.span(n,a,b,r)
    if not a or not b then n.enabled=false return end
    local axis=b-a
    n.enabled=axis.length>.002
    if n.enabled then n:SetWorldTransform((a+b)*.5,Q(V.UP,axis:Normalized()),V(r,axis.length,r)) end
end
return L
