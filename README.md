# MonOdin

MonOdin is a procedural, data-oriented 2D game framework in Odin for Windows x64, built directly over SDL3's GPU-backed Direct3D 12 renderer.

When you clone this repository, [`game/`](game/) gives you a clean, bare-minimum starter template that opens a window, runs a fixed 60 Hz simulation loop, and wires `F3` diagnostics and `Esc` to quit. Every framework example and the complete Brick Breaker showcase live inside [`examples/`](examples/) — delete `examples/` whenever you are ready to build your own game from the template.

> **Local HTML Documentation & API Reference:** Open [`docs/index.html`](docs/index.html) directly in any browser (no web server required) for the full framework manual, hands-on walkthrough, file format specs, and searchable Doxygen-style API reference generated from `framework/*.odin`. Run `.\scripts\generate-docs.ps1` to refresh the API reference after editing framework code.

## Repository layout

```text
MonOdin/
├── framework/          # Reusable 2D engine package (rendering, particles, math/tweens, materials, assets, config, entities, collision, audio, fonts, LDtk, Dear ImGui inspector, diagnostics)
├── game/               # Bare-minimum starter template (~95 lines — edit this to make your game!)
├── third_party/imgui/  # Dev-only L-4/odin-imgui bindings (stripped from Release builds)
├── assets/shaders/     # Shared HLSL fragment shader contract (sprite_common.hlsl, default_sprite.hlsl)
├── docs/               # Local HTML documentation hub & auto-generated Doxygen-style API reference
├── scripts/            # build.ps1, run.ps1, test.ps1, shader-build.ps1, package.ps1, generate-docs.ps1
├── checks/             # Automated standalone framework regression checks (invoked by scripts/test.ps1 -All)
└── examples/           # Delete this folder anytime!
    ├── basics/         # 19 short, single-topic examples (01_window_and_input .. 19_particles)
    ├── tools/          # Interactive dev tools (particle_creator)
    └── games/          # Complete playable game samples
        ├── brick_breaker/  # Arcade brick breaker (swept circles, particles, fog shader, audio, configs, inspector)
        └── platformer/     # Side-scroller (LDtk map, merged AABBs, particles, swept controller, one-way platforms, inspector)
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

# List every available basic example, game sample, and check
.\scripts\run.ps1 -List

# Run any focused single-feature example (examples/basics/)
.\scripts\run.ps1 -Target 01_window_and_input
.\scripts\run.ps1 -Target 03_camera_and_scaling
.\scripts\run.ps1 -Target 08_configs_and_inspector
.\scripts\run.ps1 -Target 13_ldtk_tilemap

# Run the interactive Particle Creator Studio (Dear ImGui + .cfg prefab export)
.\scripts\run.ps1 -Target ParticleCreator

# Play the complete game samples (examples/games/)
.\scripts\run.ps1 -Target BrickBreaker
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
- `F4`: toggle the Dear ImGui in-game Config, Entity & Perf Inspector (live sliders, HSV color wheels, enum dropdowns, atomic **Save**, entity browser, frame-time graph; enabled by default in Debug, stripped from pure Release unless built with `-DevTools`).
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

# Run any basic example from examples/basics/ interactively
.\scripts\run.ps1 -Target 02_shapes_and_passes
.\scripts\run.ps1 -Target 05_animation
.\scripts\run.ps1 -Target 06_render_targets
.\scripts\run.ps1 -Target 07_shaders_and_materials
.\scripts\run.ps1 -Target 10_collision
.\scripts\run.ps1 -Target 11_audio
.\scripts\run.ps1 -Target 12_bitmap_text
.\scripts\run.ps1 -Target 14_diagnostics
.\scripts\run.ps1 -Target 15_truetype_fonts
.\scripts\run.ps1 -Target 16_music_streaming
.\scripts\run.ps1 -Target 17_math_helpers
.\scripts\run.ps1 -Target 18_tweening
.\scripts\run.ps1 -Target 19_particles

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
