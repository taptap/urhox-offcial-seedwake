-- The Keeper stays alive. The three sluices still own their lamps. A parry,
-- a missed hammer blow and a reflected beam each expose a different restraint.
local V,Q=Vector3,Quaternion
local L=require "Game.Lampworks"
local min,max,abs,sin,pi=math.min,math.max,math.abs,math.sin,math.pi
local door=V(-26,2.07,197.8)
local function planar(v) return V(v.x,0,v.z) end
local function unit(v)
    local d=planar(v)
    return d.length<.001 and V.FORWARD or d:Normalized()
end
local function facing(g,at)
    return unit(at-g.player:point()):DotProduct(Q(g.orbit.yaw,V.UP)*V.FORWARD)
end

local B={}
B.__index=B
B.centre=door
B.names={"守 · 迎击","避 · 重砸","引 · 回光"}
function B.new(g,w)
    local self=setmetatable({cords={},arms={},clock=0},B)
    self.field=require("Game.Breakwater").new(w)
    self.ring=w:threshold("LastWatch",door+V.UP*.073,3.63)
    self.west=w:line("PressureJet","Cerulean")
    self.tether=w:line("SpindleDrive","Cerulean")
    self.receiver=w:lamp("MirrorCatch",V.ZERO,1.13)
    self.shackle=w:lamp("KeeperClasp",V.ZERO,.88)
    self.chain=w:line("BraceLine","Amber")
    self.beam=w:line("ReturnStroke","Cerulean")
    self.source=w:line("LightPressure","Gold")
    self.undertow=w:line("TowLine","Cerulean")
    for i=1,3 do
        self.cords[i]={w:line("Hawser","Amber"),w:line("Binding","Gold")}
        self.arms[i]=w:line("Breaker","Gold")
    end
    self:reset()
    return self
end

function B:retry()
    self.active,self.melee,self.guard,self.flash=false,false,false,0.
    self.guarding,self.parry=0.,false
    self.field:clear()
    self.reflections,self.noticeTime,self.outside=0,0.,0.
    self.obstruction=0.
    self.strikes,self.guardCount=0,0
    self.cool,self.dodge,self.bubbleTime,self.warn,self.aimTime=0.,0.,0.,0.,0.
    self.mode,self.time,self.duration="wait",0.,1.
    self.openVector,self.mark,self.held=nil,nil,0.
    self.chain.enabled,self.source.enabled,self.beam.enabled=false,false,false
    L.show(self.shackle,false)
    L.show(self.receiver,false)
    self.undertow.enabled,self.ring.enabled,self.west.enabled,self.tether.enabled=false,false,false,false
    for _,pair in ipairs(self.cords) do pair[1].enabled,pair[2].enabled=false,false end
    for _,n in ipairs(self.arms) do n.enabled=false end
end
function B:reset()
    self.phase,self.cleared,self.severed,self.stem,self.held=1,false,{},false,0.
    self.clock,self.waves,self.link,self.misses=0.,0,1,0
    self:retry()
end

local function planarGap(a,b) return planar(a-b).length end
local function clampDeck(point)
    return V(max(-38.6,min(-13.4,point.x)),2.,max(187,min(212,point.z)))
end

-- Each curtain has three different mechanical catches. A restart after
-- death restores the current catch, never an already released one.
function B:begin(g)
    self.active=true
    self.field:progress(g,self)
    self.reflections=0
    self:startRound(g,true)
end

function B:startRound(g,entering)
    self.strikes=0
    self.guardCount=self.phase==1 and (self.link==3 and 2 or 1)
        or self.phase==3 and (self.link==3 and 3 or 2) or 0
    self.field.hold=0.
    if entering then
        self:state(g,self.phase==2 and "lure" or "close",2.33)
    else
        self.retreat=self.field:retreat(g,self)
        self:state(g,"cross",2.7)
    end
end

