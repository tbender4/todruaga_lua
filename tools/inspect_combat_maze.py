"""Inspect Gil's combat/mattock/hitbox routines ($A7D0-$A9D0, $80E0-$81B0, $B880-$B9D0) and maze array."""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
with open(os.path.join(ROOT, "disasm", "todruaga_main.asm"), "r", encoding="utf-8") as f:
    lines = f.readlines()

def show(title, lo, hi):
    print(f"\n=== {title} (${lo:04X}-${hi:04X}) ===")
    for l in lines:
        if len(l) >= 5 and l[4] == ':':
            a = int(l[:4], 16)
            if lo <= a <= hi:
                print(l.rstrip())

# 1. Sprite X/Y conversion ($A590-$A5BB)
show("SPRITE COORD CONV ($A590-$A5BB)", 0xA590, 0xA5BB)

# 2. Mattock & wall-break ($A7D5-$A860 & $A955-$A9CC)
show("GIL/MATTOCK ($A7D5-$A840)", 0xA7D5, 0xA840)

# 3. Combat / Hitbox check ($80E5-$8185 — refs $15E0, $15E1, $15E8, $15EC, $15EF!)
show("COLLISION/HITBOX SAMPLE ($80E5-$8180)", 0x80E5, 0x8180)

# 4. Knight/Enemy damage to Gil ($B888-$B900 & $B1D4-$B260)
show("ENEMY COMBAT ($B888-$B8E5)", 0xB888, 0xB8E5)
show("SLIME/ENEMY COLLISION ($B1D4-$B255)", 0xB1D4, 0xB255)
