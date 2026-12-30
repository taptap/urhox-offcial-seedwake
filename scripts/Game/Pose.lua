-- Locomotion mixer, inertial dress and two-link IK for the surveyor.
local V,Q=Vector3,Quaternion
local petal=require "Game.Petal"
local rig=require "Game.PetalRig"
local bow=require "Game.BowRig"
local links=require "Game.Links"
local combatPose=require "Game.CombatPose"
local solve=links.solve
local sin,min,max,abs=math.sin,math.min,math.max,math.abs
-- Align the hinge with the orbital plane. Closing on a global axis lifts the outer canthus.
local hingeL,hingeR=V(.933,0,.359),V(.933,0,-.359)
local states={Ground=0,Crouch=1,Leap=2,Land=3,Slide=4,Saddle=5,Dive=6,Resonate=7,Draw=8,Release=9,Inspect=10,Splice=11,Hit=12,Jog=13,Sprint=14}
---@class ExpeditionPose
---@field actor Node
---@field model Node
---@field ink table
---@field lens Node
---@field charging number
---@field offer number|nil
---@field showing boolean
---@field pads StaticModel[]
---@field mesh AnimatedModel
---@field fsm AnimationStateMachine
---@field terrain WorldTerrain
---@field solids PhysicsWorld
---@field sims KawaiiPhysics[]
---@field bones table<string, Node>
---@field elapsed number
---@field speed number
---@field pitch number
---@field yaw number
---@field lift number
---@field draw number
---@field range number
---@field wind number
---@field wake number
---@field ripple number
---@field leadArm integer
---@field state string
---@field touching boolean
---@field replant number
---@field striding boolean
---@field push number
---@field turn number
---@field impact number
---@field anchors table<number,Vector3|table>
---@field carry table|nil
---@field bowFrame Quaternion|nil
---@field lastAim Quaternion|nil
---@field archery table|nil
---@field raise number
---@field survey number
---@field rest number
---@field adjust number
---@field observing boolean
---@field contactFeet table<number,Vector3>|nil
local M={}
M.__index=M

