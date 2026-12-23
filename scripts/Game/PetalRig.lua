-- Gameplay and IK use the glove / boot axes measured on the original scan.
-- Convert at the node boundary. The FSM and KawaiiPhysics operate directly on 3C.
local axes=require "Game.PetalAxes"
local M={}
function M.name(key)
    local f=axes[key]
    return f and f[1] or key
end

function M.offset(key,point)
    local f=axes[key]
    return f and f[3]:Inverse()*point or point
end

function M.orientation(key,q)
    local f=axes[key]
    return f and f[3]:Inverse()*q or q
end

local methods={}
function methods:LocalToWorld(point)
    return self.node:LocalToWorld(self.inv*point)
end
function methods:WorldToLocal(point)
    return self.frame*self.node:WorldToLocal(point)
end

local joint={}
function joint:__index(key)
    local n=self.node
    if key=="worldPosition" then return n.worldPosition end
    if key=="worldRotation" then return n.worldRotation*self.inv end
    if key=="position" then return self.parentFrame*n.position end
    if key=="rotation" then return self.parentFrame*n.rotation*self.inv end
    if key=="worldRight" then return self.worldRotation*Vector3.RIGHT end
    if key=="worldDirection" then return self.worldRotation*Vector3.FORWARD end
    return assert(methods[key],"Unsupported Petal joint query "..key)
end
function joint:__newindex(key,value)
    if key=="worldRotation" then self.node.worldRotation=value*self.frame
    elseif key=="rotation" then self.node.rotation=self.parentInv*value*self.frame
    elseif key=="position" then self.node.position=self.parentInv*value
    else error("Unsupported Petal joint write "..key) end
end

function M.attach(bones)
    for key,f in pairs(axes) do
        local node=assert(bones[f[1]],"Missing Petal joint "..f[1])
        bones[key]=setmetatable({node=node,parentFrame=f[2],parentInv=f[2]:Inverse(),
            frame=f[3],inv=f[3]:Inverse()},joint)
    end
end
return M
