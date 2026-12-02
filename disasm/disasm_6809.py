"""
MC6809 Disassembler for The Tower of Druaga (New Ver.) [todruaga]
Reads td2_3.1d ($8000-$BFFF) and td2_1.1b ($C000-$FFFF) directly from todruaga.zip
and emits an annotated disassembly to disasm/todruaga_main.asm using disasm/symbols.json.
"""
import json
import os
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ZIP_PATH = os.path.join(ROOT, "todruaga.zip")
SYM_PATH = os.path.join(ROOT, "disasm", "symbols.json")
OUT_PATH = os.path.join(ROOT, "disasm", "todruaga_main.asm")

# Addressing modes:
# INH: inherent
# IMM8, IMM16: immediate 8/16-bit
# DIR: direct page (8-bit offset)
# EXT: extended (16-bit addr)
# IDX: indexed (postbyte + optional 0/1/2 bytes)
# REL8, REL16: relative branch 8/16-bit
# TFR: register pair postbyte (TFR/EXG)
# PSHS, PULS, PSHU, PULU: register mask postbyte

TFR_REGS = {
    0: "D", 1: "X", 2: "Y", 3: "U", 4: "S", 5: "PC",
    8: "A", 9: "B", 10: "CC", 11: "DP",
}
IDX_REGS = ["X", "Y", "U", "S"]

