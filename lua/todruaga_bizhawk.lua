-- lua/todruaga_bizhawk.lua
-- Deliverable 1 (BizHawk / MAMEHawk): Playfield Overlay + Native WinForms Side-Window Gadget Panel
-- Usage in BizHawk 2.9+ (MAME core):
--   1. Load todruaga.zip
--   2. Tools -> Lua Console -> Script -> Open Script -> lua/todruaga_bizhawk.lua

local script_dir = debug.getinfo(1, "S").source:match("@(.+[\\/])") or ".\\"
local root_dir   = script_dir:gsub("[\\/]lua[\\/]$", "")
package.path = root_dir .. "\\?.lua;" .. root_dir .. "\\?\\init.lua;" .. package.path

local mem_mod      = require("lua.core.mem")
local treasures    = require("lua.core.treasures")
local hud_draw     = require("lua.core.hud_draw")
local bizhawk_plat = require("lua.platform.bizhawk")

local cfg = {
    enabled     = true,
    hitboxes    = true,
    hazards     = true,
    indicators  = true,
    hp_bars     = true,
}

local plat = bizhawk_plat.create(cfg)

while true do
    local state = mem_mod.snapshot(plat.read_u8)
    local tinfo = treasures.evaluate(state, plat.read_u8)

    plat.sync_ui(state, tinfo)
    if cfg.enabled then
        hud_draw.draw_playfield(plat, state, cfg, tinfo)
    end

    emu.frameadvance()
end
