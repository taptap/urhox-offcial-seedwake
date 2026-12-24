-- Retain the engine's target formats and conditions, including the 2:1
-- shadow filter ratio. Only publish a private path if both targets exist.
local function cloudPath(path)
    local xml=cache:GetResource("XMLFile","EngineRes/PostProcess/DeferredCloudLighting.xml")
    if not xml then return end
    local sizes={CloudShadowMap=384,CloudShadowFiltered=192}
    local item=xml:GetRoot():GetChild("rendertarget")
    local copy=path:Clone()
    local count=copy:GetNumRenderTargets()
    while item:NotNull() do
        local size=sizes[item:GetAttribute("name")]
        if size then
            local target=RenderTargetInfo()
            target:Load(item)
            target.size=Vector2(size,size)
            copy:RemoveRenderTarget(target.name)
            if copy:GetNumRenderTargets()~=count-1 then return end
            copy:AddRenderTarget(target)
            sizes[target.name]=nil
            if not next(sizes) and copy:GetNumRenderTargets()==count then return copy end
        end
        item=item:GetNext("rendertarget")
    end
end

-- Multiply the two HDR inputs just before their sum, on the main view only.
---@param viewport Viewport
---@param balanced boolean
---@return RenderPath|nil
local function install(viewport,balanced)
    if GetPlatform()~="Windows" or not renderer:GetHDRRendering() then return end
    local api=graphics:GetApiName()
    if api~="Vulkan" and api~="D3D11" then return end
    local path=viewport:GetRenderPath()
    local deferred=false
    for i=0,path:GetNumCommands()-1 do
        local cmd=path:GetCommand(i)
        if cmd.enabled and cmd.pass=="deferred" then deferred=true end
        if deferred and cmd.enabled and cmd.tag=="BloomHDRMultiScale" and cmd.metadata=="combine"
            and cmd:GetTextureName(TU_DIFFUSE)=="viewport"
            and cmd:GetTextureName(TU_NORMAL)=="BloomMultiScaleDown2" then
            local xml=cache:GetResource("XMLFile","Effects/LensPass.xml")
            if not xml then return end
            local first=xml:GetRoot():GetChild("command")
            local bloom,scene=RenderPathCommand(),RenderPathCommand()
            bloom:Load(first)
            scene:Load(first:GetNext("command"))
            local copy=balanced and cloudPath(path)
            if not copy then
                if balanced then print("VH/LENS using default cloud shadow targets") end
                copy=path:Clone()
            end
            copy:InsertCommand(i,bloom)
            copy:InsertCommand(i+1,scene)
            viewport:SetRenderPath(copy)
            return copy
        end
    end
end

-- The packaged 16:9 plate uses the same 0.40 optical curve. Refit only when
-- the physical aspect changes or the GPU replaces the texture contents.
---@param mask Texture2D
local function lensFit(mask)
    local width,height,weight=0,0,16^2/(16^2+9^2)
    local function reset() width,height,weight=0,0,-1.0 end
    SubscribeToEvent(mask,"ReloadFinished",reset)
    SubscribeToEvent("DeviceReset",reset)
    return function(w,h)
        if w==width and h==height or w<=0 or h<=0 then return end
        width,height=w,h
        local aspect=w*w/(w*w+h*h)
        if math.abs(aspect-weight)<1/512 then return end
        local image=Image()
        local nx,ny=mask.width,mask.height
        image:SetSize(nx,ny,3)
        for y=0,ny-1 do
            local dy=((2*y+1)/ny-1)^2*(1-aspect)
            for x=0,nx-1 do
                local r2=((2*x+1)/nx-1)^2*aspect+dy
                local gain=(1+2*.40^2*r2)^-2
                image:SetPixelInt(x,y,math.floor(255*gain+.5)*0x010101)
            end
        end
        if mask:SetData(image) then weight=aspect end
    end
end

---@param viewport Viewport
---@param zone Zone
return function(viewport,zone)
    -- Keep authored capture settings for the film, probes and asset studies.
    local opt=require "Game.Options"
    local balanced=GetPlatform()=="Windows" and graphics.apiName=="Vulkan"
        and not (opt.director or opt.survey or opt.study)
    renderer:SetWaterMediumHalfResolution(balanced)
    if balanced then zone.ssrQuality=2 end
    local fit=lensFit(assert(cache:GetResource("Texture2D","Textures/OpticalVignette.png")))
    local path=install(viewport,balanced)
    local active,diving
    return function(underwater)
        if not underwater then fit(graphics.width,graphics.height) end
        local hdr=not underwater and path~=nil and renderer:GetMaterialQuality()>=QUALITY_HIGH
            and renderer:GetTextureQuality()>=QUALITY_HIGH and renderer:GetHDRRendering()
            and zone:GetBloomMode()==BLOOM_MODE_MULTISCALE
        if hdr==active and underwater==diving then return end
        if path then path:SetEnabled("Lens falloff",hdr) end
        zone.vignetteEnabled=not hdr
        zone.vignetteIntensity=underwater and .24 or 1
        active,diving=hdr,underwater
        print("VH/LENS",underwater and "dive" or hdr and "HDR" or "native",graphics.apiName)
    end
end