# Page 1 opcodes (0x00 - 0xFF)
OP1 = {
    0x00: ("NEG", "DIR"), 0x03: ("COM", "DIR"), 0x04: ("LSR", "DIR"),
    0x06: ("ROR", "DIR"), 0x07: ("ASR", "DIR"), 0x08: ("ASL", "DIR"),
    0x09: ("ROL", "DIR"), 0x0A: ("DEC", "DIR"), 0x0C: ("INC", "DIR"),
    0x0D: ("TST", "DIR"), 0x0E: ("JMP", "DIR"), 0x0F: ("CLR", "DIR"),

    0x12: ("NOP", "INH"), 0x13: ("SYNC", "INH"), 0x16: ("LBRA", "REL16"),
    0x17: ("LBSR", "REL16"), 0x19: ("DAA", "INH"), 0x1A: ("ORCC", "IMM8"),
    0x1C: ("ANDCC", "IMM8"), 0x1D: ("SEX", "INH"), 0x1E: ("EXG", "TFR"),
    0x1F: ("TFR", "TFR"),

    0x20: ("BRA", "REL8"), 0x21: ("BRN", "REL8"), 0x22: ("BHI", "REL8"),
    0x23: ("BLS", "REL8"), 0x24: ("BCC", "REL8"), 0x25: ("BCS", "REL8"),
    0x26: ("BNE", "REL8"), 0x27: ("BEQ", "REL8"), 0x28: ("BVC", "REL8"),
    0x29: ("BVS", "REL8"), 0x2A: ("BPL", "REL8"), 0x2B: ("BMI", "REL8"),
    0x2C: ("BGE", "REL8"), 0x2D: ("BLT", "REL8"), 0x2E: ("BGT", "REL8"),
    0x2F: ("BLE", "REL8"),

    0x30: ("LEAX", "IDX"), 0x31: ("LEAY", "IDX"), 0x32: ("LEAS", "IDX"),
    0x33: ("LEAU", "IDX"), 0x34: ("PSHS", "PSHS"), 0x35: ("PULS", "PULS"),
    0x36: ("PSHU", "PSHU"), 0x37: ("PULU", "PULU"), 0x39: ("RTS", "INH"),
    0x3A: ("ABX", "INH"), 0x3B: ("RTI", "INH"), 0x3C: ("CWAI", "IMM8"),
    0x3D: ("MUL", "INH"), 0x3F: ("SWI", "INH"),

    0x40: ("NEGA", "INH"), 0x43: ("COMA", "INH"), 0x44: ("LSRA", "INH"),
    0x46: ("RORA", "INH"), 0x47: ("ASRA", "INH"), 0x48: ("ASLA", "INH"),
    0x49: ("ROLA", "INH"), 0x4A: ("DECA", "INH"), 0x4C: ("INCA", "INH"),
    0x4D: ("TSTA", "INH"), 0x4F: ("CLRA", "INH"),

    0x50: ("NEGB", "INH"), 0x53: ("COMB", "INH"), 0x54: ("LSRB", "INH"),
    0x56: ("RORB", "INH"), 0x57: ("ASRB", "INH"), 0x58: ("ASLB", "INH"),
    0x59: ("ROLB", "INH"), 0x5A: ("DECB", "INH"), 0x5C: ("INCB", "INH"),
    0x5D: ("TSTB", "INH"), 0x5F: ("CLRB", "INH"),

    0x60: ("NEG", "IDX"), 0x63: ("COM", "IDX"), 0x64: ("LSR", "IDX"),
    0x66: ("ROR", "IDX"), 0x67: ("ASR", "IDX"), 0x68: ("ASL", "IDX"),
    0x69: ("ROL", "IDX"), 0x6A: ("DEC", "IDX"), 0x6C: ("INC", "IDX"),
    0x6D: ("TST", "IDX"), 0x6E: ("JMP", "IDX"), 0x6F: ("CLR", "IDX"),

    0x70: ("NEG", "EXT"), 0x73: ("COM", "EXT"), 0x74: ("LSR", "EXT"),
    0x76: ("ROR", "EXT"), 0x77: ("ASR", "EXT"), 0x78: ("ASL", "EXT"),
    0x79: ("ROL", "EXT"), 0x7A: ("DEC", "EXT"), 0x7C: ("INC", "EXT"),
    0x7D: ("TST", "EXT"), 0x7E: ("JMP", "EXT"), 0x7F: ("CLR", "EXT"),

    0x80: ("SUBA", "IMM8"), 0x81: ("CMPA", "IMM8"), 0x82: ("SBCA", "IMM8"),
    0x83: ("SUBD", "IMM16"), 0x84: ("ANDA", "IMM8"), 0x85: ("BITA", "IMM8"),
    0x86: ("LDA", "IMM8"), 0x88: ("EORA", "IMM8"), 0x89: ("ADCA", "IMM8"),
    0x8A: ("ORA", "IMM8"), 0x8B: ("ADDA", "IMM8"), 0x8C: ("CMPX", "IMM16"),
    0x8D: ("BSR", "REL8"), 0x8E: ("LDX", "IMM16"),

    0x90: ("SUBA", "DIR"), 0x91: ("CMPA", "DIR"), 0x92: ("SBCA", "DIR"),
    0x93: ("SUBD", "DIR"), 0x94: ("ANDA", "DIR"), 0x95: ("BITA", "DIR"),
    0x96: ("LDA", "DIR"), 0x97: ("STA", "DIR"), 0x98: ("EORA", "DIR"),
    0x99: ("ADCA", "DIR"), 0x9A: ("ORA", "DIR"), 0x9B: ("ADDA", "DIR"),
    0x9C: ("CMPX", "DIR"), 0x9D: ("JSR", "DIR"), 0x9E: ("LDX", "DIR"),
    0x9F: ("STX", "DIR"),

    0xA0: ("SUBA", "IDX"), 0xA1: ("CMPA", "IDX"), 0xA2: ("SBCA", "IDX"),
    0xA3: ("SUBD", "IDX"), 0xA4: ("ANDA", "IDX"), 0xA5: ("BITA", "IDX"),
    0xA6: ("LDA", "IDX"), 0xA7: ("STA", "IDX"), 0xA8: ("EORA", "IDX"),
    0xA9: ("ADCA", "IDX"), 0xAA: ("ORA", "IDX"), 0xAB: ("ADDA", "IDX"),
    0xAC: ("CMPX", "IDX"), 0xAD: ("JSR", "IDX"), 0xAE: ("LDX", "IDX"),
    0xAF: ("STX", "IDX"),

    0xB0: ("SUBA", "EXT"), 0xB1: ("CMPA", "EXT"), 0xB2: ("SBCA", "EXT"),
    0xB3: ("SUBD", "EXT"), 0xB4: ("ANDA", "EXT"), 0xB5: ("BITA", "EXT"),
    0xB6: ("LDA", "EXT"), 0xB7: ("STA", "EXT"), 0xB8: ("EORA", "EXT"),
    0xB9: ("ADCA", "EXT"), 0xBA: ("ORA", "EXT"), 0xBB: ("ADDA", "EXT"),
    0xBC: ("CMPX", "EXT"), 0xBD: ("JSR", "EXT"), 0xBE: ("LDX", "EXT"),
    0xBF: ("STX", "EXT"),

    0xC0: ("SUBB", "IMM8"), 0xC1: ("CMPB", "IMM8"), 0xC2: ("SBCB", "IMM8"),
    0xC3: ("ADDD", "IMM16"), 0xC4: ("ANDB", "IMM8"), 0xC5: ("BITB", "IMM8"),
    0xC6: ("LDB", "IMM8"), 0xC8: ("EORB", "IMM8"), 0xC9: ("ADCB", "IMM8"),
    0xCA: ("ORB", "IMM8"), 0xCB: ("ADDB", "IMM8"), 0xCC: ("LDD", "IMM16"),
    0xCE: ("LDU", "IMM16"),

    0xD0: ("SUBB", "DIR"), 0xD1: ("CMPB", "DIR"), 0xD2: ("SBCB", "DIR"),
    0xD3: ("ADDD", "DIR"), 0xD4: ("ANDB", "DIR"), 0xD5: ("BITB", "DIR"),
    0xD6: ("LDB", "DIR"), 0xD7: ("STB", "DIR"), 0xD8: ("EORB", "DIR"),
    0xD9: ("ADCB", "DIR"), 0xDA: ("ORB", "DIR"), 0xDB: ("ADDB", "DIR"),
    0xDC: ("LDD", "DIR"), 0xDD: ("STD", "DIR"), 0xDE: ("LDU", "DIR"),
    0xDF: ("STU", "DIR"),

    0xE0: ("SUBB", "IDX"), 0xE1: ("CMPB", "IDX"), 0xE2: ("SBCB", "IDX"),
    0xE3: ("ADDD", "IDX"), 0xE4: ("ANDB", "IDX"), 0xE5: ("BITB", "IDX"),
    0xE6: ("LDB", "IDX"), 0xE7: ("STB", "IDX"), 0xE8: ("EORB", "IDX"),
    0xE9: ("ADCB", "IDX"), 0xEA: ("ORB", "IDX"), 0xEB: ("ADDB", "IDX"),
    0xEC: ("LDD", "IDX"), 0xED: ("STD", "IDX"), 0xEE: ("LDU", "IDX"),
    0xEF: ("STU", "IDX"),

    0xF0: ("SUBB", "EXT"), 0xF1: ("CMPB", "EXT"), 0xF2: ("SBCB", "EXT"),
    0xF3: ("ADDD", "EXT"), 0xF4: ("ANDB", "EXT"), 0xF5: ("BITB", "EXT"),
    0xF6: ("LDB", "EXT"), 0xF7: ("STB", "EXT"), 0xF8: ("EORB", "EXT"),
    0xF9: ("ADCB", "EXT"), 0xFA: ("ORB", "EXT"), 0xFB: ("ADDB", "EXT"),
    0xFC: ("LDD", "EXT"), 0xFD: ("STD", "EXT"), 0xFE: ("LDU", "EXT"),
    0xFF: ("STU", "EXT"),
}

