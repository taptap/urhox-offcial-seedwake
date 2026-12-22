-- The Keeper stays alive. The three sluices still own their lamps. A parry,
-- a missed hammer blow and a reflected beam each expose a different restraint.
local V,Q=Vector3,Quaternion
local L=require "Game.Lampworks"
local min,max,abs,sin=math.min,math.max,math.abs,math.sin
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
    self:retry()
end

function B:state(g,name,duration)
    self.mode,self.time,self.duration=name,0.,duration
    local a=g.herd[3]
    self.warn=0.
    if name~="open" then self.openVector=nil end
    if name=="strike" or name=="slam" or name=="follow" then
        self.mark=g.player:point()
        self.radius=name=="slam" and 3.42 or 2.72
        g:effect("windup",a.node.worldPosition,V.UP,3)
    elseif name=="reflect" then
        self.aimTime=0.
        -- Set the catch across the incoming beam, so it cannot sit behind
        -- the hull. Choose the side with room to turn on the apron.
        local q=g.player:point()
        local f=unit(a.node.worldPosition-q)
        local r=V(f.z,0,-f.x)
        local side=r:DotProduct(door-q)>0 and 1 or -1
        local at=q+f*4.7+r*(side*8.7)
        self.receiver.at=V(max(-40,min(-12,at.x)),5.08,max(187,min(215,at.z)))
        g:effect("engage",self.receiver.at)
    elseif name=="open" then
        local root=a.node.worldPosition
        self.openVector=unit(g.player:point()-root)
        if self.phase==2 then
            -- The hammer stays planted on the original mark. Expose the
            -- brake on the flank the player dodged towards, not at their feet.
            local axis=unit(self.mark-root)
            local side=V(axis.z,0,-axis.x)
            if side:DotProduct(self.openVector)<0 then side=-side end
            self.openVector=unit(side+axis*.26)
        end
        g:feedback("engage",a.node.worldPosition+V.UP*1.42)
    elseif name=="recoil" then
        a.strike=0.
    end
    g.report(("VH/DUEL phase=%d state=%s t=%.2f"):format(self.phase,name,g.age))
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
    if apron and not self.active and g.hp>0 and not c.reset then
        self.active=true
        g.flowers.track,g.flowers.pin=false,0
        p.checkpoint=V(-26,2.22,190)
        j.title="守灯铁蟹"
        j.subtitle,j.line="它还在替妈守着旧航道。得把锁解开，别伤到它。",4.7
        self:state(g,"close",2.3)
    end
    self.ring.enabled=atLock and not self.active
    local catch=false
    if j.step>=12 and j.step<=14 then
        for _,i in ipairs({7,8}) do
            local item=g.keeps.catch[i]
            local valve=v.valves[i-5]
            if valve and valve.opened and not g.keeps.seen.light[i] and (q-item.at).length<3.9 then catch=true end
        end
    end
    local river=j.step==10 and q.z>81 and not self.stem and (abs(q.x+26)<14. or q.z>86)
    local useKit=river or self.active or catch or j.step==12 and v.count>0 and v.count<3
    local finishGuard=self.guard and c.aim and not p.locked and not c.reset and g.hp>0
    self.melee=j.key and (finishGuard or useKit and not g.signals.down)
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
        elseif q.z>=87 then
            p.undertow=min(12.,(q.z-87.)*3.2)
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
        self.bubbleTime=0.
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

-- Move the same skinned Keeper on the baked navigation mesh. Its original
-- winding/stroke events are reserved for pressure valves.
function B:drive(g,w,dt)
    local a=w.animal
    local root=a.node.worldPosition
    local p=g.player
    local q=p:point()
    local direction=unit(q-root)
    local goal,speed=root,0.
    w.event,w.winding="",0.
    a.weight,a.activity,a.brace,a.nod=0.,"",0.,0.
    a.broadside,a.hammer=0.,0.
    if not self.active then
        goal,speed=door+V(0,0,7.7),4.
    elseif self.mode=="close" then
        a:signal(2)
        goal=q-direction*5.36
        goal=V(max(-39,min(-13,goal.x)),2.,max(188,min(212,goal.z)))
        speed=5.3
    elseif self.mode=="open" then
        a.nod=1.25
        a.brace=.83
    elseif self.mode=="strike" or self.mode=="follow" or self.mode=="slam" then
        local t=min(1.,self.time/self.duration)
        a.brace=min(1.,t*1.47)
        if self.mode=="slam" then
            a.hammer=sin(math.pi*min(1.,t*.61))*(1.-max(0.,(t-.81)/.19))
        else
            a.broadside=(self.mode=="follow" and -1. or 1.)*sin(math.pi*t)*sin(math.pi*t*1.82)
        end
    elseif self.mode=="reflect" then a.brace=.46 end
    local planted=self.mode=="slam" or self.mode=="open" and self.phase==2
    local look=(planted or self.mode=="strike" or self.mode=="follow") and self.mark or q
    w:move(dt,goal,look,speed,p)
end

