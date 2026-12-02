"""Inspect maze wall check ($A350), central hitbox/collision ($AE02, $BC18), and Knight/Dragon HP & timers."""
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

show("MAZE WALL CHECK ($A350-$A3B0)", 0xA350, 0xA3B0)
show("END OF A5BC -> $AE02 ($AE02-$AE75)", 0xAE02, 0xAE75)
show("COLLISION / HITBOX ($BC18-$BC6C)", 0xBC18, 0xBC6C)
show("KNIGHT COMBAT ($BC6D-$BD00)", 0xBC6D, 0xBD00)
show("QUOX / DRAGON FIRE ($BF59-$C040)", 0xBF59, 0xC040)
