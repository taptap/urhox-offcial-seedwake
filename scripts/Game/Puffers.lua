-- One sentry inflates at a time. The warning and pressure front share the same
-- fixed centre and reach, regardless of camera, fish size or the diver's heading.
local V,Q=Vector3,Quaternion
local sin,cos,min,max=math.sin,math.cos,math.min,math.max
local radius,charge,travel,fade=2.15,.98,.42,.22
local hint="toast.puffer"
local function ease(x)
    x=min(1.,max(0.,x))
    return x*x*(3.-2.*x)
end

---@class HoneyPuffer
---@field node Node
---@field mesh StaticModel
---@field screenBit integer
---@field shadowRadius number
---@field screenReach2 number
---@field outsideScreen boolean
---@field home Vector3
---@field heading Quaternion
---@field pos Vector3
---@field neighbours HoneyPuffer[]
---@field goal Vector3|nil
---@field corner Vector3|nil
---@field stop integer
---@field pause number
---@field side number
---@field nursery integer
---@field rank integer
---@field guiding boolean
---@field strokes number
---@field size number
---@field seed number
---@field phase number
---@field heat number
---@field air number
---@class PufferShoals
---@field fish HoneyPuffer[]
---@field screenPlane Plane
---@field screenCenter Vector3
---@field active HoneyPuffer|nil
---@field facing Quaternion
---@field age number
---@field rest number
---@field quiet number
---@field turn integer which half of the distant fish moves in this frame
---@field alongside boolean
---@field spent boolean
---@field told boolean
---@field world PhysicsWorld
---@field boundary StaticModel
---@field wave StaticModel
---@field vent CascadeParticleSystem
---@field relief CascadeParticleSystem
local P={}
P.__index=P

