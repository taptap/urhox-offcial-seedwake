-- Optional detours on the keyboard/mouse tour. Use the same navigation
-- helpers as the main journey, including actual camera and swim inputs.
local settings=require "_proc.Flags"
local V=Vector3
local min,sin=math.min,math.sin
local Tour={}

---@param self JourneyTest
---@param g ArkSession
---@param c ArkCommand
function Tour.collect(self,g,c,dt,nav)
    local heading,delta,mouse=nav.heading,nav.delta,nav.mouse
    local dive,steer=nav.dive,nav.steer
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
            if kind=="memory" and id<=2 then
                if g.keeps.photo~=id then
                    for _,rec in ipairs(g.keeps.notices) do if rec.photo==id then return true end end
                elseif g.keeps.exposure>3.82 then
                    if g.keeps.exposure<4.23 then self:proof(320+id) end
                    return true
                end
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
                if kind=="light" and id>=7 and dist<3.4 then
                    if g.duel.slot~=2 then c.weapon=2 end
                    c.aim=true
                end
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
        -- The kit goes back on the belt after five idle seconds. Ask for the place,
        -- not for a drawn weapon: holding the button draws it again.
        if n==10 and g.duel.river and not g.duel.stem and q.z>82 then
            if q.z>=88.3 then self.backflow=(self.backflow or 0)+dt end
            c.aim=(self.backflow or 0)>3.8
            if c.aim and g.duel.slot~=2 then c.weapon=2 end
            if g.hero.carry.blocking then self:proof(219) end
        end
        if dist<1.23 then self.field=self.field+1 end
    end
    return true
end

-- Follow actual notebook clicks, not direct inventory writes. This route
-- includes a cancelled pin and a resumed score to check they don't leak.
---@param self JourneyTest
function Tour.music(self,g,c,dt,nav)
    local heading,dive,steer=nav.heading,nav.dive,nav.steer
    local j,p,s=g.journey,g.player,g.song
    local n=j.step
    local z=n==3 and 1 or n==8 and 2 or n==13 and 3
    local pin=n==2 and g.signals.armed and not self.pinTested
    if not z and not pin then return false end
    if settings.replay and z==1 and s.progress[1]==9 and not self.playedAgain then
        if not self.replaying then
            assert(s.completed==1 and s.best[1]>=3)
            self.replaying=true
            self.bookTime=nil
            self.firstBest=s.best[1]
        elseif s.current then
            self.reopened=true
        elseif self.reopened then
            assert(s.completed==1 and s.best[1]>=self.firstBest)
            self.playedAgain=true
            self.report(("VH/REPLAY song=1 from=%d to=%d unique=1"):format(self.firstBest,s.best[1]))
        end
    end
    if z and s.progress[z]==9 and (not settings.replay or self.playedAgain) then
        if self.bookTime then
            self.bookTime=nil
            self.report("VH/SONG done="..z.." best="..s.best[z])
        end
        return false
    end
    local click=require("_proc.SurveyTest").press
    if pin or not s.current then
        local old=self.bookTime or 0.
        local function edge(t) return old<t and old+dt>=t end
        self.bookTime=old+dt
        if old==0. then c.menu=true
        elseif edge(.51) then
            assert(g.visor.menu and g.suspended)
            click("index-4")
        elseif edge(.78) then
            click(pin and "collection-2" or "collection-5")
        elseif edge(1.36) then
            self:proof(pin and 870 or 870+z)
        elseif edge(1.59) then
            if z==2 then c.botany=true else click("pin-patrol") end
        elseif pin and edge(2.28) then
            assert(not g.visor.menu and s.pin and s.pin.page==2)
            self:proof(875)
            c.botany=true
        elseif pin and old>=2.5 then
            assert(not s.pin and not g.flowers.track)
            self.bookTime,self.pinTested=nil,true
            self.report("VH/NOTES pin cancelled")
        elseif old>3.1 then error("Notebook tracker did not respond at step "..n) end
        return true
    end
    assert(s.current==z and g.player.physics.updateEnabled)
    self.bookTime=0.
    local note=s.target
    if not note then return true end
    if self.lastNote~=note then
        self.lastNote,self.noteStart=note,self.clock
    end
    assert(self.clock-self.noteStart<24.,"Missed note "..z.."/"..s.next)
    if z==1 and s.next==4 and not self.interrupted then
        self.interrupted=true
        c.botany=true
        return true
    end
    local pos=note.at-V.UP*.94
    local q=p:point()
    local delta=pos-q
    local action=note.action
    if z==2 then
        dive(g,c,pos,dt)
        if delta.length<2. then
            if action=="hush" then c.up,c.boost,c.z=false,false,0.
            elseif action=="rise" then c.up,c.boost=true,false
            elseif action=="dive" then c.up,c.boost=false,true
            else c.z=1. end
        end
    else
        local d=steer(g,c,pos,dt,z==1 and 9 or 15,.71)
        if z==3 and g.duel.slot~=2 then c.weapon=2 end
        if z==1 then
            c.boost=d>5.2 and c.z==1.
            if action=="jump" and d<3. then c.jump=d<2.8 and not p.jumping end
        elseif action=="hold" and d<2. then
            c.aim=true
            c.z=0.
        elseif action=="dash" and d<2.8 then
            c.burst=g.duel.cool<=0. and math.abs((heading(delta)-g.orbit.yaw+180)%360-180)<43
            if c.burst then c.z=1. end
        elseif action=="cut" and d<1.77 and g.hero.carry.ready then
            c.press=g.hero.carry.motion.name=="Ready"
        end
    end
    if s.next==2 and self.clock-self.noteStart>.3 then self:proof(880+z) end
    if s.next==7 and self.clock-self.noteStart>.44 then self:proof(890+z) end
    return true
