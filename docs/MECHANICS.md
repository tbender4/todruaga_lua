# Tower of Druaga (`todruaga`) — ROM-Verified Game Mechanics

## 1. Maze & Coordinate System (`$A350`, `$A5BC`)

- The maze is **18 columns × 9 rows** (`col ∈ 0..17`, `row ∈ 0..8`).
- Each maze cell is **24 × 24 pixels** (3×3 hardware 8×8 characters).
  - `world_x = col * 24` (`0..408`, `$0000..$0198`) — **decreases** moving RIGHT on the vertical screen (`col = 0` is right edge, `col = 17` is left edge; we'll confirm left/right polarity in our live MAME projection test!).
  - `world_y = row * 24` (`0..192`, `$00..$C0`) — `0` = top row, `$C0` = bottom row.
- **Live Maze Walls in Video RAM (`$0063`)**:
  - For any cell center `(world_x, world_y)`:
    ```
    u = 0x0063 + ((world_x >> 3) * 32) + (world_y >> 3)
    ```
  - Open-passage checks (`mem[addr] == 0x60`):
    - Bit 0 (`0x01`): `mem[u - 1] == 0x60`
    - Bit 1 (`0x02`): `mem[u - 32] == 0x60`
    - Bit 2 (`0x04`): `mem[u + 1] == 0x60`
    - Bit 3 (`0x08`): `mem[u + 32] == 0x60`
  - Because walls are checked straight from Video RAM, Mattock wall-breaks are reflected immediately with zero extra tracking.

## 2. World-to-Screen Projection (`$A5BC–$A5E7`)

- `scroll = mem[$1008]`
- `screen_y_raw = (world_y + 0x1C) & 0xFF`
- `screen_x_raw = world_x - scroll + 0x2C` (16-bit signed; visible on the 224-px wide vertical screen when in range).
- Note: MAME's `:screen` is `288x224` unrotated (`ROT90`), so we map `(screen_x_raw, screen_y_raw)` through a single verified transform in `lua/platform/mame.lua` and `lua/platform/bizhawk.lua`.

## 3. Exact Hitboxes

| Interaction | Routine | Active Condition | Box Size (Center ± Half) |
| :--- | :---: | :--- | :--- |
| **Entity Body vs Gil** | `$AE02` | `ent.collidable != 0` | `14 × 14` px (`[-7, +6]` in X & Y) |
| **Gil Sword vs Entity** | `$AF32` | `$15D3 != 0` | `16 × 16` px (`[-8, +7]` in X & Y) around `($15D1:$15D2, $15D0)` |
| **Gil Shield vs Spell** | `$BC18` | `$15D4 != 0` & facing opposite spell | Default: `20 × 20` (`±10`), Red Line: `30 × 30` (`±15`), Blue Line: `38 × 38` (`±19`) |

## 4. Vitality & Combat Damage

- **Gil Vitality (`$15EF`)**: Starts at `48` (`$30`) every floor, or `96` (`$60`) with Hyper Helmet (`$1712 != 0`).
- **Knight / Dragon Melee**:
  - When touching an enemy (`hit_gil != 0`): if Gil's sword is sheathed (`$15EC == 0`), Vitality drops immediately to `1`; otherwise Vitality decrements by `1` per frame.
  - When Gil's sword hits (`$AF32` carry set) and P1 is inputting a direction (`$1012 != 0`), enemy HP (`base + $0F`) decrements by `1` (or `2` with Dragon Slayer `$1713 >= 2`, `3` with Excalibur).
- **Spells (`$B888`, `$B979`)**:
  - Blocked if `$BC18` returns 0 (shield up, facing spell, within shield box).
  - Otherwise lethal (`$15EF = 0`), except with Hyper Armor (`$1711 == 2`) when `Vitality > 1`, which survives at `Vitality = 1`.
- **Fire Pillars (`type 0x0C`, `$B1D4`)**:
  - Active countdown in `base + $06` (`128..255` frames, palette `$2D`), followed by `16` frames dying phase (palette `$2C`).
  - Red Necklace (`$1719 >= 2`) clears `collidable` (`base + $04 = 0`), making Gil fireproof.
- **Dragon / Quox Fire Breath (`type 0x18`, `$CD6C`)**:
  - Telegraphs for `32` frames (`base + $06` counts `$20 -> 0`) before projecting its multi-tile flame beam along `dir` (`base + $08`).
