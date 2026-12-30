-- Sea level for everything that swims or floats. To answer, the engine rebuilds
-- the whole wave field on the CPU for the moment asked about, close to 5 ms, and
-- keeps it for further questions about that same moment. So everyone here shares
-- a few moments per second. They lie ahead of the clock, and heights run from one
-- to the next instead of lagging behind: millimetres off the sea on screen.
local V=Vector3
local S={
    -- Seconds between two moments. Far below the surface nobody sees a wave crest.
    step=.1,
}

---@class SwellMark
---@field at number
---@field x number
---@field z number
---@field y number
---@field sx number
---@field sz number
---@field known boolean

---@return SwellMark
local function ask(ocean,p,at)
    local w=ocean:SampleSurface(V(p.x,0,p.z),at)
    if not w:IsValid() then return {at=at,x=p.x,z=p.z,y=0.,sx=0.,sz=0.,known=false} end
    local n=w.normal
    return {at=at,x=p.x,z=p.z,y=w.position.y,sx=-n.x/n.y,sz=-n.z/n.y,known=true}
end

local function level(m,p) return m.y+(p.x-m.x)*m.sx+(p.z-m.z)*m.sz end

---@param ocean WaterWorld
---@param keep {last:SwellMark|nil,next:SwellMark|nil} one table for each floating point, owned by the caller
---@param p Vector3
---@param clock number
---@return number height
---@return boolean known false outside the water
function S.height(ocean,keep,p,clock)
    local b=keep.next
    if b and ((p.x-b.x)^2+(p.z-b.z)^2>4. or b.at-clock>1.) then b=nil end
    if not b or clock>=b.at then
        keep.last=b and clock-b.at<=S.step and b or nil
        b=ask(ocean,p,(math.floor(clock/S.step)+1.)*S.step)
        keep.next=b
    end
    local a=keep.last
    if not a or not a.known then return level(b,p),b.known end
    local u=(clock-a.at)/(b.at-a.at)
    return level(a,p)*(1.-u)+level(b,p)*u,b.known
end
return S
