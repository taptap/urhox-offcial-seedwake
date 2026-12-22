-- Black-box traversal of the actual playable entry. This controller only returns
-- the keyboard/mouse actions. No teleports, grants, direct damage or quest writes.
local Command=require "Game.Command"
local settings=require "Game.Options"
local faults=settings.faults
local V=Vector3
local abs,min,max,sin=math.abs,math.min,math.max,math.sin
local function clamp(x,a,b) return min(b,max(a,x)) end

---@param d Vector3
local function heading(d) return math.deg(math.atan(d.x,d.z)) end
local function delta(a,b) return (b-a+180)%360-180 end
local function mouse(g,c,yaw,pitch,dt,aim)
    local step=min(1.,dt*(aim and 13.6 or 6.81))
    local dx,dy=delta(g.orbit.yaw,yaw),pitch-g.orbit.pitch
    local sensitivity=aim and .077 or .134
    c.dx,c.dy=step*dx/sensitivity,step*dy/sensitivity
    return abs(dx)+abs(dy)
end

---@param position Vector3
local function steer(g,c,position,dt,pitch,stop)
    local d=position-g.player:point() --[[@as Vector3]]
    local v=heading(d)
    local dist=math.sqrt(d.x*d.x+d.z*d.z)
    mouse(g,c,v,pitch or 4.4,dt)
    if dist>(stop or .24) and abs(delta(g.orbit.yaw,v))<41 then c.z=1. end
    return dist
end

---@param target Vector3
local function dive(g,c,target,dt,up)
    local q=g.player:point() --[[@as Vector3]]
    local dist=steer(g,c,target,dt,-1.73,.61)
    if g.player.submerged then
        if up then c.up=true
        else
            c.up=q.y<target.y-.53
            c.boost=q.y>target.y+.47
        end
    end
    return dist
end

---@param g ArkSession
---@param target Vector3
local function focus(g,c,target,dt)
    local d=target-g.orbit.camera.node.worldPosition
    c.aim=true
    return mouse(g,c,heading(d),math.deg(math.asin(-d:Normalized().y)),dt,true)
end

---@class JourneyTest
---@field report any
---@field clock number
---@field triggered boolean
---@field story boolean
---@field finished boolean
---@field step integer
---@field mode string
---@field saves table<number,boolean>
---@field frame Image|nil
---@field cap string
---@field jumped boolean
---@field gallop boolean
---@field strike boolean
---@field uses integer
---@field floated boolean
---@field field integer
---@field leaf integer
---@field changed number
---@field readTime number
---@field sampleTime number
---@field revisit fun(g:ArkSession,c:ArkCommand,dt:number):boolean|nil
local T={}
T.__index=T

function T.new(name,report,file,revisit)
    local self=setmetatable({mode=name,report=report,clock=0.,
        triggered=false,finished=false,story=name=="tour" or name=="bridge",step=0,
        field=1,leaf=0,changed=0.,sampleTime=0.,readTime=0.,uses=0,floated=false,saves={},cap=file or "",jumped=false,gallop=false,strike=false},T)
    if revisit then self.revisit=require("_proc.Revisit")() end
    if settings.playfilm then
        -- Disk readback must not advance the simulation by three frames at
        -- once. Only this capture-only controller caps the simulated delta.
        engine.minFps=30
        self.reader,self.recorded,self.nextRead=Image:new(),0,0.
    end
    return self
end

function T:proof(n)
    if self.cap=="" or self.saves[n] or (self.mode=="bridge" and n<50) then return end
    self.saves[n]=true
    self.frame=self.frame or Image:new()
    local frame=self.frame
    local ok=graphics:TakeScreenShot(frame)
    if ok then ok=frame:SavePNG(self.cap.."_"..n..".png") end
    self.report("VH/PROOF "..n.." frame="..frame.width.."x"..frame.height.." saved="..tostring(ok))
    assert(ok,"Failed to capture game frame "..n)
    -- A lost render device may still return a valid, entirely black PNG.
    for y=1,9 do
        for x=1,16 do
            local pixel=frame:GetPixel(math.floor(frame.width*x/17),math.floor(frame.height*y/10))
            if pixel.r+pixel.g+pixel.b>.02 then return end
        end
    end
    error("Black game frame "..n)
end

