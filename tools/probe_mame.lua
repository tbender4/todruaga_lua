-- Phase 1 hardware & Lua API probe for todruaga on MAME 0.289
local frame = 0
local dumped = false

emu.register_frame_done(function()
    frame = frame + 1
    if not dumped and frame == 10 then
        dumped = true
        local mach = manager.machine
        print("=== DEVICES ===")
        for tag, dev in pairs(mach.devices) do
            if tag:find("cpu") or tag:find("screen") or tag:find("namco") then
                print("  device:", tag, dev.shortname, dev.name)
            end
        end

        local cpu = mach.devices[":maincpu"]
        if cpu then
            print("=== MAINCPU SPACES ===")
            for sname, sp in pairs(cpu.spaces) do
                print("  space:", sname, string.format("addr_mask=0x%X data_width=%d", sp.address_mask, sp.data_width))
            end
            local mem = cpu.spaces["program"]
            print("=== 6809 VECTORS (0xFFF0-0xFFFF) ===")
            local vecs = {}
            for a = 0xFFF0, 0xFFFE, 2 do
                local v = (mem:read_u8(a) << 8) | mem:read_u8(a + 1)
                table.insert(vecs, string.format("%04X=%04X", a, v))
            end
            print("  " .. table.concat(vecs, " "))
            print("=== ROM HEADER CHECK ===")
            print(string.format("  0x8000: %02X %02X %02X %02X", mem:read_u8(0x8000), mem:read_u8(0x8001), mem:read_u8(0x8002), mem:read_u8(0x8003)))
            print(string.format("  0xC000: %02X %02X %02X %02X", mem:read_u8(0xC000), mem:read_u8(0xC001), mem:read_u8(0xC002), mem:read_u8(0xC003)))
        end

        local scr = mach.screens[":screen"]
        if scr then
            print("=== SCREEN ===")
            print(string.format("  w=%d h=%d xscale=%.2f yscale=%.2f orientation=%s",
                scr.width, scr.height, scr.xscale, scr.yscale, tostring(scr.orientation)))
        end

        print("=== RENDER TARGETS ===")
        local rt = mach.render.targets[1]
        if rt then
            print(string.format("  target1: w=%d h=%d view=%s", rt.width, rt.height, tostring(rt.view_name)))
        end

        print("=== IOPORT FIELDS (P1/COIN/START) ===")
        for ptag, port in pairs(mach.ioport.ports) do
            for fname, field in pairs(port.fields) do
                if fname:find("P1") or fname:find("Coin") or fname:find("Start") or fname:find("Button") then
                    print(string.format("  port=%s field=%s mask=0x%X", ptag, fname, field.mask))
                end
            end
        end

        mach:exit()
    end
end)