function B:state(g,name,duration)
    self.mode,self.time,self.duration=name,0.,duration
    local a=g.herd[3]
    self.warn=0.
    if name~="open" then
        self.openVector=nil
        L.show(self.shackle,false)
        self.chain.enabled=false
    end
    if name~="reflect" then
        self.source.enabled,self.beam.enabled=false,false
        L.show(self.receiver,false)
    end
    if name=="strike" or name=="slam" or name=="follow" or name=="charge" then
        self.mark=g.player:point()
        local mode=self.phase==2
        self.radius=mode and (3.26+.16*self.link) or name=="charge" and 3.32 or 2.78
        if name=="charge" then
            self.rush=clampDeck(self.mark-unit(self.mark-a.node.worldPosition)*3.94)
        end
        g:effect("windup",a.node.worldPosition,V.UP,3)
    elseif name=="reflect" then
        self.field:mirror(g,self)
    elseif name=="open" then
        local root=a.node.worldPosition
        local toward=unit(g.player:point()-root)
        self.openVector=self.phase==2 and self.field:flank(g,self,root) or toward
        if self.phase==1 and self.link>1 then
            local side=self.field.side==1 and -1 or 1
            self.openVector=Q(side*(self.link==2 and 48 or 61),V.UP)*toward
        end
        self.shackle.at=root+self.openVector*3.26+V.UP*1.12
        self:reveal(g)
    elseif name=="cross" then
        self.field:surge(g,a.node.worldPosition)
    elseif name=="lure" then
        self.field.hold=0.
        self.field.cool=5.6
    elseif name=="recoil" then
        a.strike=0.
        self.misses=min(3,self.misses+1)
    end
    g.report(("VH/DUEL phase=%d state=%s t=%.2f catch=%d"):format(self.phase,name,g.age,self.link))
end

function B:reveal(g)
    local latch=self.shackle.at
    g:feedback("engage",latch)
    g.fx:burst("Splice",latch,.36)
    if g.sound then g.sound:emit("ratchet",latch,.48,.86) end
end

function B:unlock(g,near)
    local j,a=g.journey,g.herd[3]
    local at=self.shackle.at
    g:effect("plate",at,V.UP,1.18)
    g:feedback("resolve",at)
    self.field:pin(g,self,at)
    self.chain.enabled=false
    L.show(self.shackle,false)
    self.reflections,self.misses,self.flash=0,0,0.
    g.report(("VH/LATCH phase=%d catch=%d hp=%.0f at=%.2f"):format(self.phase,self.link,g.hp,self.clock))
    if self.link==3 then
        g.report(("VH/UNLOCK clasp=%d hp=%.0f range=%.2f"):format(self.phase,g.hp,near))
        local lamp=g.pressure.valves[self.phase].badge
        if lamp then lamp.enabled=true end
        self.phase,self.link=self.phase+1,1
        if self.phase>3 then
            self.active,self.cleared,self.melee,self.guard=false,true,false,false
            self.dodge,self.cool=0.,0.
            self.field:clear()
            for _,l in ipairs(self.arms) do l.enabled=false end
            a:signal(-1)
            if g.sound then g.sound:emit("ratchet",j.core,.84,.82,.46) end
            g:effect("splice",a.node.worldPosition+V.UP*2.6,V.UP,1.)
            g.report("VH/KEEPER released alive")
            g.report(("VH/DUEL END seconds=%.2f catches=9 waves=%d"):format(self.clock,self.waves))
            return
        end
        self.notice=self.phase==2 and "首锁落下  ·  引它砸开地闸" or "制动已解  ·  把光带回主轴"
        j.subtitle,j.line=self.phase==2 and "它的锤子能打穿地闸。站在圈里，让它来砸我！" or
            "妈把伞内侧磨得这么亮……原来是为了把光送回去。",4.6
        g.hp=min(100,g.hp+19.)
    else
        self.notice=({"护甲松开","地闸已通","回光已接通"})[self.phase].."    "..self.link.." / 3"
        self.link=self.link+1
    end
    self.noticeTime=1.95
    self.field:progress(g,self)
    self.waves=self.waves+1
    self:startRound(g,false)