---@param g ArkSession
---@param c ArkCommand
function T:collect(g,c,dt)
    local f=g.flowers
    local n=g.journey.step
    local q=g.player:point()
    ---@type (integer|string|Vector3)[]
    local goals
    if n==2 and g.signals.armed then
        goals={"memory4","light1","memory3",1,V(-33,0,-286),2,V(-41,0,-280),V(-44,0,-268),
            V(-31,0,-256),V(-31,0,-242)}
    elseif n==7 and g.dial.received[1] then
        goals={"sea1",V(-40.5,-9.5,17.3),"memory1",V(-62,-11.419,13.51),3,
            V(-64,-10.16,13.21),V(-43,-11.5,14.66)}
    elseif n==8 then
        goals={"sea2","memory2","sea3","sea4"}
    elseif n==10 then
        goals={V(-32,-9.1,61),"memory5",V(-32,-9.1,61),V(-18.34,-9.247,62.71),"sea5",
            V(-18.61,-9.17,81.47),V(-9.81,-8.53,81.48),4,
            V(-14.77,-10.41,84.29),V(-15.75,-10.28,98.73)}
    elseif n==13 then
        goals={"light8",V(-24,2.1,192.),"light7","memory6",5,V(-35.1,2.04,216.32),V(-26,2.07,216.27)}
    end
    if not goals then return false end
    local i=goals[self.field]
    if i==nil then return false end
    if self.objective~=i then
        self.objective=i
        self.report("VH/DETOUR step="..n.." goal="..tostring(i))
    end
    if type(i)=="string" then
        local kind,id=i:match("^(%a+)(%d)$")
        id=tonumber(id)
        if g.keeps.seen[kind][id] then
            if kind=="memory" and id<=2 and g.keeps.exposure>3.82 then
                if g.keeps.exposure<4.23 then self:proof(320+id) end
                return true
            end
            self.field=self.field+1
        elseif kind=="memory" and id<=2 then
            self:shoot(g,c,dt,g.signals.byId[i],300+id)
        else
            local item
            for _,a in ipairs(g.keeps.items) do if a.kind==kind and a.index==id then item=a end end
            local point=item.node.worldPosition
            if g.player.submerged then dive(g,c,point-V.UP*.94,dt)
            else
                local dist=steer(g,c,point,dt,8,.7)
                if kind=="light" and id>=7 and dist<3.4 then c.aim=true end
            end
        end
    elseif type(i)=="number" then
        ---@cast i integer
        local point=f.flower[i].worldPosition
        local aim=point-q
        local gap=(aim-V.UP*.94).length
        if gap<14 and not g.signals.lit["flower"..i] then
            self:shoot(g,c,dt,g.signals.byId["flower"..i],310+i)
            return true
        end
        if not f.saved[i] and not f.track then c.botany=true end
        if f.saved[i] then
            -- Take in the vista as the field journal reveals each new find.
            self.readTime=self.readTime+dt
            if self.readTime>.58 then self:proof(30+i) end
            if (i==3 or i==4) and self.readTime>1.62 then self:proof(110+i) end
            local u=min(1.,self.readTime/4.75)
            local way=goals[self.field+1] or g.journey.point
            local nextPos=way --[[@as Vector3]]
            if type(way)=="string" then nextPos=g.journey.point end
            if type(way)=="number" then
                ---@cast way integer
                nextPos=f.flower[way].worldPosition
            end
            mouse(g,c,heading(aim)+delta(heading(aim),heading(nextPos-q))*u^2,-.7-11.3*sin(u*3.14),dt)
            if u>=1. then self.field=self.field+1 self.readTime,self.sampleTime=0.,0. end
        elseif gap>3.04 then
            if g.player.submerged then
                if gap<13 then self:proof(120+i) end
                dive(g,c,point-V.UP*.94,dt)
            else steer(g,c,point,dt,5.3,1.61) end
            if not g.player.submerged and gap<8.12 and not f.pollinated[i] and g.weather.pulseTime>2.6 then c.scan=true end
        else
            self.sampleTime=self.sampleTime+dt
            local u=self.sampleTime
            local near=point-g.orbit.camera.node.worldPosition
            mouse(g,c,heading(aim)+8.*sin(1.27*u),math.deg(math.asin(-near:Normalized().y))+4.1*sin(u*1.82),dt)
            if not g.player.submerged and not f.pollinated[i] and g.weather.pulseTime>1.91 then c.scan=true end
            if u>1.457 then self:proof(30+i) end
            assert(not f.ready or g.player.locked)
        end
    else
        local dist
        if g.player.submerged then dist=dive(g,c,i,dt)
        else dist=steer(g,c,i,dt,5.46) end
        if n==10 and g.duel.melee and not g.duel.stem and q.z>82 then
            if q.z>=88.3 then self.backflow=(self.backflow or 0)+dt end
            c.aim=(self.backflow or 0)>3.8
            if g.hero.carry.blocking then self:proof(219) end
        end
        if dist<1.23 then self.field=self.field+1 end
    end
    return true
end

-- Use the real camera, hold the button, and release only after sighting.
function T:shoot(g,c,dt,a,shot)
    if not a then return end
    local b=g.signals
    local err=focus(g,c,a.at,dt)
    local ready=b.focus==a and b.flight.cooldown<=0 and not b.flight.pending
    c.fire=(ready and not b.down) or (b.down and b.chargeTime<.39)
    c.press=c.fire and not b.down
    if b.down and b.chargeTime>.28 then self:proof(shot) end
    if not ready and err<.96 and not b.down and b.flight.cooldown<=0 then
        self.missing=(self.missing or 0)+dt
        if self.missing>.85 then
            self:proof(shot+1000)
            self.report("VH/AIM blocked="..a.id.." location="..a.at:ToString().." eye="..g.orbit.camera.node.worldPosition:ToString())
            self.missing=0.
        end
    else self.missing=0. end