function B:fight(g,dt)
    local p,j,a=g.player,g.journey,g.herd[3]
    local q,root=p:point(),a.node.worldPosition
    local gear=g.hero.carry
    local n=self.mode
    local lamp=g.pressure.valves[min(3,self.phase)].badge
    self.clock,self.time=self.clock+dt,self.time+dt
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
    if n=="close" then
        if u>=1 and planar(root-q).length<10.4 then
            self:state(g,self.phase==2 and "slam" or "strike",self.phase==2 and 1.96 or 1.63)
        elseif (u>=1 and (abs(q.z-200)>17 or abs(q.x+26)>21)) or q.y<.4 then
            j:recover(g)
        end
    elseif n=="strike" or n=="follow" or n=="slam" then
        self.warn=u
        local target=self.mark+V.UP*.12
        local axis=unit(target-root)
        local cross=V(axis.z,0,-axis.x)
        local sweep=n=="slam" and 0 or (n=="follow" and -1. or 1.)*sin(3.14*u)*2.1
        for i,line in ipairs(self.arms) do
            local offset=(i-2)*.46*(1.-u)
            L.span(line,muzzle+cross*offset,target+cross*(sweep+offset)+V.UP*(n=="slam" and 0. or (1.-u)*1.3),.016+.017*u)
        end
        if u>=1 then
            local d=planar(self.mark-q).length
            a.strike=0.
            g:effect("impact",self.mark+V.UP*.08,V.UP,self.radius)
            if n=="slam" then
                if d>self.radius or self.dodge>.075 then
                    self:state(g,"open",6.5)
                else
                    self:hurt(g,31)
                    self:state(g,"recoil",1.26)
                end
            elseif gear.blocking and facing(g,root)>.18 and d<self.radius+1.25 then
                self.parry=self.guarding<=.36
                gear.motion:play("Block",self.parry)
                if self.parry then g.report("VH/PARRY quick counter") end
                self.flash=.37
                g:effect("plate",grip,V.UP,.73)
                g.orbit.jiggle=.65
                if self.phase==1 then self:state(g,"open",5.9)
                elseif n=="strike" then self:state(g,"follow",1.01)
                else self:state(g,"reflect",7.4) end
            else
                if d<self.radius and self.dodge==0 then self:hurt(g,23) end
                self:state(g,"recoil",1.09)
            end
        end
    elseif n=="recoil" then
        if u>=1 then self:state(g,"close",1.4) end
    elseif n=="reflect" then
        local source=grip
        local view=g.orbit.camera.node
        local toward=(self.receiver.at-view.worldPosition):Normalized()
        local look=view.worldDirection
        local aligned=look:DotProduct(toward)>.964
        L.span(self.source,muzzle,source,.057+.017*sin(18*self.clock))
        if gear.blocking then
            local aim=source+look*10.
            L.span(self.beam,source,aligned and self.receiver.at or aim,.042)
            if aligned then self.aimTime=min(1.,self.aimTime+dt/.64)
            else self.aimTime=max(0.,self.aimTime-dt*.84) end
        else self.aimTime=max(0.,self.aimTime-dt) end
        if self.aimTime>=1. then
            g:effect("plate",self.receiver.at,V.UP,1.2)
            g.report("VH/REFLECTION shield aligned")
            self:state(g,"open",7.1)
        elseif u>=1. then
            if not gear.blocking then self:hurt(g,22) end
            self:state(g,"recoil",1.)
        end
    elseif n=="open" then
        L.span(self.chain,muzzle,latch,.085)
        local near=planar(latch-q).length
        if gear.cut and near<2.48 and (near<1.16 or facing(g,latch)>.21) then
            g:effect("plate",latch,V.UP,1.47)
            g:feedback("resolve",latch)
            g.report(("VH/UNLOCK clasp=%d hp=%.0f range=%.2f"):format(self.phase,g.hp,near))
            if lamp then lamp.enabled=true end
            L.show(self.shackle,false)
            self.chain.enabled=false
            j:notify("封锁已解除    "..self.phase.." / 3",2.16)
            self.phase=self.phase+1
            if self.phase>3 then
                self.active,self.cleared,self.melee=false,true,false
                for _,l in ipairs(self.arms) do l.enabled=false end
                a:signal(-1)
                if g.sound then g.sound:emit("ratchet",j.core,.84,.82,.46) end
                g:effect("splice",root+V.UP*2.6,V.UP,1.)
                g.report("VH/KEEPER released alive")
            else self:state(g,"close",2.4) end
        elseif u>=1 then self:state(g,"close",1.9) end
    end
end

function B:guide(g)
    local n=self.mode
    local p=g.player:point()
    local root=g.herd[3].node.worldPosition
    if not self.active then return door,"W","踏入主轴前的光圈，解除铁蟹封锁" end
    if n=="open" then
        local far=planar(p-self.shackle.at).length>=2.48
        local hint=far and (self.phase==2 and "绕到铁蟹侧面，靠近制动锁" or "靠近垂下的锁扣") or "挥剑斩断锁扣"
        if self.guard then hint="松开右键，再"..hint end
        return self.shackle.at,"左键",hint
    elseif n=="reflect" then
        return self.receiver.at,"右键","举伞，转向侧面的金灯反射光束",self.aimTime
    elseif n=="slam" then
        return self.mark,"Shift","重砸不能挡，侧移闪出红圈"
    elseif n=="strike" or n=="follow" then
        return root+V.UP*2.24,"右键",n=="follow" and "还有一击，保持格挡" or "面向铁蟹，举盾接住横扫"
    end
    return root+V.UP*1.98,"鼠标",self.phase==2 and "留意地上的红圈，准备侧闪" or "面向铁蟹，留意它抬起前肢"
end
return B
