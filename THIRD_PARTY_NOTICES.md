# Third-party notices

Packaged Windows builds of MonOdin (`monodin-brick-breaker-windows-x64`, `monodin-platformer-windows-x64`, `monodin-game-windows-x64`, and `monodin-renderer-windows-x64`) include the following third-party software. Keep the bundled `licenses/` folder and this notice file with redistributed copies.

| Component | Where it is used | License |
| --- | --- | --- |
| SDL 3.4.18 | Bundled `SDL3.dll` (windowing, Direct3D 12 GPU 2D renderer, PNG/WAV loading, `SDL_AudioStream` playback, input) | [zlib](https://github.com/libsdl-org/SDL/blob/release-3.4.18/LICENSE.txt) |
| Odin core and runtime | Compiled into the packaged `.exe` | [zlib](https://github.com/odin-lang/Odin/blob/dev-2026-11/LICENSE) |
| stb_truetype & stb_vorbis (Sean Barrett, bundled in Odin `vendor:stb`) | Statically linked into the `.exe` for TrueType `.ttf`/`.otf` glyph baking and OGG Vorbis music streaming | [Public Domain / MIT](https://github.com/nothings/stb/blob/master/LICENSE) |
| Dear ImGui & `L-4/odin-imgui` (`third_party/imgui`) | Development builds only (`DEV_TOOLS_ENABLED`, excluded from Release packages): powers the `F4` Inspector and `ParticleCreator` studio | [MIT](https://gitlab.com/L-4/odin-imgui/-/blob/main/LICENSE) |

All bundled showcase sprites (`brick_breaker.png`, `tileset.png`), LDtk maps (`world.ldtk`), bitmap fonts (`ui_font.png`), WAV sound effects and music loops, config files, and HLSL shaders are original first-party project assets.

DXC (`dxc.exe` / `dxil.dll`) from the Windows SDK is used only during development and packaging to compile HLSL fragment shaders into precompiled `.dxil` binaries. The Windows SDK, Odin compiler, and optional [RenderDoc](https://github.com/baldurk/renderdoc/blob/v1.x/LICENSE.md) capture tooling are developer dependencies excluded from distributed packages.
