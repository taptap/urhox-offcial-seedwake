-- Takes the pictures of the README. tools/gallery.py starts it in two ways:
--   -vh-gallery=<folder> -vh-route=express   while the replay plays the story
--   -vh-gallery=<folder>                     the title, then the inspector
-- -vh-only=crab_home leaves out the others. A moment is something that happens in the
-- story, not a frame number, so a slower computer still finds it.
---@class Gallery
---@field folder string
---@field report any
---@field story boolean
---@field left integer
---@field clock number
---@field image Image
local G={}
G.__index=G

---@type {[1]:string,[2]:integer,[3]:fun(g:ArkSession,at:Vector3):boolean}[]
local story={
    {"cape",1,function(g) return g.journey.timer>3.4 end},
    {"ride",4,function(_,at) return at.z>-116. end},
    {"reef",7,function(g,at) return g.dial.received[1] and at.x>-21.8 end},
    {"hall",8,function(_,at) return at.z>42.4 end},
    {"crab",12,function(g) return g.duel.blockCount>1 end},
    {"home",16,function(g) return g.journey.timer>13.2 end},
}

function G.new(opt,report)
    -- A picture takes longer to write than a frame. The story waits for it.
    engine.minFps=60
    local self=setmetatable({folder=opt.gallery,report=report,story=opt.route~=nil,left=0,clock=0.,image=Image:new(),wanted={}},G)
    for _,name in ipairs(self.story and {"cape","ride","reef","hall","crab","home"} or {"title","inspector"}) do
        if type(opt.only)~="string" or ("_"..opt.only.."_"):find("_"..name.."_",1,true) then
            self.wanted[name]=true
            self.left=self.left+1
        end
    end
    return self
end

function G:take(name)
    if not self.wanted[name] then return end
    self.wanted[name]=nil
    self.left=self.left-1
    local path=self.folder.."/"..name..".png"
    assert(graphics:TakeScreenShot(self.image) and self.image:SavePNG(path),path)
    self.report("VH/PICTURE "..name)
end

-- The title first, then the inspector the way a player opens it.
function G:front(g,dt)
    local title,visor=g.arrival and g.arrival.title,g.visor
    if title and not self.leaving then
        self.clock=self.clock+dt
        if self.clock<3. then return end
        self:take("title")
        for i,row in ipairs(title.items.main) do
            if row.label=="title.inspector" then title.index,title.intent=i,i end
        end
        self.leaving,self.clock=true,0.
    elseif self.leaving and not g.arrival and visor.open then
        if self.clock==0. then
            visor:weather("storm")
            -- Bring the red sail out from behind the right panel.
            g.orbit.camera.node:Rotate(Quaternion(9.5,Vector3.UP),TS_WORLD)
        end
        self.clock=self.clock+dt
        if self.clock>7. then self:take("inspector") end
    end
end

---@param g ArkSession
---@return boolean done
function G:step(g,dt)
    if self.left==0 then return true end
    if not self.story then self:front(g,dt) return false end
    local j,at=g.journey,g.player:point()
    for _,s in ipairs(story) do
        if self.wanted[s[1]] and j.step==s[2] and s[3](g,at) then self:take(s[1]) end
    end
    return false
end
return G