end

function T:duel(g,c,dt)
    local d,kit,q=g.duel,g.hero.carry,g.player:point()
    if faults and d.phase==2 and not self.retried then
        if g.hp<=0 then
            self.defeat=true
        elseif self.defeat and not d.active then
            assert(g.hp==100 and g.pressure.count==3 and g.journey.key and g.player.bonuses.swim)
            assert(g.hero.carry.view=="owned" and not d.cleared)
            self.retried=true
            self.report("VH/RETRY phase=2 valves=3 retained=1 hp=100")
        else
            -- Stand inside the heavy attack instead of feeding the dodge.
            mouse(g,c,heading(g.herd[3].node.worldPosition-q),11,dt)
        end
        return
    end
    if not d.active then steer(g,c,d.centre,dt,12,1.) return end
    local at=g.herd[3].node.worldPosition
    if d.mode=="open" then
        local dist=steer(g,c,d.shackle.at,dt,7,.96)
        if dist<1.95 and kit.ready then
            c.press=kit.motion.name=="Ready" or kit.motion.name=="Guard"
            if kit.motion.name=="Sweep" then self:proof(420+d.phase) end
        end
    elseif d.mode=="slam" then
        local delta=d.mark-q
        mouse(g,c,heading(at-q),21,dt)
        if d.time>.52 and delta.length<4.34 then
            c.x=1
            c.burst=d.cool<=0
        end
        if d.time>.86 then self:proof(412) end
    elseif d.mode=="reflect" then
        focus(g,c,d.receiver.at,dt)
        if d.aimTime>.35 then self:proof(413) end
    else
        local guard=d.phase~=2
        -- Compare a timed block on the collection route with a held guard on
        -- the direct route. Both must open the first shackle.
        if self.story and d.phase==1 then guard=d.mode=="strike" and d.duration-d.time<=.28 end
        c.aim=guard
        mouse(g,c,heading(at-q),8,dt,guard)
        if d.mode=="strike" and d.time>1.1 and kit.blocking then self:proof(d.phase==3 and 414 or 411) end
    end
end

-- Optional live action readback from this same input route. Keep the clock so
-- the edit can honour the intervals between render frames, including slow ones.
function T:record(g)
    local n,t=g.journey.step,g.journey.timer
    local q=g.player:point()
    local clip=n==2 and (not self.story or self.field>=10) and "wind" or n==3 and t<1.7 and "release" or
        n==4 and g.player:point().z> -96 and "crossing" or
        (n==5 and (not self.story or t>6.) or n==6 and t<1.8) and "gate" or
        n==7 and q.x< -34 and q.z<17 and "puffer" or
        n==7 and q.x> -18 and q.z>25 and "shoal" or
        n==9 and t>.4 and t<6.1 and "chart" or
        (n==9 and t>=10.9 or n==10 and t<1.19) and "relic" or
        n==10 and ((self.backflow and self.backflow>=3.1) or (not self.story and q.z>80)) and "current" or
        n==11 and t<7.1 and "pumps" or
        n==12 and g.pressure.count==0 and t>1.48 and "relief" or
        n==12 and g.pressure.count==1 and q.z>=185 and "block" or
        n==12 and g.pressure.count==2 and g.pressure.steps<2 and "tethers" or
        n==12 and g.pressure.count==3 and "keeper" or n==13 and t<1.65 and "clear" or
        n==15 and t>10.7 and "tower" or n==16 and g.homeward.filming and "fleet"
    if not clip or self.clock+.0001<self.nextRead then return end
    self.recorded=self.recorded+1
    assert(graphics:TakeScreenShot(self.reader))
    local path=string.format("%s/f%05d.bmp",settings.playfilm,self.recorded)
    assert(self.reader:SaveBMP(path),path)
    self.report(string.format("VH/FRAME %d %.5f %s",self.recorded,self.clock,clip))
    self.nextRead=max(self.nextRead+1./30.,self.clock+.0001)
end

