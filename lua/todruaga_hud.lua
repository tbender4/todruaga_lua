-- lua/todruaga_hud.lua
-- Deliverable 1 (MAME): Learning HUD & Gadget Overlay for The Tower of Druaga (New Ver.)
-- Usage:
--   mame todruaga -autoboot_script C:\Users\tbend\todruaga_bot\lua\todruaga_hud.lua
--
-- Hotkeys:
--   O : Master HUD On/Off
--   G : Toggle Compact Inside HUD vs Widescreen Side-Panel Gadget Mode
--   H : Toggle Hitboxes (Gil, Sword, Shield, Enemies, Spells)
--   J : Toggle Hazard Timers & Fire Breath Danger Lanes
--   K : Toggle Key / Door / Chest Indicators & Off-Screen Edge Ticks
--   L : Toggle Overhead HP / Vitality Bars
--   U : Toggle Live 60-Floor Treasure Condition Guide
--   M : Music (BGM) On/Off, sound effects stay on

-- Ensure workspace root is on package.path regardless of MAME's working directory
local script_dir = debug.getinfo(1, "S").source:match("@(.+[\\/])") or ".\\"
local root_dir   = script_dir:gsub("[\\/]lua[\\/]$", "")
package.path = root_dir .. "\\?.lua;" .. root_dir .. "\\?\\init.lua;" .. package.path

local mem_mod   = require("lua.core.mem")
local treasures = require("lua.core.treasures")
local hud_draw  = require("lua.core.hud_draw")
local mame_plat = require("lua.platform.mame")

local plat = mame_plat.create()

-- Default configuration: "inside" uses native 3:4 blackspace/margins; press [G] for 4:3 side-panel mode
-- Kept in a global so toggles survive a reset (F3), which reruns this script
local cfg = _G.DRUAGA_HUD_CFG or {
    enabled     = true,
    panel_mode  = "inside", -- "inside" (native 224x288) or "side" (4:3 side-panel)
    hitboxes    = true,
    hazards     = true,
    indicators  = true,
    hp_bars     = true,
    treasure_ui = true,
    bgm_off     = false,
}
_G.DRUAGA_HUD_CFG = cfg

print("[Druaga HUD] Loaded! Hotkeys: [O] Master  [G] Inside/Side  [H] Hitboxes  [J] Hazards  [K] Key/Door/Chest  [L] HP  [U] Treasure  [M] Music")

emu.register_frame_done(function()
    if plat.stale() then return end
    plat.poll_hotkeys(cfg)
    if not cfg.enabled then return end

    local state = mem_mod.snapshot(plat.read_u8)
    local tinfo = treasures.evaluate(state, plat.read_u8)

    hud_draw.draw_playfield(plat, state, cfg, tinfo)
    plat.draw_panels(state, cfg, tinfo)
end)
