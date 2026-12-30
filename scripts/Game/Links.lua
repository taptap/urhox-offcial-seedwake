-- Two-link inverse kinematics in rig space. Use the same bend-plane rule for feet, claws and wrists.
local M={}
local min,max,sqrt=math.min,math.max,math.sqrt
-- _proc.Ark places the top face of the centre deck exactly 12 metres above
-- sea level. The controller's clearance and the raised side strips are separate.
---@param point Vector3
function M.deck(point)
    return point.z>=-128.34 and point.z< -7.6 and math.abs(point.x+26.)<6.4
end
M.deckY=12.0
-- Collision layer of parts that only the camera keeps clear of.
M.lens=1<<12

---@param u Vector3
---@param v Vector3
---@param aim Vector3
---@param pole Vector3
function M.solve(u,v,aim,pole)
    local a,b=u.length,v.length
    local d=max(math.abs(a-b)+.001,min(a+b-.0008,aim.length))
    local axis=aim:Normalized()
    local y=(pole-axis*pole:DotProduct(axis)):Normalized()
    local x=(a*a+d*d-b*b)*.5/d
    local elbow=axis*x+y*sqrt(max(0,a*a-x*x)) --[[@as Vector3]]
    local q=Quaternion(u:Normalized(),elbow:Normalized())
    local r=Quaternion(v:Normalized(),(axis*d-elbow):Normalized())
    return q,q:Inverse()*r
end
return M
