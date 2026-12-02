-- Run with -autoboot_script on ng_mv1 or ng_mv2f, using disposable NVRAM.
-- Snapshot the full physical bank just before the Aero Fighters HAL takes over.
local m = manager.machine
local cpu = m.devices[":maincpu"]
local space = cpu.spaces.program
local bios_image, frame, takeover_frame = nil, 0, nil
local touches, unlocks, first = 0, 0, nil
local frames = tonumber(os.getenv("BRAM_FRAMES") or "2600")
local takeovers = 0
local blocks = {}
local reads, virtual_reads, virtual_writes, snapshots = 0, 0, 0, false
local directory_reads, rank_reads, rank_block = 0, 0, nil
local first_read, first_virtual
local harness = os.getenv("BRAM_HARNESS")
if harness then dofile(harness) end
local function cart()
    local pc = cpu.state.CURPC.value
    return pc < 0x100000 or (pc >= 0x200000 and pc < 0x300000)
end
local function location(addr)
    return string.format("%06x@%06x", addr, cpu.state.CURPC.value)
end
local read = space:install_read_tap(0xd00000, 0xdfffff, "backup_read", function(addr, data, mask)
    if bios_image and not snapshots and cart() then
        if (addr == 0xd00046 and mask == 0xff) or addr == 0xd00108 or
            (addr >= 0xd00124 and addr <= 0xd0013a) then
            directory_reads = directory_reads + 1
            return
        end
        if rank_block and addr >= rank_block and addr < rank_block + 336 then
            rank_reads = rank_reads + 1
            return
        end
        reads = reads + 1
        first_read = first_read or location(addr)
    end
end)
local function virtual(addr)
    if bios_image and cart() then
        first_virtual = first_virtual or location(addr)
        return true
    end
end
local vr = space:install_read_tap(0x500000, 0x503fff, "tile_read", function(addr)
    if virtual(addr) then virtual_reads = virtual_reads + 1 end
end)
local vw = space:install_write_tap(0x500000, 0x503fff, "tile_write", function(addr)
    if virtual(addr) then virtual_writes = virtual_writes + 1 end
end)
local vector = space:install_write_tap(0x3a0012, 0x3a0013, "takeover", function()
    if cart() and space:read_u16(0x108) == 0x538 then
        takeovers = takeovers + 1
        if bios_image then return end
        local slot = space:read_u8(0xd00108)
        if slot < 6 and space:read_u16(0xd00124 + 4*slot) == 0x538 then
            local block = space:read_u16(0xd00126 + 4*slot)
            if block < 8 then rank_block = 0xd00320 + 4096*block end
        end
        bios_image = space:read_range(0xd00000, 0xd0ffff, 8)
        takeover_frame = frame
    end
end)
local lock = space:install_write_tap(0x3a001c, 0x3a001d, "unlock", function()
    if bios_image and not snapshots and cart() then unlocks = unlocks + 1 end
end)
local ram = space:install_write_tap(0xd00000, 0xdfffff, "backup", function(addr, data, mask)
    if bios_image and not snapshots and cart() then
        touches = touches + 1
        first = first or string.format("%06x@%06x", addr, cpu.state.CURPC.value)
        local offset = addr & 0xffff
        if mask & 0xff00 ~= 0 then blocks[offset] = true end
        if mask & 0xff ~= 0 then blocks[offset+1] = true end
    end
end)
local function finish()
    if snapshots then return end
    snapshots = true
    local after = space:read_range(0xd00000, 0xd0ffff, 8)
    local changed, unique, video_touched, video_changed = 0, 0, 0, 0
    local nonzero = 0
    for i = 1, #after do
        if bios_image:byte(i) ~= 0 then nonzero = nonzero + 1 end
        if after:byte(i) ~= bios_image:byte(i) then changed = changed + 1 end
        if blocks[i-1] then unique = unique + 1 end
        if i > 0x1000 and i <= 0x2000 then
            if blocks[i-1] then video_touched = video_touched + 1 end
            if after:byte(i) ~= bios_image:byte(i) then video_changed = video_changed + 1 end
        end
    end
    print(string.format("BRAM frames=%d unlocks=%d cart_writes=%d bytes_touched=%d bytes_changed=%d first=%s", frame - takeover_frame, unlocks, touches, unique, changed, first or "-"))
    print(string.format("D01000-D01FFF touched=%d changed=%d", video_touched, video_changed))
    print(string.format("other_cart_reads=%d first_read=%s tile_bus_reads=%d tile_bus_writes=%d first_tile=%s",
        reads, first_read or "-", virtual_reads, virtual_writes, first_virtual or "-"))
    print("bios_directory_reads=" .. directory_reads .. " ranking_reads=" .. rank_reads)
    print(string.format("bank_bytes=%d initial_nonzero=%d takeovers=%d", #after, nonzero, takeovers))
    local canary_ok = true
    if os.getenv("BRAM_CANARY") == "1" then
        local sample = string.rep(string.char(0xa5), 256)
        canary_ok = bios_image:sub(0xf001, 0xf100) == sample and after:sub(0xf001, 0xf100) == sample
        print("D0F000-D0F0FF canary=" .. tostring(canary_ok))
    end
    if canary_ok and #after == 65536 and takeovers == 1 and unlocks + touches + reads + changed + virtual_reads + virtual_writes == 0 then
        print("BRAM PASS")
    else
        print("BRAM FAIL")
    end
    m:exit()
end
-- End the observation at hand-back, before the BIOS updates its bookkeeping.
local leave = space:install_write_tap(0x3a0002, 0x3a0003, "handoff", function()
    if bios_image and cart() then finish() end
end)
emu.register_frame_done(function()
    frame = frame + 1
    vector:reinstall()
    leave:reinstall()
    lock:reinstall()
    ram:reinstall()
    read:reinstall()
    vr:reinstall()
    vw:reinstall()
    if takeover_frame and frame - takeover_frame >= frames then
        finish()
    end
end)
