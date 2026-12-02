"""Inspect exact maze base ($A34D), sword hitbox ($AF32), shield table ($BC4D), and Dragon/Wizard/Druaga timers."""
import os
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
with zipfile.ZipFile(os.path.join(ROOT, "todruaga.zip"), "r") as zf:
    rom = zf.read("td2_3.1d") + zf.read("td2_1.1b")
with open(os.path.join(ROOT, "disasm", "todruaga_main.asm"), "r", encoding="utf-8") as f:
    lines = f.readlines()

def show(title, lo, hi):
    print(f"\n=== {title} (${lo:04X}-${hi:04X}) ===")
    for l in lines:
        if len(l) >= 5 and l[4] == ':':
            a = int(l[:4], 16)
            if lo <= a <= hi:
                print(l.rstrip())

# Exact bytes around $A34E-$A356
print("RAW $A34E-$A356:", " ".join(f"{rom[a-0x8000]:02X}" for a in range(0xA34E, 0xA356)))
print("RAW $BC4D-$BC65 (shield table 3x8 bytes):")
for t in range(3):
    o = 0xBC4D - 0x8000 + t * 8
    print(f"  tier {t}:", " ".join(f"{rom[o+i]:02X}" for i in range(8)))

show("SWORD HITBOX ($AF28-$AF50)", 0xAF28, 0xAF50)
show("QUOX / DRAGON ($C686-$C715)", 0xC686, 0xC715)
show("DRUAGA / BOSS ($CD6C-$CE00)", 0xCD6C, 0xCE00)
show("MAGE / WIZARD SPAWN & CAST ($B563-$B5F5)", 0xB563, 0xB5F5)
show("SLIME ($B03F-$B0B0)", 0xB03F, 0xB0B0)