end

function B:hurt(g,damage)
    if g.bruise>0 then return end
    local p=g.player
    g.hp,g.hurt,g.bruise=max(0,g.hp-damage),1.,1.1
    g.journey.survive=0.
    p.knock=unit(p:point()-g.herd[3].node.worldPosition)*5.6
    p.stagger=.285
    g.orbit.jiggle=1.03
    g:effect("damage",p:point(),V.UP,damage)
    g.report("VH/DUEL damage="..damage.." hp="..g.hp)
end

-- Guard and bow share right mouse. The threshold is a location or a quest
-- transition, never a separate inventory key. Skip pulses during a dodge.
function B:input(g,c,dt)
    local p,j,v=g.player,g.journey,g.pressure
    local q=p:point()
    local atLock=j.step==12 and v.count==3 and not self.cleared
    local apron=atLock and not p.submerged and planar(q-door).length<3.64 and p.walk.onGround
    -- Do not ambush someone following the forge flower through the court.
    local exploring=g.flowers.track or g.song.pin or c.botany
    if apron and not exploring and not self.active and g.hp>0 and not c.reset and not g.signals.down then
        self:begin(g)
        g.flowers.track,g.flowers.pin=false,0
        p.checkpoint=V(-26,2.22,190)
        j.title="守灯铁蟹"
        j.subtitle,j.line="它还在替妈守着旧航道。得把锁解开，别伤到它。",4.7
    end
    self.ring.enabled=atLock and not self.active and not exploring
    local catch=false
    if j.step>=12 and j.step<=14 then
        for _,i in ipairs({7,8}) do
            local item=g.keeps.catch[i]
            local valve=v.valves[i-5]
            if valve and valve.opened and not g.keeps.seen.light[i] and (q-item.at).length<3.9 then catch=true end
        end
    end
    local river=j.step==10 and q.z>81 and not self.stem and (abs(q.x+26)<14. or q.z>86)
    local useKit=river or self.active or catch or g.song.current==3 or j.step==12 and v.count>0 and v.count<3
    local finishGuard=self.guard and c.aim and not p.locked and not c.reset and g.hp>0
    self.melee=j.key and (finishGuard or self.dodge>0 or useKit and not g.signals.down)
    self.cool=max(0.,self.cool-dt)
    self.dodge=max(0.,self.dodge-dt)
    self.flash=max(0.,self.flash-dt)
    if self.melee and not p.submerged and not river and c.burst and self.cool==0. and p.walk.onGround then
        self.dodge,self.cool=.36,.93
        local side=c.x==0 and c.z==0 and 1 or c.x
        self.dodgeYaw=g.orbit.yaw+math.deg(math.atan(side,c.z))
        g:effect("slide",q,V.UP,1)
    end
    p.fighting=self.melee and not p.submerged
    p.dodge=self.dodge>0 and self.dodgeYaw or nil
    if self.melee then
        c.crouch,c.burst,c.boost,c.scan=false,false,p.submerged and c.boost,false
        if not p.submerged then c.jump=false end
        p.crouched=false
    end
    self.guard=self.melee and c.aim and self.dodge==0
    self.guarding=self.guard and self.guarding+dt or 0.
    local gear=g.hero.carry
    gear:tick(dt,j,self.melee and p.active and g.hp>0 and not c.reset,self.guard,
        self.melee and not p.submerged and self.dodge==0 and c.press)
    p.undertow=0.
    if river and q.z>=83.5 then
        if gear.blocking then
            self.held=self.held+dt
            if self.held>=.68 then
                self.stem=true
                g:effect("remember",q+V.UP,V.UP,1.)
                j:notify("伞面稳住了水流  ·  继续借力",2.7)
                g.report("VH/SHIELD current steadied")
            end
        else
            if q.z>=87 then p.undertow=min(12.,(q.z-87.)*3.2) end
            self.held=0.
        end
        local from=V(q.x,q.y+1,96)
        L.span(self.undertow,from,q+V(0,1,1.4),gear.blocking and .047 or .019)
        local point=q+V(0,.99,gear.blocking and .72 or 1.55)
        self.bubbleTime=self.bubbleTime-dt
        if self.bubbleTime<=0 then
            g.fx:burst("Sounding",point,.56)
            self.bubbleTime=.58
        end
    else
        self.undertow.enabled=false
        self.bubbleTime,self.held=0.,0.
    end
    if gear.cut then
        g.sound:emit("ratchet",q,.51,1.32)
        g:effect("engage",q+Q(p.yaw,V.UP)*V(.18,1.,1.21))
    end
