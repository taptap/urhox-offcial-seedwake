local Synth=require "urhox-libs/Audio/SoundSynth"
local Voice=require "urhox-libs/Audio/SoundPlayer"
local Palette=require "Game.Sound.Canopy"
local V=Vector3
local min,max,abs=math.min,math.max,math.abs
local function sat(x) return min(1.,max(0.,x)) end
local function ease(x,y,t) return x+(y-x)*sat(t) end
local function space(x) return "Ark."..x end
local Sea,Life,Near,Far,Hall,Song=space("Surface"),space("Wildlife"),space("Gear"),space("Shore"),space("Vault"),space("Song")
local cues={approach=.29,engage=.37,resolve=.48}
local Finds=space("Finds")
-- Confirmation notes share the music's reverb but not its volume. They answer the player.
local Cue=space("Cue")
local archery={taut=true,nock=true,anchor=true,bowshot=true,strikebell=true,string=true}
local pickup={drawn=true,wick=true,petals=true,locket=true,pearl=true}
local function setup(camera,scene)
    audio:SetListener(camera.node:CreateComponent("SoundListener",LOCAL))
    Voice.Init({scene=scene,voices={[Life]=14,[Near]=9,[Far]=7,[Song]=4,[Finds]=8,[Cue]=4},seed=17457})
    local tone=AudioBiquadEffect()
    tone.frequency=19100
    local vault=AudioReverbEffect()
    vault.decayTime,vault.damping,vault.preDelay=2.179,.61,.019
    local comp=AudioCompressorEffect()
    comp.threshold,comp.ratio,comp.knee=-8.,5.,5.
    local gain=AudioGainEffect(.852)
    for _,bus in ipairs({Life,Near,Far}) do assert(audio:SetBusOutput(bus,Sea)) end
    assert(audio:AddBusEffect(Sea,tone))
    assert(audio:AddBusEffect(Hall,vault))
    assert(audio:SetBusSend(Sea,Hall,.12))
    assert(audio:SetBusSend(Song,Hall,.158))
    assert(audio:SetBusSend(Cue,Hall,.158))
    -- A separate, low send keeps the soft click above hoofbeats and the dive filter.
    assert(audio:SetBusSend(Finds,Hall,.108))
    assert(audio:AddBusEffect("Master",comp))
    assert(audio:AddBusEffect("Master",AudioSoftClipEffect(.74)))
    assert(audio:AddBusEffect("Master",gain))
    local near={string=true,ripple=true,spring=true,wood=true,reed=true,paddle=true,stroke=true}
    local far={cascade=true,thunder=true,gull=true,breakers=true,depth=true,rain=true}
    local music={canopy=true,seeds=true,chorale=true,run=true}
    for _,name in ipairs(Palette.names) do
        local k=name:sub(5)
        -- Keep confirmation notes clear of the underwater low pass and hoof pool.
        local bus=(pickup[k] or archery[k]) and Finds or cues[k] and Cue or music[k] and Song or far[k] and Far or near[k] and Near or Life
        Voice.Register(name,{bus=bus,max=4,priority=pickup[k] and 9 or near[k] and 7 or 4,nearDistance=5.,rolloff=.693,
            wait=.16,pitchJitter=(bus==Song or bus==Finds or bus==Cue) and 0. or .032,gainJitter=pickup[k] and 0. or .022})
    end
    Synth.SetFrameBudget(2.55)
    -- Prime the world once. Synthesis cannot block an arrow impact or a late camera cut.
    for _,name in ipairs(Palette.names) do
        for variant=1,Synth.GetVariants(name) do assert(Synth.Get(name,variant),name) end
    end
    return tone,gain
end

---@class CompositeAudio
---@field g ArkSession
---@field filter AudioBiquadEffect
---@field trim AudioGainEffect
---@field harmony SoundPlayerLayers
---@field surf SoundPlayerLoop
---@field rain SoundPlayerLoop
---@field depth SoundPlayerLoop
---@field chamber SoundPlayerLoop
---@field tide SoundPlayerLoop
---@field stringLoad SoundPlayerLoop
---@field motor SoundPlayerLoop[]
---@field cascades SoundPlayerLoop[]
---@field clock number
---@field wet number
---@field text number
---@field head number
---@field lastStep number|nil
---@field floor number
---@field thunder number
---@field high number
---@field step number
---@field leftPull integer
---@field rightPull integer
---@field timer number
---@field low number
---@field sounds integer
---@field ambient integer
---@field ready boolean
---@field mix number[]
local M={}
M.__index=M

