"""Draw the whole maze of the coordinate-treasure floors, with the spots from lua/core/treasures.lua, as PNGs.
Usage: python tools/render_floor_maps.py [floor ...]   (default 30 53 54 58 60; MAME path from $MAME)
Each floor's maze is fixed; start, Key and Door are random per run, so they are not drawn.
"""
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAME = os.getenv("MAME", r"C:\Users\tbend\mame\mame-bin\mame.exe")
OUT = os.path.join(ROOT, "docs", "maps")
CS, M = 48, 36  # cell size, margin (px)


def dump(floor):
    try:
        res = subprocess.run([MAME, "todruaga", "-rompath", ROOT, "-video", "none", "-sound", "none", "-nothrottle",
                              "-skip_gameinfo", "-autoboot_script", os.path.join(ROOT, "tools", "dump_floor_map.lua")],
                             env={**os.environ, "FLOOR": str(floor)}, capture_output=True, text=True, timeout=300)
    except (OSError, subprocess.TimeoutExpired) as e:
        sys.exit(f"F{floor}: {e}")
    line = next((l for l in res.stdout.splitlines() if l.startswith("MAP ")), None)
    if not line:
        last = (res.stdout + res.stderr).strip().splitlines() or ["no output"]
        sys.exit(f"F{floor}: no MAP line from MAME: {last[-1]}")
    return json.loads(line[4:])


def render(m):
    w, h = 18 * CS + 2 * M, 9 * CS + 2 * M + 24
    img = Image.new("RGB", (w, h), (24, 16, 32))
    d = ImageDraw.Draw(img)
    font = ImageFont.load_default(size=14)
    big = ImageFont.load_default(size=20)
    wall = (168, 168, 216)
    # world x grows leftward: raw column 0 is drawn on the right, like the game screen
    for r, row in enumerate(m["masks"]):
        for col, mask in enumerate(row):
            x0, y0 = M + (17 - col) * CS, M + r * CS
            if not mask & 1: d.line([x0, y0, x0 + CS, y0], wall, 3)
            if not mask & 4: d.line([x0, y0 + CS, x0 + CS, y0 + CS], wall, 3)
            if not mask & 8: d.line([x0, y0, x0, y0 + CS], wall, 3)
            if not mask & 2: d.line([x0 + CS, y0, x0 + CS, y0 + CS], wall, 3)
    for col in range(18):  # world x of each column, so guide coordinates can be matched
        d.text((M + (17 - col + 0.5) * CS, M - 10), str(col * 24), (120, 120, 150), font, anchor="ms")
    for r in range(9):
        d.text((M - 6, M + (r + 0.5) * CS), str(r * 24), (120, 120, 150), font, anchor="rm")
    for x, y, label in m["points"]:
        cx, cy = M + (17.5 - x / 24) * CS, M + (y / 24 + 0.5) * CS
        d.rectangle([cx - CS * 0.4, cy - CS * 0.4, cx + CS * 0.4, cy + CS * 0.4], (32, 96, 112), (64, 224, 255), 2)
        d.text((cx, cy), label, (255, 255, 255), big, anchor="mm")
    d.text((M, h - 18), f"Floor {m['floor']}  (axis numbers: world x / y of each cell)", (200, 200, 220), font)
    path = os.path.join(OUT, f"f{m['floor']:02d}.png")
    img.save(path)
    return path


if __name__ == "__main__":
    floors = [int(a) for a in sys.argv[1:]] or [30, 53, 54, 58, 60]
    os.makedirs(OUT, exist_ok=True)
    with ThreadPoolExecutor() as ex:
        for p in ex.map(lambda f: render(dump(f)), floors):
            print(p)
