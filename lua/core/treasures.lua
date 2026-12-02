-- lua/core/treasures.lua
-- Complete 60-floor treasure metadata & live RAM progress evaluator for todruaga (New Ver.)

local M = {}

-- tag: "KEY" (essential), "OPT" (optional), "AVOID" (cursed/harmful), "NONE" (no chest)
M.FLOORS = {
    [1]  = { item="Copper Mattock",      tag="KEY",   hint="Kill 3 Green Slimes" },
    [2]  = { item="Jet Boots",           tag="KEY",   hint="Kill 2 Black Slimes" },
    [3]  = { item="Potion of Healing",   tag="OPT",   hint="Kill the Blue Knight" },
    [4]  = { item="Chime",               tag="OPT",   hint="Walk over closed Door before Key" },
    [5]  = { item="White Sword",         tag="KEY",   hint="Block 3 Magician spells with shield" },
    [6]  = { item="Candle",              tag="KEY",   hint="Touch top wall, then move away" },
    [7]  = { item="Silver Mattock",      tag="KEY",   hint="Break your Copper Mattock" },
    [8]  = { item="Potion of Power",     tag="OPT",   hint="Draw sword off chest's row & col" },
    [9]  = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! (Top row X=C0 & D8)" },
    [10] = { item="Gauntlet",            tag="KEY",   hint="Block a Red Slime spell with shield" },
    [11] = { item="Candle",              tag="OPT",   hint="Touch bottom wall, then move away" },
    [12] = { item="Armor",               tag="OPT",   hint="Let a Druid appear on bottom row" },
    [13] = { item="Red Line Shield",     tag="KEY",   hint="Touch closed Door, then kill all enemies" },
    [14] = { item="Dragon Pot",          tag="OPT",   hint="Wait until TIME reaches 5000" },
    [15] = { item="Green Necklace",      tag="OPT",   hint="Cross Green Knight without swinging" },
    [16] = { item="Permanent Candle",    tag="KEY",   hint="Touch both left & right outer walls" },
    [17] = { item="Potion of Death",     tag="AVOID", hint="AVOID! (Cross Ghost 3x)" },
    [18] = { item="Dragon Slayer",       tag="KEY",   hint="Wait ~10s without touching outer walls" },
    [19] = { item="Book of Light",       tag="OPT",   hint="Open the Door" },
    [20] = { item="Potion of Power",     tag="OPT",   hint="Open Door without killing enemies" },
    [21] = { item="Green Ring",          tag="OPT",   hint="Stand still ~10s" },
    [22] = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! (Cursed potion)" },
    [23] = { item="Bible",               tag="OPT",   hint="Kill Wizard with specific facing" },
    [24] = { item="Balance",             tag="OPT",   hint="Swing sword on start tile" },
    [25] = { item="No Treasure",         tag="NONE",  hint="No chest on Floor 25" },
    [26] = { item="Hyper Gauntlet",      tag="KEY",   hint="Touch all 4 outer walls" },
    [27] = { item="Red Necklace",        tag="KEY",   hint="Kill both Red Slimes (fireproof!)" },
    [28] = { item="Book of Gate Detect", tag="KEY",   hint="Reveals invisible Doors (F29+)" },
    [29] = { item="Gold Mattock",        tag="KEY",   hint="Break Silver Mattock (infinite breaks!)" },
    [30] = { item="Potion of Unlock",    tag="OPT",   hint="Walk required row/col pattern" },
    [31] = { item="Pearl",               tag="KEY",   hint="Calms Dragons (press Up/wait at start)" },
    [32] = { item="Balance",             tag="OPT",   hint="Swing sword facing wall" },
    [33] = { item="Blue Line Shield",    tag="KEY",   hint="Walk along outer walls" },
    [34] = { item="Book of Key Detect",  tag="KEY",   hint="Kill Dark/Silver Knight (F35+ Keys)" },
    [35] = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! (Cursed potion)" },
    [36] = { item="Balance",             tag="KEY",   hint="Touch Will-o'-Wisp with Ring" },
    [37] = { item="Hyper Helmet",        tag="KEY",   hint="Doubles Vitality to 96!" },
    [38] = { item="Green Crystal Rod",   tag="KEY",   hint="Required for 60F ending" },
    [39] = { item="Red Ring",            tag="OPT",   hint="Walk top & bottom rows" },
    [40] = { item="Potion of Cure",      tag="OPT",   hint="Survive Dragon fire" },
    [41] = { item="Potion of Power",     tag="OPT",   hint="Kill Quox" },
    [42] = { item="Balance",             tag="OPT",   hint="Reach target tile" },
    [43] = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! (Cursed potion)" },
    [44] = { item="Balance",             tag="OPT",   hint="Kill enemies in order" },
    [45] = { item="Excalibur",           tag="KEY",   hint="Kill Knights in exact order" },
    [46] = { item="Blue Necklace",       tag="KEY",   hint="Touch outer walls" },
    [47] = { item="Potion of Death",     tag="AVOID", hint="AVOID! (Instant death)" },
    [48] = { item="Red Crystal Rod",     tag="KEY",   hint="Required for 60F ending" },
    [49] = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! (Cursed potion)" },
    [50] = { item="Potion of Unlock",    tag="OPT",   hint="Kill target Knights" },
    [51] = { item="Balance",             tag="OPT",   hint="Follow movement pattern" },
    [52] = { item="Hyper Armor",         tag="KEY",   hint="Break 4 walls with Gold Mattock" },
    [53] = { item="Potion of Death",     tag="AVOID", hint="AVOID! (Instant death)" },
    [54] = { item="Blue Ring",           tag="KEY",   hint="Touch all 4 corners" },
    [55] = { item="No Treasure",         tag="NONE",  hint="No chest on Floor 55" },
    [56] = { item="Special",             tag="OPT",   hint="Endgame floor" },
    [57] = { item="Ruby Mace",           tag="KEY",   hint="Defeat Succubus with sword drawn" },
    [58] = { item="Blue Crystal Rod",    tag="KEY",   hint="Required for 60F ending" },
    [59] = { item="Druaga Boss",         tag="NONE",  hint="Defeat Druaga (Ruby Mace + Excalibur)" },
    [60] = { item="Ishtar / Ki",         tag="NONE",  hint="Place Green, Red, Blue Crystal Rods" },
}

