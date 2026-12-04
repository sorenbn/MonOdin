# MonOdin

MonOdin is a procedural, data-oriented 2D game framework in Odin for Windows x64, built directly over SDL3's GPU-backed Direct3D 12 renderer.

When you clone this repository, [`game/`](game/) gives you a clean, bare-minimum starter template that opens a window, runs a fixed 60 Hz simulation loop, and wires `F3` diagnostics and `Esc` to quit. Every framework example and the complete Brick Breaker showcase live inside [`examples/`](examples/) — delete `examples/` whenever you are ready to build your own game from the template.

> **Local HTML Documentation & API Reference:** Open [`docs/index.html`](docs/index.html) directly in any browser (no web server required) for the full framework manual, hands-on walkthrough, file format specs, and searchable Doxygen-style API reference generated from `framework/*.odin`. Run `.\scripts\generate-docs.ps1` to refresh the API reference after editing framework code.

## Repository layout

```text
MonOdin/
├── framework/          # Reusable 2D engine package (rendering, materials, assets, config, entities, collision, audio, fonts, diagnostics)
├── game/               # Bare-minimum starter template (~95 lines — edit this to make your game!)
├── assets/shaders/     # Shared HLSL fragment shader contract (sprite_common.hlsl, default_sprite.hlsl)
├── docs/               # Local HTML documentation hub & auto-generated Doxygen-style API reference
├── scripts/            # build.ps1, run.ps1, test.ps1, shader-build.ps1, package.ps1, generate-docs.ps1
└── examples/           # Delete this folder anytime! Contains Brick Breaker + M0–M7 focused examples
    ├── brick_breaker/  # Complete Brick Breaker showcase (sprites, animation, audio, bitmap HUD, custom fog shader, live configs)
    ├── rendering/      # M0 GPU renderer & shader interface check
    ├── presentation/   # M2 sprites, pivots, cameras, offscreen render targets, .Direct/.Canvas passes
    ├── materials/      # M3 custom HLSL fragment shaders, t1/s1 noise textures, hidden async DXC hot reload
    ├── assets/         # M4 scoped PNG/atlas/animation ownership & transactional live reload
    ├── config/         # M5 typed .cfg records, [Slider(min, max)] UI hints & live tuning
    ├── collision/      # M6 generational Entity_Pool, rounded-Minkowski sweeps & 1,000-entity fixture
    └── audio_text/     # M7 SDL_AudioStream voice pool, silent fallback, bitmap fonts & diagnostics
```

## Prerequisites

