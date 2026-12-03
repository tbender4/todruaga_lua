# Tower of Druaga (`todruaga`) Lua HUD & Bot

Lua scripts for **The Tower of Druaga (New Ver.)** on MAME and BizHawk.

---

## 1. Learning HUD (`lua/todruaga_hud.lua` / `lua/todruaga_bizhawk.lua`)

Built for learning the game's hidden mechanics and 60-floor treasure conditions.

| Native 3:4 (`inside` mode) | 4:3 Side-Panel (`side` mode, press `G`) |
| :---: | :---: |
| ![Compact inside HUD](assets/hud.png) | ![4:3 side-panel HUD](assets/hud_4x3.png) |

What it draws:
- **Hitboxes:** Gil body, active sword, shield guard box by shield tier, enemies, spells, and invisible Ghosts.
- **Hazard timers:** Dragon/Quox fire-breath 32-frame warmup bars, faint spell lanes showing where each caster (Mages, Wizards, Druids, Sorcerers, their Ghosts, casting Slimes, Druaga) is facing and would shoot, Sorcerer fire-pillar countdown bars, Wizard/Druid/Mage/Sorcerer teleport bars, and a white wizard cast clock above Gil (every visible wizard casts when the 0-255 timer wraps to 0).
- **Key / Door / Chest indicators:** Spawn-tile box (`□`, turns gold when spawned), highlights for invisible Doors (F29+) and Keys (F35+), and color-coded screen-edge ticks when off-screen.
- **Status & 60F Treasure Guide:** `V`itality / `M`attock / `E`nemies left and the 0-255 timer in the top-right, and a 1-line floor treasure tracker on the bottom purple border. Press **`G`** in a 4:3 (or wider) MAME window to use the left/right side margins instead: status, gear and hotkeys on the left; treasure guide, enemies left by type and a live minimap on the right. The minimap draws the whole floor's maze, the part on screen, Gil, Key, Door, chest, enemies, and the exact spots the F30/F53/F54/F58 treasures need (also boxed in cyan on the playfield).

### Running the HUD

**MAME:**
```powershell
mame todruaga -autoboot_script lua/todruaga_hud.lua
```

**BizHawk:**
1. Load `todruaga.zip`.
2. `Tools -> Lua Console -> Script -> Open Script -> lua/todruaga_bizhawk.lua` (opens the same playfield overlay plus a WinForms side window with checkboxes and live readouts).
3. Tick **BOT AUTO-PLAY** in that window to let the bot play; untick it to take over.

### MAME Hotkeys

Toggles survive a machine reset (`F3`).

| Key | Action |
| :-: | :--- |
| `O` | Master HUD on/off |
| `G` | Toggle compact inside HUD vs 4:3 side-panel mode |
| `H` | Hitboxes |
| `J` | Hazard timers & fire lanes |
| `K` | Key / Door / Chest indicators |
| `L` | Overhead HP / Vitality bars |
| `U` | Floor treasure guide |
| `M` | Music (BGM) on/off; sound effects stay on |

---

## 2. Human-Viable Bot (`lua/todruaga_bot.lua`)

Work-in-progress auto-play script built on the same RAM/maze core. Uses hazard-aware A* pathfinding over the live 18×9 maze and corridor-aligned movement so playthroughs are readable to study rather than TAS-style manipulation. Runs with the full HUD enabled.

| Native 3:4 | 4:3 Side-Panel |
| :---: | :---: |
| ![Bot on F12 in 3:4](assets/bot.png) | ![Bot on F12 in 4:3](assets/bot_4x3.png) |

**MAME:**
```powershell
mame todruaga -autoboot_script lua/todruaga_bot.lua
```

Press **`B`** at any time to toggle auto-play on/off and take over manually.

### What it plays like

It presses only what a person could: no frame-perfect tricks, no RNG manipulation. It does read the game's RAM, so it knows things a player has to learn or guess (enemy timers, which Druaga piece is real).

- **Fights only what it can win.** Slimes kill on contact before the sword is checked, so it waits for them to hop into sword reach. It won't trade blows with a Lizard Man it can't outlast.
- **Shield first near casters.** A sword draw leaves Gil without a front shield for about a second, so on mage floors it draws late and turns into incoming spells.
- **Watches the clock.** Each floor has about 67 seconds before unkillable wisps appear. It drops a treasure hunt when there is no longer time for the treasure, the Key and the Door.
- **Goes for treasures.** Floor-by-floor logic for the treasure conditions it can handle (taken on 19 of 56 treasure floors so far), decoded from the ROM. Each rule's ROM address is in a comment next to it.

### How well

| Test | Result |
| :--- | :--- |
| Whole game from F1, 16 seeds | best floor F5–F15, average F7.8 |
| Single-floor test (gear given), 8 seeds × 60 floors | 312 / 480 cleared |
| F60 ending (Ki rescue), 8 seeds | 8 / 8 |

Not solved yet: F59 Druaga (0 / 8), and the Lizard Man fights on F45 and F57 that the Excalibur and Ruby Mace depend on.

### Testing

Set `MAME` to your mame.exe first, e.g. `export MAME=/c/mame/mame.exe`. For the one-run commands, add `-rompath <dir with todruaga.zip> -video none -sound none -nothrottle` to run headless at full speed.

```bash
tools/bot_floors.sh 1 60              # each floor once, results in floor order
SEEDS=8 tools/bot_floors.sh 1 60      # 8 runs per floor with different RNG
FLOOR=6 DELAY=35 TRACE=2700-2784 "$MAME" todruaga -autoboot_script tools/bot_floor_test.lua   # one run, per-frame trace
FULL=1 DELAY=0 "$MAME" todruaga -autoboot_script tools/bot_floor_test.lua                      # whole game, logs each death
```

Each run prints one `RESULT` line: how it ended (`CLEAR`, `DEATH`, `TIMEOUT`, `STALL`; `GAMEOVER` with `FULL=1`), whether the treasure was taken, and the bot's goals in order.

---

## Repo Layout

- `lua/core/`: Shared RAM snapshot, Video RAM maze reader, 60-floor treasure tracker, overlay renderer, and bot engine.
- `lua/platform/`: Thin MAME and BizHawk adapters.
- `docs/`: Verified 6809 [RAM map](docs/RAM_MAP.md), [mechanics](docs/MECHANICS.md), and [60-floor treasure table](docs/TREASURES_60F.md).
- `disasm/` & `tools/`: 6809 disassembler and MAME verification/capture helpers.
