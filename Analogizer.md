# Analogizer support — SpaceFish (Taito F3)

Analog video and original-controller (SNAC) support for this Pocket port through the
[Analogizer](https://github.com/RndMnkIII/Analogizer/wiki) adapter, by
[RndMnkIII](https://x.com/RndMnkIII). The adapter itself (setup, revisions, configuration) is documented in the
[Analogizer wiki](https://github.com/RndMnkIII/Analogizer/wiki).

The game logic is DanimanX's SpaceFish, unchanged. This branch only adds the Analogizer layer around it, following the
same method as the earlier Analogizer ports (the Sega X Board `analogizer` branch is the template for the layer, the
CI workflows and this document).

**Scope: analog video RGBS (and RGsB) only; SNAC DB15, NES, SNES and PlayStation pads, for one or two players.** Y/C,
YPbPr, the 31 kHz scandoubler (scanlines, HQ2x), the analog sticks of the PlayStation pad and the N64, PC Engine and
GunCon readers are left out for now: SpaceFish uses all 308 M10K blocks and nearly all the LABs, and those stages need
RAM and logic that are not free. They can come back when there is room (see
[Lite and full builds](#lite-and-full-builds)).

**Status: it builds, fits and meets timing in GitHub Actions (run 50534124670, Quartus 23.1); not tested on
hardware.** It fits only because this branch also **removes the debug overlay of the core** (see
[Debug overlay removed](#debug-overlay-removed)): without that, even the lite layer did not fit.

## Before you use it

- **Remove any game cartridge from the Pocket.** This build powers the cartridge port and drives it for the
  Analogizer (`cartridge_adapter: 0`), even when `analogizer.bin` is absent.
- Settings are read from `Assets/analogizer/common/analogizer.bin` (created with the Analogizer Configurator).
  Without the file the defaults apply: RGBS output and no SNAC controller.
- This is a **separate core**, ID `danimanx.SpaceFish_Analogizer` (folders `Cores/danimanx.SpaceFish_Analogizer/` and
  `Assets/taitof3/danimanx.SpaceFish_Analogizer/`), so it installs **next to** the official SpaceFish and does not
  replace it. Both appear under the Taito F3 platform. The ROMs in `Assets/taitof3/common/` are shared. The **EEPROM
  saves are not**: the Pocket keeps them per core, in `Saves/taitof3/<core ID>/`. To keep your high scores and cabinet
  settings, copy the `.sav` files from `Saves/taitof3/danimanx.SpaceFish/` to
  `Saves/taitof3/danimanx.SpaceFish_Analogizer/`.

## Configuration file: analogizer.bin

The core declares data slot **10, "Analogizer config"** (`data.json`: file `analogizer.bin`, optional, address
`0xF7000000`). The Pocket loads `Assets/analogizer/common/analogizer.bin` into that window when the core starts, and the
layer keeps the first 32-bit word of it. The word is little-endian (`bridge_endian_little = 1`): the first byte of the
file is bits 7..0. This build reads it in `openFPGA_Pocket_Analogizer.v` and acts on these fields:

| Bits | Field | Values | What this build does |
|---|---|---|---|
| 4..0 | SNAC controller type | 0 none · **1 DB15** · **2 NES** · **3 SNES** · **9 DB15 fast** · **0xB SNES with A,B ↔ X,Y swapped** · 0xC / 0xD / 0xE NES / SNES / DB15 (PS/2 variants) · **0x10 PlayStation** · **0x11 PlayStation fast** · **0x12 / 0x13 PlayStation analog** | The types in bold are read. 0xC to 0xE read the pad as NES, SNES and DB15 (NES and SNES: one player only). 0x12 and 0x13 read the PlayStation pad like 0x10 and 0x11: **the analog sticks are not used**, only the D-pad and the buttons. 4 to 6 (PC Engine), 0x15 (N64) and the others are **not in this build**: the player assigned to SNAC gets an empty pad |
| 5 | Analogizer enable | | Ignored: the layer is always on while the core runs |
| 9..6 | Controller assignment | 0 SNAC P1 → P1 · 1 SNAC P1 → P2 · 2 SNAC P1/P2 → P1/P2 · 3 SNAC P1/P2 → P2/P1 | All four work: **2 is the two-player option** (the pad in SNAC port 1 is player 1 and the one in port 2 is player 2), 3 swaps them, 0 and 1 use one SNAC pad as player 1 or as player 2 |
| 13..10 | Video type | 0 RGBS · 1 RGsB · 2 YPbPr · 3 Y/C NTSC · 4 Y/C PAL · 5 to 9 scandoubler (none, scanlines 25 / 50 / 75 %, HQ2x) | **0 RGBS, 1 RGsB**. Every other value gives RGBS at 15 kHz (those stages are not in this build) |
| 14 | Blank Pocket screen | | Ignored (removed to save logic) |
| 15 | OSD | | Ignored |
| 31..16 | Unused here | | Ignored |

Only the first word is kept; the rest of the file, if any, is ignored (this build does not store it or read it back).

Examples (bytes in file order):

| Wanted | Word | File bytes |
|---|---|---|
| RGBS, SNES pad on player 1 | `0x00000003` | `03 00 00 00` |
| RGBS, NES pad on player 1 | `0x00000002` | `02 00 00 00` |
| RGBS, PlayStation pad on player 1 | `0x00000010` | `10 00 00 00` |
| RGBS, two SNES pads (players 1 and 2) | `0x00000083` | `83 00 00 00` |
| RGBS, two DB15 pads | `0x00000081` | `81 00 00 00` |
| RGBS, two PlayStation pads | `0x00000090` | `90 00 00 00` |
| RGBS, DB15 pad on player 1 | `0x00000001` | `01 00 00 00` |
| RGsB, SNES pad on player 1 | `0x00000403` | `03 04 00 00` |
| RGBS only, Pocket controls | `0x00000000` | `00 00 00 00` |

The Analogizer Configurator writes this file; one made by hand works too, for instance
`python3 -c "open('analogizer.bin','wb').write((0x403).to_bytes(4,'little'))"`. Without the file, or with all zeros, the
output is RGBS and the controls are the Pocket's.

## Video

The core's native raster is 320 × 224 (232 for some games) on a 432 × 262 total, with the pixel clock at
clk_sys / 8 (53.367 MHz / 8): **15.44 kHz horizontal, 58.94 Hz vertical**.

| Output | Notes |
|---|---|
| RGBS, RGsB | 15 kHz, native timing |
| YPbPr, Y/C, scandoubler (31 kHz, scanlines, HQ2x) | **Not in this build.** Choosing one of these in the Analogizer configuration gives RGBS at 15 kHz |

- **Vertical (TATE) games are not rotated on the analog output.** Ray Force, Gunlock, Gekirindan, Grid Seeker, Twin
  Cobra II and Space Invaders '95 are rotated by the Pocket scaler only; on a CRT they appear sideways unless the
  monitor is turned.
- The Core Settings scanline and aspect options act on the Pocket/Dock image only.
- The Pocket screen cannot be blanked in this build (the option is removed to save logic).
- The analog output is released while the core is loading ROM files, so a CRT loses sync until the game starts.

## SNAC controllers

**DB15, NES, SNES and PlayStation pads**, for one or two players. The DB15, NES and SNES pads are read by
`serlatch_gc.v` (type 9 is the fast DB15 variant) and the PlayStation pads by `analogizer_psx.sv` (type 0x10; 0x11 polls
faster). PC Engine, N64 and the GunCon are not in this build; choosing one of them leaves the assigned player with an
empty pad, because a SNAC type other than "none" replaces the Pocket controls of the players it is assigned to. Set
the type to one of the supported ones, or to none (0).

### One or two players

The game has two players and takes the second from the Pocket's player 2, so there are two ways to play with two:

- **Two SNAC pads:** set the controller assignment to **2** (SNAC P1/P2 → P1/P2) in the Analogizer configuration, with
  an adapter that has a second port. The pad in SNAC port 1 is player 1 and the pad in port 2 is player 2. Assignment
  **3** swaps them. One controller type is chosen for both ports. The NES, SNES and PlayStation readers do read two
  ports and the DB15 reader reads both players of its 24-bit shift, but no second pad has been tried on hardware.
- **One SNAC pad and a Dock controller:** assignment 0 puts the SNAC pad on player 1 and leaves the Pocket's player 2
  (a pad on the Dock, over USB or Bluetooth) as player 2. Assignment 1 does the opposite.

Player 2 has the same mapping as player 1, with two differences: **no turbo / auto-fire** (that setting only acts on
player 1) and **no pause** (Start + Select). Coin, start and the service switch are per player as the game reads them
(the service switch is shared: either L2 works).

### How the controls are mapped

Two steps. The SNAC reader turns the pad into the Pocket's own key layout (the same bits a Pocket or Dock controller
sends), and the core then maps those keys to the arcade controls exactly as it does for the Pocket (`pk_io.sv`). So a SNAC
pad behaves like the Pocket, including **turbo / auto-fire** (Core Settings) on buttons 1 to 4 of player 1. The table is
the same for player 1 and player 2.

| Arcade control | Pocket key | DB15 | NES | SNES | SNES swapped (0xB) | PlayStation |
|---|---|---|---|---|---|---|
| Joystick | D-pad | stick | D-pad | D-pad | D-pad | D-pad |
| Button 1 | Y | D | not available | Y | B | Square |
| Button 2 | B | B | B | B | Y | Cross |
| Button 3 | A | A | A | A | X | Circle |
| Button 4 | X | C | not available | X | A | Triangle |
| Button 5 | L1 | E | not available | L | L | L1 |
| Button 6 | R1 | F | not available | R | R | R1 |
| Insert coin | Select | Select | Select | Select | Select | Select |
| Start | Start | Start | Start | Start | Start | Start |
| Pause (player 1) | Start + Select | both | both | both | both | both |
| Service / test switch | L2 | not available | not available | not available | not available | L2 |

- A NES pad only reaches buttons 2 and 3, coin and start. Games that need button 1 or 4 want a SNES, DB15 or
  PlayStation pad. Do not connect a Zapper to the NES port 2: its lines are read as that player's buttons 1 and 4.
- **The PlayStation pad is the only one with a service button (L2).** For the other types, while a SNAC type is
  selected the pad **replaces** the Pocket controls of that player, so the Pocket's own L2 does not work either; set the
  type to none (0) to reach the service switch, or open the service menu from the game.
- The PlayStation pad is read **digitally**: the D-pad and the buttons; R2, L3 and R3 and the analog sticks (types 0x12
  and 0x13 included) do nothing in this build. The buttons are read from the same bytes in analog mode. Rumble is off.
- DB15 is read as the 24-bit shift of the Analogizer DB15 adapter, in this order: D, C, B, A, right, left, down, up for
  player 1, the same four directions for player 2, then F, E, select, start (see `rtl/serlatch_gc.v`).
- Type 0xB is a SNES pad with the A,B pair and the X,Y pair exchanged.
- Types 0xC to 0xE (the PS/2 variants) read the pad as NES, SNES and DB15; they have not been looked at beyond that.

## Install

Copy the packaged `Cores`, `Assets` and `Platforms` folders as described in the [README](README.md), then put
`analogizer.bin` in `Assets/analogizer/common/`. Game `.rom` files are generated as before with `tools/build_rom.py`.

## Source changes

| File | Change |
|---|---|
| `src/fpga/analogizer/` (new) | Analogizer layer: wrapper (`analogizer_layer.sv`), openFPGA_Pocket_Analogizer v1.4 RTL, SNAC readers, scandoubler, `.qip`, `.sdc` and Verilator benches (`sim/`). Copied from the Sega X Board `analogizer` branch (commit 1744606) |
| `src/fpga/analogizer/rtl/openFPGA_Pocket_Analogizer.v`, `..._SNAC.sv` | Macro `ANALOGIZER_LITE` removes the scandoubler, Y/C, YPbPr, N64, PC Engine and GunCon blocks; the PlayStation reader stays (see below) |
| `src/fpga/analogizer/rtl/hq2x.sv` | Full layer only: the `hq2x_buf` RAMs can be forced into MLAB with `ANALOGIZER_LINEBUF_MLAB` |
| `src/fpga/pocket_rtl/pk_io.sv`, `f3_pocket_top.sv` | **Player 2:** new input `pad_key2` (the Pocket's `cont2_key`) mapped to `joystick_1`, which the game logic already reads; before, `joystick_1` was never driven. This is in every build of the branch, so a Dock pad is player 2 even without an Analogizer |
| `src/fpga/pocket_rtl/f3_pocket_top.sv` | `dbg_overlay` forced off under `SPACEFISH_NO_DEBUG`. New `ana_*` outputs: a tap of the native raster, without registers (RGB, syncs, blanking, pixel enable on `clk_sys`) |
| `src/fpga/core/core_top.v` | Cartridge port driven by the layer instead of tied off; SNAC pads merged into players 1 and 2 (`cont1_key`, `cont2_key`); `analogizer.bin` written at `0xF7xxxxxx` (read-back and Pocket blanking only in the full layer) |
| `src/fpga/pocket_spacefish.qsf` | Adds `analogizer/analogizer.qip`, `ANALOGIZER_LITE=1`, `SPACEFISH_NO_DEBUG=1` and `ANALOGIZER_LINEBUF_MLAB=1` |
| `upstream/Arcade-taitoF3_MiSTer/rtl/rayforce_video.sv` | Macro `SPACEFISH_NO_DEBUG`: diagnostic page removed, raster timing kept |
| `apf/Cores/danimanx.SpaceFish_Analogizer/core.json` | Core renamed from `danimanx.SpaceFish` (new ID, new shortname), platform id `analogizer`, `cartridge_adapter` 0. The per-game files move with it, to `apf/Assets/taitof3/danimanx.SpaceFish_Analogizer/` |
| `apf/Cores/danimanx.SpaceFish_Analogizer/data.json` | Data slot 10, `analogizer.bin` at `0xF7000000` |
| `.github/workflows/analogizer-*.yml`, `tools/analogizer_ci/` (new) | CI, see [Build](#build) |
| `tools/package_pocket.py` | `--require-rbf`, so CI never packages an empty bitstream; the core folder is taken from `apf/Cores` and the zip is named `SpaceFish_Analogizer_Pocket_<version>.zip` |

The committed `Release/` tree (the official v1.2.1 package) is not modified.

### Lite and full builds

SpaceFish already uses all 308 M10K blocks of the Cyclone V (README) and about 62 % of the ALMs, and the QSF notes it
is tight on LABs. The scandoubler and HQ2x filter need line buffers (`hq2x_out` is 640 × 96 bits plus two 320 × 24 bit
buffers), and the Y/C and YPbPr encoders, the PlayStation, N64 and PC Engine readers and the GunCon add logic on top.

Measured in GitHub Actions (Quartus 23.1, same settings as the QSF): the official core alone takes **18,146 of 18,480
ALMs (98 %) and 308 of 308 M10K**. The first lite build added about 190 ALMs and failed in the fitter: *1859 LABs
required, the device has 1848*. So the lite layer is cut to the bone, and every cut below is there to win LABs.

The build in this branch is the **lite** one: the QSF defines `ANALOGIZER_LITE`, which

- removes the scandoubler, scanlines, HQ2x, Y/C and YPbPr stages in `openFPGA_Pocket_Analogizer.v`; the video type is
  forced to RGBS (or RGsB when chosen), at the game's native 15 kHz;
- removes the N64 and PC Engine (2/6 button and multitap) readers and the GunCon in
  `openFPGA_Pocket_Analogizer_SNAC.sv`; the serial-latch reader (DB15, NES, SNES) and the PlayStation pad reader stay;
- drops the stick merge in `analogizer_layer.sv` (the PlayStation analog sticks are not used, and the sticks'
  registers are optimised away); both SNAC players and all four assignments are kept;
- makes `analogizer.bin` write-only (no read-back, words 1 to 15 not kept) in `openFPGA_Pocket_Analogizer.v`;
- removes the **Blank Pocket screen** option in `core_top.v` (the Pocket screen always shows the game);
- and, in every build, the video tap in `f3_pocket_top.sv` has no registers of its own.

The full layer is still in the tree. To try it, run the workflow by hand with `variant = full` (it deletes the
`ANALOGIZER_LITE` line from the QSF before compiling); then `linebuf = mlab` builds the HQ2x line buffers in MLAB
(`ANALOGIZER_LINEBUF_MLAB`, about 140 MLABs by estimate) and `linebuf = auto` lets Quartus choose, which would need
M10K. Whether the full layer fits is unknown until that run finishes; this is the way to find out what resources are
missing before bringing Y/C, YPbPr and the scandoubler back.

### Clock constants

| Parameter | Value | Meaning |
|---|---|---|
| `MASTER_CLK_FREQ` | 53 367 188 | clk_sys = 74.25 MHz × 115 / 8 / 20 (sets the DB15/NES/SNES polling rate) |
| `LINE_LENGTH` | 320 | visible pixels |
| `NTSC_PHASE_INC` | 73 748 534 142 | round(315e6 / 88 × 2^40 / clk_sys), Y/C only (full layer) |
| `PAL_PHASE_INC` | 91 344 805 621 | round(4 433 618.75 × 2^40 / clk_sys) |
| `COLORBURST_RANGE` | 45 / 222 / 267 cycles | 0.84 µs start, 4.16 µs NTSC end, 5.0 µs PAL end after hsync |
| `N64_PADS` | 1 | one pad polled (full layer only) |

## Build

`.github/workflows/analogizer-build.yml` runs on every push to the `analogizer` branch (except Markdown-only changes)
and by hand (`workflow_dispatch`). Three jobs:

1. **sim**: the Verilator benches in `src/fpga/analogizer/sim` (layer merge, N64 Joybus engine, N64 on SNAC), including
   the N64 benches at SpaceFish's clock with one pad. They cover the full layer; the lite build removes the N64 engine.
2. **build**: `quartus_sh --flow compile pocket_spacefish` in the container `chriz2600/quartus-lite:23.1.1`. Fit and
   timing summaries are shown as annotations. A timing gate (`tools/analogizer_ci/check_timing.py`) fails the job if
   any setup, hold, recovery, removal or pulse-width slack is negative, and the failing paths are dumped.
3. **package**: `tools/package_pocket.py` makes the Pocket package with the new bitstream.

Artifacts are the reversed bitstream, the Quartus reports and the package (`SpaceFish-Analogizer`). A tag
`v*-analogizer.*` runs `analogizer-release.yml`, which turns the last successful, timing-clean build of that commit
into a pre-release (it refuses if `src`, `apf` or the packager changed since that build).

Results (GitHub Actions, Quartus 23.1, `analogizer` branch with `ANALOGIZER_LITE` and `SPACEFISH_NO_DEBUG`):

| | Official v1.2.1 (baseline run) | With Analogizer (lite, no debug overlay) |
|---|---|---|
| ALMs (of 18,480) | 18,146 (98 %) | 18,158 (98 %) |
| M10K blocks (of 308) | 308 | 308 (the lite layer uses none) |
| Registers | — | 19,512 |
| Worst slack, all checks | −0.635 ns (setup) | **+0.085 ns**, 0 of 100 checks failing (worst setup slack +1.023 ns) |

The official core itself reports a negative setup slack in this Quartus (−0.635 ns at the slow 0 °C corner and
−0.126 ns at 85 °C, on the PLL output counter 1 clock domain; measured by the `baseline` variant of the workflow).
This build has none. That is not an Analogizer effect: removing the debug logic shortens paths and frees logic, and the
fitter result of a design this full varies between builds. The CI timing gate defaults to `report`; `timing_gate=enforce`
refuses the package when any slack is negative.

### Debug overlay removed

The first lite build needed 1,859 LABs and the device has 1,848; after trimming the layer it needed 1,872, because the
core is at 98 % and Quartus' packing moves by a dozen LABs between builds. What made room was the core's own debug
logic. With `SPACEFISH_NO_DEBUG=1` (in the QSF):

- `rayforce_video.sv` keeps the raster timing (sync, blanking, `ce_pix`, the vblank interrupt) and loses the
  diagnostic page: hex readouts, palette dump and life column, with the hex font (315 → 32 ALUTs);
- the core setting **debug overlay** is ignored (`f3_pocket_top.sv`);
- the `dbg_*` counters that fed that page have no consumer and are removed by synthesis (about 600 registers in
  total, 19,439 → 18,844 in the synthesis report).

The game picture, audio and controls are not touched. To get the overlay back, delete the `SPACEFISH_NO_DEBUG` line
from the QSF (and the layer will probably stop fitting).

Synthesis of the lite layer (`analogizer-synth.yml`, usage by entity): about 315 ALUTs and 348 registers in total. The
biggest parts: the serial-latch pad reader `serlatch_game_controller` (128 ALUTs, 54 registers), the two `sync_fix`
blocks (35 + 35 ALUTs, 35 + 35 registers), the fractional strobe divider (32 + 32) and the clock-domain synchronizers
(about 100 registers). There is more to win there if the layer has to grow back: a hand-written DB15/NES/SNES reader, a
simpler strobe divider and no `sync_fix` would take it to roughly half. Room for Y/C, YPbPr and the scandoubler is a
different size of problem: the HQ2x line buffers alone need RAM that is not free (all 308 M10K are in use).

## Verification

- Verilator benches `sim/layer/run.sh` (298 checks), `sim/n64/run.sh` and `sim/n64/run_snac.sh`, including the
  SpaceFish configuration (`CLK_HZ=53367188`, one pad). Run in this branch and in CI.
- Verilator lint of the layer with and without `ANALOGIZER_LITE` (only the known Verilator-only complaints about
  `serlatch_gc.v` remain).
- Verilator lint of `core_top.v` with a port-only stub of `f3_pocket_top` generated from its real port list. The
  Quartus-only parts (`f3_pocket_top.sv`, the VHDL, the upstream RTL) cannot be linted this way: they are checked by
  the Quartus compile in CI.
- Not measured: anything on hardware.

To check on hardware: RGBS (and RGsB) at 15 kHz on a CRT, DB15, NES, SNES and PlayStation pads on players 1 and 2, the Pocket screen
blanking, that `analogizer.bin` loads, that the game still runs the same with the Analogizer active (audio, NVRAM
saves), and TATE games on the analog output. Y/C, YPbPr, the scandoubler and the other SNAC types are not part of this build.

## Licence

GPL-3.0-or-later, like the core. Component notices are kept in each file.
