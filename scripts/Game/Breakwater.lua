-- The three brakes use the actual forecourt. Each holds a wedge at
-- the port, centre and starboard. Revisit a failed wedge, never grind HP.
local L=require "Game.Lampworks"
local V,Q=Vector3,Quaternion
local min,max,sin,cos,pi=math.min,math.max,math.sin,math.cos,math.pi
local function flat(v) return V(v.x,0.,v.z) end
local function distance(a,b) return flat(a-b).length end
local function unit(v)
    local p=flat(v)
    return p.length<.01 and V.FORWARD or p:Normalized()
end
local function pad(x,z) return V(x,2.13,z) end
local function smooth(t)
    t=min(1.,max(0.,t))
    return t*t*(3.-2.*t)
end

local R={}
R.__index=R
local bridle={pad(-32.4,200.7),pad(-19.6,200.7),pad(-26,192.)}
local bells={pad(-35.4,203.7),pad(-16.6,203.7),pad(-26,210.)}
-- The first letter sets the entry side. The third station is the spindle.
local function bank(g,k)
    if k==3 then return 3 end
    return g.dial.first==2 and 3-k or k
end

function R.new(works)
    local self=setmetatable({plates={},pipes={},medals={},splashes={},copper={},marks={},echoes={}},R)
    for i,at in ipairs(bridle) do
        self.plates[i]=works:threshold("Breakwater"..i,at,2.53)
        self.pipes[i]=works:line("TideVein"..i,"Cerulean")
        self.medals[i]=works:bead("SafetyPin"..i,"Gold")
        self.copper[i]=works:line("MirrorPost"..i,"Amber")
        self.marks[i]=works:line("MirrorGuide"..i,"Gold")
        self.echoes[i]=works:lamp("ReturnedBeam"..i,V.ZERO,.8)
    end
    self.front=works:threshold("TideFront",V.ZERO,1.)
    self.route=works:line("DrainRoute","Gold")
    self.spark=works:bead("ReturningTide","Ivory")
    self.press=works:bead("BaitPin","Cerulean")
    for k=1,12 do self.splashes[k]=works:bead("SweptFoam","Cerulean") end
    self:clear()
    return self
end

function R:clear()
    self.front.enabled,self.route.enabled,self.spark.enabled,self.press.enabled=false,false,false,false
    for _,row in ipairs({self.plates,self.pipes,self.medals,self.splashes,self.copper,self.marks}) do
        for _,node in ipairs(row) do node.enabled=false end
    end
    for _,node in ipairs(self.echoes) do L.show(node,false) end
    self.origin,self.radius,self.flow,self.passing,self.focus=nil,0.,nil,nil,nil
end

function R:progress(g,d)
    self.side=bank(g,d.link)
    self.at=bridle[self.side]
    -- Attack across the floor mark, never along the player's approach.
    -- This gives the camera room to show the hammer and the escape path.
    self.dock=self.at+(self.side==3 and V(.63,0.,-5.) or V(self.side==1 and -1.7 or 1.7,0.,5.46))
    self.hold,self.cool=0.,0.
    self.passing=nil
    self.focus=nil
    self.front.enabled=false
    self.origin=nil
    self.radius=0.
end

-- A wave actually crosses the floor. Check the swept distance on every
-- frame so a side dash or low frame rate cannot tunnel through a hit.
function R:surge(g,at)
    self.origin=V(at.x,2.17,at.z)
    self.radius=-2.1
    self.contact=false
    if g.sound then g.sound:emit("sounding",at,.49,.72) end
