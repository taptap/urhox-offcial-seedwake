-- Shared lens for play, over-shoulder focus and free survey. The library handles wall collision.
require "urhox-libs.Camera.ThirdPersonCamera"
local Meadow=require "Game.Meadow"
local V,Q=Vector3,Quaternion
local max,min,abs=math.max,math.min,math.abs
local obstacles=CollisionLayerStatic|CollisionLayerPlatform|require("Game.Links").lens
local followSpeed=10.
---@class SurveyCamera
---@field camera Camera
---@field physics PhysicsWorld
---@field target Node
---@field focus Node
---@field lens DepthOfField
---@field boom ThirdPersonCameraInstance
---@field yaw number
---@field pitch number
---@field distance number
---@field jiggle number
---@field timer number
---@field free boolean
---@field locked boolean
---@field herb boolean
---@field shoulder number
---@field lead number
---@field saddleReach number|nil
---@field perched boolean|nil
---@field followShot boolean|nil
---@field bowZoom number|nil
---@field bowKick number|nil
---@field swimReach number|nil
---@field swimArm Vector3|nil
---@field rounding boolean|nil
---@field overview number
local M={}
M.__index=M

---@param scene Scene
---@param camera Camera
---@param actor Node
function M.new(scene,camera,actor)
    local modes={
        normal={offset=V(.452,1.498,0),distance=3.72,fov=54.4},
        crouch={offset=V(.621,1.29,.12),distance=3.104,fov=49.2},
        observe={offset=V(.826,1.454,.119),distance=2.83,fov=47.8},
        aquatic={offset=V(.972,1.36,.144),distance=3.267,fov=52.6},
        aiming={offset=V(.691,1.49,.083),distance=2.217,fov=36},
        overlook={offset=V(.73,1.94,.12),distance=2.81,fov=46},
        offering={offset=V(.96,2.37,.12),distance=4.11,fov=49},
        jog={offset=V(.54,1.365,0),distance=3.48,fov=57},
        sprint={offset=V(.62,1.245,0),distance=3.21,fov=64},
        slide={offset=V(.79,.694,0),distance=2.64,fov=65},
        roll={offset=V(.24,1.02,0),distance=4.58,fov=62.},
        riderAim={offset=V(.826,2.84,.174),distance=2.55,fov=42.3},
        perch={offset=V(.59,2.52,.06),distance=4.77,fov=51.},
        duel={offset=V(.86,1.95,0),distance=4.61,fov=62.},
        ride={offset=V(.52,2.197,0),distance=6.311,fov=60.1},
        gallop={offset=V(.34,2.3,.36),distance=7.109,fov=65},
        dive={offset=V(.62,1.14,.29),distance=3.78,fov=59.4},
        surf={offset=V(.52,1.716,0),distance=4.019,fov=58},
        dial={offset=V(.94,1.21,0),distance=5.24,fov=58},
        lift={offset=V(.817,1.177,0),distance=4.115,fov=55.7},
    }
    local boom=ThirdPersonCamera.Create(scene,{modes=modes,initialMode="normal",
        collisionMask=obstacles,nearClip=.083,farClip=12000,
        minDistance=.398,collisionPadding=.241,transitionSpeed=followSpeed,collisionRecoverySpeed=6,collisionApproachSpeed=143})
    local target=scene:CreateChild("Viewer")
    target.position=actor.worldPosition
    local lens=camera.node:GetComponent("DepthOfField")
    lens.focalRange=24
    lens.nearBlurScale=.103
    lens.farBlurScale=.132
    lens.maxBlur=2.62
    local focus=scene:CreateChild("FocusTarget")
    local self=setmetatable({camera=camera,target=target,focus=focus,boom=boom,lens=lens,
        physics=scene:GetComponent("PhysicsWorld"),
        yaw=-2.1,pitch=7.6,free=false,herb=false,shoulder=0.,lead=0.,overview=0.,distance=0.,jiggle=0.,timer=0.,locked=false},M)
    self:follow(.03,actor.position,"normal",V.ZERO,0.)
    return self
end

---@param c ArkCommand
function M:look(dt,c)
    if self.locked then return end
    local scale=c.aim and .077 or .134
    self.yaw=(self.yaw+c.dx*scale+180)%360-180
    self.pitch=max(self.free and -89 or -54,min(self.free and 89 or 72,self.pitch+c.dy*scale))
    if self.free then
        local n=self.camera.node
        n.rotation=Q(self.pitch,self.yaw,0)
        local d=V(c.x,0,c.z)
        local lift=(c.up and 1 or 0)-(c.aim and 1 or 0)
        local movement=n.rotation*d+V(0,lift,0)
        if movement.length>1 then movement=movement:Normalized() end
        n.position=n.position+movement*(dt*(c.boost and 46 or 10))
        self.focus.position=n.position+n.direction*19
        self.lens:FocusOnNode(self.focus)
        self.camera.fov=max(21,min(79,self.camera.fov-c.wheel*3.1))
    end
end

