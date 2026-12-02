-- MAME 0.289, UniBIOS 4.0, MV-2F. Run with fresh NVRAM for each case.
-- AERO_INPUT_CASE = credits | menu | selectmenu | multislot | playing.
-- The two multislot cases require Garou in slot 2.
if _G.aero_unibios_inputs then return end
_G.aero_unibios_inputs = true
local m = manager.machine
local cpu = m.devices[":maincpu"]
local mem = cpu.spaces.program
local case = assert(os.getenv("AERO_INPUT_CASE"))

local key = case == "selectmenu" and "Next Game" or "Coin 1"
local fields = {}
for _, port in pairs(m.ioport.ports) do
    for name, field in pairs(port.fields) do fields[name] = field end
end
local function press(name, value) assert(fields[name], name):set_value(value) end
local function require_value(ok, what)
    if not ok then error(what) end
end
local function credit(n)
    local arcade, bios = mem:read_u16(0x109b94), mem:read_u8(0xd00034)
    require_value(arcade == n and bios == n,
        string.format("expected %d credit(s), arcade=%d BIOS=%d", n, arcade, bios))
end
local function id() return mem:read_u16(0x108) end
local function in_game()
    return id() == 0x538 and mem:read_u16(0x10d110) == 1 and mem:read_u8(0x1016c0) ~= 0
end
local n, age, origin = 0, 0, nil
local function step()
    n = n + 1
    require_value(n < 15000, "timed out waiting for cartridge")
    if not origin then
        age = id() == 0x538 and age + 1 or 0
        if age >= 600 and mem:read_u8(0x10041c) == 0xff and cpu.state.CURPC.value < 0x100000 then
            origin = n
            credit(0)
        else return end
    end
    local t = n - origin
    if case == "multislot" then
        if t == 10 then press("Next Game", 1) end
        if t == 65 then press("Next Game", 0) end
        if t == 110 then
            require_value(id() == 0x253 and cpu.state.CURPC.value < 0x100000, "Garou did not take control")
            return true
        end
        return
    end
    local input = case == "credits" and "Next Game" or "Coin 1"
    if t == 10 or t == 110 then press(input, 1) end
    if t == 65 or t == 120 then press(input, 0) end
    if t == 90 then credit(1) end
    if t == 140 then credit(2) end
    if t == 160 then press("1 Player Start", 1) end
    if t == 170 then press("1 Player Start", 0) end
    if t == 360 then press("P1 A", 1) end
    if t == 370 then press("P1 A", 0) end
    if t == 900 then
        require_value(in_game(), "player did not reach level 1")
        credit(1)
        if case == "credits" then return true end
        if case == "playing" then
            press("Next Game", 1)
        else
            press(key, 1)
            press("1 Player Start", 1)
        end
    end
    if t == 955 then
        if case == "playing" then press("Next Game", 0)
        else press(key, 0) end
    end
    if t == 963 and case ~= "playing" then press("1 Player Start", 0) end
    if t == 980 and case ~= "playing" then
        local pc = cpu.state.CURPC.value
        require_value(pc >= 0xc1df00 and pc < 0xc1f000, "native menu did not open")
    end
    if t == 1020 then press("P1 C", 1) end
    if t == 1028 then press("P1 C", 0) end
    if t == 1120 then
        require_value(in_game() and cpu.state.CURPC.value < 0x100000, "level 1 did not resume")
        credit(1)
        return true
    end
end
emu.register_frame_done(function()
    local ok, result = pcall(step)
    if not ok or result then
        print("INPUT " .. (ok and "PASS" or "FAIL"), case, n, result)
        m:exit()
    end
end)
