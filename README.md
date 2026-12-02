# Aero Fighters for the Neo Geo MVS (aerofgtn)

A conversion of Video System's 1992 arcade game *Aero Fighters* (MAME set `aerofgt`) into a Neo Geo MVS cartridge set that runs on real Neo Geo hardware, on the MiSTer Neo Geo core and in MAME.

## Goal

The goal is the original game, not a remake. The arcade's own 68000 program runs on the Neo Geo's 68000. A hardware abstraction layer (HAL) translates its video, sound and input hardware into Neo Geo equivalents.

The project holds itself to these rules:

- **Real cartridge limits.** The main set fits a real PROGBK1 program board and CHA256 graphics board. No emulator-only hardware is needed.
- **Same game logic, frame for frame.** The game's RAM matches the arcade's frame by frame in the deterministic tests. Game speed and music tempo are the original's, in real time.
- **Measured against the arcade.** Every change is profiled against the original arcade game running the same input movies.
- **MVS target.** The default cartridge keeps live game data in work RAM, LSPC VRAM and P-ROM. The BIOS retains its reserved work area. The game unlocks backup RAM only to commit a changed ranking to its BIOS-assigned block.

## Features

- **AES home menu.** Start on either controller during attract opens the menu on the original red title screen. Up and Down select a row. Left and Right cycle through the cartridge’s MVS Soft DIP choices for difficulty and lives. Defaults are Normal and 3 lives. A or Start on Game Start confirms using the controller that opened the menu. A cold boot supplies five shared credits.

- **Startup.** After the Neo Geo BIOS hands over to the cartridge, the first game screen is the original Video System logo. The cartridge skips the arcade memory tests, their startup sound, their results screen and the regional notice. It still clears game RAM and tilemaps and initializes the original game tasks.
- **Persistent MVS rankings.** All ten arcade entries, including initials, are restored at startup and saved when name entry finishes. A second checked copy preserves the previous ranking across an interrupted update.

- **Automatic MVS slot rotation.** When a demo finishes with another populated slot and no pending game credit, Aero Fighters returns to the BIOS. A cabinet with one cartridge continues the arcade attract loop.
- **The complete arcade game.** All nations (pilots), stages, bosses, attract mode and two-player play.
- **Original sound.** The arcade's Z80 sound program is patched to drive the Neo Geo's YM2610, with the arcade's own timing.
- **Video conversion on the Neo Geo.** The arcade's two scrolling tilemaps, its sprites and its palette are converted in real time into Neo Geo sprite columns, the fix layer and Neo Geo palettes.
- **Graphics converted at build time.** The arcade's tile and sprite graphics become the Neo Geo C, S and V ROMs. Common sprite shapes are precomputed into ROM templates.
- **Timing model detected at boot.** One ROM runs on both MAME and the MiSTer core. It measures the machine's interrupt timing when it starts.
- **Neo Geo integration.** The set has its own NGH number (0x0538, unused by any released title). Universe BIOS soft dips work, including the arcade's free play (FREE PLAY ON, the last option), and the cartridge includes the system font and rotating NEO-GEO logo tiles. On UniBIOS 4.0 in MVS mode, P1 Coin + Start or Select + Start opens the native menu. Press C to resume. On an MV-2F with one cartridge, Select can add credit. With two cartridges, Select follows the BIOS slot policy during attract. Hold P1 Start + A+B+C+D for two seconds and release for a soft reboot.
- **A MAME-only "assist" set (`aerofgtna`).** It adds an emulated board that performs the video conversion. That makes it pixel exact against the arcade at a constant two-frame offset. It is a reference for testing and cannot exist as a real cartridge.

## Requirements

- Linux with Python 3 (tested with 3.14), NumPy and Pillow.
- The vasm assembler, built for 68000 (Motorola syntax) and Z80 (oldstyle syntax), in `third_party/vasm`. It is not part of this repository: download the source from http://sun.hasenbraten.de/vasm/ and unpack it there.
- ROM sets you own, placed in `mame_roms/`:
  - `aerofgt.zip`: the Aero Fighters arcade set.
  - `sonicwi3.zip` or any other Neo Geo MVS set: the converter reuses its BIOS security block.
  - `goalx3-system-tiles.zip` or `goalx3.zip` supplies the three verified system graphics prefixes.
  - `neogeo.zip`: the Neo Geo BIOS, to run the result.
- For running it: MAME with the `aerofgtn` driver entry (see below), or a MiSTer with the Neo Geo core.

- MAME, for making the emblem image below. Any recent MAME with the `aerofgt` driver works.

Build vasm once:

```sh
cd third_party/vasm
make CPU=m68k SYNTAX=mot
make CPU=z80 SYNTAX=oldstyle
```

## Building

Make the Video System emblem image once. The release build keeps the previous low sprite codes available to the ranking scene. The image is copyrighted artwork, so it is not part of this repository. The tool takes it from your own `aerofgt.zip`: it runs the arcade set in MAME to the attract mode's logo screen, crops the emblem and writes `tools/vslogo.png`.

