# Analogizer support — SpaceFish (Taito F3)

Analog video and original-controller (SNAC) support for this Pocket port through the
[Analogizer](https://github.com/RndMnkIII/Analogizer/wiki) adapter, by
[RndMnkIII](https://x.com/RndMnkIII). The adapter itself (setup, revisions, configuration) is documented in the
[Analogizer wiki](https://github.com/RndMnkIII/Analogizer/wiki).

The game logic is DanimanX's SpaceFish, unchanged. This branch only adds the Analogizer layer around it, following the
same method as the earlier Analogizer ports (the Sega X Board `analogizer` branch is the template for the layer, the
CI workflows and this document).

**Scope (first version): analog video RGBS only, and SNAC DB15, NES and SNES on player 1.** Y/C, YPbPr, the 31 kHz
scandoubler (scanlines, HQ2x) and the PlayStation, N64 and PC Engine controllers are left out for now: SpaceFish uses
all 308 M10K blocks and most of the LABs, and those stages need RAM and logic that are not free. They can come back
when there is room (see [Lite and full builds](#lite-and-full-builds)).

**Status: the code is complete, but it does not fit yet.** Even the lite build needs more LABs than the device has
(1872 required, 1848 available, in the last run): the official core already fills the FPGA (98 % of the ALMs), so there
is no room for the layer until logic is freed elsewhere (see [Where to find room](#where-to-find-room)). Nothing has
been tested on hardware.

## Before you use it

- **Remove any game cartridge from the Pocket.** This build powers the cartridge port and drives it for the
  Analogizer (`cartridge_adapter: 0`), even when `analogizer.bin` is absent.
- Settings are read from `Assets/analogizer/common/analogizer.bin` (created with the Analogizer Configurator).
  Without the file the defaults apply: RGBS output and no SNAC controller.
- The core keeps the ID `danimanx.SpaceFish`, so this package **replaces** the official one in `Cores/`. Keep the
  official release elsewhere if you want to go back.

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

**DB15, NES and SNES** (the serial-latch controllers). PC Engine, PlayStation, N64 and the GunCon are not in this
build. **Choosing one of them in the configuration leaves the assigned player with no input at all** (the SNAC type is
not "none", so the Pocket's own controls are replaced by an empty pad); set the controller type to DB15, NES or SNES, or
to none. The game only uses **player 1**, so assign SNAC P1 to Pocket P1 in the Analogizer configuration. A SNAC
pad assigned to a player replaces the Pocket controls for that player. Player 2 is not wired in this port.

The SNAC pad reaches the core in the Pocket's key layout, so the buttons follow the table in the
[README](README.md#default-controls):

| Pocket key | Function in this core |
|---|---|
| D-pad | 8-way joystick |
| Y, B, A, X | Buttons 1, 2, 3, 4 |
| L1, R1 | Buttons 5, 6 |
| Select | Insert coin |
| Start | 1P start |
| L2 | Service / test switch |

The Taito F3 library has no light-gun games, so the GunCon is not needed here.

## Install

Copy the packaged `Cores`, `Assets` and `Platforms` folders as described in the [README](README.md), then put
`analogizer.bin` in `Assets/analogizer/common/`. Game `.rom` files are generated as before with `tools/build_rom.py`.

## Source changes

| File | Change |
|---|---|
| `src/fpga/analogizer/` (new) | Analogizer layer: wrapper (`analogizer_layer.sv`), openFPGA_Pocket_Analogizer v1.4 RTL, SNAC readers, scandoubler, `.qip`, `.sdc` and Verilator benches (`sim/`). Copied from the Sega X Board `analogizer` branch (commit 1744606) |
| `src/fpga/analogizer/rtl/openFPGA_Pocket_Analogizer.v`, `..._SNAC.sv` | Macro `ANALOGIZER_LITE` removes the scandoubler, Y/C, YPbPr, PlayStation, N64, PC Engine and GunCon blocks (see below) |
| `src/fpga/analogizer/rtl/hq2x.sv` | Full layer only: the `hq2x_buf` RAMs can be forced into MLAB with `ANALOGIZER_LINEBUF_MLAB` |
| `src/fpga/pocket_rtl/f3_pocket_top.sv` | New `ana_*` outputs: a tap of the native raster, without registers (RGB, syncs, blanking, pixel enable on `clk_sys`) |
| `src/fpga/core/core_top.v` | Cartridge port driven by the layer instead of tied off; SNAC pads merged into player 1; `analogizer.bin` written at `0xF7xxxxxx` (read-back and Pocket blanking only in the full layer) |
| `src/fpga/pocket_spacefish.qsf` | Adds `analogizer/analogizer.qip`, `ANALOGIZER_LITE=1` and `ANALOGIZER_LINEBUF_MLAB=1` |
| `apf/Cores/danimanx.SpaceFish/core.json` | Platform id `analogizer`, `cartridge_adapter` 0 |
| `apf/Cores/danimanx.SpaceFish/data.json` | Data slot 10, `analogizer.bin` at `0xF7000000` |
| `.github/workflows/analogizer-*.yml`, `tools/analogizer_ci/` (new) | CI, see [Build](#build) |
| `tools/package_pocket.py` | `--require-rbf`, so CI never packages an empty bitstream |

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
- removes the PlayStation, N64, PC Engine (2/6 button and multitap) readers and the GunCon in
  `openFPGA_Pocket_Analogizer_SNAC.sv`; the serial-latch reader (DB15, NES, SNES) stays;
- drops the stick merge and SNAC player 2 in `analogizer_layer.sv` (the assignment "SNAC P1/P2 → P2/P1" feeds P1 from
  SNAC P1);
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

Results of the first run (to be filled in from the workflow artifacts):

| | Official v1.2.1 (baseline run) | With Analogizer (lite) |
|---|---|---|
| ALMs (of 18,480) | 18,146 (98 %) | 18,452 after synthesis, **does not fit** |
| LABs (of 1,848) | fits | **1,872 required** (first lite build: 1,859) |
| M10K blocks (of 308) | 308 | 308 (the lite layer uses none) |
| Worst setup slack | −0.635 ns | not reached (no fit) |

**Timing of the official build** (measured with the `baseline` run of the workflow, Quartus 23.1): worst setup slack
**−0.635 ns** (slow 0 °C corner) and −0.126 ns (slow 85 °C), both on the PLL output counter 1 clock domain; hold,
recovery and removal are met. So the core as released is already slightly negative, and the CI timing gate defaults to
`report` (a negative slack does not stop the package; `timing_gate=enforce` does). What matters for this port is that
the lite build is not worse than the baseline.

### Where to find room

Synthesis of the lite layer (`analogizer-synth.yml`, usage by entity): about 315 ALUTs and 348 registers in total.
The biggest parts: the serial-latch pad reader `serlatch_game_controller` (128 ALUTs, 54 registers), the two
`sync_fix` blocks (35 + 35 ALUTs, 35 + 35 registers), the fractional strobe divider (32 + 32), and the clock-domain
synchronizers (about 100 registers). A hand-written reader for DB15, NES and SNES, a simpler strobe divider and no
`sync_fix` (SpaceFish's syncs are already clean) could take this to roughly half, but the baseline core leaves about
zero LABs of margin, and Quartus' packing varies by a dozen LABs from one build to the next, so trimming the layer
alone is not a safe plan. Candidates inside the core, from the same report (not touched in this branch):

- `rayforce_video` takes 315 ALUTs; most of it is the hex-font debug overlay and its counters, switched by the
  `dbg_overlay` core setting, which is a development aid.
- The `dbg_*` counters and registers that feed that overlay in `f3_pocket_top.sv`.
- `PHYSICAL_SYNTHESIS_REGISTER_DUPLICATION ON` in the QSF duplicates registers for timing; the core is already
  negative in timing, so it may not be paying for itself.

None of these is changed without the author's say-so: they alter the released core.

## Verification

- Verilator benches `sim/layer/run.sh` (298 checks), `sim/n64/run.sh` and `sim/n64/run_snac.sh`, including the
  SpaceFish configuration (`CLK_HZ=53367188`, one pad). Run in this branch and in CI.
- Verilator lint of the layer with and without `ANALOGIZER_LITE` (only the known Verilator-only complaints about
  `serlatch_gc.v` remain).
- Verilator lint of `core_top.v` with a port-only stub of `f3_pocket_top` generated from its real port list. The
  Quartus-only parts (`f3_pocket_top.sv`, the VHDL, the upstream RTL) cannot be linted this way: they are checked by
  the Quartus compile in CI.
- Not measured: anything on hardware.

To check on hardware: RGBS (and RGsB) at 15 kHz on a CRT, DB15, NES and SNES pads on player 1, the Pocket screen
blanking, that `analogizer.bin` loads, that the game still runs the same with the Analogizer active (audio, NVRAM
saves), and TATE games on the analog output. Y/C, YPbPr, the scandoubler and the other SNAC types are not part of this build.

## Licence

GPL-3.0-or-later, like the core. Component notices are kept in each file.
