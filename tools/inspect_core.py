"""Inspect key subroutines in todruaga_main.asm for RAM map, Gil struct, maze array, and hitboxes."""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
with open(os.path.join(ROOT, "disasm", "todruaga_main.asm"), "r", encoding="utf-8") as f:
    lines = f.readlines()

def show_range(title, lo, hi):
    print(f"\n=== {title} (${lo:04X}-${hi:04X}) ===")
    for l in lines:
        if len(l) >= 5 and l[4] == ':':
            a = int(l[:4], 16)
            if lo <= a <= hi:
                print(l.rstrip())

# 1. Where are $15E0/$15E1/$15EF/$15F0 initialized or used for collision?
print("=== SAMPLE REFS TO $15EF (Vitality/HP?) ===")
hits = [l.rstrip() for l in lines if "$15EF" in l]
for h in hits[:20]:
    print(" ", h)

print("\n=== SAMPLE REFS TO $107D ===")
hits = [l.rstrip() for l in lines if "$107D" in l]
for h in hits[:20]:
    print(" ", h)

print("\n=== SAMPLE REFS TO $1009 / $100E / $1020 / $1027 / $1028 ===")
for sym in ("$1009", "$100E", "$1020", "$1027", "$1028", "$1075"):
    h = [l.rstrip() for l in lines if sym in l]
    print(f"  {sym} ({len(h)} hits): {h[:4]}")

# 2. Check type 0x19 ($B73B), 0x1A ($B7D8), 0x1F ($82F3) — the 3 static objects on Floor 1!
show_range("TYPE 0x19 ($B73B) - Door/Key/Chest?", 0xB73B, 0xB780)
show_range("TYPE 0x1A ($B7D8) - Door/Key/Chest?", 0xB7D8, 0xB820)
show_range("TYPE 0x1F ($82F3) - Chest?", 0x82F3, 0x8345)
