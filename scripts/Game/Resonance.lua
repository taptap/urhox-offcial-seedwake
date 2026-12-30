-- The bells listen to the swimmer in world space. Their shells are solid; all
-- three listening posts on the east side sit along the silver shoal, not inside it.
local V,Q=Vector3,Quaternion
local min,max,abs,sin=math.min,math.max,math.abs,math.sin
-- The sixth ribbon in Habitat.silversides, stretched along its long axis.
local bank=V(-14,-5.15,32)
local across=V(math.cos(.58),0,math.sin(.58))
local fans={V(-34.81,-17.94,19.19),V(-26.59,-16.18,23.12),V(-17.44,-15.76,22.03)}
local function ease(v)
    local u=min(1.,max(0.,v))
    return u*u*(3.-2.*u)
end

---@class SignalDial
---@field buoy Node[]
---@field lamps Light[]
---@field ribs Light[]
---@field west Vector3
---@field received boolean[]
---@field first integer
---@field selected integer
---@field rib integer
---@field lit integer
---@field pause number
---@field lift number
---@field passage string
---@field visited boolean[]
---@field corals integer[]
---@field sparks Node[]
---@field paths Node[][]
---@field chime number
---@field breath number
---@field surge number
---@field supported boolean
---@field fast boolean
local D={}
D.__index=D
D.fans=fans

---@param scene Scene
function D.new(scene)
    local self=setmetatable({buoy={},lamps={},ribs={},sparks={},paths={}},D)
    for i=1,2 do
        local n=scene:GetChild("TidalSurvey"):GetChild("Bell"..i):GetChild("Resonator")
        self.buoy[i]=n
        self.lamps[i]=n:GetComponent("Light")
    end
    self.west=self.buoy[1].parent.worldPosition+V(3.9,-.32,-.72)
    -- Use the three copper pickup locations on the baked caisson.
    for i=1,3 do
        local socket=self.buoy[2].parent:CreateChild("Echo"..i,LOCAL)
        socket.position=Q(120*(i-1),V.UP)*V(1.93,.82,.21)
        local lamp=socket:CreateComponent("Light",LOCAL)
        lamp.lightType=LIGHT_POINT
        lamp.range,lamp.brightness=2.8,4.7
        lamp.color=Color(.075,.81,1.)
        self.ribs[i]=lamp
    end
    self:clear()
    return self
end

-- A recovery interrupts motion, never a letter, impression or lit rib.
function D:release()
    self.pause,self.lift,self.supported,self.fast=0.,0.,false,false
    self.breath,self.surge,self.chime=0.,0.,0.
end

function D:clear()
    self:release()
    self.selected,self.first,self.lit,self.rib=1,0,0,0
    self.passage,self.visited,self.corals="",{},{}
    for _,spark in ipairs(self.sparks) do spark.enabled=false end
    for _,row in pairs(self.paths) do
        for _,spark in ipairs(row) do spark.enabled=false end
    end
    self.received={false,false,false}
    for _,lamp in ipairs(self.ribs) do lamp.enabled=false end
    for i=1,2 do
        self.lamps[i].color=Color(1,.416,.102)
        self.buoy[i]:GetComponent("StaticModel").enabled=true
    end
end

function D:save()
    return {received={self.received[1],self.received[2]},first=self.first,passage=self.passage,corals=self.corals}
end
function D:load(g,data)
    self.first,self.passage=data.first or 0,data.passage or ""
    for i=1,2 do
        if data.received and data.received[i] then
            self.received[i]=true
            self.buoy[i]:GetComponent("StaticModel").enabled=false
            self.lamps[i].color=Color(.103,.873,1.)
        end
    end
    if self.received[2] then
        self.lit=3
        for _,lamp in ipairs(self.ribs) do lamp.enabled=true end
    end
    for k,i in ipairs(data.corals or {}) do
        self.corals[k],self.visited[i]=i,true
        self.sparks[k]=self.sparks[k] or g.network:spark()
    end
end

