-- Optional detours on an express run. Send the same actions and widget clicks as
-- the player. Interrupt the shoal crossing and stay inside the pressure perimeter.
local click=require("_proc.SurveyTest").press
return function()
    local step,elapsed,guard=1,0.,0.
    local held=0.
    local recalled=false
    local look,tilt
    local flashes,bright=0,false
    local function done(g,event)
        g.report("VH/REVISIT "..event)
        step,elapsed=step+1,0.
        return true
    end
    ---@param g ArkSession
    ---@param c ArkCommand
    ---@param dt number
    return function(g,c,dt)
        local j,p,d=g.journey,g.player,g.dial
        local n=j.step
        local ui=assert(g.visor)
        guard=guard+dt
        assert(guard<630,"Journey timeout during revisit "..step)
        local last=elapsed
        elapsed=elapsed+dt
        local function at(t) return last<t and elapsed>=t end
        local function repair()
            if at(.09) then c.inspect=true end
            if step==8 and at(.46) then click("unit-3") end
            if at(.63) then
                assert(ui.open and not p.physics.updateEnabled)
                if step==8 or step==10 then
                    local book=assert(ui.book)
                    assert(book.index==3)
                    for i,valve in ipairs(g.pressure.valves) do
                        local lamp=assert(book.a.bone["Plate"..i]:GetChild("PilotLight"))
                        assert(lamp.enabled and lamp:GetComponent("StaticModel").model==valve.indicator:GetComponent("StaticModel").model)
                    end
                end
                click("repair")
            end
            if step==8 and at(.97) then g.driver:proof(69) end
            if at(1.12) then c.inspect=true end
            return elapsed>1.49
        end
        if step==1 and n==4 and j.timer>.86 then
            c.reset=true
            return done(g,"riding-reset")
        elseif step==2 then
            if elapsed<.51 then return true end
            assert(p.riding and g.herd[1].rider and g.watchers[1].owned)
            return done(g,"mounted")
        elseif step==3 and n==6 and g.damage.door:WorldToLocal(p:point()).z> -1.4 then
            assert(not g.damage.lock:GetChild("SignalReturn").enabled)
            return done(g,"in-gate")
        elseif step==4 then
            if repair() then
                assert(n==5 and not g.damage.opened and g.damage.lock.enabled)
                assert(p.physics.updateEnabled and g.damage.door:WorldToLocal(p:point()).z< -4.)
                assert(g.damage.lock:GetChild("SignalReturn").enabled)
                return done(g,"restored-outside lamp=true")
            end
            return true
        elseif step==5 and n==7 and d.lit==1 then
            c.inspect=true
            return done(g,"first-rib-tab")
        elseif step==6 then
            if at(.44) then
                assert(d.lit==1 and ui.open and not p.physics.updateEnabled)
                c.menu=true
            elseif at(.96) then
                assert(d.lit==1 and not ui.open and p.physics.updateEnabled)
                c.reset=true
            elseif elapsed>1.32 then
                assert(d.lit==1 and d.ribs[1].enabled and not d.received[1] and not d.received[2])
                return done(g,"rib-preserved")
            end
            return true
        elseif step==7 and n==12 and held<3.5 and (held>0 or g.pressure.pending~=0) then
            assert(g.pressure.pending==1 and g.pressure.count==0 and g.hp==100)
            assert(not g.pressure:outside(p:point()) and not g.pressure.valves[1].opened)
            assert(j.near and j.progress and j.progress<1 and j.button=="back" and not j.interactive)
            held=held+dt
            if held>=3.5 then g.report("VH/REVISIT protected-inside-ring") end
            return true
        elseif step==7 and n==12 and g.pressure.pending==3 and not recalled then
            assert(g.pressure.steps==3 and g.pressure.count==1)
            recalled,c.reset=true,true
            return true
        elseif step==7 and n==12 and recalled and g.pressure.count==1 and g.pressure.pending==0 then
            local lit=0
            for _,pad in ipairs(g.pressure.plates[3]) do if pad.charge==1 then lit=lit+1 end end
            assert(lit==2 and g.pressure.steps==2 and not g.pressure.contact)
        elseif step==7 and n==14 then
            local keeper=g.herd[3]
            assert(recalled and g.pressure.steps==3)
            g.report("VH/REVISIT east-recall-two-preserved")
            assert(held>=3.5 and g.pressure.count==3 and j.coreReady and g.hp==100)
            assert(d.first==2 and g.pressure.lead==3)
            assert(not keeper.defeated and not keeper.wreck and keeper.damage==0 and keeper.alert==-1)
            return done(g,"prism-lit")
        elseif step==8 then
            if repair() then
                assert(n==14 and j.coreReady and d.received[3] and j.key and j.warp>0.)
                assert(not g.herd[3].defeated and p.physics.updateEnabled)
                assert(not g.herd[3].wreck and #g.damage.shards==0 and #g.damage.failures==0)
                assert(#g.pressure.valves==3 and g.pressure.pending==0 and g.pressure.count==3)
                for _,v in ipairs(g.pressure.valves) do assert(v.opened and v.indicator.enabled and v.lift>.99) end
                c.reset=true
                return done(g,"valves-intact")
            end
            return true
        elseif step==9 and (n==15 and j.timer>4 or n==16) then
            local cam=g.orbit
            if not look then
                assert(n==15)
                look,tilt=cam.yaw,cam.pitch
                c.dx=80
                return true
            end
            if n==15 and j.timer>12. then
                if not g.signals.ignited then g.driver:shoot(g,c,dt,g.signals.byId.home,215) end
                return true
            end
            local moved=(cam.yaw-look+180)%360-180
            if n==15 then assert(j.manual and moved>9 and moved<12 and cam.pitch==tilt,"Lift camera took back mouse control") end
            -- The shoulder pivot sits above the feet, so the player-to-eye
            -- distance changes with pitch even at a fixed boom length.
            if n==16 or j.timer-j.manual>.85 then
                assert(cam.distance<4.5 and (cam.camera.node.position-cam.boom:GetNode().position).length<.01,
                    "Cinematic pull remained after takeover")
                assert(math.abs(cam.camera.fov-cam.boom:GetCamera().fov)<.01,"Lift FOV did not return to play")
            end
            if n==15 then return true end
            assert(g.network.count==100 and j.coreReady and j.key and g.herd[3].damage==0 and not g.herd[3].wreck)
            assert(not g.driver.gallop and not g.driver.jumped and not g.driver.strike)
            if require("_proc.Flags").bare then
                local k=g.keeps.count
                assert(g.signals.required==8 and g.signals.optional==0)
                assert(not next(p.bonuses) and g.flowers.count+g.focus.count==0)
                assert(k.sea+k.memory+k.light==0,"unexpected automatic pickup on the no-collection path")
                g.report("VH/BARE lamps=8 optional=0 awards=0 keepsakes=0")
            end
            c.reset=true
            return done(g,"recenter")
        elseif step==10 then
            if repair() then
                assert(g.network.count==100 and j.up and d.received[1] and d.received[2] and d.received[3])
                return done(g,"archive-intact")
            end
            return true
        elseif step==11 then
            if not j.reply then
                c.use=j.timer>5.94
            elseif j.timer-j.reply>2.3 then
                assert(n==16 and j.up and d.passage=="ray")
                assert(flashes==3 and g.network.corona.brightness<120)
                local h=g.homeward
                assert(h.count==1 and not h.boats[2].enabled and not h.boats[3].enabled)
                if j.timer-j.reply>3.6 then g.driver:proof(86) end
                if j.timer-j.reply>8. then g.driver:proof(88) end
                if j.timer-j.reply<11. then return true end
                assert(h.called and not h.filming and h.boats[1].position.x<20.)
                g.driver:proof(76)
                c.menu=true
                return done(g,"three-flashes-not-restart")
            else
                local now=g.network.corona.brightness>200
                if now and not bright then flashes=flashes+1 end
                bright=now
                if g.network.corona.brightness>235 then g.driver:proof(77) end
            end
            return true
        elseif step==12 then
            if at(.62) then g.driver:proof(93) c.x=-1. end
            if at(1.24) then g.driver:proof(92) c.x=-1. end
            if at(1.86) then g.driver:proof(91) end
            if at(2.) or at(2.42) then
                assert(ui.menu and n==16 and j.reply)
                click("newrun")
            end
            if at(2.69) or at(3.12) then c.inspect=true end
            if at(2.95) then
                assert(ui.open and ui.book.index==3)
                for i=1,3 do
                    assert(not g.herd[3].bone["Plate"..i]:GetChild("PilotLight"))
                    assert(not ui.book.a.bone["Plate"..i]:GetChild("PilotLight"))
                end
            end
            if elapsed<3.28 then return true end
            assert(n==1 and not j.up and not j.key and not j.coreReady and j.warp==0.)
            assert(j.seed.enabled and not j.lantern.enabled)
            assert(not j.reply and d.lit==0 and d.passage=="" and not d.supported)
            assert(#d.corals==0 and d.surge==0 and d.breath==0 and not g.puffers.alongside)
            for _,seed in ipairs(g.flowers.seeds) do assert(not seed.enabled) end
            assert(g.pressure.steps==0 and not next(g.pressure.plates) and not g.pressure.contact)
            assert(not g.homeward.start and not g.homeward.called and g.homeward.boats[1].position.x>60.)
            for _,lamp in ipairs(d.ribs) do assert(not lamp.enabled) end
            assert(not d.received[1] and not d.received[2] and not d.received[3])
            assert(not g.boarded and g.network.count==0 and g.network.height==0.)
            assert(g.focus.count==0 and g.flowers.count==0 and g.pressure.wind==0 and d.first==0)
            assert(not next(p.bonuses) and #j.awards==0 and g.signals.required==0 and g.signals.optional==0)
            assert(not g.signals.armed and not g.duel.cleared and g.duel.phase==1 and not g.duel.stem)
            assert(g.duel.link==1 and g.duel.waves==0 and not g.network.order and not g.duel.field.origin)
            assert(g.hero.carry.view=="hidden" and g.keeps.count.light+g.keeps.count.sea+g.keeps.count.memory==0)
            assert(#g.pressure.valves==0 and g.pressure.count==0 and g.pressure.pending==0 and not g.scene:GetChild("Capstan"))
            for _,gift in ipairs(g.flowers.gift) do assert(not gift.enabled) end
            assert(g.weather.mode=="dusk" and p.physics.updateEnabled and not p.locked)
            return done(g,"restart-clean")
        elseif step==13 and n==4 and j.timer>.71 then
            assert(g.boarded and p.riding and g.pressure.wind==1)
            g.report(string.format("VH/JOURNEY finished=true revisit=13 remounted=true seconds=%.3f",guard))
            g.exiting=true
            return true
        end
        return false
    end
end
