-- The route describes where to work and what to face once there. Detour chooses
-- the way back from an interruption. The ray controls its depth independently.
local V,Q=Vector3,Quaternion
local KeeperBody=require "Game.KeeperBody"
local min,max,abs,cos,sin,rad=math.min,math.max,math.abs,math.cos,math.sin,math.rad
local range=V(3,6,3)
local function clamp(x,a,b) return min(b,max(a,x)) end
local function norm(x,z) return math.sqrt(x*x+z*z) end
local function toward(x,y,k,dt) return x+(y-x)*(1.-math.exp(-dt*k)) end
local function aim(x,z) return math.deg(math.atan(x,z)) end
local pace={1.42,2.86,1.85,2.67}
local paired={tap={first=.42,last=.598,reply="retap"},vent={first=.33,last=.64,reply="purge"}}
---@class HabitatStop
---@field at Vector3
---@field look Vector3
---@field action string
---@field seconds number
---@type HabitatStop[][]
local routes={
    {
        {at=V(-35,19,-218),look=V(-30,21,-222),action="trim",seconds=3.46},
        {at=V(-30,21,-224),look=V(-34,21,-229),action="graze",seconds=4.38},
        {at=V(-36,21,-227),look=V(-38,21,-229),action="graze",seconds=3.57},
        {at=V(-41,20,-220),look=V(-41,19,-212),action="trim",seconds=4.21},
    },{
        {at=V(-26,-7.55,21),look=V(-17,-8,12),action="sweep",seconds=4.61},
        {at=V(-14,-6.1,12),look=V(-9,-7,15),action="filter",seconds=3.74},
        {at=V(-11,-8.6,25),look=V(-25,-9,36),action="sweep",seconds=4.32},
        {at=V(-36,-6.7,33),look=V(-46,-7,28),action="filter",seconds=4.27},
        {at=V(-44,-9.6,14),look=V(-31,-8,8),action="sweep",seconds=3.81},
    },{
        {at=V(-26,2,203),look=V(-26,2,185),action="vent",seconds=4.82},
        {at=V(-32,2,201),look=V(-36,2,196),action="gauge",seconds=4.51},
        {at=V(-27,2,192),look=V(-26,2,185),action="vent",seconds=4.19},
        {at=V(-20,2,197),look=V(-16,2,202),action="gauge",seconds=4.37},
    },{
        {at=V(-23.38,12,-117),look=V(-24,12,-126),action="tap",seconds=3.62},
        {at=V(-28,12,-104),look=V(-31,12,-98),action="listen",seconds=3.21},
        {at=V(-27,12,-81),look=V(-25,12,-74),action="tap",seconds=4.13},
        {at=V(-24,12,-88),look=V(-22,12,-95),action="listen",seconds=3.63},
    },
}

---@class WildSentry
---@field animal WildMachine
---@field nav NavigationMesh
---@field body PhysicsWorld
---@field cursor integer
---@field id integer
---@field route HabitatStop[]
---@field path Vector3[]|nil
---@field location Vector3
---@field notice number
---@field dwell number
---@field lost number
---@field freeze number
---@field sense number
---@field age number
---@field heading number
---@field lane integer
---@field aimAt Vector3
---@field latest Vector3
---@field winding number
---@field retreat number
---@field stage number
---@field line boolean
---@field owned boolean
---@field event string
---@field meter number
local A={}
A.__index=A
---@param scene Scene
---@param a WildMachine
---@param id integer
function A.new(scene,a,id)
    local nav=scene:GetComponent("NavigationMesh")
    assert(nav.initialized,"missing baked routes")
    local self=setmetatable({nav=nav,animal=a,body=scene:GetComponent("PhysicsWorld"),id=id,
        route=routes[id],location=a.spawn,aimAt=a.spawn,latest=a.spawn,age=0.,meter=0.,
        notice=0.,sense=0.,freeze=0.,lost=0.,
        heading=0.,cursor=1,retreat=0.,winding=0.,dwell=0.,stage=0.,
        owned=false,line=false,event=""},A)
    self:reset()
    return self