---@param scene Scene
function P.new(scene)
    local pulse=assert(cache:GetResource("XMLFile","Prefabs/PufferPulse.prefab"))
    local function shell()
        local n=scene:InstantiateXML(pulse:GetRoot(),V.ZERO,Q.IDENTITY,LOCAL)
        n.enabled=false
        return n:GetComponent("StaticModel")
    end
    local screen=scene:GetChild("ScreenGlow",true)
    local lamp=screen:GetComponent("Light")
    -- All three baked cones stay in front of the panel and share its exclusive mask.
    local screenBit=lamp.lightType==LIGHT_SPOT and lamp.lightMask==2 and 2 or 0
    local center=screen.worldPosition
    local reach=lamp.range
    for _,spot in ipairs(screen:GetComponents("Light",true)) do
        reach=max(reach,spot.range+(spot.node.worldPosition-center).length)
    end
    local self=setmetatable({fish={},world=scene:GetComponent("PhysicsWorld"),boundary=shell(),wave=shell(),
        screenPlane=Plane(screen.worldDirection,center),screenCenter=center,
        vent=assert(cache:GetResource("CascadeParticleSystem","Effects/PufferVent.effect")),
        relief=assert(cache:GetResource("CascadeParticleSystem","Effects/PufferRelief.effect")),
        facing=Q(0,0,0),age=0.,rest=0.,quiet=0.,turn=0,spent=false,told=false},P)
    for i,n in ipairs(scene:GetChild("Chestnuts"):GetChildren()) do
        local nursery,rank=n.name:match("^Nut(%d+)_(%d+)$")
        local mesh=n:GetComponent("StaticModel")
        local bounds=mesh.model.boundingBox
        local extent=(bounds.center.length+bounds.halfSize.length)*n.scale.x+.5
        local f={node=n,mesh=mesh,home=n.position,heading=n.rotation,screenBit=mesh.shadowMask & screenBit,
            shadowRadius=extent,screenReach2=(reach+extent)^2,outsideScreen=false,
            nursery=assert(tonumber(nursery)),rank=assert(tonumber(rank)),
            size=n.scale.x,seed=(.618034*i)%1,phase=2.403*i,neighbours={}}
        -- Neighbourhoods are fixed: neither fish can leave its own small patch.
        for _,other in ipairs(self.fish) do
            if (f.home-other.home).lengthSquared<4.2^2 then
                f.neighbours[#f.neighbours+1]=other
                other.neighbours[#other.neighbours+1]=f
            end
        end
        self.fish[i]=f
    end
    self:reset()
    return self
end

function P:stop(rest)
    self.active,self.age,self.rest,self.spent=nil,0.,rest,false
    self.boundary.node.enabled,self.wave.node.enabled=false,false
end

---@param f HoneyPuffer
---@param pos Vector3
---@param turn Quaternion
function P:place(f,pos,turn)
    f.node:SetTransform(pos,turn)
    if f.screenBit==0 then return end
    -- Chestnuts is world-aligned. The sphere includes the open petals in every orientation.
    local outside=self.screenPlane:Distance(pos)<-f.shadowRadius or
        (pos-self.screenCenter).lengthSquared>f.screenReach2
    if outside~=f.outsideScreen then
        local mask=f.mesh.shadowMask
        f.mesh.shadowMask=outside and (mask & ~f.screenBit) or (mask | f.screenBit)
        f.outsideScreen=outside
    end
end

function P:reset()
    self:stop(0.)
    self.quiet=0.
    self.alongside=false
    for _,f in ipairs(self.fish) do
        f.heat,f.air=0.,0.
        f.guiding=false
        f.pos,f.goal,f.corner=f.home,nil,nil
        f.stop,f.pause,f.strokes=0,.24+2.64*f.seed,0.
        f.side=f.seed<.5 and -1. or 1.
        self:place(f,f.home,f.heading)
        f.mesh.instanceCustomData=Vector4(f.phase,0.,0.,f.seed)
    end
end

---@param f HoneyPuffer
---@param effect CascadeParticleSystem
local function burst(f,effect)
    CascadeParticle.SpawnEmitterAtLocation(f.node.scene,effect,f.node.worldPosition,
        f.node.worldRotation,V.ONE*f.size,true,CASCADE_POOL_AUTO_RELEASE)
end

---@param from Vector3
---@param delta Vector3
local function clear(world,from,delta)
    return delta.lengthSquared<.0001 or not world:RaycastSingle(Ray(from,delta:Normalized()),delta.length,CollisionLayerStatic).body
end

-- The tide tunnels are outside the ray's horizontal navmesh. Sweep the whole
-- hull through open water, leaving each neighbour a clear berth to return to.
---@param f HoneyPuffer
---@param from Vector3
---@param to Vector3
local function openWater(world,f,from,to)
    local delta=to-from
    local length=delta.lengthSquared
    if length<.0001 then return true end
    local function passes(point,space)
        local along=min(1.,(point-from):DotProduct(delta)/length)
        if along<=0. then return true end
        return (from+delta*along-point).lengthSquared>=space*space
    end
    for _,other in ipairs(f.neighbours) do
        local space=.433*(f.size+other.size)
        if not passes(other.pos,space) or not passes(other.home,space) then return false end
    end
    return not world:SphereCast(Ray(from,delta:Normalized()),.36*f.size,delta.length,CollisionLayerStatic).body
end

---@param f HoneyPuffer
local function plan(world,f)
    local nextStop=(f.stop+1)%3
    local target=f.home
    if nextStop==1 then target=f.home+f.heading*V(.61*f.side,-.27,.93)
    elseif nextStop==2 then target=f.home+f.heading*V(-1.04*f.side,.52,.18) end
    if not openWater(world,f,f.pos,target) then
        -- Try a higher channel, then a lateral one. In a crowded nursery use
        -- a closer feeding patch, but always return to the original berth.
        for _,bend in ipairs({V(0,.87,0),f.heading*V(-.86*f.side,.19,-.41),V(0,-.88,0)}) do
            local via=(f.pos+target)*.5+bend
            if (via-f.home).lengthSquared<1.48^2 and openWater(world,f,f.pos,via) and openWater(world,f,via,target) then
                f.corner=via
                break
            end
        end
        if not f.corner then
            if nextStop~=0 then
                for _,side in ipairs({f.side,-f.side}) do
                    local spot=f.home+f.heading*(nextStop==1 and V(.75*side,-.27,.16) or V(-.53*side,.65,-.28))
                    if openWater(world,f,f.pos,spot) then
                        f.goal,f.side=spot,side
                        return
                    end
                end
                if nextStop==2 and openWater(world,f,f.pos,f.home) then
                    f.goal=f.home
                    return
                end
                f.side=-f.side
            end
            f.pause=.48+f.seed
            return
        end
    end
    f.goal=target
end

---@param f HoneyPuffer
local function forage(world,f,dt,angle)
    f.pause=max(0.,f.pause-dt)
    if not f.goal and f.pause==0. then plan(world,f) end
    local target=f.corner or f.goal
    if target then
        local delta=target-f.pos
        local d=delta.length
        if d<.025 then
            f.pos=target
            if f.corner then f.corner=nil
            else
                f.goal=nil
                f.stop=target==f.home and 0 or f.stop+1
                if f.stop==0 then f.side=-f.side end
                f.pause=(f.stop==1 and 2.41 or 1.76)+.84*f.seed
            end
        else
            local dir=delta/d
            local alignment=f.node.direction:DotProduct(dir)
            local speed=(.53+.25*f.seed)*ease((alignment+.22)/1.1)*min(1.,d*5.)
            local nextPos=f.pos+dir*min(d,speed*dt)
            for _,other in ipairs(f.neighbours) do
                if (nextPos-other.pos).lengthSquared<(.433*(f.size+other.size))^2 and (other.pos-f.pos):DotProduct(dir)>0. then
                    f.goal,f.corner,f.pause=nil,nil,.37+.81*f.seed
                    return f.node.rotation
                end
            end
            f.pos=nextPos
            f.strokes=f.strokes+dt*speed*4.
            local turn=Q()
            turn:FromLookRotation(dir,V.UP)
            return turn*Q(0.,0.,sin(angle*2.)*9.)
        end
    end
    if f.stop==1 then
        local peck=ease(1.-math.abs(f.pause-1.64)*2.7)+ease(1.-math.abs(f.pause-.83)*3.6)
        return f.heading*Q(17.+39.*peck,23.*f.side,8.*sin(angle))
    elseif f.stop==2 then
        return f.heading*Q(-17.+7.*sin(angle),-f.side*44.*sin(2.2*f.pause),f.side*19.)
    end
    return f.heading*Q(4.*cos(angle),12.*sin(angle*.81),5.*sin(angle*1.31))
end

---@param diver Vector3
---@param g ArkSession|nil
function P:warn(diver,g)
    local nearest=radius*radius
    for _,f in ipairs(self.fish) do
        local at=f.node.position
        local delta=diver-at
        local d=delta.lengthSquared
        if d<=nearest and clear(self.world,at,delta) then
            self.active,nearest=f,d
        end
    end
    local f=self.active
    if not f then return end
    -- Face the approach once. Swimming overhead or behind the fish must not spin it.
    local origin=f.node.position
    local delta=diver-origin
    self.facing=f.node.rotation
    if delta.lengthSquared>.01 then self.facing:FromLookRotation(delta:Normalized(),V.UP) end
    self.boundary.node:SetTransform(origin,Q.IDENTITY,V.ONE*(2.*radius))
    self.boundary.node.enabled=true
    self.wave.node.position=origin
    if g and g.sound then g.sound:emit("puff",origin,.34,.92+.17*f.seed) end
    if g and not self.told and g.journey.visible<=0 then
        g.journey:notify(hint,charge+travel)
        self.told=true
    end
end

---@param diver Vector3
---@param g ArkSession|nil
function P:pressure(t,dt,diver,g)
    if not self.active and self.rest<=0 then self:warn(diver,g) end
    local f=self.active
    if not f then return end
    local origin=self.wave.node.position
    local delta=diver-origin
    -- A little hysteresis at the lip keeps a circling swimmer from retriggering the cue.
    if self.age<charge and delta.length>radius+.3 then
        self:stop(.7)
        if g and g.journey.toast==hint then g.journey.visible=0. end
        return
    end
    local before=self.age
    self.age=before+dt
    local u=(self.age-charge)/travel
    self.boundary.instanceCustomData=Vector4(min(1.,self.age/charge),0.,1.-ease(u),0.)
    if u<0 then return end
    if before<charge and g and g.sound then g.sound:emit("stroke",origin,.46,.78) end
    local front=.43*f.size+(radius-.43*f.size)*ease(u)
    self.wave.node.scale=V.ONE*(2.*front)
    self.boundary.node.enabled=u<1.
    self.wave.node.enabled=true
    self.wave.instanceCustomData=Vector4(min(1.,u),1.,1.-ease((self.age-charge-travel)/fade),0.)
    -- Sample the last sweep even if a long frame crosses the entire wave.
    if not self.spent and before<charge+travel and delta.length<=front then
        self.spent=true
        if g and g.bruise<=0 and g.hp>0 and clear(self.world,origin,delta) then
            g.hp=max(0.,g.hp-2.)
            g.hurt=max(g.hurt,.18)
            g.journey.survive=0.
            if g.driver then g.report("VH/GRAZE "..f.node.name.." hp="..g.hp.." t="..t) end
        end
    end
    if self.age>=charge+travel+fade then self:stop(1.74) end
end

-- The nursery by the bell gathers at the pickup. Beyond the chart, successive
-- families follow for one stretch, then turn back at the next pump.
---@param f HoneyPuffer
---@param diver Vector3
---@param g ArkSession
local function escort(f,diver,g)
    local i,k=f.nursery,f.rank
    if i==2 and g.journey.step==7 and not g.dial.received[1] then
        local spot=g.dial.west+V(-.43+1.31*cos(k*2.4),-.62+.43*sin(k*3.83),1.49*sin(k*2.4))
        return spot,(diver-g.dial.west).length<8.5 and g.dial.lift==0.
    end
    if i==7 and g.journey.step==7 and #g.dial.corals>0 and (diver-f.home).lengthSquared<11^2 then
        return diver+V(1.8*cos(k*2.4),-1.3+.57*sin(k*2.4),1.9*sin(k*2.4)),g.dial.chime>.26
    end
    if not g.journey.key or i<10 or k>4 then return end
    local distance=diver.z-f.home.z
    if distance< -6 or distance>(i==15 and 34 or 19) or math.abs(diver.x-f.home.x)>8 then return end
    local side=k%2==0 and -1 or 1
    local rising=i==15 and diver.z>g.network.impellers[3].worldPosition.z+2.
    local depth=rising and -.97-.18*k or -.43+.82*sin(k*2.1)
    if i<14 and (g.dial.breath>0 or g.dial.surge>0) then
        -- Swim abreast during the push rather than cutting back across the camera.
        local aside=g.dial.surge>0 and 2.05 or 1.49
        return diver+Q(g.player.yaw,V.UP)*V(side*(aside+.14*k),depth,1.34+.37*k),g.dial.breath>0
    end
    local at=diver+V(side*(1.32+.33*cos(k)),depth,rising and .55*k or -.38-.32*k)
    if i>=14 then
        at=V(max(-27.92,min(-24.08,at.x)),at.y,at.z)
    elseif diver.z>86 and diver.z<108 then
        -- Before the two aisles join, lead the diver around the rock. A
        -- trailing fish would cross the lens while the camera rounds it.
        local bend=ease((diver.z-86)/5.)*ease((108-diver.z)/5.)
        local inward=max(-1.,min(1.,(-26.-diver.x)/5.))
        local lane=V(side*(1.41+.14*k)+inward*1.3,-1.23+.55*sin(k*2.1),.24+.39*k)
        at=at:Lerp(diver+lane,bend)
    end
    return at,false
end

---@param t number
---@param dt number
---@param diver Vector3|nil
---@param g ArkSession|nil
function P:update(t,dt,diver,g)
    self.rest=max(0.,self.rest-dt)
    self.quiet=max(0.,self.quiet-dt)
    if g and diver and g.player.resonating>0 then
        if self.active then
            burst(self.active,self.relief)
            if g.journey.visible<=0 or g.journey.toast==hint then
                g.journey:notify("toast.puffer_calm",2.1)
            end
        end
        self.quiet=4.
    end
    self.alongside=false
    local helping=g and diver and ((g.journey.step>=7 and diver.z<48) or g.journey.key)
    local soothed=self.quiet>0 or helping
    if diver and not soothed then self:pressure(t,dt,diver,g)
    elseif self.active then self:stop(0.) end

    local fill=self.age/(charge*.77)
    local blend=1.-math.exp(-dt*4.7)
    local eye=diver or (g and g.player:point())
    local sight=helping and g.journey.step==11 and g.player.aiming and g.orbit.camera.node
    self.turn=1-self.turn
    for i,f in ipairs(self.fish) do
        local active=f==self.active
        local previous=f.air
        local dt=dt
        if eye and not active and not f.guiding and previous==0. and f.heat==0. then
            -- Out of sight they wait. Far away every second frame will do.
            local gap=(eye-f.pos).lengthSquared
            if gap>76.^2 then goto away end
            if gap>27.^2 then
                if i%2==self.turn then goto away end
                dt=dt*2.
            end
        end
        f.air=max(active and ease(fill) or 0.,f.air-dt*1.8)
        f.heat=max(active and ease(fill*1.9) or 0.,f.heat-dt*2.6)
        local angle=t*(.86+.22*f.seed)+f.phase
        local turn=f.heading
        local spot,inflating
        if helping then spot,inflating=escort(f,diver,g) end
        if sight and f.nursery>=10 and (f.pos-diver).lengthSquared<36 then
            -- Keep the pump visible when looking down at its turning core.
            -- Use the fish's current side, so it needn't cross the reticle.
            local delta=f.pos-sight.worldPosition
            local side=delta:DotProduct(sight.worldRight)
            local ahead=delta:DotProduct(sight.worldDirection)
            if ahead>0 and ahead<7. and (spot or math.abs(side)<1.4) then
                local lane=side<0 and -1 or 1
                local goal=spot or f.pos
                local gap=1.18+.15*f.rank-lane*(goal-sight.worldPosition):DotProduct(sight.worldRight)
                if gap>0 then spot=goal+sight.worldRight*(lane*gap) end
            end
        end
        if spot and f.nursery>=10 and f.nursery<=13 and (diver-f.pos).lengthSquared<5^2 then
            self.alongside=true
        end
        if spot or f.guiding then
            local delta=(spot or f.home)-f.pos
            local length=delta.length
            f.guiding=spot~=nil or length>.15
            f.goal,f.corner=nil,nil
            if length>.02 then
                local speed=spot and (f.nursery==2 and 2.4 or 8.9) or 3.44
                local stride=delta*min(1.,dt*4.8,dt*speed/length)
                if clear(self.world,f.pos,stride) then
                    f.pos=f.pos+stride
                    f.strokes=f.strokes+stride.length*3.
                end
                turn=Q()
                turn:FromLookRotation(delta:Normalized(),V.UP)
            end
            if inflating then
                if f.nursery>=10 then
                    turn=Q(g.player.yaw+(f.rank%2==0 and 130 or -130),V.UP)
                end
                f.air=min(f.nursery>=10 and .72 or 1.,previous+dt*1.8)
                f.heat=f.air*.64
            elseif previous>=.5 and f.air<.5 then burst(f,self.relief) end
            if spot and g and g.dial.supported and f.nursery==15 and diver.y< -1.7 and (t+f.seed)%.76<dt then
                burst(f,self.relief)
            end
        elseif active then
            turn=self.facing
        elseif diver and (diver-f.pos).lengthSquared<2.83^2 then
            -- Look, don't pursue. A neighbour's alarm travels out through the shoal.
            local delta=diver-f.pos
            local side=(f.heading*V.RIGHT):DotProduct(delta)/max(.65,delta.length)
            local lag=self.active and self.age-(self.wave.node.position-f.pos).length*.11 or 0.
            local startle=ease(lag*6.)*ease((.83-lag)*2.)
            turn=f.heading*Q(-9.-21.*startle,38.*side,side*(16.+14.*startle))
        elseif eye and (eye-f.home).lengthSquared<62^2 then
            local before=f.pause
            turn=forage(self.world,f,dt,angle)
            -- The second bite dislodges a small cloud of plankton at the lip.
            if f.stop==1 and before>.72 and f.pause<=.72 and (eye-f.pos).lengthSquared<12^2 then
                CascadeParticle.SpawnEmitterAtLocation(f.node.scene,self.relief,f.node:LocalToWorld(V(0,-.04,.37)),
                    f.node.worldRotation,V.ONE*(.24*f.size),true,CASCADE_POOL_AUTO_RELEASE)
            end
        end
        local pos=active and self.wave.node.position or f.pos+V.UP*(.047*sin(angle)*(1.-f.heat))
        self:place(f,pos,f.node.rotation:Slerp(turn,blend))
        f.mesh.instanceCustomData=Vector4(t*(3.4+.759*f.seed)+f.phase+f.strokes+1.5*f.heat,f.air,f.heat,f.seed+(soothed and not inflating and 1 or 0))
        if previous<.46 and f.air>=.46 then burst(f,self.vent) end
        ::away::
    end
end
return P
