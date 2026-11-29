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
  sdl3.odin            Platform and backend operations
  draw.odin            Sprites, materials, cameras, and render targets
  collision.odin       Shapes and queries
  world.odin           Entity storage and IDs
  ...                  Other framework systems as needed
game/                  Brick-breaker executable
  main.odin            Entry point and lifecycle registration
  game.odin            Game state and lifecycle procedures
  ...                  Entity definitions, rules, and levels
assets/                Images, shaders, fonts, sound, and animation data
config/                Gameplay and presentation tuning
scripts/               Build, run, test, shader-build, and package commands
examples/rendering/    Standalone renderer acceptance example
~~~

The game imports `framework` and passes its lifecycle procedures to the framework from `main`. The framework owns the main loop and keeps its SDL types and backend helpers private. Game code calls ordinary procedures such as `framework.draw_sprite(draw, sprite)` using the context it receives.

Keep collision, entity storage, and animation procedures usable without a window so they can be tested directly. The renderer example remains a separate acceptance program.

### Host and game responsibilities

The host owns the window, renderer, audio device, input collection, clocks, resource stores, allocator lifetimes, and development reload services. It supplies storage for persistent game state.

The game owns the meaning and layout of that state, entity definitions, update order, asset requests, collision responses, level construction, and game rules.

Expose `init`, `update`, `draw`, and `shutdown`. Use an explicit state pointer and service context. Keep the concrete `Game_State` type inside the game package. The host can receive a descriptor containing state size/alignment, an interface version, a state schema version, and lifecycle procedures.

Build the game and framework into one executable. Keep game state and lifecycle procedures at the package boundary so a later DLL adapter can expose a versioned binary interface with explicit context and allocator rules.

### Memory lifetimes

| Lifetime | Contents | Release point |
| --- | --- | --- |
| Application | Runtime services, persistent game storage, resource registries | Application shutdown |
| Level/session | Entity collections, level data, assets owned by that scope | Level unload or game-session reset |
| Frame | Drawing scratch, transient query results, and temporary formatting in `context.temp_allocator` | End of the outer frame, after its consumers have finished |
| Reload job | File contents, decoded candidates, compiler output | Candidate installation or rejection |

Use explicit asset scopes and release lists for GPU/audio resources; freeing an arena does not destroy external resources. Shared application assets remain owned by the application even when a level references them.

Use Odin's built-in `context.temp_allocator` for main-thread frame scratch. The framework calls `free_all(context.temp_allocator)` once at the end of the outer frame, after all fixed updates, drawing, and other frame work have finished. Run the reset when drawing is skipped or the frame exits early as well. [Odin allocator documentation](https://odin-lang.org/docs/overview/#allocators)

Copy data that must outlive the frame into storage owned by its consumer, such as a level, a reload job, or an audio queue. Keep frame scratch references within the frame. Asset loading and replacement may allocate. Ordinary update and draw work should avoid per-entity heap allocation. Add allocation tracking before making performance claims.

## 4. Behaviour contracts

### Timing and input

Keep `dt` in seconds and velocities in units per second. The default world coordinate convention is X right, Y down; the showcase uses logical pixels as world units. Document radians for public rotation values and perform backend conversions internally.

The host measures elapsed time, accumulates it, and calls `update` zero or more times using the fixed `dt`. It then calls `draw` once with an interpolation fraction. Track previous/current presentation transforms without interpolating authoritative collision state.

Start with a maximum of eight catch-up updates per rendered frame. Clamp excessive elapsed time, drop excess whole simulation ticks after that limit, and record the dropped time. Pause/focus recovery resets accumulated wall time instead of simulating a long backlog. This overload policy deliberately permits simulation time to fall behind wall time.

Collect input every rendered frame. Preserve button transitions until a simulation tick consumes them. A press must survive a frame with no update and must not repeat across catch-up updates. Preserve ordered press/release transitions when both arrive before the next tick. Clear held input on focus loss.

Provide keyboard/mouse input first and an action-binding API with controller support in the same milestone. Mouse-to-world conversion must account for window size, drawable pixel size, letterboxing, and camera transforms.

### Sprites, atlases, materials, and batching

Separate these concepts:

| Concept | Contains |
| --- | --- |
| Texture | Image resource and dimensions, referenced by handle |
| Sprite region | Texture/atlas reference, source rectangle, pivot |
| Material | Shader, additional textures, parameter values, blending and sampling policy |
| Sprite draw | Region, transform, tint, optional material override |
| Animation clip | Region references and durations |

