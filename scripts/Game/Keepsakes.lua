-- Keepsakes have their own proximity and lifetime, never a quest gate.
local V,Q=Vector3,Quaternion
local sin,cos,min,max=math.sin,math.cos,math.min,math.max
local Save=require "Game.Save"
local K={}
K.__index=K

-- How many there are of each kind. Their words are memory.N, treasure.N and lantern.N.
K.totals={memory=6,light=8,sea=6}

function K.new(g,works)
    local self=setmetatable({items={},stars={},catch={},reefs={}},K)
    local library=assert(cache:GetResource("XMLFile","Prefabs/Heirlooms.prefab"))
    local originals=g.scene:InstantiateXML(library:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL)
    local beam=assert(cache:GetResource("XMLFile","Prefabs/MemoryLight.prefab"))
    local names={"HeirloomKnot","HeirloomStool","HeirloomDrawing","HeirloomBadge"}
    local function add(kind,index,at,first,last,colour)
        local relic=kind=="memory"
        local node=relic and assert(originals:GetChild(names[index-2])) or works:charm(kind..index,colour)
        local item={kind=kind,index=index,node=node,at=at,first=first,last=last,
            scale=kind=="light" and 1.24 or .85,clasp=works:clasp("Spent"..kind..index)}
        if relic then
            item.scale=index==4 and 1.07 or index==6 and 1.17 or 1.
            item.beam=g.scene:InstantiateXML(beam:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL)
            item.lamp=assert(item.beam:GetComponent("Light"))
        end
        self.items[#self.items+1]=item
        if kind=="light" and index>6 then self.catch[index]=item end
    end
    -- Height samples are not available until the shore tile has streamed in.
    local function land(x,z) return V(x,0,z) end
    add("light",1,land(-21.75,-252.4),1,3,"Gold")
    add("light",7,V(-37.34,3.28,192.85),12,14,"Gold")
    add("light",8,V(-16.48,3.28,198.52),12,14,"Gold")
    add("memory",3,land(-20.6,-278.7),1,4,"Ivory")
    add("memory",4,land(-37.45,-243.3),1,4,"Ivory")
    -- In front of the chart's crossbeam and clear of the keeper's return lane.
    add("memory",5,V(-29.84,-6.14,65.82),10,10,"Ivory")
    add("memory",6,V(-42.05,3.29,198.86),12,14,"Ivory")
    for i,at in ipairs({V(-40.5,-10.92,15.1),V(-10.25,-7.41,28.6),V(-27,-14.44,23.21),
        V(-21.3,-8.5,41.62),V(-17.52,-6.21,76.8),V(-27.47,-11.4,116.3)}) do
        add("sea",i,at,i<=4 and 7 or i==5 and 10 or 11,i<=4 and 9 or i==5 and 10 or 11,"Cerulean")
    end
    for i,at in ipairs(g.dial.fans) do
        self.reefs[i]={rest=at+V.UP*3.3,clasp=works:clasp("ReefMark"..i)}
    end
    for i=1,8 do self.stars[i]=works:charm("Reunion"..i,"Gold") end
    self:reset()
    return self
end

local pages={light=1,memory=2,sea=3}

-- Text id of a find.
function K.title(kind,i)
    if kind=="light" then return "lantern."..i end
    return (kind=="memory" and "memory." or "treasure.")..i..".name"
end

function K:reset()
    self.seen={memory={},light={},sea={}}
    self.count={memory=0,light=0,sea=0}
    self.notices,self.near={},nil
    self.photo,self.exposure=nil,0.
    for _,a in ipairs(self.items) do
        a.node.enabled=false
        if a.beam then
            a.beam.enabled=false
            a.node.scale=V.ONE*a.scale
        end
        a.clasp.enabled=false
        a.flight,a.rest=nil,nil
    end
    for _,a in ipairs(self.reefs) do a.clasp.enabled=false end
    for _,n in ipairs(self.stars) do n.enabled=false end
end

function K:save()
    local out={}
    for kind,seen in pairs(self.seen) do
        out[kind]={}
        for i=1,K.totals[kind] do out[kind][i]=seen[i] or false end
    end
    return out
end
function K:load(_,data)
    for kind,total in pairs(K.totals) do
        for i=1,total do
            if data[kind] and data[kind][i] then
                self.seen[kind][i]=true
                self.count[kind]=self.count[kind]+1
            end
        end
    end
end

function K:collect(g,kind,i,source,item)
    if self.seen[kind][i] then return false end
    self.seen[kind][i]=true
    self.count[kind]=self.count[kind]+1
    local n=self.count[kind]
    -- Each receipt keeps its own total, even when several drops arrive together.
    self.notices[#self.notices+1]={kind=kind,index=i,title=K.title(kind,i),
        page=pages[kind],count=n,total=K.totals[kind],age=0.,duration=3.4}
    local j=g.journey
    if kind~="light" and j.line<=0 then j.subtitle,j.line=(kind=="memory" and "memory." or "treasure.")..i..".line",4.75 end
    g.gather:take(g,kind,i,source,item,self.notices[#self.notices])
    g.report(("VH/KEEPSAKE %s id=%d count=%d"):format(kind,i,n))
    Save.touch()
    return true
end

function K:memory(g,i,at)
    if self:collect(g,"memory",i,at) then self.notices[#self.notices].photo=i end
end

-- Keep the queue paused whenever the receipt lane is unavailable.
function K:receipt(g)
    if g.duel.active or g.homeward.filming or g.journey.up or g.hp<=0 or not g.player.active then return end
    if g.visor and g.visor.perf and g.journey.awards[1] then return end
    local notice=self.notices[1]
    if notice and not notice.waiting then return notice end
end

local function clamp(x) return min(1.,max(0.,x)) end

local function clasp(a,active,eye,q)
    -- Recess the empty setting under its old pickup height. In particular,
    -- a wind light that passes the near plane must not fill the view.
    local at=a.rest
    local fade=active and at and clamp((16.-(q-at).length)/4.) or 0.
    if a.flight then fade=fade*clamp(a.flight*4.) end
    a.clasp.enabled=fade>.001
    if a.clasp.enabled then
        local toEye=eye-at
        local distance=toEye.length
        if distance<1.16 then a.clasp.enabled=false return end
        a.clasp:SetWorldTransform(at,Q(V.FORWARD,toEye:Normalized()),.84*fade*clamp((distance-1.15)/2.4))
    end
end

-- The old belongings have a physical silhouette, warm grazing light and
-- sunlit threads. Only the threads face the eye directly. Keep the props
-- upright and rocking slowly so their broad face is readable on approach.
local function heirloom(a,at,eye,t)
    local v=eye-at
    local dist=v.length
    local yaw=math.deg(math.atan(v.x,v.z))
    local tilt=a.index==4 and -12. or -4.
    a.node.worldRotation=Q(tilt+3.*sin(t*1.7),yaw+18.*sin(t*.84+a.index),4.*sin(t*1.51))
    local far=clamp((dist-6.)/27.)
    local pulse=.93+.07*sin(t*3.4+a.index)
    local height=(3.08+1.25*far)*pulse
    local face=Q(yaw,V.UP)
    a.beam.enabled=dist<78. and dist>.72
    if a.beam.enabled then
        a.beam:SetWorldTransform(at+V.UP*(height*.18)-face*V.FORWARD*.33,
            face*Q(90,V.RIGHT),V(1.65+far*.84,1.,height))
        a.lamp.brightness=(a.index==5 and 3.92 or 5.72)*pulse
    end
end

-- The red-sail shot and the shoulder camera can be hundreds of metres
-- apart. Resolve facing and light range against the camera actually drawn.
function K:present(g)
    local eye=g.orbit.camera.node.worldPosition
    for _,a in ipairs(self.items) do
        if a.beam and a.node.enabled and not a.flight then
            heirloom(a,a.node.worldPosition,eye,g.age)
        end
    end
end

function K:update(g,dt)
    local j,p,t=g.journey,g.player,g.age
    local step,q,eye=j.step,p:point()+V.UP*.94,g.orbit.camera.node.worldPosition
    local free=not g.duel.active and not j.up
    local showClasps=free and not (g.signals.drawing or g.signals.down or g.signals.focus)
    local notice=self:receipt(g)
    self.exposure=max(0.,self.exposure-dt)
    if notice then
        if notice.age==0. then
            self.photo=notice.photo
            self.exposure=notice.photo and 4.72 or 0.
        end
        if #self.notices>1 and notice.duration==3.4 then
            notice.duration=min(3.4,max(1.65,notice.age+.36))
        end
        notice.age=notice.age+dt
        if notice.age>=notice.duration then table.remove(self.notices,1) end
    end
    self.near=nil
    for i=1,2 do
        if g.homeward.lit[i] and not self.seen.light[1+i] then
            self:collect(g,"light",1+i,g.signals.byId["bell"..i].at)
        end
    end
    for _,i in ipairs(g.dial.corals) do
        if not self.seen.light[i+3] then self:collect(g,"light",i+3,g.dial.fans[i]) end
    end
    for i,reef in ipairs(self.reefs) do
        clasp(reef,showClasps and step>=7 and step<=9 and self.seen.light[i+3],eye,q)
    end
    local nearest=9.
    for _,a in ipairs(self.items) do
        local k,i=a.kind,a.index
        local hot=k=="light" and i>6
        local active=step>=a.first and step<=a.last and free
        if hot then
            local valve=g.pressure.valves[i-5]
            active=active and valve and valve.opened or false
        end
        if i==6 and k=="memory" then active=active and g.pressure.count==3 end
        if active and a.first==1 and a.at.y==0 then
            if p.coast:IsCollisionReady(a.at) then
                a.at=V(a.at.x,p.coast:GetHeight(a.at)+1.16,a.at.z)
                if g.driver then g.report("VH/ANCHOR "..k..i.." "..a.at:ToString()) end
            else active=false end
        end
        local taken=self.seen[k][i]
        if taken then
            clasp(a,active and showClasps,eye,q)
        elseif active then
            local at
            a.node.enabled=true
            if a.beam then
                at=a.at+V.UP*((i<=4 and .24 or .04)+.088*sin(1.83*t+i))
                a.node.worldPosition=at
            else
                local fly=k=="light" and i==1 and 1.92 or .21
                at=a.at+V(fly*sin(1.14*t+i),(.14+fly*.12)*sin(t*2.25+i),fly*cos(.87*t+i))
                a.node:SetWorldTransform(at,Q(0,t*54+35*i,11*sin(t*1.72)),a.scale)
            end
            local d=(at-q).length
            local take=not hot and d<1.96 or hot and d<2.75 and g.hero.carry.blocking
            if take and g.hp>0 then
                if a.beam then a.beam.enabled=false end
                a.rest=at-V.UP*.34
                self:collect(g,k,i,at,a)
                g.fx:burst(p.submerged and "Sounding" or "Splice",at,.31)
            elseif d<nearest then
                nearest=d
                self.near={at=at,label=hot and (g.duel.slot==2 and "near.catch" or "near.catch_bow") or k=="light" and "near.chase" or k=="memory" and K.title(k,i) or "near.sea"}
            end
        else
            a.node.enabled=false
            if a.beam then a.beam.enabled=false end
        end
    end
end

-- The crane can cut back through the ring. Use the final camera transform so
-- a lantern close to the lens never grows across the archer or the reticle.
function K:reunion(g)
    local eye=g.orbit.camera.node
    local origin,forward=eye.worldPosition,eye.worldDirection
    local t,u=g.age,min(1.,g.journey.timer*.55)
    for i,n in ipairs(self.stars) do
        if self.seen.light[i] then
            local a=.31*t+i*math.pi/4
            local r=3.33+sin(t+i)*.32
            local at=g.network.position+V(r*cos(a),.53+u*(1.11+.57*sin(t*1.67+i)),r*sin(a))
            local depth=(at-origin):DotProduct(forward)
            n.enabled=depth>1.12
            if n.enabled then n:SetWorldTransform(at,Q(0,28*t,0),min(1.,(depth-1.1)*.145)) end
        end
    end
end
return K