end

function B:deck(g)
    local valves=g.pressure
    -- The Keeper pulls one indexing jaw home. The driver remains attached
    -- to the same wheel that subsequently turns when the key is seated.
    local j,a=g.journey,g.herd[3]
    if j.step==13 and j.timer<4.1 then
        local u=min(1.,j.timer/1.85)
        local from=a.bone.Hull:LocalToWorld(V(0,.22,1.84))
        local hub=g.network.gears[1]:LocalToWorld(V(-1.95,0,-1.42))
        L.span(self.tether,from,from:Lerp(hub,min(1.,u*2.5)),.04*min(1.,(4.1-j.timer)*1.7))
    else self.tether.enabled=false end
    local east=not self.active and g.journey.step==12 and valves.pending==0 and valves.count<3
        and valves.count>0 and valves:nextValve()==3
    local q=g.player:point()
    local which,nearest=nil,2.56
    local plate=valves.plates[2] and valves.plates[2][1]
    local wet=plate and g.journey.step==12 and valves.count<3 and valves:nextValve()==2 and valves.pending==0 and (q-plate.at).length<2.2
    local splash=wet and (g.hero.carry.blocking and g.hero.carry.weapon.node:LocalToWorld(V(0,0,.74)) or plate.at+V.UP*.38) or V.ZERO
    L.span(self.west,wet and valves.valves[2].center+V.UP*1.4,splash,.04)
    g.fx:loop("ShieldPressure",splash,wet or false,"Backwash")
    for i,lines in ipairs(self.cords) do
        local open=east and not self.severed[i]
        for s,line in ipairs(lines) do
            line.enabled=open
            if open then
                local at=valves.plates[3][i].at
                local side=s==1 and 1 or -1
                L.span(line,at+V(-1,.09,.65*side),at+V(1.,.88,-.65*side),s==1 and .053 or .029)
                local d=(q-at).length
                if d<nearest and (d<1.65 or facing(g,at)>.2) then which,nearest=i,d end
            end
        end
    end
    if which and g.hero.carry.cut then
        self.severed[which]=true
        g:effect("plate",valves.plates[3][which].at+V.UP*.51,V.UP,.52)
        g.report("VH/CUT line="..which)
    end
end

