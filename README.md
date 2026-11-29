# MonOdin

MonOdin is a procedural 2D game framework in Odin. The renderer example exercises the SDL3 GPU-backed 2D API on Windows x64 using Direct3D 12.

## Build and run

For development, install [Visual Studio Build Tools](https://visualstudio.microsoft.com/downloads/#build-tools-for-visual-studio) with the desktop C++ workload and x64 build tools. Use the following tool versions, recorded in [toolchain.json](toolchain.json).

| Tool | Version and setup |
| --- | --- |
| Odin | Use your existing Odin installation on PATH if `odin version` shows `dev-2026-11-nightly:9a69916`. Otherwise, extract the [Windows x64 dev-2026-11 release](https://github.com/odin-lang/Odin/releases/tag/dev-2026-11) and add its `dist` directory to PATH. |
| SDL | Use the SDL 3.4.18 bindings, import library, and runtime in the Odin archive. |
| DXC | Use DXC 1.8.2502.11 from the [Windows SDK 10.0.26100.0 series](https://learn.microsoft.com/en-us/windows/apps/windows-sdk/downloads). The scripts look in the SDK's x64 bin directory. If yours is elsewhere, set `MONODIN_DXC` to the exact `dxc.exe` with its companion DLLs beside it. |

Run these commands from the repository in PowerShell.

~~~powershell
.\scripts\build.ps1
.\scripts\run.ps1 -NoBuild
.\scripts\test.ps1 -NoBuild
.\scripts\package.ps1
~~~

`run.ps1` and `test.ps1` build first by default. Press Escape to close the window. The test runs in a hidden window and requires a Direct3D 12-capable GPU and driver.

Packaging places the release under `dist/monodin-renderer-windows-x64`. Keep the executable, `SDL3.dll`, the `shaders` directory, and the notices together when distributing it. Users can open `rendering.exe` with just Windows and a compatible graphics driver.