```sh
python3 -I tools/make_vslogo.py --mame mame --rompath mame_roms
```

It takes about half a minute. `--mame` names your MAME executable if it is not on the path as `mame`.

Then build the cartridge set.

Run the converter from the project root:

```sh
python3 -I tools/aerofgt2neo.py --aerofgt mame_roms/aerofgt.zip --secref mame_roms/sonicwi3.zip --out out
```

This builds the backup-RAM-safe MVS cartridge. Its settings are the direct video path (`AEROFGT_DIRECT=1`) and the release's switches (`AEROFGT_DEFS`, listed as `RELEASE_DEFS` at the top of `tools/aerofgt2neo.py`). The default cartridge also supports omitting the optional `UB_LOGO` switch. Set `AEROFGT_LEGACY_BRAM=1` only to reproduce fz75 or run the historical experiments with disposable NVRAM. Those cartridge builds can overwrite other games’ saves.

The build takes a few seconds. It writes:

| Output | Contents |
|---|---|
| `out/aerofgtn/` and `out/aerofgtn.zip` | The cartridge set: `538-p1.p1`, `538-s1.s1`, `538-m1.m1`, `538-v1.v1`, `538-c1.c1`, `538-c2.c2` |
| `out/aerofgtna/` and `out/aerofgtna.zip` | The MAME-only assist set |
| `out/aerofgtn_driver.txt` | The MAME `ROM_START` block with CRCs and SHA1s |
| `out/build/` | Build logs, the HAL listing `hal.lst`, intermediate binaries |

`AEROFGT_LEGACY_BRAM=1 AEROFGT_DIRECT=0 AEROFGT_DEFS=` makes the historical plain build. It is kept byte-identical between changes as a regression check.

New work is added behind `AEROFGT_DEFS` switches. A build with a new switch turned off must be byte-identical to the previous release.

### UniBIOS cartridge tiles

The default MVS build looks beside `aerofgt.zip` for `goalx3-system-tiles.zip`, then `goalx3.zip`. Use `--system-tiles PATH` for a donor stored elsewhere. The converter reads and verifies the first 24,576 bytes of `209-s1.s1` and the first 3,712 bytes of each C ROM. A ZIP containing just those three prefixes with their original entry names also works.

The S ROM holds the donor font at `0x000–0x2ff`, with `0xfff` transparent. The C ROMs hold the 58 system logo tiles at `0x000–0x039` and transparent tiles through `0x0ff`. The cartridge keeps the fast game startup. The native UniBIOS menu uses the cartridge font and leaves the game visible around it.

The converter preserves the previous HUD's 308 supported sprites and all tilemap cells listed in `analysis/s_tiles.txt`. The 128 KiB S ROM has room for 749 fewer optional 8×8 scenery patterns from the old cache. Their source artwork remains in the C ROM backgrounds. An untested scene that requests one of these patterns as a single FIX cell could render differently. An old MAME save can contain tile numbers from the previous layout. The workspace launchers use the converted saves.

### Expected checksums

The published candidate `out/aerofgtn.zip` has SHA-256 `b92096db85502cf1f3d93a318981fcf44410b9384f4d4c6819d72a43cd4cb0a1`. The builder fixes the ZIP entry order, timestamps, permissions and compression level. To reproduce the ZIP byte for byte, use the same DEFLATE implementation. The reference build used CPython 3.15.2 on Windows with zlib-ng 2.2.4, NumPy 2.5.5, Pillow 13.0.0, vasm 2.0f and `spf2ng.zip` as the security donor. With other compressors, verify the six extracted ROMs against the table below.

The build command above, with the emblem image made by `tools/make_vslogo.py`, produces exactly these files. If yours differ, check that your `aerofgt.zip` is the MAME dump the converter expects; it stops with an error if a file's CRC is wrong. The Neo Geo set given with `--secref` does not change them: `sonicwi3.zip` and `sonicwi2.zip` give the same files.

The cartridge set, `out/aerofgtn/` (backup-RAM-safe layout):

| File | Size | CRC32 | SHA1 |
|---|---|---|---|
| `538-p1.p1` | 1,048,576 | `a795c239` | `911ee7e2a3f4e5dd035c43ca98b020f8bc12340e` |
| `538-s1.s1` | 131,072 | `a8fb89ad` | `7d4ed43d89937b7c4c16676862e04f4c882f6d89` |
| `538-m1.m1` | 131,072 | `475aa867` | `94aea6b9d89ccfe7b354b7331599ae8475d0193a` |
| `538-v1.v1` | 2,097,152 | `b72e6abe` | `a7276d1cb693286fe87f945c9254e2f62bf28acb` |
| `538-c1.c1` | 8,388,608 | `0384870a` | `e000db5c3906212163c4c86a7f2f3eb94d5cf20a` |
| `538-c2.c2` | 8,388,608 | `d0cabe5b` | `2b0b63a4e72cef83d4763878890d03298fc0bd04` |

