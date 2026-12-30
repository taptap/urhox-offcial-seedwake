-- Compiles the shaders of the whole voyage while the loading screen is up. Without
-- this the very first player waits for the compiler in the middle of a jump, each
-- time something new comes into view. Later starts read the engine's own cache.
-- tools/shaders.py writes the list. It is the same for Vulkan and Direct3D 11. An
-- outdated one costs nothing but time: a shader that has changed since is left out
-- here and compiled on first sight.
local Store=require "Game.Store"
local min,max=math.min,math.max
local S={}
S.__index=S

---@class ShaderQueue
---@field total integer
---@field next integer
---@field share number
---@field batch integer shaders in one request. It grows while they come from the engine's cache
---@field file string

local path="ShaderList/Desktop.json"
---@return ShaderQueue|nil nothing to prepare without a list
function S.open()
    if GetPlatform()~="Windows" or not cache:Exists(path) then return end
    local file=cache:GetFile(path)
    local ok,data=pcall(cjson.decode,file:ReadLine())
    file:Close()
    if not ok or type(data)~="table" then print("VH/SHADERS unreadable "..path) return end
    return setmetatable({names=data.names,defines=data.defines,draws=data.draws,kernels=data.kernels,
        total=#data.draws+#data.kernels,next=1,left=0,share=0.,known={},batch=1,
        file=Store.path("shaders-"..Time:GetSystemTime()..".tmp")},S)
end

-- The engine writes the code behind a .shader file when that file is opened.
local function present(self,id)
    local known=self.known[id]
    if known==nil then
        local name=self.names[id]
        local source=name:match("^Generated/Surface/surface_%l+_(%w+)_%x+")
        if source then
            local file="Shaders/BLGL/"..source..".shader"
            if cache:Exists(file) then cache:GetResource("SurfaceShader",file) end
        end
        known=cache:Exists("Shaders/BLGL/"..name..".glsl")
        self.known[id]=known
        if not known then self.left=self.left+1 end
    end
    return known
end

---@param budget number milliseconds. One slow shader may exceed it
---@return number share that is ready
function S:step(budget)
    local start=Time:GetSystemTime()
    local names,defines=self.names,self.defines
    while self.next<=self.total and (Time:GetSystemTime()-start)%4294967296<budget do
        local lines={}
        while self.next<=self.total and #lines<self.batch do
            local i=self.next
            self.next=i+1
            if i<=#self.draws then
                local d=self.draws[i]
                if present(self,d[1]) and present(self,d[3]) then
                    lines[#lines+1]=('<shader vs="%s" vsdefines="%s" ps="%s" psdefines="%s"/>'):format(
                        names[d[1]],defines[d[2]],names[d[3]],defines[d[4]])
                end
            else
                local d=self.kernels[i-#self.draws]
                if present(self,d[1]) then
                    lines[#lines+1]=('<shader cs="%s" csdefines="%s"/>'):format(names[d[1]],defines[d[2]])
                end
            end
        end
        if #lines>0 then
            -- The engine only takes a file for this.
            local list=File(self.file,FILE_WRITE)
            if not list or not list:IsOpen() then self.next=self.total+1 break end
            list:WriteLine("<shaders>"..table.concat(lines).."</shaders>")
            list:Close()
            local before=Time:GetSystemTime()
            graphics:PrecacheShaders(self.file)
            local each=(Time:GetSystemTime()-before)%4294967296/#lines
            self.batch=each<4. and self.batch<32 and self.batch*2 or each>12. and max(1,self.batch//2) or self.batch
        end
    end
    self.share=self.total==0 and 1. or min(1.,(self.next-1)/self.total)
    if self.share>=1. then
        if fileSystem:FileExists(self.file) then fileSystem:Delete(self.file) end
        print("VH/SHADERS ready="..self.total.." outdated="..self.left)
    end
    return self.share
end
return S
