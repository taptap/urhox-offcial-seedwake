-- Resolve the explorer's light chord against both the ordinary terrain and the
-- animated shells. A call to pick always supplies the real mesh and sub-object.
local Machine=require "Game.Machine"
local V=Vector3
local max,min=math.max,math.min

---@class ResonantHit
---@field name string
---@field target WildMachine|nil
---@field index integer
---@field place Vector3
---@field normal Vector3
---@field code string
---@field bone integer
---@field distance number

---@class ArkRelay
---@field scene Scene
---@field body PhysicsWorld
---@field animals WildMachine[]
---@field watches WildSentry[]
---@field fracture ArkFracture
---@field pending ResonantHit|nil
---@field effect any
---@field report any
---@field age number
---@field cooldown number
---@field flight number
---@field travel number
---@field charge number
---@field event string
---@field shots integer
---@field hits integer
local R={}
R.__index=R
---@param scene Scene
---@param herd WildMachine[]
---@param watches WildSentry[]
function R.new(scene,herd,watches,fracture,report,effect)
    return setmetatable({scene=scene,body=scene:GetComponent("PhysicsWorld"),animals=herd,
        watches=watches,fracture=fracture,report=report,effect=effect,
        age=0.,cooldown=0.,flight=0.,travel=0.,charge=0.,event="",shots=0,hits=0},R)
end

function R:clear()
    self.pending=nil
    self.flight,self.charge,self.cooldown,self.travel=0.,0.,0.,0.
    self.event=""
end

---@param ray Ray
---@return ResonantHit
function R:pick(ray)
    local block=self.body:RaycastSingle(ray,110,CollisionLayerStatic|CollisionLayerPlatform)
    local hit,name=Machine.pick(self.scene,ray,105)
    local result={name="",place=ray.origin+ray.direction*90,distance=90.,normal=-ray.direction,
        code="air",index=0,bone=-1} --[[@as ResonantHit]]
    if block.body then
        result.place,result.normal,result.distance=block.position,block.normal,block.distance
        result.name=block.body.node.name
        result.code="stone"
        if block.body.node==self.fracture.lock and not self.fracture.opened then result.code="lock" end
        if not hit or block.distance+.19<hit.distance then return result end
    end
    if not hit then return result end
    result.place,result.normal,result.distance=hit.position,hit.normal,hit.distance
    result.name,result.bone=name,hit.subObject
    if hit.node==self.fracture.lock and not self.fracture.opened then
        if (hit.position-self.fracture.lock:LocalToWorld(V(0,2.65,-.77))).length<1.78 then result.code="lock" end
        return result
    end
    for _,a in ipairs(self.animals) do
        if a.node==hit.node then
            local exact,key=a:service(ray,hit)
            if exact and (not block.body or exact.distance<=block.distance+.19) then
                hit,name=exact,key
                result.place,result.distance,result.normal=hit.position,hit.distance,hit.normal
                result.name,result.bone=name,hit.subObject
            end
            result.target=a
            result.code="hull"
            local slot=tonumber(name:match("%d+$")) or 0
            if slot<=#a.spec.plates and slot>0 and not a.rider and not a.defeated then
                if name=="Plate"..slot and not a.unclad[slot] then
                    result.code,result.index="plate",slot
                elseif name=="Tank"..slot and a.unclad[slot] and not a.spent[slot] then
                    result.code,result.index="tank",slot
                end
            end
            return result
        end
    end
    return result
end

---@param hit ResonantHit
---@param origin Vector3
function R:send(hit,origin,strength)
    if self.cooldown>0 or self.pending then return false end
    self.pending=hit
    self.charge=strength
    local power=max(0.,min(1.,strength*2.-1.))
    self.flight=min(.44-.108*power,max(.106,(hit.place-origin).length/(61.+72.*power)))
    self.travel=self.flight
    self.cooldown=.526
    self.event="release"
    self.shots=self.shots+1
    self.effect("release",origin,hit.place,self.flight)
    self.report(string.format("VH/CAST %d t=%.3f %s %s bone=%d d=%.2f charge=%.2f",
        self.shots,self.age,hit.code,hit.name,hit.bone,hit.distance,strength))
    return true
end

---@param hit ResonantHit
function R:resolve(hit)
    local a,i,k=hit.target,hit.index,hit.code
    local where=hit.place
    local fracture=self.fracture
    if a and a.bone[hit.name] then where=a.bone[hit.name].worldPosition end
    if self.charge<.467 and k~="air" then
        k="weak"
    elseif k=="lock" then
        fracture:open()
        where=fracture.lastHit
    elseif a and (k=="plate" or k=="tank") then
        if k=="plate" then fracture:detach(a,i,hit.place,self.charge)
        else fracture:rupture(a,i,hit.place,self.charge) end
        for _,watch in ipairs(self.watches) do
            if watch.animal==a then
                watch.freeze=k=="tank" and 2.47 or .81
                watch.notice=1.39
                watch.winding=0.
            end
        end
    elseif k=="stone" and hit.distance<45 and hit.normal.length>.088 then
        fracture:scorch(where,hit.normal,.274)
    end
    if k=="lock" or k=="tank" or k=="plate" then self.hits=self.hits+1 end
    local size=a and (k=="plate" or k=="tank") and a.spec.plates[i][4] or 1.
    self.effect(k,where,hit.normal,size)
    self.event=k
    self.pending=nil
end
return R
