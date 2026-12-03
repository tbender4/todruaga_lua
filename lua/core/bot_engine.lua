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

-- Melee trade: knights drain 1 vitality a contact frame ($BFA9), Lizard Man 2 ($C53C); Gil deals 2 a hitting frame
-- with sword 2+, else 1 ($C5CD). Only take a fight Gil wins with vitality to spare.
local function can_beat(state, e)
    local frames = e.hp / (state.inv.sword >= 2 and 2 or 1)
    return state.gil.vitality > frames * (e.type == 0x27 and 2 or 1) + 16
end

-- Touch kills, sword or not: a Fire Pillar without the Red Necklace, a wisp the Ring doesn't cover ($AFA6:
-- ring 1 = types 1-3, ring 2 = types 4-6, ring 3 = all)
local function burns(state, e)
    if e.type == 0x0C then return state.inv.necklace < 2 end
    local ring = state.inv.ring
    return e.type >= 0x01 and e.type <= 0x06 and not (ring == 3 or (ring == 1 and e.type <= 3) or (ring == 2 and e.type >= 4))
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
        -- casters (also invisible ones, which reappear where listed and cast at once) shoot along rows and columns
        if CASTER[e.type] then
            local ec, er = maze.world_to_cell(e.x, e.y)
            for i = 1, 4 do
                for _, d in ipairs(DIRS) do add_pen(ec + d.dc * i, er + d.dr * i, 40) end
            end
        end
        if e.collidable and (not hunting_target or e.base ~= hunting_target.base) then
            local ec, er = maze.world_to_cell(e.x, e.y)
            if e.type == 0x18 then
                -- Dragon fire breath: heavy penalty along 4-tile lane
                local d = DIRS[(e.dir or 0) + 1]
                for step = 0, 4 do
                    add_pen(ec + (d and d.dc or 0) * step, er + (d and d.dr or 0) * step, 80)
                end
            elseif e.type == 0x0C then
                if burns(state, e) then add_pen(ec, er, 1000) end
            elseif SPELL[e.type] then
                -- Active Magic Spell
                add_pen(ec, er, 50)
                local d = DIRS[(e.dir or 0) + 1]
                if d then add_pen(ec + d.dc, er + d.dr, 35) end
            elseif CASTER[e.type] then
                add_pen(ec, er, 1000) -- lethal to touch: route around like a wall
            elseif e.type <= 0x06 then
                -- Will-o'-Wisp: unkillable. It drifts on, so keep clear of the cell ahead and around it too.
                if burns(state, e) then
                    add_pen(ec, er, 1000)
                    local d = DIRS[(e.dir or 0) + 1]
                    if d then add_pen(ec + d.dc, er + d.dr, 400) end
                    for _, n in ipairs(DIRS) do add_pen(ec + n.dc, er + n.dr, 100) end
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
                        -- >= 1000 is lethal (fire, caster, wisp): impassable, even as the goal (a chest under a Fire Pillar)
                        if not closed[nk] and (hazard_pen[nk] or 0) < 1000 then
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
    local function incoming_spell_face_dir(state, range)
        local gx, gy = state.gil.x, state.gil.y
        local best_opp, best_d, best_e = nil, range, nil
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

    -- Floor time ($101B-C, BCD) drops 1 every 2 frames; at 0 four Will-o'-Wisps come for Gil ($A545). Is there time
    -- for a detour via (x, y) and then the Key and Door? Gil covers 0.5px/frame (1 with Jet Boots); 1.5x for the maze.
    local function time_for(state, x, y, spare)
        local left = 2 * (tonumber(string.format("%x", state.time_val)) or 0)
        local dist, cx, cy = 0, state.gil.x, state.gil.y
        for _, p in ipairs(state.key.collected and { { x = x, y = y }, state.door } or { { x = x, y = y }, state.key, state.door }) do
            dist, cx, cy = dist + math.abs(p.x - cx) + math.abs(p.y - cy), p.x, p.y
        end
        return left > 1.5 * dist / (state.inv.boots > 0 and 1 or 0.5) + 300 + (spare or 0)
    end

    -- Decide high-level goal cell (gc, gr) and optional hunt target
    local function pick_goal(state, tinfo)
        local fl = state.floor
        if fl ~= bot.last_floor or state.lives ~= bot.last_lives then
            bot.last_floor = fl
            bot.last_lives = state.lives
            bot.f6_touched = false
            bot.f13_door = false
            bot.f57_door, bot.dru_faded, bot.dru_seen_solid, bot.dru_x, bot.dru_up = false, false, false, nil, false
            bot.wp_step, bot.face_pre = 1, false
            bot.path = nil
        end

        -- 1. If a non-cursed treasure chest is spawned and not yet collected, go grab it!
        if state.chest.spawned and not state.chest.collected and (not tinfo or tinfo.tag ~= "AVOID")
           and time_for(state, state.chest.x, state.chest.y) then
            local cc, cr = maze.world_to_cell(state.chest.x, state.chest.y)
            bot.goal_label = "Get " .. (tinfo and tinfo.item or "Chest")
            return cc, cr, nil
        end

        -- Excalibur: the F45 chest gives potion 7; touching the object in slot $2100 with it turns the
        -- Dragon Slayer into Excalibur ($EB32, needs the F24 item $1721 or it ends up as sword 4)
        if fl == 45 and state.inv.potion == 7 and state.inv.sword == 2 then
            for _, e in ipairs(state.entities) do
                if e.base == 0x2100 then
                    bot.goal_label = "Touch Excalibur Stone"
                    return e.x // 24, e.y // 24, nil
                end
            end
        end

        -- Stand on exact points in order; p[3] = required facing, reached by walking in from the cell behind
        local function walk(pts, label)
            local p = pts[bot.wp_step]
            if p and state.gil.x == p[1] and state.gil.y == p[2] and (not p[3] or state.gil.dir == p[3]) then
                bot.wp_step, bot.face_pre = bot.wp_step + 1, false
                p = pts[bot.wp_step]
            end
            if not p then return nil end
            bot.goal_label = string.format("%s %d/%d", label, bot.wp_step, #pts)
            bot.walk_dir = p[3]
            if p[3] and bot.face_pre then
                local bx, by = p[1] - DIRS[p[3] + 1].dc * 24, p[2] - DIRS[p[3] + 1].dr * 24
                if state.gil.x == bx and state.gil.y == by then bot.face_pre = false
                else return bx // 24, by // 24, nil end
            end
            return p[1] // 24, p[2] // 24, p[3] and "FACE" or nil
        end

        -- 2. Treasures on the chain Druaga checks at F59 ($EA5F: Hyper Helmet/Armor/Gauntlet, Blue Line Shield,
        -- Excalibur, Blue Crystal Rod) and their prerequisites. Conditions from the ROM routines at $83A1;
        -- each one retries until met, so a branch only needs the inventory check.
        local inv = state.inv
        -- (a pursuit takes a while: only start or keep one with 1000 frames to spare)
        if not state.chest.spawned and tinfo and time_for(state, state.gil.x, state.gil.y, 1000) then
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
            elseif fl == 12 and inv.armor == 0 then
                -- Armor ($EF74): a Druid (slot $2160/$2180) shows itself on the bottom row; wait there for one
                bot.goal_label = "Lure Druid to Bottom Row"
                return maze.world_to_cell(state.gil.x, 0), 8, nil
            elseif fl == 18 and inv.sword == 1 then
                -- Dragon Slayer ($F070): stay off the outer walls for 3 wraps of $1001 (~13 s)
                bot.goal_label = "Wait Off the Walls (" .. state.treasure_prog .. "/3)"
                return 8, 4, nil
            elseif fl == 24 then
                -- Item Excalibur needs at F45 ($1721, $EB5D): stand on the chest tile and swing ($15EC == 6, $F221)
                local cc, cr = maze.world_to_cell(state.chest.x, state.chest.y)
                bot.goal_label = "Swing on Chest Tile"
                return cc, cr, "SWING"
            elseif fl == 26 and inv.gauntlet == 1 and not state.key.collected then
                -- Hyper Gauntlet ($F24C): hold the Key with 1..3 of the 4 Druids ($2160..$21C0) alive: kill one first
                local alive = 0
                for _, e in ipairs(state.entities) do
                    if e.base >= 0x2160 and e.base <= 0x21C0 then alive = alive + 1 end
                end
                if alive == 4 then
                    local t = target(state, function(e) return e.collidable and e.base >= 0x2160 and e.base <= 0x21C0 end)
                    if t then
                        local tc, tr = maze.world_to_cell(t.x, t.y)
                        bot.goal_label = "Kill One Druid"
                        return tc, tr, t
                    end
                end
            elseif fl == 29 and inv.mattock == 2 then
                -- Gold Mattock ($F2E4): rotate the stick up, right, down, left three times
                bot.goal_label = "Rotate Stick"
                local sc, sr = maze.world_to_cell(state.gil.x, state.gil.y)
                return sc, sr, "ROTATE"
            elseif (fl == 45 and inv.sword == 2) or (fl == 57 and inv.balance < 2) or fl == 59 then
                -- Excalibur ($F70C): kill Lizard Man, Hyper, Mirror, Black, Blue Knight in that order (each while the
                -- next is alive). Ruby Mace ($F9C3): kill slots $2100 and $2220. F59: kill Druaga ($2200, type $23,
                -- several forms) before leaving, or the gear is stripped and Gil warps to F10-17 ($E9F1 -> $EA09).
                -- Dragons ($2140, $21A0) first: Druaga's death pause sheathes the sword and one lands on its spot ($C327).
                local order = fl == 45 and { 0x2260, 0x2200, 0x21A0, 0x2160, 0x2120 }
                              or fl == 57 and { 0x2100, 0x2220 } or { 0x2140, 0x21A0, 0x2200 }
                local nxt
                for _, b in ipairs(order) do
                    for _, e in ipairs(state.entities) do if e.base == b then nxt = e break end end
                    if nxt then break end
                end
                -- Lizard Man: leave the treasure and clear the floor rather than lose the fight
                if nxt and nxt.type == 0x27 and not can_beat(state, nxt) then nxt = nil end
                -- F57's $2100 (type $25) shows itself only while Gil, without the Key, stands on the Door tile
                -- ($EBF2); strike it, never touch it (touching overwrites the Rod, $EC52)
                if nxt and nxt.base == 0x2100 and fl == 57 and not bot.f57_door then
                    if state.gil.x == state.door.x and state.gil.y == state.door.y then bot.f57_door = true
                    elseif not state.key.collected then
                        bot.goal_label = "Stand on Door Tile"
                        return maze.world_to_cell(state.door.x, state.door.y)
                    end
                end
                -- F59 Druaga form 2 ($E402): four parts ($2200-$2260) land 48-72px from Gil, flash, turn solid, fade.
                -- Touching one before the fade kills ($E550/$E60B): close in but stop short of them until the solid
                -- phase has passed, then strike $2200 while they fade ($E64F checks the sword, not contact)
                if fl == 59 then for _, e in ipairs(state.entities) do if e.base == 0x2200 and e.hp > 0 then bot.dru_up = true end end end
                local dru_later = fl == 59 and nxt and nxt.base == 0x2200 and nxt.hp == 0 and bot.dru_up
                if dru_later then
                    local parts = {}
                    for _, e in ipairs(state.entities) do
                        if e.base >= 0x2200 and e.base <= 0x2260 then parts[#parts + 1] = e end
                    end
                    local solid = parts[2] and parts[2].collidable
                    if nxt.x ~= bot.dru_x or nxt.y ~= bot.dru_y then bot.dru_faded, bot.dru_x, bot.dru_y = false, nxt.x, nxt.y end
                    if solid then bot.dru_seen_solid = true elseif bot.dru_seen_solid then bot.dru_faded, bot.dru_seen_solid = true, false end
                    -- timer 0 = waiting to respawn the parts, which needs Gil on a grid point ($A399): keep moving
                    if not bot.dru_faded and nxt.timer > 0 then
                        for _, e in ipairs(parts) do
                            if math.abs(e.x - state.gil.x) + math.abs(e.y - state.gil.y) <= 30 then
                                bot.goal_label = "Wait Out Druaga's Parts"
                                return nil, nil, "HOLD"
                            end
                        end
                    end
                end
                if nxt and (nxt.collidable or (fl == 57 and bot.f57_door) or dru_later) then -- not out yet: go on to the Key
                    local tc, tr = maze.world_to_cell(nxt.x, nxt.y)
                    bot.goal_label = string.format("Kill $%04X In Order", nxt.base)
                    return tc, tr, nxt
                end
            elseif fl == 48 and inv.rod == 1 then
                -- Red Crystal Rod ($F830): stand in all 4 corner cells; $1028 gets bit 1/2/4/8 per corner
                local corners = { { 0, 0, 1 }, { 17, 0, 2 }, { 0, 8, 4 }, { 17, 8, 8 } }
                local sc, sr = maze.world_to_cell(state.gil.x, state.gil.y)
                local best, bd = nil, 1e9
                for _, c in ipairs(corners) do
                    local d = math.abs(c[1] - sc) + math.abs(c[2] - sr)
                    if (state.treasure_prog & c[3]) == 0 and d < bd then best, bd = c, d end
                end
                if best then
                    bot.goal_label = "Visit Corners"
                    return best[1], best[2], nil
                end
            elseif fl == 52 and inv.armor == 1 then
                -- Hyper Armor ($F94A): break 4 interior walls with the Mattock on this floor ($A9B7 counts them)
                bot.goal_label = "Break Walls (" .. state.treasure_prog .. "/4)"
                local k = state.key.collected and state.door or state.key
                local gc, gr = maze.world_to_cell(k.x, k.y)
                return gc, gr, "BREAK_INNER"
            elseif fl == 58 and inv.rod == 2 then
                -- Blue Crystal Rod ($F9DC): stand at (192,168), (192,24), (192,96) in that order
                local gc, gr, h = walk({ { 192, 168 }, { 192, 24 }, { 192, 96 } }, "Rod Path")
                if gc then return gc, gr, h end
            elseif fl == 60 then
                -- Ending (type $1E at $8060): stand on slot $2120's spot with the sword sheathed, then (192,168) and
                -- (192,24) facing down, (336,96), (408,96), (216,96) (Rods used up) and (192,96) facing down
                local sx, sy = 0, 96
                for _, e in ipairs(state.entities) do if e.base == 0x2120 then sx, sy = e.x, e.y end end
                local gc, gr, h = walk({ { sx, sy }, { 192, 168, 2 }, { 192, 24, 2 }, { 336, 96 }, { 408, 96 },
                                         { 216, 96 }, { 192, 96, 2 } }, "Rescue Ki")
                if gc then return gc, gr, h end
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
    local function decide(state, tinfo, read_u8)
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
        -- a drawn sword needs ~13 frames to sheathe into a front shield ($15EC 13 -> 10): look further ahead
        local swd = read_u8(0x15EC)
        local block_opp, sp, sd = incoming_spell_face_dir(state, (swd <= 1 or (swd >= 10 and swd <= 12)) and 72 or 100)
        -- F38 item ($B91A): block a spell on the side shield, i.e. sword drawn so the shield faces dir-1 ($A911).
        -- Only when Gil already faces the right way or a wall lets him turn without leaving the spell's lane.
        local function side_block(face, dist)
            if state.floor ~= 38 or state.inv.rod ~= 0 then return false end
            -- side shield at $15EC 4-7 and 13; drawing from sheathed takes too long for a near spell
            if not (swd == 13 or (swd >= 4 and swd <= 7)) and dist < 72 then return false end
            local want = (face + 1) % 4
            if state.gil.dir == want then out.btn1 = 1 return true end
            if gx % 24 == 0 and gy % 24 == 0 and (maze.cell_open_mask(read_u8, sc, sr) & DIRS[want + 1].bit) == 0 then
                out[DIR_NAME[want]], out.btn1 = 1, 1
                return true
            end
            return false
        end
        if block_opp ~= nil and side_block(block_opp, sd) then
            bot.goal_label = "Side Block"
            return out
        end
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
                if side_block(bdir, 1e9) then return out end
                if state.gil.dir ~= bdir or bd > 48 then out[DIR_NAME[bdir]] = 1 end
                return out
            end
        end

        -- Treasure actions that need exact input rather than a route
        if hunt == "HOLD" then
            out.btn1 = 1
            return out
        elseif hunt == "SWING" and gx == state.chest.x and gy == state.chest.y then
            out.btn1 = (state.frame_cnt % 64 < 4) and 1 or 0 -- a tap runs the draw through $15EC == 6
            return out
        elseif hunt == "FACE" and gx == gc * 24 and gy == gr * 24 then
            -- On the point but facing wrong: turn in place if that side is a wall, else walk in from behind
            local want = bot.walk_dir
            if (maze.cell_open_mask(read_u8, sc, sr) & DIRS[want + 1].bit) == 0 then out[DIR_NAME[want]] = 1
            else bot.face_pre = true end
            return out
        elseif hunt == "ROTATE" then
            out[DIR_NAME[(state.frame_cnt // 4) % 4]] = 1 -- up, right, down, left ($1012 bits 1, 2, 4, 8)
            return out
        elseif hunt == "BREAK_INNER" and gx % 24 == 0 and gy % 24 == 0 then
            -- face a closed interior wall of this cell and tap (outer walls would destroy the Mattock, $A968)
            local mask = maze.cell_open_mask(read_u8, sc, sr)
            for _, w in ipairs({ { 1, sr > 0, "up" }, { 2, sc > 0, "right" }, { 4, sr < 8, "down" }, { 8, sc < 17, "left" } }) do
                if w[2] and (mask & w[1]) == 0 then
                    if state.gil.dir ~= DIR_OF[w[3]] then out[w[3]] = 1
                    else out.btn1 = (state.frame_cnt % 10 < 5) and 1 or 0 end
                    return out
                end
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
            bot.hmap = build_hazard_map(state, (type(hunt) == "table") and hunt or nil)
            bot.path = M.find_path(read_u8, sc, sr, gc, gr, bot.hmap)
        end

        -- Determine target world position: next cell center along path (or exact hunt target if adjacent)
        local tx, ty = gc * 24, gr * 24
        if not bot.path then
            tx, ty = gx, gy -- every route crosses something lethal: wait for it to move or burn out
            -- ...unless a melee enemy Gil can't outlast closes in: step to the safe neighbour farthest from it
            local foe, fd = nil, 72
            for _, e in ipairs(state.entities) do
                local d = math.abs(e.x - gx) + math.abs(e.y - gy)
                if e.collidable and ENEMY_NAMES[e.type] and e.type > 0x06 and not CASTER[e.type] and not SLIME[e.type]
                   and d < fd and not can_beat(state, e) then foe, fd = e, d end
            end
            if foe then
                local mask = maze.cell_open_mask(read_u8, sc, sr)
                for _, d in ipairs(DIRS) do
                    local nc, nr = sc + d.dc, sr + d.dr
                    local nd = math.abs(nc * 24 - foe.x) + math.abs(nr * 24 - foe.y)
                    if (mask & d.bit) ~= 0 and (bot.hmap[cell_key(nc, nr)] or 0) < 1000 and nd > fd then
                        tx, ty, fd = nc * 24, nr * 24, nd
                    end
                end
            end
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
        local spell_dist, enemy_dist, caster, ambush, mages = 1e9, 1e9, false, false, false
        if type(hunt) == "table" then enemy_dist = math.abs(hunt.x - gx) + math.abs(hunt.y - gy) end
        for _, e in ipairs(state.entities) do
            mages = mages or CASTER[e.type] or false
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
        -- (a melee enemy closing in beats the cast window: a sheathed touch drops Gil to 1 vitality, $BFA5)
        local sword_ok = spell_dist >= 48 and not ambush
                         and (not caster or enemy_dist <= 40 or (fc >= 40 and fc < 200 and spell_dist >= 96))
        -- a draw goes live ~30 frames after the press, so start it before Gil walks into contact
        -- (casters on the floor teleport in and cast at once: shorten that shield-less draw window)
        out.btn1 = (sword_ok and enemy_dist <= (mages and 40 or 72)) and 1 or 0

        -- Slime/caster within 40px: touching it without a live sword hitbox is death (knights etc. just trade
        -- hits). Hold the sword and cancel any step toward it until the sword is live; then step in to kill it.
        for _, e in ipairs(state.entities) do
            -- (the hunted target too: Druaga & co. drop Gil to 1 vitality on a sheathed touch, $E2D0)
            local hunted = type(hunt) == "table" and e.base == hunt.base
            if hunted or (e.collidable and (CASTER[e.type] or SLIME[e.type])) then
                local dx, dy = e.x - gx, e.y - gy
                local d = math.abs(dx) + math.abs(dy)
                if d <= 40 then
                    out.btn1 = (sword_ok or hunted) and 1 or 0
                    local toward = (math.abs(dx) >= math.abs(dy)) and ((dx < 0) and "right" or "left")
                                   or ((dy < 0) and "up" or "down")
                    -- overlapping: the sign flips as the two cross, so keep pushing the way Gil already faces
                    if d <= 6 then toward = DIR_NAME[state.gil.dir] end
                    -- A slime kills on contact before the sword check ($B191 runs ahead of $AF32) and hops 8px at a
                    -- time. Walk in only while it idles long enough (timer > 17 = idle countdown); else wait 16px+
                    -- out in its lane so the hop lands in sword reach (sword tip +3px, hit within 8px).
                    local wait = SLIME[e.type] and d >= 16 and math.min(math.abs(dx), math.abs(dy)) <= 2
                                 and state.gil.dir == DIR_OF[toward] and not (e.timer > 17 and e.timer + 16 > 2 * (d - 10) + 6)
                    if state.gil.sword_active then
                        out.up, out.down, out.left, out.right = 0, 0, 0, 0
                        if not wait then out[toward] = 1 end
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

    -- Whatever the goal: within 24px of something that kills on touch, only step straight away from it
    -- (a Sorcerer's spell can turn into a Fire Pillar right in front of Gil; off the grid line, a sideways
    -- press slides him onto that line)
    function bot.step(state, tinfo, read_u8)
        local out = decide(state, tinfo, read_u8)
        for _, e in ipairs(state.entities) do
            local dx, dy = e.x - state.gil.x, e.y - state.gil.y
            if e.collidable and math.abs(dx) + math.abs(dy) < 24 and burns(state, e) then
                local away = math.abs(dx) >= math.abs(dy) and (dx > 0 and "right" or "left") or (dy > 0 and "up" or "down")
                for _, k in pairs(DIR_NAME) do out[k] = k == away and out[k] or 0 end
            end
        end
        return out
    end

    return bot
end

return M