-- The boom starts at the offset shoulder. Tight bends can put that point
-- beyond a rock even though the swimmer is clear. Sweep from the centre of
-- the swim collider as well, including the space occupied by the near plane.
local function clearArm(self,centre,delta)
    local length=delta.length
    if length<.001 then return V.ZERO end
    local direction=delta:Normalized()
    local wall=self.physics:SphereCast(Ray(centre,direction),.21,length,obstacles)
    return wall.body and direction*max(0.,wall.distance-.05) or delta
end

local function swimEye(self,dt,centre,eye,freeSwim)
    local arm=clearArm(self,centre,eye-centre)
    local previous=self.swimArm
    self.rounding=freeSwim and previous and (arm.length<1.8 or self.rounding and (previous-arm).length>.18)
    if self.rounding then
        -- On a tight turn, follow the clear arc behind the swimmer. Test the
        -- last bearing again because the character moved with the current.
        local eased=previous:Lerp(arm,1.-math.exp(-9.*dt))
        local candidate=clearArm(self,centre,eased)
        if candidate.length<1.8 then
            local last=clearArm(self,centre,previous)
            if last.length>candidate.length then candidate=last end
        end
        if candidate.length>arm.length or arm.length>=1.8 and candidate.length>=1.8 then arm=candidate end
    end
    self.swimArm=arm
    local reach=arm.length
    local direction=reach>.001 and arm:Normalized() or V.UP
    -- Close immediately. Give the player a smooth pullback on leaving the wall.
    if self.swimReach and self.swimReach<reach then
        reach=reach-(reach-self.swimReach)*math.exp(-8.5*dt)
    end
    self.swimReach=reach
    local offset=direction*reach
    if reach<1.65 then
        -- Look over the swimmer rather than through the braid when the
        -- shoulder cannot fit. Check the raised position against the ceiling.
        local u=min(1.,(1.65-reach)/1.2)
        local high=offset:Lerp(V.UP*1.18,u*u*(3.-2.*u))
        offset=clearArm(self,centre,high)
    end
    return centre+offset
end

-- When looking uphill, a wing or the passing bridge tender can sit
-- between the lens and the rider. Move up the sight line before it fills
-- the screen. Ease out of cover, never rotate the player's aiming ray.
function M:clearSaddle(g,dt)
    local p=g.player
    if not p.riding or p.mode~="riderAim" then self.saddleReach=nil return end
    local cam=self.camera.node
    local eye,axis=cam.worldPosition,cam.worldDirection
    local centre=p:point()+V.UP*2.6
    local extent=(centre-eye):DotProduct(axis)
    local delta=g.herd[4].node.worldPosition+V.UP*1.38-eye
    local side=delta:DotProduct(axis)
    local separation=(delta-axis*side).length
    local desired=extent
    if side> -2.2 and side<extent-.12 and separation<1.78 then
        local crop=math.sqrt(max(0.,1.78^2-separation^2))
        desired=extent-max(0.,side+crop+.18)
    end
    local tilt=max(0.,axis.y-.105)
    if tilt>0 then desired=min(desired,2.55-2.16*tilt) end
    local distance=min(extent,max(1.25,desired))
    if self.saddleReach and distance>self.saddleReach then
        distance=distance-(distance-self.saddleReach)*math.exp(-dt*7.2)
    end
    self.saddleReach=distance
    local pull=max(0.,extent-distance)
    if pull>.005 then
        local moved=eye+axis*pull
        local offset=cam.worldRight*(min(.32,pull*.23))
        local goal=moved-offset
        cam.worldPosition=centre+clearArm(self,centre,goal-centre)
        self.focus.position=cam.worldPosition+axis*max(1.2,distance)
        self.distance=distance
    end
end

