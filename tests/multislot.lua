-- MAME 0.289, ng_mv1/ng_mv2f. SLOT_EXPECT=rotate|stay, SLOT_FRAMES=display frames.
-- SLOT_HARNESS can supply the standard input movie/bot for an active game.
if _G.aero_slot_monitor then return end
_G.aero_slot_monitor = true
local m = manager.machine
local cpu = m.devices[":maincpu"]
local sp = cpu.spaces.program
local taps = {}
local rotate = os.getenv("SLOT_EXPECT") == "rotate"
local limit = tonumber(os.getenv("SLOT_FRAMES") or "24000")
local frame, visits, returns, next_games, game_frames = 0, 0, 0, 0, 0
local active, pending, foreign_frames = false, false, 0
local bad_writes, sram_writes, unlocks, guard_hits, mismatches = 0, 0, 0, 0, 0
local bios, backup, entry_frames, mapped_id
local function pc() return cpu.state.CURPC.value end
local function tap(a, b, label, fn)
    taps[#taps+1] = sp:install_write_tap(a, b, label, fn)
end
local function check_memory()
    if bios ~= sp:read_range(0x10f300, 0x10ffff, 8) or backup ~= sp:read_range(0xd00000, 0xd0ffff, 8) then
        mismatches = mismatches + 1
    end
end
tap(0x3a0012, 0x3a0013, "aero_entry", function()
    if pc() >= 0x100000 or sp:read_u16(0x108) ~= 0x538 then return end
    if active or pending then mismatches = mismatches + 1 end
    active, visits, entry_frames = true, visits + 1, game_frames
    bios = sp:read_range(0x10f300, 0x10ffff, 8)
    backup = sp:read_range(0xd00000, 0xd0ffff, 8)
    print("AERO ENTER", frame, sp:read_u8(0x10fdae))
end)
tap(0x3a0002, 0x3a0003, "aero_return", function()
    if not active or pc() >= 0x100000 then return end
    check_memory()
    active, pending, foreign_frames = false, true, 0
    returns = returns + 1
    print("AERO RETURN", frame, game_frames - entry_frames)
end)
for page = 0x100000, 0x1f0000, 0x10000 do
    tap(page + 0xf300, page + 0xffff, "bios_wram_" .. page, function(addr)
        if active then
            if bad_writes == 0 then print("BIOS WRITE", string.format("%06x@%06x", addr, pc())) end
            bad_writes = bad_writes + 1
        end
    end)
end
tap(0xd00000, 0xdfffff, "aero_sram", function() if active then sram_writes = sram_writes + 1 end end)
tap(0x3a001c, 0x3a001d, "aero_unlock", function() if active then unlocks = unlocks + 1 end end)
tap(0x109054, 0x109055, "aero_irq", function()
    if active and pc() == 0x9e8 then game_frames = game_frames + 1 end
end)
-- The initial arcade RAM test runs before game frames. Watch the lowest 16
-- bytes of each reserved stack. A player coroutine must restart at its
-- own stack top after a game over.
for _, lo in ipairs({0x10f1b0,0x10ee20,0x10ec40,0x10ea60,0x10e880,0x10e6a0,0x10e4c0,0x10e30a}) do
    tap(lo, lo+15, "stack_guard_" .. lo, function(addr)
        if active and game_frames - entry_frames > 0 and pc() ~= 0x4aa and pc() ~= 0x516 then
            if guard_hits == 0 then print("STACK GUARD", string.format("%06x@%06x sp=%06x task=%d", addr, pc(), cpu.state.SP.value, sp:read_u16(0x109000))) end
            guard_hits = guard_hits + 1
        end
    end)
end
local harness = os.getenv("SLOT_HARNESS")
if harness then dofile(harness) end
emu.register_frame_done(function()
    frame = frame + 1
    local id = sp:read_u16(0x108)
    if mapped_id ~= id then
        for _, t in ipairs(taps) do t:reinstall() end
        mapped_id = id
    end
    if pending and pc() < 0x100000 then
        if id ~= 0 and id ~= 0xffff and id ~= 0x538 then
            foreign_frames = foreign_frames + 1
            if foreign_frames == 60 then
                pending, next_games = false, next_games + 1
                print("NEXT GAME", frame, string.format("%04x", id))
            end
        end
    end
    if frame >= limit then
        if active then check_memory() end
        print("frames/entries/returns/next/game_frames", frame, visits, returns, next_games, game_frames)
        print("bios_writes/backup_writes/unlocks/stack_guard/mismatches", bad_writes, sram_writes, unlocks, guard_hits, mismatches)
        local lifecycle = rotate and visits >= 2 and next_games >= 2 or not rotate and visits == 1 and returns == 0
        local good = lifecycle and game_frames > 1000 and bad_writes + sram_writes + unlocks + guard_hits + mismatches == 0
        print(good and "SLOT PASS" or "SLOT FAIL")
        m:exit()
    end
end)