end
function R:wave(g,d,dt)
    local origin=self.origin
    if not origin then return end
    local q=g.player:point()
    local r=self.radius+dt*5.15
    if r<=0 then self.radius=r return end
    local gap=distance(q,origin)
    if not self.contact and gap<=r+.33 then
        self.contact=true
        if g.hero.carry.blocking or d.dodge>0. then
            d.flash,d.parry=.45,false
            if g.hero.carry.blocking then g.hero.carry.motion:play("Block") end
            g:effect("engage",q+V.UP)
            g.report("VH/TIDE crossed=shield-or-dodge")
        elseif gap>1.2 then
            d:hurt(g,10)
            g.report("VH/TIDE crossed=hit")
        end
    end
    self.radius=r
    local height=(1.-smooth((r-11.)/4.))*smooth(r*.72)
    local lift=V.UP*(.039+.04*sin(d.clock*8.))
    self.front.enabled=height>.12 and r<9.6
    self.front:SetWorldTransform(origin+lift,Q(90,V.RIGHT),
        V(r,r,.42*height+.035))
    for k,n in ipairs(self.splashes) do
        local phi=k*pi/6+d.clock*.41
        local at=origin+V(r*cos(phi),.12+height*(.28+.18*sin(d.clock*11.+k)),r*sin(phi))
        n.enabled=height>.01 and at.z>182 and at.z<217 and math.abs(at.x+26)<16.
        if n.enabled then n:SetWorldTransform(at,Q(0,-phi*57.296,0),V(.045,.25,.085)*height) end
    end
    if r>=15. then
        self.front.enabled=false
        for _,n in ipairs(self.splashes) do n.enabled=false end
        self.origin=nil
    end
end

function R:pin(g,d,position)
    local hub=g.network.gears[1].worldPosition
    self.flow={from=position,to=hub+V.UP*.72,at=d.clock}
    if g.sound then
        g.sound:emit("ratchet",position,.61,.82+d.link*.12)
        g.sound:emit("spring",nil,.37,.68+d.phase*.11+d.link*.14,.23)
    end
end

-- An unlocked wedge sends its charge along the physical transmission.
function R:answer(g,d)
    if self.flow then
        local u=min(1.,(d.clock-self.flow.at)/1.15)
        local function point(t)
            return self.flow.from:Lerp(self.flow.to,t)+V.UP*(2.3*sin(t*pi))
        end
        local target=point(u)
        L.span(self.route,point(max(0.,u-.19)),target,.046)
        self.spark.enabled=true
        self.spark:SetWorldTransform(target,Q(0,d.clock*130,0),.132+.044*sin(pi*u))
        if u>=1. then
            g.fx:burst("Splice",target,.4)
            self.flow=nil
        end
    else self.route.enabled,self.spark.enabled=false,false end
end

-- The first encounter teaches the timing. For the later stations the
-- player needs to take the attack to a position, not just stand and block.
function R:deck(g,d,dt)
    self:answer(g,d)
    self:wave(g,d,dt)
    local phase,step=d.phase,d.link
    local q=g.player:point()
    local eye=g.orbit.camera.node.worldPosition
    local t=d.clock
    local carry=d.mode=="lure" or d.mode=="slam"
    local reflect=d.mode=="reflect"
    for k=1,3 do
        local id=bank(g,k)
        local at=bridle[id]
        local current=k==step
        local live=current and phase==2 and carry
        local complete=phase==2 and k<step
        local plate=self.plates[id]
        plate.enabled=live
        if live then
            plate:SetWorldTransform(at,Q(90,V.RIGHT)*Q(t*18,V.FORWARD),1.)
        end
        local level=at+V.UP*(.32+.17*sin(3.4*t))
        local pin=self.medals[id]
        pin.enabled=live and d.mode=="lure"
        if pin.enabled then pin:SetWorldTransform(level,Q(0,t*77,0),V(.17,.41,.17)) end
        local origin=g.pressure.valves[id==3 and 1 or id+1].center
        L.span(self.pipes[k],(live or complete) and origin+V.UP*.14,at,complete and .023 or .046)
        local returned=phase==3 and k<step
        local echo=self.echoes[id]
        if returned then echo.at=bells[id]+V.UP*2.93 end
        L.show(echo,returned,eye,t,true,false)
        local post=bells[id]
        L.span(self.copper[id],returned and post,post+V.UP*2.72,.055)
        L.span(self.marks[id],returned and post+V.UP*2.93,g.network.gears[1].worldPosition+V.UP*1.94,.015)
    end
    local pressing=d.mode=="lure" and distance(self.at,q)<2.45
    self.press.enabled=pressing
    if pressing then
        self.press:SetWorldTransform(self.at+V.UP*.29,Q(0,t*76,0),V(.135,.36,.135))
    end
    if reflect then
        -- The second mirror rises with pressure. The final one traverses
        -- a small arc in front of the player, as the pump cores did.
        local n=d.reflections+1
        local time=d.time
        local offset=step==3 and .91*sin(time*1.19) or 0.
        local lift=step==1 and 0. or .74*sin(time*1.74+n)
        d.receiver.at=self.focus+V(offset,lift,0.)
    end
