# MonOdin

MonOdin is a procedural 2D game framework in Odin. The Windows x64 build uses SDL3 and Direct3D 12. The brick-breaker showcase exercises the public framework API with a sprite atlas, world and native-resolution UI passes, and a movable paddle.

## How it works

~~~mermaid
flowchart TD
    Main["game/main.odin<br/>Registers the game"]
    Runtime["framework/runtime.odin<br/>Runs the host loop"]
    Game["game/game.odin<br/>World state and game rules"]
    Draw["framework/draw.odin<br/>Sprites, cameras, and render passes"]
    Platform["framework/platform_sdl3.odin<br/>Window, input, and presentation"]

    Main -->|"Calls framework.run"| Runtime
    Runtime -->|"Passes ^Host to init, update, draw, shutdown"| Game
    Game -->|"Submits world, target, and UI passes"| Draw
    Runtime -->|"Uses SDL3 through"| Platform
~~~

The framework runs fixed 60 Hz updates and draws independently. Game callbacks borrow a `^framework.Host` handle for allocators, quit requests, textures, render targets, and presentation settings.

## Memory lifetimes

Choose the allocator based on how long the data needs to live. Access allocators via `framework.host_allocators(host)`.

| Allocator | Use it for | When the memory is reclaimed |
| --- | --- | --- |
| `allocators.persistent_allocator` | Settings, shared caches, and other data that survives world changes | Its owner frees or deletes each allocation when finished with it. |
| `allocators.world_allocator` | Entities and state owned by the active world | `framework.reset_world_memory` resets the whole arena. Release world-owned GPU or audio resources before the reset. |
| `context.temp_allocator` | Formatting and scratch data used within one frame | The runtime resets it after all fixed updates and drawing for that frame, including when drawing is skipped. |

During the game loop, ordinary `new` and `make` calls default to the persistent allocator through `context.allocator`. Pass the world or temp allocator explicitly when the data has a shorter lifetime. Odin helpers such as `fmt.tprintf` already use the temp allocator. Copy any scratch data you need in a later frame into world or persistent storage. Debug builds verify that persistent shutdown leaves zero unreleased allocations and zero invalid frees.

## Set up the developer tools