end

function A:reset()
    local a=self.animal
    a.node:SetWorldTransform(a.spawn,a.orientation)
    a.speed,a.nod,a.lean,a.t=0.,0.,0.,0.
    a.cycle,a.bloom,a.gait,a.crank=0.,0.,0.,0.
    a.activity,a.progress,a.weight="",0.,0.
    a.listen,a.brace,a.strike=0.,0.,1.
    a.recoil,a.side=1.,0.
    a.bash=nil
    self.bodyBlocked=0.
    a.broadside,a.hammer=0.,0.
    a.portSheet,a.starboardSheet=0.,0.
    a.lastRoot,a.lastForward,a.feet=nil,nil,{}
    a.rider=false
    self.location=self.nav:FindNearestPoint(a.spawn,range)
    self.heading=a.orientation.yawAngle
    self.lane=0
    self.notice,self.age,self.cursor=0.,0.,1
    self.dwell,self.freeze,self.sense,self.winding=0.,0.,0.,0.
    self.path,self.lost=nil,0.
    self.latest,self.aimAt=a.spawn,a.spawn
    self.owned,self.line,self.event=false,false,""
    self.retreat,self.meter=0.,0.
    a.guide=nil
    a:signal(0)
end

---@param p Vector3
---@param q Vector3
function A:visible(p,q)
    local delta=q-p
    if delta.length<.49 then return true end
    local h=self.body:RaycastSingle(Ray(p,delta:Normalized()),delta.length-.34,CollisionLayerStatic)
    return not h.body
end

---@param player ArkPilot
function A:sight(player)
    local a,id=self.animal,self.id
    local n=a.node
    local p=player:point()
    local q=n.worldPosition
    local d=p-q
    local h=norm(d.x,d.z)
    local strike=id==3
    local open=id==4
    if id==1 or id==2 then return false end
    if open and (p.z> -36 or p.z< -156 or p.y<6) then return false end
    if strike and (p.z<173.5 or p.y<.2 or p.y>9) then return false end
    -- Watch a pump cycle from the apron, or creep up behind the bridge tender.
    local reach=strike and (self.notice>.52 and 31 or 14) or 45
    if open and not player.riding and self.notice<.52 then
        reach=player.crouched and 7. or n.worldDirection:DotProduct(d)<0. and 12. or 26.
    end
    return h<reach and self:visible(q+V(0,strike and 2.93 or 1.86,0),p+V(0,1.09,0))
end

-- Space for the explorer and a dismounted grazer in the narrow causeway.
-- Project inward motion onto the contact tangent, then constrain it to Detour.
---@param candidate Vector3
---@param center Vector3
local function separate(candidate,center,radius,limit)
    if abs(center.y-candidate.y)>3.1 then return candidate end
    local x,z=candidate.x-center.x,candidate.z-center.z
    local gap=norm(x,z)
    if gap>=radius or gap<.001 then return candidate end
    local k=min(limit,radius-gap)/gap
    return candidate+V(x*k,0,z*k)
end

-- Hold a lane through the charge and peel off towards the rail. Orienting
-- the head toward the player must not drive the body through them.
---@param q Vector3
---@param point Vector3
---@param player ArkPilot
function A:pass(q,point,player)
    if self.lane==0 or (q-point).length>8. then
        if point.x> -25.38 then self.lane=-1
        elseif point.x< -26.62 then self.lane=1
        elseif self.lane==0 then self.lane=-1 end
    end
    local rail=-26.+3.28*self.lane
    local side=player.riding and 2.58 or 2.32
    local lead=1.13
    if not player.riding and player.mount and q.z>=point.z-.64 then
        -- The inside of this lane may be occupied by the stationary mount.
        -- Round its far shoulder before turning, keeping the rear camera clear.
        local parked=player.mount.node.worldPosition
        if (parked-point).length<3.9 and (parked.x-point.x)*self.lane>0. then
            side,lead=1.05,2.14
        end
    end
    local goal=V(clamp(point.x+self.lane*side,-29.28,-22.72),12,clamp(point.z+lead,-125,-34.2))
    if self.retreat>0 then
        goal=V(rail,12,clamp(self.aimAt.z+4.46,-125,-32.4))
    elseif q.z<point.z-.64 then
        goal=V(rail,12,goal.z)
    end
    return goal, (q-goal).length>1.72 and goal or point