---@param q Vector3
function D:atFork(q)
    return abs(q.x+26)<4. and abs(q.z-61)<5.5
end

-- A missing signal runs back down its own row of cabinets. Both rows then feed
-- the lens, and fan out around the chart as soon as it leaves the pedestal.
---@param g ArkSession
---@param q Vector3
function D:gallery(g,q)
    local j=g.journey
    local n=j.step
    local near=q.z>31 and q.z<85 and abs(q.x+26)<18 and g.player.submerged
    local lens=j.seed.worldPosition
    local eye=g.orbit.camera.node.worldPosition
    for i=1,2 do
        local side=i==1 and -1 or 1
        local row=self.paths[i]
        local active=near and (n~=7 or not self.received[i]) and (n~=10 or (q.x+26)*side> -4.)
        if (n==8 or n==9) and g.signals then active=active and g.signals.lit["lens"..i] end
        if active then
            if not row then
                row={}
                self.paths[i]=row
                for k=1,5 do row[k]=g.network:spark() end
                local lamp=row[1]:CreateComponent("Light",LOCAL)
                lamp.lightType=LIGHT_POINT
                lamp.color=Color(.09,.82,1.)
                lamp.range,lamp.radius,lamp.volumetricFogIntensity=4.2,.31,.18
            end
            local exit=n==10
            local bend=V(-26+side*(exit and 7.68 or 6.93),-8.64,exit and 63.1 or 58.)
            local endPoint=V(bend.x,-8.33,exit and 79.7 or 37.)
            local start=n==7 and V(-26,-7.55,66.97) or lens
            local phase=exit and j.timer/3.12 or g.age/3.83
            for k,spark in ipairs(row) do
                local u=(phase-.036*(k-1))%1
                if n==8 or n==9 then u=1.-u end
                local at=u<.32 and start:Lerp(bend,u/.32) or bend:Lerp(endPoint,(u-.32)/.68)
                at=at+V.UP*(.36*sin(u*21))
                local fade=ease(u*11)*ease((1.-u)*11)*ease(((at-eye).length-.5)/2.6)
                spark.enabled=fade>.01
                local turn=side*ease((.41-u)*6.)
                local bank=Q(16*sin(21*u),-36*turn,26*turn+11*sin(u*17))
                spark:SetWorldTransform(at,bank,max(.001,(.226-.031*k)*fade))
                if k==1 then spark:GetComponent("Light").brightness=12.*fade end
            end
        elseif row then
            for _,spark in ipairs(row) do spark.enabled=false end
        end
        if row then g.fx:loop("Gallery"..i,row[1].worldPosition,row[1].enabled,"Relay") end
    end
end

---@param q Vector3
function D:target(i,q)
    if i==1 then return self.west,0 end
    local nearest,gap,rib=bank,math.huge,0
    for k,lamp in ipairs(self.ribs) do
        if not lamp.enabled then
            local point=bank+across*((k-2)*2.18)
            local d=(point-q).length-(k==self.rib and .27 or 0.)
            if d<gap then nearest,gap,rib=point,d,k end
        end
    end
    return nearest,rib
end

---@param q Vector3
function D:nearest(q)
    local east,rib=self:target(2,q)
    self.rib=rib
    local diff=(q-self.west).length-(q-east).length
    if self.first~=0 then self.selected=3-self.first
    elseif diff< -1.5 then self.selected=1
    elseif diff>1.5 then self.selected=2 end
    return self.selected==1 and self.west or east
end

function D:turn(t)
    for i,n in ipairs(self.buoy) do
        local v=t*1.71+i
        local reach=i==1 and ease(self.lift/.82) or 0.
        n.position=V(reach*.95,.143*sin(v)+reach*.83,reach*.17)
        n.rotation=Q(4.*sin(v*.571),(i==1 and -52 or 61)+11.16*sin(.83*v),8.3*sin(v)-reach*24)
        self.lamps[i].brightness=self.received[i] and 11.32 or 17.3+sin(v*3)*2.47+reach*7
    end
end

