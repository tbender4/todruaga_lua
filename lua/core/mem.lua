-- lua/core/mem.lua
-- Emulator-agnostic RAM reader & frame-state snapshot for The Tower of Druaga (New Ver.) [todruaga]
-- All addresses verified against 6809 disassembly (disasm/todruaga_main.asm) & live MAME 0.289.

local M = {}

-- Max HP lookup by entity_type (and subtype for Dragons)
function M.get_max_hp(typ, subtype)
    if typ == 0x13 then return 24 end
    if typ == 0x15 or typ == 0x16 or typ == 0x1B or typ == 0x1C then return 48 end
    if typ == 0x17 then
        if subtype == 0 then return 48 end
        if subtype == 1 then return 80 end
        return 112
    end
    return 0
end

-- Shield half-size from $BC4D table (indexed by $1715)
M.SHIELD_HALF = { [0] = 10, [1] = 15, [2] = 19 }

local function u16_be(r, addr)
    return (r(addr) * 256) + r(addr + 1)
end

-- Per-floor latch for chest collected (ROM $8372 writes $1077 = $80 when Gil collects chest)
local latch_floor = -1
local latch_chest_got = false

-- Build a complete snapshot using `read_u8(addr)`
function M.snapshot(read_u8)
    local r = read_u8
    local floor_idx = r(0x1704)
    local lives_ok = (r(0x101E) >= 1 and r(0x101E) <= 9) and (r(0x15EF) <= 96)
    local in_game_now = (r(0x1016) == 1) and (floor_idx < 60) and lives_ok and (r(0x1008) <= 0xF0)
    local chest_spawned = r(0x1027) ~= 0
    if not in_game_now or floor_idx ~= latch_floor or not chest_spawned then
        latch_floor = in_game_now and floor_idx or -1
        latch_chest_got = false
    elseif r(0x1077) ~= 0 then
        latch_chest_got = true
    end
    local inv = {
        boots    = r(0x1710),
        armor    = r(0x1711),
        helmet   = r(0x1712),
        sword    = r(0x1713),
        gauntlet = r(0x1714),
        shield   = r(0x1715),
        rod      = r(0x1716),
        potion   = r(0x1717),
        pearl    = r(0x1718),
        necklace = r(0x1719),
        ring     = r(0x171A),
        book     = r(0x171B),
        candle   = r(0x171C),
        chime    = r(0x171D),
        balance  = r(0x171E),
        mattock  = r(0x171F),
    }

    local max_vit = (inv.helmet ~= 0) and 96 or 48
    local s = {
        frame_cnt      = r(0x1001),
        scroll_x       = r(0x1008),
        in_game        = in_game_now,
        floor_active   = in_game_now and (r(0x1017) == 1) and (r(0x1073) == 1),
        floor_clear    = r(0x1020) ~= 0,
        floor          = floor_idx + 1,
        time_val       = u16_be(r, 0x101B),
        lives          = r(0x101E),
        internal_timer = r(0x1024),
        treasure_prog  = r(0x1028),
        mattock_uses   = r(0x1029),
        inv            = inv,

        gil = {
            x             = u16_be(r, 0x15E1),
            y             = r(0x15E0),
            dir           = r(0x15E8),
            vitality      = r(0x15EF),
            max_vitality  = max_vit,
            sword_active  = r(0x15D3) ~= 0,
            sword_x       = u16_be(r, 0x15D1),
            sword_y       = r(0x15D0),
            shield_active = r(0x15D4) ~= 0,
            shield_half   = M.SHIELD_HALF[inv.shield] or 10,
        },

        chest = {
            x         = u16_be(r, 0x1707),
            y         = r(0x1709),
            spawned   = chest_spawned,
            collected = latch_chest_got,
            visible   = r(0x1F1B) ~= 0,
        },
        door = {
            x       = u16_be(r, 0x170A),
            y       = r(0x170C),
            open    = r(0x1023) ~= 0,
            visible = r(0x201B) ~= 0,
        },
        key = {
            x         = u16_be(r, 0x170D),
            y         = r(0x170F),
            collected = r(0x1022) ~= 0,
            visible   = r(0x203B) ~= 0,
        },

        entities = {},
    }

    -- Read active enemy / hazard slots ($2100..$2760, stride $20)
    for base = 0x2100, 0x2760, 0x20 do
        local typ = r(base + 0x05)
        if typ ~= 0 then
            local subtype = r(base + 0x0B)
            s.entities[#s.entities + 1] = {
                base       = base,
                type       = typ,
                x          = u16_be(r, base + 0x01),
                y          = r(base + 0x00),
                collidable = r(base + 0x04) ~= 0,
                timer      = r(base + 0x06),
                dir        = r(base + 0x08),
                hp         = r(base + 0x0F),
                max_hp     = M.get_max_hp(typ, subtype),
                spr_pal    = r(base + 0x1B),
            }
        end
    end

    return s
end

return M
