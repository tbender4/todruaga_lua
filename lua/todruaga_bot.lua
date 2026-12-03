-- lua/todruaga_bot.lua
-- Deliverable 2 (MAME): Human-Viable Auto-Play Bot + Full Learning HUD for The Tower of Druaga (New Ver.)
-- Usage:
--   mame todruaga -autoboot_script C:\Users\tbend\todruaga_bot\lua\todruaga_bot.lua
--
-- Hotkeys:
--   B : Toggle Bot Auto-Play On/Off (hand off to human at any time!)
--   O : Master HUD On/Off
--   G : Toggle Compact Inside HUD vs Widescreen Side-Panel Gadget Mode
--   H/J/K/L/U : Toggle Hitboxes / Hazards / Key-Door-Chest / HP Bars / Treasure Guide
--   M : Music (BGM) On/Off, sound effects stay on

local script_dir = debug.getinfo(1, "S").source:match("@(.+[\\/])") or ".\\"
local root_dir   = script_dir:gsub("[\\/]lua[\\/]$", "")
package.path = root_dir .. "\\?.lua;" .. root_dir .. "\\?\\init.lua;" .. package.path

local mem_mod    = require("lua.core.mem")
local treasures  = require("lua.core.treasures")
local hud_draw   = require("lua.core.hud_draw")
local mame_plat  = require("lua.platform.mame")
local bot_engine = require("lua.core.bot_engine")

local plat = mame_plat.create()
local mach = plat.machine
local inp  = plat.input
local bot  = bot_engine.create()

local ports = {
    up    = mach.ioport.ports[":P1"].fields["P1 Up"],
    down  = mach.ioport.ports[":P1"].fields["P1 Down"],
    left  = mach.ioport.ports[":P1"].fields["P1 Left"],
    right = mach.ioport.ports[":P1"].fields["P1 Right"],
    btn1  = mach.ioport.ports[":BUTTONS"].fields["P1 Button 1"],
}

-- Kept in a global so toggles survive a reset (F3), which reruns this script
local cfg = _G.DRUAGA_BOT_CFG or {
    enabled     = true,
    bot_active  = true,
    panel_mode  = "inside",
    hitboxes    = true,
    hazards     = true,
    indicators  = true,
    hp_bars     = true,
    treasure_ui = true,
    bgm_off     = false,
}
_G.DRUAGA_BOT_CFG = cfg

local key_b = inp:code_from_token("KEYCODE_B")
local was_driving = false
local function release_ports()
    for _, p in pairs(ports) do p:set_value(0) end
    was_driving = false
end

print("[Druaga Bot] Loaded! Press [B] to toggle Bot Auto-Play, [G] Inside/Side HUD, [O] HUD On/Off.")

emu.register_frame_done(function()
    if plat.stale() then return end
    plat.poll_hotkeys(cfg)
    if inp:code_pressed_once(key_b) then
        cfg.bot_active = not cfg.bot_active
        if not cfg.bot_active then release_ports() end
        print("[Druaga Bot] Auto-Play: " .. (cfg.bot_active and "ON" or "OFF"))
    end

    local state = mem_mod.snapshot(plat.read_u8)
    local tinfo = treasures.evaluate(state, plat.read_u8)

    if cfg.bot_active and state.in_game and state.floor_active then
        local cmd = bot.step(state, tinfo, plat.read_u8)
        ports.up:set_value(cmd.up)
        ports.down:set_value(cmd.down)
        ports.left:set_value(cmd.left)
        ports.right:set_value(cmd.right)
        ports.btn1:set_value(cmd.btn1)
        was_driving = true
    elseif was_driving then
        release_ports()
    end

    if cfg.enabled then
        hud_draw.draw_playfield(plat, state, cfg, tinfo)
        plat.draw_panels(state, cfg, tinfo)
    end
end)