The MAME-only assist set, `out/aerofgtna/`, made by the same command:

| File | Size | CRC32 | SHA1 |
|---|---|---|---|
| `538a-p1.p1` | 1,048,576 | `39721ffe` | `78288e5072cb09fe4f38b10dc61716744cc53c48` |
| `538a-t1.bin` | 1,048,576 | `5bcd6831` | `1479c87dc3454203e1df16dc59f5180434e98fcb` |
| `538a-t2.bin` | 4,194,304 | `2f66876b` | `db7c4ecc7b562f4d27df08400c46aa9c1cc38b95` |

To check a build:

```sh
sha1sum out/aerofgtn/* out/aerofgtna/*
```

## Running

**MAME.** Add the `aerofgtn` set to `src/mame/snk/neogeo.cpp` using `out/aerofgtn_driver.txt`, list it in `mame.lst`, and rebuild MAME. The assist set needs the `aerofgtn_assist_state` driver class. Then run:

```sh
mame aerofgtn -rompath "out;mame_roms"
```

**MiSTer.** Copy the six `538-*` files into a folder under `games/NeoGeo/` and add an `aerofgtn` entry to that folder's `romsets.xml`, as for other Neo Geo conversions. The MVS system type is required. Both the stock MVS BIOS and Universe BIOS work.

## Testing

The test tools live in `tests/` and `work/play/`. The main ones:

- **MVS slot rotation.** `tests/multislot.lua` checks repeated cartridge handoffs, the full BIOS work area, backup RAM and the relocated stack boundaries. See [the multislot verification](tests/multislot.md).
- **MVS backup RAM.** `tests/backup_ram.lua` checks cartridge accesses and compares the full bank before and after the run. See [the cartridge verification](tests/backup_ram.md).
- **RAM equivalence (legacy layouts).** `tests/harness.lua` plays an input movie and dumps RAM each frame, on the arcade and on the conversion. `tests/compare_state.py` compares the two.
- **Slowdown and lag.** `work/play/fp/runlag.sh` measures slowdown (frames where the game's logic misses a vblank), late sprite sets, sprite drops and overruns on a movie.
- **The profile matrix.** `work/play/fp/matrix.sh` runs two-player games with autofire and boss bombs for every nation and three seeds, on the conversion and the arcade, and reports by stage and boss fight.

## Current status

The default cartridge has been tested in MAME on MV-1, MV-2F and MV-4F. Physical MVS and MiSTer testing is pending. The performance figures below describe the upstream **fz75** release (2026-11-17). That release runs on the MiSTer and in MAME, has been played through on both, and has no known reboots or display faults.

Slowdown is the share of frames where the game's logic misses a vblank, so the game runs slower for that frame. The original arcade slows down too. In the profile matrix, the conversion slows down less than the arcade in every nation:

| Nation | Conversion slowdown | Arcade slowdown |
|---|---|---|
| 0 | 1.25% | 3.31% |
| 1 | 1.61% | 6.12% |
| 2 | 3.60% | 8.81% |
| 3 | 3.64% | 7.69% |

The conversion is also ahead of the arcade at every load in the night fleet, the densest stage, including its most crowded moments. Sprite sets shown one frame late average 7.5 to 13% of frames. Dropped sprite frames are 0.03 to 0.08% of frames, mostly in the densest boss fights: a sprite set that runs out of columns beside the shown set is finished in that set's columns once its flip frees them, with its records split so that the draw order stays exact. Overruns past the vblank deadline number 1 to 5 per 600,000 frames in nations 0 to 2 and 24 in nation 3.

The detailed engineering record, with every experiment and its measurements, is `work/catalog/AUDIT.md`.

## Legal

*Aero Fighters* (*Sonic Wings*) is copyright 1992 Video System Co., Ltd. Neo Geo, MVS and the Neo Geo BIOS are trademarks and copyright of SNK. This project is not affiliated with or endorsed by either company.

This repository contains no game or BIOS ROM data. The converter reads ROM sets you supply and builds the cartridge files locally. You must own the original *Aero Fighters* arcade board and a Neo Geo MVS cartridge to use their ROMs legally. The converted set is derived from those ROMs and must not be distributed.

The converter copies the BIOS security block from a Neo Geo set you own. No SNK code is included in the project's own source.

The repository also leaves out the Video System emblem image used for the Universe BIOS splash (`tools/make_vslogo.py` makes it from your own ROMs), all screenshots and captures of the game, and all dumps and disassemblies of the original program. `.gitignore` enforces this.

Third-party components keep their own licences and are not included. vasm is by Volker Barthelmann and Frank Wille, and is free for non-commercial use under its own terms. MAME is distributed under the GPL-2.0 licence, which applies to the driver changes made to `neogeo.cpp`.

The project's own source code is licensed under the GNU General Public License, version 3. See `LICENSE`.
