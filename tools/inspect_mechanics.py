"""Inspect world-to-screen ($A5BC), Gil struct ($15E0-$15FF), combat/hitboxes, and maze array."""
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

# 1. World-to-screen projection ($A5BC)
show("WORLD-TO-SCREEN ($A5BC)", 0xA5BC, 0xA615)

# 2. Check refs to $15E0-$15FF to map every byte of Gil's struct
print("\n=== GIL STRUCT ($15E0-$15FF) REFS ===")
for addr in range(0x15E0, 0x1600):
    sym = f"${addr:04X}"
    hits = [l.rstrip() for l in lines if sym in l]
    if hits:
        print(f"  {sym} ({len(hits)}): {hits[:3]}")

# 3. Check where Mattock uses ($1075?) and Mattock type ($171F) are used
print("\n=== MATTOCK REFS ($171F, $1075, $1076) ===")
for sym in ("$171F", "$1075", "$1076", "$1074"):
    hits = [l.rstrip() for l in lines if sym in l]
    print(f"  {sym} ({len(hits)}): {hits[:5]}")

# 4. Check where $101B / $101C / $101D (timers) are used
print("\n=== TIMER REFS ($101B, $101C, $101D, $1024, $1025) ===")
for sym in ("$101B", "$101C", "$101D", "$1024", "$1025"):
    hits = [l.rstrip() for l in lines if sym in l]
    print(f"  {sym} ({len(hits)}): {hits[:4]}")
