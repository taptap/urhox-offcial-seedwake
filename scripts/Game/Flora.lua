-- An optional naturalist's route. The first pulse opens each flower. Collect pollen
-- without removing the plant. Every recovered species grows on the outbound lift.
local V,Q=Vector3,Quaternion
local sin,min,max=math.sin,math.min,math.max
-- Each trail turns around the end of a solid wall, not through it.
local inlets={
    [3]={V(-46.5,-8.8,13.4),V(-62,-10.3,13.5)},
    [4]={V(-15.5,-8.2,80.8),V(-9.8,-7.6,81.5)}
}
local function active(i,n)
    if i<3 then return n<=4 end
    if i==3 then return n>=7 and n<=9 end
    if i==4 then return n==10 end
    return n==13 or n==14
end
local function rise(phase)
    local u=max(0,min(1,phase))
    return u*u*(3.-2.*u)
end
---@class Wildflowers
---@field flower Node[]
---@field gift Node[]
---@field lamps Light[]
---@field pigment Material[]
---@field radius number[]
---@field open number[]
---@field strength number[]
---@field saved boolean[]
---@field gathered number[]
---@field stamens table<number, Material>[]
---@field bronze Material
---@field pollinated boolean[]
---@field seeds Node[]
---@field bloom number
---@field bearing Quaternion
---@field count integer
---@field index integer
---@field dist number
---@field name string
---@field track boolean
---@field furnaceOpen boolean
---@field pin integer
---@field close boolean
---@field aquatic boolean
---@field ready boolean
local H={}
H.__index=H
---@param scene Scene
function H.new(scene)
    local root=scene:GetChild("Herbarium")
    local lift=scene:GetChild("Lift",true)
    local self=setmetatable({flower={},gift={},lamps={},pigment={},radius={},open={},strength={},seeds={},
        saved={},pollinated={},gathered={},stamens={},count=0,index=0,dist=0.,name="",track=false,pin=0,close=false,ready=false},H)
    self.bronze=assert(cache:GetResource("Material","Materials/Copper.xml"))
    for i=1,5 do
        local n=root:GetChild("Plant"..i):GetChild("Petals")
        self.flower[i],self.gift[i]=n,lift:GetChild("Gift"..i)
        local lamp=n:GetComponent("Light")
        self.lamps[i],self.strength[i],self.radius[i]=lamp,lamp.brightness,n.scale.x
        local sm=n:GetComponent("StaticModel")
        local dye=cache:GetResource("Material","Materials/Sepal.xml"):Clone()
        self.pigment[i]=dye
        self.stamens[i]={}
        for k=0,sm.numGeometries-1 do
            local mat=sm:GetMaterial(k)
            if mat.name=="Materials/Sepal.xml" then sm:SetMaterial(k,dye)
            elseif mat.name=="Materials/Beam.xml" or mat.name=="Materials/Gold.xml" then
                self.stamens[i][k]=mat
            end
        end
    end
    self:clear()
    return self
end
function H:available(i,step)
    if i==5 and step==12 then return self.furnaceOpen and not self.saved[i] or false end
    return not self.saved[i] and active(i,step)
end

function H:clear()
    self.pin=0
    self.furnaceOpen=false
    self.bloom=0.
    for _,seed in ipairs(self.seeds) do seed.enabled=false end
    self.count,self.index,self.track,self.ready,self.close,self.aquatic=0,0,false,false,false,false
    for i=1,5 do
        self.saved[i],self.pollinated[i],self.open[i]=false,false,0.
        self.gathered[i]=0.
        local sm=self.flower[i]:GetComponent("StaticModel")
        for slot,mat in pairs(self.stamens[i]) do sm:SetMaterial(slot,mat) end
        self.pigment[i]:SetShaderParameter("gathered",Variant(0.))
        self.flower[i].rotation=Q(-7,15*i,7)
        self.gift[i].enabled=false
        self.flower[i].scale=V(.57,1.19,.57)*self.radius[i] --[[@as Vector3]]
        self.lamps[i].brightness=self.strength[i]*.57
        self.pigment[i]:SetShaderParameter("afterglow",Variant(.0))
    end
end

function H:save()
    local out={}
    for i=1,5 do out[i]=self.saved[i] end
    return out