# Page 2 opcodes (0x10 xx)
OP2 = {
    0x21: ("LBRN", "REL16"), 0x22: ("LBHI", "REL16"), 0x23: ("LBLS", "REL16"),
    0x24: ("LBCC", "REL16"), 0x25: ("LBCS", "REL16"), 0x26: ("LBNE", "REL16"),
    0x27: ("LBEQ", "REL16"), 0x28: ("LBVC", "REL16"), 0x29: ("LBVS", "REL16"),
    0x2A: ("LBPL", "REL16"), 0x2B: ("LBMI", "REL16"), 0x2C: ("LBGE", "REL16"),
    0x2D: ("LBLT", "REL16"), 0x2E: ("LBGT", "REL16"), 0x2F: ("LBLE", "REL16"),
    0x3F: ("SWI2", "INH"),
    0x83: ("CMPD", "IMM16"), 0x8C: ("CMPY", "IMM16"), 0x8E: ("LDY", "IMM16"),
    0x93: ("CMPD", "DIR"), 0x9C: ("CMPY", "DIR"), 0x9E: ("LDY", "DIR"), 0x9F: ("STY", "DIR"),
    0xA3: ("CMPD", "IDX"), 0xAC: ("CMPY", "IDX"), 0xAE: ("LDY", "IDX"), 0xAF: ("STY", "IDX"),
    0xB3: ("CMPD", "EXT"), 0xBC: ("CMPY", "EXT"), 0xBE: ("LDY", "EXT"), 0xBF: ("STY", "EXT"),
    0xCE: ("LDS", "IMM16"),
    0xDE: ("LDS", "DIR"), 0xDF: ("STS", "DIR"),
    0xEE: ("LDS", "IDX"), 0xEF: ("STS", "IDX"),
    0xFE: ("LDS", "EXT"), 0xFF: ("STS", "EXT"),
}

