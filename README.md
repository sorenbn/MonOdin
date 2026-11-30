# MonOdin

MonOdin is a procedural 2D game framework in Odin. The Windows x64 build uses SDL3 and Direct3D 12. The brick-breaker example has one gameplay world with a movable paddle.

## How it works

~~~mermaid
flowchart TD
    Main["game/main.odin<br/>Registers the game"]
    Runtime["framework/runtime.odin<br/>Runs the game loop"]
    Game["game/game.odin<br/>World state and game rules"]
    Platform["framework/platform_sdl3.odin<br/>Window, input, and presentation"]

    Main -->|"Calls framework.run"| Runtime
    Runtime -->|"Calls init, update, draw, and shutdown"| Game
    Runtime -->|"Uses SDL3 through"| Platform
~~~

The framework runs fixed updates and draws independently.

## Memory lifetimes

Choose the allocator based on how long the data needs to live.

| Allocator | Use it for | When the memory is reclaimed |
| --- | --- | --- |
| `allocators.persistent_allocator` | Settings, shared caches, and other data that survives world changes | Its owner frees or deletes each allocation when finished with it. |
| `allocators.world_allocator` | Entities and state owned by the active world | `framework.reset_world_memory` resets the whole arena. Release world-owned GPU or audio resources before the reset. |
| `context.temp_allocator` | Formatting and scratch data used within one frame | The runtime resets it after all fixed updates and drawing for that frame, including when drawing is skipped. |

During the game loop, ordinary `new` and `make` calls default to the persistent allocator through `context.allocator`. Pass the world or temp allocator explicitly when the data has a shorter lifetime. Odin helpers such as `fmt.tprintf` already use the temp allocator. Copy any scratch data you need in a later frame into world or persistent storage.

## Set up the developer tools

Install [Visual Studio Build Tools](https://visualstudio.microsoft.com/downloads/#build-tools-for-visual-studio) with the desktop C++ workload and x64 build tools. Use a Direct3D 12-capable GPU and driver to run either example.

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

Move with the arrow keys, A/D, a gamepad, or by dragging with the mouse. Press P or the gamepad's Start button to pause. Press R or the gamepad's south face button to reset the paddle. Press Escape to quit.

The first run stages SDL beside the executable. Later runs reuse that setup and recompile the game. Use `run.ps1 -NoBuild` to launch the last build, or `build.ps1` for a full build with toolchain and style checks. Add `-Configuration Release` for an optimized build.

### Window and canvas size

Set `window_mode` in [`game/main.odin`](game/main.odin) to choose how the game opens.

| Mode | Output size |
| --- | --- |
| `.Windowed` | Opens a resizable window at `width` × `height`. This is the default. |
| `.Fullscreen` | Requests exclusive fullscreen at `width` × `height`. SDL picks the closest supported mode at least as large as requested. |
| `.Borderless_Fullscreen` | Fills the display at its desktop resolution. |

Set `logical_width` and `logical_height` to define the coordinate space for drawing and mouse input. The showcase uses 640 × 360 game coordinates. Leave both logical dimensions at zero to use `width` and `height` as the coordinate size.

Set `render_mode` to choose where the game is drawn.

| Render mode | How it draws |
| --- | --- |
| `.Direct` | Scales draw coordinates and renders at the window's drawable resolution. This is the default and keeps movement smooth on larger displays. |
| `.Canvas` | Draws into a texture at the logical resolution and scales that texture to the window. Use this for a shared pixel grid across the scene. |

Both modes preserve the game's aspect ratio. Set `integer_scale = true` to use the largest whole-number scale that fits. If the output is smaller than the logical size, it scales down to fit. Canvas mode samples its texture with nearest-neighbor filtering when integer scaling is enabled and linear filtering otherwise. Mouse positions are reported in logical coordinates, with any bars outside the playable area.

## Run the renderer example

With DXC installed, run:

~~~powershell
.\scripts\run.ps1 -Target Renderer
.\scripts\test.ps1
~~~

Press Escape to close the renderer example. `test.ps1` checks the renderer in a hidden window.

Run `package.ps1` to package the renderer example under `dist/monodin-renderer-windows-x64`. Keep the executable, `SDL3.dll`, shaders, and notices together when distributing it.