end
function H:load(_,data)
    for i=1,5 do
        if data[i] then
            self.saved[i],self.pollinated[i],self.open[i],self.gathered[i]=true,true,1.,1.
            self.count=self.count+1
            local sm=self.flower[i]:GetComponent("StaticModel")
            for slot in pairs(self.stamens[i]) do sm:SetMaterial(slot,self.bronze) end
            self.pigment[i]:SetShaderParameter("gathered",Variant(1.))
            self.lamps[i].brightness=0.
        end
    end
end

-- The same lights that drift off the main route gather beside the flower.
-- Fix the figure's orientation at discovery so the swimmer can circle it.
local sail={
    {-1.3,-.46},{-1,-.8},{-.5,-.87},{0,-.9},{.5,-.87},{.99,-.75},{1.3,-.46},
    {.84,-.45},{.41,-.45},{-.02,-.45},{-.47,-.45},{-.89,-.45},
    {.12,-.08},{.12,.32},{.12,.72},{.12,1.12},{-.22,.77},{-.53,.38},{-.84,-.05},{-.38,-.04}
}
local function constellation(i,k)
    if i==3 then
        local p=sail[k+1]
        return V(p[1],p[2],0)
    end
    local a=k*math.pi*.2
    if k<10 then return V(-.66+.78*math.cos(a),.78*sin(a),0) end
    return V(.93+.47*math.cos(a),.42+.47*sin(a),-.23)
end

---@param g ArkSession
function H:drift(g,i)
    local path=inlets[i]
    local age=g.age-self.bloom
    if not path or self.saved[i] and age>4.6 then
        if self.seeds[1] and self.seeds[1].enabled then
            for _,seed in ipairs(self.seeds) do seed.enabled=false end
        end
        return
    end
    local center=self.flower[i].worldPosition
    local eye=g.orbit.camera.node.worldPosition
    for k=0,19 do
        local seed=self.seeds[k+1]
        if not seed then
            seed=g.network:spark()
            self.seeds[k+1]=seed
        end
        local beat=2.6*g.age-1.48*k
        local size=.13+.032*sin(beat)
        local point
        if self.saved[i] then
            local u=rise((age-.014*k)/.8)
            local fade=rise((age-3.6)/1.)
            local sketch=constellation(i,k)*(u+fade)+V(2.64*u,.76*u+1.37*fade+.033*sin(beat),-.42*u)
            point=center+self.bearing*sketch
            size=size*(1.-fade)
        else
            local u=(k*.05+g.age*.046)%1
            local bend=i==3 and .31 or .19
            local at=u<bend and path[1]:Lerp(path[2],u/bend) or path[2]:Lerp(center,(u-bend)/(1.-bend))
            point=at+V(.22*sin(beat),.33*sin(beat*.71),.37*math.cos(beat))
            size=size*rise(u*13)*rise((1.-u)*10)
        end
        size=size*rise(((point-eye).length-.52)/3.2)
        seed.enabled=true
        seed:SetWorldTransform(point,Q(0,beat*60,21*sin(beat)),max(.001,size))
    end
end

