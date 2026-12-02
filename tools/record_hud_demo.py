"""Record a 1280x720 (16:9) MAME Learning HUD demo clip with audio + PNG still.
Places the 224x288 arcade playfield (with Lua playfield overlays baked in) centered at 560x720,
and renders the live Side-Panel Gadget HUD into the left & right 16:9 blackspace — matching live MAME side-panel mode.
"""
import json
import os
import shutil
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFont

ROOT = r"C:\Users\tbend\todruaga_bot"
MAME = r"C:\Users\tbend\mame\mame-bin\mame.exe"
FFMPEG_DIR = r"C:\Users\tbend\AppData\Local\Microsoft\WinGet\Packages\Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe\ffmpeg-9.1-full_build\bin"
FFMPEG = os.path.join(FFMPEG_DIR, "ffmpeg.exe")
FFPROBE = os.path.join(FFMPEG_DIR, "ffprobe.exe")

OUT_MP4 = os.path.join(ROOT, "hud_demo_f1.mp4")
OUT_PNG = os.path.join(ROOT, "hud_demo_f1.png")

# Capture frames 2380..3130 (~12.4s): Slime #2 kill -> Slime #3 kill -> Gold Copper Mattock chest spawn!
START_F = 2380
END_F = 3130
STILL_F = 3010


def make_lua(log_path):
    return f"""
local root_dir = [[{ROOT}]]
package.path = root_dir .. "\\\\?.lua;" .. root_dir .. "\\\\?\\\\init.lua;" .. package.path

local mem_mod    = require("lua.core.mem")
local treasures  = require("lua.core.treasures")
local hud_draw   = require("lua.core.hud_draw")
local mame_plat  = require("lua.platform.mame")
local bot_engine = require("lua.core.bot_engine")

local plat = mame_plat.create()
local mach = plat.machine
local scr  = plat.screen
local bot  = bot_engine.create()
local logf = io.open([[{log_path}]], "w")

local ports = {{
    coin  = mach.ioport.ports[":COINS"].fields["Coin 1"],
    start = mach.ioport.ports[":BUTTONS"].fields["1 Player Start"],
    up    = mach.ioport.ports[":P1"].fields["P1 Up"],
    down  = mach.ioport.ports[":P1"].fields["P1 Down"],
    left  = mach.ioport.ports[":P1"].fields["P1 Left"],
    right = mach.ioport.ports[":P1"].fields["P1 Right"],
    btn1  = mach.ioport.ports[":BUTTONS"].fields["P1 Button 1"],
}}

local cfg = {{
    enabled = true, panel_mode = "side",
    hitboxes = true, hazards = true, indicators = true, hp_bars = true, treasure_ui = true,
}}

local frame = 0
local idx = 0

emu.register_frame_done(function()
    frame = frame + 1
    ports.coin:set_value((frame >= 360 and frame <= 368) and 1 or 0)
    ports.start:set_value((frame >= 400 and frame <= 408) and 1 or 0)

    local state = mem_mod.snapshot(plat.read_u8)
    local tinfo = treasures.evaluate(state, plat.read_u8)

    if state.in_game and state.floor_active then
        local cmd = bot.step(state, tinfo, plat.read_u8)
        ports.up:set_value(cmd.up)
        ports.down:set_value(cmd.down)
        ports.left:set_value(cmd.left)
        ports.right:set_value(cmd.right)
        ports.btn1:set_value(cmd.btn1)
    else
        ports.up:set_value(0); ports.down:set_value(0)
        ports.left:set_value(0); ports.right:set_value(0); ports.btn1:set_value(0)
    end

    hud_draw.draw_playfield(plat, state, cfg, tinfo)

    if frame >= {START_F} and frame <= {END_F} then
        idx = idx + 1
        scr:snapshot(string.format("raw_%05d.png", idx))
        local inv = state.inv
        logf:write(string.format(
            "%d\\t%d\\t%d\\t%d\\t%d\\t%d\\t%04X\\t%d\\t%d\\t%d\\t%d\\t%d\\t%d\\t%d\\t%d\\t%d\\t%d\\t%d\\t%d\\t%s\\t%s\\t%s\\t%s\\t%s\\n",
            idx, state.floor, state.gil.vitality, state.gil.max_vitality,
            state.mattock_uses, state.internal_timer, state.time_val,
            state.key.collected and 1 or 0, state.door.open and 1 or 0,
            state.gil.sword_active and 1 or 0, state.gil.shield_active and 1 or 0,
            inv.sword, inv.shield, inv.armor, inv.helmet, inv.mattock, inv.candle, inv.necklace, inv.ring,
            tinfo.tag, tinfo.item, tinfo.hint, tinfo.progress, tinfo.status
        ))
    end
    if frame > {END_F} then
        logf:close()
        mach:exit()
    end
end)
"""


