-- Run two separate MAME processes with the same disposable -nvram_directory.
-- Set RANK_TEST_DATA to a temporary file and RANK_MODE to write, then read.
-- For the display check use ng_mv1, which shows the complete rankings in attract.
if _G.aero_ranking_test then return end
_G.aero_ranking_test = true
local machine = manager.machine
local cpu = machine.devices[":maincpu"]
local mem = cpu.spaces.program
local live, size = 0x10d1ae, 160
local path = assert(os.getenv("RANK_TEST_DATA"))
local mode = assert(os.getenv("RANK_MODE"))
assert(mode == "read" or mode == "write")
local p2 = os.getenv("RANK_P2") == "1"
local score = tonumber(os.getenv("RANK_SCORE") or "4321")
local prefix = p2 and "P2 " or "P1 "
local stick = machine.ioport.ports[p2 and ":edge:joy:JOY2" or ":edge:joy:JOY1"].fields
local frame, active_frames, writes, illegal = 0, 0, 0, 0
local inserted, committed, displayed = false, false, false
local function table_at(address)
    return mem:read_range(address, address + size - 1, 8)
end
local function active()
    return mem:read_u16(0x108) == 0x538 and cpu.state.CURPC.value < 0x100000
end
local function game_block()
    local slot = mem:read_u8(0xd00108)
    if slot >= 6 or mem:read_u16(0xd00124 + 4*slot) ~= 0x538 then return end
    local block = mem:read_u16(0xd00126 + 4*slot)
    if block < 8 then return 0xd00320 + 4096*block end
end
local watch = mem:install_write_tap(0xd00000, 0xdfffff, "rank_bounds", function(addr, data)
    if not active() then return end
    local block = game_block()
    if not block or addr < block or addr >= block + 336 then
        illegal = illegal + 1
        return
    end
    writes = writes + 1
    if addr == block + 166 and data == 0x5231 then committed = true end
end)
local screen = mem:install_read_tap(live, live + size - 1, "rank_display", function()
    local pc = cpu.state.CURPC.value
    if pc >= 0xa8c0 and pc < 0xac2c then displayed = true end
end)
local expected
if mode == "read" then
    local file = assert(io.open(path, "rb"))
    expected = file:read("*a")
    file:close()
    assert(#expected == size)
end
emu.register_frame_done(function()
    frame = frame + 1
    watch:reinstall()
    screen:reinstall()
    if frame > 32000 or illegal > 0 then
        print("RANK FAIL", mode, frame, writes, illegal)
        machine:exit()
        return
    end
    if not active() then return end
    active_frames = active_frames + 1
    if mode == "read" then
        if displayed and table_at(live) == expected and writes == 0 then
            print("RANK READ PASS", frame)
            machine:exit()
        end
        return
    end
    if active_frames <= 1350 then
        machine.ioport.ports[":AUDIO_COIN"].fields["Coin 1"]:set_value(active_frames >= 600 and active_frames < 607 and 1 or 0)
        machine.ioport.ports[":edge:joy:START"].fields[p2 and "2 Players Start" or "1 Player Start"]:set_value(active_frames >= 680 and active_frames < 688 and 1 or 0)
        stick[prefix.."A"]:set_value(active_frames >= 820 and active_frames % 30 < 8 and 1 or 0)
    end
    if not inserted and active_frames > 1200 and frame > 1500 and mem:read_u16(0x10d090) == (p2 and 2 or 1) then
        -- Seed the final player score. Ranking insertion and initial entry run normally.
        mem:write_u32(p2 and 0x10d088 or 0x10d082, score)
        inserted = true
    end
    if mem:read_u8(0x10d264) ~= 0 then
        stick[prefix.."Right"]:set_value(frame % 26 < 5 and 1 or 0)
        stick[prefix.."A"]:set_value(frame % 75 < 6 and 1 or 0)
    end
    if committed then
        local saved = table_at(live)
        local found = false
        for i = 0, 9 do
            if mem:read_u32(live + 16*i + 4) == score then found = true end
        end
        assert(inserted and found and saved == table_at(assert(game_block())))
        local file = assert(io.open(path, "wb"))
        file:write(saved)
        file:close()
        print("RANK WRITE PASS", frame, writes)
        machine:exit()
    end
end)
