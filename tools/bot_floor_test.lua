-- Headless per-floor bot test: warp to FLOOR with the gear a correct run holds there, let the bot play,
-- and print one result line: CLEAR / DEATH / TIMEOUT.
-- Run: mame todruaga -rompath <dir> -video none -sound none -nothrottle -skip_gameinfo -autoboot_script tools/bot_floor_test.lua
-- Env: FLOOR (1..60), MAXF (frames of play before TIMEOUT, default 10800 = 3 min)
package.path = "C:/Users/tbend/todruaga_bot/?.lua;" .. package.path
local mem_mod    = require("lua.core.mem")
local treasures  = require("lua.core.treasures")
local bot_engine = require("lua.core.bot_engine")
local plat       = require("lua.platform.mame").create()

local mach = plat.machine
local mem  = mach.devices[":maincpu"].spaces["program"]
local P    = mach.ioport.ports
local coin, start = P[":COINS"].fields["Coin 1"], P[":BUTTONS"].fields["1 Player Start"]
local pad = { up = P[":P1"].fields["P1 Up"], down = P[":P1"].fields["P1 Down"], left = P[":P1"].fields["P1 Left"],
              right = P[":P1"].fields["P1 Right"], btn1 = P[":BUTTONS"].fields["P1 Button 1"] }

-- Inventory gained on each floor by a correct run (RAM_MAP.md encodings); applied for floors below FLOOR
local GAIN = {
    [1] = { [0x171F] = 1 }, [2] = { [0x1710] = 1 }, [5] = { [0x1713] = 1 }, [6] = { [0x171C] = 1 },
    [7] = { [0x171F] = 2 }, [10] = { [0x1714] = 1 }, [12] = { [0x1711] = 1 }, [13] = { [0x1715] = 1 },
    [16] = { [0x171C] = 2 }, [18] = { [0x1713] = 2 }, [21] = { [0x171A] = 1 }, [26] = { [0x1714] = 2 },
    [27] = { [0x1719] = 2 }, [28] = { [0x171B] = 3 }, [29] = { [0x171F] = 3 }, [31] = { [0x1718] = 1 },
    [33] = { [0x1715] = 2 }, [34] = { [0x171B] = 4 }, [36] = { [0x171E] = 1 }, [37] = { [0x1712] = 1 },
    [38] = { [0x1716] = 1 }, [39] = { [0x171A] = 2 }, [45] = { [0x1713] = 3 }, [46] = { [0x1719] = 3 },
    [48] = { [0x1716] = 2 }, [52] = { [0x1711] = 2 }, [54] = { [0x171A] = 3 }, [57] = { [0x171E] = 2 },
    [58] = { [0x1716] = 3 },
}
local target = tonumber(os.getenv("FLOOR") or "1")
local maxf   = tonumber(os.getenv("MAXF") or "10800")
-- DELAY: extra frames before Coin/Start, which reshuffles the game's RNG (one floor, several seeds)
local dly    = tonumber(os.getenv("DELAY") or "0")
-- TRACE=from-to: per-frame dump of Gil and nearby entities for those play frames
local tr_from, tr_to = (os.getenv("TRACE") or "0-0"):match("(%d+)-(%d+)")
tr_from, tr_to = tonumber(tr_from), tonumber(tr_to)
local gear = {}
for f = 1, target - 1 do for a, v in pairs(GAIN[f] or {}) do gear[a] = v end end

local bot = bot_engine.create()
local frame, playing, lives0, alive, killer = 0, 0, nil, false, nil
local goals, last_goal, tre = {}, nil, "?"

local function finish(kind, state, extra)
    print(string.format("RESULT F%02d/%d %-7s tre=%s t=%5d goal=[%s] pos=(%d,%d) vit=%d%s path=%s",
        target, dly, kind, tre, playing, bot.goal_label, state.gil.x, state.gil.y, state.gil.vitality, extra or "",
        table.concat(goals, " > ")))
    mach:exit()
end

emu.register_frame_done(function()
    frame = frame + 1
    local f = frame - dly
    coin:set_value((f >= 360 and f <= 368) and 1 or 0)
    start:set_value((f >= 400 and f <= 408) and 1 or 0)
    local state = mem_mod.snapshot(plat.read_u8)
    local live = f > 410 and state.in_game and state.floor_active
    if f > 410 and playing == 0 and not live then
        mem:write_u8(0x1704, target - 1)
        for a, v in pairs(gear) do mem:write_u8(a, v) end
    end
    if f > 410 and state.in_game and state.floor ~= target and playing > 0 then
        return finish("CLEAR", state)
    end
    lives0 = lives0 or (playing > 0 and state.lives) or nil
    if lives0 and state.in_game and state.lives < lives0 then return finish("DEATH", state, killer) end
    if not live then
        for _, p in pairs(pad) do p:set_value(0) end
        if playing > 0 and frame > 30000 then return finish("STALL", state) end
        return
    end
    playing = playing + 1
    if playing >= tr_from and playing <= tr_to then
        local t = {}
        for _, e in ipairs(state.entities) do
            local d = math.abs(e.x - state.gil.x) + math.abs(e.y - state.gil.y)
            if d < 96 then
                t[#t + 1] = string.format("%02X(%d,%d)c%d d%d st%02X tm%d hp%d", e.type, e.x, e.y,
                    e.collidable and 1 or 0, e.dir, mem:read_u8(e.base + 0x0C), e.timer, mem:read_u8(e.base + 0x0F))
            end
        end
        print(string.format("t=%d fc=%d gil(%d,%d) sw(%d,%d) dir=%d vit=%d swd=%d act=%d shd=%d in=%02X : %s", playing, state.frame_cnt,
            state.gil.x, state.gil.y, state.gil.sword_x, state.gil.sword_y, state.gil.dir, state.gil.vitality, mem:read_u8(0x15EC), mem:read_u8(0x15D3), mem:read_u8(0x15D4), mem:read_u8(0x1012),
            table.concat(t, " ; ")))
    end
    local tinfo = treasures.evaluate(state, plat.read_u8)
    tre = tinfo and tinfo.status or "-"
    local c = bot.step(state, tinfo, plat.read_u8)
    for k, p in pairs(pad) do p:set_value(c[k]) end
    if bot.goal_label ~= last_goal then
        last_goal = bot.goal_label
        goals[#goals + 1] = last_goal
    end
    -- When vitality first hits 0, note the nearest collidable entity as the likely killer (death is confirmed by lives)
    alive = alive or state.gil.vitality > 0
    if alive and state.gil.vitality == 0 and not killer then
        local best, bd = nil, 1e9
        for _, e in ipairs(state.entities) do
            local d = math.abs(e.x - state.gil.x) + math.abs(e.y - state.gil.y)
            if e.collidable and d < bd then best, bd = e, d end
        end
        killer = best and string.format(" killer=%s/%02X d=%d edir=%d gdir=%d swd=%d", mem_mod.ENEMY_NAMES[best.type] or "?",
            best.type, bd, best.dir, state.gil.dir, mem:read_u8(0x15EC)) or " killer=?"
    end
    if playing >= maxf then return finish("TIMEOUT", state) end
end)
