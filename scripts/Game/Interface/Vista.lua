-- Live views behind the title. All chapters are places in one scene, so choosing
-- one only moves the camera and changes the weather.
local V=Vector3
local cos,pi=math.cos,math.pi
---@class VistaView
---@field mode string weather preset
---@field from Vector3[] eye and aim at one end of a slow drift
---@field to Vector3[]
---@field fov number
---@field boat boolean|nil the points are relative to the red sail
local views={
    {mode="dusk",boat=true,from={V(14.,3.4,-33.),V(-11.5,8.2,0.)},to={V(5.,5.8,-35.),V(-10.,8.6,0.)},fov=42.},
    {mode="dusk",from={V(-19.4,17.2,-186.),V(-27.6,16.6,-120.)},to={V(-22.4,18.4,-180.),V(-28.8,17.2,-120.)},fov=54.},
    {mode="dive",from={V(-31.5,-7.2,4.),V(-33.6,-7.8,26.)},to={V(-33.2,-6.5,5.4),V(-34.4,-7.8,26.)},fov=62.},
    {mode="dive",from={V(-23.6,-7.1,41.),V(-28.2,-7.3,66.)},to={V(-24.8,-6.7,43.5),V(-28.6,-7.3,66.)},fov=60.},
    {mode="dive",storm=.97,from={V(-31.,4.6,176.),V(-27.6,6.4,206.)},to={V(-28.6,5.2,178.),V(-27.6,6.4,206.)},fov=60.},
    {mode="night",tower=true,from={V(58.,96.,-196.),V(-14.,16.,-20.)},to={V(48.,104.,-204.),V(-14.,16.,-20.)},fov=50.},
    -- Not chapters, only for rehearse(): the leap from the bridge and the first strokes.
    {mode="storm",from={V(-26.,9.,4.),V(-26.,1.,26.)},to={V(-26.,9.,4.),V(-26.,1.,26.)},fov=66.},
    {mode="dive",from={V(-26.4,-1.6,18.),V(-30.,-3.4,34.)},to={V(-26.4,-1.6,18.),V(-30.,-3.4,34.)},fov=62.},
}
---@class Vista
---@field index integer the view on display
---@field want integer the view to change to
---@field time number
---@field shade number black in front of the scene, for the cut
---@field drawn integer|nil frames of the rehearsal
local M={}
M.__index=M

---@param g ArkSession
function M.new(g)
    return setmetatable({g=g,index=0,want=1,time=0.,shade=1.},M)
end

function M:show(i)
    if i~=self.want then self.want=i end
end

-- Draw every chapter twice behind the loading screen. The graphics driver builds
-- its pipelines on first sight, which would otherwise be in the middle of a ride.
---@return boolean done
function M:rehearse()
    self.drawn=(self.drawn or -1)+1
    local i=self.drawn//2+1
    if i>#views then
        self:close()
        self.want,self.shade,self.drawn=1,1.,nil
        return true
    end
    self.want,self.shade=i,1.
    self:update(1./60.)
    return false
end

local function cut(self,i)
    local g,view=self.g,views[i]
    local w=g.weather
    if self.index>0 and views[self.index].tower then g.network:reset() end
    w:choose(view.mode,true)
    if view.storm then w.targetStorm,w.storm,w.wet=view.storm,view.storm,1. end
    w.capture:RequestCapture()
    if view.tower then
        g.network:elevate(119.)
        g.network:lead(g.signals.beacon,g.signals.paths.channel)
    end
    self.index,self.time=i,0.
end

function M:update(dt)
    local g=self.g
    self.time=self.time+dt
    if self.want~=self.index then
        self.shade=self.index==0 and 1. or math.min(1.,self.shade+dt/.2)
        if self.shade>=1. then cut(self,self.want) end
    else self.shade=math.max(0.,self.shade-dt/.55) end
    local view=views[self.index]
    if not view then return end
    if view.tower then g.network:illuminate(4.+self.time%14.) end
    -- The voyage is not running yet. Keep the sea, the boats and the machines alive.
    local trails=g.damage.trails
    trails:begin(g.weather.ocean:GetTime())
    g.homeward:sail(g)
    trails:apply()
    for _,a in ipairs(g.herd) do a:pose(dt) end
    local u=.5-.5*cos(self.time*pi/17.)
    local origin=view.boat and g.homeward.boats[1].position or V.ZERO
    if view.boat then origin=V(origin.x,0.,origin.z) end
    local camera=g.orbit.camera
    camera.node.worldPosition=origin+view.from[1]:Lerp(view.to[1],u)
    camera.node:LookAt(origin+view.from[2]:Lerp(view.to[2],u))
    camera.fov=view.fov
    g.orbit.focus.position=camera.node.worldPosition+camera.node.worldDirection*30.
    g.orbit.lens.focalRange=200.
end

-- Hand the scene back. The caller chooses the weather of the first frame.
function M:close()
    if self.index>0 and views[self.index].tower then self.g.network:reset() end
    self.g.weather:choose("dusk",true)
    self.g.weather.capture:RequestCapture()
    self.index=0
end
return M
