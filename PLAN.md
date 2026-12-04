# MonOdin implementation plan

Build a procedural 2D game framework in Odin and ship a small brick-breaker game as its getting-started example. The example must exercise the public framework API, run on Windows, and demonstrate the complete edit/build/run workflow.

## 1. Completion target

The first release is complete when a new developer can follow the README, build the project, and play brick breaker with:

- A controllable paddle, ball, brick layouts, scoring, lives, win/loss states, pause, and restart.
- Fixed-step simulation and independently paced rendering.
- Atlas-based sprites and animation playback.
- A custom fragment-shader effect and render-to-texture presentation.
- Sound effects and readable text.
- Config, shader, and texture/atlas changes applied while the game remains running.
- Useful diagnostics when an edited resource is invalid, with the previous working resource preserved.
- A packaged release that runs without Odin, shader compilers, or development asset paths.

The source must also demonstrate the host/game separation needed for future DLL hot reload. Loading or reloading a game DLL is deferred.

## 2. Technical baseline

| Area | Initial decision |
| --- | --- |
| Language and style | Odin; plain structs, explicit procedures, explicit ownership |
| Platform | Windows x64 |
| Platform services | SDL3 for windowing, input, timing, and audio |
| Rendering | SDL3 GPU-backed 2D renderer, created through `SDL_CreateGPURenderer` |
| GPU batching | SDL's renderer; no separate GPU batcher |
| Shaders | Custom fragment shaders; SDL's existing vertex path |
| Initial graphics driver | Direct3D 12, with diagnostics identifying the selected driver |
| Shader authoring | HLSL and an SDL-compatible shader compilation toolchain |
| Simulation | Configurable fixed tick rate; 60 Hz default |
| Rendering rate | Independent of simulation; vsync enabled by default |
| Entities | Contiguous storage, generational IDs, common fields plus one level of tagged-union payload |
| Collision | Queries and contact information; game-owned response |
| Assets | Stable typed handles, explicit ownership, compatible reloads |
| Config | Plain text records with UI hints, typed Odin values, validation, runtime reload |
| UI | Text and simple drawing primitives |
| Development iteration | Config reload, shader recompilation/reload, texture/atlas reload |
| Code reload | Host/game separation now; DLL loading and reloading later |

