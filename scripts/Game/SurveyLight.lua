-- Conservative swept light volume. Half extents enclose the bay. All points
-- less than 'reach' metres from it are considered for all orientations.
local Quality=require "Game.Quality"
local B={center=Vector3(-26,-8,19),half=Vector3(30,5,20),reach=30.,bit=16}
local max,abs,sqrt=math.max,math.abs,math.sqrt
---@param p Vector3
function B.distance(p)
    local x=max(0.,abs(p.x-B.center.x)-B.half.x)
    local z=max(0.,abs(p.z-B.center.z)-B.half.z)
    return sqrt(x*x+z*z)
end
---@param lamp Light
function B.update(lamp)
    local p=lamp.node.worldPosition
    local dy=max(0.,abs(p.y-B.center.y)-B.half.y)
    local dxz=B.distance(p)
    -- Restore the full mask before the beam can leave its authored volume.
    local safe=sqrt(dy*dy+dxz*dxz)+lamp.range+.5<=B.reach
    local mask=safe and B.bit or Quality.lampMask
    if lamp.lightMask~=mask then lamp.lightMask=mask end
end
return B
