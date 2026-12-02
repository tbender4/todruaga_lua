-- Headless visual verification of Deliverable 1 (MAME HUD) on Floor 1 (idle + sword swing)
local root_dir = "C:\\Users\\tbend\\todruaga_bot"
package.path = root_dir .. "\\?.lua;" .. root_dir .. "\\?\\init.lua;" .. package.path

local mem_mod   = require("lua.core.mem")
local treasures = require("lua.core.treasures")
local hud_draw  = require("lua.core.hud_draw")
local mame_plat = require("lua.platform.mame")

local plat = mame_plat.create()
local mach = plat.machine
local scr  = plat.screen
local ports = {
    coin  = mach.ioport.ports[":COINS"].fields["Coin 1"],
    start = mach.ioport.ports[":BUTTONS"].fields["1 Player Start"],
    btn1  = mach.ioport.ports[":BUTTONS"].fields["P1 Button 1"],
    right = mach.ioport.ports[":P1"].fields["P1 Right"],
}

local cfg = {
    enabled     = true,
    panel_mode  = "inside",
    hitboxes    = true,
    hazards     = true,
    indicators  = true,
    hp_bars     = true,
    treasure_ui = true,
}

local frame = 0
emu.register_frame_done(function()
    frame = frame + 1
    for _, p in pairs(ports) do p:set_value(0) end
    if frame >= 360 and frame <= 368 then ports.coin:set_value(1) end
    if frame >= 400 and frame <= 408 then ports.start:set_value(1) end
    if frame >= 900 and frame <= 920 then ports.right:set_value(1) end
    if frame >= 922 and frame <= 940 then ports.btn1:set_value(1) end

    local state = mem_mod.snapshot(plat.read_u8)
    local tinfo = treasures.evaluate(state, plat.read_u8)
    hud_draw.draw_playfield(plat, state, cfg, tinfo)
    plat.draw_panels(state, cfg, tinfo)

    if frame == 895 then
        print(string.format("F%02d idle: vit=%d mat=%d tmr=%d ents=%d chest=(%X,%X) key=(%X,%X) door=(%X,%X) tinfo=%s",
            state.floor, state.gil.vitality, state.mattock_uses, state.internal_timer, #state.entities,
            state.chest.x, state.chest.y, state.key.x, state.key.y, state.door.x, state.door.y, tinfo.progress))
        scr:snapshot("hud_f1_idle.png")
    elseif frame == 930 then
        print(string.format("F%02d sword: sword_active=%s sx=%X sy=%X shield=%s",
            state.floor, tostring(state.gil.sword_active), state.gil.sword_x, state.gil.sword_y, tostring(state.gil.shield_active)))
        scr:snapshot("hud_f1_sword.png")
    elseif frame == 935 then
        mach:exit()
    end
end)
