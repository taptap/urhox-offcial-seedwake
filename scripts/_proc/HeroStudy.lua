local petalRig=require "Game.PetalRig"
-- In-engine motion contact sheets and the five-light portrait sitting.
-- Launched only by -vh-study. Uses the baked actor, real FSM and normal
-- SceneDrawableUpdateFinished hook, including KawaiiPhysics, IK and props.
local V,Q=Vector3,Quaternion
local dt=1/60
local Meadow=require "Game.Meadow"
local Finish=require "Game.Finish"
local P=V(-25.,25.035,-264.)
local bay=V(-26.,12.,-91.)
local kiln=V(-26.,2.03,187.)
local pool=V(-24.1,-8.32,28.2)

-- name, FSM state, blend value, selected frame, view azimuth, centre height
local poses={
    {"Breathe","Ground",0.,159,27,.841},
    {"Walk","Ground",1.7,68,134,.83},
    {"Jog","Ground",4.3,64,64,.834},
    {"Sprint","Ground",7.6,57,111,.844},
    {"Stalk","Crouch",0.,63,6,.694},
    {"Sneak","Crouch",1.72,82,144,.696},
    {"Leap","Leap",0.,31,29,.961},
    {"Land","Land",0.,14,49,.68},
    {"Slide","Slide",0.,32,96,.529},
    {"Saddle","Saddle",0.,66,20,.95},
    {"Tread","Dive",0.,65,49,.932},
    {"Swim","Dive",3.75,85,75,.864},
    {"Resonate","Resonate",0.,73,14,.835},
    {"Draw","Draw",0.,83,26,.894},
    {"Release","Release",0.,13,79,.869},
    {"Inspect","Inspect",0.,69,53,.657},
    {"Splice","Splice",0.,68,3,.86},
    {"Hit","Hit",0.,24,101,.886},
}
-- Extend a sitting beyond its selected still to cover an entire take,
-- including incoming FSM blends and both extremes of the pitch range.
local span={Breathe=232,Walk=88,Jog=72,Sprint=80,Stalk=193,Sneak=96,Leap=63,Land=25,Slide=54,
    Saddle=84,Tread=134,Swim=148,Resonate=116,Draw=174,Release=24,Inspect=123,Splice=104,Hit=42}
local views={
    -- name, action, season, actor, yaw, camera offset, focus offset, fov, frame, speed, bow pitch
    {"Front","Ground","dusk",P,-4,V(.269,1.48,1.388),V(.04,1.311,.065),32,138},
    {"Blink","Ground","dusk",P,-26,V(.039,1.493,.823),V(.005,1.472,.073),28,59},
    {"Haven","Ground","dusk",P,0,V(.052,1.09,-3.013),V(-.067,.894,0),38,93},
    {"Quarter","Ground","dusk",P,0,V(1.778,.999,-2.465),V(0,.882,0),37,81},
    {"Boot","Ground","dusk",P,0,V(.743,.136,-.41),V(.051,.14,.01),32,91},
    {"Rain","Ground","storm",bay,0,V(.493,1.576,1.288),V(0,1.362,.065),32,129},
    {"Grotto","Dive","dive",pool,0,V(2.394,1.451,1.312),V(.046,.867,.12),31,99,4.16},
    {"Rise","Dive","dive",pool,0,V(2.541,1.13,1.115),V(.046,.881,.12),30,82,4.16},
    {"Brine","Dive","dive",pool,0,V(.521,-.08,1.638),V(0,.853,.517),36,47,4.16},
    {"Visage","Draw","dive",kiln,0,V(.921,1.688,1.242),V(.083,1.359,.225),26,109,0,-1.64},
    {"Ember","Draw","dive",kiln,0,V(1.163,1.613,.988),V(.066,1.359,.195),26,96,0,-5.4},
    {"Wrist","Draw","dive",kiln,0,V(-.689,1.195,.686),V(.069,1.345,.356),39,113,0,-4.1},
    {"Eclipse","Ground","night",P,160,V(.335,1.429,-1.206),V(0,1.388,-.076),29,131},
    {"Moon","Ground","night",P,159.7,V(-2.32,1.29,3.21),V(-.907,1.217,-.526),44,120},
    {"Listen","Resonate","storm",bay,0,V(.804,1.559,1.236),V(.035,1.345,.148),31,151},
    {"Temple","Ground","dusk",P,-9,V(.241,1.566,.862),V(.022,1.491,.078),30,138},
    {"Aureole","Ground","dusk",P,138,V(.095,1.468,-1.088),V(.15,1.411,-.039),34,138},
    {"Sedge","Ground","dusk",P,0,V(-.58,.431,-1.49),V(1.87,.315,1.86),34,136},
    {"Levee","Ground","dusk",P,0,V(.51,.781,-3.66),V(-.32,.864,.429),39,130},
    {"Spindrift","Ground","dusk",P,21,V(1.44,.515,-2.94),V(-.84,.982,.68),35,130},
    {"Saltwind","Ground","dusk",P,0,V(1.18,.379,-.72),V(1.98,.391,.44),33,130},
    {"Thread","Ground","dusk",P,-12,V(.45,1.156,-1.38),V(-.096,.977,-.137),33,130},
    {"Pollen","Ground","dusk",P,0,V(-1.932,.971,-1.27),V(-2.617,.546,-.989),31,130},
    {"Littoral","Ground","dusk",P,0,V(2.174,.796,-1.17),V(2.869,.538,-.492),27,130},
    {"Sunward","Ground","dusk",P,142,V(.134,1.494,-.839),V(-.018,1.505,-.073),30,138},
    {"Feather","Ground","dusk",P,0,V(7.89,2.12,3.68),V(6.19,1.32,6.64),27,131},
    {"Gale","Ground","storm",P,0,V(.51,.781,-3.66),V(-.32,.864,.429),39,132},
    {"Grove","Ground","dusk",P,0,V(-28.1,6.42,-.42),V(-37.1,6.77,-7.4),51,132},
    {"Inlet","Ground","dusk",P,0,V(-7.4,2.79,-3.11),V(-2.96,1.05,6.53),46,132}
}

