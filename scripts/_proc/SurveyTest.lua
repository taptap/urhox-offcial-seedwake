-- Exercise actual widget hit-testing and click handlers. No external mouse automation.
local UI=require "urhox-libs/UI"
local Q={}
local function press(id)
    local widget=assert(UI.FindById(id),id)
    local x,y,w,h=widget:GetAbsoluteRect()
    local target=UI.FindWidgetAt(x+w*.5,y+h*.5)
    assert(target==widget,"Control is not reachable at centre: "..id)
    target:OnClick(nil)
end

---@param controller FieldTest
---@param g ArkSession
---@param c ArkCommand
function Q.run(controller,g,c)
    local s=assert(g.visor)
    local function at(t) return controller:cross(t) end
    if controller.name=="journal" then
        -- Pin the farther of the two real plants by mouse. Clear by keyboard.
        -- Visit both books, change via W/D, and check that closing restores physics.
        c.menu=at(.28) or at(2.91) or at(4.73)
        if at(.79) then
            assert(s.menu and not g.player.physics.updateEnabled)
            press("newrun")
            press("quit")
            assert(s.menu and not g.exiting,"First click must not restart or quit")
            press("index-3")
        end
        if at(1.04) then
            assert(not UI.FindById("journal-1"):IsVisible())
            press("index-2")
        end
        if at(1.16) then
            press("journal-4")
        end
        if at(1.32) then c.z=1. end
        if at(1.52) then press("journal-1") end
        if at(1.84) then c.x=1. end
        if at(2.26) then press("guide") end
        if at(2.81) then
            assert(g.flowers.track and g.flowers.index==2 and g.player.physics.updateEnabled)
            g.report("VH/LOGBOOK guided="..g.flowers.index)
        end
        c.botany=at(3.61)
        if at(4.23) then assert(not s.menu and not g.flowers.track) end
        if at(4.96) then press("resume") end
        if at(5.45) then
            assert(not s.menu and g.player.physics.updateEnabled)
            g.report("VH/LOGBOOK hitTest=true keyboard=true resume=true")
            g.exiting=true
        end
        return
    end
    c.inspect=at(.31) or at(7.85) or at(8.63)
    if at(1.12) then press("unit-2") end
    if at(1.58) then press("anatomy-2") end
    if at(1.91) then
        assert(s.book and s.book.mode==2 and s.book.index==2)
        press("weather-storm")
        press("pass-perf")
        press("pass-pulse")
    end
    if at(2.64) then
        press("weather-dive")
        press("unit-3")
    end
    if at(3.34) then
        press("weather-night")
        press("anatomy-2")
    end
    if at(4.07) then
        s.slider:SetValue(11.75)
        assert(g.weather.hour==11.75)
        for _,k in ipairs({"ssgi","ssr","fog","iris","wet","lens","pulse"}) do press("pass-"..k) end
    end
    if at(4.54) then
        local z=g.weather.zone
        assert(not z.ssgiEnabled and not z.ssrEnabled and not z.volumetricFogEnabled and not g.orbit.lens.enabled)
        assert(not g.weather.sun.lightFunctionMaterial and not g.weather.rainFX and not g.weather.scanFX)
        for _,k in ipairs({"ssgi","ssr","fog","iris","wet","lens","perf","pulse"}) do press("pass-"..k) end
        assert(z.ssgiEnabled and z.ssrEnabled and z.volumetricFogEnabled and g.orbit.lens.enabled)
        assert(g.weather.sun.lightFunctionMaterial and g.weather.rainFX and g.weather.scanFX and not s.perf)
        press("weather-dusk")
        press("anatomy-1")
    end
    if at(5.36) then press("repair") end
    if at(5.79) then press("camera") end
    if at(6.5) then assert(g.orbit.free and not s.open) end
    if controller.time>6 and controller.time<7 then c.z=1. c.up=true end
    c.free=at(7.11)
    if at(8.24) then
        assert(s.open and not g.orbit.free and not g.player.physics.updateEnabled)
        press("unit-1")
    end
    if at(9.25) then
        assert(not s.open and g.player.physics.updateEnabled)
        g.report("VH/DESK verified=8 weather=4 slider=11.75 species=3 layers=2 free=true resume=true")
    end
    if at(9.49) then g.exiting=true end
end
Q.press=press
return Q
