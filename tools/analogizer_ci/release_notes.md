Unofficial **Analogizer** build of the SpaceFish (Taito F3) core for Analogue Pocket, based on v1.2.1 of DanimanX's port.

## What it adds

- Analog video on the Analogizer adapter: RGBS (and RGsB) at the native 15 kHz.
- SNAC controllers: DB15, NES, SNES and PlayStation (digital) pads, for one or two players (controller assignment "SNAC P1/P2 -> P1/P2" in the Analogizer configuration).
- The debug overlay of the core is removed to free logic (the setting has no effect).
- Left out for now, for lack of free FPGA resources: Y/C, YPbPr, the 31 kHz scandoubler / HQ2x, the analog sticks of the PlayStation pad, and the N64, PC Engine and GunCon readers.
- The Pocket and Dock video and the game logic are unchanged.

Full guide: [Analogizer.md](https://github.com/RndMnkIII/SpaceFish/blob/analogizer/Analogizer.md)

## Install

Unzip onto the root of the SD card. It is a separate core (`danimanx.SpaceFish_Analogizer`), so it sits next to the official SpaceFish and does not replace it. ROMs are shared (`Assets/taitof3/common/`); EEPROM saves are not: copy `Saves/taitof3/danimanx.SpaceFish/*.sav` to `Saves/taitof3/danimanx.SpaceFish_Analogizer/` to keep them. ROMs are not
included: build them as the README describes. **Remove any game cartridge from the Pocket before using this build.**
Settings are read from `Assets/analogizer/common/analogizer.bin`.

## Status

Pre-release. It builds and meets timing in GitHub Actions (Quartus 23.1); it has not been tested on hardware.

To make room for the Analogizer layer this build **removes the core's debug overlay** (the hex diagnostic page and its counters); the `debug overlay` setting does nothing. The game itself is unchanged.

Source code: this tag (GPL-3.0-or-later).
