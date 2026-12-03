-- lua/todruaga_bizhawk.lua
-- Deliverable 1 (BizHawk / MAMEHawk): Playfield Overlay + Native WinForms Side-Window Gadget Panel
-- Usage in BizHawk 2.9+ (MAME core):
--   1. Load todruaga.zip
--   2. Tools -> Lua Console -> Script -> Open Script -> lua/todruaga_bizhawk.lua
--   3. Tick "BOT AUTO-PLAY" in the gadget window to let the bot play; untick to take over.

local script_dir = debug.getinfo(1, "S").source:match("@(.+[\\/])") or ".\\"
local root_dir   = script_dir:gsub("[\\/]lua[\\/]$", "")
package.path = root_dir .. "\\?.lua;" .. root_dir .. "\\?\\init.lua;" .. package.path

local mem_mod      = require("lua.core.mem")
local treasures    = require("lua.core.treasures")
local hud_draw     = require("lua.core.hud_draw")
local bizhawk_plat = require("lua.platform.bizhawk")
local bot_engine   = require("lua.core.bot_engine")

local cfg = {
    enabled     = true,
    hitboxes    = true,
    hazards     = true,
    indicators  = true,
    hp_bars     = true,
    bot_active  = false,
}

local plat = bizhawk_plat.create(cfg)
local bot  = bot_engine.create()

while true do
    local state = mem_mod.snapshot(plat.read_u8)
    local tinfo = treasures.evaluate(state, plat.read_u8)

    plat.sync_ui(state, tinfo)
    -- Only touch the joypad while the bot drives, so human input is untouched otherwise
    if cfg.bot_active and state.in_game and state.floor_active then
        local cmd = bot.step(state, tinfo, plat.read_u8)
        joypad.set({ ["P1 Up"] = cmd.up == 1, ["P1 Down"] = cmd.down == 1, ["P1 Left"] = cmd.left == 1,
                     ["P1 Right"] = cmd.right == 1, ["P1 Button 1"] = cmd.btn1 == 1 })
    end
    if cfg.enabled then
        hud_draw.draw_playfield(plat, state, cfg, tinfo)
    end

    emu.frameadvance()
end
