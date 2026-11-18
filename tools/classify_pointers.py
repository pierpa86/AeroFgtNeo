"""Classify ROM data pointer candidates from provenance runs.

Usage: classify_pointers.py main.bin candidates.txt prov1.txt [prov2.txt ...]
Writes analysis/data_pointers.txt.  A candidate is a pointer when it is read by one of
the address-consuming sites below (identified by reading the consuming code):
"""
import bisect
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import analyze68k  # noqa: E402

# reader instruction -> reason
POINTER_READERS = {
    0x017ffe: "palette fade records: destination palette address (move.l (a4)+,(a3)+, later movea.l)",
    0x008552: "attract demo object list (0x8552 movea.l (a6)+,a5 / add.w d1,($a,a5), ends at -1)",
}
# whole tables whose pointer-valued entries are relocated even if not every entry
# was observed being read: (start, end, stride)
POINTER_TABLES = [
]
# (DP_EXTRA, tools/aerofgt2neo.py) tables the provenance runs behind data_pointers.txt never
# reached, found with runs to both loops' final stage and ending and the test/check menus:
# written to analysis/data_pointers_extra.txt, used only when DP_EXTRA=1, so data_pointers.txt
# (and every build without the switch) stays as it was.  (start, end, stride, reason)
EXTRA_TABLES = [
    (0x057fdc, 0x058010, 8, "palette fade records: destination palette address - fade list 0 at"
                            " 0x57fd8, the night fleet's (stage script command 12, parameter 0; read at 0x17ffe)"),
    (0x011e98, 0x011e9c, 4, "lookup RAM destination of the ending's closing-text copy (the routine at 0x9e94"
                            " reads it at 0x9e9a; after the second loop's final stage)"),
    (0x029e92, 0x029ed6, 4, "test menu cursor: tile VRAM addresses per menu and line (the cursor routine"
                            " at 0x29e60, through the table at 0x29e82; read at 0x29e7a)"),
]

rom = open(sys.argv[1], "rb").read()
cands = [int(l, 16) for l in open(sys.argv[2]) if l.strip()]
seeds = [int(l, 16) for l in open(os.path.join(HERE, "..", "analysis", "code_seeds.txt"))
         if l.strip() and not l.startswith("#")]
prog = analyze68k.Program(rom, seeds)
starts = sorted(prog.ins)


def reader(pc):
    i = bisect.bisect_left(starts, pc) - 1
    while i >= 0 and starts[i] >= pc - 12:
        a = starts[i]
        if a < pc <= a + prog.ins[a].length + 4:
            return a
        i -= 1
    return None


ptr = {}
for path in sys.argv[3:]:
    for line in open(path):
        c, pc, _ = line.split()
        r = reader(int(pc, 16))
        if r in POINTER_READERS:
            ptr[int(c, 16)] = POINTER_READERS[r]
cset = set(cands)
for start, end, stride, why in POINTER_TABLES:
    for a in range(start, end, stride):
        if a in cset:
            ptr.setdefault(a, why)
out = os.path.join(HERE, "..", "analysis", "data_pointers.txt")
with open(out, "w") as f:
    f.write("# ROM data longs that are RAM/video pointers (tools/classify_pointers.py)\n")
    for a in sorted(ptr):
        f.write("%06x  %08x  # %s\n" % (a, struct.unpack_from(">I", rom, a)[0], ptr[a]))
print(len(ptr), "pointers")
extra = {}
for start, end, stride, why in EXTRA_TABLES:
    for a in range(start, end, stride):
        if a in cset and a not in ptr:
            extra[a] = why
out = os.path.join(HERE, "..", "analysis", "data_pointers_extra.txt")
with open(out, "w") as f:
    f.write("# ROM data longs that are RAM/video pointers, relocated only with DP_EXTRA=1"
            " (tools/classify_pointers.py EXTRA_TABLES)\n")
    for a in sorted(extra):
        f.write("%06x  %08x  # %s\n" % (a, struct.unpack_from(">I", rom, a)[0], extra[a]))
print(len(extra), "extra pointers (DP_EXTRA)")