end

---@param player ArkPilot
---@param nextPoint Vector3
---@param look Vector3
---@param clearance number|nil
function A:move(dt,nextPoint,look,speed,player,clearance)
    local a,id=self.animal,self.id
    local n=a.node
    local q=n.worldPosition
    local delta=nextPoint-q
    local gaze=look-q
    local maxRate=id==2 and 69 or id==3 and 96 or 163
    local turn=norm(gaze.x,gaze.z)>.01 and ((aim(gaze.x,gaze.z)-self.heading+180)%360-180) or 0
    local bend=clamp(turn*6.2,-maxRate,maxRate)
    self.heading=self.heading+dt*bend
    a.lean=toward(a.lean,bend/maxRate*(id==3 and -.51 or .79),6,dt)
    local target=norm(delta.x,delta.z)
    local glide=id==2
    local yaw=rad(self.heading)
    local factor=id==3 and 1. or clamp(1.-abs(turn)/136,.08,1.)
    a.speed=toward(a.speed,min(target*3.,speed)*factor,glide and 2.6 or 4.7,dt)
    local course=V(sin(yaw),0,cos(yaw))
    if (id==3 or id==4 or a.guide) and target>.035 then course=V(delta.x/target,0,delta.z/target) end
    local last=self.location
    if a.speed>.009 or id==4 then
        local endpoint=last+course*min(a.speed*dt,target)
        if clearance then
            endpoint=separate(endpoint,player:point(),clearance,7.8*dt)
        elseif id==4 then
            if not player.riding and player.mount then
                endpoint=separate(endpoint,player.mount.node.worldPosition,2.15,16.9*dt)
            end
            endpoint=separate(endpoint,player:point(),player.riding and 2.39 or 2.22,16.9*dt)
        end
        local nextLoc=self.nav:MoveAlongSurface(last,endpoint,range,18)
        if id==3 and player then
            nextLoc=KeeperBody.constrainCrabMove(self,last,nextLoc,self.heading,a:floor(nextLoc),player,dt)
        end
        self.location=nextLoc
        self.meter=self.meter+(nextLoc-last).length
    end
    local w=self.location
    local y=a:floor(w)
    if glide then
        local desired=clamp(nextPoint.y,-11.9,-4.4)+sin(self.age*1.058)*.38
        y=toward(q.y,desired,1.71,dt)
    end
    n:SetWorldTransform(V(w.x,y,w.z),Q(self.heading,V.UP))
end

function A:interrupt(dt)
    local a=self.animal
    -- An unfinished job is worth returning to. Don't replay a finished call
    -- or double knock when the observer steps back during the recovery.
    local pair=paired[a.activity]
    if self.dwell>0. and a.progress>=(pair and pair.last or .49) then
        self.cursor=self.cursor%#self.route+1
    end
    self.path,self.dwell=nil,0.
    a.weight=max(0.,a.weight-dt*5.6)
    if a.weight==0. then a.activity,a.progress="",0. end
end

