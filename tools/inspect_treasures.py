"""Dump all 60 floors' treasure condition subroutines ($EDE5-$FA10) with their exact RAM references."""
import os
import re
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
with zipfile.ZipFile(os.path.join(ROOT, "todruaga.zip"), "r") as zf:
    rom = zf.read("td2_3.1d") + zf.read("td2_1.1b")
with open(os.path.join(ROOT, "disasm", "todruaga_main.asm"), "r", encoding="utf-8") as f:
    asm_lines = f.readlines()

addr_to_idx = {}
for i, l in enumerate(asm_lines):
    if len(l) >= 5 and l[4] == ':':
        addr_to_idx[int(l[:4], 16)] = i

def u16(addr):
    o = addr - 0x8000
    return (rom[o] << 8) | rom[o + 1]

# Print each floor routine (env FROM..TO, 0-based), plus all RAM vars touched across them
all_ram = set()
fns = [u16(0x83A1 + fl * 2) for fl in range(60)]
sorted_unique = sorted(set(fns))

for fl in range(int(os.getenv("FROM", "0")), int(os.getenv("TO", "60"))):
    start = fns[fl]
    # Find end = next unique function start or RTS
    idx = addr_to_idx.get(start)
    if idx is None:
        print(f"F{fl+1:02d}: ${start:04X} (not aligned in linear disasm)")
        continue
    chunk = []
    for j in range(idx, min(idx + 60, len(asm_lines))):
        l = asm_lines[j].rstrip()
        if len(l) >= 5 and l[4] == ':':
            a = int(l[:4], 16)
            if j > idx and a in sorted_unique:
                break
        chunk.append(l)
        for m in re.findall(r"\$([0-2][0-9A-F]{3})\b", l):
            all_ram.add(m)
        if "\tRTS" in l or "  RTS" in l:
            # keep going only if there's another branch target before next fn
            pass
    print(f"\n=== F{fl+1:02d} (${start:04X}) ===")
    for c in chunk:
        print(" ", c)

print("\n=== ALL RAM ADDRS TOUCHED IN 60-FLOOR TREASURE ROUTINES ===")
print(" ", ", ".join("$" + a for a in sorted(all_ram)))