Pin the Odin compiler revision, SDL bindings/runtime, and shader tools as a compatible set. The custom renderer-state APIs require SDL 3.4 or newer. Verify the selected binaries rather than assuming the installed headers and runtime match. [SDL renderer creation](https://wiki.libsdl.org/SDL3/SDL_CreateGPURenderer)

Use the SDL GPU-backed renderer explicitly. A successful window with a different SDL renderer does not establish that the required shader path works.

The framework owns its public data model and behaviour. SDL types, shader binding details, filesystem paths, and backend errors stay inside the relevant implementations. Public APIs use Odin structs, enums, slices, typed handles, and explicit error results.

## 3. Package and ownership structure

MonOdin and the brick-breaker showcase use two Odin packages. Keep each package in one directory and organize related code by file.

~~~text
framework/             Reusable engine code and public API
  runtime.odin         Frame loop and game lifecycle
  platform_sdl3.odin   Platform and backend operations
  draw.odin            Sprites, materials, cameras, and render targets
  collision.odin       Shapes and queries
  world.odin           World data, entity storage, and IDs
  ...                  Other framework systems as needed
game/                  Brick-breaker executable
  main.odin            Entry point and lifecycle registration
  game.odin            Game state and lifecycle procedures
  ...                  Worlds, entity definitions, and rules
assets/                Images, shaders, fonts, sound, and animation data
config/                Gameplay and presentation tuning
scripts/               Build, run, test, shader-build, and package commands
examples/rendering/    Standalone renderer acceptance example
~~~

The game imports `framework` and passes its lifecycle procedures to the framework from `main`. The framework owns the main loop and houses the SDL backend. Game code calls ordinary procedures such as `framework.draw_sprite(draw, sprite)` using the context it receives.

Keep collision, entity storage, and animation procedures usable without a window so they can be tested directly. The renderer example remains a separate acceptance program.

### Host and game responsibilities

The host owns the window, renderer, audio device, input collection, clocks, resource stores, allocator lifetimes, and development reload services. It supplies storage for persistent game state.

The game owns the meaning and layout of that state, entity definitions, update order, asset requests, collision responses, world construction, and game rules.

A world is a self-contained part of a game, such as a main menu or gameplay. The game chooses which world to update and draw, and decides when to switch. Brick breaker has one gameplay world. The framework passes `Game_Allocators` to the game. Its `world_allocator` serves the active world, and its `persistent_allocator` serves data that can carry across world changes.

Expose `init`, `update`, `draw`, and `shutdown`. Register callbacks through `framework.Game(Game_State)`. Pass an explicit `^Host` handle alongside the typed `^Game_State` pointer (plus `Tick` for `update` and `Draw`/`Frame` for `draw`) so game code requests quit, allocators, assets, configs, audio, and diagnostics through borrowed parameters rather than `@(thread_local)` runtime globals. Explicit host handles keep subsystems headlessly testable, avoid churning callback signatures across M2–M7, and preserve the Windows `.exe`/`game.dll` boundary where separate modules do not share statically linked thread-local variables. The game defines `Game_State`, and the framework allocates it.

Build the game and framework into one executable. Keep game state and lifecycle procedures at the package boundary so a later DLL adapter can expose a versioned binary interface with explicit state layout and allocator rules.

### Memory lifetimes

| Lifetime | Contents | Release point |
| --- | --- | --- |
| Application | Runtime services, persistent game storage, resource registries | Application shutdown |
| World | Active world state, entities, and world-owned assets | World reset or unload |
| Frame | Drawing scratch, transient query results, and temporary formatting in `context.temp_allocator` | End of the outer frame, after its consumers have finished |
| Reload job | File contents, decoded candidates, compiler output | Candidate installation or rejection |

Use explicit asset scopes and release lists for GPU/audio resources; freeing an arena does not destroy external resources. Shared application assets remain owned by the application even when a world references them.

Use Odin's built-in `context.temp_allocator` for main-thread frame scratch. The framework calls `free_all(context.temp_allocator)` once at the end of the outer frame, after all fixed updates, drawing, and other frame work have finished. Run the reset when drawing is skipped or the frame exits early as well. [Odin allocator documentation](https://odin-lang.org/docs/overview/#allocators)

Copy data that must outlive the frame into storage owned by its consumer, such as a world, a reload job, or an audio queue. Keep frame scratch references within the frame. Asset loading and replacement may allocate. Ordinary update and draw work should avoid per-entity heap allocation. In debug builds, verify both unreleased allocations (`allocation_map`) and invalid or cross-allocator frees (`bad_free_array`) in the tracking allocator before making lifetime or performance claims.

## 4. Behaviour contracts

### Timing and input

Keep `dt` in seconds and velocities in units per second. The default world coordinate convention is X right, Y down; the showcase uses logical pixels as world units and runs at the baseline 60 Hz tick rate during development so `frame.alpha` interpolation and multi-rate schedules stay exercised. Document radians for public rotation values and perform backend conversions internally.

The host measures elapsed time, accumulates it, and calls `update` zero or more times using the fixed `dt`. It then calls `draw` once with an interpolation fraction. Track previous/current presentation transforms without interpolating authoritative collision state, and avoid overwriting `previous` state across multiple catch-up ticks in a way that collapses continuous pointer motion.

Start with a maximum of eight catch-up updates per rendered frame. Clamp excessive elapsed time, drop excess whole simulation ticks after that limit, and record the dropped time. Separate host suspension from gameplay pause:
- **Host suspension** applies to OS-level interruptions: focus loss, window minimization, and modal OS event-loop stalls (such as Win32 title-bar or border move/resize drags that block `PollEvent` without losing focus). Recovering from host suspension or a modal window drag resets accumulated wall time instead of firing catch-up bursts or recording false dropped simulation time.
- **Gameplay pause** belongs in game state rather than a host `Run_Config.pause_action` toggle. Keeping `update` active while gameplay is paused lets the game handle quit, restart, pause menus, overlay toggles, and audio group pause/resume cleanly.

Collect input every rendered frame. Preserve button transitions until a simulation tick consumes them. A press must survive a frame with no update and must not repeat across catch-up updates. Preserve ordered press/release transitions when both arrive before the next tick, and expose both `action_pressed` and `action_released` helpers. Copy `Run_Config.bindings` into input-owned storage during initialization so caller slice lifetimes cannot dangle. Clear held input on focus loss.

Provide keyboard/mouse input first and an action-binding API with controller support in the same milestone. Mouse-to-world conversion must account for window size, drawable pixel size, letterboxing, and camera transforms without depending on transient backend render-pass state.

### Sprites, atlases, materials, and batching

Separate these concepts:

| Concept | Contains |
| --- | --- |
| Texture | Image resource and dimensions, referenced by handle |
| Sprite region | Texture/atlas reference, source rectangle, pivot |
| Material | Shader, additional textures, parameter values, blending and sampling policy |
| Sprite draw | Region, transform, tint, optional material override |
| Animation clip | Region references and durations |

A material may provide a default primary atlas texture; a sprite region selects the portion of that texture. Validate that a region and an explicitly fixed material atlas agree. The draw description ultimately resolves one primary texture and its UV rectangle. Define `Sprite_Region.pivot` units explicitly (such as source pixels relative to the region top-left, converted internally into SDL's destination-scaled rotation centre) so scaled and rotated sprites pivot accurately.

Different atlas regions and animation frames remain eligible for the same batch when the primary texture and relevant rendering state are compatible. Their source rectangles become vertex UV data. Transform and tint changes should use vertex data where the SDL path permits it. This is supported by SDL's source-rectangle drawing API and its GPU renderer's adjacent-command merging. [Texture drawing](https://wiki.libsdl.org/SDL3/SDL_RenderTexture), [GPU renderer implementation](https://github.com/libsdl-org/SDL/blob/release-3.4.18/src/render/gpu/SDL_render_gpu.c)

Batch compatibility also depends on material/render-state identity, parameters, blend mode, sampling, clip, target, and command adjacency. Note that `SDL_RenderFillRect` and `SDL_RenderLine` bind SDL's untextured solid pipeline rather than the textured sprite pipeline and therefore split sprite batches; provide a 1×1 white atlas-region path (or explicit batching guidance) when solid quads need to batch alongside sprites. Reuse material/render-state instances. Do not recreate them or re-upload unchanged uniforms for every sprite. Changing uniforms on an in-use SDL render state can flush queued work; different per-sprite uniform values are an accepted batch boundary. [SDL uniform update implementation](https://github.com/libsdl-org/SDL/blob/release-3.4.18/src/render/SDL_render.c)

Preserve submission order. The game initially draws explicit passes such as background, world, effects, and UI. Automatic texture sorting and a second framework command queue are unnecessary for the first release. Any later layer sorting must remain stable within a layer.

Atlas padding/extrusion must prevent linear-filter sampling from adjacent regions. Because SDL's vertex path outputs atlas-wide UVs, distortion and procedural shaders (including M3's fog example) must either use a standalone texture/pass or clamp to region bounds; supplying a different region rectangle as a uniform to each draw can split batches, while unclamped atlas UVs bleed into neighbouring sprites and change visual phase if the atlas is repacked. Ordinary atlas rendering should use the existing UVs.

### Shaders and render targets

Define a documented fragment-shader interface compatible with SDL's vertex output, primary texture binding (`t0`/`s0` in `space2`), additional material textures (`t1+`/`s1+` in `space2`), and uniform slots (`b0` in `space3`). Validate it against the pinned SDL version and example shaders.

Odin parameter structs must match HLSL `cbuffer` layout and alignment. In Odin, fixed arrays such as `[2]f32`, `[3]f32`, and `[4]f32` align to 4 bytes (`align_of(f32)`), whereas HLSL `cbuffer` packs into 16-byte registers and never straddles a 16-byte boundary (for example, `f32` followed by `[4]f32` sits at offset 4 in Odin vs offset 16 in HLSL). Validate per-field byte offsets against HLSL `cbuffer` packing rules rather than relying on field order or total struct size alone. Under DXC `-O3`, temporarily unused trailing uniforms may shrink the reflected cbuffer size; accept reloads as long as all active shader fields match the Odin struct's offsets and types rather than failing on brittle disassembly size regexes during live editing.

Author shaders in HLSL. Produce the selected desktop backend's binary format through pinned tools, and verify that DXC's companion `dxil.dll` is present (including under `MONODIN_DXC` overrides) so compiled DXIL is signed for Direct3D 12. SDL_shadercross supports runtime and offline translation; its dependencies belong in the developer tool setup when used. [SDL_shadercross](https://github.com/libsdl-org/SDL_shadercross)

In development, monitor shader sources and includes, debounce changes, tolerate transient editor file-sharing locks (`ERROR_SHARING_VIOLATION`), compile a candidate through a hidden worker process (`CREATE_NO_WINDOW`), capture diagnostics, and install successful results on the main thread at the top-of-frame boundary before queuing render commands. The game continues running during compilation. Discard superseded compilation results.

Keep the previous shader and dependent materials if compilation, interface validation, or pipeline creation fails. A successful update preserves shader/material handles and replaces dependent backend state together. Changes to resource bindings or uniform layout require compatible material data; report incompatible edits and keep the working version.

Support render-texture creation, resizing, drawing into a target, and sampling the completed result. Explicitly end a target pass before sampling it, and restore the active backing target (such as the world canvas in `.Canvas` mode) rather than blindly resetting SDL's target to `nil`. Support premultiplied-alpha blending (`SDL_BLENDMODE_BLEND_PREMULTIPLIED`) when compositing transparent offscreen targets over the scene to prevent double-alpha darkening halos. Feedback effects require separate input/output textures.

SDL3's D3D12 backend reference-counts in-flight GPU command buffers internally when `SDL_DestroyTexture`, `SDL_DestroyGPURenderState`, and `SDL_ReleaseGPUShader` are called, provided replacement and destruction occur on the main thread outside an active frame's queued `SDL_Renderer` commands. Retire replaced resources strictly before `platform_prepare_draw` (never mid-frame while queued CPU render commands still point to them).

Release builds load precompiled shaders and do not require file watchers or shader compilers.

### Presentation and text

Offer application defaults with per-resource/material overrides for nearest and linear sampling. Support native-resolution rendering (`.Direct`) and a logical render-target canvas (`.Canvas`) with letterboxing and optional integer scaling.

Pixel snapping is an optional draw/camera policy. Keep simulation positions as floats. Define behaviour when a window is smaller than the requested logical resolution; use a documented fractional-fit fallback rather than producing an invalid integer scale.

Expose explicit world and screen/UI pass boundaries rather than wrapping all of `game.draw` inside a low-resolution canvas texture. This allows a pixel-art `.Canvas` world pass and smooth native-resolution UI/text in the same frame, and ensures offscreen effect passes return to the right target.

Compute the aspect-preserving presentation viewport explicitly in Odin rather than relying on `SDL_RenderCoordinatesFromWindow` (whose output changes if a native-resolution UI pass alters `SDL_SetRenderLogicalPresentation`). Use that explicit viewport both to map window pointer coordinates and to keep native-resolution UI aligned within the playable bounds. Keep camera `screen_to_world` and `world_to_screen` conversions pure so they can be tested without a window.

Live window resizing must keep presentation and input coordinates consistent without presenting un-cleared swapchain buffers or starving `game.draw` across consecutive resize frames when SDL's GPU renderer resizes its internal backbuffer.

Start with a supplied bitmap font atlas and text measurement/drawing. Broader font rasterization, shaping, and UI layout are later extensions.

### Entity storage and collision

Use a typed contiguous entity store with generational handles. If dense storage uses swap removal, maintain a handle-to-dense-index mapping. Entity pointers are temporary borrows and must not survive storage mutations. Defer structural creation/destruction requested during iteration to a known point, but have `destroy_entity` immediately clear the entity's active/collidable flags so subsequent collision sweeps within the same tick cannot hit or double-score an already-destroyed entity.

The concrete brick-breaker entity is a common struct with transform, visual/collision data, flags, and a tagged union for paddle, ball, brick, or effect payloads. Common procedures operate on common fields; game procedures switch on specialised data. Keep the union hierarchy one level deep.

Initial geometry is point, circle, axis-aligned box, and segment. A ray is a query with origin, direction, and bounded travel. Implement the combinations required by the examples; publish a supported-query matrix rather than implying every pair supports every operation.

Required queries are point containment, circle/circle overlap, circle/box overlap, box/box overlap, segment/ray intersection against circles/boxes/segments, swept circle against a box, and swept box against a box. Return appropriate contact or cast results, with documented normal orientation, distance/fraction units, tolerances, simultaneous-contact tie-breaking (preferring face normals over internal seam corners when sweeping across flush-adjacent boxes), and initial-overlap behaviour.

Use collision masks and ignore-self filtering for world queries. A linear candidate scan is adequate initially. Add candidate/narrow-phase counters and keep the candidate provider separate so a grid or tree can be added without changing shape-query mathematics.

The game owns bounce, slide, damage, trigger, and destruction responses. Fixed stepping does not prevent tunnelling: brick breaker must sweep the ball through its intended movement and bound or sweep pointer-driven paddle motion so relative paddle-ball collisions stay well-behaved.

### Config files and debug UI hints

Use a line-based text format. Each file starts with a named record followed by a colon. Each field is written as `name: value`, with an optional UI hint on the line above it.

~~~text
Ball_Config:
minimum_vertical_speed: 10
[Slider(0, 45)]
speed: 45
tint: [1, 1, 1, 1]
~~~

Start with one record per file, one field per line, and flat values. Support numbers, booleans, quoted strings, enum names, and bracketed lists for values such as vectors and colours. Ignore blank lines. Use `Slider(min, max)` as the first UI hint. It tells the future inspector which control to show and what range to display. Fields without hints can use controls inferred from their Odin types.

The game registers each record with an Odin struct that defines its field names and types. Start with the struct's defaults, apply the file values, and validate the result before publishing it. Keep config structs POD or intern any `string` values in an append-only persistent pool so slices copied by game code never dangle after a reload. The game defines gameplay constraints in Odin. A slider range controls editing in the inspector and does not replace those constraints.

Keep hints and a monotonic revision number with the loaded config so the future inspector can read metadata and game code can detect validated reloads at the pre-update boundary. The game decides when values take effect, such as immediately, at the next spawn, or on restart. Entities can share a named config record. Position, velocity, and other changing entity state belong to the game.

Report invalid values, unknown or duplicate fields, and malformed hints with the file name and line number. Keep the previous config and its hints if a reload fails. Editing and saving from the inspector are follow-up work.

### Asset reload

Use distinct generation and revision concepts. Destruction/reuse invalidates a handle by changing its generation. A compatible reload keeps the handle and increments the resource revision.

Decode PNG images through Odin's `core:image/png` or SDL 3.4's built-in `SDL_LoadPNG` (converted to `RGBA32`) so asset loading adds no extra C static libraries or third-party licence notices. Texture reload prepares a decoded candidate and GPU resource, validates dependent regions/materials, then replaces the live resource on the main thread at the top-of-frame boundary before any draw commands are queued. Failed edits preserve the current resource. File watching must handle editor save-by-rename, transient sharing violations, and partially written files, with debouncing and a manual reload command.

Atlas metadata and animation data use stable region/clip names. Repacking can update rectangles without changing game references. Changed dimensions, removed regions, or incompatible clip data require dependency validation. Reload related texture/atlas/animation changes as one validated transaction; do not expose a half-updated atlas.

Initial reload coverage is textures, atlas/animation metadata, config, and shaders. Audio hot reload is deferred.

## 5. Execution milestones

Each milestone ends with a runnable demonstration or a focused correctness check. Build the brick-breaker example incrementally so framework decisions are exercised by game code.

Check off each milestone when its acceptance criteria pass.

- [x] M0 — Establish the toolchain and renderer contract
- [x] M1 — Build the host lifecycle, time, memory, and input
- [x] M2 — Implement sprite drawing and presentation
- [x] M3 — Add materials and runtime shader recompilation *(plus early lightweight diagnostics core pulled forward from M7: rolling FPS/CPU/present timings, submission & estimated-batch counters, OS RAM / world arena / temp scratch / Debug heap memory stats, live resource counts, and `F3` overlay)*
- [x] M4 — Add asset ownership, animation, and live asset reload
- [x] M5 — Implement typed config and live tuning
- [x] M6 — Implement entity storage and collision queries
- [x] M7 — Add sound, text, and development diagnostics
- [x] M8 — Complete the brick-breaker game
- [x] M9 — Validate, package, and write the getting-started guide

### M0 — Establish the toolchain and renderer contract

**Work**

- Record and pin the compiler, SDL runtime/bindings, target architecture, and shader tool versions.
- Add build/run/test/package script entry points with clear dependency diagnostics.
- Create a minimal GPU-backed SDL window using Direct3D 12 and log actual versions/driver.
- Draw atlas regions, load a custom fragment shader, pass parameters, and render through a texture.
- Validate the shader interface and prove that two sprites can use different parameter values correctly.
- Record third-party licenses and redistribution requirements for shipped binaries/assets.

**Acceptance**

- A clean build succeeds with the documented toolchain.
- A graphics capture or equivalent inspection confirms the intended renderer and shader path.
- Adjacent compatible atlas sprites merge; changing material parameters affects only the intended draws.
- Missing shader tools, unsupported GPU capabilities, and version mismatches produce actionable diagnostics.

**Unlocks:** all subsequent graphics work. Resolve any shader-interface or batching problems here before building the resource system around assumptions.

### M1 — Build the host lifecycle, time, memory, and input

**Work**

- Add the `framework` and `game` packages. Have the game entry point register `init/update/draw/shutdown` with the framework.
- Implement the fixed-step accumulator, interpolation input, catch-up cap, pause, and focus handling.
- Use Odin's temp allocator for frame scratch and reset it once at the end of each outer frame.
- Add application and world memory lifetimes, resource cleanup order, logging, and allocation tracking.
- Add action bindings for keyboard, mouse, and a basic controller path with dead zones/hot-plug handling.
- Supply headless timing/input tests using synthetic elapsed time and input events.
- Connect a minimal brick-breaker game state that moves a paddle placeholder.

**Acceptance**

- Synthetic 30, 60, and 144 FPS rendering schedules advance the same number of simulation ticks over equal time without overload.
- Press/release transitions work with zero and multiple updates per rendered frame.
- Focus loss and long stalls do not produce stuck input or unbounded catch-up.
- A world reset and application shutdown release resources through their owners.
- Game code uses the public `framework` API for engine services. SDL calls stay in the framework.

### M2 — Implement sprite drawing and presentation

**Work**

- Refactor `Game(Game_State)` callbacks to take an explicit `^Host` handle instead of `@(thread_local)` runtime state, remove `Run_Config.pause_action` in favour of game-owned pause, discard modal Win32 move/resize stall time without catch-up bursts, set the showcase back to 60 Hz (`Quit`/`Reset` responsive while paused, continuous pointer motion preserved across catch-up ticks), copy `Run_Config.bindings` and add `action_released`, and check `bad_free_array` in debug allocation tracking.
- Add typed texture handles, sprite regions with documented pivot units, transforms, tint, a 1×1 white-atlas solid-quad batching path alongside rectangle/line drawing, and cameras (`screen_to_world` / `world_to_screen`).
- Implement sprite drawing in the framework with SDL's 2D renderer and its batcher.
- Replace whole-frame `platform.canvas` wrapping with explicit world and native-resolution screen/UI passes plus offscreen render targets (restoring the active backing target and supporting premultiplied-alpha compositing).
- Implement filtering defaults/overrides, logical/native resolution, integer scaling, letterboxing, fractional-fit fallback, and pixel snapping through explicit Odin viewport calculations independent of transient SDL presentation state.
- Fix live window resize handling so resizing SDL's GPU backbuffer neither presents un-cleared swapchain buffers nor skips `game.draw` across consecutive resize frames.

**Acceptance**

- Game lifecycle callbacks access engine services exclusively through `^Host`, with no `@(thread_local)` runtime global, and debug shutdown verifies zero leaked allocations and zero invalid frees.
- Gameplay pause in the 60 Hz showcase keeps `Quit` and `Reset` responsive, and dragging or resizing the window border does not trigger catch-up bursts, blank flashes, skipped draws across consecutive resize frames, or false dropped-time reports.
- Different frames from one atlas draw correctly without a per-frame material change, and scaled/rotated sprites pivot accurately around their region pivot.
- Overlapping transparent sprites preserve submission order, and transparent offscreen targets composite without double-alpha halos.
- A pixel-art `.Canvas` world pass and smooth native-resolution UI/text geometry coexist in one frame.
- Resize, fullscreen, high DPI, and camera-aware mouse positioning behave consistently without relying on residual renderer pass state.
- Offscreen rendering can be sampled in a later pass and restores the active world target cleanly.

### M3 — Add materials and runtime shader recompilation

**Work**

- Add shader/material handles, shared render-state caching (`t0`/`s0` in `space2` primary texture, `t1+`/`s1+` in `space2` additional textures, `b0` in `space3` uniforms), and per-field HLSL `cbuffer` 16-byte register-straddling offset validation against Odin parameter structs (tolerating DXC `-O3` unused trailing fields during live edits).
- Supply a default sprite shader contract and a noise/distortion fog example using a standalone texture or dedicated target pass rather than an unclamped atlas sub-region.
- Validate `dxil.dll` alongside `dxc.exe` (including `MONODIN_DXC` overrides), track source/include dependencies with editor sharing-lock retry/debouncing, invoke DXC asynchronously without flashing console windows (`CREATE_NO_WINDOW`), capture diagnostics, and install candidates on the main thread at top-of-frame before queuing render commands.
- Rebuild dependent material state atomically; preserve old state on all failure paths.
- Add an offline shader-build step using the same interface checks for release assets.

**Acceptance**

- Editing a fog shader changes the running example without restarting it or flashing console windows.
- A syntax error or temporarily unused trailing uniform behaves predictably: syntax errors keep the last working shader with file/line diagnostics, while unused trailing fields do not false-fail compatible Odin parameter structs.
- Parameter structs that violate HLSL 16-byte `cbuffer` register boundaries (such as `f32` followed directly by `[4]f32` without padding) are caught by layout validation.
- Two fog instances with different parameters remain independent.
- An incompatible binding/layout change or missing `dxil.dll` is rejected with an actionable diagnostic without corrupting live materials.
- A failed or superseded compile result cannot replace a newer working shader.
- Ordinary atlas sprites still batch when no material state changes.

### M4 — Add asset ownership, animation, and live asset reload

**Work**

- Implement scoped asset stores, dependency records, revisions, and top-of-frame main-thread replacement before any `SDL_Renderer` commands are queued.
- Decode PNG files via Odin's `core:image/png` or SDL 3.4's built-in `SDL_LoadPNG` (converted to `RGBA32`) so asset loading introduces no extra C static libraries or third-party licence requirements; avoid a general content pipeline.
- Load atlas region names, pivots, clip frames, frame durations, and looping behaviour.
- Keep animation advancement explicit in game update and expose completion/frame events.
- Add file polling with debouncing, editor save/sharing-lock tolerance, and a manual reload command for textures/atlas/animation data.
- Handle changes affecting several dependent assets as one candidate transaction.

**Acceptance**

- Replacing a texture updates existing sprites at the top-of-frame boundary without changing their handles or invalidating in-flight draw commands.
- Repacking an atlas preserves named sprite/animation references and standalone shader appearance when the metadata is valid.
- Missing regions, malformed files, and temporary save/lock failures keep the previous working assets.
- Animation advances correctly across multiple elapsed frame durations and fires completion events once.
- Repeated reloads and world resets do not accumulate GPU resources or temporary memory.

### M5 — Implement typed config and live tuning

**Work**

- Register config records with Odin structs and parse the line-based text format.
- Keep config structs POD or intern `string` fields in an append-only persistent pool so slices copied by game code remain valid across live reloads.
- Implement defaults, field constraints, semantic validators, source tracking, monotonic revisions, and reload policies.
- Expose field types, inline UI hints, and validated field access for a future debug inspector.
- Add tuning records for paddle movement, ball behaviour, brick layout, presentation, and effect parameters.
- Apply validated changes at a defined pre-update boundary before simulation ticks.

**Acceptance**

- Editing paddle speed or a colour takes effect according to its documented policy without invalidating previously read config values or slices.
- Changing ball speed preserves travel direction when applied to an already-moving ball via revision checks at the pre-update boundary.
- Values requiring reconstruction, such as brick layout, apply on reset instead of partially rebuilding the active world.
- Invalid files and out-of-range values retain the previous config and report the affected field.
- Two entities using one config record observe the intended shared change.
- The loaded ball config exposes `speed` with its slider range. A field with no UI hint still loads using its Odin type.

### M6 — Implement entity storage and collision queries

**Work**

- Add the entity pool, ID validation, dense-index mapping, and deferred structural mutation operations where `destroy_entity` immediately clears active/collidable flags while deferring dense-array swap removal.
- Define the showcase entity struct and its single-level tagged union.
- Implement the supported-query matrix and collision-category filtering.
- Implement swept circle/box and box/box queries with explicit start-overlap handling and simultaneous-contact tie-breaking across flush-adjacent boxes.
- Add checks for edge/corner contact, flush seams, grazing hits, zero movement, fast movement, immediate post-destroy sweep filtering, and stale entity IDs.

**Acceptance**

- Destroying and reusing an entity slot cannot make an old ID resolve to the new entity, and destroying an entity mid-tick immediately excludes it from subsequent collision queries in that same tick.
- Storage compaction preserves remaining handles and iteration correctness.
- A fast ball cannot pass through a thin brick within the supported movement range.
- Circle/box corner sweeps use the rounded Minkowski boundary or equivalent exact feature tests (a ray against a simply expanded rectangular box is not accepted as an exact circle cast), and sweeps across flush-adjacent boxes do not deflect off internal seam corners.
- Query results provide enough information for game-owned bounce and slide behaviour.
- A 1,000-entity fixture records entity/query costs without requiring an ECS or broad-phase implementation.

### M7 — Add sound, text, and development diagnostics

**Work**

- Add WAV sound loading, overlapping playback, voice handles, volume groups, stop/pause, and a bounded voice pool over SDL3 `SDL_AudioStream` instances so queued PCM playback stays safe across world resets without raw cross-thread buffer sharing.
- Degrade gracefully to a silent no-op audio backend with a clear diagnostic when no audio playback device is available (such as headless runs, RDP sessions, or systems without active speakers).
- Add bitmap-font loading, text measurement, and screen/world text drawing across the explicit world and native-resolution UI passes.
- Extend the diagnostics overlay (whose core FPS/CPU/present timings, submission vs estimated-batch counters, RAM/arena/temp memory stats, live texture/shader/material counts, dropped simulation time, and shader reload errors were pulled forward after M3) with entity count, collision candidates/tests, asset/config reload errors, audio voice counts, and bitmap-font rendering.
- Keep SDL submission counts and framework estimated-batch counts distinct from actual GPU draw-call counts; use captures when measuring batching.

**Acceptance**

- Several brick-hit sounds can overlap without cutting each other off or allocating without bounds, and machines without an audio output device still launch and run the game silently.
- Pause, restart, and shutdown pause or clear active voices safely without racing audio playback.
- The game displays crisp score, lives, status, and controls at multiple window sizes in both `.Direct` and `.Canvas` modes.
- Reload failures are visible without opening a debugger.

### M8 — Complete the brick-breaker game

**Work**

- Implement ready/serve, playing, paused, won, and lost game states.
- Add keyboard/controller/mouse paddle movement (bounding or sweeping mouse-drag motion rather than teleporting unboundedly across the arena, and guarding against pinching the ball into side walls), a ball attached before launch, walls, bricks, a loss boundary, scoring, lives, and restart.
- Move the ball using earliest-hit sweeps and the remaining fraction of the tick after each collision.
- Bound collision iterations and define a safe fallback for remaining travel; do not move unchecked after the cap.
- Handle simultaneous contacts, separation tolerances, and zero-time repeat hits consistently.
- Keep paddle-angle bounce rules and minimum vertical ball speed in game code/config.
- Add sprite animation, hit effects, sounds, and an optional fog decoration demonstrating a custom material.
- Make the game playable with keyboard; add mouse/controller bindings through the same action system.

**Acceptance**

- A full game can be won or lost and restarted repeatedly.
- A destroyed brick awards score once, including multiple contacts within a tick.
- Wall/brick corners and adjacent bricks do not trap the ball or produce repeated direction flips from the same contact.
- Rapid mouse or keyboard paddle movement is accounted for continuously without tunnelling, launching the ball at unbounded velocity, or wedging it through a wall.
- A ball already touching/overlapping geometry is resolved without endless zero-time collisions.
- Pausing freezes gameplay while keeping pause-state controls (`Quit`, `Reset`) responsive; restarting resets world state and preserves application-owned resources.
- Changing a config, texture, animation definition, or shader while playing demonstrates its supported reload behaviour.

### M9 — Validate, package, and write the getting-started guide

**Work**

- Run focused correctness checks and the renderer/reload demonstrations, and close remaining items in Highlighted follow-ups.
- Profile the showcase and a 1,000-entity fixture on a recorded Windows machine in a release build.
- Inspect representative GPU captures for atlas batching and material changes.
- Update `package.ps1` and `THIRD_PARTY_NOTICES.md` to package the brick-breaker `Game` target (alongside `Renderer`) with its executable (`-subsystem:windows` so Explorer launches do not open a console window), `SDL3.dll`, assets, configs, precompiled shaders, and licences.
- Ensure toolchain verification handles minor Windows SDK `dxc.exe` servicing builds and release-vs-nightly Odin version strings with clear diagnostics or an explicit override so clean machines can onboard smoothly.
- Run the packaged game outside the source tree with no shader compiler on the execution path.
- Write the README and a short walkthrough of lifecycle, entities, drawing, config, collisions, and reload workflows.
- Document supported formats, shader interface, config application policies, and current limitations.

**Acceptance**

- A clean checkout follows documented commands to a running game without brittle hash failures from routine Windows SDK servicing updates.
- The packaged game runs from an arbitrary directory without the developer toolchain and opens cleanly without a stray console window.
- The normal showcase remains within the 16.67 ms frame budget on the recorded reference machine; separate CPU/GPU timings identify the cost of the 1,000-entity fixture.
- The fixture result states its workload: visible sprites, materials, collider count, and query pattern. Entity count alone is not a performance guarantee.
- Repeated reload/reset cycles show stable live resource counts and no continuing memory growth after warm-up.
- The getting-started guide explains how to add one sprite, animation, material, tuning field, and entity behaviour.

## 6. Verification priorities

Verify timing/input edges, entity handle validity, collision mathematics, HLSL/Odin uniform layout rules, config validation, animation events, and transactional reload failures with focused checks aligned to the repository's testing policy. These exercise behaviours that are easy to break and hard to diagnose visually.

Use runnable demonstrations and graphics captures for ordering, sampling, shader parameters, render targets, high DPI, live resize, and batching. Avoid checks that only assert that a wrapper forwards a call to SDL.

Use synthetic clocks for scheduling checks. Compare simulation results under controlled identical input and a fixed seed where randomness is involved. Do not advertise cross-platform deterministic replays based on fixed stepping alone.

Keep development file/compiler work off the critical frame path where possible. Resource creation/installation and SDL operations obey the required thread rules. Shutdown must finish or cancel reload jobs before releasing their services.

## 7. Highlighted follow-ups

These cross-cutting repository, script, and polish items sit outside a single feature milestone. Pick them up opportunistically when touching the affected scripts/files, and resolve all non-optional items before closing M9:

- [x] **Reconcile the unit-testing policy across docs and scripts** — aligned `scripts/test.ps1` with `AGENTS.md` by replacing the stale `-Unit` switch (which targeted deleted `framework` test files) with `-All` running the starter build and every standalone milestone acceptance check (`Renderer --test`, `Presentation`, `Materials`, `Assets`, `Config`, `Collision`, `AudioText`, `BrickBreaker`).
- [x] **Keep `-vet` and `-strict-style` enabled in `run.ps1` (`build.ps1 -Play`)** — `.play-toolchain` already caches the expensive SDL hash check; skipping `-vet -strict-style` during `-Play` builds saves negligible compile time while letting style/vet errors accumulate silently until `build.ps1` is run manually.
- [x] **Clean stray build and verification artefacts** — removed `examples/rendering/rendering.exe` from the source tree so all build and package outputs stay strictly under `build/` and `dist/`.
- [x] **Optional Win32 polish: live redraw during modal window drag/resize** — registered `SDL_AddEventWatch` on `WINDOW_EXPOSED` (with re-entrancy guard and zero simulation stepping) so dragging or resizing the window border continuously redraws cleanly without catch-up bursts on release.

## 8. Deferred work

All post-M9 follow-up features are ordered below from **lowest to highest complexity/work** based on the boundaries already established in `framework/`.

### Tier 1 — Quick & easy wins *(Completed)*

| # | Feature | Status | Implementation notes |
| --- | --- | --- | --- |
| 1 | Audio hot reload | **Done** | Added `Sound_Load_Desc.watch`, `Audio_Reload_Policy` (`.Finish_Active` / `.Restart_Looping` / `.Stop_Active`), sharing-lock retry, `reload_audio_now`, `sound_revision`/`sound_last_error`, and diagnostics/error-banner integration in `framework/audio.odin`. |
| 2 | Spatial acceleration | **Done** | Added `Spatial_Grid_Provider` (`spatial_grid_init`/`build`/`destroy`, O(1) stamp deduplication) and `Collider_Source` union in `framework/collision.odin`, cutting 1,000-entity candidates by ~21× (`960,000 -> 46,000`) with zero narrow-phase changes. |
| 3 | Saving edited config | **Done** | Added validated `config_set`, `format_config_to_string` (preserving `[Slider(min, max)]` hints), Win32 atomic `write_file_atomic` (`MoveFileExW`), and `config_save`/`config_save_by_id` with `.Reject_External_Changes` / `.Force_Overwrite` conflict policies in `framework/config.odin`. |
| 4 | Win32 live redraw during modal drag/resize | **Done** | Hooked `SDL_AddEventWatch` on `WINDOW_EXPOSED` in `framework/runtime.odin` + `framework/platform_sdl3.odin` with re-entrancy guard and wall-clock stall reset so window drags/resizes redraw live without simulation bursts. |

### Tier 2 — Selected active scope *(Completed)*

| # | Feature | Complexity | Status | Implementation notes |
| --- | --- | --- | --- | --- |
| 5 | In-game config & entity inspector | Low–Medium (pure Odin) | **Done** | Added `DEV_TOOLS_ENABLED :: #config(MONODIN_DEV_TOOLS, ODIN_DEBUG)`, native-window mouse tracking (`Native_Mouse` + wheel delta), `set_draw_clip_rect`, untyped `config_apply_bytes`/`config_reset_defaults`, and pure-Odin `framework/inspector.odin` (`draw_inspector`, live `[Slider(min, max)]` drags, toggles, enum/vector steppers, atomic Save + conflict Force Save, Entity tab + world picking). Compiled out cleanly in pure Release; opt in with `build.ps1 -DevTools`. |
| 6 | LDtk tilemap import | Medium | **Done** | Added zero-dependency `framework/ldtk.odin` parsing LDtk 1.5.x `.ldtk` & external `.ldtkl` files via `core:encoding/json` into bottom-to-top layers, deduplicated tileset textures, batched `draw_ldtk_layer`/`draw_ldtk_level`, typed entity custom fields (`Int`, `Float`, `Bool`, `String`, `Color`, `Point`), optional Debug file-change detection, and 2D greedy rectangle-merged collision AABBs (`ldtk_build_merged_aabbs` / `ldtk_append_colliders`). *Tiled (`.tmj`) deferred until needed.* |
| 9 | Platformer showcase | Medium | **Done** | Built `examples/platformer/` (`world.ldtk` + `tileset.png`, tunable `player.cfg` & `camera.cfg`) combining LDtk loading (198 solid tiles merged into 12 AABBs), `Spatial_Grid_Provider`, swept AABB controller (coyote time, jump buffer, variable jump, one-way platforms + Down+Jump drop-through, ceiling corner nudge), damped camera follow, `F4` live inspector, and automated `--verify` + packaging support. |

#### Deferred from Tier 2 *(skipped for now — revisit when a concrete game needs them)*

- **Tiled (`.tmj`) tilemap import** — deferred in favor of LDtk first.
- **#7 More collision shapes** (`Capsule`, `OBB`, `Convex_Polygon`) — skipped for now; `AABB`, `Circle`, and `Segment` already cover most 2D game types.
- **#8 Replay support** — skipped for now as unnecessary for most projects.

### Tier 3 — Substantial systems (external codecs/libraries or deeper UX)

| # | Feature | Complexity | Status | Notes |
| --- | --- | --- | --- | --- |
| 10 | Music streaming & additional codecs | Medium–High | **Done** | Added dual-deck chunked streaming music player in `framework/music.odin` supporting both OGG Vorbis (`vendor:stb/vorbis`) and streamed WAV (8/16/24/32-bit PCM & 32-bit float) over `SDL_AudioStream`, with gapless crossfade, fade-out, pause/resume, seek, smooth ducking, silent headless fallback, `examples/basics/16_music_streaming/`, and updated `THIRD_PARTY_NOTICES.md`. |
| 11 | More text support | Medium–High | **Done (TrueType + Kerning)** | Added `load_truetype_font` / `load_truetype_font_bytes` (`vendor:stb/truetype`) in `framework/font.odin` with auto-sized 2× oversampled glyph atlases, optional Unicode ranges (`FONT_RANGE_LATIN_1`), pair kerning across `measure_text` & `draw_text`, and `examples/basics/15_truetype_fonts/`. *(HarfBuzz/RTL/BiDi shaping deferred until needed.)* |
| 12 | UI layout | Medium–High | **Pending decision** | Evaluating Clay (`nicbarker/clay/bindings/odin`, zlib-licensed, `clay.lib`) vs hand-rolled pure-Odin flex/stack layout on top of `draw_solid_rect`, `draw_text`, and `set_draw_clip_rect`. |
| 13 | Box2D integration | High | **Deferred** | Skipped for now; revisit when a concrete physics-heavy game needs rigid-body dynamics. |

### Tier 4 — Major architectural & cross-platform investments

| # | Feature | Complexity | Boundary preserved now | Later work |
| --- | --- | --- | --- | --- |
| 14 | DLL code reload | High | Host-owned services/storage, explicit `^Host` callback parameter (no `@(thread_local)` runtime globals), lifecycle descriptor | Split game into DLL target, copy `.dll`/`.pdb` before `LoadLibrary`, versioned lifecycle vtable, ABI/layout hash checks, and safe swap/rollback |
| 15 | State migration | High *(depends on #14)* | Versioned persistent state descriptor | Explicit field-by-field migration hooks across DLL reloads or save-format changes; incompatible layouts fall back cleanly to restart |
| 16 | Linux and macOS | Very High | Platform-specific framework files and platform-neutral game packages | Replace Windows-only compiler/diagnostics/scripts, compile shaders to SPIR-V (Vulkan) & MSL (Metal), native packaging, and real hardware testing |
| 17 | Web (WASM) | Very High | Single-frame entry (`run_frame`), explicit asset/storage boundaries, statically linkable game | Invert loop for `requestAnimationFrame`, Emscripten/WASM build, WebGPU/WebGL2 shader translation, async asset preloading, audio gesture unlock, and IndexedDB persistence |

### Recommended quick-win bundles

- **Dev-Experience Bundle:** `#1 Audio hot reload` + `#3 Saving edited config` + `#5 Pure-Odin in-game config/entity inspector` — turns existing `[Slider(min, max)]` configs into a live in-game tuning panel with one-click Save and zero external C++ dependencies.
- **2D Game-Making Bundle:** `#2 Spatial grid broad-phase` + `#6 LDtk/Tiled tilemap import` + `#10 OGG music streaming` — unlocks building larger multi-level 2D games directly on the framework.

Custom vertex shaders, direct graphics-API backends, multiplayer, and a general editor have no initial milestone. Revisit them when a concrete game requires them.

## 9. Delivery order

Follow M0 through M9 in order, keeping `examples/rendering` runnable throughout as the backend regression check:

1. **Open M2 with the focused host and baseline refactor** (`^Host` callback handle removing `@(thread_local)` state, game-owned pause, 60 Hz showcase rate, modal drag stall reset, `bad_free_array` verification, and live-resize backbuffer fix) so every resource, pass, config, and audio API added in M2–M7 attaches to stable callback signatures.
2. **Complete M2 presentation and sprite passes** (explicit world vs native-resolution UI passes, Odin viewport/pointer math, offscreen target restoration, sprites, and cameras).
3. **Layer live-reload workflows across M3–M5** (HLSL `cbuffer`-validated materials and hidden async DXC reload in M3, zero-extra-dependency PNG/atlas/animation reload at top-of-frame in M4, and POD/interned live config tuning in M5).
4. **Build gameplay foundations and feedback in M6–M7** (generational entities with immediate-deactivation deferred destroy and seam-safe sweeps in M6; `SDL_AudioStream` voice pooling with silent headless fallback, bitmap text, and diagnostics in M7).
5. **Finish the brick-breaker game in M8 and close release readiness in M9**, resolving all remaining Highlighted follow-ups before packaging and final verification. Deferred features remain separate follow-up milestones.
