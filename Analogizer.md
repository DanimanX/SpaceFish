# Analogizer support — SpaceFish (Taito F3)

Analog video and original-controller (SNAC) support for this Pocket port through the
[Analogizer](https://github.com/RndMnkIII/Analogizer/wiki) adapter, by
[RndMnkIII](https://x.com/RndMnkIII). The adapter itself (setup, revisions, configuration) is documented in the
[Analogizer wiki](https://github.com/RndMnkIII/Analogizer/wiki).

The game logic is DanimanX's SpaceFish, unchanged. This branch only adds the Analogizer layer around it, following the
same method as the earlier Analogizer ports (the Sega X Board `analogizer` branch is the template for the layer, the
CI workflows and this document).

**Status: not tested on hardware. The first CI run on the `analogizer` branch decides whether it fits and meets
timing (see [Build](#build)); the numbers in that section are filled in from the workflow artifacts.**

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
| RGBS, RGsB, YPbPr | 15 kHz, native timing |
| Y/C (S-Video / composite), NTSC and PAL | Subcarrier generated from the 53.367 MHz system clock |
| Scandoubler (31 kHz) | No filter, scanlines 25 / 50 / 75 %, or HQ2x |

- **Vertical (TATE) games are not rotated on the analog output.** Ray Force, Gunlock, Gekirindan, Grid Seeker, Twin
  Cobra II and Space Invaders '95 are rotated by the Pocket scaler only; on a CRT they appear sideways unless the
  monitor is turned.
- The Core Settings scanline and aspect options act on the Pocket/Dock image only. Scanlines on the analog output
  come from the Analogizer scandoubler modes.
- The Pocket screen can be blanked from the Analogizer configuration.
- The analog output is released while the core is loading ROM files, so a CRT loses sync until the game starts.

## SNAC controllers

DB15, NES, SNES, PC Engine (2 and 6 button, multitap), PlayStation (digital and analog) and N64 (on the N64 SNAC
board). The game only uses **player 1**, so assign SNAC P1 to Pocket P1 in the Analogizer configuration. A SNAC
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

The game reads digital controls only, so SNAC sticks (PlayStation analog, N64) act as the D-pad. N64 pad mapping:
A → A, B → B, C-Left → X, C-Up → Y, L → L1, R → R1, Z → Select (coin), Start → Start. **C-Down is L2, the service
switch**; C-Right is R2 (unused).

The Taito F3 library has no light-gun games, so the GunCon code in the layer is present (it is the shared layer) but
kept inactive.

## Install

Copy the packaged `Cores`, `Assets` and `Platforms` folders as described in the [README](README.md), then put
`analogizer.bin` in `Assets/analogizer/common/`. Game `.rom` files are generated as before with `tools/build_rom.py`.

## Source changes

| File | Change |
|---|---|
| `src/fpga/analogizer/` (new) | Analogizer layer: wrapper (`analogizer_layer.sv`), openFPGA_Pocket_Analogizer v1.4 RTL, SNAC readers, scandoubler, `.qip`, `.sdc` and Verilator benches (`sim/`). Copied from the Sega X Board `analogizer` branch (commit 1744606) |
| `src/fpga/analogizer/rtl/hq2x.sv` | The `hq2x_buf` RAMs can be forced into MLAB with the macro `ANALOGIZER_LINEBUF_MLAB` (see below) |
| `src/fpga/pocket_rtl/f3_pocket_top.sv` | New `ana_*` outputs: a registered tap of the native raster (RGB, syncs, blanking, pixel enable on `clk_sys`) |
| `src/fpga/core/core_top.v` | Cartridge port driven by the layer instead of tied off; SNAC pads merged into player 1; settings read-back at `0xF7xxxxxx`; Pocket screen blanking |
| `src/fpga/pocket_spacefish.qsf` | Adds `analogizer/analogizer.qip` and `ANALOGIZER_LINEBUF_MLAB=1` |
| `apf/Cores/danimanx.SpaceFish/core.json` | Platform id `analogizer`, `cartridge_adapter` 0 |
| `apf/Cores/danimanx.SpaceFish/data.json` | Data slot 10, `analogizer.bin` at `0xF7000000` |
| `.github/workflows/analogizer-*.yml`, `tools/analogizer_ci/` (new) | CI, see [Build](#build) |
| `tools/package_pocket.py` | `--require-rbf`, so CI never packages an empty bitstream |

The committed `Release/` tree (the official v1.2.1 package) is not modified.

### Memory: why the scandoubler line buffers go in MLAB

SpaceFish already uses all 308 M10K blocks of the Cyclone V (README), and about 62 % of the ALMs. The Analogizer
scandoubler and HQ2x filter need line buffers (`hq2x_out` is 640 × 96 bits plus two 320 × 24 bit buffers). Rather than
cut the game's memory, the `ANALOGIZER_LINEBUF_MLAB` macro makes Quartus build those buffers in MLAB (LAB memory).
That costs roughly 140 MLABs, which are ALM sites, in a design whose QSF already notes it is tight on LABs. Whether
it fits and meets timing at 53 MHz is only known from the CI result. The manual workflow run has a `linebuf=auto`
input to let Quartus choose, and `timing_gate=report` to get a bitstream and the timing report even if it fails.

### Clock constants

| Parameter | Value | Meaning |
|---|---|---|
| `MASTER_CLK_FREQ` | 53 367 188 | clk_sys = 74.25 MHz × 115 / 8 / 20 |
| `LINE_LENGTH` | 320 | visible pixels |
| `NTSC_PHASE_INC` | 73 748 534 142 | round(315e6 / 88 × 2^40 / clk_sys) |
| `PAL_PHASE_INC` | 91 344 805 621 | round(4 433 618.75 × 2^40 / clk_sys) |
| `COLORBURST_RANGE` | 45 / 222 / 267 cycles | 0.84 µs start, 4.16 µs NTSC end, 5.0 µs PAL end after hsync |
| `N64_PADS` | 1 | one pad polled |

## Build

`.github/workflows/analogizer-build.yml` runs on every push to the `analogizer` branch (except Markdown-only changes)
and by hand (`workflow_dispatch`). Three jobs:

1. **sim**: the Verilator benches in `src/fpga/analogizer/sim` (layer merge, N64 Joybus engine, N64 on SNAC), including
   the N64 benches at SpaceFish's clock with one pad.
2. **build**: `quartus_sh --flow compile pocket_spacefish` in the container `chriz2600/quartus-lite:23.1.1`. Fit and
   timing summaries are shown as annotations. A timing gate (`tools/analogizer_ci/check_timing.py`) fails the job if
   any setup, hold, recovery, removal or pulse-width slack is negative, and the failing paths are dumped.
3. **package**: `tools/package_pocket.py` makes the Pocket package with the new bitstream.

Artifacts are the reversed bitstream, the Quartus reports and the package (`SpaceFish-Analogizer`). A tag
`v*-analogizer.*` runs `analogizer-release.yml`, which turns the last successful, timing-clean build of that commit
into a pre-release (it refuses if `src`, `apf` or the packager changed since that build).

Results of the first run (to be filled in from the workflow artifacts):

| | Official v1.2.1 | With Analogizer |
|---|---|---|
| ALMs (of 18,480) | about 62 % (README) | pending |
| M10K blocks (of 308) | 308 | pending |
| Worst setup slack | pending | pending |

It is not known whether the official build meets timing at every corner: the TG68K multicycle paths are constrained by
hand, so the timing gate may flag paths that are not caused by the Analogizer.

## Verification

- Verilator benches `sim/layer/run.sh` (298 checks), `sim/n64/run.sh` and `sim/n64/run_snac.sh`, including the
  SpaceFish configuration (`CLK_HZ=53367188`, one pad). Run in this branch and in CI.
- Verilator lint of `core_top.v` with a port-only stub of `f3_pocket_top` generated from its real port list. The
  Quartus-only parts (`f3_pocket_top.sv`, the VHDL, the upstream RTL) cannot be linted this way: they are checked by
  the Quartus compile in CI.
- Not measured: anything on hardware.

To check on hardware: video on each output, 15 kHz timing on a CRT, each SNAC type on player 1, the Pocket screen
blanking, that `analogizer.bin` loads, that the game still runs the same with the Analogizer active (audio, NVRAM
saves), and TATE games on the analog output.

## Licence

GPL-3.0-or-later, like the core. Component notices are kept in each file.
