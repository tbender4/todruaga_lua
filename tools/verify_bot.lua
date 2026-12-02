-- Headless verification of Deliverable 2 (Human-Viable Lua Bot) on Floors 1+
local root_dir = "C:\\Users\\tbend\\todruaga_bot"
package.path = root_dir .. "\\?.lua;" .. root_dir .. "\\?\\init.lua;" .. package.path

local mem_mod    = require("lua.core.mem")
local treasures  = require("lua.core.treasures")
local hud_draw   = require("lua.core.hud_draw")
local mame_plat  = require("lua.platform.mame")
local bot_engine = require("lua.core.bot_engine")

local plat = mame_plat.create()
local mach = plat.machine
local scr  = plat.screen
local bot  = bot_engine.create()

local ports = {
    coin  = mach.ioport.ports[":COINS"].fields["Coin 1"],
    start = mach.ioport.ports[":BUTTONS"].fields["1 Player Start"],
    up    = mach.ioport.ports[":P1"].fields["P1 Up"],
    down  = mach.ioport.ports[":P1"].fields["P1 Down"],
    left  = mach.ioport.ports[":P1"].fields["P1 Left"],
    right = mach.ioport.ports[":P1"].fields["P1 Right"],
    btn1  = mach.ioport.ports[":BUTTONS"].fields["P1 Button 1"],
}

local cfg = {
    enabled = true, panel_mode = "inside",
    hitboxes = true, hazards = true, indicators = true, hp_bars = true, treasure_ui = true,
}

local frame = 0
local last_goal = ""
local last_floor = 0
local snapped_chest = false
local snapped_f2 = false

emu.register_frame_done(function()
    frame = frame + 1
    ports.coin:set_value((frame >= 360 and frame <= 368) and 1 or 0)
    ports.start:set_value((frame >= 400 and frame <= 408) and 1 or 0)

    local state = mem_mod.snapshot(plat.read_u8)
    local tinfo = treasures.evaluate(state, plat.read_u8)

    if state.in_game and state.floor_active then
        local cmd = bot.step(state, tinfo, plat.read_u8)
        ports.up:set_value(cmd.up)
        ports.down:set_value(cmd.down)
        ports.left:set_value(cmd.left)
        ports.right:set_value(cmd.right)
        ports.btn1:set_value(cmd.btn1)

        if state.floor ~= last_floor then
            last_floor = state.floor
            print(string.format("[F%d] Entered Floor %02d (lives=%d, mattock=%d, boots=%d)",
                frame, state.floor, state.lives, state.inv.mattock, state.inv.boots))
        end
        if bot.goal_label ~= last_goal then
            last_goal = bot.goal_label
            print(string.format("[F%d] F%02d Goal -> %s | gil=(%X,%X) key=%s door=%s chest=%s",
                frame, state.floor, last_goal, state.gil.x, state.gil.y,
                tostring(state.key.collected), tostring(state.door.open), tostring(state.chest.spawned)))
        end
    else
        ports.up:set_value(0); ports.down:set_value(0)
        ports.left:set_value(0); ports.right:set_value(0); ports.btn1:set_value(0)
    end

    hud_draw.draw_playfield(plat, state, cfg, tinfo)
    plat.draw_panels(state, cfg, tinfo)

    if not snapped_chest and state.floor == 1 and state.chest.spawned and state.chest.visible then
        snapped_chest = true
        scr:snapshot("bot_f1_chest.png")
    end
    if not snapped_f2 and state.floor >= 2 and state.floor_active then
        snapped_f2 = true
        scr:snapshot("bot_f2_start.png")
    end

    if frame >= 9000 or (frame > 800 and state.in_game and state.floor >= 3) then
        print(string.format("[DONE F%d] Floor=%02d Lives=%d Mattock=%d Boots=%d",
            frame, state.floor, state.lives, state.inv.mattock, state.inv.boots))
        mach:exit()
    end
end)
