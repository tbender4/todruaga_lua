-- Visual calibration test for MAME 0.289 rotated screen (todruaga 288x224 -> 224x288)
local mach = manager.machine
local mem = mach.devices[":maincpu"].spaces["program"]
local scr = mach.screens[":screen"]
local ports = {
    coin  = mach.ioport.ports[":COINS"].fields["Coin 1"],
    start = mach.ioport.ports[":BUTTONS"].fields["1 Player Start"],
}

local frame = 0
local snapped = false

local function read_u16_be(a)
    return (mem:read_u8(a) << 8) | mem:read_u8(a + 1)
end

-- Test world->screen mapping on Floor 1
emu.register_frame_done(function()
    frame = frame + 1
    ports.coin:set_value((frame >= 360 and frame <= 368) and 1 or 0)
    ports.start:set_value((frame >= 400 and frame <= 408) and 1 or 0)

    if frame >= 880 then
        local scroll = mem:read_u8(0x1008)
        local gil_y  = mem:read_u8(0x15E0)
        local gil_x  = read_u16_be(0x15E1)
        -- Hardware sprite bytes for Gil (slot07 = $2060): +$16=Y, +$17=X, +$1D=scr_x_raw, +$1F=scr_y_raw
        local s7_16 = mem:read_u8(0x2076)
        local s7_17 = mem:read_u8(0x2077)
        local s7_1d = mem:read_u8(0x207D)
        local s7_1f = mem:read_u8(0x207F)

        if frame == 890 then
            print(string.format("scroll=%02X gil_x=%04X gil_y=%02X | s7: +16=%02X +17=%02X +1D=%02X +1F=%02X",
                scroll, gil_x, gil_y, s7_16, s7_17, s7_1d, s7_1f))
            -- Also print slime slot12 ($2100)
            print(string.format("slime12: wx=%04X wy=%02X +16=%02X +17=%02X +1D=%02X +1F=%02X",
                read_u16_be(0x2101), mem:read_u8(0x2100),
                mem:read_u8(0x2116), mem:read_u8(0x2117), mem:read_u8(0x211D), mem:read_u8(0x211F)))
        end

        -- Draw reference axes on scr (288x224 raw landscape vs 224x288 rotated):
        -- Red box near (10,10)-(40,30) in scr coords
        scr:draw_box(10, 10, 40, 30, 0xFF0000FF, 0xFFFF0000)
        scr:draw_text(12, 12, "TOP?", 0xFFFFFFFF, 0xFF000000)

        -- Draw green box at (s7_1f, s7_1d) and cyan box at (s7_17, s7_16) to see exact alignment with Gil!
        scr:draw_box(s7_1f - 8, s7_1d - 8, s7_1f + 8, s7_1d + 8, 0x00000000, 0xFF00FF00)
        scr:draw_box(s7_16 - 8, s7_17 - 8, s7_16 + 8, s7_17 + 8, 0x00000000, 0xFF00FFFF)

        if not snapped and frame == 895 then
            snapped = true
            scr:snapshot("cal_f1.png")
            mach:exit()
        end
    end
end)
