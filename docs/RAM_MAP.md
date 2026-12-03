# Tower of Druaga (`todruaga`) — Verified 6809 RAM Map

All addresses verified against `disasm/todruaga_main.asm` and live MAME 0.289 execution.

## 1. Global System & Floor State (`$1000–$10FF`)

| Address | Size | Name | Description |
| :--- | :---: | :--- | :--- |
| `$1000` | u8 | `vblank_cnt` | Incremented every VBlank IRQ (`$FC7F`) |
| `$1001` | u8 | `frame_cnt` | Global frame counter (`$FC7C`), wraps 255→0. Every visible Mage/Sorcerer/Druid/Wizard casts on the frame it hits `0` and flickers for `0..15` (`$B0A8`) |
| `$1008` | u8 | `scroll_x` | Horizontal maze scroll register (`$00..$F0`; decreases moving right) |
| `$1012` | u8 | `p1_input` | Raw P1 joystick bits (`01`=Up, `02`=Right, `04`=Down, `08`=Left) |
| `$1013` | u8 | `p1_dir` | Last P1 direction (`00`=Up, `01`=Right, `02`=Down, `03`=Left) |
| `$1016` | u8 | `in_game` | Nonzero when a game is active |
| `$1017` | u8 | `floor_active` | Nonzero while floor gameplay is running (0 during transitions/death) |
| `$101B` | u8 | `time_hi` | Floor TIME high byte (BCD/hex, e.g. `$0500` = 5000 on F14) |
| `$101C` | u8 | `time_lo` | Floor TIME low byte |
| `$101E` | u8 | `game_cfg` | Nonzero (1..9) during a game; NOT the lives counter (never decremented) |
| `$1020` | u8 | `floor_clear` | Nonzero when floor is cleared / exiting door |
| `$1022` | u8 | `has_key` | Nonzero once Gil has picked up the Key (`$B75A`) |
| `$1023` | u8 | `door_open` | Nonzero once the floor's Door has been opened (`$B7DA`) |
| `$1024` | u8 | `start_timer` | One-shot floor-start countdown: set to `$80` (`$A836`), decremented to `0` and held (`$A922`); also gates the Chime treasure (`$B792`) |
| `$1025` | u8 | `gil_hit_flag` | Incremented when an active entity collides with Gil (`$AE1E`) |
| `$1027` | u8 | `chest_spawned` | Nonzero once the floor's Treasure Chest has appeared |
| `$1028` | u8 | `treasure_prog` | Per-floor treasure progress counter / bitmask (cleared at floor start) |
| `$1029` | u8 | `mattock_uses` | Remaining Mattock wall-break charges (`2` Copper, `2..4` Silver, `$FF` Gold/none) |
| `$1073` | u8 | `play_active` | Gameplay active flag (gates treasure condition loop `$841C`) |
| `$1075` | u8 | `potion_cure_flag` | Potion of Cure / Mattock state helper |
| `$1076` | u8 | `boss_flag` | Set to `2` when Dragon/Quox or boss is active |
| `$107D` | u8 | `cond_active` | Set by `$FA38` when treasure condition evaluation is allowed |

## 2. Gil Struct (`$15D0–$15FF`, Coroutine `U = $15F0`)

| Address | Size | Name | Description |
| :--- | :---: | :--- | :--- |
| `$15D0` | u8 | `sword_y` | Active sword hitbox center Y (`$AF38`) |
| `$15D1..$15D2` | u16 BE | `sword_x` | Active sword hitbox center X (`$AF43`) |
| `$15D3` | u8 | `sword_active` | Nonzero when Gil's sword hitbox is active (`$AF33`) |
| `$15D4` | u8 | `shield_active` | Nonzero when Gil's shield can block spells (`$BC19`) |
| `$15D5` | u8 | `shield_dir` | Shield facing direction (`0..3`, `$BC3F`) |
| `$15E0` | u8 | `gil_y` | Gil world Y (`0..192`, step 24 per tile row; `0`=top, `$C0`=bottom) |
| `$15E1..$15E2` | u16 BE | `gil_x` | Gil world X (`0..408`, step 24 per tile col; decreases moving right) |
| `$15E8` | u8 | `gil_dir` | Gil facing direction (`0`=Up, `1`=Right, `2`=Down, `3`=Left) |
| `$15EC` | u8 | `gil_sword_state` | Sword drawn / swing state (`0`=sheathed, `1..6`=drawn/swinging) |
| `$15EF` | u8 | `gil_vitality` | Gil Vitality / HP (`48` = `$30` base, `96` = `$60` with Hyper Helmet) |

## 3. Floor Objects & Inventory (`$1700–$172F`)

