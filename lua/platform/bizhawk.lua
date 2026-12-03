-- lua/platform/bizhawk.lua
-- BizHawk (MAMEHawk core) platform adapter + native WinForms Side-Window Gadget Panel.
-- Reuses 100% of lua/core/* (mem, maze, treasures, hud_draw).

local M = {}

-- MAMEHawk splits the 6809 bus into domains named like "mc6809e : ram : 0x1000-0x27FF",
-- each addressed from 0. Map CPU addresses to (domain, offset) so the core reads $0000-$27FF directly.
local function map_ram_domains()
    local ranges = {}
    for _, d in pairs(memory.getmemorydomainlist()) do -- list may be 0-based
        local lo, hi = d:match(": ram : 0x(%x+)%-0x(%x+)")
        if lo then ranges[#ranges + 1] = { lo = tonumber(lo, 16), hi = tonumber(hi, 16), name = d } end
    end
    assert(#ranges > 0, "[Druaga BizHawk] no 'ram' memory domains found; is the MAME core running todruaga?")
    return ranges
end

function M.create(cfg)
    local ranges = map_ram_domains()

    -- Native WinForms Side-Window Gadget Panel
    local form = forms.newform(320, 524, "Tower of Druaga - Assist Gadget")
    local y = 10
    local function add_label(text, h)
        local lbl = forms.label(form, text, 12, y, 290, h or 20)
        y = y + (h or 20) + 2
        return lbl
    end

    local lbl_floor  = add_label("Floor: --", 22)
    local lbl_stats  = add_label("Vitality: --  |  Mattock: --  |  Timer: ---", 20)
    local lbl_time   = add_label("TIME: -----   |  Key: --  |  Door: --", 20)
    local lbl_combat = add_label("Sword: --     |  Shield: --", 20)
    local lbl_enemy  = add_label("Enemies: --", 52)
    y = y + 6
    add_label("--- FLOOR TREASURE GUIDE ---", 18)
    local lbl_t_item = add_label("Item: --", 20)
    local lbl_t_hint = add_label("Condition: --", 34)
    local lbl_t_prog = add_label("Status: --", 22)
    y = y + 8
    add_label("--- OVERLAY LAYERS ---", 18)

    local function add_chk(label, key)
        local chk = forms.checkbox(form, label, 14, y)
        forms.setproperty(chk, "Width", 260)
        forms.setproperty(chk, "Checked", cfg[key])
        y = y + 24
        return chk
    end

    local chk_master = add_chk("Overlay on", "enabled")
    local chk_hit    = add_chk("Hitboxes", "hitboxes")
    local chk_haz    = add_chk("Hazards + cast timer", "hazards")
    local chk_ind    = add_chk("Key / Door / Chest", "indicators")
    local chk_hp     = add_chk("HP bars", "hp_bars")
    y = y + 8
    local chk_bot    = add_chk("BOT AUTO-PLAY", "bot_active")

    event.onexit(function()
        if form then
            forms.destroy(form)
            form = nil
        end
    end)

    local plat = {
        form   = form,
    }

    function plat.read_u8(addr)
        for _, r in ipairs(ranges) do
            if addr >= r.lo and addr <= r.hi then return memory.read_u8(addr - r.lo, r.name) end
        end
        return 0
    end

    function plat.draw_pbox(px0, py0, px1, py1, line_argb, fill_argb)
        -- BizHawk paints the outline over the fill, so a transparent outline hides thin bars: use the fill instead
        local line = (line_argb and line_argb ~= 0) and line_argb or fill_argb or 0
        gui.drawBox(px0, py0, px1, py1, line, fill_argb or 0x00000000)
    end

    function plat.draw_pline(px0, py0, px1, py1, argb)
        gui.drawLine(px0, py0, px1, py1, argb)
    end

    -- Cache label strings so WinForms settext only fires when text actually changes
    local lbl_cache = {}
    local function set_lbl(lbl, text)
        if lbl_cache[lbl] ~= text then
            lbl_cache[lbl] = text
            forms.settext(lbl, text)
        end
    end

    function plat.sync_ui(state, tinfo)
        cfg.enabled    = forms.ischecked(chk_master)
        cfg.hitboxes   = forms.ischecked(chk_hit)
        cfg.hazards    = forms.ischecked(chk_haz)
        cfg.indicators = forms.ischecked(chk_ind)
        cfg.hp_bars    = forms.ischecked(chk_hp)
        cfg.bot_active = forms.ischecked(chk_bot)

        if not state.in_game then
            set_lbl(lbl_floor,  "Floor: (Title / Attract)")
            set_lbl(lbl_stats,  "Vitality: --  |  Mattock: --  |  Timer: ---")
            set_lbl(lbl_time,   "TIME: -----   |  Key: --  |  Door: --")
            set_lbl(lbl_combat, "Sword: --     |  Shield: --")
            set_lbl(lbl_enemy,  "Enemies: --")
            set_lbl(lbl_t_item, "Item: --")
            set_lbl(lbl_t_hint, "Condition: --")
            set_lbl(lbl_t_prog, "Status: --")
            return
        end

        set_lbl(lbl_floor, string.format("Floor %02d  |  Lives: %d", state.floor, state.lives))
        set_lbl(lbl_stats, string.format("Vitality: %d/%d  |  Mattock: %d  |  Timer: %03d",
            state.gil.vitality, state.gil.max_vitality, state.mattock_uses, state.frame_cnt))
        set_lbl(lbl_time, string.format("TIME: %04X0  |  Key: %s  |  Door: %s",
            state.time_val, state.key.collected and "GOT" or "No", state.door.open and "OPEN" or "Closed"))
        set_lbl(lbl_combat, string.format("Sword: %s  |  Shield: %s",
            state.gil.sword_active and "ACTIVE" or "Sheathed",
            state.gil.shield_active and "GUARD" or "--"))
        local parts = {}
        for _, e in ipairs(state.enemies) do parts[#parts + 1] = e.name .. " x" .. e.n end
        set_lbl(lbl_enemy, string.format("Enemies (%d): %s", state.enemy_total, table.concat(parts, ", ")))

        if tinfo then
            set_lbl(lbl_t_item, string.format("[%s] %s", tinfo.tag, tinfo.item))
            set_lbl(lbl_t_hint, tinfo.hint)
            set_lbl(lbl_t_prog, "Status: " .. ((tinfo.progress ~= "") and tinfo.progress or tinfo.status))
        end
    end

    return plat
end

return M