---@param g ArkSession
---@param c ArkCommand
function H:attend(g,c,dt)
    local j,p,w=g.journey,g.player,g.weather
    local q=p:point()+V.UP*.94
    self.furnaceOpen=j.step==12 and g.pressure.count==3 and not g.duel.active
    local pick,best=0,1e6
    if self.pin~=0 and (not self:available(self.pin,j.step) or p.riding) then self.pin,self.track=0,false end
    if c.botany and not j.up then
        self.pin=0
        self.track=not self.track
        if g.sound then g.sound:emit("ripple",nil,.227,1.46) end
    end
    for i,n in ipairs(self.flower) do
        local center=n.worldPosition
        local d=(q-center).length
        if self:available(i,j.step) and not p.riding then
            if (self.pin==0 or self.pin==i) and d<best then pick,best=i,d end
            local swim=(i==3 or i==4) and p.submerged and d<8.
            if not self.pollinated[i] and (swim or (d<19.72 and p.resonating>0 and
                    w.energy>0 and w.radius>(w.origin-center).length and (w.origin-center).length<20.)) then
                self.pollinated[i]=true
                if not swim then g:feedback("engage",center) end
                if g.sound then g.sound:emit("spring",center,.231,1.19) end
                g.report("VH/BLOSSOM id="..i.." range="..d)
            end
        end
        if d<71. then
            local target=self.pollinated[i] and 1. or .0
            self.open[i]=self.open[i]+(target-self.open[i])*min(1.,dt*3.1)
            local s=self.open[i]
            local pulse=sin(g.age*2.51+i)*.047+.92
            -- Let the pollen lift before the bloom settles into its picked pose.
            local u=self.gathered[i]
            local sleeping=u>=1.
            if self.saved[i] and not sleeping then
                local nextU=min(1.,u+dt/1.28)
                if u<.39 and nextU>=.39 then
                    local sm=n:GetComponent("StaticModel")
                    for slot in pairs(self.stamens[i]) do sm:SetMaterial(slot,self.bronze) end
                end
                u=nextU
                self.gathered[i]=u
                self.pigment[i]:SetShaderParameter("gathered",Variant(rise((u-.15)/.85)))
            end
            local settle=rise((u-.15)/.85)
            local width=.57+.43*s-.17*settle
            n.scale=V(width,1.19-.19*s-.23*settle,width)*self.radius[i]
            n.rotation=Q(-7+sin(g.age+i)*2.+22.*settle,15*i+60*s,7.+sin(g.age*1.78)*3.1)
            if not sleeping then
                self.lamps[i].brightness=self.strength[i]*(.57+s)*pulse*(1.-settle)
                self.pigment[i]:SetShaderParameter("afterglow",Variant((.049+s*.46)*pulse*(1.-settle)))
            end
        end
        if j.up and self.saved[i] and not self.gift[i].enabled then
            local phase=j.step==16 and 4. or (j.timer-9.26-.614*i)*.817
            if phase>0 then
                self.gift[i].enabled=true
                if g.sound then g.sound:emit("spring",nil,.204,.73+i*.124) end
                g:effect("remember",self.gift[i].worldPosition,V.UP,i)
            end
        end
        if j.step==15 and self.gift[i].enabled then
            self.gift[i].scale=V.ONE*(.009+.398*rise((j.timer-9.26-.614*i)*.817))
        end
    end
    local radius=3.42*(p.bonuses.gather or 1.)
    if pick==self.index and self.close then radius=radius+.4 end
    self.index,self.dist=pick,best
    self.name=pick~=0 and "flower."..pick..".name" or ""
    self.aquatic=pick==3 or pick==4
    self.close=best<radius and not j.edge
    self.ready=self.close and self.pollinated[pick] or false
    -- Pause to look over the right shoulder only when following an awakened flower.
    -- Do not tug the player's view while crossing the meadow, steering or in combat.
    local hold=self.track and self.ready and p.speed<1.51 and not c.aim and
        c.x==0 and c.z==0 and not c.boost and not c.up and g.hp>0
    if hold then
        local d=self.flower[pick].worldPosition-q
        local ahead=Q(g.orbit.yaw,V.UP)*V.FORWARD
        hold=d:DotProduct(ahead)>.708*math.sqrt(d.x*d.x+d.z*d.z)
    end
    g.orbit.herb=hold
    if self.ready and g.hp>0 and not p.locked and not g.duel.active then
        self.saved[pick]=true
        if self.aquatic then
            self.bloom,self.bearing=g.age,Q(g.orbit.yaw,V.UP)
            if g.sound then
                for k=1,3 do g.sound:emit("spring",nil,.28,.69+.17*(pick==3 and k or 4-k),k*.24) end
            end
        end
        if self.pin~=0 or pick>2 or (self.saved[1] and self.saved[2]) then self.pin,self.track=0,false end
        self.count=self.count+1
        g.hp=min(100.,g.hp+16.)
        local pos=self.flower[pick].worldPosition
        g:effect("remember",pos,V.UP,pick)
        g:feedback("resolve",pos,nil,true)
        g.gather:take(g,"flower",pick,pos+V.UP*(.39*self.radius[pick]))
        j:notify(self.name,3.73,pick)
        j.subtitle="flower."..pick..".line"
        j.line=5.53
        g.report(string.format("VH/POLLEN id=%d count=%d t=%.2f distance=%.3f",pick,self.count,j.elapsed,best))
        self.index,self.close,self.ready=0,false,false
    elseif self.track and pick==0 then
        self.track=false
        if c.botany then
            j:notify(p.riding and "toast.dismount" or self.count==5 and "toast.flowers_done" or "toast.flowers_none")
        end
    end
    self:drift(g,p.submerged and (j.step==10 and 4 or (j.step>=7 and j.step<=9) and 3) or 0)
end
return H
