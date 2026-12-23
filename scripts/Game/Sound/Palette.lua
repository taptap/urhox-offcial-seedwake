-- All motifs, Foley and ambience are deterministic SoundSynth recipes. They are
-- also used by the film mixer, with one 48 kHz timebase (800 samples per frame).
local S=require "urhox-libs/Audio/SoundSynth"
local R=48000
local pi=math.pi
local M={rate=R,names={},ones={},loops={}}
local function buffer(t) return AudioBuffer(R,t) end
local function register(name,loop,variants,peak,recipe)
    local id="ark_"..name
    M.names[#M.names+1]=id
    if loop then M.loops[name]=id else M.ones[name]=id end
    S.Define(id,{sampleRate=R,peak=peak,loop=loop,variants=variants,build=function(ctx)
        return recipe(ctx.toolbox,ctx.rng,ctx.variant)
    end})
end
local function event(name,variants,recipe) register(name,false,variants,.917,recipe) end
local function bed(name,recipe) register(name,true,1,.821,recipe) end

-- The same glass reed calls on D, then answers a fifth and an octave above.
event("approach",1,function(T,r)
    local a=buffer(.48)
    a:Mix(T.Modes(R,.41,{{587,.112,.65},{1175,.052,.21},{1763,.023,.12}},r),.004)
    return a:Fade(.006,.12)
end)
event("engage",1,function(T,r)
    local a=buffer(.22)
    a:Mix(T.Thump(R,.19,236,81,.019,.051),0,.72)
    a:Mix(T.Modes(R,.16,{{440,.042,.36},{1321,.021,.27},{2960,.014,.19}},r),.006)
    return a:Fade(.002,.04)
end)
event("resolve",1,function(T,r)
    local a=buffer(.99)
    a:Mix(T.Thump(R,.32,196,73,.036,.083),0,.41)
    a:Mix(T.Bell(R,T.Hz(81),.63),.012,.46)
    a:Mix(T.Bell(R,T.Hz(86),.78),.118,.55)
    a:Mix(T.Grains(R,r,.42,87,{highpass=4600,gainDecay=.21}),.127,.045)
    return a:Fade(.003,.16)
end)

-- A source cue and four different closings. The latter are played by
-- the collection effect on actual contact, never on a delayed UI timer.
event("drawn",1,function(T,r)
    local a=buffer(.67)
    a:Mix(T.Burst(R,r,.58,.16,{bandpass=1940,attack=.18}),.01,.34)
    a:Mix(T.Grains(R,r,.4,95,{highpass=2770,lowpass=6900,gainDecay=.076}),.005,.047)
    a:Mix(T.Chirp(R,.51,336.,895.),.046,.074)
    a:Mix(T.Modes(R,.32,{{660,.069,.26},{984,.053,.14}},r),.003,.41)
    return a:Fade(.006,.128)
end)
event("petals",1,function(T,r)
    local a=buffer(1.025)
    a:Mix(T.Burst(R,r,.26,.049,{highpass=2640}),.002,.096)
    a:Mix(T.Grains(R,r,.46,155,{lowpass=7200,highpass=1900,gainDecay=.13}),.019,.13)
    a:Mix(T.Modes(R,.71,{{587.33,.18,.56},{1174.7,.12,.2},{1760.,.08,.09}},r),.004,.66)
    a:Mix(T.Bell(R,880.,.798),.102,.31)
    return a:Fade(.002,.146)
end)
event("locket",1,function(T,r)
    local a=buffer(1.23)
    a:Mix(T.Thump(R,.133,325.,101.,.016,.032),.0,.36)
    a:Mix(T.Burst(R,r,.087,.012,{bandpass=2451}),.003,.39)
    a:Mix(T.Modes(R,.57,{{392.,.086,.79},{1073.,.049,.33},{2091.,.037,.15}},r),.008,.32)
    a:Mix(T.Bell(R,659.25,.88),.031,.52)
    a:Mix(T.Bell(R,987.77,1.08),.112,.28)
    return a:Fade(.002,.19)
end)
event("pearl",1,function(T,r)
    local a=buffer(.96)
    a:Mix(T.Chirp(R,.109,301.,503.),.0,.39)
    a:Mix(T.Chirp(R,.092,483.,718.),.064,.26)
    a:Mix(T.Modes(R,.69,{{587.,.172,.6},{1174.,.083,.24},{1761.,.066,.08}},r),.038,.73)
    a:Mix(T.Bell(R,880.,.71),.127,.31)
    return a:Fade(.003,.137)
end)
event("wick",1,function(T,r)
    local a=buffer(1.15)
    a:Mix(T.Modes(R,.38,{{225.,.071,.44},{446.,.04,.21}},r),.002,.51)
    a:Mix(T.Bell(R,739.99,.88),.001,.48)
    a:Mix(T.Bell(R,1108.73,1.),.097,.34)
    return a:Fade(.002,.18)
end)

event("ripple",1,function(T,r)
    local a=buffer(2.745)
    a:Mix(T.Thump(R,.58,396,64,.034,.134),0,.6)
    a:Mix(T.Burst(R,r,.35,.082,{bandpass=7210}),0,.213)
    a:Mix(T.Chirp(R,.538,430,1528),.012,.28)
    a:Mix(T.Chirp(R,1.14,214,640),.025,.161)
    for i,n in ipairs({74,81,86,88,93}) do
        local f=T.Hz(n)
        a:Mix(T.Bell(R,f,1.67),.183+i*.059,.283/i^.62)
        a:Mix(T.Chirp(R,.46,f*2.,f*1.993),.271+i*.284,.117/i)
    end
    a:Mix(T.Grains(R,r,1.789,660,{highpass=2100,gainDecay=.56,minLength=.004}),.143,.183)
    return a
end)
-- The string load is continuous, so cancelling a draw cuts it at the
-- current pitch. Only reaching anchor strikes the little brass setting.
bed("taut",function(T,r)
    local a=T.NoiseLoop(R,1.25,r,function(n) T.Filter(n,{bandpass=604.,q=2.2}) end)
    a:Normalize(.19)
    a:AddOscillator(WAVE_SINE,220.,0,.137)
    a:AddOscillator(WAVE_SINE,329.6,0,.078)
    a:AddOscillator(WAVE_SINE,660.,0,.049)
    return a
end)
event("nock",1,function(T,r)
    local a=buffer(.31)
    a:Mix(T.Modes(R,.29,{{406.,.037,.79},{773.,.042,.34},{1910.,.018,.14}},r),0.,.76)
    a:Mix(T.Burst(R,r,.116,.022,{bandpass=2286}),.024,.62)
    a:Mix(T.Grains(R,r,.209,74,{bandpass=1460,gainDecay=.061}),.012,.19)
    return a:Fade(.001,.065)
end)
event("anchor",1,function(T,r)
    local a=buffer(.44)
    a:Mix(T.Bell(R,880.,.38),.009,.4)
    a:Mix(T.Bell(R,1318.5,.28),.049,.194)
    a:Mix(T.Burst(R,r,.077,.013,{bandpass=2190}),.002,.48)
    return a:Fade(.001,.083)
end)
event("bowshot",1,function(T,r)
    local a=buffer(.58)
    a:Mix(T.Thump(R,.224,263.,71.,.012,.061),.001,.71)
    a:Mix(T.Modes(R,.416,{{160,.063,.67},{312,.061,.38},{948,.038,.21}},r),.002,.54)
    a:Mix(T.Burst(R,r,.327,.076,{bandpass=2700,attack=.013}),.016,.44)
    a:Mix(T.Chirp(R,.19,1920.,710.),.015,.081)
    return a:Fade(.001,.092)
end)
event("strikebell",1,function(T,r)
    local a=buffer(.94)
    a:Mix(T.Thump(R,.242,302.,84.,.011,.039),0.,.83)
    a:Mix(T.Burst(R,r,.117,.023,{highpass=1780}),0.,.53)
    a:Mix(T.Modes(R,.78,{{294.,.122,.47},{586.,.169,.29},{1488.,.084,.23}},r),.004,.97)
    a:Mix(T.Bell(R,1174.66,.74),.062,.21)
    a:Mix(T.Grains(R,r,.42,105,{highpass=3250,lowpass=7200,gainDecay=.068}),.046,.124)
    return a:Fade(.001,.19)
end)

event("string",3,function(T,r,i)
    local a=buffer(.85)
    a:Mix(T.Modes(R,.661,{{126+4*i,.083,.51},{264,.076,.314},{489.17,.059,.26},{1231,.043,.142}},r),.002)
    a:Mix(T.Burst(R,r,.174,.021,{highpass=1400}),0,.88)
    a:Mix(T.Burst(R,r,.414,.094,{bandpass=1850+i*108,attack=.033}),.051,.477)
    a:Mix(T.Grains(R,r,.163,133,{lowpass=6040,highpass=1100,fall=1.92,gainDecay=.071}),.001,.655)
    a:Mix(T.Thump(R,.267,281,93,.013,.047),.004,.32)
    return a
end)
event("wood",3,function(T,r,i)
    local a=buffer(.42)
    a:Mix(T.Burst(R,r,.241,.053,{lowpass=670,attack=.006}),0,.91)
    a:Mix(T.Grains(R,r,.298,83+i*9,{lowpass=5400,highpass=1160,fall=1.51,gainDecay=.084}),.013,.421)
    a:Mix(T.Thump(R,.26,118,48+4*i,.016,.064),.029,.23)
    return a
end)
event("hoof",3,function(T,r,i)
    local a=buffer(.61)
    a:Mix(T.Thump(R,.42,240,74,.023,.054),.014,.87)
    a:Mix(T.Burst(R,r,.23,.027,{lowpass=3470}),0,.9)
    a:Mix(T.Modes(R,.46,{{250+i*4,.048,.31},{681,.039,.211},{2337,.082,.12},{5060,.054,.063}},r),.003)
    a:Mix(T.Thump(R,.35,194,64,.019,.074),.081,.39)
    return a
end)
event("scatter",3,function(T,r,i)
    local a=buffer(1.6)
    a:Mix(T.Grains(R,r,1.51,511,{minLength=.0021,maxLength=.0124,fall=1.43,highpass=1750,gainDecay=.359}),0,.28)
    for n=1,6 do
        local f=r:Range(1080,2400)
        a:Mix(T.Modes(R,.842,{{f,.082,.41},{f*1.415,.12,.28},{f*2.217,.19,.11}},r),.017*n*n,.89/n)
    end
    return a
end)
event("clang",3,function(T,r,i)
    local a=buffer(1.58)
    a:Mix(T.Burst(R,r,.471,.048,{lowpass=4850}),0,.98)
    a:Mix(T.Thump(R,.45,323,61,.032,.118),0,.91)
    local f=96+5*i
    a:Mix(T.Modes(R,1.451,{{f,.16,.53},{f*2.74,.225,.45},{f*5.52,.315,.237},
        {f*11.71,.19,.21},{f*24.21,.041,.11},{f*37.42,.174,.162}},r),.006)
    a:Mix(T.Ratchet(R,r,.142,771,264,70),.17,.263)
    return a:SoftClip(1.48)
end)
local function collapse(T,r,i,lightning)
    local t=lightning and 5.1 or 3.4
    local a=buffer(t)
    local thud=lightning and 1.23 or .624
    a:Mix(T.Burst(R,r,t,thud,{lowpass=117,highpass=32,attack=.027}),.013,1.32)
    a:Mix(T.Burst(R,r,t,.316,{lowpass=1209}),0,.62)
    a:Mix(T.Burst(R,r,t,.069,{highpass=1622}),0,.61)
    a:Mix(T.Thump(R,1.35,167,33+i*2,.082,.28),.003,.92)
    for k=1,7 do
        local f=r:Range(116,294)
        a:Mix(T.Burst(R,r,t*.475,.371,{lowpass=f,attack=.031}),.041*k*k*(lightning and 1.35 or .54),.541)
    end
    if not lightning then
        a:Mix(T.Modes(R,1.661,{{103,.34,.4},{390,.21,.34},{712,.23,.17},{1107,.17,.12}},r),.038)
        a:Mix(T.Grains(R,r,2.257,650,{from=.22,lowpass=5300,gainDecay=.65}),.082,.258)
    end
    return a:SoftClip(1.35)
end
event("rupture",2,function(t,r,i) return collapse(t,r,i,false) end)
event("thunder",2,function(t,r,i) return collapse(t,r,i,true) end)
event("call",3,function(T,r,i)
    local t=1.861
    local a=buffer(t)
    for _,f in ipairs({81,120,161,412}) do
        local hz=f*(1.16-i*.095)
        local sweep=T.ExpSweep(R,t,hz*1.86,hz*.72,.732)
        local grit=buffer(t):Time():Multiply(2*pi*24):Sin():Multiply(.072):Add(1)
        local b=buffer(t):AddOscillator(WAVE_SAW,sweep:Multiply(grit),.1,1.)
        b:Biquad(BIQUAD_LOWPASS,T.ExpSweep(R,t,1540,143),1.12):Decay(.62,.135)
        a:Mix(b,.01,.446)
    end
    a:Mix(T.Burst(R,r,t,.54,{bandpass=592,attack=.19}),.067,.208)
    a:Mix(T.Ratchet(R,r,.781,391,123,29),.065,.22)
    return a:SoftClip(1.46)
end)
event("signal",1,function(T,r)
    local a=buffer(1.01)
    for j=0,1 do
        a:Mix(T.Chirp(R,.145,468,844),.166*j,.52)
        a:Mix(T.Burst(R,r,.121,.028,{bandpass=4136}),.166*j,.28)
    end
    a:Mix(T.Modes(R,.74,{{1221,.164,.33},{2211,.061,.2}},r),.15)
    return a
end)
-- The underwater bus rolls off above 817 Hz. Keep both bubble notes and
-- the survey lamp's answering echo below that, far apart in register.
event("puff",3,function(T,r,i)
    local a=buffer(.59)
    local f=344.+19*i
    a:Mix(T.Burst(R,r,.46,.131,{bandpass=417,attack=.038}),0,.18)
    a:Mix(T.Chirp(R,.117,f*.69,f),.009,.46)
    a:Mix(T.Chirp(R,.186,f,f*1.39),.16,.61)
    a:Mix(T.Modes(R,.29,{{f*1.52,.058,.24},{f*2.12,.037,.08}},r),.281)
    return a
end)
event("sounding",1,function(T,r)
    local a=buffer(1.36)
    local ping=T.Modes(R,.962,{{659,.248,.37},{664,.156,.18},{331,.171,.21}},r)
    a:Mix(ping,0,1.):Mix(ping,.314,.39)
    a:Mix(T.Chirp(R,.674,291,114),.035,.354)
    return a
end)
event("ratchet",2,function(T,r,i)
    local a=buffer(.775)
    a:Mix(T.Ratchet(R,r,.49,189,905,38+i*3),0,.41)
    for j=0,1 do
        local at=.41+.131*j
        a:Mix(T.Modes(R,.218,{{137,.049,.53},{631,.041,.35},{1427,.031,.21}},r),at)
        a:Mix(T.Thump(R,.198,234,72,.026,.049),at,.65)
    end
    return a
end)
event("spring",1,function(T,r)
    local a=buffer(3.18)
    for i,n in ipairs({62,69,74,76,81}) do
        a:Mix(T.Bell(R,T.Hz(n),2.09),.102*(i-1),.59/i^.62)
    end
    a:Mix(T.Grains(R,r,1.58,831,{highpass=4000,gainDecay=.682}),.054,.066)
    return a
end)
event("plunge",2,function(T,r,i)
    local a=buffer(2.56)
    a:Mix(T.Splash(R,r,1.68,5.6),.017,.76)
    a:Mix(T.Thump(R,1.1,172,45,.07,.29),0,.612)
    a:Mix(T.Burst(R,r,2.54,.83,{lowpass=267,attack=.082}),.013,.563)
    a:Mix(T.Grains(R,r,2.03,1720,{highpass=761,gainDecay=.743}),.054,.123)
    return a
end)
event("paddle",3,function(T,r,i)
    local a=T.Splash(R,r,.783,1.86)
    a:Mix(T.Burst(R,r,.671,.14,{lowpass=398,attack=.03}),0,.644)
    return a
end)
-- The catch underwater sounds through the sleeve. A submerged hand pushes
-- a volume of water. Reserve the brighter splash for breaking the surface.
event("stroke",5,function(T,r,i)
    local a=buffer(.77)
    local pressure=T.Burst(R,r,.643,.094+.0072*i,
        {highpass=70,lowpass=328+16*i,attack=.044+.004*i})
    local slip=T.Noise(R,.571,r)
    slip:Biquad(BIQUAD_BANDPASS,T.ExpSweep(R,.571,864.+41*i,173.+13*i),.824)
    slip:Decay(.116,.062):Normalize(1.)
    local trail=T.Grains(R,r,.424,92+i*9,{minLength=.002,maxLength=.013,
        highpass=269,lowpass=1601,gainDecay=.511})
    a:Mix(pressure,0,.62)
    a:Mix(slip,.024,.452)
    a:Mix(trail:Normalize(1.),.114,.096)
    if i==2 or i==5 then
        a:Mix(T.Chirp(R,.047,571.+i*47,812.+i*51),.225,.026)
    end
    return a:Fade(.012,.128)
end)
event("reed",3,function(T,r,i)
    local a=buffer(.94)
    a:Mix(T.Grains(R,r,.84,397,{minLength=.003,maxLength=.023,lowpass=5200,highpass=610,gainDecay=.171}),0,.233)
    a:Mix(T.Burst(R,r,.52,.109,{bandpass=1165+141*i,attack=.047}),.009,.378)
    return a
end)
event("gull",2,function(T,r,i)
    local a=buffer(1.96)
    local f=638.+i*49
    for n=0,1 do
        a:Mix(T.Chirp(R,.203,f*.79,f*1.43),.657*n,.32)
        a:Mix(T.Chirp(R,.481,f*1.43,f*.58),.657*n+.133,.358)
        a:Mix(T.Chirp(R,.395,f*2.71,f*1.422),.657*n+.158,.144)
    end
    return a
end)

bed("breakers",function(T,r)
    local a=T.NoiseLoop(R,9.25,r,function(noise) noise:OnePole(328):Biquad(BIQUAD_HIGHPASS,56.,.707) end)
    for i=0,2 do
        local foam=T.Burst(R,r,5.46,.946,{lowpass=2180,highpass=103.,attack=.72})
        a:Mix(foam,2.957*i,.592,true)
    end
    return a
end)
-- The broken greenhouse pumps have a low continuous roar and intermittent
-- jet noise. Exact-period beds and wrapped bursts avoid a click at the seam.
bed("cascade",function(T,r)
    local a=T.NoiseLoop(R,6.25,r,function(n)
        T.Filter(n,{lowpass=654.,highpass=73.,bandpass=284.,q=.65})
    end)
    a:Normalize(.746)
    local veil=T.NoiseLoop(R,6.25,r,function(n)
        T.Filter(n,{bandpass=3310.,highpass=1141.,lowpass=6172.,q=.687})
    end)
    a:Mix(veil,0.,.186)
    for i=1,17 do
        local t=T.Burst(R,r,r:Range(.582,1.842),.361,
            {lowpass=r:Range(925.,3240.),highpass=337.,attack=.173})
        a:Mix(t,(i-1)*.368,r:Range(.082,.237),true)
    end
    a:Mix(T.Grains(R,r,6.73,419,{minLength=.009,maxLength=.032,highpass=2383.}):LoopCrossfade(6.25,true),0,.118)
    return a
end)
bed("rain",function(T,r)
    local a=T.NoiseLoop(R,5.5,r,function(n) T.Filter(n,{highpass=230,lowpass=5182}) end)
    a:Mix(T.Grains(R,r,5.98,3407,{minLength=.002,maxLength=.017,highpass=3010}):LoopCrossfade(5.5,true),0,.316)
    return a
end)
bed("depth",function(T,r)
    local a=T.NoiseLoop(R,8.5,r,function(n) T.Filter(n,{lowpass=372,highpass=42,bandpass=156,q=1.46}) end)
    a:Normalize(.45)
    -- Two irregular exhalations, each decaying into fine bubbles.
    for _,at in ipairs({.913,5.576}) do
        local air=T.Burst(R,r,1.291,.426,{highpass=211,lowpass=1986,attack=.167})
        a:Mix(air,at,.216,true)
        for i=1,12 do
            local f=r:Range(380.,1183.)*(1.+i*.034)
            local offset=i*.046+r:Range(.0,.32)
            a:Mix(T.Chirp(R,r:Range(.017,.077),f,f*r:Range(1.13,1.54)),
                at+offset,.043/(1.+i*.121),true)
        end
    end
    return a
end)
bed("turbine",function(T,r)
    local a=T.NoiseLoop(R,4.5,r,function(n) T.Filter(n,{lowpass=719,bandpass=183,q=1.7}) end)
    for i,f in ipairs({48,72,96,192,383.78,578,1922}) do
        a:AddOscillator(WAVE_SINE,T.LoopFrequency(f,4.5),.091*i,.177/i)
    end
    return a
end)
bed("tension",function(T,r)
    local a=T.NoiseLoop(R,1.5,r,function(n) T.Filter(n,{bandpass=512.,q=2.4}) end)
    a:AddOscillator(WAVE_TRIANGLE,224,0,.12)
    a:AddOscillator(WAVE_SINE,672,0,.063)
    return a
end)
M.register=register
return M