---@param g ArkSession
function M.new(g)
    local tone,gain=setup(g.orbit.camera,g.scene)
    local layers=Voice.Layers({"ark_canopy","ark_seeds","ark_run","ark_chorale"},
        {bus=Song,gains={.39,.258,.0,.0},smoothing=.69})
    local function loop(name,at)
        return Voice.Loop("ark_"..name,{gain=0.,position=at,smoothing=.203})
    end
    local motor={}
    for i,a in ipairs(g.herd) do motor[i]=loop("turbine",a.node.worldPosition) end
    local cascades={}
    for i,point in ipairs(g.weather.pools) do
        cascades[i]=loop("cascade",point)
        cascades[i]:SetPitch(.727+.143*i)
    end
    local self=setmetatable({g=g,filter=tone,trim=gain,harmony=layers,motor=motor,cascades=cascades,
        surf=loop("breakers"),rain=loop("rain"),depth=loop("depth"),tide=loop("tension"),
        stringLoad=Voice.Loop("ark_taut",{gain=0.,smoothing=.035}),
        chamber=loop("turbine",V(-26,6,204)),clock=0.,wet=0.,text=0.,head=0.,floor=0.,
        thunder=0.,high=0.,step=0.,leftPull=0,rightPull=0,timer=0.,low=20000.,sounds=0,ambient=0,ready=false,
        mix={.39,.268,0.,0.}},M)
    Voice.Scatter("ark_gull",{first={3.,7.},interval={12.,22.},gain={.133,.24},
        position=function(pos,rng) return V(-26+rng:Range(-19.,24.),34.,-218+rng:Range(-9.,12.)) end})
    g.report(string.format("VH/AUDIO recipes=%d mixRate=%d device=%s world=%s master=%d room=%d music=4x48kHz",
        #Palette.names,audio:GetMixRate(),tostring(audio:IsPlaying()),audio:GetBusOutput(Life),
        audio:GetNumBusEffects("Master"),audio:GetNumBusEffects(Hall)))
    return self
end

function M:emit(name,point,gain,pitch,delay)
    local handle=Voice.Play("ark_"..name,{position=point,gain=gain,pitch=pitch,delay=delay})
    if handle then self.sounds=self.sounds+1 end
    return handle~=nil and handle~=false
end

local bowNotes={
    draw={"nock",.31,0.,1.,0.},anchor={"anchor",.32,0.,1.,0.},
    loose={"bowshot",.39,.42,1.21,-.29},chime={"strikebell",.48,.35,1.12,-.16},
    chip={"clang",.187,.33,1.36,-.34}
}
function M:bow(kind,power)
    local spec=bowNotes[kind]
    local gain,pitch=spec[2]+spec[3]*power,spec[4]+spec[5]*power
    local ok=self:emit(spec[1],nil,gain,pitch)
    if kind=="loose" then self:emit("string",nil,.23+.24*power,.91+.22*power) end
    if self.g.driver then
        self.g.report(("VH/STRING t=%.4f name=%s power=%.3f cue=%s gain=%.3f pitch=%.3f accepted=%s"):format(
            self.g.age,kind,power,spec[1],gain,pitch,tostring(ok)))
    end
end

-- The cape turns to bridge planks, then the dry foundry floor.
local function footstep(self,point,gain,pitch)
    if point.z< -128.34 then
        self:emit("reed",point,gain*.79,pitch*.93)
        self:emit("wood",point,gain*.45,pitch*.78)
    elseif point.z>167. and point.y<16. then
        self:emit("wood",point,gain*.71,pitch*.82)
        self:emit("clang",point,gain*.24,pitch*.68,.014)
    else
        self:emit("wood",point,gain,pitch)
    end
end

