-- lua/core/bot_engine.lua
-- Deliverable 2: Human-Viable Auto-Play Bot Engine for The Tower of Druaga (New Ver.)
-- Design principles:
--   - Uses the exact same RAM snapshot, Video RAM maze reader, and 60F treasure evaluator as the HUD.
--   - Human-viable pacing & corridor alignment (no TAS RNG manipulation or inhuman frame-perfect glitches).
--   - Hazard-aware A* pathfinding across the live 18x9 maze.

local maze = require("lua.core.maze")

local M = {}

-- Direction vectors matching game convention:
-- 0=Up (row-1), 1=Right (col_raw-1), 2=Down (row+1), 3=Left (col_raw+1)
local DIRS = {
    { bit = 1, dc =  0, dr = -1 },
    { bit = 2, dc = -1, dr =  0 },
    { bit = 4, dc =  0, dr =  1 },
    { bit = 8, dc =  1, dr =  0 },
}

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
                    add_pen(ec, er, 60)
                end
            elseif e.type == 0x0A or e.type == 0x0B or e.type == 0x0F then
                -- Active Magic Spell
                add_pen(ec, er, 50)
                local d = DIRS[(e.dir or 0) + 1]
                if d then add_pen(ec + d.dc, er + d.dr, 35) end
            elseif e.type <= 0x06 then
                -- Will-o'-Wisp (unless protected by Ring)
                if state.inv.ring == 0 then
                    add_pen(ec, er, 45)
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
                        if not closed[nk] then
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

local function find_nearest_entity(state, predicate)
    local gx, gy = state.gil.x, state.gil.y
    local best, best_d = nil, 1e9
    for _, e in ipairs(state.entities) do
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
        goal_label = "Init",
        path       = nil,
        last_gx    = -1,
        last_gy    = -1,
        stuck_cnt  = 0,
        f6_touched = false,
        last_floor = -1,
        last_lives = -1,
        last_goal_k = -1,
    }

    -- Decide high-level goal cell (gc, gr) and optional hunt target
    local function pick_goal(state, tinfo)
        local fl = state.floor
        if fl ~= bot.last_floor or state.lives ~= bot.last_lives then
            bot.last_floor = fl
            bot.last_lives = state.lives
            bot.f6_touched = false
            bot.path = nil
        end

        -- 1. If a non-cursed treasure chest is spawned and not yet collected, go grab it!
        if state.chest.spawned and not state.chest.collected and (not tinfo or tinfo.tag ~= "AVOID") then
            local cc, cr = maze.world_to_cell(state.chest.x, state.chest.y)
            bot.goal_label = "Get " .. (tinfo and tinfo.item or "Chest")
            return cc, cr, nil
        end

        -- 2. Essential ([KEY]) floor treasure objectives (Milestone 3A: F1-15 core)
        if not state.chest.spawned and tinfo and tinfo.tag == "KEY" and tinfo.status == "ACTIVE" then
            if fl == 1 then
                -- Kill 3 Green Slimes
                local t = find_nearest_entity(state, function(e) return e.type == 0x07 end)
                if t then
                    local tc, tr = maze.world_to_cell(t.x, t.y)
                    bot.goal_label = "Hunt Green Slime (" .. tinfo.progress .. ")"
                    return tc, tr, t
                end
            elseif fl == 2 then
                -- Kill 2 Black Slimes ($21A0/$21C0/$21E0)
                local t = find_nearest_entity(state, function(e)
                    return e.base == 0x21A0 or e.base == 0x21C0 or e.base == 0x21E0
                end)
                if t then
                    local tc, tr = maze.world_to_cell(t.x, t.y)
                    bot.goal_label = "Hunt Black Slime (" .. tinfo.progress .. ")"
                    return tc, tr, t
                end
            elseif fl == 6 then
                -- Touch top row (row=0), then step away
                local gc, gr = maze.world_to_cell(state.gil.x, state.gil.y)
                if state.gil.y == 0 then bot.f6_touched = true end
                if not bot.f6_touched then
                    bot.goal_label = "Touch Top Wall (Candle)"
                    return gc, 0, nil
                else
                    bot.goal_label = "Leave Top Wall (Candle)"
                    return gc, 1, nil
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
        local goal_k = cell_key(gc, gr)

        -- Advance path immediately when Gil enters the next waypoint cell (prevents tile-boundary stutter)
        if bot.path and #bot.path > 0 and bot.path[1] == cell_key(sc, sr) then
            table.remove(bot.path, 1)
        end

        -- Recompute path at ~10 Hz, on goal change, when exhausted, or if stuck
        if (state.frame_cnt % 6 == 0) or goal_k ~= bot.last_goal_k or not bot.path or bot.stuck_cnt > 25 then
            bot.last_goal_k = goal_k
            bot.stuck_cnt = 0
            local hmap = build_hazard_map(state, hunt)
            bot.path = M.find_path(read_u8, sc, sr, gc, gr, hmap)
        end

        -- Determine target world position: next cell center along path (or exact hunt target if adjacent)
        local tx, ty = gc * 24, gr * 24
        if bot.path and #bot.path > 0 then
            local k = bot.path[1]
            tx, ty = (k % 18) * 24, math.floor(k / 18) * 24
        elseif hunt then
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
        local spell_dist, enemy_dist = 1e9, 1e9
        for _, e in ipairs(state.entities) do
            if e.collidable then
                local t = e.type
                local d = math.abs(e.x - gx) + math.abs(e.y - gy)
                if t == 0x0A or t == 0x0B or t == 0x0F then
                    if d < spell_dist then spell_dist = d end
                elseif t == 0x07 or t == 0x08 or t == 0x09 or t == 0x13 or t == 0x15 or t == 0x16 or t == 0x1B then
                    if d < enemy_dist then enemy_dist = d end
                end
            end
        end

        if spell_dist < 48 then
            out.btn1 = 0
        elseif enemy_dist <= 44 then
            out.btn1 = 1
        end

        return out
    end

    return bot
end

return M
