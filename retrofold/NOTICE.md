# RetroFold — licences

Since version 1.0.1, RetroFold as a whole is distributed under the **GNU General Public License v3** (see `LICENSE`),
because the Game Pak's Nintendo DS support uses melonDS DS (GPL v3). Its full source code is this folder.

Parts and their own licences:

| Part | Licence |
|---|---|
| Original RetroFold / RetroCartridge code by Eren Ergeç | MIT (`LICENSE-MIT-ORIGINAL`), kept for those files |
| SameBoy core and boot ROMs (Game Boy / Color), Lior Halphon | Expat / MIT |
| mGBA (Game Boy Advance), Vicki Pfau and contributors | MPL 2.0 — https://github.com/libretro/mgba |
| melonDS DS (Nintendo DS), Jesse Talavera and the melonDS team | GPL v3 — https://github.com/JesseTG/melonds-ds |
| FCEUmm (NES / Famicom), the FCE Ultra, FCEUX and libretro teams | GPL v2 or later — https://github.com/libretro/libretro-fceumm |
| bsnes (Super Nintendo), byuu and contributors | GPL v3 (libco and nall: ISC) — https://github.com/libretro/bsnes |
| Gearsystem (Master System, Game Gear, SG-1000), Ignacio Sanchez | GPL v3 — https://github.com/drhelius/Gearsystem |
| clownmdemu (Mega Drive / Genesis), Clownacy | AGPL v3 — https://github.com/Clownacy/clownmdemu-libretro |
| Beetle PCE Fast (PC Engine / TurboGrafx-16), the Mednafen and libretro teams | GPL v2 or later — https://github.com/libretro/beetle-pce-fast-libretro |
| PCSX ReARMed (PlayStation), the PCSX teams, notaz and libretro contributors | GPL v2 or later — https://github.com/libretro/pcsx_rearmed |
| Azahar (Nintendo 3DS, the 3DS Pak), the Azahar and Citra teams: the official libretro build 2128.0-alpha2, unmodified | GPL v3 — https://github.com/azahar-emu/azahar (source of that release: tag 2128.0-alpha2) |
| libretro.h and libretro_vulkan.h | MIT |
| Vulkan headers (`GBCore/Sources/GBCore/vk`), The Khronos Group | Apache 2.0 / MIT |
| Zstandard decoder (compressed Switch games, .nsz), Meta Platforms and contributors: release 1.5.7, decoder only | BSD 3-Clause — https://github.com/facebook/zstd |
| Switch engine (Nintendo Switch, without JIT), from **Texel** by IntraPixel: build tools, patches and AArch64 interpreter (`switch-core/`) | GPL v3 — https://github.com/kestrellab/switch-interp-lab (public copy of Texel's source) |
| MeloNX (Switch system services and graphics, fork of Ryujinx), pinned at 13700519 | GPL v3 (MeloNX) / MIT (Ryujinx) |
| Unicorn (fallback CPU interpreter for the Switch engine) | GPL v2 (with LGPL parts) — https://github.com/unicorn-engine/unicorn |
| FFmpeg (Switch game videos), from ffmpeg-kit | LGPL v3 or later |
| MoltenVK (Vulkan on Metal, for the Switch engine and the 3DS core), Khronos Group | Apache 2.0 |
| .NET runtime (the Switch engine is compiled ahead of time with NativeAOT) | MIT |

The exact versions are pinned in `tools/fetch_sameboy.sh`, `tools/fetch_zstd.sh` and `tools/build_cores.sh`.
clownmdemu's AGPL v3 is combined with RetroFold's GPL v3 as section 13 of both licences allows; its own terms still
apply to that core. Snes9x, Genesis Plus GX and PicoDrive are not used: their licences forbid commercial use.

RetroFold ships no games, BIOS or firmware from Nintendo, Sega, NEC or Sony: players load their own game files.
None of the cores needs a JIT; the PlayStation core runs as an interpreter with its built-in replacement BIOS.
The Switch engine doesn't need a JIT either: MeloNX is compiled ahead of time and the game's code runs in an
interpreter, so no code is generated while a game runs. RetroFold's Switch support is based on Texel; it is not made,
endorsed or supported by Texel's authors and doesn't use Texel's name or logo. Players add their own prod.keys,
firmware and games, dumped from their own console; RetroFold contains and downloads none of them.
