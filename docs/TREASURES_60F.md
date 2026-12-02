# Tower of Druaga (New Ver.) — Complete 60-Floor Treasure Guide

Cross-referenced against ROM jump table `$83A1` (`$EDE5–$FA10`) and item reward table `$84AC`.
Priority tags: **[KEY]** = essential/strongly recommended for 60F clear, **[OPT]** = helpful optional, **[AVOID]** = cursed/harmful (skip!).

| Fl | ROM Fn | Item | Tag | Spawn Condition (Arcade New Ver.) |
| :-: | :---: | :--- | :-: | :--- |
| 01 | `$EDE5` | Copper Mattock | **[KEY]** | Kill 3 Green Slimes (`$2100..$21E0`) |
| 02 | `$EE0B` | Jet Boots | **[KEY]** | Kill 2 Black Slimes (`$21A5/$21C5/$21E5`) |
| 03 | `$EE38` | Potion of Healing | **[OPT]** | Kill the Blue Knight (`$2185 == 0`) |
| 04 | `$EE50` | Chime | **[OPT]** | Walk over the closed Door tile before opening it (`$1022 == 0`) |
| 05 | `$EE75` | White Sword | **[KEY]** | Block 3 Magician spells with shield (`$1028 == 3`) |
| 06 | `$EE8C` | Candle | **[KEY]** | Touch top wall (`Y = 0`) and move away |
| 07 | `$EEB1` | Silver Mattock | **[KEY]** | Break your Copper Mattock (`$171F -> 0`) |
| 08 | `$EED6` | Potion of Power | **[OPT]** | Draw sword when NOT on chest's row or column |
| 09 | `$EEFA` | Potion of Energy Drain | **[AVOID]** | Walk across top row cells `X=$00C0` & `X=$00D8` (`$1028 == 3`) |
| 10 | `$EF37` | Gauntlet | **[KEY]** | Block a Red Slime's spell with shield (`$1028 != 0`) |
| 11 | `$EF4B` | Candle | **[OPT]** | Touch bottom wall (`Y = $C0`) and move away |
| 12 | `$EF74` | Armor | **[OPT]** | Let a Druid (`$2160`/`$2180`) appear on bottom row (`Y = $C0`) |
| 13 | `$EF9B` | Red Line Shield | **[KEY]** | Pass through closed Door while enemies remain, then kill all enemies |
| 14 | `$EFE4` | Dragon Pot | **[OPT]** | Wait until TIME reaches `5000` (`$0500`) |
| 15 | `$EFFB` | Green Necklace | **[OPT]** | Cross through the Green Knight (`$2140`) while not swinging |
| 16 | `$F026` | Permanent Candle | **[KEY]** | Touch both left (`X=$0198`) and right (`X=0`) outer walls |
| 17 | `$F05A` | Potion of Death | **[AVOID]** | Cross a Ghost (`$2160..`) 3 times |
| 18 | `$F070` | Dragon Slayer | **[KEY]** | Do NOT break any wall for ~10s until all outer walls are untouched (wait near start / don't touch walls) |
| 19 | `$F0C6` | Book of Light | **[OPT]** | Open the Door (after getting Key) |
| 20 | `$F0F4` | Potion of Power | **[OPT]** | Open the Door without killing any enemies |
| 21 | `$F124` | Green Ring | **[OPT]** | Stand still without moving for ~10s |
| 22 | `$F159` | Potion of Energy Drain | **[AVOID]** | Push joystick Left/Right/Up/Down pattern (avoid!) |
| 23 | `$F1F8` | Bible (Book of Light) | **[OPT]** | Kill a Wizard while not facing it / specific wizard kill |
| 24 | `$F221` | Balance | **[OPT]** | Swing sword at Gil's starting position |
| 25 | `$F248` | *(No Treasure)* | — | No chest on Floor 25 |
| 26 | `$F24C` | Hyper Gauntlet | **[KEY]** | Touch all 4 outer walls (or collect Key without killing Knights) |
| 27 | `$F285` | Red Necklace | **[KEY]** | Kill both Red Slimes (fireproof!) |
| 28 | `$F2B6` | Book of Gate Detect | **[KEY]** | Push Up/Down/Left/Right with sword out / touch walls (reveals invisible Doors F29+) |
| 29 | `$F2E4` | Gold Mattock | **[KEY]** | Break Silver Mattock / specific wall break (infinite wall breaks!) |
| 30 | `$F35E` | Potion of Unlock | **[OPT]** | Pass through specific row/column tiles |
| 31 | `$F3A9` | Pearl | **[KEY]** | Stand still / push Up on start (calms Dragons!) |
| 32 | `$F3BF` | Balance | **[OPT]** | Swing sword while facing a wall / specific timing |
| 33 | `$F402` | Blue Line Shield | **[KEY]** | Walk along the outer perimeter / touch walls |
| 34 | `$F42B` | Book of Key Detect | **[KEY]** | Kill the Dark/Silver Knight (reveals invisible Keys F35+) |
| 35 | `$F43F` | Potion of Energy Drain | **[AVOID]** | Kill Mirror Knight / specific trigger (avoid!) |
| 36 | `$F47E` | Balance | **[KEY]** | Touch Red/Blue Will-o'-Wisp (with Ring) |
| 37 | `$F492` | Hyper Helmet | **[KEY]** | Walk over specific tiles / kill Hyper Knight (doubles Vitality to 96!) |
| 38 | `$F4D0` | Green Crystal Rod | **[KEY]** | Cast/block Wizard spell (`$1028`) |
| 39 | `$F4E4` | Red Ring | **[OPT]** | Walk across top/bottom rows |
| 40 | `$F554` | Potion of Cure | **[OPT]** | Let Dragon/Quox breathe fire / survive |
| 41 | `$F5B6` | Potion of Power | **[OPT]** | Kill Quox (Dragon) |
| 42 | `$F5CA` | Balance | **[OPT]** | Walk to specific coordinates |
| 43 | `$F626` | Potion of Energy Drain | **[AVOID]** | Avoid! |
| 44 | `$F6AE` | Balance | **[OPT]** | Kill specific enemies in order |
| 45 | `$F70C` | Excalibur / Sword | **[KEY]** | Kill enemies in exact order (Red/Blue/Hyper Knights) |
| 46 | `$F77F` | Blue Necklace | **[KEY]** | Pass through top/bottom/outer walls |
| 47 | `$F816` | Potion of Death | **[AVOID]** | Avoid! |
| 48 | `$F830` | Red Crystal Rod | **[KEY]** | Walk through closed Door / kill specific enemies |
| 49 | `$F887` | Potion of Energy Drain | **[AVOID]** | Avoid! |
| 50 | `$F8CA` | Potion of Unlock | **[OPT]** | Kill specific Knights |
| 51 | `$F905` | Balance | **[OPT]** | Move in specific pattern |
| 52 | `$F94A` | Hyper Armor | **[KEY]** | Break 4 walls with Gold Mattock (survive lethal spells at 1 HP!) |
| 53 | `$F965` | Potion of Death | **[AVOID]** | Avoid! |
| 54 | `$F98A` | Blue Ring | **[KEY]** | Touch all 4 corners / specific tiles |
| 55 | `$F248` | *(No Treasure)* | — | No chest on Floor 55 |
| 56 | `$F9AF` | *(Special / Trap)* | **[OPT]** | Special endgame condition |
| 57 | `$F9C3` | Ruby Mace | **[KEY]** | Defeat Succubus with sword drawn (required to hurt Druaga!) |
| 58 | `$F9DC` | Blue Crystal Rod | **[KEY]** | Defeat Dark/Mirror Knights in order |
| 59 | `$F248` | *(No Treasure — Druaga)* | — | Defeat Druaga with Ruby Mace + Excalibur |
| 60 | `$F248` | *(No Treasure — Ishtar)* | — | Place Green/Red/Blue Crystal Rods to rescue Ki! |