# Page 3 opcodes (0x11 xx)
OP3 = {
    0x3F: ("SWI3", "INH"),
    0x83: ("CMPU", "IMM16"), 0x8C: ("CMPS", "IMM16"),
    0x93: ("CMPU", "DIR"), 0x9C: ("CMPS", "DIR"),
    0xA3: ("CMPU", "IDX"), 0xAC: ("CMPS", "IDX"),
    0xB3: ("CMPU", "EXT"), 0xBC: ("CMPS", "EXT"),
}


def s8(v):
    return v - 256 if v >= 128 else v


def s16(v):
    return v - 65536 if v >= 32768 else v


def fmt_addr(addr, labels):
    key = f"{addr:04X}"
    if key in labels:
        return f"{labels[key]} (${addr:04X})"
    return f"${addr:04X}"


def decode_psh(mask, is_u):
    names = ["CC", "A", "B", "DP", "X", "Y", "S" if is_u else "U", "PC"]
    out = [names[i] for i in range(8) if (mask & (1 << i))]
    return ",".join(out) if out else "#$00"


def decode_idx(rom, off, pc_base, labels):
    if off >= len(rom):
        return "???", 0
    pb = rom[off]
    reg = IDX_REGS[(pb >> 5) & 3]
    if (pb & 0x80) == 0:
        disp = pb & 0x1F
        if disp >= 16:
            disp -= 32
        return f"{disp},{reg}", 1
    indirect = (pb & 0x10) != 0
    mode = pb & 0x0F
    consumed = 1
    expr = None
    if mode == 0x00 and not indirect:
        expr = f",{reg}+"
    elif mode == 0x01:
        expr = f",{reg}++"
    elif mode == 0x02 and not indirect:
        expr = f",-{reg}"
    elif mode == 0x03:
        expr = f",--{reg}"
    elif mode == 0x04:
        expr = f",{reg}"
    elif mode == 0x05:
        expr = f"B,{reg}"
    elif mode == 0x06:
        expr = f"A,{reg}"
    elif mode == 0x08 and off + 1 < len(rom):
        d = s8(rom[off + 1])
        expr = f"{d},{reg}"
        consumed = 2
    elif mode == 0x09 and off + 2 < len(rom):
        d = s16((rom[off + 1] << 8) | rom[off + 2])
        expr = f"${d & 0xFFFF:04X},{reg}" if d >= 0 else f"{d},{reg}"
        consumed = 3
    elif mode == 0x0B:
        expr = f"D,{reg}"
    elif mode == 0x0C and off + 1 < len(rom):
        d = s8(rom[off + 1])
        target = (pc_base + off + 2 + d) & 0xFFFF
        expr = f"{fmt_addr(target, labels)},PCR"
        consumed = 2
    elif mode == 0x0D and off + 2 < len(rom):
        d = s16((rom[off + 1] << 8) | rom[off + 2])
        target = (pc_base + off + 3 + d) & 0xFFFF
        expr = f"{fmt_addr(target, labels)},PCR"
        consumed = 3
    elif mode == 0x0F and indirect and off + 2 < len(rom):
        addr = (rom[off + 1] << 8) | rom[off + 2]
        expr = fmt_addr(addr, labels)
        consumed = 3
    else:
        return f"BADIDX(${pb:02X})", 1
    if indirect:
        expr = f"[{expr}]"
    return expr, consumed


