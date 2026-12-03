-- lua/core/bot_engine.lua
-- Deliverable 2: Human-Viable Auto-Play Bot Engine for The Tower of Druaga (New Ver.)
-- Design principles:
--   - Uses the exact same RAM snapshot, Video RAM maze reader, and 60F treasure evaluator as the HUD.
--   - Human-viable pacing & corridor alignment (no TAS RNG manipulation or inhuman frame-perfect glitches).
--   - Hazard-aware A* pathfinding across the live 18x9 maze.

local maze = require("lua.core.maze")
local ENEMY_NAMES = require("lua.core.mem").ENEMY_NAMES

local M = {}

-- Direction vectors matching game convention:
-- 0=Up (row-1), 1=Right (col_raw-1), 2=Down (row+1), 3=Left (col_raw+1)
local DIRS = {
    { bit = 1, dc =  0, dr = -1 },
    { bit = 2, dc = -1, dr =  0 },
    { bit = 4, dc =  0, dr =  1 },
    { bit = 8, dc =  1, dr =  0 },
}

-- Spell casters (Mage, Sorcerer, Wizard, Druid and their Ghosts): touching one without an active sword
-- is instant death ($B191). Mages cast the instant they reappear from a teleport; the $1001 wrap ($B0A8) is
-- unverified for the others
local CASTER = { [0x0D] = true, [0x0E] = true, [0x10] = true, [0x11] = true, [0x13] = true, [0x29] = true, [0x2A] = true }
local DIR_NAME = { [0] = "up", [1] = "right", [2] = "down", [3] = "left" }
-- Flying spells (Mage/Sorcerer/Wizard $0A/$0B/$0F, Druid $12): only a front shield blocks them ($BC18), and the
-- shield faces front only while the sword is sheathed ($15EC 0-1/10-12; drawn = side, $A8F1)
local DIR_OF = { up = 0, right = 1, down = 2, left = 3 }
local SLIME = { [0x07] = true, [0x08] = true, [0x09] = true, [0x21] = true, [0x22] = true, [0x28] = true }
local SPELL = { [0x0A] = true, [0x0B] = true, [0x0F] = true, [0x12] = true }

local function cell_key(c, r)
    return r * 18 + c
end

-- Build hazard penalty map for the 18x9 grid from active entities
local function build_hazard_map(state, hunting_target)
    local pen = {}
    local function add_pen(c, r, v)
        if c < 0 or c > 17 or r < 0 or r > 8 then return end
        local k = cell_key(c, r)
        pen[k] = (pen[k] or 0) + v
    end

    for _, e in ipairs(state.entities) do
        if e.collidable and (not hunting_target or e.base ~= hunting_target.base) then
            local ec, er = maze.world_to_cell(e.x, e.y)
            if e.type == 0x18 then
                -- Dragon fire breath: heavy penalty along 4-tile lane
                local d = DIRS[(e.dir or 0) + 1]
                for step = 0, 4 do
                    add_pen(ec + (d and d.dc or 0) * step, er + (d and d.dr or 0) * step, 80)
                end
            elseif e.type == 0x0C then
                -- Fire Pillar (unless fireproof with Red Necklace)
                if state.inv.necklace < 2 then
                    add_pen(ec, er, 1000)
                end
            elseif SPELL[e.type] then
                -- Active Magic Spell
                add_pen(ec, er, 50)
                local d = DIRS[(e.dir or 0) + 1]
                if d then add_pen(ec + d.dc, er + d.dr, 35) end
            elseif CASTER[e.type] then
                add_pen(ec, er, 1000) -- lethal to touch: route around like a wall
            elseif e.type <= 0x06 then
                -- Will-o'-Wisp (unless protected by Ring)
                if state.inv.ring == 0 then
                    add_pen(ec, er, 1000)
                end
            elseif e.type == 0x15 or e.type == 0x16 or e.type == 0x17 or e.type == 0x1B or e.type == 0x1C then
                -- Knights / Dragons
                add_pen(ec, er, 25)
            else
                -- Slimes / Ghosts
                add_pen(ec, er, 8)
            end
        end
    end
    return pen
end

