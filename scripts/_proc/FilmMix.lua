-- Render the game's SoundSynth orchestra and Foley to a portable, deterministic PCM bank.
-- Time stretch, camera perspective and the final stereo bus are in tools/score.py.
local Palette=require "Game.Sound.Canopy"
local Synth=require "urhox-libs/Audio/SoundSynth"
local opts=require "_proc.Flags"
local R=Palette.rate
local min,max,round=math.min,math.max,math.floor

-- Additional conducted accents. The entire source, including the last bell, is synthesized here.
Palette.register("swell",false,2,.85,function(T,rng,i)
    local t=i==1 and 2.5 or 1.25
    local a=T.Noise(R,t,rng):Biquad(BIQUAD_BANDPASS,432+i*371,.86)
    local b=T.Noise(R,t,rng):Biquad(BIQUAD_LOWPASS,221,.63)
    a:Mix(b,0,1.63)
    local h=AudioBuffer(R,t):Position():Pow(2.44)
    local voice=AudioBuffer(R,t):AddOscillator(WAVE_SINE,T.ExpSweep(R,t,73.4,292.,.86),.04,.026)
    voice:AddOscillator(WAVE_TRIANGLE,T.ExpSweep(R,t,109.9,438.4,.63),.25,.025)
    a:Mix(voice,0,1.):Multiply(h)
    a:Fade(.014,.032)
    return a
end)
Palette.register("keel",false,2,.86,function(T,rng,i)
    local b=T.Noise(R,1.9,rng):Biquad(BIQUAD_BANDPASS,188,.87)
    local wind=T.Noise(R,1.9,rng):Biquad(BIQUAD_HIGHPASS,3500,.81)
    b:Mix(wind,0,.014):Fade(.11,.83)
    local a=T.Thump(R,2.71,121.,i==1 and 36.708 or 48.99,.117,.711,.015)
    a:Mix(b,0.,.82)
    a:Mix(T.BrassSwell(R,i==1 and 73.416 or 97.998,2.4),.04,.524)
    return a:SoftClip(1.72)
end)
Palette.register("aperture",false,5,.89,function(T,rng,i)
    local note=T.Hz(({50,57,62,69,74})[i])
    local click=AudioBuffer(R,1.64)
    click:Mix(T.Modes(R,1.578,{{note,.562,.33},{note*2.002,.442,.21},{note*3.92,.361,.09},
        {note*5.04,.107,.054}},rng),.02,.64)
    click:Mix(T.Burst(R,rng,.195,.028,{bandpass=2398+i*71}),0,.56)
    click:Mix(T.Thump(R,.243,128,56,.008,.079),.004,.31)
    return click:Fade(.001,.041)
end)
-- Echo the five plants in the seed theme. A short glass attack gives way to
-- the softer fundamental, leaving the full D-minor chord for the coda.
local petals={74,77,81,84,86}
Palette.register("pollen",false,5,.79,function(T,rng,i)
    local f=T.Hz(assert(petals[i]))
    local a=AudioBuffer(R,1.947)
    a:Mix(T.Bell(R,f,1.76),0.,.72)
    a:Mix(T.Modes(R,.548,{{f*2.001,.23,.21},{f*3.953,.104,.07}},rng),.018,.39)
    return a:Fade(.003,.118)
end)
Palette.register("solstice",false,1,.88,function(T,rng)
    local pad=AudioBuffer(R,7.483)
    for j,pitch in ipairs({38,45,50,53,60,62,69,74}) do
        local tone=T.Hz(pitch)
        local b=T.PadVoice(R,tone,3.81,.319,2.911,.00371,rng)
        b:Biquad(BIQUAD_LOWPASS,tone*2.73,.822)
        pad:Mix(b,(j-1)*.046,1./j^.32)
        if j>4 then pad:Mix(T.Bell(R,tone,3.812),.05+(j-4)*.291,.124) end
    end
    return pad:SoftClip(1.13):Fade(.044,1.17)
end)
---@param sound Sound
local function export(path,sound)
    assert(sound.sixteenBit and not sound.compressed and sound.intFrequency==R)
    local left=AudioBuffer:FromSound(sound,0)
    local right=sound.stereo and AudioBuffer:FromSound(sound,1) or nil
    local channels=sound.stereo and 2 or 1
    local size=left.frames*channels*2
    assert(left.frames>0 and sound.dataSize==size and left:GetPeak()>.001)
    local f=File(path,FILE_WRITE)
    assert(f.open,path)
    f:WriteFileID("RIFF")
    f:WriteUInt(size+36)
    f:WriteFileID("WAVE")
    f:WriteFileID("fmt ")
    f:WriteUInt(16)
    f:WriteUShort(1)
    f:WriteUShort(channels)
    f:WriteUInt(R)
    f:WriteUInt(R*2*channels)
    f:WriteUShort(2*channels)
    f:WriteUShort(16)
    f:WriteFileID("data")
    f:WriteUInt(size)
    local function pcm(v) return min(32767,max(-32768,round(v*32768+.5))) end
    for sample=0,left.frames-1 do
        f:WriteShort(pcm(left:GetSample(sample)))
        if right then f:WriteShort(pcm(right:GetSample(sample))) end
    end
    assert(f.position==size+44)
    f:Close()
    left:Release()
    if right then right:Release() end
end

local function main()
    assert(opts.stems)
    local n=0
    for _,id in ipairs(Palette.names) do
        for variant=1,Synth.GetVariants(id) do
            local sound=assert(Synth.Get(id,variant),id)
            export(string.format("%s/%s%d.wav",opts.stems,id:sub(5),variant),sound)
            n=n+1
        end
    end
    local receipt=string.format("VH/STEMS count=%d recipes=%d rate=%d oneFrame=800",n,#Palette.names,R)
    if opts.log then
        local f=File(opts.log,FILE_WRITE)
        assert(f.open,opts.log)
        f:WriteLine(receipt)
        f:Close()
    end
    print(receipt)
end

function Start()
    local ok,msg=xpcall(main,function(e) return debug and debug.traceback(e) or e end)
    if not ok then log:Write(LOG_ERROR,"VH/STEMS "..tostring(msg)) end
    engine:Exit()
end
