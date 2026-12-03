-- Headless bot test. Per floor: warp to FLOOR with the gear a correct run holds there, let the bot play,
-- and print one result line: CLEAR / DEATH / TIMEOUT (tre=GOT once the floor's reward is in the inventory).
-- FULL=1: play from F1 with no warp until game over and print the highest floor reached.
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

-- Each floor's reward from the ROM table at $84AC (3 bytes: inventory slot $17xx, value, sound); floors with
-- no treasure point at an empty routine ($F248). Potions/consumables ($1717, $1721, $1724) are not carried.
local function reward(f)
    return 0x1700 + mem:read_u8(0x84AC + 3 * (f - 1)), mem:read_u8(0x84AD + 3 * (f - 1))
end
local function has_treasure(f) return mem:read_u16(0x83A1 + 2 * (f - 1)) ~= 0xF248 end
local full   = os.getenv("FULL") == "1"
local target = full and 1 or tonumber(os.getenv("FLOOR") or "1")
local maxf   = tonumber(os.getenv("MAXF") or "10800")
-- DELAY: extra frames before Coin/Start, which reshuffles the game's RNG (one floor, several seeds)
local dly    = tonumber(os.getenv("DELAY") or "0")
-- TRACE=from-to: per-frame dump of Gil and nearby entities for those play frames
local tr_from, tr_to = (os.getenv("TRACE") or "0-0"):match("(%d+)-(%d+)")
tr_from, tr_to = tonumber(tr_from), tonumber(tr_to)
local tr_dist = tonumber(os.getenv("TRACED") or "96") -- TRACED: only list entities this close to Gil
local gear = {}
for f = 1, target - 1 do
    local a, v = reward(f)
    if has_treasure(f) and a ~= 0x1717 and a ~= 0x1721 and a ~= 0x1724 then gear[a] = v end
end
gear[0x1713] = target > 45 and 3 or gear[0x1713] -- F45 Excalibur is given by the chest code ($EB43), not the table

local bot = bot_engine.create()
local frame, playing, lives0, alive, killer = 0, 0, nil, false, nil
local goals, last_goal, tre = {}, nil, "-"
local best, deaths, got, idle = 1, 0, {}, 0

local function finish(kind, state, extra)
    print(string.format("RESULT F%02d/%d %-7s tre=%s t=%5d goal=[%s] pos=(%d,%d) vit=%d%s path=%s",
        full and best or target, dly, kind, full and (deaths .. " deaths got=" .. table.concat(got, ",")) or tre, playing, bot.goal_label, state.gil.x, state.gil.y, state.gil.vitality, extra or "",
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
    if f > 410 and playing == 0 and not live and not full then
        mem:write_u8(0x1704, target - 1)
        for a, v in pairs(gear) do mem:write_u8(a, v) end
    end
    if f > 410 and state.in_game and state.floor ~= target and playing > 0 then
        if not full then return finish("CLEAR", state, " to=F" .. state.floor) end
        if tre == "GOT" then got[#got + 1] = target end
        target, tre, killer, alive = state.floor, "-", nil, false
        best = math.max(best, target)
    end
    lives0 = lives0 or (playing > 0 and state.lives) or nil
    if lives0 and state.in_game and state.lives < lives0 then
        if not full then return finish("DEATH", state, killer) end
        print(string.format("DIED F%02d t=%d goal=[%s] pos=(%d,%d)%s", target, playing, bot.goal_label, state.gil.x, state.gil.y, killer or ""))
        deaths, lives0, killer, alive = deaths + 1, state.lives, nil, false
    end
    idle = live and 0 or idle + 1
    if full and playing > 0 and idle > 2000 then return finish("GAMEOVER", state) end -- back in attract mode
    if not live then
        if playing >= tr_from and playing <= tr_to then
            print(string.format("paused fc=%d gil(%d,%d) vit=%d swd=%d act=%d in=%02X", state.frame_cnt, state.gil.x,
                state.gil.y, state.gil.vitality, mem:read_u8(0x15EC), mem:read_u8(0x15D3), mem:read_u8(0x1012)))
        end
        for _, p in pairs(pad) do p:set_value(0) end
        if playing > 0 and frame > 30000 and not full then return finish("STALL", state) end
        return
    end
    playing = playing + 1
    if playing >= tr_from and playing <= tr_to then
        local t = {}
        for _, e in ipairs(state.entities) do
            local d = math.abs(e.x - state.gil.x) + math.abs(e.y - state.gil.y)
            if d < tr_dist then
                t[#t + 1] = string.format("%04X:%02X(%d,%d)c%d d%d st%02X tm%d hp%d", e.base, e.type, e.x, e.y,
                    e.collidable and 1 or 0, e.dir, mem:read_u8(e.base + 0x0C), e.timer, mem:read_u8(e.base + 0x0F))
            end
        end
        print(string.format("t=%d fc=%d gil(%d,%d) sw(%d,%d) dir=%d vit=%d swd=%d act=%d shd=%d in=%02X : %s", playing, state.frame_cnt,
            state.gil.x, state.gil.y, state.gil.sword_x, state.gil.sword_y, state.gil.dir, state.gil.vitality, mem:read_u8(0x15EC), mem:read_u8(0x15D3), mem:read_u8(0x15D4), mem:read_u8(0x1012),
            table.concat(t, " ; ")))
    end
    local tinfo = treasures.evaluate(state, plat.read_u8)
    local ra, rv = reward(target)
    if has_treasure(target) and mem:read_u8(ra) == rv then tre = "GOT" end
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
