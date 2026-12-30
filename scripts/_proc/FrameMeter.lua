-- Opt-in instrumentation for live play. Never used to drive game time or a PV.
local M={}
local samples,limit,interval,upto=0,0,0,99
local last,first=0,0
local lastGpu=""
local valid=0
local say=print
---@type File
local frames
---@type File|nil
local views
local closed=false

function M.open(opt,report)
    say=report
    limit=math.floor(tonumber(opt.stopafter) or 0)
    upto=tonumber(opt.upto) or 99
    interval=math.floor(tonumber(opt.views) or (opt.views and 31 or 0))
    local enabled=opt.timestamps~="0"
    graphics:SetProfilerEnabled(enabled)
    local path=opt.log:gsub("%.txt$","")
    frames=File(path..".frames",FILE_WRITE)
    frames:WriteLine("i,frame,step,clock_ms,wall_ms,dt_ms,main_ms,draw,primitives,atlas_b,bands,copies,source_dc,dynamic_dc,scheduled,reuse,required,queries,begin_tick,gpu_ms,submit_ms,upload_ms,wait_ms,acquire_ms,present_ms,queue_ms")
    if interval>0 then views=File(path..".views",FILE_WRITE) end
    report(string.format("VH/METER %dx%d scaleLimit=%d vsync=%s flush=%s cap=%d inactive=%d dtSmoothing=%d profile=%s viewInterval=%d",
        math.floor(graphics.width),math.floor(graphics.height),renderer:GetMaxRenderShortSide(),
        tostring(graphics.vSync),tostring(graphics.flushGPU),engine.maxFps,engine.maxInactiveFps,
        engine.timeStepSmoothing,tostring(enabled),interval))
    last=Time:GetSystemTime()
    first=last
    return M
end

-- The native GPU counter is asynchronous. Duplicate samples must not count twice.
-- Keep 64-bit tick strings intact until subtraction and preserve the original identity.
local function readGPU()
    local raw=graphics:GetGpuTimingStatsString()
    local a,b,f=raw:match("\navailable=1\nsample=(%d+):(%d+):(%d+)")
    if not a or a==lastGpu then return ",,,,,,," end
    lastGpu=a
    local start,stop,hz=tonumber(a) or 0,tonumber(b) or 0,tonumber(f) or 0
    if stop<=start or hz<=0 then return ",,,,,,," end
    valid=valid+1
    if views and samples%interval==0 then
        views:WriteLine(string.format("@ %d\n%s",samples,raw))
    end
    local freq,submit,upload,wait,acquire,present,queue=raw:match(
        "cpu_frequency=(%d+)\ncpu_submit=(%d+)\ncpu_upload=(%d+)\ncpu_wait_gpu=(%d+)\ncpu_acquire=(%d+)\ncpu_present=(%d+)\ncpu_queue_submit=(%d+)")
    local ms=1000./(tonumber(freq) or 1)
    return string.format("%s,%.6f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f",a,(stop-start)*1000./hz,
        (tonumber(submit) or 0)*ms,(tonumber(upload) or 0)*ms,(tonumber(wait) or 0)*ms,
        (tonumber(acquire) or 0)*ms,(tonumber(present) or 0)*ms,(tonumber(queue) or 0)*ms)
end

---@param g ArkSession|nil
function M:sample(dt,g)
    local now=Time:GetSystemTime()
    samples=samples+1
    local c=renderer:GetTemporalShadowStaticCacheStatistics()
    local t=renderer:GetTemporalShadowStatistics()
    frames:WriteLine(string.format("%d,%d,%d,%d,%d,%.5f,%.5f,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%s",
        samples,time.frameNumber,g and g.journey.step or 0,(now-first)%4294967296,(now-last)%4294967296,
        dt*1000.,graphics:GetMainThreadFrameTime(),graphics.numBatches,graphics.numPrimitives,
        renderer:GetTemporalShadowMemoryUse(),c.x,c.y,c.z,c.w,t.x,t.y,t.z,t.w,readGPU()))
    last=now
    if samples%240==0 then frames:Flush() end
    if g and (limit>0 and samples>=limit or g.journey.step>upto) then g.exiting=true end
end

function M:finish()
    if closed then return end
    closed=true
    frames:Close()
    if views then views:Close() end
    say(string.format("VH/STATS frames=%d elapsed_ms=%d unique_gpu=%d",samples,(last-first)%4294967296,valid))
end
return M
