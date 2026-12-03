-- lua/platform/mame.lua
-- MAME 0.289 platform adapter for Tower of Druaga HUD & Bot.
-- Supports:
--   - Pixel-locked playfield drawing on `:screen` (rotated 90 deg CW: 288x224 -> 224x288)
--   - Crisp upright UI panels via `render.ui_container` in BOTH:
--       Mode A ("inside"): Compact HUD inside the 224x288 arcade frame (Video 1 style)
--       Mode B ("side"):   Optional widescreen side-panel gadget screen (left/right bezel margins)

local maze = require("lua.core.maze")
local ENEMY_NAMES = require("lua.core.mem").ENEMY_NAMES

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

    -- MAME reruns the autoboot script on every reset (F3) but keeps the old copy's frame callbacks running,
    -- and that copy no longer sees the hotkeys: only the newest copy may act. A hard reset also frees this
    -- machine (and frames run before the rerun), so a copy whose machine stopped must not touch it again.
    _G.DRUAGA_GEN = (_G.DRUAGA_GEN or 0) + 1
    local gen, stopped = _G.DRUAGA_GEN, false
    plat.stop_sub = emu.add_machine_stop_notifier(function() stopped = true end) -- kept: dropping it unsubscribes
    function plat.stale() return stopped or gen ~= _G.DRUAGA_GEN end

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
            return x0, 0.0, x0 + gw, 1.0, true, win_aspect -- has side margins!
        else
            return 0.0, 0.0, 1.0, 1.0, false, win_aspect
        end
    end

    -- Word-wrap text to lines that fit `width` (normalized). MAME's UI font averages ~0.45 of its line height
    -- (~0.03 of the window height) per character; measuring needs a live window, so estimate from that.
    local function split(text, max)
        local lines, line = {}, ""
        for word in text:gmatch("%S+") do
            if #line > 0 and #line + 1 + #word > max then
                lines[#lines + 1] = line
                line = word
            else
                line = (#line > 0) and (line .. " " .. word) or word
            end
        end
        if #line > 0 then lines[#lines + 1] = line end
        return lines
    end
    -- balance: same number of lines, but as even as possible (for the paged hint)
    local function wrap(text, width, win_aspect, balance)
        local max = math.max(8, math.floor(width * win_aspect / (0.45 * 0.03)))
        local lines = split(text, max)
        if balance and #lines > 1 then
            for m = math.ceil(#text / #lines), max do
                local even = split(text, m)
                if #even <= #lines then return even end
            end
        end
        return lines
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

    local hint_tick = 0 -- frames the bottom hint has been shown, for paging
    -- Render upright text HUD via MAME `ui_container` (Mode A: inside | Mode B: side-panel)
    function plat.draw_panels(state, cfg, tinfo)
        if not ui or not state.in_game then return end
        local gx0, gy0, gx1, gy1, has_sides, win_aspect = get_game_rect()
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
            ui:draw_text(lx, y, "-- KEYS --", 0xFF40FFFF) ; y = y + dy
            local function row(k, name, on)
                ui:draw_text(lx, y, string.format("[%s] %-7s %s", k, name, on and "ON" or "--"),
                    on and 0xFF80FF80 or 0xFF808080)
                y = y + dy * 0.9
            end
            row("H", "Hitbox",  cfg.hitboxes)
            row("J", "Hazard",  cfg.hazards)
            row("K", "Objects", cfg.indicators)
            row("L", "HP Bars", cfg.hp_bars)
            row("U", "Guide",   cfg.treasure_ui)
            row("M", "Music",   not cfg.bgm_off)
            row("G", "4:3 HUD", true)
            row("O", "Master",  cfg.enabled)

            -- RIGHT MARGIN: 60-Floor Treasure Guide + Compact Layer Toggles
            local rx0, rx1 = gx1 + 0.008, 0.992
            ui:draw_box(rx0, 0.015, rx1, 0.72, 0xFF406080, 0xD80A0C12)
            local rx = rx0 + 0.008
            y = 0.030
            ui:draw_text(rx, y, "TREASURE", 0xFF40FFFF) ; y = y + dy * 1.1
            if tinfo then
                ui:draw_text(rx, y, string.format("[%s]", tinfo.tag), tag_color(tinfo.tag)) ; y = y + dy * 0.9
                ui:draw_text(rx, y, tinfo.item, tag_color(tinfo.tag)) ; y = y + dy
                for _, line in ipairs(wrap(tinfo.hint, rx1 - rx - 0.008, win_aspect)) do
                    ui:draw_text(rx, y, line, 0xFFFFFFFF) ; y = y + dy * 0.9
                end
                y = y + dy * 0.1
                if tinfo.progress ~= "" then
                    ui:draw_text(rx, y, ">" .. tinfo.progress, status_color(tinfo.status)) ; y = y + dy
                end
            end
            y = y + dy * 0.4
            ui:draw_text(rx, y, string.format("-- ENEMIES %d --", state.enemy_total), 0xFF40FFFF) ; y = y + dy
            for _, e in ipairs(state.enemies) do
                ui:draw_text(rx, y, string.format("%-14s%d", e.name, e.n), 0xFFFF9090) ; y = y + dy * 0.9
            end

            -- MINIMAP: the live 18x9 maze from Video RAM, the visible window, and what to walk to
            local my = 0.74
            local cw = math.min((rx1 - rx0) / 18, (0.98 - my) / 9 / win_aspect) -- fit above the bottom edge
            local ch = cw * win_aspect -- square cells on screen
            local mx = rx0
            ui:draw_box(mx - 0.004, my - 0.004 * win_aspect, mx + 18 * cw + 0.004, my + 9 * ch + 0.004 * win_aspect, 0xFF406080, 0xE0401818)
            local function wx_to_x(wx) return mx + (17.5 - wx / 24) * cw end -- world x grows leftward
            local function wy_to_y(wy) return my + (wy / 24 + 0.5) * ch end
            local scroll = state.scroll_x -- shade the part of the maze on screen
            ui:draw_box(math.max(mx, wx_to_x(scroll + 195)), my, math.min(mx + 18 * cw, wx_to_x(scroll - 28)), my + 9 * ch,
                0xFFFFFFFF, 0x30FFFFFF)
            local wall = 0xFFA8A8D8
            for col = 0, 17 do
                local x = mx + (17 - col) * cw
                for r = 0, 8 do
                    local y0 = my + r * ch
                    local m = maze.cell_open_mask(plat.read_u8, col, r)
                    if m & 1 == 0 then ui:draw_line(x, y0, x + cw, y0, wall) end
                    if m & 4 == 0 then ui:draw_line(x, y0 + ch, x + cw, y0 + ch, wall) end
                    if m & 8 == 0 then ui:draw_line(x, y0, x, y0 + ch, wall) end
                    if m & 2 == 0 then ui:draw_line(x + cw, y0, x + cw, y0 + ch, wall) end
                end
            end
            local function dot(wx, wy, color, half)
                local x, y = wx_to_x(wx), wy_to_y(wy)
                ui:draw_box(x - cw * half, y - ch * half, x + cw * half, y + ch * half, color, color)
            end
            for _, e in ipairs(state.entities) do
                if ENEMY_NAMES[e.type] then dot(e.x, e.y, 0xFFFF4040, 0.2) end
            end
            if not state.door.open then dot(state.door.x, state.door.y, 0xFFFF7820, 0.3) end
            if not state.key.collected then dot(state.key.x, state.key.y, 0xFFFFE800, 0.3) end
            if tinfo and (tinfo.status == "ACTIVE" or tinfo.status == "SPAWNED") then
                dot(state.chest.x, state.chest.y, tinfo.tag == "AVOID" and 0xFFFF4040 or 0xFFFFD800, 0.25)
            end
            if tinfo and tinfo.points and tinfo.status == "ACTIVE" then
                for _, pt in ipairs(tinfo.points) do
                    local x, y = wx_to_x(pt[1]), wy_to_y(pt[2])
                    ui:draw_box(x - cw * 0.45, y - ch * 0.45, x + cw * 0.45, y + ch * 0.45, 0xFF40E0FF, 0x6040E0FF)
                    ui:draw_text(x + cw * 0.5, y - dy * 0.5, pt[3], 0xFF40E0FF)
                end
            end
            dot(state.gil.x, state.gil.y, 0xFF40FF60, 0.35)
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

        -- Bottom stone border (py=248..271 -> 0.861..0.942): below the maze, above the item row.
        -- Line 1: floor, tag, item, progress. Line 2: the hint, paging every 2s when it needs more than one line.
        if cfg.treasure_ui and tinfo and tinfo.status ~= "NONE" then
            local ty0 = gy0 + gh * 0.861
            local ty1 = gy0 + gh * 0.942
            local tx0, tx1 = gx0 + gw * 0.01, gx1 - gw * 0.01
            ui:draw_box(tx0, ty0, tx1, ty1, 0xB0406080, 0xE0080A10)
            local head = string.format("F%02d [%s] %s", state.floor, tinfo.tag, tinfo.item)
            if tinfo.progress ~= "" then head = head .. " > " .. tinfo.progress end
            local tx = tx0 + gw * 0.015
            ui:draw_text(tx, ty0 + gh * 0.005, head, status_color(tinfo.status))
            local pages = wrap(tinfo.hint, tx1 - tx - gw * 0.01 - 7 * 0.0135 / win_aspect, win_aspect, true) -- room for " (1/2)"
            hint_tick = hint_tick + 1
            local page = pages[math.floor(hint_tick / 120) % math.max(1, #pages) + 1]
            if page then
                if #pages > 1 then page = page .. string.format("  (%d/%d)", math.floor(hint_tick / 120) % #pages + 1, #pages) end
                ui:draw_text(tx, ty0 + gh * 0.042, page, 0xFFE0E0E0)
            end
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

    local bgm_saved = {}
    -- The boot self-test (first ~6s) writes and reads back the sound RAM ($D40E) and fills all RAM with $01,
    -- so $1016 can't tell it from play: leave the music flags alone that long after power-on or a reset
    local since_reset = 0
    plat.reset_sub = emu.add_machine_reset_notifier(function() since_reset = 0 end)
    function plat.poll_hotkeys(cfg)
        since_reset = since_reset + 1
        local playing = since_reset > 360 and mem:read_u8(0x1016) == 1
        if inp:code_pressed_once(get_code("KEYCODE_O")) then cfg.enabled     = not cfg.enabled end
        if inp:code_pressed_once(get_code("KEYCODE_H")) then cfg.hitboxes    = not cfg.hitboxes end
        if inp:code_pressed_once(get_code("KEYCODE_J")) then cfg.hazards     = not cfg.hazards end
        if inp:code_pressed_once(get_code("KEYCODE_K")) then cfg.indicators  = not cfg.indicators end
        if inp:code_pressed_once(get_code("KEYCODE_L")) then cfg.hp_bars     = not cfg.hp_bars end
        if inp:code_pressed_once(get_code("KEYCODE_U")) then cfg.treasure_ui = not cfg.treasure_ui end
        if inp:code_pressed_once(get_code("KEYCODE_G")) then
            cfg.panel_mode = (cfg.panel_mode == "inside") and "side" or "inside"
        end
        if inp:code_pressed_once(get_code("KEYCODE_M")) then
            cfg.bgm_off = not cfg.bgm_off
            if not cfg.bgm_off then
                -- resume the floor's music, but only mid-floor: the game clears these at death/floor end ($AD57, $AE2A)
                if playing and mem:read_u8(0x1017) == 1 then
                    for a, v in pairs(bgm_saved) do mem:write_u8(a, v) end
                end
                bgm_saved = {}
            end
        end
        -- $4044-$4047: the sound CPU loops music while these are set; sound effects use the other $4040-$405F
        -- flags. The game never reads them back, so clearing them only mutes.
        if cfg.bgm_off and playing then
            for a = 0x4044, 0x4047 do
                local v = mem:read_u8(a)
                if v ~= 0 then bgm_saved[a] = v ; mem:write_u8(a, 0) end
            end
        end
    end

    return plat
end

return M
