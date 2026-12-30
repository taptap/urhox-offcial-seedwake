-- Local capture entry. Reuse Start, the baked stage and weather, and drive only
-- the bridge contact and lift clock. Never loaded by the interactive session.
require "_proc.Bench"
local G=require "Game.Session"
local opt=require "_proc.Flags"
local V=Vector3
local frame,origin,prior=0,nil,nil
local folder=assert(opt.review)
local reader=Image:new()
local shots={{1.3,"sail"},{10.3,"bow"},{14.8,"turn"},{22.0,"brake"},{27.9,"stop"},{35.4,"rest"}}
if opt.channel then
    shots={{1.3,"sail"},{7.5,"water"},{10.3,"bow"},{14.8,"turn"},{18.5,"wake"},{24.3,"profile"}}
end
if opt.flagship then
    shots={{1.3,"broadside"},{4.15,"prow"},{6.7,"bridge"},{9.6,"sailing"},{12.46,"aft"},{14.8,"fleet"}}
end
if opt.arrival then shots={{24.1,"approach"},{26.1,"home"},{28.87,"reply"}} end
local firstRead,lastRead=11.2,21.7
if opt.flyby or opt.flex or opt.surveywing or opt.fabricfilm then
    firstRead,lastRead=.75,10.25
    shots={{1.2,"sun"},{4.7,"side"},{7.55,"beacon"},{9.7,"run"}}
end
if opt.outfit then
    shots={{1.3,"broadside"},{3.45,"pivot"},{5.81,"quarter"},{8.26,"prow"},{10.85,"crown"},{13.66,"landing"}}
end
if opt.patina then
    shots={{1.3,"profile"},{3.3,"linen"},{5.48,"stern"},{7.66,"waterline"},
        {9.67,"cloth"},{11.86,"foredeck"},{14.45,"quarter"}}
end
local shot,film,nextRead=1,0,firstRead
local fallbackAt
local contacts=false
local queued={}
local function capture(g,name)
    assert(graphics:TakeScreenShot(reader))
    assert(reader:SavePNG(folder.."/"..name..".png"))
    g.report("VH/PLATE "..name.." "..reader.width.."x"..reader.height)