---@param scene Scene
---@param terrain WorldTerrain
function M.new(scene,terrain)
    local actor=scene:GetChild("Trailblazer")
    local node=actor:GetChild("Neris")
    local mesh=node:GetComponent("AnimatedModel")
    ---@type table<string,Node>
    local bones={}
    for i=0,mesh.skeleton.numBones-1 do
        local part=mesh.skeleton:GetBone(i)
        bones[part.name]=part.node
    end
    -- LoadXML also restores the authoring hierarchy. Only the live skeleton
    -- receives the pose and foot IK; keep the strands' local bind offset.
    local strands=assert(node:GetChild("Filament",true))
    local head=assert(bones[rig.name("Head")])
    if strands.parent~=head then head:AddChild(strands) end
    rig.attach(bones)
    local sims=node:GetComponents("KawaiiPhysics")
    assert(#sims==3,"garment binding")
    local fsm=node:GetOrCreateComponent("AnimationStateMachine")
    local definition=assert(cache:GetResource("JSONFile","FSM/Neris.fsm"))
    assert(fsm:LoadFromJSONFile(definition),"expedition FSM")
    assert(fsm:GetNumLayers()==5,"Petal layer contract")
    fsm:Start()
    local ink=require("Game.InkBow").new(scene)
    local self=setmetatable({
        pads={actor:GetChild("TreadL"):GetComponent("StaticModel"),actor:GetChild("TreadR"):GetComponent("StaticModel")},
        actor=actor,model=node,ink=ink,lens=ink.bow,showing=false,charging=1.,mesh=mesh,terrain=terrain,solids=scene:GetComponent("PhysicsWorld"),sims=sims,fsm=fsm,bones=bones,state="Ground",
        striding=false,push=0.,turn=0.,impact=0.,anchors={},raise=0.,bowCarry=0.,freeHand=0.,rest=0.,survey=0.,adjust=0.,
        elapsed=0.,speed=0.,lift=0.,leadArm=0,pitch=0.,yaw=0.,draw=0.,touching=true,replant=1.,range=0.,wind=0.,wake=0.,ripple=0.
    },M)
    self.layered=true
    return self
end

-- Only live ground input drives the weight transfer. Portraits, rides and
-- scripted motion already have their own root and support poses.
function M:balance(dt,active,dv,dyaw)
    self.striding=active
    if not active then
        self.turn,self.push=0.,0.
        self.anchors[1],self.anchors[2]=nil,nil
        return
    end
    local step=max(dt,.001)
    local push=max(-1.,min(1.,dv/(step*25.)))
    local turn=max(-1.,min(1.,dyaw/(step*620.)))
    self.push=self.push+(push-self.push)*(1.-math.exp(-dt*14.))
    self.turn=self.turn+(turn-self.turn)*(1.-math.exp(-dt*21.))
end

-- Pivot the stroke about the rest pelvis (atelier/Bind.py). The physical
-- sphere, camera boom and the player's navigation position stay independent.
local pelvisPivot=V(0,.918,.032)
---@param point Vector3
---@param bearing Quaternion
---@param tilt number
function M:stroke(point,bearing,tilt)
    local pitch=Q(tilt,V.RIGHT)
    self.actor:SetWorldTransform(point+bearing*(pelvisPivot-pitch*pelvisPivot),bearing*pitch)
end

-- The wrist furthest forward is about to press down. Listen for its return
-- towards the chest. The two thresholds reject jitter and the tread blend.
---@return integer,Vector3
function M:pull()
    if self.state~="Dive" or self.speed<=.96 or self.fsm:GetCurrentState(0)~="Dive" then
        self.leadArm=0
        return 0,V.ZERO
    end
    local l=self.bones.HandL.worldPosition
    local r=self.bones.HandR.worldPosition
    local lead=(r-l):DotProduct(self.actor.worldDirection)
    local side=self.leadArm
    if side~=0 and lead*side<.216 then
        self.leadArm=0
        return side,side>0 and r or l
    end
    if abs(lead)>.40 then self.leadArm=lead>0 and 1 or -1 end
    return 0,V.ZERO
end

function M:animate(dt,stance,speed,storm)
    assert(states[stance],stance)
    -- While travelling, only the listening gesture overrides the gait.
    local listening=self.striding and stance=="Resonate"
    if stance=="Ground" and self.observing and speed<.39 then stance="Inspect" end
    if stance=="Ground" and (self.offer or 0)>0 then listening=true end
    self.fsm:SetBool("listening",listening)
    if listening then stance="Ground" end
    self.elapsed=self.elapsed+dt
    if self.state~=stance and (self.state=="Dive" or self.state=="Saddle" or self.state=="Leap"
        or self.state=="Inspect" or self.state=="Slide") then self.replant=0. end
    self.replant=min(1.,self.replant+dt*(self.state=="Leap" and 10. or 5.8))
    -- Boarding moves the root straight to the saddle socket. A blend from
    -- the previous ground pose would carry the rider through the hull. Move
    -- the cloth support to the sloped rear bolster before the next substep.
    if self.state~=stance and (self.state=="Saddle" or stance=="Saddle") then
        local cape=self.sims[2] --[[@as KawaiiPhysics]]
        local floor=cape:GetPlanarLimit(0)
        local ride=stance=="Saddle"
        if ride or stance=="Ground" then self.fsm:ForceState(stance,0) end
        floor.offsetLocation=ride and V(0,1.095,-.398) or V(0,.079,0)
        floor.offsetRotation=Q(V.FORWARD,ride and V(0,1,-.302):Normalized() or V.UP)
        assert(cape:SetPlanarLimit(0,floor))
        for _,sim in ipairs(self.sims) do sim:ResetDynamics() end
    end
    self.armStep=dt
    self.state,self.speed=stance,speed
    if stance~="Ground" then
        self.anchors[1],self.anchors[2]=nil,nil
        self.fsm:SetInt("stance",self.fsm:GetCurrentState(0)==stance and -1 or states[stance])
    end
    self.fsm:SetFloat("moveSpeed",speed)
    petal.drive(self,dt,listening)
    local underwater=stance=="Dive"
    local weight=1-math.exp(-17*dt)
    -- Keep the lower body in the saddle or swimming clip when aiming.
    local drawing=self.bowFrame or stance=="Draw" or stance=="Release"
    if self.archery then
        bow.advance(self,dt,drawing)
    else
        self.draw=self.draw+((drawing and 1. or 0.)-self.draw)*weight
    end
    -- Blend the walking wake into crosswind. Under water the fabric is nearly neutrally buoyant.
    local drift=.063+storm*.174
    local x=drift*(.358+sin(self.elapsed*2.61)*.547+.193*sin(self.elapsed*5.24))
    local flow=self.model.worldDirection*(-min(.59,speed*.079)-.074)+V(x,drift*.174,.035*sin(self.elapsed*2.1))
    -- Air trapped under the mantle escapes over several steps after braking.
    local pressure=underwater and .06 or min(1.,speed*.13+storm*.31)
    self.wake=self.wake+(pressure-self.wake)*(1.-math.exp(-dt*8.))
    self.ripple=self.ripple+dt*(2.2+12.*self.wake)
    self.mesh:SetInstanceShaderParameter("billow",Vector2(self.ripple,self.wake))
    -- Let the hem and plaits lag a turn, then settle during the braking step.
    local gustTarget=not underwater and stance=="Ground" and not (self.combatMove and self.combatMove.roll)
        and self.turn*min(1.,speed*.32) or 0.
    self.crossDraft=(self.crossDraft or 0.)+(gustTarget-(self.crossDraft or 0.))*(1.-math.exp(-dt*9.))
    local lateral=self.actor.worldRight*(-self.crossDraft)
    for i,joint in ipairs(self.sims) do
        joint:SetGravity(V(0,underwater and .46 or (i==2 and -8.5 or -3.27),0))
        -- The front locks and the embroidered apron are in the lee of the body.
        local wind=flow
        if i==1 then wind=flow*.124+self.model.worldDirection*.022 end
        if i==2 and not underwater then
            local gust=sin(self.ripple)+.46*sin(self.ripple*.67)
            -- Let the hem settle against the back in still air. Crosswind
            -- and lift build with the stride, then decay after braking.
            local air=min(1.,speed*.14)
            local lift=self.wake*(.048+.112*gust)
            wind=self.model.worldDirection*(.012-.355*air)
                +V(x*(.11+.56*self.wake+.41*storm),lift,.011*sin(self.elapsed*2.1))
        end
        if i==3 then wind=V(x*.062,.003,0)+self.model.worldDirection*(.032+min(speed*.019,.117)) end
        if not underwater then wind=wind+lateral*(i==2 and .104 or .023) end
        joint:SetSimpleExternalForce(wind)
    end
    self.wind=x
end

---@param self ExpeditionPose
---@param target Vector3
---@param pole Vector3
---@param orientation Quaternion
---@param basis Quaternion
---@param roll? number
local function twobone(self,keys,target,pole,orientation,basis,roll)
    -- Rest segments are in model coordinates. Solve both arcs in that same
    -- frame so turning 180 degrees cannot twist the calf inside the boot.
    local a,b,c=self.bones[keys[1]],self.bones[keys[2]],self.bones[keys[3]]
    local back=basis:Inverse()
    local upper,lower=solve(b.position,c.position,back*(target-a.worldPosition),back*pole)
    if roll and roll>0. then
        -- Distribute the returning arm's twist as in atelier/Motion.py.
        local sleeve=Q(-32.*roll,b.position:Normalized())
        upper=upper*sleeve
        lower=sleeve:Inverse()*lower*Q(14.*roll,c.position:Normalized())
    end
    a.worldRotation=basis*upper
    b.rotation=lower
    c.worldRotation=orientation
    return (target-c.worldPosition).length
end

-- The knuckle row follows the glove axis used by atelier/Bind.py. Preserve
-- the solved forearm's line and allow a small turn of the palm towards the prop.
---@param forward Vector3
---@param across Vector3
local function palm(forward,across)
    local f=forward:Normalized()
    local x=across:CrossProduct(f)
    if x.lengthSquared<.0001 then
        x=(abs(f.z)<.95 and V.FORWARD or V.RIGHT):CrossProduct(f)
    end
    x=x:Normalized()
    return Q(x,f:CrossProduct(x),f)
end
local gloveAxis=V(0,.106,.993)

-- Petal glove fitted to the wrapped bow grip.
-- Blend after wrist IK so the finger web closes the same way at every yaw.
-- Absolute targets avoid accumulating rotations from one frame to the next.
---@type table<string, Quaternion>
local curled={
    ThumbL0=Q(0.8608405,0.1972589,0.3750958,0.2816836),
    ThumbL1=Q(0.8259891,0.3858963,-0.4106752,0.0131148),
    Digit0L0=Q(0.9470916,-0.1302987,0.0959949,0.2771727),
    Digit0L1=Q(0.8752034,-0.0471798,0.2223787,0.4270137),
    Digit0L2=Q(0.9341683,0.0028498,0.1765048,0.3101089),
    Digit1L0=Q(0.9517092,-0.0230344,0.0689162,0.2982776),
    Digit1L1=Q(0.8468316,-0.0231370,0.2434688,0.4722964),
    Digit1L2=Q(0.9302444,-0.1029685,0.1163544,0.3324222),
    Digit2L0=Q(0.9306979,0.0137329,0.0022791,0.3655238),
    Digit2L1=Q(0.8672127,0.0119117,0.1591822,0.4716581),
    Digit2L2=Q(0.9288116,-0.0307906,0.0869936,0.3588776),
    Digit3L0=Q(0.9312999,0.0283717,0.1155546,0.3442713),
    Digit3L1=Q(0.8557676,-0.0117498,0.1717502,0.4878787),
    Digit3L2=Q(0.9466739,-0.0078286,0.1015600,0.3056677),
}

-- Mirror the fitted left glove for props with a two-handed grip.
local grips={L=curled,R={}}
for name,q in pairs(curled) do
    grips.R[name:gsub("L","R")]=Q(q.w,q.x,-q.y,-q.z)
end
function M:grip(side,closure)
    for name,goal in pairs(grips[side]) do
        local joint=self.bones[name]
        joint.rotation=joint.rotation:Slerp(goal,closure)
    end
end

-- The rear tread is 11.5 mm higher in the scan. With the authored -5.32
-- degree ankle correction both heel and ball touch the same tangent plane.
local planted=.0953
local legs={{"ThighL","ShinL","AnkleL"},{"ThighR","ShinR","AnkleR"}}
local arms={{"ArmL","ForeL","HandL"},{"ArmR","ForeR","HandR"}}
---@param point Vector3
---@param rootY? number Foot level before a visual root rotation.
function M:support(point,rootY)
    local baseY=rootY or self.actor.worldPosition.y
    -- A rolling joint may be overhead. Probe its footprint at controller
    -- height so the deck and terrain tests still select the walking surface.
    if rootY then point=V(point.x,rootY,point.z) end
    if links.deck(point) and abs(point.y-links.deckY)<.82 then
        local sample=V(point.x,links.deckY+.245,point.z)
        local deck=self.solids:RaycastSingle(Ray(sample,V.DOWN),.49,CollisionLayerStatic)
        if deck.body and deck.normal.y>.82 then return deck.position.y,deck.normal end
        return links.deckY,V.UP
    end
    if point.z>160. and point.z<168.31 and abs(point.x+26.)<5.64 then
        -- The grating sits 68 mm above the SeaCave collision triangle,
        -- measured perpendicular to the belt. Keep the leading sole out of it.
        local p=V(point.x,baseY+1.04,point.z)
        local hit=self.solids:RaycastSingle(Ray(p,V.DOWN),2.12,CollisionLayerStatic)
        if hit.body and hit.body.node.name=="SeaCave" and hit.normal.y>.6 then
            local slope=hit.normal.y<.94
            local sole=slope and (.068+planted)/hit.normal.y-planted or 0.
            return hit.position.y+sole,hit.normal
        end
    end
    if point.z< -128 then
        local y=self.terrain:GetHeight(point)
        if baseY-y>.066 then
            local hit=self.solids:RaycastSingle(Ray(point+V(0,.462,0),V.DOWN),1.21,CollisionLayerStatic)
            if hit.body and hit.body.node.name=="SolidScree" and hit.position.y>y and hit.normal.y>.486 then
                return hit.position.y,hit.normal
            end
        end
        if abs(y-point.y)<.74 then return y,self.terrain:GetNormal(point) end
    end
    return baseY,V.UP
end

-- Surface samples picked from the sole in bind coordinates, including
-- the curved toe cap for the kneeling pose and the rear edge for a slide.
local heelEnd,heelFace=V(0,-.0926,-.045),V(0,-.0946,-.014)
local toePad,toeTip,toeLip=V(0,-.045,.006),V(0,-.039,.035),V(0,-.027,.059)
-- Hold the support foot in world space. Fade before toe-off, and give
-- the leg back to the clip if a change of direction exhausts its reach.
---@param self ExpeditionPose
---@param pos Vector3
local function plant(self,index,pos)
    local phase=self.fsm:GetNormalizedTime(0)
    local contact=abs((phase+(index==1 and .75 or .25))%1.-.5)
    local span=.212-.101*min(1.,max(0.,(self.speed-1.7)/2.6))-.029*max(0.,(self.speed-4.3)/3.3)
    local pivot=self.turn*(index==1 and -1. or 1.)*max(0.,1.-self.speed/2.8)
    -- A damped turn can keep a tiny nonzero weight for an entire stride.
    -- Release its old footprint before the same boot lands again.
    if abs(pivot)<.01 then pivot=0. end
    local support=max(-pivot,min(1.,(span-contact)/.037,(self.speed-.57)/.54))
    if support<=0. or self.replant<1. then
        self.anchors[index]=nil
    else
        local anchor=self.anchors[index] or pos
        self.anchors[index]=anchor
        local shift=V(anchor.x-pos.x,0.,anchor.z-pos.z)
        local weight=min(1.,.104/max(.001,shift.length))
        pos=pos+shift*(support*weight)
    end
    -- Lift the inside boot when pivoting below walking pace.
    return pos+V(0,.105*max(0.,pivot),0)
end

---@param self ExpeditionPose
---@param index integer
---@param rotation Quaternion
---@param root Vector3
local function footprint(self,index,rotation,root)
    local leg=assert(legs[index],"footprint side")
    local ankle=self.bones[leg[3]]
    local ball=self.bones[index==1 and "ToeL" or "ToeR"]
    local pos=ankle.worldPosition
    if (self.striding and self.state=="Ground") or (self.state=="Crouch" and self.speed>.08) then
        pos=self.state=="Ground" and petal.plant(self,index,pos) or plant(self,index,pos)
    end
    local y,n=self:support(pos)
    local a=rotation:Inverse()*ankle.worldRotation
    local q=a*ball.rotation
    local plane=min((a*heelEnd).y,(a*heelFace).y,
        (a*ball.position).y+min((q*toePad).y,(q*toeTip).y,(q*toeLip).y))
    -- Support hull sampled from the live B-Petal boots in ankle coordinates.
    do
        local s=index==1 and -1 or 1
        local vertical=a:Inverse()*V.UP
        local x,y,z=vertical.x*s,vertical.y,vertical.z
        plane=min(.016*x-.106*y+.125*z,.002*x-.100*y-.051*z,
            -.015*x-.101*y-.045*z,.019*x-.103*y-.039*z,-.024*x-.103*y-.032*z,
            .022*x-.105*y+.160*z,.018*x-.102*y+.174*z,.054*x-.103*y+.126*z,
            -.011*x-.104*y+.156*z,.033*x-.103*y+.168*z)
    end
    if (self.state=="Ground" or self.state=="Land") then
        plane=petal.sole(a,q,ball,index==1 and -1 or 1)
    end
    local clearance=max(.031,-plane)
    local lift=0.
    local sliding=self.state=="Slide" and self.fsm:GetCurrentState(0)~="Slide"
    if sliding or (self.state=="Ground" or self.state=="Crouch") and (self.speed>.05 or abs(self.turn)>.01) then
        lift=max(0.,pos.y-root.y-clearance-.001)
        -- A trace of the airborne pose can lift the first planted heel.
        if self.anchors[index] then lift=lift*(1.-self.impact) end
    end
    -- A recovering foot should not drag the hips down a slope. Release
    -- the boot from the terrain normal as it clears the ground, while
    -- retaining clearance over an uphill step.
    local swivel
    if self.state=="Ground" and self.replant>=1. then
        lift=petal.clearance(self,index,lift)
        local anchor,release
        anchor,release,swivel=petal.contact(self,index,pos,lift,ankle.worldRotation,ankle.worldRotation*ball.rotation,ball)
        if anchor~=pos then
            pos=anchor
            y,n=self:support(pos)
        end
        lift=release or lift
    end
    local swing=min(1.,lift/.095)
    swing=swing*swing*(3.-2.*swing)
    local floor=y+(clearance+.0024)/max(.72,n.y)
    local point=V(pos.x,max(floor,floor+lift+(pos.y-floor-lift)*swing),pos.z)
    if self.state=="Ground" then
        -- Use the same ground reference on both sides of toe-off.
        point=V(pos.x,floor+lift,pos.z)
    end
    if self.state=="Slide" and self.fsm:IsTransitioning(0) then
        point=V(pos.x,max(floor,pos.y),pos.z)
    end
    local pose=Q(V.UP,n)*(swivel and swivel*ankle.worldRotation or ankle.worldRotation)
    local f=self.replant*self.replant*(3.-2.*self.replant)
    if self.replant<1. then
        point=pos:Lerp(point,f)
        if point.y<floor then point=V(point.x,floor,point.z) end
    end
    if swing>0. or self.replant<1. then pose=ankle.worldRotation:Slerp(pose,f*(1.-swing)) end
    if self.replant<1. and (self.state=="Land" or self.state=="Ground") and index==1 then
        point=V(point.x,floor+(point.y-floor)*f,point.z)
    end
    local v=point-self.bones[leg[1]].worldPosition
    local reserve=.0008
    local reach=self.bones[leg[2]].position.length+ankle.position.length-reserve
    local down=math.sqrt(max(.001,reach*reach-v.x*v.x-v.z*v.z))+v.y
    return point,pose,min(down,(y-root.y)*self.replant*(1.-swing),0.)
end

-- Smooth only the short run-up where Ground, Jog and Sprint can all
-- contribute within a fraction of one stride. Work in local joint space
-- before glove clearance, never filter a weapon lock or a full-speed swing.
local swingKeys={"ArmL","ForeL","ArmR","ForeR"}
local function startingSwing(self)
    if self.state~="Ground" or self.draw>.001 or (self.offer or 0.)>0.
        or self.fsm:GetCurrentState(1)=="Listen" or (self.carry and self.carry.lift>0.) then
        self.armStart=nil
        return
    end
    local dt=self.armStep or 0.
    if self.speed<=.05 then
        local rest=self.armStart or {}
        for _,key in ipairs(swingKeys) do rest[key]=self.bones[key].rotation end
        rest.age=0.
        self.armStart=rest
        return
    end
    local start=self.armStart
    if not start then return end
    start.age=start.age+dt
    local u=min(1.,max(0.,(start.age-.21)/.24))
    local remain=math.exp(-dt/.058)*(1.-u*u*(3.-2.*u))
    for _,key in ipairs(swingKeys) do
        local joint=self.bones[key]
        start[key]=joint.rotation:Slerp(start[key],remain)
        joint.rotation=start[key]
    end
    if u>=1. then self.armStart=nil end
end

-- Keep the trailing elbow outside the left mantle. The simulated cloth
-- can deflect at the sleeve, but its clasp cannot follow a shoulder swing.
-- Ease into the limit in chest space and divert part of the swing sideways.
local function clearClasp(b)
    local upper=b.ArmL
    local chest=b.Chest.worldRotation
    local axis=b.ForeL.worldPosition-upper.worldPosition
    local d=chest:Inverse()*axis
    local clasp=chest:Inverse()*(b.M0_0.worldPosition-upper.worldPosition)
    local gap=clasp.z+.066-d.z
    local soft=.045
    if gap<=-soft or d.y>=0. then return end
    local push=gap>=soft and gap or (gap+soft)^2/(4.*soft)
    local x,z=d.x-.36*push,d.z+push
    local y=-math.sqrt(max(.001,d:DotProduct(d)-x*x-z*z))
    local to=chest*V(x,y,z)
    upper.worldRotation=Q(axis:Normalized(),to:Normalized())*upper.worldRotation
end

---@param w ArkWeather
function M:ik(w)
    local root,rotation=self.actor.worldPosition,self.actor.worldRotation
    local state=self.state
    local reach,part=0.,0.
    if self.carry then reach,part=self.carry:shift() end
    local blink=max(0.,1.-abs((self.elapsed%4.31)-2.778)*11.)
    local narrow=self.draw*(.33+.67*self.charging)*(1.-blink)
    self.bones.LidL.rotation=Q(blink*9+1.26*narrow,hingeL)
    self.bones.LidR.rotation=Q(blink*9+1.02*narrow,hingeR)
    self.mesh:SetInstanceShaderParameter("shutter",blink)
    self.mesh:SetInstanceShaderParameter("sky_state",Vector2(w.storm,w.night))
    if self.touching and state~="Saddle" and state~="Leap" and state~="Dive" then
        local left,q1,d1=footprint(self,1,rotation,root)
        local right,q2,d2=footprint(self,2,rotation,root)
        local drop=max(-.138,min(d1,d2))
        if state=="Ground" and self.striding then
            local push,turn,impact=self.push,self.turn,self.impact
            local bank=turn*min(1.,self.speed/3.5)
            local load=max(.72*abs(push),abs(turn),impact)
            drop=drop-.023*load-.10*impact
            local b=self.bones
            -- Brake with the knees rather than tipping the mantle onto the rear heel.
            local lean=(push<0. and push*.36 or push)+impact
            do
                -- Preserve authored transfer and melee tracks. Only the
                -- impact remaining after a moving landing needs a recoil.
                if impact>.001 and self.fsm:GetLayerWeight(3)<.01 then
                    b.Spine.rotation=Q(impact*8.,V.RIGHT)*b.Spine.rotation
                    b.Neck.rotation=Q(-impact*6.,V.RIGHT)*b.Neck.rotation
                end
            end
            -- Open the elbows for balance; make room for the bent lead
            -- knee under the panel before the secondary motion settles.
            local spread=12.*max(abs(turn),impact)*(1.-self.fsm:GetLayerWeight(3))
            b.ArmL.rotation=Q(-spread,V.FORWARD)*b.ArmL.rotation
            if self.fsm:GetCurrentState(1)~="Listen" then
                b.ArmR.rotation=Q(spread,V.FORWARD)*b.ArmR.rotation
            end
            local panel=Q(-12.*load-15.*impact,V.RIGHT)
            b.SashL0.rotation=panel*b.SashL0.rotation
            b.SashR0.rotation=panel*b.SashR0.rotation
        end
        -- Blending straight from the hanging glove to the clasp cuts
        -- through the belt lamp. Arc out only while crossing its strap.
        if self.fsm:IsTransitioning(0) and (state=="Crouch" or
            (state=="Ground" and self.fsm:GetPreviousState(0)=="Crouch")) then
            local b=self.bones
            local height=b.HandL.worldPosition.y-b.SashL0.worldPosition.y
            local u=max(0.,min(1.,(height+.026)/.209))
            b.ArmL.rotation=Q(-14.*sin(math.pi*u),V.FORWARD)*b.ArmL.rotation
        end
        self.lift=drop
        local pelvis=self.bones.Pelvis
        local plant=state=="Ground" and max(0.,1.-self.speed/2.) or 0.
        pelvis.position=pelvis.position+V(0,drop,0)+V(-.034*reach+.026*part,
            -.046*reach-.031*part,.017*part)*plant
        -- Match the knee planes baked into the walking and crouched clips.
        local width=state=="Ground" and .085 or state=="Crouch" and .012 or state=="Draw" and .381 or .19
        for i,keys in ipairs(legs) do
            local pole=rotation*V(i==1 and -width or width,0,1)
            if petal and state=="Ground" then
                local a,b,c=self.bones[keys[1]],self.bones[keys[2]],self.bones[keys[3]]
                local axis=(c.worldPosition-a.worldPosition):Normalized()
                local u=b.worldPosition-a.worldPosition
                local bend=u-axis*u:DotProduct(axis)
                pole=bend+pole*.018
            end
            if state=="Slide" then pole=rotation*V(i==1 and -1.4 or 1.4,.8,1.) end
            twobone(self,keys,i==1 and left or right,pole,i==1 and q1 or q2,rotation)
        end
    end
    if state=="Saddle" then
        if self.archery then bow.seat(self,rotation,twobone,legs) end
        -- The live saddle origin is (0,.444,-.144) in the hull, while the
        -- actor origin hangs .873 m below it. Solve the *palm*, not the wrist.
        for i,keys in ipairs(arms) do
            local s=i==1 and -1 or 1
            local side=i==1 and "L" or "R"
            local mount=V(.215*s,1.237,.592)
            local axis=V(.061*s,.75,.658):Normalized()
            local glove=V(.60*s,-.798,.058)
            local along=V(.014*s,-.48,.85)
            local orient=palm(along,axis)*palm(glove,gloveAxis):Inverse()
            local loosen=i==2 and self.adjust or 0.
            if loosen>0. then
                -- Ease the right hand off the brass grip to check the clasp.
                mount=mount:Lerp(V(.148,1.409,.351),loosen)+V(.093,.093,0.)*sin(math.pi*loosen)
                orient=orient:Slerp(Q(38,-51,32)*orient,loosen)
            end
            local wrist=mount-orient*self.bones["Grip"..side].position
            local goal=root+rotation*wrist
            if self.archery and self.draw<.11 then bow.brace(self,side,goal) end
            twobone(self,keys,goal,rotation*V(.68*s,-.63,-.48),rotation*orient,rotation)
            self:grip(side,(.93-.58*loosen)*(1.-self.draw))
        end
    end
    startingSwing(self)
    petal.release(self)
    -- Raise the signalling hand without interrupting the stride.
    if self.offer and self.offer>0 and state=="Ground" then
        local u=1.-self.offer/1.1
        local blend=min(1.,u*4.,(1.-u)*3.4)*.34
        local wrist=self.bones.HandR
        local goal=self.bones.ArmR.worldPosition+rotation*V(.28+.14*u,-.18+.28*u,.31+.10*u)
        local reach=wrist.worldPosition:Lerp(goal,blend)
        local up=rotation*V(.21,.28+.28*u,.89)
        local open=palm(up,rotation*V.DOWN)*palm(wrist.position,gloveAxis):Inverse()
        twobone(self,arms[2],reach,rotation*V(.67,-.74,-.61),wrist.worldRotation:Slerp(open,blend),rotation)
    end
    -- B-Petal carries a brass light in front of the left hip. Guide the
    -- relaxed glove around its outer seam in pelvis space, including blends.
    -- Retain the authored wrist rotation and do not disturb locked grips.
    if state~="Ground" or self.draw>=.48 or (self.carry and self.carry.lift>0.) then self.lampShift=nil end
    if state~="Saddle" and self.draw<.48 and not (self.carry and self.carry.lift>0.) then
        local b=self.bones
        local walking=state=="Ground" and self.draw<.001 and not (self.offer and self.offer>0.)
        if walking then clearClasp(b) end
        -- Reserve the extra width of a swinging glove before it reaches
        -- the lamp, then let the cuff return as the arm clears the strap.
        local outside=walking and .327+.027*min(1.,self.speed/3.) or .304
        local function clearance(key)
            local p=b.Pelvis:WorldToLocal(b[key].worldPosition)
            local reach=min(1.,max(0.,(.308-p.z)/.066),max(0.,(p.z+.024)/.105))
            local waist=min(1.,max(0.,(.222-p.y)/.098),max(0.,(p.y+.153)/.089))
            local side=min(1.,max(0.,(-p.x-.068)/.104))
            if walking then
                reach=min(1.,max(0.,(.375-p.z)/.103),max(0.,(p.z+.080)/.148))
                -- Start steering above the buckle instead of correcting
                -- the whole width when the descending hand reaches it.
                waist=min(1.,max(0.,(.33-p.y)/.202),max(0.,(p.y+.153)/.089))
                side=min(1.,max(0.,-p.x/.17))
            end
            local k=reach*waist*side
            return max(0.,p.x+outside)*k*k*(3.-2.*k)
        end
        local shift=max(clearance("HandL"),clearance("GripL"),clearance("Digit0L2"),clearance("Digit3L2"))
        if state=="Ground" then
            -- Follow the current swing, preserving elbow flex and sleeve twist.
            -- A fresh rest-space IK solve can roll the cuff even at zero shift.
            local dt=self.armStep or 0.
            local prior=self.lampShift or shift
            local change=(shift-prior)*(1.-math.exp(-dt/(shift>prior and .019 or .064)))
            local step=2.1*dt
            shift=prior+min(step,max(-step,change))
            self.lampShift=shift
            if shift>.00001 then
                local arm,hand=b.ArmL,b.HandL
                local aim=hand.worldPosition-arm.worldPosition
                local away=aim-b.Pelvis.worldRight*shift
                local wrist=hand.worldRotation
                arm.worldRotation=Q(aim:Normalized(),away:Normalized())*arm.worldRotation
                hand.worldRotation=wrist
            end
        elseif shift>.0001 then
            local wrist=b.HandL
            local target=wrist.worldPosition-b.Pelvis.worldRight*shift
            local pole=b.ForeL.worldPosition-b.ArmL.worldPosition+rotation*V(-.08,0.,-.09)
            twobone(self,arms[1],target,pole,wrist.worldRotation,rotation)
        end
        -- The cuff crosses the lamp strap on the forward swing. Guide
        -- the elbow around it and let the wrist fall inward again.
        if petal and state=="Ground" and self.speed>.1 and self.speed<2.5
            and (not self.carry or self.carry.lift==0.) then
            local elbow=b.Pelvis:WorldToLocal(b.ForeL.worldPosition)
            local reach=min(1.,max(0.,(elbow.z+.015)/.09),max(0.,(.22-elbow.z)/.08))
            local height=min(1.,max(0.,(.292-elbow.y)/.082))
            local pace=min(1.,self.speed/1.5,(2.5-self.speed)/.8)
            local gate=reach*height*pace
            local angle=6.8*gate*gate*(3.-2.*gate)
            local axis=b.Pelvis.worldDirection
            b.ArmL.worldRotation=Q(-angle,axis)*b.ArmL.worldRotation
            b.ForeL.worldRotation=Q(angle*.69,axis)*b.ForeL.worldRotation
        end
    end
    if self.carry then self.carry:turn(reach,part) end
    local kit=self.ink
    local owned=self.archery and self.archery.armed
    if owned then
        -- BowRig.draw reads the spare shaft during the reach to the quiver.
        if kit.case.enabled and self.draw>.11 and self.draw<.77 then kit:belt(self,rotation) end
        bow.carry(self,rotation,twobone,arms,palm,gloveAxis)
    end
    if self.draw>.11 and (not self.archery or owned) then
        bow.draw(self,rotation,twobone,arms,palm,gloveAxis)
    elseif self.showing then
        if not self.archery then self.lens:SetDeepEnabled(false) end
        kit.stock[1].enabled=kit.case.enabled
        kit.oldGrip=nil
        self.mesh:ClearInstanceShaderParameter("thread_glow")
        if self.archery then self.archery.light:stow() end
        self.showing=false
    end
    local carried=owned and kit.bow.enabled and kit.bow.parent==kit.root
    local gripBefore=carried and self.bones.GripL.worldRotation
    combatPose.apply(self,self.armStep or 0.)
    if owned and kit.case.enabled then kit:belt(self,self.actor.worldRotation) end
    if carried and self.combatOverride and self.combatOverride.skipWeapon then
        kit:refit(self,rotation,gripBefore)
    end
    -- Integrate both pendants once, after both final socket transforms.
    if (carried or self.showing) and kit.last~=self.elapsed then
        kit:hang(max(0.,self.elapsed-(kit.last or self.elapsed)))
        kit.last=self.elapsed
    end
end

---@param material Material
function M:occlusion(material)
    local p=self.actor.worldPosition
    local active=self.touching and self.state~="Saddle" and self.state~="Dive" and self.state~="Leap"
    for _,pad in ipairs(self.pads) do pad.enabled=active end
    material:SetShaderParameter("footfall",Variant(Vector4(p.x,p.y,p.z,active and 1. or 0.)))
    if not active then return end
    for i,leg in ipairs(legs) do
        local joint=self.bones[leg[3]]
        local ball=self.bones[i==1 and "ToeL" or "ToeR"]
        local heel=joint:LocalToWorld(V(0,-.062,-.025))
        local toe=ball:LocalToWorld(V(0,-.013,.011))
        local pad=assert(self.pads[i],"missing boot contact patch")
        pad.node.worldPosition=(heel+toe)*.5
        pad:SetInstanceShaderParameter("heel",heel)
        pad:SetInstanceShaderParameter("ball",toe)
        material:SetShaderParameter(i==1 and "left_heel" or "right_heel",Variant(heel))
        material:SetShaderParameter(i==1 and "left_toe" or "right_toe",Variant(toe))
    end
end

local chainEnds={"PlaitL7","M2_5","SashR5"}
function M:check()
    local notes={}
    local wrist=self.mesh.skeleton:GetBone(rig.name("HandL")):GetFinalWorldTransform().translation
    for i,sim in ipairs(self.sims) do
        local key=assert(chainEnds[i],"missing cloth endpoint")
        local link=self.mesh.skeleton:GetBone(key)
        local delta=(link:GetFinalWorldTransform().translation-link.node.worldPosition).length
        notes[i]=sim:GetRootBoneName().."="..string.format("%.4f",delta).."/"..sim:GetDiagnostic()
    end
    local yGround=self.terrain:GetHeight(self.actor.worldPosition)
    local strings={string.format("dy%.4f",self.actor.worldPosition.y-yGround)}
    for i,leg in ipairs(legs) do
        local foot=self.bones[leg[3]].worldPosition
        local ground=self:support(foot)
        local heel=self.mesh.skeleton:GetBone(rig.name(leg[3])):GetFinalWorldTransform()
        local boot=self.mesh.skeleton:GetBone(rig.name(i==1 and "ToeL" or "ToeR")):GetFinalWorldTransform()
        local h=heel*rig.offset(leg[3],V(0,-.0945,-.014)) --[[@as Vector3]]
        local t=boot*rig.offset(i==1 and "ToeL" or "ToeR",V(0,-.045,.004)) --[[@as Vector3]]
        local hy=self:support(h)
        local ty=self:support(t)
        strings[i+1]=string.format("%.4f@%.3f[heel=%+.4f toe=%+.4f]",foot.y-ground-planted,ground,h.y-hy,t.y-ty)
    end
    return string.format("VH/NERIS %s phase=%.3f age=%.3f ankle=%s reach=%.3f hand=%.3f %s",self.fsm:GetCurrentState(0),
        self.fsm:GetNormalizedTime(0),self.fsm:GetStateTime(0),table.concat(strings,","),self.range,wrist.y-self.actor.worldPosition.y,table.concat(notes," "))
end
return M