def load_font(size):
    for p in (r"C:\Windows\Fonts\consolab.ttf", r"C:\Windows\Fonts\consola.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def render_frame(raw_path, out_path, row, f_hdr, f_txt):
    # Native 3:4 arcade aspect ratio (224x288 scaled 3x -> 672x864)
    # Fits 100% strictly inside native blackspace: top-right (y=0..48) and bottom-center (y=816..864)
    canvas = Image.open(raw_path).convert("RGB").resize((672, 864), Image.Resampling.NEAREST)
    d = ImageDraw.Draw(canvas)

    (fl, vit, max_vit, mat, tmr, time_hex,
     has_key, door_open, sw_act, sh_act,
     sw, sh, ar, hm, mt, cn, nk, rg,
     tag, item, hint, prog, status) = row

    # 1. Top-right 2UP blackspace (x=462..671, y=0..47, right-aligned — zero overlap on purple stone wall!)
    d.rectangle([462, 0, 671, 47], fill=(0, 0, 0))
    d.text((664, 2),  f"Vitality: {vit}",     fill=(255, 255, 255), font=f_txt, anchor="ra")
    d.text((664, 17), f"Mattock: {mat}",      fill=(255, 255, 255), font=f_txt, anchor="ra")
    d.text((664, 32), f"Timer: {tmr:03d}",    fill=(255, 255, 255), font=f_txt, anchor="ra")

    # 2. Bottom purple stone border (y=768..814: zero maze overlap & never covers late-game item icons!)
    if status != "NONE":
        d.rectangle([6, 768, 666, 814], fill=(8, 10, 16), outline=(64, 96, 128), width=2)
        st_col = (255, 216, 0) if status == "SPAWNED" else ((64, 255, 96) if status == "GOT" else (255, 255, 255))
        detail = prog if prog else hint
        d.text((16, 782), f"F{fl:02d} [{tag}] {item}: {detail}", fill=st_col, font=f_hdr)

    canvas.save(out_path)


def main():
    tmp = tempfile.mkdtemp(prefix="druaga_cap_")
    try:
        lua_path = os.path.join(tmp, "cap.lua")
        log_path = os.path.join(tmp, "hud.tsv")
        snap_dir = os.path.join(tmp, "snaps")
        comp_dir = os.path.join(tmp, "comp")
        os.makedirs(snap_dir, exist_ok=True)
        os.makedirs(comp_dir, exist_ok=True)
        avi_name = "audio_ref.avi"
        avi_path = os.path.join(snap_dir, avi_name)

        with open(lua_path, "w", encoding="utf-8") as f:
            f.write(make_lua(log_path))

        print("Running headless MAME capture...")
        res = subprocess.run([
            MAME, "todruaga",
            "-rompath", ROOT,
            "-snapshot_directory", snap_dir,
            "-aviwrite", avi_name,
            "-video", "none", "-sound", "none", "-nothrottle", "-skip_gameinfo",
            "-autoboot_script", lua_path,
        ], capture_output=True, text=True)
        if res.returncode != 0:
            raise RuntimeError(res.stderr or res.stdout)

        # Parse per-frame HUD log & composite 1280x720 frames with side-panel blackspace HUD
        f_hdr = load_font(16)
        f_txt = load_font(14)
        still_idx = STILL_F - START_F + 1
        count = 0
        with open(log_path, "r", encoding="utf-8") as f:
            for line in f:
                parts = line.rstrip("\n").split("\t")
                idx = int(parts[0])
                row = (
                    int(parts[1]), int(parts[2]), int(parts[3]), int(parts[4]), int(parts[5]), parts[6],
                    int(parts[7]), int(parts[8]), int(parts[9]), int(parts[10]),
                    int(parts[11]), int(parts[12]), int(parts[13]), int(parts[14]),
                    int(parts[15]), int(parts[16]), int(parts[17]), int(parts[18]),
                    parts[19], parts[20], parts[21], parts[22], parts[23]
                )
                out_p = os.path.join(comp_dir, f"f_{idx:05d}.png")
                render_frame(os.path.join(snap_dir, f"raw_{idx:05d}.png"), out_p, row, f_hdr, f_txt)
                if idx == still_idx:
                    shutil.copyfile(out_p, OUT_PNG + ".tmp.png")
                    os.replace(OUT_PNG + ".tmp.png", OUT_PNG)
                count += 1
        print(f"Composited {count} 1280x720 frames.")

        fps_str = subprocess.check_output([
            FFPROBE, "-v", "error", "-select_streams", "v:0",
            "-show_entries", "stream=r_frame_rate",
            "-of", "default=noprint_wrappers=1:nokey=1", avi_path
        ], text=True).strip()
        num, den = map(float, fps_str.split("/"))
        fps = num / den
        start_sec = (START_F - 1) / fps
        dur_sec = count / fps

        tmp_mp4 = OUT_MP4 + ".tmp.mp4"
        subprocess.check_call([
            FFMPEG, "-y", "-v", "error",
            "-framerate", fps_str,
            "-i", os.path.join(comp_dir, "f_%05d.png"),
            "-ss", f"{start_sec:.6f}", "-t", f"{dur_sec:.6f}",
            "-i", avi_path,
            "-map", "0:v:0", "-map", "1:a:0",
            "-vf", "setsar=1",
            "-c:v", "libx264", "-profile:v", "high", "-level:v", "4.0",
            "-pix_fmt", "yuv420p", "-crf", "18", "-preset", "fast",
            "-c:a", "aac", "-ar", "48000", "-ac", "2", "-b:a", "192k",
            "-movflags", "+faststart", "-shortest",
            tmp_mp4
        ])
        os.replace(tmp_mp4, OUT_MP4)

        print(subprocess.check_output([
            FFPROBE, "-v", "error",
            "-show_entries", "stream=codec_type,codec_name,width,height,sample_rate,channels",
            "-show_entries", "format=duration",
            "-of", "default=noprint_wrappers=1", OUT_MP4
        ], text=True).strip())

        vol = subprocess.run([FFMPEG, "-i", OUT_MP4, "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True)
        for line in vol.stderr.splitlines():
            if "mean_volume" in line or "max_volume" in line:
                print(line.strip())

        check_png = os.path.join(ROOT, "tools", "mp4_check.png")
        subprocess.check_call([FFMPEG, "-y", "-v", "error", "-ss", "10.0", "-i", OUT_MP4, "-frames:v", "1", check_png])
        print(f"Done: {OUT_MP4} & {OUT_PNG}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
