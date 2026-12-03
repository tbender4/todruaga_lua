-- lua/core/hud_draw.lua
-- Shared playfield overlay renderer (Video 1 + Video 2 parity) in 224x288 portrait space.
-- Requires `plat` with:
--   plat.draw_pbox(px0, py0, px1, py1, line_argb, fill_argb)
--   plat.draw_pline(px0, py0, px1, py1, argb)

local maze = require("lua.core.maze")

local M = {}

-- Direction vectors in portrait space (0=Up, 1=Right, 2=Down, 3=Left)
local DIR_DX = { [0] = 0, [1] = 1, [2] = 0, [3] = -1 }
local DIR_DY = { [0] = -1, [1] = 0, [2] = 1, [3] = 0 }

-- Enemies whose main action is a spell: Mage, Sorcerer, Wizard, Druid, their Ghosts, the casting Slimes
-- (Red, Blue, Dark Green, Dark Yellow) and Druaga ($23)
local CASTER = { [0x0D] = true, [0x0E] = true, [0x10] = true, [0x11] = true, [0x13] = true, [0x29] = true,
                 [0x2A] = true, [0x08] = true, [0x21] = true, [0x22] = true, [0x28] = true, [0x23] = true }

local function hp_color(hp, max_hp)
    local ratio = (max_hp > 0) and (hp / max_hp) or 0
    if ratio > 0.5 then return 0xFF00E840 end     -- Green
    if ratio > 0.2 then return 0xFFFFE000 end     -- Yellow
    return 0xFFFF3030                              -- Red
end

-- Draw a crisp overhead bar centered at (px, py - 12)
local function draw_bar(plat, px, py, val, max_val, width, color)
    if max_val <= 0 then return end
    local w = width or 14
    local x0 = math.floor(px - w / 2)
    local y0 = py - 12
    local fill_w = math.floor((math.max(0, math.min(val, max_val)) / max_val) * w + 0.5)
    plat.draw_pbox(x0 - 1, y0 - 1, x0 + w + 1, y0 + 2, 0xCC000000, 0xCC202020)
    if fill_w > 0 then
        plat.draw_pbox(x0, y0, x0 + fill_w, y0 + 1, 0x00000000, color)
    end
end

local function draw_hp_bar(plat, px, py, hp, max_hp, width)
    draw_bar(plat, px, py, hp, max_hp, width, hp_color(hp, max_hp))
end

-- Draw an off-screen edge tick on left (px=1..5) or right (px=218..222) border
local function draw_edge_indicator(plat, px, py, color, tall)
    local h = tall or 6
    local y0 = math.max(24, math.min(264 - h, py - math.floor(h / 2)))
    local y1 = y0 + h
    if px < 8 then
        plat.draw_pbox(1, y0, 4, y1, 0xFF000000, color)
        plat.draw_pline(5, math.floor((y0 + y1) / 2), 7, math.floor((y0 + y1) / 2), color)
    elseif px > 215 then
        plat.draw_pbox(219, y0, 222, y1, 0xFF000000, color)
        plat.draw_pline(216, math.floor((y0 + y1) / 2), 218, math.floor((y0 + y1) / 2), color)
    end
end