end

function R:hideWave()
    self.front.enabled=false
    for _,n in ipairs(self.splashes) do n.enabled=false end
    self.origin=nil
end

-- Project a catch on the outside of the line from the muzzle to the
-- shield. Never place it behind the hull, or beyond the arena's apron.
function R:mirror(g,d)
    local q=g.player:point()
    local f=unit(g.herd[3].node.worldPosition-q)
    local r=V(f.z,0,-f.x)
    local order=bank(g,1)==1 and -1. or 1.
    local side=d.reflections%2==0 and order or -order
    if d.link==2 then side=-side end
    local sign=side
    local function spot(s)
        return q+f*(3.54+(d.link==1 and 1.18 or 0.))+r*(s*(7.26+.57*d.link))
    end
    local point=spot(sign)
    local function safe(p)
        return p.x>=-40 and p.x<=-12 and p.z>=186 and p.z<=214
    end
    -- At the arena edge angle the mirror toward the open forecourt.
    if not safe(point) and safe(spot(-sign)) then sign=-sign point=spot(sign) end
    local height=d.reflections==1 and 7.16 or 5.02
    self.focus=V(max(-40,min(-12,point.x)),height,max(186,min(214,point.z)))
    d.receiver.at=self.focus
    d.aimTime=0.
    g:effect("engage",self.focus)
    if g.sound then g.sound:emit("spring",nil,.36,.72+.21*d.reflections) end
end

-- Re-index away from a solved latch. The new bearing and wave give the
-- player a reason to turn, move and read the next attack.
function R:retreat(g,d)
    if d.phase==2 then return self.dock end
    local q=g.player:point()
    local root=g.herd[3].node.worldPosition
    local side=bank(g,d.link)==1 and -1 or 1
    local a=pad(-26+side*8.4,203.4)
    local b=pad(-26-side*7.5,193.2)
    if distance(a,q)<6.2 or distance(a,root)<3.6 then a=b end
    return a
end

-- A newly cleared flank is directly in the path to the opposite dock.
-- Keep one turning direction for the whole pass. Steering at an offset
-- destination still cuts the corner through the guard's shoulder.
function R:around(root,goal,q)
    local toward=flat(q-root)
    local gap=toward.length
    local room=4.65
    local landing=flat(goal-q)
    if landing.length<room then
        -- An occupied dock can be approached from its far side. Preserve
        -- the hammer's reach if a diver stands at the near rim of a plate.
        if landing.length<.3 then return q-unit(toward)*room end
        goal=q+unit(landing)*(room+.14)
    end
    local line=flat(goal-root)
    if gap>=9. or line.length<.05 then self.passing=nil return goal end
    local forward=unit(line)
    local along=toward:DotProduct(forward)
    local closest=(toward-forward*min(line.length,max(0.,along))).length
    if along<=0. or closest>=room then self.passing=nil return goal end
    local away=gap>.01 and -toward/gap or -forward
    local tangent=V(away.z,0.,-away.x)
    if not self.passing then
        local function score(sign)
            local side=tangent*sign
            local at=q+side*room
            local margin=min(at.x+39.,-13.-at.x,at.z-186.5,212.5-at.z)
            return side:DotProduct(forward)+min(0.,margin-1.)*.75
        end
        self.passing=score(1.)>=score(-1.) and 1. or -1.
    end
    -- Peel away first, then move tangentially until the next dock is clear.
    local radial=max(-2.4,min(3.8,(room+.24-gap)*2.35))
    return root+tangent*(self.passing*3.82)+away*radial
end

-- Keep the brake on the flank facing the free play space. A player
-- who dodges toward a wall must still be able to reach it.
function R:flank(g,d,root)
    local axis=unit(d.mark-root)
    local side=V(axis.z,0,-axis.x)
    local toward=unit(g.player:point()-root)
    if side:DotProduct(toward)<0 then side=-side end
    local at=root+side*3.48
    if at.x< -39.5 or at.x> -12.5 or at.z>212.8 or at.z<186.2 then side=-side end
    return unit(side+axis*.26)
end

return R