---@param g ArkSession
function D:deliver(g,i)
    self.received[i]=true
    if self.first==0 then self.first=i end
    self.buoy[i]:GetComponent("StaticModel").enabled=false
    self.lamps[i].color=Color(.103,.873,1.)
    g:effect("remember",self.buoy[i].worldPosition,V.UP,i)
    g.report(string.format("VH/CURRENT delivered=%d first=%d passage=%s",i,self.first,self.passage))
    return i
end

---@param g ArkSession
---@param q Vector3
function D:listen(g,q,still,stroke,dt)
    if not self.received[1] then
        if self.lift>0 then
            self.lift=self.lift+dt
            if self.lift>=.82 then return self:deliver(g,1) end
        else
            self.pause=still and self:byBell(q) and self.pause+dt or 0.
            if self.pause>=.66 then
                self.lift=.001
                g.fx:burst("Sounding",self.west-V.UP,.92)
                if g.sound then g.sound:emit("stroke",self.west,.49,.86) end
            end
        end
    end
    if stroke and not self.received[2] then
        local gap=q-bank
        local along=gap:DotProduct(across)
        local side=gap-across*along
        if abs(along)<4.4 and side.length<3.45 then
            local index=along< -1.08 and 1 or along>1.08 and 3 or 2
            local lamp=self.ribs[index]
            if not lamp.enabled then
                lamp.enabled=true
                self.lit=self.lit+1
                g.fx:flash(bank+across*((index-2)*2.18),false,3.4,6,.53)
                g.fx:flash(lamp.node.worldPosition,false,4.6,12,.74)
                if g.sound then g.sound:emit("spring",nil,.35,.78+.17*index) end
                g.report("VH/RIB index="..index.." lit="..self.lit)
                if self.lit==3 then return self:deliver(g,2) end
                g:feedback("engage",bank+across*((index-2)*2.18))
            end
        end
    end
end

---@param q Vector3
function D:byBell(q)
    return (q-self.west).length<4.38 or (q-self.buoy[1].parent.worldPosition).length<4.95
end

---@param q Vector3
---@param outlet Vector3
function D:byOutlet(q,outlet)
    return q.z>outlet.z+3.5 and q.z<166 and abs(q.x-outlet.x)<5.
end

---@param g ArkSession
---@param q Vector3
function D:crossing(g,q)
    local upper=q.y> -9.1
    if self.passage=="" and abs(q.x+27)<4.8 then
        self.passage=upper and "ray" or "bubble"
        g.report("VH/PASSAGE "..self.passage)
    end
    if upper then return 1.52 end
    for i,at in ipairs(fans) do
        if abs(q.x-at.x)<2.47 and abs(q.z-at.z)<8.2 then
            if not self.visited[i] then
                self.visited[i]=true
                self.chime=.9
                local k=#self.corals+1
                self.corals[k]=i
                self.sparks[k]=self.sparks[k] or g.network:spark()
                self.sparks[k]:SetWorldTransform(at,Q.IDENTITY,.15)
                self.sparks[k].enabled=true
                g.fx:burst("Sounding",at,1.17)
                g.fx:flash(at,false,7.,17.,1.47)
                g.report("VH/REEF light="..i)
            end
        end
    end
    return 1.
end

-- Release the lights from the lens in the order they were collected. The
-- shallow route still lights the channel, without the optional coral trail.
---@param origin Vector3
function D:releaseLights(origin,t)
    for k,i in ipairs(self.corals) do
        local u=(t-.68*(k-1))/1.42
        local spark=self.sparks[k]
        spark.enabled=u>0 and u<1
        if spark.enabled then
            local a=i*2.094+u*3.65
            local r=.62+2.7*u
            local at=origin+V(r*math.cos(a),1.14+4.1*u,r*sin(a))
            spark:SetWorldTransform(at,Q(0,math.deg(a),0),.39*sin(math.pi*u))
        end
    end
end

