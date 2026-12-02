"""Locate the central collision/hitbox engine, enemy HP offset, Dragon/Wizard timers, and maze RAM array."""
import os
import re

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

# 1. Find where entity collision loop runs (searches for $2100 or $2110 with stride 32, or writes -13,X / 3,X)
print("=== REFS TO $15EC (Gil sword state) ===")
for l in lines:
    if "$15EC" in l:
        print(" ", l.rstrip())

# 2. Check Knight ($AF51-$B03E) and Dragon/Quox ($BF59-$C150) and Wizard ($B979-$BA50)
show("KNIGHT INIT & COMBAT ($AF51-$AFDF)", 0xAF51, 0xAFDF)
show("WIZARD ($B979-$B9FA)", 0xB979, 0xB9FA)
show("QUOX / DRAGON ($BF59-$BFD0)", 0xBF59, 0xBFD0)

# 3. Find where $1000-$15BF maze array is read/written (look for $1100-$1500)
print("\n=== REFS TO $0800-$15BF (Maze RAM?) ===")
for m in re.finditer(r"([0-9A-F]{4}):.*?\$(0[8-9A-F][0-9A-F]{2}|1[1-4][0-9A-F]{2})\b", "".join(lines)):
    addr = m.group(2)
    if addr not in ("0800", "1000"):
        print(" ", m.group(0))
