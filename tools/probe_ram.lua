-- Probe Floor 1 active gameplay (after jingle & maze draw complete)
local mach = manager.machine
local mem = mach.devices[":maincpu"].spaces["program"]
local ports = {
    coin  = mach.ioport.ports[":COINS"].fields["Coin 1"],
    start = mach.ioport.ports[":BUTTONS"].fields["1 Player Start"],
    btn1  = mach.ioport.ports[":BUTTONS"].fields["P1 Button 1"],
    up    = mach.ioport.ports[":P1"].fields["P1 Up"],
    down  = mach.ioport.ports[":P1"].fields["P1 Down"],
    left  = mach.ioport.ports[":P1"].fields["P1 Left"],
    right = mach.ioport.ports[":P1"].fields["P1 Right"],
}

local frame = 0
local snaps = {}

local function read_ram(lo, hi)
    local t = {}
    for a = lo, hi do t[a] = mem:read_u8(a) end
    return t
end

local function dump_diff(label, a, b, lo, hi)
    local diffs = {}
    for addr = lo, hi do
        if a[addr] ~= b[addr] then
            table.insert(diffs, string.format("%04X:%02X->%02X", addr, a[addr], b[addr]))
        end
    end
    print(string.format("=== DIFF %s (%d bytes) ===", label, #diffs))
    print("  " .. table.concat(diffs, " ", 1, math.min(#diffs, 100)))
end

local function dump_active_entities()
    print("=== ACTIVE ENTITIES (frame " .. frame .. ") ===")
    local bases = {0x1F00, 0x1F20, 0x1F40, 0x1F60}
    for b = 0x2000, 0x2760, 0x20 do table.insert(bases, b) end
    for i, base in ipairs(bases) do
        local typ = mem:read_u8(base + 5)
        local spr = mem:read_u8(base + 0x1A)
        local sx  = mem:read_u8(base + 0x16)
        local sy  = mem:read_u8(base + 0x17)
        if typ ~= 0 or (spr ~= 0) or (sx ~= 0xF9) then
            local bytes = {}
            for o = 0, 0x1F do table.insert(bytes, string.format("%02X", mem:read_u8(base + o))) end
            print(string.format("  slot%02d %04X (typ=%02X spr=%02X): %s", i-1, base, typ, spr, table.concat(bytes, " ")))
        end
    end
end

emu.register_frame_done(function()
    frame = frame + 1
    for _, p in pairs(ports) do p:set_value(0) end

    if frame >= 360 and frame <= 368 then ports.coin:set_value(1) end
    if frame >= 400 and frame <= 408 then ports.start:set_value(1) end

    -- At frame 900 we are well inside Floor 1 active gameplay
    if frame == 900 then
        dump_active_entities()
        print("=== $1000-$10FF (non-zero) ===")
        local nz = {}
        for a = 0x1000, 0x10FF do
            local v = mem:read_u8(a)
            if v ~= 0 then table.insert(nz, string.format("%04X=%02X", a, v)) end
        end
        print("  " .. table.concat(nz, " "))
        snaps.idle = read_ram(0x1000, 0x27FF)
    elseif frame >= 901 and frame <= 920 then
        ports.right:set_value(1)
    elseif frame == 921 then
        snaps.right = read_ram(0x1000, 0x27FF)
        dump_diff("IDLE->RIGHT (20f)", snaps.idle, snaps.right, 0x1000, 0x27FF)
    elseif frame >= 925 and frame <= 940 then
        ports.btn1:set_value(1)
    elseif frame == 932 then
        snaps.sword = read_ram(0x1000, 0x27FF)
        dump_diff("RIGHT->SWORD", snaps.right, snaps.sword, 0x1000, 0x27FF)
    elseif frame == 950 then
        mach:exit()
    end
end)
