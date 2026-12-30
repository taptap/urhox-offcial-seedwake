-- A pilot follows the last lightkeeper's log to reopen the strait. The words are
-- in Game/Text: act.N, quest.N.title / goal / line, help.N and award.<key>.
local J={}
J.wordmark="KEEP THE LIGHT"
J.roman={"I","II","III","IV"}
J.steps=16

---@param step integer
function J.act(step)
    return step<6 and 1 or step<12 and 2 or step<15 and 3 or 4
end

-- One source for the field guide, unlock notices and gameplay multipliers.
---@class VoyageAchievement
---@field key string
---@field goal integer
---@field count fun(g:ArkSession):integer
---@field percent integer
---@type VoyageAchievement[]
J.achievements={
    {key="sketch",goal=1,count=function(g) return g.focus.count end,percent=25},
    {key="sprint",goal=2,count=function(g) return g.homeward.count-1 end,percent=10},
    {key="gather",goal=3,count=function(g) return g.flowers.count end,percent=25},
    {key="swim",goal=3,count=function(g) return #g.dial.corals end,percent=10},
}
J.awardDuration=3.6
return J
