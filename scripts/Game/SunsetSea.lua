-- Pirate-Ship-Sunset (user HTML) R2, two periodic wave groups + whitecap history.
-- Unlike the travelling Web camera, this scene already lives in world metres.
local Sea={}
Sea.__index=Sea
local V4=Vector4
local tau=2*math.pi

-- Preserve the JS stream, including its unsigned 32-bit multiply and shifts.
local function randomStream(seed)
    return function()
        seed=(seed+1831565813)&0xffffffff
        local e=((seed~(seed>>15))*(seed|1))&0xffffffff
        e=(e~(e+(e~(e>>7))*(e|61)))&0xffffffff
        return (e~(e>>14))/4294967296
    end
end

local function spectrum(data,period,count,short,long,scale,seed,spread)
    local rand=randomStream(seed)
    local wind=math.atan(-.51,.86)
    local used,n={},0
    while n<count do
        local length=short*(long/short)^((n+rand())/count)
        local angle=wind+(rand()+rand()+rand()-1.5)*spread+(rand()<.12 and 1.6 or 0.)
        local x=math.floor(math.cos(angle)*period/length+.5)
        local z=math.floor(math.sin(angle)*period/length+.5)
        local id=x..","..z
        if (x~=0 or z~=0) and not used[id] then
            used[id]=true
            local k=math.sqrt(x*x+z*z)*tau/period
            local weight=.35+.65*math.max(0.,math.cos(math.atan(z,x)-wind))^2
            local a=scale*weight*(.75+.5*rand())/k
            data:WriteVector4(V4(x,z,a,rand()*6.2832))
            data:WriteVector4(V4(x*tau/period,z*tau/period,k,math.sqrt(9.81*k+.000074*k^3)))
            n=n+1
        end
    end
end

local function kernel(name)
    local cs=ComputeDispatch:new()
    assert(cs:SetShader("Shaders/BLGL/"..name..".shader"),cs:GetLastError())
    return cs
end
local function image(w,h)
    local tex=Texture2D:new()
    tex:SetNumLevels(0)
    tex:SetComputeWrite(true)
    tex:SetSRGB(false)
    assert(tex:SetSize(w,h or w,Graphics:GetRGBAFloat16Format()),"sea image")
    return tex
end
-- Box-filter a mip chain. Columns limits it to the first tiles of sea_lift.
local function reduce(cs,tex,columns)
    for level=1,tex:GetLevels()-1 do
        local w,h=tex:GetLevelWidth(level),tex:GetLevelHeight(level)
        if columns then
            w=columns>>level
            if w<2 then break end -- one texel per tile is the last level
        end
        assert(cs:SetImage("coarse_input",tex,level-1),cs:GetLastError())
        assert(cs:SetImage("coarse_output",tex,level),cs:GetLastError())
        assert(cs:DispatchThreads(w,h),cs:GetLastError())
    end
end
local function bind(mat,name,tex)
    assert(mat:SetSurfaceTexture(name,tex),"sea sampler "..name)
end
local function allocate(self)
    local data=VectorBuffer()
    spectrum(data,59.,56,2.1,21.,.037,11,.85)
    spectrum(data,8.7,48,.16,2.,.04,23,1.15)
    self.down=kernel("SeaMipCS")
    self.waves=kernel("SunsetCS")
    self.buffer=assert(self.waves:CreateBuffer("spectrum",208,data),self.waves:GetLastError())
    self.lace=kernel("LaceCS")
    self.tile=image(1024)
    assert(self.lace:SetImage("weave",self.tile),self.lace:GetLastError())
    assert(self.lace:DispatchThreads(1024,1024),self.lace:GetLastError())
    reduce(self.down,self.tile)
    self.caps={image(512),image(512)}
    self.index=1
    -- Two wave bands, then the wake patch that PacketSea.lua writes.
    self.lift,self.ripples=image(1536,512),image(512)
    bind(self.mat,"sea_tile",self.tile)
    bind(self.mat,"sea_lift",self.lift)
    bind(self.mat,"sea_ripples",self.ripples)
end

local function integrate(self,now)
    if not self.waves then allocate(self) end
    if self.last==now then return end
    self.skip=self.pace==2 and self.last and not self.skip
    if self.skip then return end
    local dt=self.last and now-self.last or 0.
    local history=dt>0. and dt<=.3
    local cs=self.waves
    local out=self.caps[self.index]
    assert(cs:SetTexture("previous",self.caps[3-self.index]),cs:GetLastError())
    assert(cs:SetImage("displacement",self.lift),cs:GetLastError())
    for band=0,1 do
        local s=band==0 and out or self.ripples
        local tick=V4(now,history and dt or 0.,history and 1. or 0.,band)
        assert(cs:SetShaderParameter("tick",tick),cs:GetLastError())
        assert(cs:SetImage("slopes",s),cs:GetLastError())
        assert(cs:DispatchThreads(512,512),cs:GetLastError())
        reduce(self.down,s)
    end
    reduce(self.down,self.lift,1024)
    bind(self.mat,"sea_slopes",out)
    if not self.last then
        self.mat:SetShaderParameter("sea_active",Variant(1.0))
        print("VH/SUNSET 6 + 56 + 48, 512px, mips="..out:GetLevels())
    end
    self.index,self.last=3-self.index,now
end

function Sea.new(mat)
    mat:SetShaderParameter("sea_active",Variant(0.0))
    -- The analytic surface needs the engine's detail map back if the spectral one fails.
    -- pace 2 leaves out every second frame, see Quality.lua.
    return setmetatable({mat=mat,detail=mat:GetSurfaceTexture("sea_tile"),pace=1},Sea)
end

function Sea:update(now)
    if self.failed then return end
    local ok,err=pcall(integrate,self,now)
    if not ok then
        self.mat:SetShaderParameter("sea_active",Variant(0.0))
        bind(self.mat,"sea_tile",self.detail)
        self.failed=true
        print("VH/SUNSET FFT fallback "..tostring(err))
    end
end
return Sea
