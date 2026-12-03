-- lua/platform/mame.lua
-- MAME 0.289 platform adapter for Tower of Druaga HUD & Bot.
-- Supports:
--   - Pixel-locked playfield drawing on `:screen` (rotated 90 deg CW: 288x224 -> 224x288)
--   - Crisp upright UI panels via `render.ui_container` in BOTH:
--       Mode A ("inside"): Compact HUD inside the 224x288 arcade frame (Video 1 style)
--       Mode B ("side"):   Optional widescreen side-panel gadget screen (left/right bezel margins)

local maze = require("lua.core.maze")

local M = {}

function M.create()
    local mach = manager.machine
    local cpu  = mach.devices[":maincpu"]
    local mem  = cpu.spaces["program"]
    local scr  = mach.screens[":screen"]
    local ui   = mach.render.ui_container
    local inp  = mach.input

    local plat = {
        machine = mach,
        mem     = mem,
        screen  = scr,
        ui      = ui,
        input   = inp,
    }

    function plat.read_u8(addr)
        return mem:read_u8(addr)
    end

    -- Draw box in portrait (224x288) playfield space onto rotated MAME :screen (288x224)
    local function clamp(v, lo, hi)
        if v < lo then return lo elseif v > hi then return hi end
        return v
    end

    function plat.draw_pbox(px0, py0, px1, py1, line_argb, fill_argb)
        px0, px1 = clamp(px0, 0, 223), clamp(px1, 0, 223)
        py0, py1 = clamp(py0, 0, 287), clamp(py1, 0, 287)
        local sx0, sy0 = maze.portrait_to_mame_screen(px1, py0)
        local sx1, sy1 = maze.portrait_to_mame_screen(px0, py1)
        scr:draw_box(sx0, sy0, sx1, sy1, line_argb or 0, fill_argb or 0)
    end

    function plat.draw_pline(px0, py0, px1, py1, argb)
        local sx0, sy0 = maze.portrait_to_mame_screen(px0, py0)
        local sx1, sy1 = maze.portrait_to_mame_screen(px1, py1)
        scr:draw_line(sx0, sy0, sx1, sy1, argb)
    end

    -- Compute normalized UI bounds of the 3:4 arcade playfield inside the current window
    local function get_game_rect()
        local rt = mach.render.targets[1]
        local w = (rt and rt.width and rt.width > 0) and rt.width or 1280
        local h = (rt and rt.height and rt.height > 0) and rt.height or 720
        local win_aspect = w / h
        local game_aspect = 224 / 288 -- 0.7778 (3:4 portrait)
        if win_aspect > game_aspect + 0.05 then
            local gw = game_aspect / win_aspect
            local x0 = (1.0 - gw) * 0.5
            return x0, 0.0, x0 + gw, 1.0, true -- has side margins!
        else
            return 0.0, 0.0, 1.0, 1.0, false
        end
    end

    local function tag_color(tag)
        if tag == "KEY" then return 0xFF40FF60 end
        if tag == "AVOID" then return 0xFFFF4040 end
        return 0xFFE0E0E0
    end

    local function status_color(status)
        if status == "SPAWNED" then return 0xFFFFD800 end
        if status == "GOT" then return 0xFF40FF60 end
        if status == "FAILED" then return 0xFFFF4040 end
        return 0xFFFFFFFF
    end

    -- Render upright text HUD via MAME `ui_container` (Mode A: inside | Mode B: side-panel)
    function plat.draw_panels(state, cfg, tinfo)
        if not ui or not state.in_game then return end
        local gx0, gy0, gx1, gy1, has_sides = get_game_rect()
        local gw = gx1 - gx0
        local gh = gy1 - gy0

        -- MODE B: 4:3 SIDE-PANEL GADGET SCREEN (fits 4:3+ side margins; auto-falls back to inside on 3:4)
        if cfg.panel_mode == "side" and has_sides and gx0 >= 0.14 then
            -- LEFT MARGIN: Floor, Vitality, Mattock, Timer, Key/Door/Combat, Gear, Enemies
            local lx0, lx1 = 0.008, gx0 - 0.008
            ui:draw_box(lx0, 0.015, lx1, 0.985, 0xFF406080, 0xD80A0C12)
            local lx = lx0 + 0.008
            local y = 0.030
            local dy = 0.036
            ui:draw_text(lx, y, string.format("DRUAGA  F%02d", state.floor), 0xFFFFD800) ; y = y + dy * 1.2
            ui:draw_text(lx, y, string.format("Vit: %d/%d", state.gil.vitality, state.gil.max_vitality), 0xFF60FF80) ; y = y + dy
            ui:draw_text(lx, y, string.format("Mat: %d", state.mattock_uses), 0xFFE0E0FF) ; y = y + dy
            ui:draw_text(lx, y, string.format("Tmr: %03d", state.frame_cnt), 0xFFE0E0FF) ; y = y + dy
            ui:draw_text(lx, y, string.format("TIME:%04X0", state.time_val), 0xFFFFC080) ; y = y + dy * 1.2
            ui:draw_text(lx, y, "Key: " .. (state.key.collected and "GOT" or "Find"),
                state.key.collected and 0xFF40FF60 or 0xFFFFE800) ; y = y + dy
            ui:draw_text(lx, y, "Door:" .. (state.door.open and "OPEN" or "Lock"),
                state.door.open and 0xFF40FF60 or 0xFFFF8840) ; y = y + dy
            ui:draw_text(lx, y, "Swd: " .. (state.gil.sword_active and "OUT" or "In"),
                state.gil.sword_active and 0xFF40FFFF or 0xFFB0B0B0) ; y = y + dy
            ui:draw_text(lx, y, "Shd: " .. (state.gil.shield_active and "GUARD" or "--"),
                state.gil.shield_active and 0xFF60A0FF or 0xFFB0B0B0) ; y = y + dy * 1.2
            local inv = state.inv
            ui:draw_text(lx, y, "-- GEAR --", 0xFF40FFFF) ; y = y + dy
            ui:draw_text(lx, y, string.format("Sw%d Sh%d Ar%d Hm%d", inv.sword, inv.shield, inv.armor, inv.helmet), 0xFFCCCCCC) ; y = y + dy
            ui:draw_text(lx, y, string.format("Mt%d Cn%d Nk%d Rg%d", inv.mattock, inv.candle, inv.necklace, inv.ring), 0xFFCCCCCC) ; y = y + dy * 1.2
            ui:draw_text(lx, y, string.format("-- ENEMIES %d --", state.enemy_total), 0xFF40FFFF) ; y = y + dy
            for _, e in ipairs(state.enemies) do
                ui:draw_text(lx, y, string.format("%-14s%d", e.name, e.n), 0xFFFF9090) ; y = y + dy * 0.9
            end

            -- RIGHT MARGIN: 60-Floor Treasure Guide + Compact Layer Toggles
            local rx0, rx1 = gx1 + 0.008, 0.992
            ui:draw_box(rx0, 0.015, rx1, 0.72, 0xFF406080, 0xD80A0C12)
            local rx = rx0 + 0.008
            y = 0.030
            ui:draw_text(rx, y, "TREASURE", 0xFF40FFFF) ; y = y + dy * 1.1
            if tinfo then
                ui:draw_text(rx, y, string.format("[%s]", tinfo.tag), tag_color(tinfo.tag)) ; y = y + dy * 0.9
                ui:draw_text(rx, y, tinfo.item, tag_color(tinfo.tag)) ; y = y + dy
                -- Word-wrap hint to fit 4:3 margin (~18 chars/line)
                local line = ""
                for word in tinfo.hint:gmatch("%S+") do
                    if #line + #word + 1 > 18 and #line > 0 then
                        ui:draw_text(rx, y, line, 0xFFFFFFFF) ; y = y + dy * 0.9
                        line = word
                    else
                        line = (#line > 0) and (line .. " " .. word) or word
                    end
                end
                if #line > 0 then
                    ui:draw_text(rx, y, line, 0xFFFFFFFF) ; y = y + dy
                end
                if tinfo.progress ~= "" then
                    ui:draw_text(rx, y, ">" .. tinfo.progress, status_color(tinfo.status)) ; y = y + dy
                end
            end
            y = y + dy * 0.4
            ui:draw_text(rx, y, "-- KEYS --", 0xFF40FFFF) ; y = y + dy
            local function row(k, name, on)
                ui:draw_text(rx, y, string.format("[%s] %-7s %s", k, name, on and "ON" or "--"),
                    on and 0xFF80FF80 or 0xFF808080)
                y = y + dy * 0.9
            end
            row("H", "Hitbox",  cfg.hitboxes)
            row("J", "Hazard",  cfg.hazards)
            row("K", "Objects", cfg.indicators)
            row("L", "HP Bars", cfg.hp_bars)
            row("U", "Guide",   cfg.treasure_ui)
            row("G", "4:3 HUD", true)
            row("O", "Master",  cfg.enabled)
            return
        end

        -- MODE A: COMPACT INSIDE HUD (strictly inside native 224x288 blackspace: top-right 2UP + bottom-center)
        -- Top-right blackspace: py=0..16 (0.000..0.056), px=154..223 (0.688..0.996), right-aligned
        local bx0 = gx0 + gw * 0.688
        local bx1 = gx1 - gw * 0.004
        local by0 = gy0 + gh * 0.000
        local by1 = gy0 + gh * 0.056
        ui:draw_box(bx0, by0, bx1, by1, 0x00000000, 0xFF000000)
        ui:draw_text(bx0 + gw * 0.01, by0 + gh * 0.002, string.format("%13s", string.format("V%d M%d E%d", state.gil.vitality, state.mattock_uses, state.enemy_total)), 0xFFFFFFFF)
        ui:draw_text(bx0 + gw * 0.01, by0 + gh * 0.028, string.format("%13s", string.format("Tmr:%03d F%02d", state.frame_cnt, state.floor)), 0xFFE0E0FF)

        -- Bottom purple stone border (py=256..271 -> 0.888..0.942): zero maze overlap & never covers late-game items
        if cfg.treasure_ui and tinfo and tinfo.status ~= "NONE" then
            local ty0 = gy0 + gh * 0.888
            local ty1 = gy0 + gh * 0.942
            ui:draw_box(gx0 + gw * 0.01, ty0, gx1 - gw * 0.01, ty1, 0xB0406080, 0xE0080A10)
            local msg = string.format("F%02d [%s] %s: %s", state.floor, tinfo.tag, tinfo.item,
                (tinfo.progress ~= "") and tinfo.progress or tinfo.hint)
            ui:draw_text(gx0 + gw * 0.025, ty0 + gh * 0.012, msg, status_color(tinfo.status))
        end
    end

    -- Edge-triggered hotkey helper (safe keys that don't collide with MAME defaults)
    local key_codes = {}
    local function get_code(token)
        if not key_codes[token] then
            key_codes[token] = inp:code_from_token(token)
        end
        return key_codes[token]
    end

    function plat.poll_hotkeys(cfg)
        if inp:code_pressed_once(get_code("KEYCODE_O")) then cfg.enabled     = not cfg.enabled end
        if inp:code_pressed_once(get_code("KEYCODE_H")) then cfg.hitboxes    = not cfg.hitboxes end
        if inp:code_pressed_once(get_code("KEYCODE_J")) then cfg.hazards     = not cfg.hazards end
        if inp:code_pressed_once(get_code("KEYCODE_K")) then cfg.indicators  = not cfg.indicators end
        if inp:code_pressed_once(get_code("KEYCODE_L")) then cfg.hp_bars     = not cfg.hp_bars end
        if inp:code_pressed_once(get_code("KEYCODE_U")) then cfg.treasure_ui = not cfg.treasure_ui end
        if inp:code_pressed_once(get_code("KEYCODE_G")) then
            cfg.panel_mode = (cfg.panel_mode == "inside") and "side" or "inside"
        end
    end

    return plat
end

return M
