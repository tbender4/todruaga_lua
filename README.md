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
- **Hazard timers:** Dragon/Quox fire-breath danger lanes + 32-frame warmup bars, Sorcerer fire-pillar countdown bars, and Wizard/Druid/Mage/Sorcerer cast/teleport bars.
- **Key / Door / Chest indicators:** Spawn-tile box (`□`, turns gold when spawned), highlights for invisible Doors (F29+) and Keys (F35+), and color-coded screen-edge ticks when off-screen.
- **Status & 60F Treasure Guide:** `Vitality / Mattock / Timer` in the top-right and a 1-line floor treasure tracker on the bottom purple border. Press **`G`** in a 4:3 (or wider) MAME window to use the left/right side margins instead.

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

| Key | Action |
| :-: | :--- |
| `O` | Master HUD on/off |
| `G` | Toggle compact inside HUD vs 4:3 side-panel mode |
| `H` | Hitboxes |
| `J` | Hazard timers & fire lanes |
| `K` | Key / Door / Chest indicators |
| `L` | Overhead HP / Vitality bars |
| `U` | Floor treasure guide |

---

## 2. Human-Viable Bot (`lua/todruaga_bot.lua`)

Work-in-progress auto-play script built on the same RAM/maze core. Uses hazard-aware A* pathfinding over the live 18×9 maze and corridor-aligned movement so playthroughs are readable to study rather than TAS-style manipulation. Runs with the full HUD enabled.

| Native 3:4 | 4:3 Side-Panel |
| :---: | :---: |
| ![Bot engaging Druid in 3:4](assets/bot.png) | ![Bot engaging Druid in 4:3](assets/bot_4x3.png) |

**MAME:**
```powershell
mame todruaga -autoboot_script lua/todruaga_bot.lua
```

Press **`B`** at any time to toggle auto-play on/off and take over manually.

---

## Repo Layout

- `lua/core/`: Shared RAM snapshot, Video RAM maze reader, 60-floor treasure tracker, overlay renderer, and bot engine.
- `lua/platform/`: Thin MAME and BizHawk adapters.
- `docs/`: Verified 6809 [RAM map](docs/RAM_MAP.md), [mechanics](docs/MECHANICS.md), and [60-floor treasure table](docs/TREASURES_60F.md).
- `disasm/` & `tools/`: 6809 disassembler and MAME verification/capture helpers.
