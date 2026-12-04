-- Warp to FLOOR, wait until play starts, print the floor as one JSON line (MAP {...}) and exit.
-- Read by tools/render_floor_maps.py. Run headless:
--   FLOOR=30 mame todruaga -rompath <dir> -video none -sound none -nothrottle -skip_gameinfo -autoboot_script tools/dump_floor_map.lua
package.path = "C:/Users/tbend/todruaga_bot/?.lua;" .. package.path
local mem_mod   = require("lua.core.mem")
local maze      = require("lua.core.maze")
local treasures = require("lua.core.treasures")
local plat      = require("lua.platform.mame").create()

local mach = plat.machine
local mem  = mach.devices[":maincpu"].spaces["program"]
local P    = mach.ioport.ports
local coin, start = P[":COINS"].fields["Coin 1"], P[":BUTTONS"].fields["1 Player Start"]
local target = tonumber(os.getenv("FLOOR") or "1")
assert(treasures.FLOORS[target], "FLOOR must be 1..60")

local dly = tonumber(os.getenv("DELAY") or "0") -- frames before Coin/Start: reshuffles the RNG
local frame, live = -dly, 0
emu.register_frame_done(function()
    frame = frame + 1
    coin:set_value((frame >= 360 and frame <= 368) and 1 or 0)
    start:set_value((frame >= 400 and frame <= 408) and 1 or 0)
    if frame <= 410 then return end
    local state = mem_mod.snapshot(plat.read_u8)
    if not (state.in_game and state.floor_active) then
        if live == 0 then mem:write_u8(0x1704, target - 1) end
        return
    end
    live = live + 1
    if live < 30 then return end -- let the maze and objects settle
    if state.floor ~= target then print("warp missed: on F" .. state.floor) return mach:exit() end
    local rows = {}
    for r = 0, 8 do
        local c = {}
        for col = 0, 17 do c[#c + 1] = maze.cell_open_mask(plat.read_u8, col, r) end
        rows[#rows + 1] = "[" .. table.concat(c, ",") .. "]"
    end
    local pts = {}
    for _, p in ipairs(treasures.FLOORS[target].points or {}) do
        pts[#pts + 1] = string.format('[%d,%d,"%s"]', p[1], p[2], p[3])
    end
    print(string.format('MAP {"floor":%d,"masks":[%s],"points":[%s]}', state.floor, table.concat(rows, ","),
        table.concat(pts, ",")))
    mach:exit()
end)
