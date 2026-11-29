# Third-party notices

The Windows renderer example includes the following software. Keep the bundled license texts with redistributed copies.

| Component | Where it is used | License |
| --- | --- | --- |
| SDL 3.4.18 | Bundled `SDL3.dll` | [zlib](https://github.com/libsdl-org/SDL/blob/release-3.4.18/LICENSE.txt) |
| Odin core and runtime | Compiled into `rendering.exe` | [zlib](https://github.com/odin-lang/Odin/blob/dev-2026-11/LICENSE) |

The example generates its atlas in code and uses SDL's built-in debug text. DXC from the Windows SDK builds the bundled DXIL shader during development. The SDK, compiler, and optional [RenderDoc](https://github.com/baldurk/renderdoc/blob/v1.x/LICENSE.md) tooling are developer dependencies kept outside the package.
