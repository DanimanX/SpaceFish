Unofficial **Analogizer** build of the SpaceFish (Taito F3) core for Analogue Pocket, based on v1.2.1 of DanimanX's port.

## What it adds

- Analog video on the Analogizer adapter: RGBS (and RGsB) at the native 15 kHz.
- SNAC controllers on player 1: DB15, NES and SNES.
- Left out for now, for lack of free FPGA resources: Y/C, YPbPr, the 31 kHz scandoubler / HQ2x, and the PlayStation, N64 and PC Engine controllers.
- The Pocket and Dock video and the game logic are unchanged.

Full guide: [Analogizer.md](https://github.com/RndMnkIII/SpaceFish/blob/analogizer/Analogizer.md)

## Install

Unzip onto the root of the SD card. It uses the same core ID as the official package, so it replaces it. ROMs are not
included: build them as the README describes. **Remove any game cartridge from the Pocket before using this build.**
Settings are read from `Assets/analogizer/common/analogizer.bin`.

## Status

Pre-release. It builds in GitHub Actions; it has not been tested on hardware. The official SpaceFish build already reports a small negative setup slack in Quartus 23.1 (see Analogizer.md), and so may this one.

Source code: this tag (GPL-3.0-or-later).
