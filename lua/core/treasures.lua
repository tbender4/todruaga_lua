-- lua/core/treasures.lua
-- Complete 60-floor treasure metadata & live RAM progress evaluator for todruaga (New Ver.)

local M = {}

-- tag: "KEY" (take it), "OPT" (optional), "AVOID" (don't bother: grab the Key and leave; the bot skips the chest),
-- "NONE" (no chest). Tags follow a player's route; the ones the ROM makes required to clear the game are
-- what Druaga's F59 check reads ($EA5F: Hyper Helmet 1, Hyper Armor 2, Hyper Gauntlet 2, Hyper Shield 2,
-- Excalibur 3, Blue Crystal Rod 3), the Ruby Mace ($E770), the two Books that show hidden Doors (F29+, $B815) and
-- Keys (F35+, $B778), the Book of Light and Bible that show the walls on F20-23 and F24-27 ($A102), and what those
-- need: the item a floor's condition checks first ($F24C, $F402, $F94A, $F070, $F830, $F9DC, $EEBC), the Lockpick for
-- F18's locked chest ($8341), Mattocks for F52's 4 wall breaks (Silver gets 2-4 a floor at random, $A800), and a Balance held when each Hyper item or
-- Excalibur is taken, or it ends up one level too high ($849F, $EB4A).
M.FLOORS = {
    [1]  = { item="Copper Mattock",      tag="KEY",   hint="Kill 3 Green Slimes" },
    [2]  = { item="Jet Boots",           tag="KEY",   hint="Kill 2 Black Slimes" },
    [3]  = { item="Potion of Healing",   tag="KEY",   hint="Kill the Blue Knight" },
    [4]  = { item="Chime",               tag="OPT",   hint="Walk over closed Door before Key" },
    [5]  = { item="White Sword",         tag="KEY",   hint="Block 3 Magician spells with shield" },
    [6]  = { item="Candle",              tag="KEY",   hint="Touch top wall, then move down" },
    [7]  = { item="Silver Mattock",      tag="KEY",   hint="Break your Copper Mattock" },
    [8]  = { item="Potion of Power",     tag="AVOID", hint="Don't bother: grab the Key and leave" }, -- chest: Draw sword off the chest's row & column; $EED6; +48 Vitality ($8465)
    [9]  = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! Grab the Key and leave" },
    [10] = { item="Gauntlet",            tag="KEY",   hint="Block a Red Slime spell with shield" },
    [11] = { item="Candle",              tag="KEY",   hint="Touch bottom wall, then move up" },
    [12] = { item="Armor",               tag="KEY",   hint="Let a Druid appear on bottom row" },
    [13] = { item="Red Line Shield",     tag="KEY",   hint="Touch closed Door, then kill all enemies" },
    [14] = { item="Dragon Pot",          tag="AVOID", hint="Don't bother: grab the Key and leave" }, -- chest: Wait for it: kills the first dragon you touch; $EFE4: $101B = $0500; $C9E4
    [15] = { item="Green Necklace",      tag="KEY",   hint="Pass Blue Knight while just starting to swing your sword" },
    [16] = { item="Permanent Candle",    tag="KEY",   hint="Touch both left & right outer walls" },
    [17] = { item="Lockpick Potion",     tag="KEY",   hint="Allow Mage Ghosts to teleport five times" },
    [18] = { item="Dragon Slayer",       tag="KEY",   hint="Wait ~10s without touching outer walls" },
    [19] = { item="Book of Light",       tag="KEY",   hint="Open the Door and wait 1-3 seconds" },
    [20] = { item="Potion of Power",     tag="AVOID", hint="Don't bother: grab the Key and leave" }, -- chest: Open the Door without killing any enemy; $F0F4; +48 Vitality
    [21] = { item="Green Ring",          tag="KEY",   hint="Stand still for ~10s" },
    [22] = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! Grab the Key and leave" },
    [23] = { item="Bible",               tag="KEY",   hint="Kill all Wizards without killing Blue Slimes" },
    [24] = { item="Balance",             tag="KEY",   hint="Swing sword on start tile and let the animation complete" },
    [25] = { item="No Treasure",         tag="NONE",  hint="No chest on Floor 25" },
    [26] = { item="Hyper Gauntlet",      tag="KEY",   hint="Kill 1 Druid and get Key" },
    [27] = { item="Red Necklace",        tag="KEY",   hint="Walk over a Blue Will-O-Wisp" },
    [28] = { item="Book of Gate Detect", tag="KEY",   hint="Don't get the key right away on this floor. Overlap the door with your sword drawn." },
    [29] = { item="Gold Mattock",        tag="KEY",   hint="Break Silver Mattock" },
    [30] = { item="Lockpick Potion",     tag="KEY",   hint="Step onto point A or B and off again, 3 times",
             points={ {0x060, 0x18, "A"}, {0x160, 0x18, "B"} } }, -- $F35E: step on/off 3x (x low byte $60)
    [31] = { item="Pearl",               tag="KEY",   hint="Press Player 1 Start immediately" },
    [32] = { item="Balance",             tag="KEY",   hint="Swing sword twice in quick succession" },
    [33] = { item="Hyper Shield",        tag="KEY",   hint="Pass Silver Dragon" },
    [34] = { item="Book of Key Detect",  tag="KEY",   hint="Kill the Mirror Knights (similar to Floor 3)" },
    [35] = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! Grab the Key and leave" },
    [36] = { item="Balance",             tag="KEY",   hint="Pass through a flame from a Sorcerer" },
    [37] = { item="Hyper Helmet",        tag="KEY",   hint="Pass Red Roper" },
    [38] = { item="Green Crystal Rod",   tag="KEY",   hint="Block 1 Wizard Spell with your sword drawn" },
    [39] = { item="Red Ring",            tag="KEY",   hint="Enter the combo: Upx2 Downx5" },
    [40] = { item="Death Potion",        tag="AVOID", hint="AVOID! Grab the Key and leave" },
    [41] = { item="Cure Potion",         tag="AVOID", hint="Don't bother: grab the Key and leave" }, -- chest: Cancels F40's curse; $8458
    [42] = { item="Sapphire Mace",       tag="AVOID", hint="Don't bother: grab the Key and leave" }, -- chest: Druaga checks only the Ruby Mace; $E770
    [43] = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! Grab the Key and leave" },
    [44] = { item="Balance",             tag="KEY",   hint="Kill Druid, Mage, Sorcerer, Wizard in order" },
    [45] = { item="Excalibur",           tag="KEY",   hint="Kill Lizard Man, Hyper Knight, Mirror Knight, Blue Knight in order" },
    [46] = { item="Blue Necklace",       tag="KEY",   hint="Touch all four corners of the maze and return to the original place you touched" },
    [47] = { item="Lockpick Potion",     tag="AVOID", hint="Skip: only opens F49's Energy Drain chest" },
    [48] = { item="Red Crystal Rod",     tag="KEY",   hint="Touch all four corners of the maze" },
    [49] = { item="Energy Drain Pot",    tag="AVOID", hint="AVOID! Grab the Key and leave" },
    [50] = { item="Potion of Power",     tag="AVOID", hint="Don't bother: grab the Key and leave" }, -- chest: Touch all four outer walls; $F8CA; +48 Vitality
    [51] = { item="Balance",             tag="KEY",   hint="Hold one direction for 9-10 seconds" },
    [52] = { item="Hyper Armor",         tag="KEY",   hint="Break 4 walls with Gold Mattock" },
    [53] = { item="Lockpick Potion",     tag="KEY",   hint="Stand on Point A facing down",
             points={ {0x0C0, 0xA8, "A"} } }, -- $F965: on this spot facing down
    [54] = { item="Blue Ring",           tag="KEY",   hint="Face downwards at Point A",
             points={ {0x0C0, 0x18, "A"} } }, -- $F98A: on this spot facing down
    [55] = { item="No Treasure",         tag="NONE",  hint="No chest on Floor 55" },
    [56] = { item="Empty Chest",         tag="AVOID", hint="Skip: locked chest that gives nothing" }, -- $F9AF
    [57] = { item="Ruby Mace",           tag="KEY",   hint="Kill Lizard Man, pass through door without having key and kill Succubus" },
    [58] = { item="Blue Crystal Rod",    tag="KEY",   hint="Pass points A, B and C in order (any facing)",
             points={ {0x0C0, 0xA8, "A"}, {0x0C0, 0x18, "B"}, {0x0C0, 0x60, "C"} } }, -- $F9DC: in order, 2nd Rod held
    [59] = { item="Druaga Boss",         tag="NONE",  hint="Defeat Druaga" },
    [60] = { item="Ishtar / Ki",         tag="NONE",  hint="Sword sheathed: walk 1, then 2 & 3 facing down, then 4, 5, 6, then 7 facing down",
             points={ {0, 96, "1"}, {192, 168, "2"}, {192, 24, "3"}, {336, 96, "4"}, {408, 96, "5"}, {216, 96, "6"},
                      {192, 96, "7"} } }, -- ending $8060; 1 = slot $2120's spot, seen at (0,96) (bot_engine reads it live)
}

-- Returns { item, tag, hint, status, progress, points }
-- status: "NONE" | "ACTIVE" | "SPAWNED" | "GOT" | "FAILED"
function M.evaluate(state, read_u8)
    local fl = state.floor
    local info = M.FLOORS[fl] or { item="Unknown", tag="OPT",   hint="" }
    local res = {
        item     = info.item,
        tag      = info.tag,
        hint     = info.hint,
        status   = "ACTIVE",
        progress = "",
        points   = info.points, -- { {world_x, world_y, label}, ... } spots the condition needs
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
    elseif fl == 58 and state.inv.rod < 2 then
        res.status = "FAILED" -- $F9DC gives up on the floor without the 2nd Crystal Rod
        res.progress = "Needs 2nd Crystal Rod"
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
    elseif state.treasure_prog > 0 then
        res.progress = string.format("Progress: %d", state.treasure_prog)
    end

    return res
end

return M
