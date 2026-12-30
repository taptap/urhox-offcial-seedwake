-- Copy the first native, silent MP4 loop entirely on the GPU. Keep the same
-- VideoScreen3D, its material, sampler and live texture until *every* frame
-- has appeared. On a dropped decode, future laps can fill individual holes.
-- The media time is not a reliable PTS for an asynchronously decoded frame.
-- Read the two 45-degree gold arcs in _proc/Transmission.py, not wall time.
---@class ArkDialRead
---@field ticket ComputeReadback
---@field picture Texture2D
---@field time number
---@field batched boolean

---@class ArkDial
---@field cs ComputeDispatch
---@field angles ComputeBuffer
---@field source Texture2D
---@field pages Texture2D[]
---@field spare Texture2D[]
---@field pending ArkDialRead[]
---@field scores number[]
---@field ready integer
---@field reads integer
---@field rejects integer
---@field last number
---@field phase number
---@field shown integer|nil
---@field complete boolean
---@field resting boolean|nil the decoder has stopped
---@field report any
---@field failure string
local C={}
C.__index=C

---@param texture Texture2D
local function reader(texture,report)
    if not texture then return end
    local c=ComputeDispatch:new()
    report(string.format("VH/REEL source=%dx%d format=%d rgba=%d srgb=%s filter=%d mips=%d",
        texture.width,texture.height,texture.format,Graphics:GetRGBAFormat(),tostring(texture.sRGB),
        texture.filterMode,texture.levels))
    if texture.sRGB or texture.format~=Graphics:GetRGBAFormat() or texture.width~=1280 or texture.height~=720 or texture.levels~=1 then return end
    if not c:SetShader("Shaders/BLGL/ChronographCS.shader") or
       not c:SetTexture("transmission",texture) then report("VH/REEL "..c:GetLastError()) return end
    local angles=c:CreateBuffer("chronograph",360)
    if not angles then report("VH/REEL "..c:GetLastError()) return end
    return {cs=c,angles=angles,source=texture}
end

function C.new(texture,report)
    local input=reader(texture,report)
    if not input then return end
    return setmetatable({cs=input.cs,angles=input.angles,source=texture,report=report,pages={},spare={},pending={},
        scores={},last=-1.,ready=0,reads=0,rejects=0,phase=0.,complete=false,failure=""},C)
end

-- Circular matched filter. Two sums of 44 samples inside the printed arcs.
---@param data VectorBuffer
---@param a number[]
local function identify(data,a)
    a[0]=0.
    for i=1,360 do a[i]=a[i-1]+data:ReadFloat() end
    for i=1,237 do a[360+i]=a[360]+a[i] end
    local best,second,index=0.,0.,-1
    for k=0,179 do
        local start=133+k*2
        local vote=a[start+44]-a[start]+a[start+104]-a[start+60]
        if vote>best then
            best,second,index=vote,best,k
        elseif vote>second then second=vote end
    end
    return index,best,best-second
end

function C:receive(t)
    while #self.pending>0 and self.pending[1].ticket:IsReady() do
        local item=table.remove(self.pending,1)
        if item.ticket:HasError() then self.failure=item.ticket:GetError() return end
        local index,score,margin=identify(item.ticket:GetData(),self.scores)
        self.reads=self.reads+1
        if self.reads%180==0 then
            self.report(string.format("VH/REEL sample=%d t=%.4f frame=%d vote=%.2f margin=%.2f cached=%d reject=%d",
                self.reads,item.time,index,score,margin,self.ready,self.rejects))
        end
        if score<60. or margin<.1 then
            self.rejects=self.rejects+1
            self.spare[#self.spare+1]=item.picture
        elseif self.pages[index+1] then
            self.spare[#self.spare+1]=item.picture
        else
            self.pages[index+1]=item.picture
            self.ready=self.ready+1
            if self.ready==180 then
                -- Batched clips start at different points in the film. A late
                -- readback after an early seek must follow the main player.
                self.phase=(item.batched and t or index/30.+t-item.time)%6.
                self.complete=true
                self.spare,self.pending={},{}
                self.report(string.format("VH/REEL full=180 native=1280x720 30fps samples=%d phase=%.3f",self.reads,self.phase))
                return
            end
        end
        if self.rejects>20 or self.reads>=1280 then self.failure="incomplete native loop" return end
    end
end

-- Close the loop with a few pages missing. Each one repeats its neighbour for a
-- thirtieth of a second.
---@param t number|nil where the film is now, when it may already be in view
function C:settle(t)
    if self.complete or self.ready==0 then return end
    self.phase=(t or self.phase)%6.
    local last=self.pages[180]
    for i=179,1,-1 do last=last or self.pages[i] end
    for i=1,180 do
        self.pages[i]=self.pages[i] or last
        last=self.pages[i]
    end
    self.report(string.format("VH/REEL closed=%d samples=%d",self.ready,self.reads))
    self.complete,self.spare,self.pending=true,{},{}
end

function C:capture(stream,t,batched)
    local cs=stream.cs
    local page=table.remove(self.spare)
    if page then
        if not cs:SetImage("page",page) then self.failure=cs:GetLastError() return end
    else
        page=cs:CreateImage2D("page",1280,720)
        if not page then self.failure=cs:GetLastError() return end
        page:SetFilterMode(self.source.filterMode)
        page:SetAddressMode(COORD_U,self.source:GetAddressMode(COORD_U))
        page:SetAddressMode(COORD_V,self.source:GetAddressMode(COORD_V))
    end
    if not cs:DispatchThreads(1280,720) then self.failure=cs:GetLastError() return end
    self.pending[#self.pending+1]={ticket=stream.angles:RequestReadback(),time=t,picture=page,batched=batched}
end

function C:record(t,helpers,take)
    self:receive(t)
    if self.complete or self.failure~="" or take==false then return end
    if #self.pending+1+(helpers and #helpers or 0)>6 or (not helpers and math.abs(t-self.last)<.009) then return end
    self.last=t
    self:capture(self,t,helpers~=nil)
    if not helpers then return end
    for _,part in ipairs(helpers) do
        if self.failure~="" then return end
        if part.player:IsReady() then
            if part.stream==nil then part.stream=reader(part.player:GetTexture(),self.report) or false end
            if part.stream then self:capture(part.stream,t,true) end
        end
    end
end

---@param screen any
---@param displayPhase number|nil Normal-speed clock during offscreen preparation.
function C:advance(screen,dt,displayPhase,helpers,take)
    if self.resting then
        self.phase=(self.phase+dt)%6.
    else
        if not self.complete then self:record(screen:GetCurrentTime(),helpers,take) end
        if not self.complete then return end
        -- The decoder uploads a picture for every page it plays. It is not needed again.
        screen:Pause()
        self.resting=true
        if displayPhase then self.phase=displayPhase end
    end
    local index=math.floor(self.phase*30.)+1
    if self.shown~=index then
        screen.material_:SetTexture(TU_DIFFUSE,self.pages[index])
        self.shown=index
    end
end
return C