---@param g ArkSession
---@param q Vector3
function D:carry(g,q,dt)
    self.chime=max(0.,self.chime-dt)
    local lens=g.journey.seed.worldPosition
    local approach=ease((9.-(lens-q).length)/5.4)
    for k,i in ipairs(self.corals) do
        local a=g.age*2.2+k*2.094
        local at=q+V(1.03*math.cos(a),.36+.31*sin(a*1.5),sin(a))
        -- Join the orbit after this specific coral light reaches the strap.
        -- A second pickup must not start the previous light moving again.
        self.sparks[k].enabled=not g.gather:incoming("light",i+3)
        local orbit=lens+V(.95*math.cos(a),.95*sin(a),-.23)
        self.sparks[k]:SetWorldTransform(at:Lerp(orbit,approach),Q(57*sin(a),0,32),.19+.06*sin(a))
    end
end

---@param g ArkSession
---@param q Vector3
function D:relay(g,q,still,stroke,dt)
    if self.breath==1 and stroke then
        self.surge=1.76
        g.fx:burst("Sounding",q-V.UP*.81,.55)
        g:feedback("engage",q)
        if g.sound then g.sound:emit("stroke",q,.49,1.18) end
        g.report("VH/RELAY launch="..q:ToString())
    end
    if still and g.puffers.alongside then
        if self.breath<1 then
            self.breath=min(1.,self.breath+dt/.61)
            if self.breath==1 then
                g:feedback("approach",q-V.UP)
                g.report("VH/RELAY ready="..q:ToString())
            end
        end
    else self.breath=0. end
    self.surge=stroke and max(0.,self.surge-dt) or 0.
    g.player.tow=1.+1.14*ease(self.surge/1.76)
end

-- No steering override. A current amplifies a stroke, never idle drift, and
-- the exit updraft releases on descent or backtracking.
---@param g ArkSession
---@param c ArkCommand
function D:swim(g,c,dt)
    local p,n=g.player,g.journey.step
    p.tow,p.updraft=1.,false
    self.fast=false
    if n>=7 and n<=10 then self:gallery(g,p.root.position) end
    if not p.submerged or g.hp<=0 then return end
    local q=p.root.position
    local stroke=c.x~=0 or c.z~=0
    local still=not stroke and not c.up and not c.boost
    if n>=7 and n<=9 and #self.corals>0 then self:carry(g,q,dt) end
    -- Divers can revisit the lower arch until they take the lens. It is
    -- the first crossing that leaves the seal, not the last one.
    if n>=7 and n<=9 then
        if self.first~=0 and q.x> -38 and q.x< -14.8 and q.z>12 and q.z<34 and q.y< -3. then
            p.tow=self:crossing(g,q)
            self.fast=p.tow>1.
        end
        if self.first~=0 and g.journey.line<=0 and #self.corals==3 and self.chime>.8 then
            g.journey.subtitle,g.journey.line="line.corals",3.
        end
        if n==7 then return self:listen(g,q,still,stroke,dt) end
    elseif n==10 then
        self:relay(g,q,still,stroke,dt)
    elseif n==11 then
        local wheels=g.network.impellers
        local inlet,split,outlet=wheels[1].worldPosition,wheels[2].worldPosition,wheels[3].worldPosition
        if q.z>inlet.z-2 and q.z<outlet.z+2 and (q.x-split.x)^2+(q.y-split.y)^2<3.15^2 then
            self.fast=q.z<split.z-6 or q.y>split.y+.15
            p.tow=self.fast and 1.64 or 1.
        end
        if self:byOutlet(q,outlet) and not c.boost then
            self.pause=still and self.pause+dt or 0.
            if self.pause>.62 and not self.supported and p.depth>1.6 then
                self.supported=true
                g.fx:burst("Sounding",q-V.UP,1.4)
                g:feedback("resolve",q,"done.updraft")
                if g.sound then g.sound:emit("sounding",q,.54,1.28) end
                g.report("VH/UPDRAFT at="..q:ToString())
            end
            p.updraft=self.supported
        else self.pause,self.supported=0.,false end
    end
end
return D
