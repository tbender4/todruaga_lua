"""Inspect core ROM tables in todruaga.zip:
- $83A1: 60-floor treasure condition jump table (60 x 2 bytes)
- $84AC: 60-floor treasure item table (60 x 3 bytes)
- $8CC1: Entity type coroutine jump table (32 x 2 bytes)
"""
import os
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
with zipfile.ZipFile(os.path.join(ROOT, "todruaga.zip"), "r") as zf:
    rom = zf.read("td2_3.1d") + zf.read("td2_1.1b")

def u8(addr):
    return rom[addr - 0x8000]

def u16(addr):
    o = addr - 0x8000
    return (rom[o] << 8) | rom[o + 1]

print("=== 60-FLOOR TREASURE JUMP TABLE ($83A1) & ITEM TABLE ($84AC) ===")
for fl in range(60):
    fn = u16(0x83A1 + fl * 2)
    b0 = u8(0x84AC + fl * 3)
    b1 = u8(0x84AC + fl * 3 + 1)
    b2 = u8(0x84AC + fl * 3 + 2)
    print(f"  F{fl+1:02d} (idx {fl:02d}): cond=${fn:04X}  item=({b0:02X}, {b1:02X}, {b2:02X})")

print("\n=== ENTITY TYPE JUMP TABLE ($8CC1) ===")
for t in range(32):
    fn = u16(0x8CC1 + t * 2)
    print(f"  type 0x{t:02X} ({t:2d}): ${fn:04X}")