-- Keep our own waypoints: beta.79 exposes borrowed vectors in the path array.
---@param goal Vector3
function A:plan(goal)
    -- MoveAlongSurface retains the starting Y. Reproject before testing a new
    -- leg or the sweep can start below the hillside after a climb.
    local start=self.nav:FindNearestPoint(self.location,range)
    local finish=self.nav:FindNearestPoint(goal,range)
    if #self.nav:FindPath(start,finish,range)<2 then return end
    local lift=self.id==2 and V.ZERO or V.UP*(self.id==3 and 2. or 1.2)
    local clearance=self.id==3 and 1.18 or .54
    local function lane(from,to)
        if (self.nav:Raycast(from,to,range)-to).length>.3 then return false end
        local delta=to-from
        return not self.body:SphereCast(Ray(from+lift,delta:Normalized()),clearance,delta.length,CollisionLayerStatic).body
    end
    if lane(start,finish) then return {goal} end
    local side=(finish-start):CrossProduct(V.UP):Normalized()
    for _,offset in ipairs({2.4,-2.4,4.8,-4.8}) do
        local mid=self.nav:FindNearestPoint((start+finish)*.5+side*offset,range)
        if lane(start,mid) and lane(mid,finish) then return {V(mid.x,goal.y,mid.z),goal} end
    end
end

---@param q Vector3
function A:patrol(dt,q)
    local a,stop=self.animal,self.route[self.cursor]
    local goal=stop.at
    if norm(goal.x-q.x,goal.z-q.z)<.56 then
        local before=self.dwell/stop.seconds
        self.dwell=self.dwell+dt
        a.activity=stop.action
        a.progress=min(1.,self.dwell/stop.seconds)
        local u=min(1.,a.progress*5.,(1.-a.progress)*5.)
        a.weight=u*u*(3.-2.*u)
        local pair=paired[stop.action]
        local cue=pair and pair.first or .49
        if before<cue and a.progress>=cue then self.event=stop.action end
        if pair and before<pair.last and a.progress>=pair.last then self.event=pair.reply end
        if a.progress>=1. then self:interrupt(dt) end
        return V(q.x,goal.y,q.z),stop.look
    end
    if a.weight>0. then self:interrupt(dt) end
    self.path=self.path or self:plan(goal)
    if not self.path then
        self.cursor=self.cursor%#self.route+1
        return q,q
    end
    local target=self.path[1]
    if #self.path>1 and norm(target.x-q.x,target.z-q.z)<.56 then
        table.remove(self.path,1)
        target=goal
    end
    return target,target
end