function M:play(kind,point,id)
    if cues[kind] then self:emit(kind,nil,cues[kind])
    elseif kind=="release" then self:emit("string",point,.84)
    elseif kind=="scan" then self:emit("ripple",nil,.474)
    elseif kind=="plate" or kind=="impact" then
        self:emit("clang",point,1.113)
        self:emit("scatter",point,.861,.91,.076)
    elseif kind=="weak" or kind=="stone" or kind=="hull" then self:emit("clang",point,.496,1.13)
    elseif kind=="unfurl" then
        self:emit("ratchet",point,1.26,.69)
        self:emit("plunge",point,.74,.78,.13)
        self:emit("spring",nil,.57,1.08,.28)
    elseif kind=="lock" or kind=="tank" then
        self:emit("rupture",point,1.68,kind=="lock" and .94 or 1.)
        self:emit("scatter",point,.965,1.,.13)
    elseif kind=="graze" then self:emit("reed",point,.33,1.17)
    elseif kind=="trim" then self:emit("spring",point,.17,.84)
    elseif kind=="tap" or kind=="retap" then self:emit("clang",point,.32,kind=="tap" and 1.24 or .92)
    elseif kind=="listen" then self:emit("ratchet",point,.14,1.13)
    elseif kind=="sweep" then self:emit("sounding",point,.17,1.43)
    elseif kind=="filter" then self:emit("stroke",point,.35,.76)
    elseif kind=="gauge" then self:emit("ratchet",point,.29,.61)
    elseif kind=="vent" or kind=="purge" then self:emit("scatter",point,.3,kind=="vent" and .67 or .82)
    elseif kind=="alarm" then
        local a=self.g.herd[id]
        if a and a.alert>0 then self:emit("signal",point,.721,a.alert==2 and .89 or 1.) end
    elseif kind=="windup" then
        if id==2 then self:emit("sounding",point,.62)
        elseif id==3 then
            self:emit("ratchet",point,1.18,.58)
            self:emit("sounding",point,.72,.61,.31)
        elseif id==4 then self:emit("ratchet",point,.93)
        else self:emit("call",point,1.18,1.28) end
    elseif kind=="strike" then
        if id==1 then self:emit("hoof",point,.83,.853)
        elseif id==2 then self:emit("stroke",point,.83,.656)
        elseif id==4 then self:emit("clang",point,.791,.745,.12) end
    elseif kind=="splash" then self:emit("plunge",point,.992)
    elseif kind=="damage" then self:emit("hoof",nil,.62,.57)
    elseif kind=="land" then
        local weight=id or 1.
        footstep(self,point,.24+.28*weight,1.08-.29*weight)
    elseif kind=="jump" or kind=="dismount" then footstep(self,point,.36,.97)
    elseif kind=="slide" then self:emit("reed",point,.679,.651)
    end
end
function M:check()
    local source=self.harmony:GetSource(1)
    local engineSound=self.motor[1]:GetSource()
    local flow=0
    for _,h in ipairs(self.cascades) do
        local s=h:GetSource()
        if s and s.typeName=="SoundSource3D" and h:IsStarted() then flow=flow+1 end
    end
    return string.format("VH/MIX elapsed=%.3f music=%s position=%.3f machine=%s shots=%d cutoff=%.1fHz floor=%.1fHz falls=%d pulls=%d/%d",
        self.clock,tostring(self.harmony:IsStarted()),source and source.timePosition or -1.,
        tostring(engineSound and engineSound.typeName),self.sounds,self.filter.frequency,self.low,flow,self.leftPull,self.rightPull)
