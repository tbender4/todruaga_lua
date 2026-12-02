"""Analyze todruaga_main.asm to locate top RAM vars, Gil struct, maze array, combat/hitboxes, and 60-floor tables."""
import os
import re
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASM_PATH = os.path.join(ROOT, "disasm", "todruaga_main.asm")

with open(ASM_PATH, "r", encoding="utf-8") as f:
    lines = f.readlines()
txt = "".join(lines)

refs = Counter(re.findall(r"\$([0-2][0-9A-F]{3})\b", txt))
print("=== TOP 60 RAM REFS ($0800-$27FF) ===")
ram_refs = [(k, v) for k, v in refs.most_common() if 0x0800 <= int(k, 16) <= 0x27FF]
for k, v in ram_refs[:60]:
    print(f"  ${k}: {v}")

print("\n=== REFS TO $15D0-$15FF (Gil struct?) ===")
for k, v in sorted(ram_refs):
    if 0x15C0 <= int(k, 16) <= 0x165F:
        print(f"  ${k}: {v}")

print("\n=== JSR / JMP INDIRECT (JUMP TABLES) ===")
for i, line in enumerate(lines):
    if re.search(r"(JMP|JSR)\s+\[", line):
        ctx = "".join(lines[max(0, i-4):min(len(lines), i+2)])
        print(f"--- line {i+1} ---")
        print(ctx.rstrip())