Install [Visual Studio Build Tools](https://visualstudio.microsoft.com/downloads/#build-tools-for-visual-studio) with the desktop C++ workload and x64 build tools, on a Direct3D 12-capable Windows x64 machine.

| Tool | Version and setup |
| --- | --- |
| **Odin** | Install the [Windows x64 `dev-2026-11` release](https://github.com/odin-lang/Odin/releases/tag/dev-2026-11) (pinned `dev-2026-11-nightly:9a69916`) and add it to `PATH`. Set `$env:MONODIN_SKIP_TOOLCHAIN_CHECK = '1'` to override when testing newer Odin builds. |
| **SDL3** | Uses the SDL 3.4.18 bindings, import library, and `SDL3.dll` bundled inside Odin's `vendor/sdl3`. |
| **DXC** | Optional for shader compilation and live HLSL reload: install [Windows SDK 10.0.26100.0](https://learn.microsoft.com/en-us/windows/apps/windows-sdk/downloads) (or any newer 10.0.x Windows SDK). Scripts auto-discover `dxc.exe` + companion `dxil.dll`, or you can set `$env:MONODIN_DXC`. Packaged release builds ship precompiled `.dxil` binaries and need no DXC. |

## Quickstart

From the repository root in PowerShell:

```powershell
# Run the bare-minimum starter template (game/)
.\scripts\run.ps1

# Play the complete Brick Breaker showcase game (examples/brick_breaker/)
.\scripts\run.ps1 -Target BrickBreaker

# Play the LDtk + Swept AABB Platformer showcase (examples/platformer/)
.\scripts\run.ps1 -Target Platformer
```

Starter template controls (`game/`):
- `F3`: toggle the bitmap-font diagnostics overlay.
- `Escape`: quit.

Brick Breaker showcase controls (`-Target BrickBreaker`):
- Move: arrow keys, `A`/`D`, gamepad D-pad/left stick, or left-mouse drag (bounded continuous speed with anti-pinch wall protection).
- `Space`, left-click in the arena, or gamepad South (`A`): launch the ball (or restart after Victory / Game Over).
- `P` or gamepad Start: pause/resume gameplay and audio (`R` and `Escape` stay responsive while paused).
- `R` or gamepad Back: reset the world.
- `F`: toggle the optional custom-material fog decoration (`fog.hlsl` + `effects.cfg`).
- `M` / `I` / `F11`: toggle `.Direct`/`.Canvas` render mode, integer scaling, and borderless fullscreen.
- `F3`: toggle the live diagnostics overlay (FPS, CPU/update/draw/present timings, submissions vs estimated batches, RAM/arena/temp usage, audio voice counts, entity/collision counters, and reload errors).
- `F4`: toggle the pure-Odin in-game Config & Entity Inspector (live sliders, toggles, atomic **Save**, entity browser; enabled by default in Debug, compiled out in pure Release unless built with `-DevTools`).
- `F5`: trigger an immediate live reload of watched textures, atlases, shaders, configs, and sounds in Debug builds (or Release builds compiled with `-LiveReload`; pure Release builds strip all file watching and reload polling).
- `Escape`: quit.

Platformer showcase controls (`-Target Platformer`):
- Move: `A`/`D`, arrow keys, or gamepad D-pad/left stick.
- Jump: `Space`, `Z`, `W`, `Up`, or gamepad South (variable height on release, coyote time, jump buffer).
- Drop through one-way wooden platforms: hold `Down`/`S` + `Jump`.
- `R`: reset level | `M` / `I`: toggle render mode & integer scale | `F3`: diagnostics | `F4`: live physics/camera inspector | `F5`: reload configs & `.ldtk` map | `Escape`: quit.

## Build, verify, and package

```powershell
# Build any target in Debug or pure Release (always compiles with -vet -strict-style)
# Release strips live-reload watchers/polling and dev tools by default; pass -LiveReload and/or -DevTools to opt in
.\scripts\build.ps1 -Configuration Release -Target Game
.\scripts\build.ps1 -Configuration Release -Target BrickBreaker
.\scripts\build.ps1 -Configuration Release -Target Platformer
.\scripts\build.ps1 -Configuration Release -Target BrickBreaker -LiveReload -DevTools

# Run a specific focused example interactively
.\scripts\run.ps1 -Target Collision
.\scripts\run.ps1 -Target Materials
.\scripts\run.ps1 -Target AudioText
.\scripts\run.ps1 -Target Config
.\scripts\run.ps1 -Target Assets
.\scripts\run.ps1 -Target Presentation
.\scripts\run.ps1 -Target Renderer

# Run M0 renderer pixel check, or -All for every standalone acceptance check (M0, M2–M8)
.\scripts\test.ps1
.\scripts\test.ps1 -All
.\scripts\test.ps1 -All -Configuration Release

# Package a standalone Windows GUI build (-subsystem:windows, zero console window, precompiled .dxil)
.\scripts\package.ps1 -Target BrickBreaker   # -> dist/monodin-brick-breaker-windows-x64/
.\scripts\package.ps1 -Target Platformer     # -> dist/monodin-platformer-windows-x64/
.\scripts\package.ps1 -Target Game           # -> dist/monodin-game-windows-x64/
.\scripts\package.ps1 -Target Renderer       # -> dist/monodin-renderer-windows-x64/

# Regenerate the local HTML API reference after modifying framework/*.odin
.\scripts\generate-docs.ps1
```

## Memory lifetimes at a glance

Access allocators via `framework.host_allocators(host)`:

| Allocator | Use it for | When reclaimed |
| --- | --- | --- |
| `allocators.persistent_allocator` | Configs, shared caches, and application-scoped state surviving world resets | Freed explicitly by its owner before `shutdown` returns (Debug verifies zero leaks and zero invalid frees). |
| `allocators.world_allocator` | Entities, collider arrays, and active world state | Reclaimed in O(1) by `framework.reset_world_memory` (call `framework.release_world_assets(host)` first). |
| `context.temp_allocator` | Per-frame string formatting and scratch buffers | Automatically reset once at the end of every outer frame, including skipped draws. |

## Learn more

- **Full Manual & Doxygen-Style API Reference:** open [`docs/index.html`](docs/index.html) in your browser for walkthroughs (adding sprites, animations, custom HLSL materials, typed `.cfg` fields, entities/sweeps, audio, and bitmap text), file format specs, and all 540+ documented `framework` symbols.
- **Architecture & Milestones:** see [`PLAN.md`](PLAN.md).
- **Coding Guidelines:** see [`AGENTS.md`](AGENTS.md).
- **Third-Party Notices:** see [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