end
function G:update(dt)
    frame=frame+1
    local h,w,d=self.homeward,self.weather,self.damage
    local trails=d.trails
    local now=w.ocean:GetTime()
    local f=V(-26,12,0)
    if frame==1 then
        -- Cap the capture simulation step, including frames blocked by GPU readback.
        -- This process runs only this shot. Do not alter the interactive clock.
        if opt.movie then engine.minFps=30 end
        w:choose(opt.arrival and "night" or opt.mode or "dusk",true)
        if opt.daylight then w.hour,w.targetHour=13.4,13.4 end
        h:reset()
        for i,pair in ipairs(h.markers) do
            local player={mode="gallop",point=function() return f+V(0,0,pair.position.z) end}
            h:light({player=player,journey=self.journey,fx=self.fx,report=self.report})
            assert(h.count==i+1)
        end
    end
    if frame==58 then
        assert(not w.sunset.failed and w.sunset.last and w.sunset.caps[1]:GetLevels()==10)
        self.report("VH/SPECTRUM 6+56+48 phases, 512x512 with 10 levels, 1024 foam")
        origin=now
    end
    local t=origin and now-origin or 0.
    if fallbackAt then
        -- Exercise the production error branch after the last photographed frame.
        -- Only this local capture instance rejects the dispatch.
        self.network.network=6.+now-fallbackAt
        trails:begin(now)
        h:update(self)
        trails:apply()
        if now-fallbackAt>1.3 then
            assert(h.sea.failed and trails.count>0 and trails.heads[-1])
            self.report("VH/ANALYTIC rejected dispatch, spans="..trails.count)
            trails:begin(now-2.)
            h:update(self)
            assert(not h.sea.origin and h.sea.source[1].gain==0. and trails.count==0)
            self.report("VH/REWIND OK")
            self.exiting=true
        end
        return
    end
    local j=self.journey
    j.step,j.elapsed,j.up=15,120.+t,true
    if opt.arrival then
        -- Voyage:ascend uses lift time = step-16 timer + 17.26, lights at 8.56.
        t=t+18.
        j.step,j.timer=16,t-13.70
        self.network:illuminate(t-5.)
    else self.network.network=t-5. end
    trails:begin(now)
    -- Optional concurrent contact probe, away from the photographed channel.
    -- Drive a real gate body and the swimmer input just under the sampled surface.
    if opt.contacts and t>=3. and t<6. then
        local cell=d.scutes[1]
        if #d.shards==0 then d:launch(cell,1.,V.ZERO,V.ZERO) end
        local point=V(-24.+(t-3.)*2.,0.,12.)
        local waves=w.ocean:SampleSurfaces({point,point+V.FORWARD*2.},now)
        if waves[1]:IsValid() and waves[2]:IsValid() then
            cell.rigid:SetTransform(waves[1].position,cell.rotation)
            d:update(dt,waves[2].position-V.UP*.5)
        end
    elseif opt.contacts and #d.shards>0 then
        assert(contacts)
        d:restore(self.herd)
        trails:begin(now)
    end
    h:update(self)
    trails:apply()
    if opt.contacts and not contacts and trails.fromBody>0 and trails.count>trails.fromBody and h.sea.origin then
        contacts=true
        self.report("VH/COEXIST swimmer="..trails.fromBody.." shard="..(trails.count-trails.fromBody).." grid=active")
    end
    if queued[frame] then capture(self,queued[frame]) end
    if shot<=#shots and t>=shots[shot][1] then
        queued[frame+2]=shots[shot][2]
        local a=h.sea.source[1]
        if opt.patina or opt.fabricfilm then
            for _,boat in ipairs(h.boats) do
                local model=boat:GetComponent("StaticModel")
                for slot=0,3 do
                    assert(model:GetMaterial(slot):GetSurfaceShader().name=="Shaders/BLGL/ShipFinish.shader")
                end
            end
            assert(h.sea.sail:GetSurfaceShader().name=="Shaders/BLGL/Suncloth.shader")
        end
        if opt.daylight then
            assert(not h.sea.lit)
            for _,node in ipairs(h.boats) do
                assert(not node:GetChild("Port"):GetComponent("Light").enabled)
                assert(not node:GetChild("Starboard"):GetComponent("Light").enabled)
            end
            assert(not h.boats[1]:GetChild("Uplight"):GetComponent("Light").enabled)
            for _,lamp in ipairs(h.sea.lamps) do
                assert(lamp.model:GetMaterial(lamp.slot).name==lamp.off.name)
            end
        end
        self.report(string.format("VH/TRIM %s t=%.3f spread=%.4f lamps=%s",shots[shot][2],t,h.sea.spread,tostring(h.sea.lit)))
        assert(not w.sunset.failed and w.sunset.last==now)
        assert(not h.sea.failed)
        -- During the contact probe only swimmer and debris spans may exist.
        if opt.contacts and t>=3. and t<6. then
            for i=1,h.count do assert(not trails.heads[-i]) end
        else
            assert(trails.count==0)
        end
        if t>2. and t<25. then assert(h.sea.origin) end
        self.report(string.format("VH/SOURCE %s t=%.3f response=%.4f yaw=%.3f",shots[shot][2],t,a.gain,a.drive.z))
        if t>35. then assert(a.gain<.001) end
        shot=shot+1
    end
    if opt.movie and t>=firstRead and t<=lastRead and t>=nextRead then
        film=film+1
        -- As in PVDirector, save raw readbacks so PNG compression never paces the shot.
        assert(graphics:TakeScreenShot(reader))
        assert(reader:SaveBMP(string.format("%s/f%04d.bmp",folder,film)))
        self.report(string.format("VH/PTS %04d %.5f",film,t))
        nextRead=math.max(nextRead+1./30,t+.0001)
    end
    if opt.contacts and t>7. then assert(contacts) end
    if frame%45==0 then self.report(string.format("VH/WATER %.3f pos=%s trails=%d",t,h.boats[1].position:ToString(),trails.count)) end
    prior=t
    if (opt.channel and t>24.6) or t>35.8 or (opt.brief and t>15.2) or (opt.arrival and t>29.5) then
        if opt.arrival then assert(h.called and h.filming and h.count==3) end
        h:reset()
        trails:reset()
        assert(h.count==1 and not h.boats[2].enabled and not h.boats[3].enabled and trails.count==0)
        assert(not h.sea.origin and not next(h.sea.source))
        self.report("VH/RESET OK")
        if opt.fault then
            fallbackAt=now
            h.sea.pair[h.sea.index].cs={
                SetShaderParameter=function() return true end,
                DispatchThreads=function() return false end,
                GetLastError=function() return "review: refused dispatch" end}
        else self.exiting=true end
    end