---@param p Vector3
---@param velocity Vector3
function M:follow(dt,p,mode,velocity,impact)
    if self.free or self.locked then return end
    local rolling=mode=="roll"
    local running=mode=="jog" or mode=="sprint" or mode=="slide"
    if mode=="lift" then self.pitch=max(-9.,self.pitch) end
    -- Leave space ahead of a crossing runner without steering the player's view.
    local right=Q(self.yaw,V.UP)*V.RIGHT
    local side=running and max(-1.08,min(.56,velocity:DotProduct(right)*.22)) or 0.
    local response=(rolling or mode=="aiming") and 22. or 7.
    -- The boom checks behind the shoulder. Pull that shoulder in first at railings.
    if rolling or running or mode=="normal" or mode=="crouch" then
        local wall=self.physics:SphereCast(Ray(p+V.UP*1.19,right),.44,1.36,obstacles)
        if wall.body and wall.distance-.70<side then
            side=wall.distance-.70
            if side<self.lead then response=28. end
        end
    end
    self.lead=self.lead+(side-self.lead)*(1.-math.exp(-response*dt))
    -- Let the character rise into frame, then follow the knees through touchdown.
    local old=self.target.position.y
    local dy=p.y-old
    local rate=13.
    if running or mode=="normal" then
        dy=dy-.235*impact
        rate=dy>0 and 6.4 or 18.
    end
    -- Ride the platform rigidly. Alternating between smoothing and snapping at
    -- its cruise speed used to pull the camera through the underside of the dial.
    local y=(mode=="lift" or abs(dy)>1.4) and p.y or old+dy*(1.-math.exp(-rate*dt))
    self.target.position=V(p.x,y,p.z)+right*self.lead
    -- A slow arc around a stationary collector separates the flower from the
    -- head and braids. The normal camera yaw is never rewritten.
    local study=self.herb and (mode=="normal" or mode=="dive")
    local k=study and 4.24 or 7.85
    self.shoulder=self.shoulder+((study and 1. or 0.)-self.shoulder)*(1.-math.exp(-k*dt))
    local lens=study and (mode=="dive" and "aquatic" or "observe") or mode
    if mode=="aiming" and Meadow.cover(p) then lens="overlook" end
    if mode=="ride" then
        if self.followShot then lens="riderAim"
        elseif self.perched then lens="perch" end
    end
    if self.overview>.18 and not rolling then lens="dial" end
    -- Open the tight bow view before the shoulder reaches the ground.
    -- Ease back to the shoulder as the feet settle. Only the boom length,
    -- offset and lens lag behind, never mouse rotation or the wall sweep.
    if rolling then
        if self.boom:GetMode()~="roll" then self.boom:SetTransitionSpeed(30.) end
        self.rollReturn=.32
    elseif self.rollReturn then
        local k=self.rollReturn/.32
        self.boom:SetTransitionSpeed(followSpeed-(mode=="aiming" and 5.8 or 4.)*k*k)
        self.rollReturn=self.rollReturn-dt
        if self.rollReturn<=0. then
            self.rollReturn=nil
            self.boom:SetTransitionSpeed(followSpeed)
        end
    end
    self.boom:SetMode(lens)
    self.timer=self.timer+dt
    local amp=self.jiggle*self.jiggle
    self.jiggle=max(0.,self.jiggle-1.92*dt)
    local pitch=self.pitch-(self.bowKick or 0.)
    if mode=="crouch" then pitch=max(13.2,pitch) end
    pitch=pitch+self.overview*max(0.,min(21.,34.-pitch))
    self.boom:Update(dt,self.target,self.yaw-25.4*self.shoulder+amp*math.sin(self.timer*69),pitch+amp*math.sin(self.timer*93))
    local view=self.boom:GetNode()
    local eye=view.position
    if mode=="dive" or mode=="aquatic" then
        eye=swimEye(self,dt,p+V.UP*.94,eye,mode=="dive")
    else self.swimReach,self.swimArm,self.rounding=nil,nil,nil end
    self.camera.node:SetWorldTransform(eye,view.rotation)
    if self.rounding then
        -- Ease the framing back to the swimmer. Aiming still uses the direct ray.
        local gaze=eye+view.direction*3.25
        local turn=min(1.,(eye-view.position).length*.85)
        self.camera.node:LookAt(gaze:Lerp(p+V.UP*.94+view.direction*.94,turn))
    end
    self.camera.fov=self.boom:GetCamera().fov-3.25*(self.bowZoom or 0.)+.87*(self.bowKick or 0.)
    self.distance=self.boom:GetCurrentDistance()
    local d=mode=="aiming" and 23. or self.distance+.425
    self.focus.position=eye+self.camera.node.worldDirection*d
    self.lens.focalRange=mode=="lift" and 244 or (mode=="aiming" and 17 or 44)
    self.lens:FocusOnNode(self.focus)
end

---@param j IslandVoyage
function M:insert(j)
    -- Cut across the hand and the socket rather than looking through the pack.
    local offset=j.core-j.foot
    local facing=Q(math.deg(math.atan(offset.x,offset.z)),V.UP)
    local u=math.min(1.,j.timer/1.532)
    local aim=j.foot:Lerp(j.core,.54+.17*u)+V.UP*(.74+.18*u)
    local view=self.camera.node
    view.position=aim+facing*V(4.17-.53*u,.78-.55*u,-1.95+1.15*u)
    view:LookAt(aim)
    self.camera.fov=41.5-4.*u
    self.focus.position=j.lantern.worldPosition
    self.lens.focalRange=4.
end

---@param j IslandVoyage
function M:crane(j)
    local t=j.timer
    -- Return to the passenger as we pass the last ring, then open out at sea.
    local shaft=math.sin(math.pi*min(1.,t/5.18))^2
    local bay=math.sin(math.pi*max(0.,min(1.,(t-7.84)/9.42)))^2
    if j.manual then
        local u=min(1.,(t-j.manual)/.85)
        local blend=1.-u*u*(3.-2.*u)
        shaft,bay=shaft*blend,bay*blend
    end
    local view=self.camera.node
    local pull=2.68*shaft+6.37*bay
    -- Keep the eye on the top side of the disc during manual handoff.
    if view.direction.y>0 then pull=min(pull,max(0.,(view.position.y-self.target.position.y-.31)/view.direction.y)) end
    view.position=view.position-view.direction*pull
    self.camera.fov=self.camera.fov-6.7*shaft-9.2*bay
    self.distance=self.distance+pull
end
return M
