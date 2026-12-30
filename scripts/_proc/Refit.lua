-- Rebuild single props without baking the whole scene again. Main.xml keeps
-- pointing at the same models, so their material slots must stay in order.
-- python tools/play.py --refit lamps
local K=require "_proc.Kit"
local props={
    lamps=function(scene) require("_proc.Lighting").lamps(scene) end,
}

function Start()
    local name=require("_proc.Flags").refit
    local ok,why=xpcall(function() assert(props[name],"unknown prop "..tostring(name))(Scene()) end,debug.traceback)
    if ok then print("VH/REFIT "..name.." models="..K.count)
    else log:Write(LOG_ERROR,"VH/REFIT "..tostring(why)) end
    engine:Exit()
end