end
function G:after()
    local o,h=self.orbit,self.homeward
    if opt.arrival and h.filming then h:frame(self) return end
    local cam=o.camera
    local p=h.boats[1].position
    local t=prior or 0.
    local aim,eye,angle
    if opt.fabricfilm then
        local f=h.boats[1].direction
        f=V(f.x,0.,f.z):Normalized()
        local r=V(f.z,0.,-f.x)
        local function at(x,y,z) return p+r*x+V.UP*y+f*z end
        local function ease(start)
            local u=math.min(1.,math.max(0.,(t-start)/3.43))
            return u*u*(3.-2.*u)
        end
        if t<4.15 then
            local u=ease(.75)
            aim,eye,angle=at(-1.96,12.36-u*.55,-1.73-u*.84),at(-14.7,10.52+2.19*u,-.63-4.32*u),29.
        elseif t<7.48 then
            local u=ease(4.15)
            aim,eye,angle=at(-1.43,2.48,5.36-u*2.54),at(-7.21-2.86*u,8.46-1.78*u,10.33-u*4.17),33.
        else
            local u=ease(7.48)
            aim,eye,angle=at(-2.04,1.91,4.69-u*3.17),at(-15.3-3.31*u,3.76+.74*u,8.82-2.33*u),26.1+5.12*u
        end
    elseif opt.patina then
        local f=h.boats[1].direction
        f=V(f.x,0.,f.z):Normalized()
        local r=V(f.z,0.,-f.x)
        local function rel(x,y,z) return p+r*x+V.UP*y+f*z end
        if t<2.5 then
            aim,eye,angle=rel(0,9.,.22),rel(-34.,4.,12.3),34.6
        elseif t<4.4 then
            aim,eye,angle=rel(-1.86,12.33,-1.72),rel(-13.67,10.95,-3.6),28.6
        elseif t<6.42 then
            aim,eye,angle=rel(-1.55,2.67,-4.22),rel(-10.62,6.39,-10.37),30.
        elseif t<8.72 then
            aim,eye,angle=rel(-2.3,1.65,4.95),rel(-14.55,2.66,8.44),24.4
        elseif t<10.83 then
            aim,eye,angle=rel(-3.15,7.56,-3.36),rel(-16.64,6.79,-4.65),27.4
        elseif t<13.12 then
            aim,eye,angle=rel(-1.35,2.34,4.85),rel(-7.96,8.41,9.91),31.8
        else
            aim,eye,angle=rel(0,3.46,-.35),rel(-19.16,6.02,10.95),34.2
        end
    elseif opt.surveywing then
        -- One uncut move from the wing pivot, past the observation deck,
        -- to a full view of the deployed membrane in the channel.
        local f=h.boats[1].direction
        f=V(f.x,0.,f.z):Normalized()
        local r=V(f.z,0.,-f.x)
        local u=math.min(1.,math.max(0.,(t-.75)/9.5))
        local function ramp(a,c)
            local k=math.min(1.,math.max(0.,(u-a)/(c-a)))
            return k*k*(3.-2.*k)
        end
        local down=ramp(.016,.439)
        local away=ramp(.45,.975)
        local z=1.18-4.23*down+3.25*away
        aim=p+V.UP*(10.68-7.21*down+5.69*away)+f*z
        eye=p-r*(14.7+.91*down+18.94*away)+V.UP*(8.42-.97*down-2.26*away)
            +f*(7.53-14.4*down+18.82*away)
        angle=31.6+4.1*away
    elseif opt.outfit then
        local f=h.boats[1].direction
        f=V(f.x,0.,f.z):Normalized()
        local r=V(f.z,0.,-f.x)
        local function rel(x,y,z) return p+r*x+V.UP*y+f*z end
        if t<2.4 then
            aim,eye,angle=rel(0,9.,.22),rel(-34.,4.,12.3),34.6
        elseif t<4.65 then
            aim,eye,angle=rel(0,10.83,1.54),rel(-13.,8.51,5.7),33.
        elseif t<7. then
            aim,eye,angle=rel(0,3.39,-3.33),rel(-14.,6.85,-10.28),29.6
        elseif t<9.5 then
            aim,eye,angle=rel(0,2.64,2.02),rel(-16.61,4.33,11.78),27.9
        elseif t<12. then
            aim,eye,angle=rel(0,11.24,-1.53),rel(19.44,9.84,3.11),38.2
        else
            aim,eye,angle=rel(0,4.59,-1.79),rel(-6.21,11.91,-19.5),36.4
        end
    elseif opt.flex then
        local f=h.boats[1].direction
        f=V(f.x,0.,f.z):Normalized()
        local r=V(f.z,0.,-f.x)
        local u=math.min(1.,math.max(0.,(t-.75)/9.5))
        u=u*u*(3.-2.*u)
        local phi=math.rad(211.-121.*u)
        aim=p+V.UP*9.4
        eye=p-f*(37.*math.sin(phi))+r*(37.*math.cos(phi))+V.UP*(4.05+12.1*u)
        angle=35.7
    elseif opt.wing and t<14. then
        local f=h.boats[1].direction
        f=V(f.x,0.,f.z):Normalized()
        local r=V(f.z,0.,-f.x)
        local function rel(x,y,z) return p+r*x+V.UP*y+f*z end
        if t<2.8 then
            aim,eye,angle=rel(0,9.,.22),rel(-34.,4.,12.3),34.6
        elseif t<5.6 then
            aim,eye,angle=rel(0,8.6,.43),rel(-24.,3.1,24.9),36.2
        elseif t<8.1 then
            aim,eye,angle=rel(0,2.55,.3),rel(-19.5,5.5,8.7),34.
        elseif t<11. then
            aim,eye,angle=rel(0,9.5,0),rel(31.55,6.33,17.4),36.3
        else
            aim,eye,angle=rel(0,8.8,.28),rel(-24.,13.8,-28.8),35.7
        end
    elseif opt.flyby then
        -- Dolly along the ship in world space as the channel itself turns.
        local u=math.min(1.,math.max(0.,(t-.2)/11.))
        local phi=math.rad(20.-46.*u)
        local range=34.8-2.16*math.sin(u*math.pi)
        aim=p+V(-.47,8.84-.21*u,0)
        eye=p+V(range*math.sin(phi),4.17-1.63*math.sin(u*math.pi),-range*math.cos(phi))
        angle=38.4
    elseif opt.flagship and t<14. then
        -- Same waterline-relative camera rig for the original and refitted ship.
        local f=h.boats[1].direction
        f=V(f.x,0,f.z):Normalized()
        local r=V(f.z,0,-f.x)
        if t<2.8 then
            aim,eye,angle=p+V(.1,8.55,0),p+V(10.9,4.16,-32.4),34.6
        elseif t<5.6 then
            aim,eye,angle=p+f*1.15+V.UP*7.12,p+f*20.5-r*21.5+V.UP*2.19,40.
        elseif t<8.1 then
            aim,eye,angle=p+f*.68+V.UP*2.35,p+f*4.8-r*19.6+V.UP*5.41,31.
        elseif t<11. then
            aim,eye,angle=p+f*1.19+V.UP*8.,p+f*15.9+r*31.4+V.UP*4.52,34.4
        else
            aim,eye,angle=p+V.UP*8.62,p-f*26.8-r*22.8+V.UP*10.15,38.7
        end
    elseif opt.channel and t<3. then
        aim,eye,angle=p+V(.3,8.4,0),p+V(12.,4.3,-27.9),36
    elseif opt.channel and t<8.3 then
        aim,eye,angle=p+V(-4.5,1.9,0),p+V(-15.5,2.58,-28.5),34
    elseif opt.channel and t>=16.2 and t<21. then
        aim,eye,angle=p+V(5.,1.77,-.6),p+V(22.,5.7,-9.2),37.
    elseif opt.channel and t>=21. then
        aim,eye,angle=p+V(.06,7.8,0),p+V(5.,4.4,36.),31.5
    elseif t<2. then
        aim,eye,angle=p+V(1.3,9.2,0),p+V(7.8,5.6,-19.2),32
    elseif t<11. then
        local dir=h.boats[1].direction
        dir=V(dir.x,0,dir.z):Normalized()
        aim=p+dir*4.8+V.UP*.61
        eye=p+dir*12.8+V(dir.z,0,-dir.x)*-10.1+V.UP*3.08
        angle=29
    elseif opt.flagship then
        aim=p+V(16.,0,-9.7)
        eye=aim+V(2.,58.,-33.)
        angle=44.
    else
        aim=p+V(14.,0,-8.6)
        eye=aim+V(2.,51.,-31.)
        angle=43.
    end
    cam.node.worldPosition=eye
    cam.node:LookAt(aim)
    cam.fov=angle
    o.focus.position=aim
    o.lens.focalRange=52.
end