local turns={
    {"Bearing","Ground","dive",kiln,0,V(.832,.662,2.447),V(.0,.702,.0),43,180},
    {"Track","Draw","dive",kiln,0,V(-.782,1.506,1.955),V(.0,1.247,.0),36,180,0.,-9.}
}

---@class HeroStudy
---@field done boolean
---@field hero ExpeditionPose
---@field scene Scene
---@field weather ArkWeather
---@field net SignalNetwork
---@field report fun(line:string)
---@field rig boolean
---@field cycle boolean
---@field trail boolean
---@field turning boolean
---@field last integer
---@field folder string
---@field reader Image
---@field port File
---@field index integer
---@field age integer
---@field frame integer
---@field list any[]
---@field card any
---@field screen SeedTransmission
---@field gripError number
---@field nockError number
---@field ikError number
---@field linked integer
---@field recorded integer
local M={}
M.__index=M

---@param scene Scene
---@param weather ArkWeather
---@param net SignalNetwork
---@param hero ExpeditionPose
---@param screen SeedTransmission
---@param opt table<string,any>
---@param report fun(line:string)
function M.new(scene,weather,net,hero,screen,opt,report)
    local trail=opt.study=="trail"
    local rig=opt.study=="rig" or opt.study=="cycle" or trail
    local folder=opt.root.."/.cache/verdant/"
    local prefix=tostring(opt.prefix or "Study")
    assert(string.match(prefix,"^%w+$"))
    engine.minFps=60
    engine.maxFps=60
    scene.updateEnabled=false
    local list={}
    local turning=opt.study=="turn"
    for _,slot in ipairs(turning and turns or rig and poses or views) do
        local gait=(slot[2]=="Ground" or slot[2]=="Crouch") and slot[3]~=0
        if (not trail or gait) and (not opt.only or string.find("_"..opt.only.."_","_"..slot[1].."_",1,true)) then
            list[#list+1]=slot
        end
    end
    assert(#list>0,"No matching portrait")
    local port=File(folder..prefix..".joints",FILE_WRITE)
    assert(port:IsOpen())
    local sk=hero.mesh.skeleton
    port:WriteUInt(sk.numBones)
    for j=0,sk.numBones-1 do port:WriteString(sk:GetBone(j).name) end
    return setmetatable({scene=scene,weather=weather,net=net,hero=hero,screen=screen,report=report,
        done=false,rig=rig,trail=trail,turning=turning,cycle=opt.study=="cycle",last=0,folder=folder..prefix,reader=Image:new(),index=0,age=0,
        frame=0,list=list,port=port,gripError=0.,nockError=0.,ikError=0.,linked=0,recorded=0},M)
end

---@param self HeroStudy
local function advance(self)
    self.index=self.index+1
    self.age=0
    local t=self.list[self.index]
    if not t then
        self.done=true
        self.report(string.format("VH/CONTACT frames=%d linked=%d left_mm=%.5f right_mm=%.5f ik_mm=%.5f",
            self.recorded,self.linked,self.gripError*1000.,self.nockError*1000.,self.ikError*1000.))
        self.report("VH/ALBUM complete="..#self.list)
        return
    end
    if self.rig then
        local a=math.rad(t[5]-26)
        t={t[1],t[2],"dusk",P,-26,V(math.sin(a)*2.651,t[6]+.268,math.cos(a)*2.651),
            V(0,t[6],.059),40.,t[4],t[3]}
    end
    local w,h,c=self.weather,self.hero,self.weather.camera
    local p=t[4] --[[@as Vector3]]
    if t[3]=="night" then
        self.net:elevate(119.)
        self.net:illuminate(7.62,V(-.093,.181,-1.))
        p=self.net.position+V.UP*.145
    end
    local reset=t[3]~=w.mode or (h.actor.worldPosition-p).length>1. or self.index==1
    w:choose(t[3],true)
    w.fixedTime=3.72
    w:exposure(true)
    h.actor:SetWorldTransform(p,Q(t[5],V.UP))
    h.touching=t[2]~="Dive" and t[2]~="Saddle"
    h.pitch=t[11] or 0.
    h.yaw=0.
    h.charging=1.
    if reset then
        for _,sim in ipairs(h.sims) do sim:ResetDynamics() end
        w.capture:RequestCapture()
    end
    c.node.position=p+t[6]
    c.node:LookAt(p+t[7])
    c.fov=t[8]
    local point=self.scene:GetChild("F1",true)
    point.position=p+t[7]
    local f=c.node:GetComponent("DepthOfField")
    f:FocusOnNode(point)
    f.focalRange=self.rig and 2.7 or .598
    f.bokehBrightness=.63
    f.nearBlurScale=.35
    f.farBlurScale=.82
    f.maxBlur=self.rig and 2.1 or 5.3
    if t[1]=="Moon" then f.farBlurScale=.092 f.focalRange=52. f.maxBlur=1.87 end
    if t[1]=="Levee" or t[1]=="Grove" or t[1]=="Gale" or t[1]=="Inlet" then
        f.farBlurScale=.132 f.focalRange=44. f.maxBlur=2.62
    end
    if t[1]=="Sedge" then f.farBlurScale=.38 f.focalRange=2.4 f.maxBlur=3.4 end
    if t[1]=="Feather" then f.focalRange=5.7 f.maxBlur=2.7 end
    self.card=t
    self.frame=t[9]
    if self.index==1 then self.frame=math.max(130,self.frame) end
    self.last=self.turning and 300 or self.cycle and math.max(self.frame,span[t[1]]) or self.frame
    if self.trail then self.frame,self.last=172,246 end
end

function M:tick(frame)
    if self.age==self.frame+2 and self.index>0 then
        -- Retry a missed Vulkan read before the next present can change the pose.
        if not graphics:TakeScreenShot(self.reader) then
            self.report("VH/READBACK retry="..self.card[1].." frame="..frame)
            assert(graphics:TakeScreenShot(self.reader),"readback: "..self.card[1])
        end
        assert(self.reader.width==graphics.width and self.reader.height==graphics.height,"readback size")
        assert(self.reader:SavePNG(self.folder.."_"..self.card[1]..".png"))
    end
    if self.index==0 or self.age==self.last+2 then advance(self) end
    if self.done then return end
    self.age=self.age+1
    local a=self.card
    local h=self.hero
    if self.trail then
        -- Warm up at the start, then travel through the meadow. The last
        -- 150 samples include world-space inertia that a treadmill misses.
        local heading=Q(-17.,V.UP)
        local p=P+heading*V(0,0,a[10]*(math.max(71,self.age)-172)*dt)
        p=V(p.x,h.terrain:GetHeight(p),p.z)
        h.actor:SetWorldTransform(p,heading)
        local camera=self.weather.camera.node
        camera.position=p+a[6]
        camera:LookAt(p+a[7])
        self.scene:GetChild("F1",true).position=p+a[7]
    end
    if self.turning then h.actor.worldRotation=Q(math.max(0,self.age-60)*1.5,V.UP) end
    h.elapsed=.282+(self.age-1)*dt
    if a[1]=="Blink" then h.elapsed=2.778-dt end
    if self.cycle and a[2]=="Draw" and self.age>self.frame+2 then
        local u=(self.age-self.frame-2)/(self.last-self.frame-2)
        local wave=math.sin(math.pi*2*u)
        h.pitch=wave*(wave>0 and 72. or 54.)
        h.yaw=wave*11.
        h.charging=.5+.5*math.cos(math.pi*4*u)
    end
    h:animate(dt,a[2],a[10] or 0.,self.weather.storm)
    self.weather:update(dt)
    self.net:turn(20.76,a[3]=="night" and 1. or 0.)
    self.screen:update(dt,nil,self.weather.camera)
    if frame%3==0 then Meadow.wind(self.weather.storm) end
    self.scene:Update(dt)
    if frame==22 or frame==57 then Meadow.refresh(self.scene) end
    if frame==60 then self.report("VH/VIEW "..graphics.width.."x"..graphics.height) end
end

function M:sample()
    if self.done or self.index==0 then return end
    local h,a=self.hero,self.card
    if self.age==self.frame then
        local state=h.fsm:GetCurrentState(0)
        local expected=(a[1]=="Jog" or a[1]=="Sprint") and a[1] or a[2]
        self.report("VH/STUDY "..a[1].." "..h:check())
        assert(state==expected and Finish.idle() and self.weather.capture.ready,a[1].." not settled")
    end
    if self.age<=self.last and (self.rig or self.turning or self.age==self.frame) then
        local stream=self.port
        stream:WriteString(a[1])
        stream:WriteUInt(self.age)
        local sk=h.mesh.skeleton
        local bun=h.bones.Head.node:GetChild("Filament"):LocalToWorld(V(0,1.71,-.061))
        local tip=sk:GetBone(petalRig.name("Head")):GetFinalWorldTransform()*petalRig.offset("Head",V(0,.244,-.110)) --[[@as Vector3]]
        assert((bun-tip).length<.001,"Hair slipped off the live head: "..a[1])
        for j=0,sk.numBones-1 do stream:WriteMatrix3x4(sk:GetBone(j):GetFinalWorldTransform()) end
        self.recorded=self.recorded+1
        if h.showing then
            local left=sk:GetBone("GripL"):GetFinalWorldTransform().translation
            local right=sk:GetBone("GripR"):GetFinalWorldTransform().translation
            local aerr=(h.lens.worldPosition-left).length
            local berr=(h.lens:GetChild("Ray").worldPosition-right).length
            self.gripError=math.max(self.gripError,aerr)
            self.nockError=math.max(self.nockError,berr)
            self.ikError=math.max(self.ikError,h.range)
            self.linked=self.linked+1
        end
    end
end

-- Optional normal-entry ride. Record both live skeletons after physics and IK,
-- from the first mounted presentation through the last, without moving the camera.
---@param game ArkSession
---@param options table<string,any>
function M.ride(game,options)
    local label=tostring(options.riding)
    assert(string.match(label,"^%w+$") and options.route=="express")
    local file=File(options.root.."/.cache/verdant/"..label..".joints",FILE_WRITE)
    assert(file:IsOpen())
    local total,peak=0,0.
    local actor=game.hero.mesh.skeleton
    local mount=assert(game.herd[1],"missing Sailhart").mesh.skeleton
    file:WriteUInt(actor.numBones+mount.numBones)
    for _,sk in ipairs({actor,mount}) do
        for i=0,sk.numBones-1 do file:WriteString(sk:GetBone(i).name) end
    end
    SubscribeToEvent("PostRenderUpdate",function()
        local p=game.player
        if game.exiting then return end
        if p.riding then
            assert(p.mount==game.herd[1])
            total=total+1
            peak=math.max(peak,p.speed)
            file:WriteString("Saddle")
            file:WriteUInt(total)
            for _,sk in ipairs({actor,mount}) do
                for i=0,sk.numBones-1 do file:WriteMatrix3x4(sk:GetBone(i):GetFinalWorldTransform()) end
            end
        elseif total>0 then
            file:Close()
            game.report(string.format("VH/RIDING frames=%d peak=%.3f dismounted=true",total,peak))
            game.exiting=true
        end
    end)
end

function M:close() self.port:Close() end
return M