end

-- Observe the normal collection route. These probes never grant an item.
function Tour.harvest(self,g)
    local f,k=g.flowers,g.keeps
    local seen=self.finds
    if not seen then
        seen={receipts={},flowers={},sites={},reef={},count=0}
        self.finds=seen
    end
    for _,flight in ipairs(g.gather.live) do
        if flight.time>0. and not flight.landed then
            if flight.item then
                assert(flight.item.node.enabled and not (flight.item.beam and flight.item.beam.enabled))
                if flight.notice then assert(flight.notice.waiting) end
            end
            if flight.time>flight.duration*.51 then
                self:proof(({memory=2000,light=2100,sea=2200,flower=2300,gear=2400,letter=2500})[flight.kind]+flight.index)
            end
        elseif flight.landed then
            assert(not flight.notice and not flight.item)
        end
    end
    local note=k:receipt(g)
    if note then
        assert(k.seen[note.kind][note.index] and note.count<=k.count[note.kind])
        if note.age>.34 then
            local id=note.kind..note.index
            if not seen.receipts[id] then
                seen.receipts[id]=true
                seen.count=seen.count+1
                self.report("VH/RECEIPT "..id.." "..note.title.." "..note.label)
                self:proof(({light=1100,memory=1200,sea=1300})[note.kind]+note.index)
            end
        end
    end
    if g.focus.framed and g.focus.studied[g.focus.framed] and g.player.aiming and not g.signals.down then
        self:proof(1500+g.focus.framed)
    end
    for i,a in ipairs(k.items) do
        if a.clasp.enabled then
            assert(k.seen[a.kind][a.index] and not g.duel.active)
            if not a.flight then
                assert(not a.node.enabled)
                seen.sites[i]=true
            end
        end
    end
    for i,a in ipairs(k.reefs) do
        if a.clasp.enabled then
            assert(g.dial.visited[i] and k.seen.light[i+3])
            seen.reef[i]=true
        end
    end
    for i,n in ipairs(f.flower) do
        if not f.saved[i] then assert(f.gathered[i]==0.) end
        if f.saved[i] then
            assert(not f:available(i,g.journey.step))
            if f.gathered[i]==1. and not seen.flowers[i] then
                assert(f.lamps[i].brightness==0.)
                for slot in pairs(f.stamens[i]) do
                    assert(n:GetComponent("StaticModel"):GetMaterial(slot).name=="Materials/Copper.xml")
                end
                seen.flowers[i]=true
                self:proof(1400+i)
                self.report("VH/GATHERED "..i.." folded=true")
            end
        end
    end
end

function Tour.checkHarvest(self,g,reset,c)
    local f,k=g.flowers,g.keeps
    if reset then
        local intro=g.homeward.filming
        assert(intro==not self.leftIntro and g.journey.step==1)
        assert(not k.notices[1] and #g.gather.live==0)
        for _,a in ipairs(k.items) do
            assert(not a.clasp.enabled and not a.rest and not a.flight)
            if a.beam then
                local d=(a.at-g.orbit.camera.node.worldPosition).length
                local message=("VH/RESTORE memory=%d model=%s beam=%s distance=%.2f step=%d"):format(
                    a.index,tostring(a.node.enabled),tostring(a.beam.enabled),d,g.journey.step)
                self.report(message)
                local active=a.first==1
                assert(a.node.enabled==active,message)
                if active then
                    assert(intro and d>78. or not intro and d<34.,message)
                    assert((a.node.worldScale-V.ONE*a.scale).length<.001,message)
                end
                assert(a.beam.enabled==(active and not intro),message)
            end
        end
        for _,a in ipairs(k.reefs) do assert(not a.clasp.enabled) end
        for i,n in ipairs(f.flower) do
            for slot,mat in pairs(f.stamens[i]) do
                assert(n:GetComponent("StaticModel"):GetMaterial(slot).name==mat.name)
            end
        end
        if intro then
            -- Leave the opening with a real look input. Check the very next
            -- displayed frame, including lights that were culled at sea.
            self.leftIntro=true
            c.dx=12.
            return false
        end
        self.report("VH/GATHER reset=true camera=shoulder")
        return true
    end
    local marks=self.finds
    assert(marks.count==20,"Collection receipts: "..marks.count)
    for i=1,5 do assert(marks.flowers[i] and f.gift[i].enabled) end
    for i=1,3 do assert(marks.reef[i]) end
    for i=1,#k.items do assert(marks.sites[i],"Missing clasp "..i) end
    assert(g.journey.coreReady and g.journey.key and g.signals.armed and g.dial.received[3])
    self.report("VH/GATHER receipts=20 sites="..#k.items.." reef=3 flowers=5")
end
return Tour