-- The Keeper repositions using the same navigation surface as the patrol.
-- When a charge starts, its last bearing is fixed until the impact.
function B:drive(g,w,dt)
    local a,p=w.animal,g.player
    local root,q=a.node.worldPosition,p:point()
    local direction=unit(q-root)
    local goal,speed=root,0.
    local n=self.mode
    -- The third sluice hands movement to the duel before Sentry:update
    -- gets another turn. Finish the pressure recoil even on a long detour.
    w.event,w.winding,w.retreat="",0.,max(0.,w.retreat-dt)
    a.weight,a.activity,a.brace,a.nod=0.,"",0.,0.
    a.broadside,a.hammer=0.,0.
    if not self.active then
        goal,speed=door+V(0,0,7.7),4.
    elseif n=="cross" then
        goal,speed=self.retreat,6.13
        a.brace=.64
    elseif n=="lure" then
        goal=clampDeck(self.field.dock)
        speed=5.69
        a.hammer=.2+.08*sin(self.clock*3.83)
    elseif n=="close" then
        a:signal(2)
        local charging=self.link==2
        goal=clampDeck(q-direction*(charging and 9.78 or 5.86))
        speed=5.68
    elseif n=="open" then
        a.nod=1.21
        a.brace=.83
    elseif n=="strike" or n=="follow" or n=="slam" or n=="charge" then
        local t=min(1.,self.time/self.duration)
        a.brace=min(1.,t*1.47)
        if n=="slam" then
            a.hammer=sin(math.pi*min(1.,t*.61))*(1.-max(0.,(t-.81)/.19))
        elseif n=="charge" then
            a.nod=.53+.26*sin(3.14*t)
            if t>.5 then goal,speed=self.rush,12.64 end
        else
            a.broadside=(n=="follow" and -1. or 1.)*sin(math.pi*t)*sin(math.pi*t*1.82)
        end
    elseif n=="reflect" then a.brace=.46 end
    local planted=n=="slam" or n=="open" and self.phase==2
    local look=(planted or n=="strike" or n=="follow" or n=="charge") and self.mark or q
    local transfer=speed>0 and (n=="cross" or n=="lure")
    if transfer then goal=clampDeck(self.field:around(root,goal,q)) end
    w:move(dt,goal,look,speed,p,transfer and 4.08 or nil)
end

function B:attack(g,grip,root,distance)
    local gear=g.hero.carry
    local slam=self.mode=="slam"
    local heavy=self.mode=="charge"
    g.herd[3].strike=0.
    g:effect("impact",self.mark+V.UP*.08,V.UP,self.radius)
    if slam then
        if distance>self.radius or self.dodge>.075 then
            g:effect("vent",self.field.at,V.UP,1.)
            g.report("VH/BRAKE open side="..self.field.side)
            self:state(g,"open",8.6+self.misses)
        else
            self:hurt(g,31)
            self:state(g,"recoil",1.26)
        end
    elseif gear.blocking and facing(g,root)>.27 and distance<self.radius+.95 then
        self.parry=self.guarding<=.36
        gear.motion:play("Block",self.parry)
        self.flash=.61
        g:effect("plate",grip,V.UP,.84)
        g.orbit.jiggle=self.parry and .46 or .66
        if self.parry then
            if g.sound then g.sound:emit("spring",nil,.41,1.43) end
            g.report("VH/PARRY quick counter")
        end
        self.strikes=self.strikes+1
        if self.strikes<self.guardCount then
            local delay=self.strikes==2 and 1.58 or heavy and 1.27 or 1.08
            self:state(g,"follow",delay)
        elseif self.phase==3 then
            self:state(g,"reflect",7.4+self.misses)
        else self:state(g,"open",6.36+self.misses) end
    else
        if distance<self.radius and self.dodge==0 then self:hurt(g,heavy and 27 or 23) end
        self:state(g,"recoil",1.09)
    end
end

-- The beam starts at the actual handle. Missed focus bleeds charge slowly,
-- while finished mirrors stay aligned for the next attempt of this latch.
function B:reflect(g,grip,muzzle,dt)
    local view=g.orbit.camera.node
    local toward=(self.receiver.at-view.worldPosition):Normalized()
    local look=view.worldDirection
    local aligned=look:DotProduct(toward)>.992-.004*self.misses
    L.span(self.source,muzzle,grip,.051+.014*sin(18*self.clock))
    if g.hero.carry.blocking then
        L.span(self.beam,grip,aligned and self.receiver.at or grip+look*10.,.044)
        if aligned then self.aimTime=min(1.,self.aimTime+dt/.86)
        else self.aimTime=max(0.,self.aimTime-dt*.74) end
    else self.aimTime=max(0.,self.aimTime-dt) end
    if self.aimTime>=1. then
        self.reflections=self.reflections+1
        g:effect("plate",self.receiver.at,V.UP,.94)
        g.report(("VH/REFLECTION shield aligned leg=%d mirror=%d"):format(self.link,self.reflections))
        if self.reflections==self.link then
            self:state(g,"open",8.1+self.misses)
        else
            self:state(g,"reflect",6.8+self.misses)
        end
    elseif self.time>=self.duration then
        if not g.hero.carry.blocking then self:hurt(g,22) end
        self:state(g,"recoil",1.)
    end