def disasm_one(rom, off, pc_base, labels):
    addr = pc_base + off
    op = rom[off]
    if op == 0x10 and off + 1 < len(rom):
        op2 = rom[off + 1]
        if op2 in OP2:
            mnem, mode = OP2[op2]
            start_arg = off + 2
        else:
            return f"FCB     ${op:02X}", 1
    elif op == 0x11 and off + 1 < len(rom):
        op2 = rom[off + 1]
        if op2 in OP3:
            mnem, mode = OP3[op2]
            start_arg = off + 2
        else:
            return f"FCB     ${op:02X}", 1
    elif op in OP1:
        mnem, mode = OP1[op]
        start_arg = off + 1
    else:
        return f"FCB     ${op:02X}", 1

    hdr_len = start_arg - off
    if mode == "INH":
        return mnem, hdr_len
    elif mode == "IMM8":
        if start_arg >= len(rom):
            return f"FCB     ${op:02X}", 1
        return f"{mnem:<8}#${rom[start_arg]:02X}", hdr_len + 1
    elif mode == "IMM16":
        if start_arg + 1 >= len(rom):
            return f"FCB     ${op:02X}", 1
        v = (rom[start_arg] << 8) | rom[start_arg + 1]
        return f"{mnem:<8}#{fmt_addr(v, labels)}", hdr_len + 2
    elif mode == "DIR":
        if start_arg >= len(rom):
            return f"FCB     ${op:02X}", 1
        return f"{mnem:<8}<${rom[start_arg]:02X}", hdr_len + 1
    elif mode == "EXT":
        if start_arg + 1 >= len(rom):
            return f"FCB     ${op:02X}", 1
        v = (rom[start_arg] << 8) | rom[start_arg + 1]
        return f"{mnem:<8}{fmt_addr(v, labels)}", hdr_len + 2
    elif mode == "REL8":
        if start_arg >= len(rom):
            return f"FCB     ${op:02X}", 1
        d = s8(rom[start_arg])
        target = (addr + hdr_len + 1 + d) & 0xFFFF
        return f"{mnem:<8}{fmt_addr(target, labels)}", hdr_len + 1
    elif mode == "REL16":
        if start_arg + 1 >= len(rom):
            return f"FCB     ${op:02X}", 1
        d = s16((rom[start_arg] << 8) | rom[start_arg + 1])
        target = (addr + hdr_len + 2 + d) & 0xFFFF
        return f"{mnem:<8}{fmt_addr(target, labels)}", hdr_len + 2
    elif mode == "TFR":
        if start_arg >= len(rom):
            return f"FCB     ${op:02X}", 1
        pb = rom[start_arg]
        r1 = TFR_REGS.get((pb >> 4) & 0xF, f"?{(pb >> 4) & 0xF:X}")
        r2 = TFR_REGS.get(pb & 0xF, f"?{pb & 0xF:X}")
        return f"{mnem:<8}{r1},{r2}", hdr_len + 1
    elif mode in ("PSHS", "PULS", "PSHU", "PULU"):
        if start_arg >= len(rom):
            return f"FCB     ${op:02X}", 1
        return f"{mnem:<8}{decode_psh(rom[start_arg], mode.endswith('U'))}", hdr_len + 1
    elif mode == "IDX":
        expr, c = decode_idx(rom, start_arg, pc_base, labels)
        return f"{mnem:<8}{expr}", hdr_len + c
    return f"FCB     ${op:02X}", 1


def main():
    with zipfile.ZipFile(ZIP_PATH, "r") as zf:
        rom = zf.read("td2_3.1d") + zf.read("td2_1.1b")
    assert len(rom) == 0x8000, f"Expected 32KB ROM, got {len(rom)}"

    syms = {"labels": {}, "comments": {}}
    if os.path.exists(SYM_PATH):
        with open(SYM_PATH, "r", encoding="utf-8") as f:
            syms = json.load(f)
    labels = syms.get("labels", {})
    comments = syms.get("comments", {})

    pc_base = 0x8000
    lines = [
        "; The Tower of Druaga (New Ver.) [todruaga] - Main CPU (MC6809E) Disassembly",
        "; $8000-$BFFF: td2_3.1d (16KB) | $C000-$FFFF: td2_1.1b (16KB)",
        "",
    ]

    off = 0
    while off < 0x7FF0:
        addr = pc_base + off
        key = f"{addr:04X}"
        if key in labels:
            lines.append(f"\n{labels[key]}:")
        text, n = disasm_one(rom, off, pc_base, labels)
        if off + n > 0x7FF0:
            text, n = f"FCB     ${rom[off]:02X}", 1
        hexbytes = " ".join(f"{rom[off + i]:02X}" for i in range(n))
        c = f" ; {comments[key]}" if key in comments else ""
        lines.append(f"{addr:04X}: {hexbytes:<14}  {text}{c}")
        off += n

    lines.append("\n; --- MC6809 Interrupt Vectors ---")
    for off in range(0x7FF0, 0x8000, 2):
        addr = pc_base + off
        key = f"{addr:04X}"
        v = (rom[off] << 8) | rom[off + 1]
        c = f" ; {comments[key]}" if key in comments else ""
        lines.append(f"{addr:04X}: {rom[off]:02X} {rom[off+1]:02X}           FDB     {fmt_addr(v, labels)}{c}")

    with open(OUT_PATH, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print(f"Wrote {len(lines)} lines to {OUT_PATH}")


if __name__ == "__main__":
    main()