function M.draw_playfield(plat, state, cfg, treasure_info)
    if not state.in_game or not state.floor_active then return end
    local scroll = state.scroll_x

    -- 1. KEY / DOOR / CHEST INDICATORS (Video 1 chest box + Video 2 off-screen ticks)
    if cfg.indicators then
        -- Treasure Chest spawn tile (if floor has a treasure and not yet collected)
        if treasure_info and treasure_info.status ~= "NONE" and treasure_info.status ~= "GOT" then
            local cx, cy, con = maze.world_to_portrait(state.chest.x, state.chest.y, scroll)
            local col = state.chest.spawned and 0xFFFFD800 or 0xE0FFFFFF
            if treasure_info.tag == "AVOID" then col = 0xD0FF4040 end
            if con then
                plat.draw_pbox(cx - 8, cy - 8, cx + 8, cy + 8, col, 0x00000000)
            else
                draw_edge_indicator(plat, cx, cy, col, 8)
            end
        end

        -- Key indicator (off-screen edge tick, plus on-screen highlight if invisible on F35+)
        if not state.key.collected and state.floor < 60 then
            local kx, ky, kon = maze.world_to_portrait(state.key.x, state.key.y, scroll)
            if not kon then
                draw_edge_indicator(plat, kx, ky, 0xFFFFE800, 10)
            elseif not state.key.visible then
                plat.draw_pbox(kx - 7, ky - 7, kx + 7, ky + 7, 0xFFFFE800, 0x30FFE800)
            end
        end

        -- Spots the floor's treasure condition needs (F30/F53/F54/F58): cyan box, off-screen edge tick
        if treasure_info and treasure_info.points and treasure_info.status == "ACTIVE" then
            for _, pt in ipairs(treasure_info.points) do
                local qx, qy, qon = maze.world_to_portrait(pt[1], pt[2], scroll)
                if qon then
                    plat.draw_pbox(qx - 9, qy - 9, qx + 8, qy + 8, 0xFF40E0FF, 0x2040E0FF)
                else
                    draw_edge_indicator(plat, qx, qy, 0xFF40E0FF, 6)
                end
            end
        end

        -- Door indicator (off-screen edge tick, plus on-screen highlight if invisible on F29+)
        if not state.door.open and state.floor < 60 then
            local dx, dy, don = maze.world_to_portrait(state.door.x, state.door.y, scroll)
            if not don then
                draw_edge_indicator(plat, dx, dy, 0xFFFF7820, 10)
            elseif not state.door.visible then
                plat.draw_pbox(dx - 8, dy - 8, dx + 8, dy + 8, 0xFFFF7820, 0x30FF7820)
            end
        end
    end

    -- 2. ENTITIES: HITBOXES, HP BARS, HAZARD TIMERS & FIRE LANES
    for _, e in ipairs(state.entities) do
        local ex, ey, eon = maze.world_to_portrait(e.x, e.y, scroll)

        -- Hazard Timers & Danger Lanes (Fire Pillars, Quox/Dragon Fire Breath, Spells)
        if cfg.hazards then
            if CASTER[e.type] and DIR_DX[e.dir] then
                -- Faint lane where its spell would fly: spells ignore walls and stop at the maze edge ($B8DE)
                local x0, y0, x1, y1 = ex - 8, ey - 8, ex + 7, ey + 7
                local d = e.dir
                if d == 0 then y0 = 44 - 8 elseif d == 2 then y1 = 236 + 7
                elseif d == 1 then x1 = 195 + scroll + 7 else x0 = 195 - (0x198 - scroll) - 8 end
                plat.draw_pbox(x0, math.max(24, y0), x1, math.min(264, y1), 0x00000000, 0x30FFFFFF)
            end
            if e.type == 0x18 then
                -- Dragon / Quox fire breath warmup countdown bar (32 -> 0 frames)
                if eon and e.timer > 0 then
                    draw_hp_bar(plat, ex, ey, e.timer, 32, 14)
                end
            elseif e.type == 0x0C and eon then
                -- Sorcerer Fire Pillar: high-contrast WHITE countdown bar (Video 2), RED in final 16f dying phase
                local dying = (e.spr_pal == 0x2C)
                draw_bar(plat, ex, ey, e.timer, dying and 16 or 255, 14, dying and 0xFFFF3030 or 0xFFFFFFFF)
            elseif (e.type == 0x0D or e.type == 0x0E or e.type == 0x10 or e.type == 0x11) and eon then
                -- Wizard / Druid / Mage / Sorcerer: cyan cast/teleport timer bar (Video 2)
                if e.timer > 0 then
                    draw_bar(plat, ex, ey, e.timer, 128, 14, 0xFF40E0FF)
                end
            end
        end

        if eon then
            -- Entity Hitbox (±7 px body box from ROM $AE02)
            if cfg.hitboxes and e.collidable then
                local col = 0xE0FF2828 -- Red for standard enemies
                if e.type == 0x13 then
                    col = (e.spr_pal == 0) and 0xE0FF40FF or 0xE0FF80C0 -- Ghost (magenta if invisible!)
                elseif e.type <= 0x06 then
                    col = 0xE0FFFF00 -- Will-o'-Wisp
                elseif e.type == 0x0C or e.type == 0x18 then
                    col = 0xE0FF8000 -- Fire
                elseif e.type == 0x0A or e.type == 0x0B or e.type == 0x0F then
                    col = 0xE0FF60FF -- Spell
                end
                plat.draw_pbox(ex - 7, ey - 7, ex + 6, ey + 6, col, 0x00000000)
            elseif cfg.hitboxes and e.type == 0x13 and e.spr_pal == 0 then
                -- Show invisible Ghosts subtly even before Candle
                plat.draw_pbox(ex - 7, ey - 7, ex + 6, ey + 6, 0x90FF40FF, 0x20FF40FF)
            end

            -- Enemy HP Bar (Knights, Ghosts, Dragons, Quox)
            if cfg.hp_bars and e.max_hp > 0 and e.hp > 0 then
                draw_hp_bar(plat, ex, ey, e.hp, e.max_hp, 14)
            end
        end
    end

    -- 3. GIL: BODY HITBOX, SWORD HITBOX, SHIELD BOX, OVERHEAD VITALITY & SUB-PIPS
    local g = state.gil
    local gx, gy, gon = maze.world_to_portrait(g.x, g.y, scroll)
    if gon then
        if cfg.hitboxes then
            -- Gil Body (±7 px)
            plat.draw_pbox(gx - 7, gy - 7, gx + 6, gy + 6, 0xFF00FF60, 0x00000000)

            -- Gil Sword Hitbox (±8 px around $15D1:$15D2, $15D0 when $15D3 != 0)
            if g.sword_active then
                local sx, sy = maze.world_to_portrait(g.sword_x, g.sword_y, scroll)
                plat.draw_pbox(sx - 8, sy - 8, sx + 7, sy + 7, 0xFF40FFFF, 0x2840FFFF)
            end

            -- Gil Shield Guard Box (when shield is up, $15D4 != 0)
            if g.shield_active then
                local sh = g.shield_half
                plat.draw_pbox(gx - sh, gy - sh, gx + sh, gy + sh, 0x604090FF, 0x00000000)
            end
        end

        if cfg.hp_bars then
            -- Overhead Vitality Bar
            draw_hp_bar(plat, gx, gy, g.vitality, g.max_vitality, 16)
            -- Sub-pips below Vitality bar (Video 1 style: cyan = sword out, blue = shield up)
            local py_pip = gy - 9
            if g.sword_active then
                plat.draw_pbox(gx - 8, py_pip, gx - 2, py_pip + 1, 0x00000000, 0xFF40FFFF)
            elseif g.shield_active then
                plat.draw_pbox(gx - 8, py_pip, gx - 2, py_pip + 1, 0x00000000, 0xFF4090FF)
            end
        end

        -- Wizard cast clock: every visible Mage/Sorcerer/Druid/Wizard casts when $1001 wraps to 0 (ROM $B0A8)
        if cfg.hazards then
            draw_bar(plat, gx, gy - 5, (256 - state.frame_cnt) % 256, 255, 16, 0xFFFFFFFF)
        end
    end
end

return M
