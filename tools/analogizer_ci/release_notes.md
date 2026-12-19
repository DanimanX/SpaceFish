Unofficial **Analogizer** build of the SpaceFish (Taito F3) core for Analogue Pocket, based on v1.2.1 of DanimanX's port.

## What it adds

- Analog video on the Analogizer adapter: RGBS, RGsB, YPbPr, Y/C and 31 kHz scandoubler (scanlines or HQ2x).
- SNAC controllers on player 1: DB15, NES, SNES, PC Engine, PlayStation and N64.
- The Pocket and Dock video and the game logic are unchanged.

Full guide: [Analogizer.md](https://github.com/RndMnkIII/SpaceFish/blob/analogizer/Analogizer.md)

## Install

Unzip onto the root of the SD card. It uses the same core ID as the official package, so it replaces it. ROMs are not
included: build them as the README describes. **Remove any game cartridge from the Pocket before using this build.**
Settings are read from `Assets/analogizer/common/analogizer.bin`.

## Status

Pre-release. It builds and meets timing in GitHub Actions; it has not been tested on hardware.

Source code: this tag (GPL-3.0-or-later).