A material may provide a default primary atlas texture; a sprite region selects the portion of that texture. Validate that a region and an explicitly fixed material atlas agree. The draw description ultimately resolves one primary texture and its UV rectangle.

Different atlas regions and animation frames remain eligible for the same batch when the primary texture and relevant rendering state are compatible. Their source rectangles become vertex UV data. Transform and tint changes should use vertex data where the SDL path permits it. This is supported by SDL's source-rectangle drawing API and its GPU renderer's adjacent-command merging. [Texture drawing](https://wiki.libsdl.org/SDL3/SDL_RenderTexture), [GPU renderer implementation](https://github.com/libsdl-org/SDL/blob/release-3.4.18/src/render/gpu/SDL_render_gpu.c)

Batch compatibility also depends on material/render-state identity, parameters, blend mode, sampling, clip, target, and command adjacency. Reuse material/render-state instances. Do not recreate them or re-upload unchanged uniforms for every sprite. Changing uniforms on an in-use SDL render state can flush queued work; different per-sprite uniform values are an accepted batch boundary. [SDL uniform update implementation](https://github.com/libsdl-org/SDL/blob/release-3.4.18/src/render/SDL_render.c)

Preserve submission order. The game initially draws explicit passes such as background, world, effects, and UI. Automatic texture sorting and a second framework command queue are unnecessary for the first release. Any later layer sorting must remain stable within a layer.

Atlas padding/extrusion must prevent linear-filter sampling from adjacent regions. Distortion shaders must respect region bounds or use a dedicated texture with suitable margins. Supplying a different region rectangle as a uniform to each draw can split batches; ordinary atlas rendering should use the existing UVs.

### Shaders and render targets

Define a documented fragment-shader interface compatible with SDL's vertex output, primary texture binding, additional textures, and uniform slots. Validate it against the pinned SDL version and example shaders. Odin parameter structs must match shader layout/alignment; validate through reflection metadata or generated layout information rather than relying on field order alone.

Author shaders in HLSL. Produce the selected desktop backend's binary format through pinned tools. SDL_shadercross supports runtime and offline translation; its dependencies belong in the developer tool setup when used. [SDL_shadercross](https://github.com/libsdl-org/SDL_shadercross)

In development, monitor shader sources and includes, debounce changes, compile a candidate through a worker process, capture diagnostics, and install successful results on the main thread at a safe boundary. The game continues running during compilation. Discard superseded compilation results.

Keep the previous shader and dependent materials if compilation, interface validation, or pipeline creation fails. A successful update preserves shader/material handles and replaces dependent backend state together. Changes to resource bindings or uniform layout require compatible material data; report incompatible edits and keep the working version.

Support render-texture creation, resizing, drawing into a target, and sampling the completed result. Explicitly end a target pass before sampling it. Feedback effects require separate input/output textures. Resource retirement follows SDL's queued-command and GPU lifetime requirements; a CPU frame boundary alone is not proof of GPU completion.

Release builds load precompiled shaders and do not require file watchers or shader compilers.

### Presentation and text

Offer application defaults with per-resource/material overrides for nearest and linear sampling. Support native-resolution rendering and a logical render resolution with letterboxing and optional integer scaling.

Pixel snapping is an optional draw/camera policy. Keep simulation positions as floats. Define behaviour when a window is smaller than the requested logical resolution; use a documented fractional-fit fallback rather than producing an invalid integer scale.

Allow a pixel-art world pass and smooth native-resolution text in the same frame. Resizing, fullscreen, and Windows display scaling must keep presentation and input coordinates consistent.

Start with a supplied bitmap font atlas and text measurement/drawing. Broader font rasterization, shaping, and UI layout are later extensions.

### Entity storage and collision

Use a typed contiguous entity store with generational handles. If dense storage uses swap removal, maintain a handle-to-dense-index mapping. Entity pointers are temporary borrows and must not survive storage mutations. Defer creation/destruction requested during iteration to a known point.

The concrete brick-breaker entity is a common struct with transform, visual/collision data, flags, and a tagged union for paddle, ball, brick, or effect payloads. Common procedures operate on common fields; game procedures switch on specialised data. Keep the union hierarchy one level deep.

Initial geometry is point, circle, axis-aligned box, and segment. A ray is a query with origin, direction, and bounded travel. Implement the combinations required by the examples; publish a supported-query matrix rather than implying every pair supports every operation.

Required queries are point containment, circle/circle overlap, circle/box overlap, box/box overlap, segment/ray intersection against circles/boxes/segments, swept circle against a box, and swept box against a box. Return appropriate contact or cast results, with documented normal orientation, distance/fraction units, tolerances, and initial-overlap behaviour.

Use collision masks and ignore-self filtering for world queries. A linear candidate scan is adequate initially. Add candidate/narrow-phase counters and keep the candidate provider separate so a grid or tree can be added without changing shape-query mathematics.

The game owns bounce, slide, damage, trigger, and destruction responses. Fixed stepping does not prevent tunnelling: brick breaker must sweep the ball through its intended movement.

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

The game registers each record with an Odin struct that defines its field names and types. Start with the struct's defaults, apply the file values, and validate the result before publishing it. The game defines gameplay constraints in Odin. A slider range controls editing in the inspector and does not replace those constraints.

Keep hints with the loaded config so the future inspector can read them alongside field names and types. The game decides when values take effect, such as immediately, at the next spawn, or on restart. Entities can share a named config record. Position, velocity, and other changing entity state belong to the game.

Report invalid values, unknown or duplicate fields, and malformed hints with the file name and line number. Keep the previous config and its hints if a reload fails. Editing and saving from the inspector are follow-up work.

### Asset reload

Use distinct generation and revision concepts. Destruction/reuse invalidates a handle by changing its generation. A compatible reload keeps the handle and increments the resource revision.

Texture reload prepares a decoded candidate and GPU resource, validates dependent regions/materials, then replaces the live resource safely. Failed edits preserve the current resource. File watching must handle editor save-by-rename and partially written files, with debouncing and a manual reload command.

Atlas metadata and animation data use stable region/clip names. Repacking can update rectangles without changing game references. Changed dimensions, removed regions, or incompatible clip data require dependency validation. Reload related texture/atlas/animation changes as one validated transaction; do not expose a half-updated atlas.

Initial reload coverage is textures, atlas/animation metadata, config, and shaders. Audio hot reload is deferred.

## 5. Execution milestones

Each milestone ends with a runnable demonstration or a focused correctness check. Build the brick-breaker example incrementally so framework decisions are exercised by game code.

Check off each milestone when its acceptance criteria pass.

- [x] M0 — Establish the toolchain and renderer contract
- [ ] M1 — Build the host lifecycle, time, memory, and input
- [ ] M2 — Implement sprite drawing and presentation
- [ ] M3 — Add materials and runtime shader recompilation
- [ ] M4 — Add asset ownership, animation, and live asset reload
- [ ] M5 — Implement typed config and live tuning
- [ ] M6 — Implement entity storage and collision queries
- [ ] M7 — Add sound, text, and development diagnostics
- [ ] M8 — Complete the brick-breaker game
- [ ] M9 — Validate, package, and write the getting-started guide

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
- Add application and level memory lifetimes, resource cleanup order, logging, and allocation tracking.
- Add action bindings for keyboard, mouse, and a basic controller path with dead zones/hot-plug handling.
- Supply headless timing/input tests using synthetic elapsed time and input events.
- Connect a minimal brick-breaker game state that moves a paddle placeholder.

**Acceptance**

- Synthetic 30, 60, and 144 FPS rendering schedules advance the same number of simulation ticks over equal time without overload.
- Press/release transitions work with zero and multiple updates per rendered frame.
- Focus loss and long stalls do not produce stuck input or unbounded catch-up.
- A level reset and application shutdown release resources through their owners.
- Game code uses the public `framework` API for engine services. SDL calls stay in the framework.

### M2 — Implement sprite drawing and presentation

**Work**

- Add typed texture handles, sprite regions, transforms, tint, rectangle/line drawing, and cameras.
- Implement sprite drawing in the framework with SDL's 2D renderer and its batcher.
- Add render targets and explicit world/UI passes.
- Implement filtering defaults/overrides, logical/native resolution, integer scaling, letterboxing, and pixel snapping.
- Add window-to-world coordinate conversion and resize handling.

**Acceptance**

- Different frames from one atlas draw correctly without a per-frame material change.
- Overlapping transparent sprites preserve submission order.
- Pixel-art world rendering and smooth text-placeholder geometry coexist in one frame.
- Resize, fullscreen, high DPI, and mouse positioning behave consistently.
- Offscreen rendering can be sampled in a later pass without sampling the active output target.

### M3 — Add materials and runtime shader recompilation

**Work**

- Add shader/material handles, shared render-state caching, and typed parameter upload validation.
- Supply a default sprite shader contract and a noise/distortion fog example.
- Add source/include dependency tracking, asynchronous compiler invocation, diagnostics, and main-thread installation.
- Rebuild dependent material state atomically; preserve old state on all failure paths.
- Add an offline shader-build step using the same interface checks for release assets.

**Acceptance**

- Editing a fog shader changes the running example without restarting it.
- A syntax error keeps the last working shader and reports file/line diagnostics.
- Two fog instances with different parameters remain independent.
- An incompatible binding/layout change is rejected without corrupting live materials.
- A failed or superseded compile result cannot replace a newer working shader.
- Ordinary atlas sprites still batch when no material state changes.

### M4 — Add asset ownership, animation, and live asset reload

**Work**

- Implement scoped asset stores, dependency records, revisions, and lifetime-safe replacement.
- Use a small PNG loading path supported by the pinned dependencies; avoid a general content pipeline.
- Load atlas region names, pivots, clip frames, frame durations, and looping behaviour.
- Keep animation advancement explicit in game update and expose completion/frame events.
- Add file polling with debouncing and a manual reload command for textures/atlas/animation data.
- Handle changes affecting several dependent assets as one candidate transaction.

**Acceptance**

- Replacing a texture updates existing sprites without changing their handles.
- Repacking an atlas preserves named sprite/animation references when the metadata is valid.
- Missing regions, malformed files, and temporary save failures keep the previous working assets.
- Animation advances correctly across multiple elapsed frame durations and fires completion events once.
- Repeated reloads and level resets do not accumulate GPU resources or temporary memory.

### M5 — Implement typed config and live tuning

**Work**

- Register config records with Odin structs and parse the line-based text format.
- Implement defaults, field constraints, semantic validators, source tracking, and reload policies.
- Expose field types, inline UI hints, and validated field access for a future debug inspector.
- Add tuning records for paddle movement, ball behaviour, brick layout, presentation, and effect parameters.
- Apply validated changes at a defined boundary before simulation updates.

**Acceptance**

- Editing paddle speed or a colour takes effect according to its documented policy.
- Changing ball speed preserves travel direction when applied to an already-moving ball.
- Values requiring reconstruction, such as brick layout, apply on reset instead of partially rebuilding a live level.
- Invalid files and out-of-range values retain the previous config and report the affected field.
- Two entities using one config record observe the intended shared change.
- The loaded ball config exposes `speed` with its slider range. A field with no UI hint still loads using its Odin type.

### M6 — Implement entity storage and collision queries

**Work**

- Add the entity pool, ID validation, dense-index mapping, and deferred mutation operations.
- Define the showcase entity struct and its single-level tagged union.
- Implement the supported-query matrix and collision-category filtering.
- Implement swept circle/box and box/box queries with explicit start-overlap handling.
- Add tests for edge/corner contact, grazing hits, zero movement, fast movement, and stale entity IDs.

**Acceptance**

- Destroying and reusing an entity slot cannot make an old ID resolve to the new entity.
- Storage compaction preserves remaining handles and iteration correctness.
- A fast ball cannot pass through a thin brick within the supported movement range.
- Circle/box corner sweeps use the rounded Minkowski boundary or equivalent exact feature tests; a ray against a simply expanded rectangular box is not accepted as an exact circle cast.
- Query results provide enough information for game-owned bounce and slide behaviour.
- A 1,000-entity fixture records entity/query costs without requiring an ECS or broad-phase implementation.

### M7 — Add sound, text, and development diagnostics

**Work**

- Add WAV sound loading, overlapping playback, voice handles, volume groups, stop/pause, and a bounded voice policy over SDL audio.
- Define ownership of audio buffers until playback has stopped or consumed them.
- Add bitmap-font loading, text measurement, and screen/world text drawing.
- Add an overlay for frame/update timing, entity count, collision candidates/tests, resource counts, dropped simulation time, and reload errors.
- Keep SDL submission counts distinct from actual GPU draw-call counts; use captures when measuring batching.

**Acceptance**

- Several brick-hit sounds can overlap without cutting each other off or allocating without bounds.
- Pause, restart, and shutdown handle active voices safely.
- The game displays score, lives, status, and controls at multiple window sizes.
- Reload failures are visible without opening a debugger.

### M8 — Complete the brick-breaker game

**Work**

- Implement ready/serve, playing, paused, won, and lost game states.
- Add paddle movement, a ball attached before launch, walls, bricks, a loss boundary, scoring, lives, and restart.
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
- Paddle movement is accounted for in ball collision, using relative motion or another documented continuous treatment.
- A ball already touching/overlapping geometry is resolved without endless zero-time collisions.
- Pausing freezes gameplay; restarting resets level state and preserves application-owned resources.
- Changing a config, texture, animation definition, or shader while playing demonstrates its supported reload behaviour.

### M9 — Validate, package, and write the getting-started guide

**Work**

- Run focused correctness tests and the renderer/reload demonstrations.
- Profile the showcase and a 1,000-entity fixture on a recorded Windows machine in a release build.
- Inspect representative GPU captures for atlas batching and material changes.
- Build a redistributable folder with executable, required runtime libraries, assets, precompiled shaders, and licenses.
- Run it outside the source tree with no shader compiler on the execution path.
- Write the README and a short walkthrough of lifecycle, entities, drawing, config, collisions, and reload workflows.
- Document supported formats, shader interface, config application policies, and current limitations.

**Acceptance**

- A clean checkout follows documented commands to a running game.
- The packaged game runs from an arbitrary directory without the developer toolchain.
- The normal showcase remains within the 16.67 ms frame budget on the recorded reference machine; separate CPU/GPU timings identify the cost of the 1,000-entity fixture.
- The fixture result states its workload: visible sprites, materials, collider count, and query pattern. Entity count alone is not a performance guarantee.
- Repeated reload/reset cycles show stable live resource counts and no continuing memory growth after warm-up.
- The getting-started guide explains how to add one sprite, animation, material, tuning field, and entity behaviour.

## 6. Verification priorities

Automate tests for timing/input edges, entity handle validity, collision mathematics, config validation, animation events, and transactional reload failures. These exercise behaviours that are easy to break and hard to diagnose visually.

Use runnable demonstrations and graphics captures for ordering, sampling, shader parameters, render targets, high DPI, and batching. Avoid tests that only assert that a wrapper forwards a call to SDL.

Use synthetic clocks for scheduling tests. Compare simulation results under controlled identical input and a fixed seed where randomness is involved. Do not advertise cross-platform deterministic replays based on fixed stepping alone.

Keep development file/compiler work off the critical frame path where possible. Resource creation/installation and SDL operations obey the required thread rules. Shutdown must finish or cancel reload jobs before releasing their services.

## 7. Deferred work

| Feature | Boundary preserved now | Later work |
| --- | --- | --- |
| DLL code reload | Host-owned services/storage, lifecycle descriptor, explicit state schema | DLL build/export adapter, copied-library loading, ABI checks, safe swap, callback and schema-metadata rebinding |
| State migration | Versioned persistent state descriptor | Explicit migrations; initially incompatible layouts require restart |
| In-game config/entity inspector | Config metadata, validated field access, entity/config IDs | Dear ImGui or another UI integration, selection, controls, shared-vs-instance editing |
| Saving edited config | Source tracking and parsed values and hints | Explicit save, atomic file replacement, external-change conflicts, override policy |
| Linux and macOS | Platform-specific framework files and a platform-neutral game package | Toolchains, native shader artifacts, packaging, platform testing |
| Web | Single-frame entry, asset/storage boundaries, statically linkable game | Browser runner, WASM build, renderer/shader validation, loading, persistence, audio activation |
| More collision shapes | Shape/query API and supported-query matrix | Capsules, rotated boxes, convex polygons |
| Spatial acceleration | Candidate provider separated from narrow-phase queries | Grid/tree selected through measurements |
| Box2D integration | Game-owned response and geometry/query boundary | Optional integration with explicit semantics, rather than a promised drop-in physics replacement |
| UI layout | Text measurement and drawing | Clay or another layout layer, input/focus, clipping |
| More text support | Font handles and drawing API | Font rasterization, shaping, localisation requirements |
| Music and additional codecs | Audio service and resource lifetimes | Streaming/decoder integration and music controls |
| Audio hot reload | Stable sound handles and voice ownership | Policy for active voices and resource replacement |
| Tile-editor import | Data-driven level boundary | Importers for a selected external format |
| Replay support | Fixed ticks and explicit input consumption | Input recording, stable ordering, RNG/state capture and determinism validation |
| Platformer showcase | Collision queries, timing, cameras, animation | Character controller and its required query extensions |

Custom vertex shaders, direct graphics-API backends, multiplayer, and a general editor have no initial milestone. Revisit them when a concrete game requires them.

## 8. Delivery order

Follow M0 through M9 in order. Keep the renderer experiment available throughout the work as a regression demonstration. The brick-breaker game starts as a paddle placeholder in M1, gains presentation and reload workflows through M5, gains collision and feedback through M7, and becomes a complete game in M8.

M9 closes the first release only when both the playable showcase and the documented developer workflow meet their acceptance criteria. Deferred features remain separate follow-up milestones.