end
function M:update(dt)
    local g=self.g
    local q=g.orbit.camera.node.worldPosition
    local p,w=g.player,g.weather
    local frozen=g.suspended or g.orbit.free
    local bow=g.signals
    local held=1.-.65*sat((bow.fullAge or 0.)/1.25)
    self.stringLoad:SetGain(not frozen and bow.down and (.045+.098*bow.charge)*held or 0.)
    self.stringLoad:SetPitch(.76+.72*bow.charge)
    local cave=sat((q.z-89)/61.)
    local sea=sat(1.-abs(q.z+53)/204.)*(1.-cave)
    local sub=p.submerged and not g.orbit.free and sat((p.depth-.3)/1.24) or sat(-q.y*.829)
    self.clock=self.clock+dt
    self.head=self.head-dt
    self.wet=ease(self.wet,sub,dt*4.81)
    self.filter.frequency=19000.*.043^self.wet
    self.low=min(self.low,self.filter.frequency)
    audio:SetBusSend(Sea,Hall,.093+.364*cave+.131*self.wet)
    self.trim.gain=ease(self.trim.gain,g.suspended and .54 or .852,dt*6.)
    self.surf:SetGain((.067+.331*sea)*(1.-.78*sub)*(1.-cave))
    self.rain:SetGain(w.storm*.487*(1.-cave)*(1.-sub*.8))
    for i,h in ipairs(self.cascades) do
        local dist=(q-w.pools[i]).length
        h:SetGain((.814-i*.124)*sat((97.-dist)/28.)*(1.-self.wet*.669))
    end
    self.depth:SetGain(.369*self.wet)
    local mother=g.watchers[3]
    local swell=mother.winding>0 and 1.-mother.winding/mother.stage or 0.
    self.tide:SetGain(not frozen and .16*swell or 0.)
    self.tide:SetPitch(.64+.69*swell)
    self.chamber:SetGain(.481*cave*(1.-g.journey.warp*.76))
    self.chamber:SetPitch(.623+g.journey.warp*.5)
    for i,a in ipairs(g.herd) do
        local h=self.motor[i]
        local d=(q-a.node.worldPosition).length
        h:SetGain(not a.defeated and d<63 and (.283+.058*a.alert+min(.28,.026*a.speed)) or .0)
        h:SetPitch((i==3 and .68 or i==2 and 1.308 or .95)+min(1.,.047*a.speed))
        h:SetPosition(a.bone.Hull.worldPosition)
    end
    self.thunder=max(0.,self.thunder-dt)
    if w.flash>.185 and self.thunder<=0. and cave<.89 then
        self:emit("thunder",nil,.667*(1.-cave*.7),1.,.639)
        self.thunder=1.92
    end
    local n=g.journey.step
    local run=sat(p.speed/13.-.19)
    local battle=n==12 and 1. or 0.
    local storm=w.storm
    local joy=g.journey.warp
    local music=self.mix
    music[1]=.39-.16*battle+.13*joy+.05*self.wet
    music[2]=(.246+.113*self.wet+.095*joy)*(1.-.72*battle)
    music[3]=.386*sat(.99*battle+.71*run+.54*storm-.53*sub-.4*joy)
    music[4]=.314*sat(.92*battle+.34*run+.324*storm+.96*joy-.46*sub)
    self.harmony:SetGains(music)
    if not frozen and p.active and not p.locked then
        local arm,hand=g.hero:pull()
        if p.submerged then
            if arm~=0 then
                local atSurface=hand.y>p.surface-.29
                local k=sat((p.speed-.96)*.211)
                self:emit(atSurface and "paddle" or "stroke",hand,.075+.119*k,.892+.114*k+.031*arm)
                if arm<0 then self.leftPull=self.leftPull+1 else self.rightPull=self.rightPull+1 end
            end
        elseif p.speed>.91 and not p.roll and not p.jumping and p.slide<=0 and p.landing<=0 and p.stop<=0 and not p.didJump then
            local landed=false
            if g.hero.state=="Ground" then
                -- Both boots pass under the hips a half-cycle apart. Trigger
                -- at heel strike, before the boot passes under the hip.
                local strike=.01+.15*sat((p.speed-1.7)/2.6)+.025*sat((p.speed-4.3)/3.3)
                local phase=(g.hero.fsm:GetNormalizedTime(0)-strike)%1.
                local previous=self.lastStep or phase
                -- Accelerating can briefly move the strike marker backwards
                -- past the same foot. Only consume forward crossings.
                if (phase-previous)%1.<.5 and g.hero.fsm:GetCurrentState(0)~="Land" then
                    landed=(phase<.5)~=(previous<.5)
                    self.lastStep=phase
                end
            else
                self.step=self.step+p.speed*dt/(p.riding and 2.65 or p.crouched and .718 or 1.053)
                landed=self.step>=1.
                self.step=self.step%1.
            end
            if landed then
                if p.riding then
                    self:emit("hoof",p:point(),.443)
                    if q.z< -125 then self:emit("reed",p:point(),.159,1.,.043) end
                else
                    footstep(self,p:point(),p.crouched and .084 or .194,1.)
                end
            end
        end
        if g.hero.state~="Ground" or p.speed<=.91 then self.lastStep=nil end
    end
    if (not self.ready and self.harmony:IsStarted() and self.clock>.67) or (g.driver and self.head<=.0) then
        self.ready=self.harmony:IsStarted()
        g.report(self:check())
        self.head=8.3
    end
end
function M:close()
    Voice.Shutdown()
end
return M