end

function B:fight(g,dt)
    local p,j,a=g.player,g.journey,g.herd[3]
    local q,root=p:point(),a.node.worldPosition
    local gear=g.hero.carry
    local n=self.mode
    local lamp=g.pressure.valves[self.phase].badge
    self.clock,self.time=self.clock+dt,self.time+dt
    self.noticeTime=max(0.,self.noticeTime-dt)
    self.field:deck(g,self,dt)
    if g.hp<=0 then return end
    local u=min(1.,self.time/self.duration)
    if lamp then lamp.enabled=n=="open" or sin(self.clock*8.)>-.26 end
    local front=self.openVector or unit(q-root)
    local muzzle=a.bone.Hull:LocalToWorld(V(0,.19,1.84))
    local grip=gear.blocking and gear.weapon.node:LocalToWorld(V(0,0,.748)) or q+V.UP*1.16
    self.shackle.at=root+front*3.26+V.UP*1.12
    local latch=self.shackle.at
    self.chain.enabled,self.source.enabled,self.beam.enabled=false,false,false
    for _,line in ipairs(self.arms) do line.enabled=false end
    local eye=g.orbit.camera.node.worldPosition
    L.show(self.shackle,n=="open",eye,self.clock,false,true)
    L.show(self.receiver,n=="reflect",eye,self.clock,false,false)
    self.warn=0.
    if math.abs(q.z-200)>18 or math.abs(q.x+26)>21 or q.y<.4 then
        self.outside=self.outside+dt
        if self.outside>1.6 or q.y<.4 then j:recover(g) return end
    else self.outside=0. end
    if n=="cross" then
        if u>=1 or self.time>1.47 and planarGap(root,self.retreat)<1.2 then
            self:state(g,self.phase==2 and "lure" or "close",1.74)
        end
    elseif n=="close" then
        local gap=planarGap(root,q)
        if u>=1 and gap<11.4 then
            local charge=self.link==2
            self:state(g,charge and "charge" or "strike",charge and 2.48 or 1.84)
        elseif self.time>6.5 and gap>12. then
            j:recover(g)
        end
    elseif n=="lure" then
        local dist=planarGap(self.field.at,q)
        local range=planarGap(self.field.at,root)
        local ready=dist<2.45 and range<8.7 and range>3.45 and p.walk.onGround
        self.field.hold=ready and min(1.,self.field.hold+dt/.5) or 0.
        self.field.cool=self.field.cool-dt
        if self.field.hold==1. then
            self.field:hideWave()
            self:state(g,"slam",({2.24,1.83,2.58})[self.link])
        elseif self.field.cool<=0 and not self.field.origin then
            self.field.cool=6.1
            self.field:surge(g,root)
        end
    elseif n=="strike" or n=="follow" or n=="slam" or n=="charge" then
        self.warn=u
        local target=self.mark+V.UP*.12
        local axis=unit(target-root)
        local cross=V(axis.z,0,-axis.x)
        local sweep=(n=="strike" or n=="follow") and (n=="follow" and -1. or 1.)*sin(pi*u)*2.1 or 0.
        for i,line in ipairs(self.arms) do
            local offset=(i-2)*(n=="charge" and 1.28 or .46*(1.-u))
            L.span(line,muzzle+cross*offset,target+cross*(sweep+offset)+V.UP*(n=="slam" and 0. or (1.-u)*1.3),.016+.017*u)
        end
        if u>=1 then self:attack(g,grip,root,planarGap(self.mark,q)) end
    elseif n=="recoil" then
        if u>=1 then self:startRound(g,true) end
    elseif n=="reflect" then
        self:reflect(g,grip,muzzle,dt)
    elseif n=="open" then
        L.span(self.chain,muzzle,latch,.075)
        local near=planarGap(latch,q)
        if gear.cut and near<2.48 and (near<1.16 or facing(g,latch)>.21) then
            self:unlock(g,near)
        elseif u>=1 then
            self.reflections=0
            self:state(g,"recoil",1.05)
        end
    end