---@param g ArkSession
function T:read(g,dt)
    local p,j=g.player,g.journey
    local c=Command.neutral()
    if not p.active then return c end
    if self.clock==0. then
        local ray,keeper=g.herd[2],g.herd[3]
        assert(ray.beam and ray.beam.node.parent==ray.bone.Lantern,"Survey beam detached from moving lantern")
        assert(ray.node:GetChild("Coolant",true).parent==ray.bone.Skull)
        assert(keeper.node:GetChild("FurnaceLeak",true).parent==keeper.bone.Skull)
        if settings.riding then require("_proc.HeroStudy").ride(g,settings) end
    end
    local q=p:point() --[[@as Vector3]]
    local n,t=j.step,j.timer
    self.clock=self.clock+dt
    if self.reader then self:record(g) end
    if j.interactive and not j.detour then assert(j.near and j.button=="E" and not j.progress) end
    if j.gust>0 then assert(not j.interactive and j.progress==j.gust) end
    if n~=self.step then
        self.triggered=false
        self.field=1
        self.readTime,self.sampleTime=0.,0.
        self.step=n
    end
    if self.revisit and self.revisit(g,c,dt) then return c end
    local m=self.story
    if faults and n==2 and g.signals.armed and not self.missed then
        -- Aim well clear of the winch. Wait for the missed shot to resolve.
        local b=g.signals
        c.aim=true
        local off=mouse(g,c,60,-23,dt,true)
        if b.flight.shots==0 and off<1. then
            c.press=not b.down
            c.fire=b.chargeTime<.18
        elseif b.flight.shots>0 and b.flight.cooldown<=0 then
            assert(not b.lit.wind and b.required==0 and not g.boarded)
            self.missed=true
            self.report("VH/MISS aim kept winch closed")
        end
        return c
    end
    if faults and n==3 and not self.desk then
        local t0=self.inspection or 0.
        local function at(x) return t0<x and t0+dt>=x end
        self.inspection=t0+dt
        if at(.14) or at(2.27) then c.inspect=true
        elseif at(.82) then require("_proc.SurveyTest").press("unit-4")
        elseif at(1.89) then
            assert(g.visor.open and g.visor.book.a.kind=="Pursuer")
            self:proof(404)
        elseif at(2.74) then
            assert(not g.visor.open and p.physics.updateEnabled)
            self.desk=true
            self.report("VH/INSPECTOR Pursuer clicked")
        end
        return c
    end
    -- First reading of the captions, inspection of landmarks and sketching.
    -- "express" uses continuous input and the shortest solution as a separate regression.
    local wait=m and ({7,4.4,4.15,3.8,7,5,3,4.5,11,4.3,2.3,4,4.3,4.2,0,7})[n] or .23
    if n==1 and self.cap~="" and not self.revisit then wait=7. end
    local board=g.dial
    if p.riding and p.speed>12.4 then self.gallop=true end
    if p.slid then self.strike=true end
    if m and t>wait and self:collect(g,c,dt) then
        assert(t<145.,"Collect route stuck at "..n.."/"..self.field)
        return c
    end
    if n<=3 then
        local deer=g.herd[1].node.worldPosition
        local gap=(deer-q).length
        if n==1 then
            if t>1.9 then self:proof(81) end
            if t>5.4 then self:proof(82) end
            if t>wait then steer(g,c,V(-32.4,0,-233),dt,5) end
            if g.pressure.wind>.42 then
                assert(not g.homeward.filming and (g.orbit.camera.node.position-q).length<10.)
                self:proof(1)
            end
        elseif n==2 then
            assert(g.pressure.wind==1 and not p.crouched and not g.boarded)
            if not g.signals.armed then steer(g,c,g.signals.rack,dt,5.2,1.4)
            elseif m and t<=wait then self:proof(2)
            else self:shoot(g,c,dt,g.signals.byId.wind,202) end
        else
            if t>.76 then self:proof(3) end
            if t>wait then
                steer(g,c,deer,dt,4.6,2.016)
                if gap<3.23 then c.use=true end
            elseif m then focus(g,c,deer+V.UP*1.56,dt)
            else mouse(g,c,heading(deer-q),4,dt) end
        end
    elseif n==4 then
        local z=min(-49.,q.z+19.)
        local x=-26.-(z< -150 and 4.97*sin((z+124)*.046) or 0.)
        steer(g,c,V(x,0,z),dt,5.1)
        if t<wait then c.z=0. mouse(g,c,29.1*sin(t*.88),4.2-11.3*sin(t*.82),dt) end
        c.boost=not self.revisit and t>=wait and (not m or q.z> -163 or q.z< -204)
        if faults and q.z> -135 and not g.homeward.lit[1] then
            c.z,c.boost=0.,false
            self:shoot(g,c,dt,g.signals.byId.bell1,401)
        elseif faults and q.z> -100 and not g.homeward.lit[2] then
            c.z,c.boost=0.,false
            self:shoot(g,c,dt,g.signals.byId.bell2,402)
        end
        if m and q.z> -141 and q.z< -119 and not g.focus.studied[4] then
            c.z,c.boost=0.,false
            focus(g,c,g.herd[4].node.worldPosition+V.UP*1.2,dt)
        end
        if q.z> -124 then self:proof(83) end
        if q.z> -113 then self:proof(84) end
        if q.z> -77 then self:proof(85) end
        if q.z> -107 then self:proof(n) end
    elseif n==5 then
        assert(g.homeward.count==(self.revisit and 1 or 3))
        if p.riding then
            mouse(g,c,0.,3.,dt)
            if j.gust>.48 then
                assert(not g.damage.opened)
                self:proof(51)
            elseif j.gust==0 and q.z< -49 then c.z=1.
            elseif j.gust==0 and t>wait then
                self:shoot(g,c,dt,g.signals:target(g),205+g.signals:countPair("gate"))
            end
        else
            if g.adjacent<3.21 then c.use=true else steer(g,c,g.herd[1].node.worldPosition,dt) end
        end
    elseif n==6 then
        if self.mode=="bridge" and t>.68 then
            self.report("VH/BRIDGE finished="..tostring(g.damage.opened).." wind="..g.pressure.wind)
            g.exiting=true
            return c
        end
        if t>.247 then self:proof(n) end
        -- Sample both sides of the lighting transition, apart from frame metering.
        if q.z> -20 and q.z< -16 then self:proof(56) end
        if q.z> -6 and q.y>6.6 and q.y<9.4 then self:proof(57) end
        if m and t<wait then mouse(g,c,27.76*sin(t*.673),1.41-13.*sin(t*.628),dt) end
        if t>wait+.76 then
            steer(g,c,V(-26,0,11.62),dt,8.1)
            c.boost=not self.revisit
            c.jump=not self.revisit and q.z> -11.82 and not self.jumped
            if c.jump then self.jumped=true end
        end
    elseif n==7 then
        if t>1.17 and t<2. then self:proof(58) end
        assert(g.hp==100 and p.physics.updateEnabled and g.herd[2].alert~=2)
        local east=self.revisit and board.first==0 or board.first==1
        if t<.32 then
            c.boost=not self.revisit
            assert(p.dryBoost==c.boost,"Land sprint must be released before diving")
        elseif t<wait+.21 then c.boost=false
        elseif m and not g.focus.studied[2] then
            -- Reach the open side of the arch before observing. The ray's
            -- transit into the east perch varies with time spent on the cape.
            if q.z<16.7 then dive(g,c,V(-22,-8.7,18.3),dt)
            elseif t>12 and q.z<23.7 then dive(g,c,V(-16.2,-6.3,24.9),dt)
            else
                focus(g,c,g.herd[2].node.worldPosition+V.UP*.8,dt)
                if g.focus.study[2]>.56 then self:proof(115) end
            end
            assert(t<23.,"Leaning over the arch failed to reveal the ray")
        elseif east then
            if board.first==1 and q.x< -18.4 then
                dive(g,c,V(-17.2,-12.7,23),dt)
                if q.x> -29 then self:proof(24) end
            elseif self.revisit and board.lit>0 and (j.point-q).length<5.5 then
                -- Keep looking straight ahead and use just the indicated key.
                c.x=j.button=="D" and 1. or j.button=="A" and -1. or 0.
                c.z=j.button=="W" and 1. or j.button=="S" and -1. or 0.
                c.up,c.boost=j.button=="空格",j.button=="Shift"
                if c.x~=0 then self:proof(27) end
            elseif not board.ribs[1].enabled then dive(g,c,V(-16.2,-6.48,30.5),dt)
            elseif not board.ribs[2].enabled then dive(g,c,V(-14,-6.48,32),dt)
            else dive(g,c,V(-11.84,-6.48,33.45),dt) end
            if board.lit==1 then self:proof(22) end
            if board.lit==2 then self:proof(23) end
        elseif self.revisit and not self.triggered then
            -- Swim into the gallery one letter early, then follow the return current.
            if q.z<37.5 then dive(g,c,V(-26,-7.48,38.3),dt)
            elseif q.z<46 then dive(g,c,V(-26,-7.48,47),dt)
            else
                self.sampleTime=self.sampleTime+dt
                assert(not j.key and not j.interactive and board.selected==1)
                for _,spark in ipairs(board.paths[2]) do assert(not spark.enabled) end
                if board.paths[1][1].enabled then self:proof(110) end
                if self.sampleTime>1. then self.triggered=true end
            end
        else
            if board.first==2 and q.x> -34. then dive(g,c,V(-35,-7.31,18.5),dt)
            elseif (q-V(-42.11,-9.58,13.28)).length>1.78 then dive(g,c,V(-42.11,-9.58,13.28),dt)
            else mouse(g,c,-79.,3.7,dt) end
            if board.pause>.35 then self:proof(7) end
            if board.lift>.46 then self:proof(21) end
        end
    elseif n==8 then
        assert(board.lit==3 and board.received[1] and board.received[2])
        assert(board.passage==(self.revisit and "灯鳐印" or "气泡印"))
        assert(table.concat(board.corals)==(self.revisit and "" or "123"))
        if t>.39 then self:proof(71) end
        if t>wait then
            if q.z<38.3 then dive(g,c,V(-26,-9.56,38.9),dt)
            else dive(g,c,V(-26,-9.647,50),dt) end
        else mouse(g,c,heading(V(-26,-8.6,51)-q),1,dt) end
        if q.z>36 then self:proof(n) end
    elseif n==9 then
        if q.z<48.4 then dive(g,c,V(-26,-9.62,50),dt)
        elseif g.signals:countPair("lens")<2 then
            self:shoot(g,c,dt,g.signals:target(g),209+g.signals:countPair("lens"))
        else
            if m and t<wait then
                if g.signals.chartTime and g.signals.clock-g.signals.chartTime>1.6 then self:proof(101) end
            else dive(g,c,V(-26,-9.62,60.35),dt) end
        end
    elseif n==10 then
        if m and g.duel.stem and q.z>100. and math.abs(q.x+26)<1.86 and not g.signals.lit.pump1 then
            self:shoot(g,c,dt,g.signals.byId.pump1,331)
            return c
        end
        for _,spark in ipairs(board.sparks) do assert(not spark.enabled) end
        if t>.51 and t<.83 then
            assert(board.paths[1][1].enabled and board.paths[2][1].enabled)
            self:proof(108)
        end
        if t>.36 then self:proof(111) end
        if q.z>64 and q.z<66 then
            local chosen=self.revisit and 1 or 2
            for _,spark in ipairs(board.paths[3-chosen]) do assert(not spark.enabled) end
            self:proof(109)
        end
        if q.z>72 then self:proof(10) end
        if self.cap~="" and q.z>=96.6 and q.z<100 and q.x> -21.5 then
            -- The right-hand mouth has a rock tight to the shoulder. Inspect
            -- the approach, turn and recovery with the real player's camera.
            local shot=q.x< -18.5 and 506 or q.x< -17.2 and 505 or q.x< -16.3 and 504 or
                g.orbit.yaw< -53 and 503 or g.orbit.yaw< -29 and 502 or 501
            if not self.saves[shot] then
                self.report(("VH/BEND %d at=%s yaw=%.1f reach=%.2f"):format(shot,q:ToString(),g.orbit.yaw,g.orbit.swimReach or 0.))
                self:proof(shot)
            end
        end
        if not m and not self.revisit and q.z>71.5 and not self.triggered then
            mouse(g,c,0,2,dt)
            self.sampleTime=self.sampleTime+dt
            assert(p.tow==1)
            if self.sampleTime>1.19 then
                assert(board.breath==1 and p.speed<.3)
                self:proof(102)
                self.triggered,self.sampleTime=true,0.
            end
        elseif not m and self.triggered and self.sampleTime<1. then
            -- Measure the stroke and brake on the input clock, independent of
            -- how far the swimmer coasted before the shoal arrived.
            local before=self.sampleTime
            self.sampleTime=before+dt
            if before<.6 then c.z=1. end
            if before<.6 and self.sampleTime>=.6 then
                local speed=p.hull.linearVelocity.z
                assert(p.tow>1.6 and speed>6.5 and p.speed>5.)
                self.report(string.format("VH/RELAY stroke=%.2f",speed))
                self:proof(103)
            elseif self.sampleTime>=1. then
                local speed=p.hull.linearVelocity.length
                assert(p.tow==1 and board.surge==0 and speed<2.)
                self.report(string.format("VH/RELAY coast=%.2f",speed))
            end
        elseif t>wait then
            local x=self.revisit and -32.87 or -18.47
            if q.z<62.3 then dive(g,c,V(x,-9.15,62.99),dt)
            elseif q.z<80 then dive(g,c,V(x,-9.04,82.33),dt)
            elseif faults and not self.rounded then
                self.rounded=dive(g,c,V(-15.75,-10.28,98.73),dt)<1.23
            elseif q.z<96.32 then dive(g,c,V(self.revisit and -33.91 or -15.86,-9.63,98),dt)
            else dive(g,c,j.point,dt) end
            if g.duel.melee and not g.duel.stem then
                c.aim=true
                if g.hero.carry.blocking then self:proof(219) end
            end
            if self.revisit then assert(p.tow==1) end
        end
    elseif n==11 then
        if t<.1 then
            for _,row in ipairs(board.paths) do
                for _,spark in ipairs(row) do assert(not spark.enabled) end
            end
        end
        for _,wheel in ipairs(g.network.impellers) do
            local d=p.root.worldPosition-wheel.worldPosition
            if abs(d.z)<.64 then
                assert(d.x*d.x+d.y*d.y<3.2^2,"Pilot missed the bore of "..wheel.name)
            end
        end
        if q.z>122 and q.z<124 then
            assert((p.tow>1.)==(self.revisit~=nil or g.signals.turbo>0))
            self:proof(25)
        end
        if m and not g.signals.lit.pump1 then self:shoot(g,c,dt,g.signals.byId.pump1,331)
        elseif m and q.z>111 and not g.keeps.seen.sea[6] then
            dive(g,c,V(-27.47,-12.34,116.3),dt)
        elseif m and q.z>114.2 and not g.signals.lit.pump2 then
            self:shoot(g,c,dt,g.signals.byId.pump2,332)
        elseif m and q.z>132 and not g.signals.lit.pump3 then
            self:shoot(g,c,dt,g.signals.byId.pump3,333)
        elseif m and t<wait then mouse(g,c,1,-1,dt)
        elseif q.z<151 then dive(g,c,V(-26,self.revisit and -9.35 or -11.41,156),dt)
        elseif not self.revisit and not self.floated then
            if board.supported and p.depth<6. then self:proof(26) end
            if board.supported and p.depth<1.51 then self.floated=true end
        else dive(g,c,V(-26,2,180),dt,self.revisit~=nil) end
        if q.z>152 and q.z<162 then self:proof(n) end
        if q.z>163.34 and q.z<164.34 then self:proof(59) end
        if not p.submerged and q.z>165.71 and q.z<166.86 then self:proof(60) end
    elseif n==12 then
        local pump=g.pressure
        if faults and pump.count==0 and (q-pump.valves[1].center).length<3.45 and not self.wrong then
            local b=g.signals
            if not self.wrongShot then
                self.wrongShot=b.flight.shots+1
            end
            if b.flight.shots<self.wrongShot then
                self:shoot(g,c,dt,b.byId["valve"..(4-pump.lead)],407)
            elseif b.flight.cooldown==0 then
                assert(b:countPair("valve")==0 and pump.pending==0)
                self.wrong=true
                self.report("VH/ORDER wrong lamp rejected")
            end
        elseif pump.count==3 then self:duel(g,c,dt)
        elseif m and q.z<180 and t<4 then
            steer(g,c,pump.valves[1].center,dt,4.)
        elseif m and t<wait+3 and not g.focus.studied[3] then
            focus(g,c,g.herd[3].bone.Hull.worldPosition,dt)
            if g.focus.study[3]>.57 then self:proof(67) end
        elseif pump.pending>0 then
            local index=pump.pending
            local expected=board.first==1 and {1,2,3} or {1,3,2}
            assert(index==expected[pump.count+1])
            local d=pump.valves[index].center-q
            mouse(g,c,heading(d),14,dt)
            if index==1 and d.length<7.4 then c.z=-1. end
            if g.watchers[3].winding<1.24 then self:proof(60+index) end
        elseif pump.count>0 and g.watchers[3].retreat>0 then
            if g.watchers[3].retreat<.81 then self:proof(72+pump.count) end
            if g.watchers[3].retreat<.15 then self:proof(63+pump.count) end
        elseif pump.count>0 then
            assert(not j.interactive)
            local side=pump:nextValve()
            local gap=steer(g,c,j.point,dt,18.,.91)
            if side==2 then
                c.aim=true
                if pump.plates[2][1].charge>.37 then self:proof(104) end
            elseif gap<1.59 and g.hero.carry.ready and g.hero.carry.motion.name=="Ready" then c.press=true end
            if side==3 and gap<6.4 then self:proof(105+pump.steps) end
        else
            local gap=steer(g,c,pump.valves[1].center,dt,5.,1.95)
            if gap<3.38 then
                c.z=0
                self:shoot(g,c,dt,g.signals:target(g),212+g.signals:countPair("valve"))
            end
            if gap>5. then self:proof(12) end
            if not self.revisit and gap>8.8 then c.boost=true end
            if p.speed>=5.4 and gap>7.5 and not self.triggered then c.crouch=true self.triggered=true end
        end
    elseif n==13 then
        assert(g.duel.cleared and not g.herd[3].defeated and not g.herd[3].wreck)
        assert(g.pressure.steps==3 and g.pressure.plates[2][1].charge==1)
        if t>1.2 then self:proof(13) end
        if self.revisit and not settings.bare and t>1.3 and t<4.15 then
            focus(g,c,g.herd[3].bone.Hull.worldPosition+V.UP*.77,dt)
            if t>2.75 then self:proof(68) end
        elseif t>max(wait,1.65) then
            if q.z<210 then steer(g,c,V(-20,2,213),dt,4)
            else steer(g,c,V(-26,2,216.32),dt,1.4,.62) end
            if j.interactive then c.use=true end
        end
    elseif n==14 then
        if t>.91 then self:proof(14) end
        if t>wait+.742 then
            steer(g,c,j.lift,dt,12,.36)
        end
    elseif n==15 then
        assert(not j.seed.enabled and j.lantern.enabled and (j.lantern.worldPosition-j.core-V.UP*1.04).length<.01)
        local camera=g.orbit.camera
        local chest=camera:WorldToScreenPoint(q+V.UP)
        assert(chest.x>.16 and chest.x<.84 and chest.y>.12 and chest.y<.87,"Passenger out of frame")
        assert(camera.node.position.y>q.y,"Camera under the lift")
        if t>11.5 and t<13. and not self.revisit then assert(g.orbit.distance>9.) end
        if t>9.77 then self:proof(n) end
        if t>13.5 and not g.signals.ignited then self:shoot(g,c,dt,g.signals.byId.home,215) end
        if g.signals.ignited and g.network.count>48 then self:proof(216) end
    elseif n==16 and t>wait+.4 then
        assert(self.uses==2 and self.floated and (m or not j.reply))
        assert(g.signals.required==8 and g.duel.cleared and g.duel.phase==4 and g.duel.stem)
        assert(g.network.count==100 and g.signals.ignited and g.dial.received[3])
        local h=g.homeward
        if t>2.5 then self:proof(n) end
        if t>5.8 then self:proof(217) end
        if t>10.2 then self:proof(86) end
        if t>12.4 then self:proof(87) end
        if t>15.1 then self:proof(88) end
        if t>10. and t<17. then
            assert(h.filming and h.count==3 and h.boats[2].enabled and h.boats[3].enabled)
            assert((g.orbit.camera.node.position-h.boats[1].position).length<48.)
        end
        if t<18. then return c end
        assert(not h.filming and h.called and h.boats[1].position.x<20.)
        assert((g.orbit.camera.node.position-q).length<10.)
        if m then
            if not j.reply then c.use=true return c end
            if t-j.reply<4.8 then
                if t-j.reply>1.55 and t-j.reply<1.81 then
                    for k,spark in ipairs(board.sparks) do assert(spark.enabled==(k>1)) end
                elseif t-j.reply>2.86 then
                    for _,spark in ipairs(board.sparks) do assert(not spark.enabled) end
                end
                if g.network.corona.brightness>240 then self:proof(116) end
                return c
            end
        end
        self:proof(89)
        if self.leaf==0 then self.report("VH/CONTROLS main="..self.uses.." autoLift=true") end
        if self.cap~="" and self.story and self.leaf<16 then
            -- The trace branch reopens all recovered entries at the final anchor
            -- with ordinary key edges. Do not charge photo review to timed runs.
            local s=assert(g.visor)
            if self.leaf==0 then
                c.menu=true
                self.leaf,self.changed=1,self.clock
            elseif self.clock-self.changed>.57 then
                local page=self.leaf
                if page<=14 then
                    assert(s.menu and g.suspended and not p.physics.updateEnabled)
                    self:proof(600+page)
                    if page==3 or page==8 or page==12 then c.z=1.
                    elseif page==14 then c.reset=true
                    else c.x=-1. end
                else
                    assert(not s.menu and p.physics.updateEnabled and j.up and g.flowers.count==5)
                    self.report("VH/LOGBOOK letters=3 flowers=5 controls=true recenter=true resumed=true")
                    self:proof(112)
                end
                self.leaf,self.changed=page+1,self.clock
            end
            return c
        end
        self.finished=j.key and j.coreReady and g.boarded and self.gallop and self.jumped and g.damage.opened
            and g.herd[3].damage==0 and not g.herd[3].defeated and g.herd[3].alert==-1
            and g.pressure.count==3 and g.pressure.wind==1 and g.network.count==100
            and board.received[1] and board.received[2] and board.received[3]
        for i,valve in ipairs(g.pressure.valves) do
            assert(valve.opened and valve.base.enabled and valve.indicator.enabled and valve.wheel.position.y>.46)
            assert(valve.badge and valve.badge.enabled and valve.badge.parent==g.herd[3].bone["Plate"..i])
        end
        for i,gift in ipairs(g.flowers.gift) do assert(gift.enabled==not not g.flowers.saved[i]) end
        if faults then
            assert(self.missed and self.wrong and self.retried and self.desk and g.signals.optional==2)
            self.report("VH/FAULTS missed=true order=true retry=true bells=2")
        end
        if m then
            self.finished=self.finished and g.flowers.count==5 and g.focus.count==4
                and g.signals.optional==12 and g.keeps.count.light==8
                and g.keeps.count.sea==6 and g.keeps.count.memory==6
            for _,a in ipairs(require("Game.Journal").achievements) do
                assert(g.player.bonuses[a.key]==1.+a.percent/100)
            end
        end
        self.report(("VH/ARCHIVE main=%d optional=%d lights=%d sea=%d memory=%d"):format(
            g.signals.required,g.signals.optional,g.keeps.count.light,g.keeps.count.sea,g.keeps.count.memory))
        self.report("VH/FIELDNOTES flowers="..g.flowers.count.." records="..g.focus.count)
        self.report(string.format("VH/JOURNEY finished=%s gallop=%s jump=%s slide=%s valves=%d seconds=%.3f",
            tostring(self.finished),tostring(self.gallop),tostring(self.jumped),tostring(self.strike),g.pressure.count,self.clock))
        g.exiting=true
    end
    if c.use then self.uses=self.uses+1 end
    assert(not c.scan and not (c.use and n==7))
    if t>(n==12 and 145. or m and 135. or 48.) or self.clock>(m and 549. or 239.) then
        self.report("VH/ROUTE_STALLED n="..n.." xyz="..q:ToString().." target="..j.point:ToString())
        g.exiting=true
    end
    return c
end
return T
