-- Standalone Runtime has no editor screenshot switch. Use the normal game
-- events and read the previous completed frame before advancing the next.
require "_proc.Bench"
local options = require "_proc.Flags"
local output = assert(options.shot)
local target = assert(tonumber(options.frame))
local tick = HandleUpdate
local rendered = 0

function HandleUpdate(eventType, eventData)
    if rendered == target then
        local image = Image:new()
        local saved = graphics:TakeScreenShot(image) and image:SavePNG(output)
        engine:Exit()
        assert(saved, "Failed to read or save the game frame")
        return
    end
    tick(eventType, eventData)
    rendered = rendered + 1
end