-- Returns { item, tag, hint, status, progress }
-- status: "NONE" | "ACTIVE" | "SPAWNED" | "GOT" | "FAILED"
function M.evaluate(state, read_u8)
    local fl = state.floor
    local info = M.FLOORS[fl] or { item="Unknown", tag="OPT", hint="" }
    local res = {
        item     = info.item,
        tag      = info.tag,
        hint     = info.hint,
        status   = "ACTIVE",
        progress = "",
    }

    if info.tag == "NONE" then
        res.status = "NONE"
        return res
    end

    if state.chest.spawned then
        if state.chest.collected then
            res.status = "GOT"
            res.progress = "COLLECTED"
        else
            res.status = "SPAWNED"
            res.progress = "CHEST READY!"
        end
        return res
    end

    -- Per-floor exact ROM progress & lockout checks
    if fl == 1 then
        local dead = 0
        for base = 0x2100, 0x21E0, 0x20 do
            if read_u8(base + 5) == 0 then dead = dead + 1 end
        end
        res.progress = string.format("Slimes: %d/3", dead)
    elseif fl == 2 then
        local dead = 0
        for _, addr in ipairs({0x21A5, 0x21C5, 0x21E5}) do
            if read_u8(addr) == 0 then dead = dead + 1 end
        end
        res.progress = string.format("Black Slimes: %d/2", dead)
    elseif fl == 3 then
        local alive = read_u8(0x2185) ~= 0
        res.progress = alive and "Blue Knight: Alive" or "Blue Knight: Dead"
    elseif fl == 4 then
        -- ROM $EE5C checks TST $1022 (has_key), not door_open ($1023)
        if state.key.collected then
            res.status = "FAILED"
            res.progress = "LOCKED OUT (Key taken)"
        else
            res.progress = "Touch closed Door before Key"
        end
    elseif fl == 5 then
        res.progress = string.format("Blocked: %d/3", state.treasure_prog)
    elseif fl == 6 then
        res.progress = (state.gil.y == 0) and "At top wall -> leave!" or "Touch top wall"
    elseif fl == 7 then
        if state.inv.mattock == 0 then
            res.status = "FAILED"
            res.progress = "No Mattock"
        else
            res.progress = string.format("Uses left: %d", state.mattock_uses)
        end
    elseif fl == 8 then
        local off_r = (state.gil.y ~= state.chest.y)
        local off_c = (state.gil.x ~= state.chest.x)
        res.progress = (off_r and off_c) and "Safe! Draw sword" or "Move off chest row/col"
    elseif fl == 10 then
        res.progress = string.format("Blocked: %d/1", state.treasure_prog)
    elseif fl == 11 then
        res.progress = (state.gil.y == 0xC0) and "At bottom -> leave!" or "Touch bottom wall"
    elseif fl == 13 then
        local alive = 0
        for base = 0x2100, 0x21C0, 0x20 do
            if read_u8(base + 5) ~= 0 then alive = alive + 1 end
        end
        res.progress = string.format("Enemies left: %d", alive)
    elseif fl == 14 then
        res.progress = string.format("TIME: %04X -> 0500", state.time_val)
    elseif state.treasure_prog > 0 then
        res.progress = string.format("Progress: %d", state.treasure_prog)
    end

    return res
end

return M