end

-- A skinned hull is not a wall in the third-person camera's physics mask.
-- Move above the shoulder if the hull crosses the sightline. Preserve
-- movement bearings and the aim ray while light is being returned.
function B:frame(g,dt)
    local camera=g.orbit.camera.node
    local origin=camera.worldPosition
    local focus=g.player:point()+V.UP*1.34
    local hull=g.herd[3].bone.Hull.worldPosition
    local toward=focus-origin
    local depth=planar(toward)
    local near=planar(hull-origin)
    local u=max(0.,min(1.,near:DotProduct(depth)/max(.01,depth.lengthSquared)))
    local clearance=(near-depth*u).length
    local force=min(1.,max(0.,(4.1-clearance)/1.89))*min(1.,(near.length+1.)/1.6)
    if u>=1. then force=force*max(0.,1.-(hull-focus):DotProduct(unit(depth))*.43) end
    self.obstruction=max(force,self.obstruction*math.exp(-4.3*dt))
    if self.obstruction<.005 then return end
    local blend=self.obstruction
    local raised=focus-toward:Normalized()*2.+V.UP*5.3
    local nextEye=origin:Lerp(raised,blend)
    local ray=nextEye-focus
    local wall=g.player.physics:SphereCast(Ray(focus,ray:Normalized()),.22,ray.length,CollisionLayerStatic)
    if wall.body then nextEye=focus+ray:Normalized()*max(.35,wall.distance-.22) end
    camera.position=nextEye
    if self.mode~="reflect" then
        local aim=origin+camera.worldDirection*4.4
        camera:LookAt(aim:Lerp(focus+unit(toward)*1.3,blend))
    end
    g.orbit.focus.position=focus
end

function B:guide(g)
    local n=self.mode
    local p=g.player:point()
    local root=g.herd[3].node.worldPosition
    if not self.active then return door,"W","踏入主轴前的光圈，解除铁蟹封锁" end
    if self.outside>0 then return door,"W","离开了前庭，快回到地灯之间" end
    if n=="open" then
        local far=planarGap(p,self.shackle.at)>=2.48
        if far then
            return self.shackle.at,"W",self.phase==2 and "绕到发光的制动关节旁" or "靠近垂下的锁扣"
        end
        return self.shackle.at,"左键",self.guard and "松开右键，再挥剑斩锁" or "挥剑斩断锁扣"
    elseif n=="reflect" then
        return self.receiver.at,"右键","持续举伞，转向金灯    "..(self.reflections+1).." / "..self.link,self.aimTime
    elseif n=="slam" then
        return self.mark,"Shift","锤击已锁定，立刻闪出红圈"
    elseif n=="cross" then
        return root+V.UP*2.3,"右键","举盾挡住潮环，或朝它闪避"
    elseif n=="lure" then
        local at=self.field.at
        if planarGap(at,p)<2.45 then
            return at,"","等铁蟹举锤，红圈出现再闪避",self.field.hold
        end
        return at,"W","进入金色地闸，引铁蟹落锤"
    elseif n=="charge" then
        return root+V.UP*2.24,"右键","冲撞来了，面向铁蟹架盾"
    elseif n=="strike" or n=="follow" then
        return root+V.UP*2.24,"右键",n=="follow" and "还有一击，保持格挡" or "面向铁蟹，举盾接住横扫"
    end
    local tip=self.phase==2 and "金色地闸能承受重砸" or self.link==2 and "稳住朝向，准备接住冲撞" or
        "面向铁蟹，留意它的前肢"
    return root+V.UP*1.98,"鼠标",tip
end
return B