Install [Visual Studio Build Tools](https://visualstudio.microsoft.com/downloads/#build-tools-for-visual-studio) with the desktop C++ workload and x64 build tools. Use a Direct3D 12-capable GPU and driver to run the examples.

| Tool | Version and setup |
| --- | --- |
| Odin | Use your existing Odin installation on PATH if `odin version` shows `dev-2026-11-nightly:9a69916`. Otherwise, extract the [Windows x64 dev-2026-11 release](https://github.com/odin-lang/Odin/releases/tag/dev-2026-11) and add its `dist` directory to PATH. |
| SDL | Use the SDL 3.4.18 bindings, import library, and runtime in the Odin archive. |
| DXC | For the standalone renderer example, use DXC 1.8.2502.11 from [Windows SDK 10.0.26100.0](https://learn.microsoft.com/en-us/windows/apps/windows-sdk/downloads). The scripts look in the SDK's x64 bin directory. Set `MONODIN_DXC` if the pinned `dxc.exe` and its companion DLLs are installed elsewhere. |

## Run the game

From the repository in PowerShell, run:

~~~powershell
.\scripts\run.ps1
~~~

Controls:
- Move: arrow keys, `A`/`D`, gamepad D-pad/left stick, or left-mouse drag (bounded continuous speed with anti-pinch wall protection).
- `Space`, left-click in the arena, or gamepad South (`A`): launch the ball (or restart after Victory / Game Over).
- `P` or gamepad Start: pause/resume gameplay and audio (`R` and `Escape` stay responsive while paused).
- `R` or gamepad Back: reset the world.
- `F`: toggle the optional custom-material fog decoration (`assets/shaders/fog.hlsl` + `config/effects.cfg`).
- `M`: toggle `.Direct` vs `.Canvas` render mode.
- `I`: toggle integer scaling vs fractional fit.
- `F11`: toggle borderless fullscreen.
- `F3`: toggle the live diagnostics overlay (bitmap-font rendered FPS, CPU/update/draw/present timings, submissions vs estimated batches, RAM/arena/temp usage, audio voice counts, entity/collision counters, live resource counts, and shader/asset/config reload errors; reload failures also surface automatically in a bottom-of-screen banner).
- `F5`: trigger an immediate live reload of watched textures, atlases, shaders, and config files (`assets/sprites/brick_breaker.*`, `assets/shaders/fog.hlsl`, and `config/*.cfg` also reload automatically when edited).
- `Escape`: quit.

Run `.\build\debug\game.exe --verify` to execute the automated M8 brick-breaker gameplay acceptance checks in a hidden window.

The first run stages SDL beside the executable. Later runs reuse that setup and recompile with `-vet -strict-style`. Use `run.ps1 -NoBuild` to launch the last build, or `build.ps1` for a full build with toolchain checks. Add `-Configuration Release` for an optimized build.

### Window, presentation, and render passes

Set `window_mode`, `render_mode`, `logical_width`, `logical_height`, `integer_scale`, and `default_filter` in [`game/main.odin`](game/main.odin).

| Render mode | How it draws |
| --- | --- |
| `.Direct` | Renders the world pass directly to the window backbuffer clipped to the aspect-preserving playable viewport. |
| `.Canvas` | Renders the world pass into a logical-resolution offscreen canvas and composites it into the playable viewport. Screen/UI passes still render directly at native window resolution. |

Both modes preserve the logical aspect ratio through explicit Odin viewport math (with automatic fractional-fit fallback when the window is smaller than the logical resolution). Use `begin_world_pass`/`end_world_pass`, `begin_screen_pass`/`end_screen_pass`, and `begin_target_pass`/`end_target_pass` to compose worlds, offscreen render targets, and native-resolution UI in one frame.

## Run the standalone examples

Audio, bitmap text, and diagnostics example (WAV loading, overlapping playback over a bounded `SDL_AudioStream` voice pool, volume groups, pause/stop/world-reset safety, silent fallback when no playback device is available, `.font` bitmap-font rendering across world/screen passes, and visible reload-error banners):

~~~powershell
.\scripts\run.ps1 -Target AudioText
.\build\debug\audio_text.exe --verify
~~~

Entity storage and collision sandbox (generational `Entity_Pool`, exact rounded-Minkowski circle/AABB sweeps, flush-adjacent seam safety, bounce/slide probes, destructible test ball, and headless 1,000-entity fixture):

~~~powershell
.\scripts\run.ps1 -Target Collision
.\build\debug\collision.exe --verify
~~~

Typed config and live tuning example (line-based `.cfg` records, `[Slider(min, max)]` UI hints, interned strings, constraints/semantic validators, Immediate vs On_Reset policies, and pre-update revision checks):

~~~powershell
.\scripts\run.ps1 -Target Config
.\build\debug\config.exe --verify
~~~

Assets, animation, and live reload example (scoped Application/World ownership, SDL 3.4 PNG loading, transactional `.atlas` + PNG repacks, animation clips, and sharing-lock retry):

~~~powershell
.\scripts\run.ps1 -Target Assets
.\build\debug\assets.exe --verify
~~~

Materials and live shader reload example (custom fragment shaders, `t1`/`s1` noise textures, independent fog instances, hidden async DXC hot reload):

~~~powershell
.\scripts\run.ps1 -Target Materials
.\build\debug\materials.exe --verify
~~~

While running interactively, edit [`assets/shaders/fog.hlsl`](assets/shaders/fog.hlsl) or [`assets/shaders/sprite_common.hlsl`](assets/shaders/sprite_common.hlsl) and save to see changes apply live without restarting (press `R` to force a reload). Run `.\scripts\shader-build.ps1` to precompile and interface-check all HLSL shaders offline.

Presentation example (sprites, pivots, cameras, offscreen render targets, `.Canvas` + native UI):

~~~powershell
.\scripts\run.ps1 -Target Presentation
.\build\debug\presentation.exe --verify
~~~

Renderer example (requires DXC):

~~~powershell
.\scripts\run.ps1 -Target Renderer
.\scripts\test.ps1
~~~

Press `Escape` to close any interactive example. `test.ps1` checks the M0 renderer, `presentation.exe --verify` runs M2 checks, `materials.exe --verify` runs M3 checks, `assets.exe --verify` runs M4 checks, `config.exe --verify` runs M5 checks, `collision.exe --verify` runs headless M6 checks and the 1,000-entity fixture, and `audio_text.exe --verify` runs M7 live-audio and silent-fallback checks.

Run `package.ps1` to package the renderer example under `dist/monodin-renderer-windows-x64`. Keep the executable, `SDL3.dll`, shaders, and notices together when distributing it.
