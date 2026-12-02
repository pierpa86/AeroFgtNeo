-- MAME 0.289, aes -bios unibios40. Run once per AES_CASE (0 through 3).
-- Inputs exercise each setting through the actual menu. The lives tap observes
-- the arcade initialization before the current aircraft is deducted.
if _G.aero_aes_menu then return end
_G.aero_aes_menu = true
local m = manager.machine
local cpu = m.devices[":maincpu"]
local ram = cpu.spaces.program
local case = tonumber(os.getenv("AES_CASE") or "0")
local cases = {
    {rank=2, lives=3, dsw=0x02}, {rank=3, lives=4, dsw=0x3a},
    {rank=4, lives=1, dsw=0x1e}, {rank=1, lives=2, dsw=0x26}
}
local expected = assert(cases[case + 1])
local owner = case == 2 and "P2" or "P1"
local fields, events = {}, {}
for _, port in pairs(m.ioport.ports) do
    for name, field in pairs(port.fields) do fields[name] = field end
end
local function press(frame, button, duration, player)
    local field = assert(fields[(player or owner) .. " " .. button])
    events[frame] = function() field:set_value(1) end
    events[frame + (duration or 7)] = function() field:set_value(0) end
end

press(900, "Start", 130)
press(1060, "Down", 7, owner == "P1" and "P2" or "P1")
press(1100, "Down", 35)
for i = 0, 3 do press(1180 + 30*i, "Right") end
press(1300, "Left")
for i = 0, case do press(1340 + 30*i, "Right") end
press(1500, "Down")
press(1540, "Left")
for i = 0, case do press(1580 + 30*i, "Right") end
press(1720, "Down")
press(1780, case % 2 == 0 and "Start" or "A")
press(1960, "A")
if owner == "P2" then press(2010, "A", 7, "P1") end

local n, seen_rank, seen_lives = 0, false, false
local lives_tap = ram:install_write_tap(0x1070dc, 0x1070dd, "aes_lives", function(_, value)
    if n > 1780 and cpu.state.CURPC.value == 0x19782 and value == expected.lives then
        seen_lives = true
    end
end)
local function step()
    n = n + 1
    if n % 60 == 0 then lives_tap:reinstall() end
    if events[n] then events[n]() end
    if n == 890 or n == 1050 or n == 1480 or n == 1700 then
        assert(ram:read_u32(0x109b94) == 0x50000, "shared starting balance")
    end
    if n == 1050 then
        assert(ram:read_u8(0x10d27c) == 255, "opening Start must not confirm Game Start")
    elseif n == 1330 then
        assert(ram:read_u8(0x10081b) == 3, "difficulty wrap")
    elseif n == 1480 then
        assert(ram:read_u8(0x10081b) == case, "selected difficulty")
    elseif n == 1570 then
        assert(ram:read_u8(0x10081c) == 3, "lives wrap")
    elseif n == 1700 then
        assert(ram:read_u8(0x10081c) == case, "selected lives")
        assert(ram:read_u8(0x109b49) == expected.dsw, "latched arcade DIP bank")
    elseif n == 1850 then
        assert(ram:read_u16(0x10d004) == (owner == "P2" and 3 or 1), "player admission")
        assert(ram:read_u32(0x109b94) == (owner == "P2" and 0x30000 or 0x40000), "credit debit")
    end
    if n > 1850 and ram:read_u16(0x10d110) == 1 and ram:read_u16(0x109e44) == expected.rank then
        seen_rank = true
    end
    if n == 3500 then
        assert(seen_rank and seen_lives, "level one must use both selected settings")
        return true
    end
end
emu.register_frame_done(function()
    local ok, result = pcall(step)
    if not ok or result then
        print("AES MENU " .. (ok and "PASS" or "FAIL"), case, owner, n, result)
        m:exit()
    end
end)