| Address | Size | Name | Description |
| :--- | :---: | :--- | :--- |
| `$1703` | u8 | `lives` | Spare lives: `DEC` when a life is lost (`$DEFC`), `INC` on score extend (`$E131`); `0` = last life (`$DF50`) |
| `$1704` | u8 | `floor_idx` | Current floor index (`0..59` for Floors 1..60) |
| `$1707..$1708` | u16 BE | `chest_x` | Treasure Chest world X (known from frame 1 even before spawn) |
| `$1709` | u8 | `chest_y` | Treasure Chest world Y |
| `$170A..$170B` | u16 BE | `door_x` | Door world X (known even when invisible on F29+) |
| `$170C` | u8 | `door_y` | Door world Y |
| `$170D..$170E` | u16 BE | `key_x` | Key world X (known even when invisible on F35+) |
| `$170F` | u8 | `key_y` | Key world Y |
| `$1710` | u8 | `inv_boots` | `1` = Jet Boots |
| `$1711` | u8 | `inv_armor` | `1` = Armor (F12), `2` = Hyper Armor (F52) |
| `$1712` | u8 | `inv_helmet` | `1` = Hyper Helmet (F37, doubles Vitality to 96) |
| `$1713` | u8 | `inv_sword` | `0`=Short, `1`=White (F05), `2`=Dragon Slayer (F18), `3`=Excalibur |
| `$1714` | u8 | `inv_gauntlet` | `1` = Copper (F10), `2` = Hyper Gauntlet (F26) |
| `$1715` | u8 | `inv_shield` | `0`=Default, `1`=Red Line (F13), `2`=Blue Line (F33) |
| `$1716` | u8 | `inv_rod` | `1`=Green (F38), `2`=Red (F48), `3`=Blue Crystal Rod (F58) |
| `$1717` | u8 | `inv_potion` | Active potion effect (`1`=Heal, `2`=Unlock, `3`=Drain, `4`=Dragon Pot, `5`=Death, `6`=Cure, `7`=Power/etc.) |
| `$1718` | u8 | `inv_pearl` | `1` = Pearl (F31, slows/calms Dragons) |
| `$1719` | u8 | `inv_necklace` | `1`=Green (F15), `2`=Red (F27, fireproof), `3`=Blue (F46) |
| `$171A` | u8 | `inv_ring` | `1`=Green (F21), `2`=Red (F39), `3`=Blue (F54, protects vs Wisps) |
| `$171B` | u8 | `inv_book` | `1`=Light, `2`=Gate/Key, `3`=Gate Detect (F28), `4`=Key Detect (F34) |
| `$171C` | u8 | `inv_candle` | `1`=Candle (F06/F11), `2`=Permanent Candle (F16, reveals Ghosts) |
| `$171D` | u8 | `inv_chime` | `1` = Chime (F04) |
| `$171E` | u8 | `inv_balance` | `1` = Balance (F42), `2` = Ruby Mace (F57) |
| `$171F` | u8 | `inv_mattock` | `0`=None, `1`=Copper (F01), `2`=Silver (F07), `3`=Gold (F29) |

## 4. Entity Table (`$1F00–$1F7F` [4 slots], `$2000–$277F` [60 slots])

Each slot is **32 bytes (`$20`)**. In 6809 routines, register `X = base + $10`.
- `slot00` (`$1F00`): Treasure Chest (`type = $1F`)
- `slot04` (`$2000`): Door (`type = $1A`)
- `slot05` (`$2020`): Key (`type = $19`)
- `slot07..09` (`$2060..$20A0`): Gil sprite layers (Body, Armor/Shield, Sword)
- `slot12..63` (`$2100..$2760`): Enemies, Spells, Fire Pillars, Dragon Fire Breath

| Offset from `base` | Offset from `X` | Size | Field |
| :---: | :---: | :---: | :--- |
| `+$00` | `-16,X` | u8 | `world_y` (0..192) |
| `+$01..$02` | `-15,X` | u16 BE | `world_x` (0..408) |
| `+$03` | `-13,X` | u8 | `hit_gil` (set to 1 by `$AE02` on collision with Gil) |
| `+$04` | `-12,X` | u8 | `collidable` (nonzero = active hitbox against Gil) |
| `+$05` | `-11,X` | u8 | `entity_type` (`0`=empty, `$01..$06`=Wisps, `$07..$09`=Slimes, `$0A..$0B`=Spells/Slime-spells, `$0C`=Fire Pillar, `$0F`=Spell, `$13`=Ghost, `$15..$16`=Knights, `$17`=Dragon/Quox, `$18`=Fire Breath, `$19`=Key, `$1A`=Door, `$1B..$1C`=Knights/Druids/Mages, `$1F`=Chest) |
| `+$06` | `-10,X` | u8 | `timer` (AI/action timer; Fire Pillar countdown; Fire Breath 32-frame warmup) |
| `+$08` | `-8,X` | u8 | `dir` (`0`=Up, `1`=Right, `2`=Down, `3`=Left) |
| `+$0B` | `-5,X` | u8 | `subtype` (Slime/Ghost/Knight/Dragon tier) |
| `+$0C` | `-4,X` | u8 | `state` (animation/action state; `$0D` = swinging/attacking) |
| `+$0F` | `-1,X` | u8 | `hp` (Enemy Vitality: Ghost `24`, Blue Knight `48`, Green Dragon `48`, Silver Dragon `80`, Quox `112`) |
| `+$16..$1B` | `+6..+11,X` | 6B | Hardware sprite mirror copied to `$1F80/$2780/$1780` every IRQ (`+$1A`=code, `+$1B`=palette/visible) |
| `+$1D` | `+13,X` | u8 | Projected `screen_x_raw` |
| `+$1F` | `+15,X` | u8 | Projected `screen_y_raw` |