-- Hazard-aware A* on the live 18x9 maze
function M.find_path(read_u8, sc, sr, gc, gr, hazard_pen)
    if sc == gc and sr == gr then return {} end
    local start_k = cell_key(sc, sr)
    local goal_k  = cell_key(gc, gr)

    local open = { { k = start_k, c = sc, r = sr, f = math.abs(sc - gc) + math.abs(sr - gr) } }
    local g_score = { [start_k] = 0 }
    local came_from = {}
    local closed = {}

    while #open > 0 do
        local best_i = 1
        for i = 2, #open do
            if open[i].f < open[best_i].f then best_i = i end
        end
        local cur = table.remove(open, best_i)
        if cur.k == goal_k then
            local path = {}
            local k = goal_k
            while k ~= start_k do
                path[#path + 1] = k
                k = came_from[k]
            end
            local rev = {}
            for i = #path, 1, -1 do rev[#rev + 1] = path[i] end
            return rev
        end
        if not closed[cur.k] then
            closed[cur.k] = true
            local mask = maze.cell_open_mask(read_u8, cur.c, cur.r)
            for _, d in ipairs(DIRS) do
                if (mask & d.bit) ~= 0 then
                    local nc, nr = cur.c + d.dc, cur.r + d.dr
                    if nc >= 0 and nc <= 17 and nr >= 0 and nr <= 8 then
                        local nk = cell_key(nc, nr)
                        -- >= 1000 is lethal (fire, caster, wisp): impassable unless it is the goal itself
                        if not closed[nk] and ((hazard_pen[nk] or 0) < 1000 or nk == goal_k) then
                            local ng = g_score[cur.k] + 1 + (hazard_pen[nk] or 0)
                            if not g_score[nk] or ng < g_score[nk] then
                                g_score[nk] = ng
                                came_from[nk] = cur.k
                                open[#open + 1] = { k = nk, c = nc, r = nr, f = ng + math.abs(nc - gc) + math.abs(nr - gr) }
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- keep_base: slot of the current target; it wins while it still matches, so Gil doesn't flip
-- between two equally-near enemies every pixel (left/right shuffle)
local function find_nearest_entity(state, predicate, keep_base)
    local gx, gy = state.gil.x, state.gil.y
    local best, best_d = nil, 1e9
    for _, e in ipairs(state.entities) do
        if predicate(e) and e.base == keep_base then return e end
        if predicate(e) then
            local d = math.abs(e.x - gx) + math.abs(e.y - gy)
            if d < best_d then
                best_d = d
                best = e
            end
        end
    end
    return best, best_d
end

function M.create()
    local bot = {
        goal_label  = "Init",
        path        = nil,
        last_gx     = -1,
        last_gy     = -1,
        stuck_cnt   = 0,
        f6_touched  = false,
        f13_door    = false,
        last_floor  = -1,
        last_lives  = -1,
        last_goal_k = -1,
    }

    -- Outer wall Gil can swing the Mattock at from edge cell (sc, sr) (F07); col 0 is the right edge
    local function find_breakable_wall_dir(sc, sr)
        if sr == 0 then return "up" elseif sr == 8 then return "down"
        elseif sc == 0 then return "right" elseif sc == 17 then return "left" end
        return nil
    end

    -- Does entity e (spell, or caster about to cast) travel along its dir straight at (gx, gy)?
    local function aims_at(e, gx, gy)
        local dx, dy, ed = e.x - gx, e.y - gy, e.dir
        if ed == 0 then return math.abs(dx) <= 14 and dy > 0
        elseif ed == 2 then return math.abs(dx) <= 14 and dy < 0
        elseif ed == 1 then return math.abs(dy) <= 14 and dx > 0
        elseif ed == 3 then return math.abs(dy) <= 14 and dx < 0 end
        return false
    end

    -- Check if an incoming magic spell is lined up with Gil and heading toward Gil
    local function incoming_spell_face_dir(state)
        local gx, gy = state.gil.x, state.gil.y
        local best_opp, best_d, best_e = nil, 72, nil
        for _, e in ipairs(state.entities) do
            if e.collidable and SPELL[e.type] then
                local dx, dy = e.x - gx, e.y - gy
                local dist = math.abs(dx) + math.abs(dy)
                if dist < best_d and aims_at(e, gx, gy) then
                    best_d, best_e = dist, e
                    best_opp = (e.dir + 2) % 4
                end
            end
        end
        return best_opp, best_e, best_d
    end

    local function target(state, predicate)
        local t = find_nearest_entity(state, predicate, bot.target_base)
        bot.target_base = t and t.base
        return t
    end

    -- Decide high-level goal cell (gc, gr) and optional hunt target
    local function pick_goal(state, tinfo)
        local fl = state.floor
        if fl ~= bot.last_floor or state.lives ~= bot.last_lives then
            bot.last_floor = fl
            bot.last_lives = state.lives
            bot.f6_touched = false
            bot.f13_door = false
            bot.path = nil
        end

        -- 1. If a non-cursed treasure chest is spawned and not yet collected, go grab it!
        if state.chest.spawned and not state.chest.collected and (not tinfo or tinfo.tag ~= "AVOID") then
            local cc, cr = maze.world_to_cell(state.chest.x, state.chest.y)
            bot.goal_label = "Get " .. (tinfo and tinfo.item or "Chest")
            return cc, cr, nil
        end

        -- 2. Essential ([KEY]) floor treasure objectives (Milestone 3A: F01-F15)
        if not state.chest.spawned and tinfo and tinfo.tag == "KEY" and tinfo.status == "ACTIVE" then
            if fl == 1 and state.inv.mattock == 0 then
                local t = target(state, function(e) return e.type == 0x07 end)
                if t then
                    local tc, tr = maze.world_to_cell(t.x, t.y)
                    bot.goal_label = "Hunt Green Slime (" .. tinfo.progress .. ")"
                    return tc, tr, t
                end
            elseif fl == 2 and state.inv.boots == 0 then
                local t = target(state, function(e)
                    return e.base == 0x21A0 or e.base == 0x21C0 or e.base == 0x21E0
                end)
                if t then
                    local tc, tr = maze.world_to_cell(t.x, t.y)
                    bot.goal_label = "Hunt Black Slime (" .. tinfo.progress .. ")"
                    return tc, tr, t
                end
            elseif fl == 5 and state.inv.sword == 0 and state.treasure_prog < 3 then
                -- White Sword: stay near Magicians to shield-block 3 spells
                local m = target(state, function(e)
                    return e.type == 0x0D or e.type == 0x0E or e.type == 0x10 or e.type == 0x11
                end)
                local sc, sr = maze.world_to_cell(state.gil.x, state.gil.y)
                bot.goal_label = "Block Spells (" .. tinfo.progress .. ")"
                if m then
                    local mc, mr = maze.world_to_cell(m.x, m.y)
                    return mc, mr, nil
                end
                return sc, sr, nil
            elseif fl == 6 and state.inv.candle == 0 then
                local gc, gr = maze.world_to_cell(state.gil.x, state.gil.y)
                if state.gil.y == 0 then bot.f6_touched = true end
                if not bot.f6_touched then
                    bot.goal_label = "Touch Top Wall (Candle)"
                    return gc, 0, nil
                else
                    bot.goal_label = "Leave Top Wall (Candle)"
                    return gc, 1, nil
                end
            elseif fl == 7 and state.inv.mattock == 1 then
                -- Silver Mattock: break the Copper Mattock. Swinging it at an OUTER wall breaks it at once ($A968),
                -- so walk to the nearest edge cell and swing outward
                local sc, sr = maze.world_to_cell(state.gil.x, state.gil.y)
                local edge = math.min(sr, 8 - sr, sc, 17 - sc)
                if edge == sr then sr = 0 elseif edge == 8 - sr then sr = 8 elseif edge == sc then sc = 0 else sc = 17 end
                bot.goal_label = "Break Mattock (" .. tinfo.progress .. ")"
                return sc, sr, "BREAK_WALL"
            elseif fl == 10 and state.inv.gauntlet == 0 then
                -- Gauntlet: shield-block 1 Red Slime spell
                local rs = target(state, function(e) return e.type == 0x09 end)
                bot.goal_label = "Block Red Slime (" .. tinfo.progress .. ")"
                if rs then
                    local rc, rr = maze.world_to_cell(rs.x, rs.y)
                    return rc, rr, nil
                end
            elseif fl == 13 and state.inv.shield == 0 then
                -- Red Line Shield: touch closed Door first, then clear all enemies ($2100..$21C0)
                local dc, dr = maze.world_to_cell(state.door.x, state.door.y)
                if state.gil.x == state.door.x and state.gil.y == state.door.y then
                    bot.f13_door = true
                end
                if not bot.f13_door then
                    bot.goal_label = "Touch Closed Door (F13)"
                    return dc, dr, nil
                else
                    local t = target(state, function(e)
                        return e.base >= 0x2100 and e.base <= 0x21C0
                    end)
                    if t then
                        local tc, tr = maze.world_to_cell(t.x, t.y)
                        bot.goal_label = "Clear Enemies (" .. tinfo.progress .. ")"
                        return tc, tr, t
                    end
                end
            end
        end

        -- 3. Collect Key
        if not state.key.collected then
            local kc, kr = maze.world_to_cell(state.key.x, state.key.y)
            bot.goal_label = "Get Key"
            return kc, kr, nil
        end

        -- 4. Go to Door
        local dc, dr = maze.world_to_cell(state.door.x, state.door.y)
        bot.goal_label = "Open Door -> Next Floor"
        return dc, dr, nil
    end

    -- Compute human-viable input table { up, down, left, right, btn1 } for current frame
    function bot.step(state, tinfo, read_u8)
        local out = { up = 0, down = 0, left = 0, right = 0, btn1 = 0 }
        if not state.in_game or not state.floor_active or state.floor_clear then
            return out
        end

        local gx, gy = state.gil.x, state.gil.y
        if gx == bot.last_gx and gy == bot.last_gy then
            bot.stuck_cnt = bot.stuck_cnt + 1
        else
            bot.stuck_cnt = 0
            bot.last_gx, bot.last_gy = gx, gy
        end

        local sc, sr = maze.world_to_cell(gx, gy)
        local gc, gr, hunt = pick_goal(state, tinfo)

        -- Universal Shield-Block Reflex: if a spell is flying straight at Gil, sheathe & face into it!
        local block_opp, sp, sd = incoming_spell_face_dir(state)
        if block_opp ~= nil then
            out.btn1 = 0
            -- Gil only turns on a grid line (24px). Off it, reach the line first if the spell (4px/f) is slower to
            -- arrive, else back out of its lane. World axes are mirrored: +x = "left", +y = "down".
            local horiz = (block_opp % 2 == 1)
            local off = horiz and (gy - sp.y) or (gx - sp.x)
            if off ~= 0 and math.abs(off) + 2 >= (sd - math.abs(off) - 8) / 4 then
                if horiz then out[off > 0 and "down" or "up"] = 1 else out[off > 0 and "left" or "right"] = 1 end
            else
                out[DIR_NAME[block_opp]] = 1
            end
            return out
        end

        -- Cast window: in line with a visible caster as $1001 wraps, face it with the shield up (block),
        -- or attack with the sword if it is already close
        local fc = state.frame_cnt
        if fc >= 224 or fc < 16 then
            local best, bd, bdir = nil, 1e9, nil
            for _, e in ipairs(state.entities) do
                if e.collidable and CASTER[e.type] then
                    local dx, dy = e.x - gx, e.y - gy
                    local d = math.abs(dx) + math.abs(dy)
                    if d < bd and (math.abs(dy) <= 10 or math.abs(dx) <= 10) and d <= 168 then
                        best, bd = e, d
                        if math.abs(dy) <= 10 then bdir = (dx < 0) and 1 or 3 else bdir = (dy < 0) and 0 or 2 end
                    end
                end
            end
            if best then
                -- Sheathed and facing it; only press toward it to turn, never walk into it
                bot.goal_label = "Shield vs Cast"
                if state.gil.dir ~= bdir or bd > 48 then out[DIR_NAME[bdir]] = 1 end
                return out
            end
        end

        -- F07 Mattock break: on the edge cell, face the outer wall and tap Button 1
        if hunt == "BREAK_WALL" and gx % 24 == 0 and gy % 24 == 0 then
            local wdir = find_breakable_wall_dir(sc, sr)
            if wdir and sc == gc and sr == gr then
                -- The mattock swings only on a button press with no direction held ($A93B): turn first, then tap
                if state.gil.dir ~= DIR_OF[wdir] then out[wdir] = 1
                else out.btn1 = (state.frame_cnt % 10 < 5) and 1 or 0 end
                return out
            end
        end

        local goal_k = cell_key(gc, gr)

        -- Advance path immediately when Gil enters the next waypoint cell (prevents tile-boundary stutter)
        if bot.path and #bot.path > 0 and bot.path[1] == cell_key(sc, sr) then
            table.remove(bot.path, 1)
        end

        -- Recompute path at ~10 Hz, on goal change, when exhausted, or if stuck
        if (state.frame_cnt % 6 == 0) or goal_k ~= bot.last_goal_k or not bot.path or bot.stuck_cnt > 25 then
            bot.last_goal_k = goal_k
            bot.stuck_cnt = 0
            local hmap = build_hazard_map(state, (type(hunt) == "table") and hunt or nil)
            bot.path = M.find_path(read_u8, sc, sr, gc, gr, hmap)
        end

        -- Determine target world position: next cell center along path (or exact hunt target if adjacent)
        local tx, ty = gc * 24, gr * 24
        if not bot.path then
            tx, ty = gx, gy -- every route crosses something lethal: wait for it to move or burn out
        elseif #bot.path > 0 then
            local k = bot.path[1]
            tx, ty = (k % 18) * 24, math.floor(k / 18) * 24
        elseif type(hunt) == "table" then
            tx, ty = hunt.x, hunt.y
        end

        -- Clean corridor-aligned movement: align perpendicular axis to 24px grid first
        local dx = tx - gx -- decreasing X = Right, increasing X = Left
        local dy = ty - gy -- increasing Y = Down, decreasing Y = Up
        local off_x = gx % 24
        local off_y = gy % 24

        if math.abs(dx) >= math.abs(dy) and dx ~= 0 then
            if off_y ~= 0 and off_y < 12 then
                out.up = 1
            elseif off_y >= 12 then
                out.down = 1
            else
                if dx < 0 then out.right = 1 else out.left = 1 end
            end
        elseif dy ~= 0 then
            if off_x ~= 0 and off_x < 12 then
                out.right = 1
            elseif off_x >= 12 then
                out.left = 1
            else
                if dy < 0 then out.up = 1 else out.down = 1 end
            end
        end

        -- Single-pass Sword / Shield check (zero per-frame closures)
        local spell_dist, enemy_dist, caster, ambush = 1e9, 1e9, false, false
        for _, e in ipairs(state.entities) do
            -- An invisible caster reappears where listed and casts at once; a sword draw (~60f, shield to the
            -- side) must not overlap that
            if not e.collidable and CASTER[e.type] and aims_at(e, gx, gy)
               and math.abs(e.x - gx) + math.abs(e.y - gy) <= 320 then
                ambush = true
            end
            if e.collidable then
                local t = e.type
                local d = math.abs(e.x - gx) + math.abs(e.y - gy)
                caster = caster or CASTER[t] or false
                if SPELL[t] then
                    if d < spell_dist then spell_dist = d end
                    if aims_at(e, gx, gy) then ambush = true end
                elseif ENEMY_NAMES[t] and not CASTER[t] then -- casters: only the <=40px strike below
                    if d < enemy_dist then enemy_dist = d end
                end
            end
        end

        -- Sword only between casts ($1001 40..199), with no spell nearby: it takes ~32 frames to sheathe
        -- back to a front shield before the next wrap
        -- (only matters while a caster is alive; otherwise just keep it sheathed near spells)
        local sword_ok = spell_dist >= 48 and not ambush and (not caster or (fc >= 40 and fc < 200 and spell_dist >= 96))
        -- a draw goes live ~30 frames after the press, so start it before Gil walks into contact
        out.btn1 = (sword_ok and enemy_dist <= 72) and 1 or 0

        -- Slime/caster within 40px: touching it without a live sword hitbox is death (knights etc. just trade
        -- hits). Hold the sword and cancel any step toward it until the sword is live; then step in to kill it.
        for _, e in ipairs(state.entities) do
            if e.collidable and (CASTER[e.type] or SLIME[e.type]) then
                local dx, dy = e.x - gx, e.y - gy
                if math.abs(dx) + math.abs(dy) <= 40 then
                    out.btn1 = sword_ok and 1 or 0
                    local toward = (math.abs(dx) >= math.abs(dy)) and ((dx < 0) and "right" or "left")
                                   or ((dy < 0) and "up" or "down")
                    if state.gil.sword_active then
                        out.up, out.down, out.left, out.right = 0, 0, 0, 0
                        out[toward] = 1
                    else
                        out[toward] = 0
                    end
                    bot.goal_label = CASTER[e.type] and "Strike Caster" or "Strike"
                    break
                end
            end
        end

        return out
    end

    return bot
end

return M