---@param player ArkPilot
---@param pressure Pressure
function A:update(dt,player,step,pressure)
    local a,id=self.animal,self.id
    local q=a.node.worldPosition
    local point=player:point()
    local d=(point-q).length
    self.event=""
    if a.rider or self.owned or a.defeated or (id==3 and step>=13) then self:interrupt(dt) end
    if id==3 and step>=13 then
        self.notice,self.winding=0.,0.
        a:signal(-1)
        a.brace=0.
        a.nod=toward(a.nod,.32+.18*cos(a.t*1.7),3.,dt)
        local perch=V(-34,2,205)
        self:move(dt,perch,point,2.3,player)
        return
    end
    if self.owned or a.rider then
        if a.rider then a.defeated=false end
        a:signal(-1)
        a.listen,a.brace,a.strike=0.,0.,1.
        a.nod=toward(a.nod,0.,4.6,dt)
        a.lean=toward(a.lean,0.,6.,dt)
        self.notice=0.
        return
    end
    if a.defeated then
        a.speed=0.
        a.listen,a.brace=0.,toward(a.brace,0.,9.,dt)
        a.nod=toward(a.nod,1.39,3.73,dt)
        a:signal(-1)
        self.notice,self.winding=0.,0.
        return
    end
    if d>102 then a.speed=0. return end
    self.age=self.age+dt
    self.freeze=max(0.,self.freeze-dt)
    self.sense=self.sense-dt
    self.retreat=max(0.,self.retreat-dt)
    if id==2 then
        -- Keep the wings beyond the shoal, out of both approaches to the bell.
        if step==7 and player.submerged and point.z>6 then
            self:interrupt(dt)
            local perch=V(-15.4,-4.64,39.)
            local gap=V(clamp(point.x,-17.4,-10.8),clamp(point.y+.94,-8.2,-4.5),clamp(point.z,30.,34.))
            a.guide=gap
            a.activity,a.progress,a.weight="sweep",clamp((gap.x+18)/9,0.,1.),.85
            self:move(dt,perch,(q-perch).length>2.8 and perch or gap,5.1,player)
            return
        end
        a.guide=nil
    end
    if self.sense<=0 then
        self.sense=.101
        self.line=self:sight(player)
        if self.line then self.latest=point end
    end
    local was=a.alert
    local caged=self.freeze>.0
    if self.line and not caged then
        self.lost=0.
        self.notice=min(1.39,self.notice+dt*1.24)
    else
        self.lost=self.lost+dt
        self.notice=max(0.,self.notice-dt*.362)
    end
    local attack=self.notice>=.96 or (was==2 and self.notice>.522)
    local level=attack and 2 or self.notice>.063 and 1 or 0
    if id==4 and level~=0 then level=-1 end
    if level~=was then
        a:signal(level)
        if id==4 and level<0 then self.event="tap" end
    end
    if id==4 and point.z> -35.9 then attack=false self.winding=0. end
    local mark,face=q,q+a.node.worldDirection
    local speed=pace[id]
    local answering=id==1 and step==3
    local curious=id==1 and not answering and not caged and d<(player.crouched and 2.8 or 5.2)
        and self:visible(q+V.UP*1.52,point+V.UP)
    local idle=not answering and not curious and not caged and self.winding<=0 and self.retreat<=0 and level==0
    if not idle then self:interrupt(dt) end
    if idle then
        mark,face=self:patrol(dt,q)
    elseif curious then
        face=point
    elseif answering then
        -- Present the stirrup on arrival. The rider inherits this heading.
        local gap=norm(point.x-q.x,point.z-q.z)
        face=gap>4.72 and point or q+V(.84,0,.54)
        if gap>3.12 and point.z< -167 and self:visible(q+V.UP*1.52,point+V.UP) then
            mark=point+(q-point)*(2.65/gap)
            face=point
            speed=2.56
        end
        self.winding=0.
    elseif caged then
        self.winding=0.
    elseif self.winding>0 then
        -- The pump holds pressure while anyone is still inside the marked ring.
        local hold=pressure:outside(point) and 0. or .37
        self.winding=max(hold,self.winding-dt)
        face=self.aimAt
        if self.winding<=0 then
            self.event="strike"
            self.retreat=1.07
        end
    elseif self.retreat>0 then
        mark=V(-26+sin(self.age*.629)*9,2,206+cos(self.age)*3)
        face=point
        speed=4.78
    elseif self.lost>0. then
        -- Search the last visible bearing, never track through walls. Replan
        -- from the actual position once suspicion has drained away.
        face=q+Q(36.*sin(self.lost*3.1)*min(1.,self.lost),V.UP)*(self.latest-q)
    elseif level==1 then
        face=self.latest
    elseif attack then
        face=self.latest
        mark=face
        speed=id==3 and 3.91 or 6.34
        if id==3 then
            local diff=q-face
            local dist=max(.04,norm(diff.x,diff.z))
            local side=sin(self.age*.76)*4.86
            local r=10.89+1.77*cos(self.age*.549)
            mark=face+V((r*diff.x+side*diff.z)/dist,0,(r*diff.z-side*diff.x)/dist)
            mark=V(clamp(mark.x,-40,-12),2,clamp(mark.z,189,211.6))
        elseif id==4 then
            mark,face=self:pass(q,point,player)
        end
    end
    if self.event=="strike" then
        a.strike,a.brace=0.,0.
    elseif self.winding>0 then
        local u=min(1.,(1.-self.winding/self.stage)*1.42)
        a.brace=u*u*(3.-2.*u)
    else
        a.brace=toward(a.brace,0.,8.,dt)
    end
    local bow=answering and d<5.6
    local listen=answering and not bow and 1. or curious and .86 or level==1 and not caged and .68 or 0.
    a.listen=toward(a.listen,listen,8.,dt)
    a.nod=toward(a.nod,bow and .93 or 0.,5.2,dt)
    self:move(dt,mark,face,speed,player)
end
return A
