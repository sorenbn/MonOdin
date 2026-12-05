package framework

import "base:runtime"
import "core:fmt"
import "core:mem"
import mem_virtual "core:mem/virtual"
import sdl "vendor:sdl3"

// Compile-time switch controlling file watching and live hot-reload polling across
// shaders, textures/atlases, configs, and WAV audio.
// Enabled by default in Debug builds (ODIN_DEBUG) and compiled out in Release builds.
// Opt in for a Release build with `-define:MONODIN_LIVE_RELOAD=true` (or `build.ps1 -LiveReload`).
LIVE_RELOAD_ENABLED :: #config(MONODIN_LIVE_RELOAD, ODIN_DEBUG)

// Compile-time switch controlling in-game developer tooling such as the config/entity inspector.
// Enabled by default in Debug builds (ODIN_DEBUG) and compiled out in Release builds.
// Opt in for a Release build with `-define:MONODIN_DEV_TOOLS=true` (or `build.ps1 -DevTools`).
DEV_TOOLS_ENABLED :: #config(MONODIN_DEV_TOOLS, ODIN_DEBUG)

// Lifecycle callbacks for a game that defines State.
// Each callback receives a borrowed ^Host handle for engine services.
Game :: struct($State: typeid) {
	init:     proc(state: ^State, host: ^Host) -> bool,
	update:   proc(state: ^State, host: ^Host, tick: Tick) -> bool,
	draw:     proc(state: ^State, host: ^Host, draw: ^Draw, frame: Frame) -> bool,
	shutdown: proc(state: ^State, host: ^Host),
}

Window_Mode :: enum {
	Windowed,
	Fullscreen, // Exclusive fullscreen using a display mode.
	Borderless_Fullscreen, // Fullscreen at the desktop resolution.
}

Render_Mode :: enum {
	// Draw directly into the window's drawable backbuffer for smooth motion and sharp UI.
	// Nearest-neighbor sprite filtering can keep pixel art crisp in this mode.
	Direct,

	// Draw the world pass into a texture at the logical resolution, then scale it to the window.
	// Screen/UI passes still render directly to the native window backbuffer.
	Canvas,
}

Run_Config :: struct {
	title:                         string,
	width, height:                 i32, // Initial window size or requested exclusive resolution.
	logical_width, logical_height: i32, // Game coordinate space. Both zero use width and height.
	window_mode:                   Window_Mode, // Defaults to Windowed.
	render_mode:                   Render_Mode, // Defaults to Direct.
	integer_scale:                 bool, // Use whole-number presentation scaling when it fits.
	default_filter:                Filter_Mode, // Application default texture filter (defaults to Linear).
	canvas_filter:                 Texture_Filter, // Canvas blit filter override (.Default uses Nearest when integer_scale else default_filter).
	shader_debounce_ms:            int, // Debounce window for live shader reload in ms (0 selects 75 ms).
	asset_debounce_ms:             int, // Debounce window for live texture/atlas reload in ms (0 selects 75 ms).
	config_debounce_ms:            int, // Debounce window for live config reload in ms (0 selects 75 ms).
	hidden:                        bool, // Open the window hidden (useful for automated verification).
	disable_audio_device:          bool, // Force the silent no-op audio backend (useful for headless/fallback verification).
	disable_builtin_overlays:      bool, // Set true to opt out of Host-owned F3 diagnostics, reload banner, and F4 inspector overlays.
	diagnostics_hotkey:            Maybe(Control), // Built-in diagnostics overlay hotkey (nil defaults to .Key_F3).
	inspector_hotkey:              Maybe(Control), // Built-in inspector hotkey when DEV_TOOLS_ENABLED (nil defaults to .Key_F4).
	diagnostics_anchor:            [2]f32, // Top-left anchor for the built-in diagnostics panel in native pixels ({0, 0} defaults to {10, 10}).
	tick_hz:                       int, // Zero selects 60.
	action_count:                  int,
	bindings:                      []Action_Binding,
}

Tick :: struct {
	dt:    f32, // Seconds per fixed update.
	input: Input,
}

Frame :: struct {
	alpha:           f32,
	suspended:       bool, // True when host simulation is suspended (e.g. window unfocused or minimized).
	dropped_seconds: f64,
}

// Host owns the platform window, renderer, input, clocks, allocators, and GPU resources.
// Borrowed by game callbacks; do not store pointers to Host past shutdown.
Host :: struct {
	allocators:     Game_Allocators,
	world_arena:    ^mem_virtual.Arena,
	tracking:       ^mem.Tracking_Allocator,
	platform:       Platform,
	textures:       Texture_Store,
	fonts:          Font_Store,
	audio:          Audio_Store,
	assets:         Asset_Store,
	configs:        Config_Store,
	materials:      Material_Store,
	clock:          Tick_Clock,
	input:          Input_State,
	diagnostics:         Diagnostics_State,
	inspector:           Inspector_State,
	inspector_hooks:     Inspector_Entity_Hooks,
	imgui:               ImGui_State,
	overlays_enabled:    bool,
	diagnostics_visible: bool,
	diagnostics_anchor:  [2]f32,
	diagnostics_hotkey:  Control,
	inspector_hotkey:    Control,
	last_frame_ns:       u64,
	show_current:        bool,
	quit_requested:      bool,
	draw_active:         bool,
	modal_redraw_active: bool,
}

Modal_Draw_Thunk :: #type proc(fn: rawptr, state: rawptr, host: ^Host, draw: ^Draw, frame: Frame) -> bool

Modal_Redraw_Context :: struct {
	host:       ^Host,
	state_ptr:  rawptr,
	draw_fn:    rawptr,
	draw_thunk: Modal_Draw_Thunk,
	odin_ctx:   runtime.Context,
}

// SDL event watcher that redraws the current frame (without advancing simulation) on
// WINDOW_EXPOSED events delivered during Win32's modal drag/resize loop.
modal_resize_event_watch :: proc "c" (userdata: rawptr, event: ^sdl.Event) -> bool {
	if userdata == nil || event == nil || event.type != .WINDOW_EXPOSED {
		return true
	}

	mctx := (^Modal_Redraw_Context)(userdata)
	host := mctx.host
	if host == nil || !host.platform.in_poll || host.draw_active || host.modal_redraw_active || host.quit_requested {
		return true
	}
	if host.platform.window == nil || event.window.windowID != sdl.GetWindowID(host.platform.window) {
		return true
	}

	context = mctx.odin_ctx
	host.modal_redraw_active = true
	defer host.modal_redraw_active = false
	defer free_all(context.temp_allocator)

	if !platform_refresh_window_metrics(&host.platform) {
		return true
	}
	ready, prepared := platform_prepare_draw(&host.platform)
	if !prepared || !ready {
		return true
	}

	draw_ctx := draw_context_begin(host, platform_draw_viewport(&host.platform))
	host.draw_active = true
	draw_ok := mctx.draw_thunk(
		mctx.draw_fn,
		mctx.state_ptr,
		host,
		&draw_ctx,
		{alpha = 1, suspended = true, dropped_seconds = host.clock.dropped_seconds},
	)
	if draw_ok && host.overlays_enabled {
		draw_ok = host_draw_builtin_overlays(host, &draw_ctx)
	}
	host.draw_active = false

	if !draw_ok {
		draw_context_abort(&draw_ctx)
		return true
	}
	if !draw_context_end(&draw_ctx) {
		return true
	}
	_ = platform_finish_draw(&host.platform)
	host.platform.modal_redraw_occurred = true
	return true
}

// Request a clean exit from host's active run loop.
// The current game callback continues until it returns.
request_quit :: proc(host: ^Host) {
	if host != nil {
		host.quit_requested = true
	}
}

// Return the persistent and world allocators owned by host.
host_allocators :: proc(host: ^Host) -> ^Game_Allocators {
	return &host.allocators
}

// Return the current presentation viewport in drawable window pixels.
host_viewport :: proc(host: ^Host) -> Presentation_Viewport {
	return host.platform.viewport
}

// Return the active logical coordinate dimensions {width, height}.
host_logical_size :: proc(host: ^Host) -> [2]i32 {
	return host.platform.logical_size
}

// Return the current window drawable size in physical pixels.
host_window_pixels :: proc(host: ^Host) -> [2]i32 {
	return host.platform.window_pixels
}

// Return the current frame's native drawable-pixel mouse state (position, left/right
// button edges, and vertical wheel delta) matching .Native_Pixels screen passes.
host_native_mouse :: proc(host: ^Host) -> Native_Mouse {
	return host.input.native_mouse
}

// Return the currently configured render mode (.Direct or .Canvas).
host_render_mode :: proc(host: ^Host) -> Render_Mode {
	return host.platform.render_mode
}

// Return whether integer scaling is currently enabled on host.
host_integer_scale :: proc(host: ^Host) -> bool {
	return host.platform.integer_scale
}

// Return the directory containing the running executable (with a trailing separator),
// useful for locating packaged shaders or assets regardless of the working directory.
host_base_path :: proc(host: ^Host) -> string {
	_ = host
	return platform_base_path()
}

// Return the currently configured window mode.
host_window_mode :: proc(host: ^Host) -> Window_Mode {
	return host.platform.window_mode
}

// Switch host's render mode (.Direct or .Canvas) outside an active draw callback.
// Returns false if called during draw or if the canvas texture cannot be created.
set_render_mode :: proc(host: ^Host, mode: Render_Mode) -> bool {
	if host.draw_active {
		fmt.eprintln("Cannot change render mode while draw is active.")
		return false
	}

	return platform_set_render_mode(&host.platform, mode)
}

// Enable or disable integer-scale presentation on host and refresh the viewport.
set_integer_scale :: proc(host: ^Host, enabled: bool) {
	platform_set_integer_scale(&host.platform, enabled)
}

// Set the canvas blit filter override on host (.Default, .Nearest, or .Linear).
// Returns false if updating the active canvas texture fails.
set_canvas_filter :: proc(host: ^Host, filter: Texture_Filter) -> bool {
	return platform_set_canvas_filter(&host.platform, filter)
}

// Switch host's window mode (.Windowed, .Fullscreen, or .Borderless_Fullscreen).
// Returns false if SDL rejects the display mode transition.
set_window_mode :: proc(host: ^Host, mode: Window_Mode) -> bool {
	return platform_set_window_mode(&host.platform, mode)
}

Frame_Result :: enum {
	Continue,
	Quit,
	Failed,
}

// Run game on the main thread with config until the window closes or the game requests quit.
// The framework allocates a zeroed State and passes it to each callback alongside ^Host.
// Once init is called, shutdown runs even if init fails. Returns success on a clean exit.
// In debug builds, returns false if any persistent allocation is leaked or freed invalidly.
run :: proc(game: Game($State), config: Run_Config) -> bool {
	config := config
	if config.tick_hz == 0 {
		config.tick_hz = 60
	}

	if !validate_run(game, config) {
		return false
	}

	when ODIN_DEBUG {
		tracking: mem.Tracking_Allocator
		mem.tracking_allocator_init(&tracking, context.allocator)
		defer mem.tracking_allocator_destroy(&tracking)

		ok := run_game(game, config, mem.tracking_allocator(&tracking), &tracking)

		if len(tracking.allocation_map) > 0 {
			for _, entry in tracking.allocation_map {
				fmt.eprintf(
					"Unreleased application allocation: %d bytes at %v\n",
					entry.size,
					entry.location,
				)
			}
			ok = false
		}

		if len(tracking.bad_free_array) > 0 {
			for entry in tracking.bad_free_array {
				fmt.eprintf(
					"Invalid free of %p at %v\n",
					entry.memory,
					entry.location,
				)
			}
			ok = false
		}

		return ok
	} else {
		return run_game(game, config, context.allocator, nil)
	}
}

// Check game callbacks plus config dimensions, timing,
// and action indices. Returns false and reports the first invalid setting.
validate_run :: proc(game: Game($State), config: Run_Config) -> bool {
	if game.init == nil || game.update == nil || game.draw == nil || game.shutdown == nil {
		fmt.eprintln("Register init, update, draw, and shutdown before running the game.")
		return false
	}

	if config.width < 1 ||
	   config.height < 1 ||
	   config.tick_hz < 1 ||
	   config.tick_hz > 1000 ||
	   config.action_count < 0 {
		fmt.eprintln("Invalid window size, tick rate (1-1000 Hz), or input action count.")
		return false
	}

	if (config.logical_width != 0 || config.logical_height != 0) &&
	   (config.logical_width < 1 || config.logical_height < 1) {
		fmt.eprintln("Set both logical dimensions to positive values, or leave both at zero.")
		return false
	}

	for binding in config.bindings {
		if int(binding.action) < 0 || int(binding.action) >= config.action_count {
			fmt.eprintf("Input binding has an out-of-range action: %d\n", binding.action)
			return false
		}
	}

	return true
}

// Run the validated game with allocator as the default for persistent storage.
// Host owns the platform, texture store, input state, and active world arena.
// Returns false if startup or any frame fails.
run_game :: proc(
	game: Game($State),
	config: Run_Config,
	allocator: mem.Allocator,
	tracking: ^mem.Tracking_Allocator,
) -> bool {
	context.allocator = allocator
	defer free_all(context.temp_allocator)

	host: Host
	host.tracking = tracking
	host.diagnostics.tick_hz = config.tick_hz
	host.overlays_enabled = !config.disable_builtin_overlays
	host.diagnostics_hotkey = config.diagnostics_hotkey.? or_else .Key_F3
	host.inspector_hotkey = config.inspector_hotkey.? or_else .Key_F4
	host.diagnostics_anchor = config.diagnostics_anchor if (config.diagnostics_anchor[0] != 0 || config.diagnostics_anchor[1] != 0) else [2]f32{10, 10}
	if !input_init(&host.input, config.action_count, config.bindings, allocator) {
		fmt.eprintln("Could not allocate input state.")
		return false
	}
	defer input_destroy(&host.input, allocator)

	defer platform_close(&host.platform)
	if !platform_open(&host.platform, config) {
		return false
	}

	defer imgui_backend_shutdown(&host)
	if !imgui_backend_init(&host, config.hidden) {
		fmt.eprintln("Could not initialize Dear ImGui backend.")
		return false
	}

	defer texture_store_destroy(&host.textures)
	if !texture_store_init(&host.textures, host.platform.renderer, config.default_filter, allocator) {
		fmt.eprintln("Could not initialize texture store.")
		return false
	}

	if !font_store_init(&host.fonts, &host, allocator) {
		fmt.eprintln("Could not initialize font store.")
		return false
	}
	defer font_store_destroy(&host.fonts, &host)

	audio_store_init(&host.audio, config.disable_audio_device, config.asset_debounce_ms, allocator)
	defer audio_store_destroy(&host.audio)

	asset_store_init(&host.assets, config.asset_debounce_ms, allocator)
	defer asset_store_destroy(&host.assets, &host)

	if !config_store_init(&host.configs, config.config_debounce_ms, allocator) {
		return false
	}
	defer config_store_destroy(&host.configs)

	material_store_init(
		&host.materials,
		host.platform.device,
		host.platform.renderer,
		config.shader_debounce_ms,
		allocator,
	)
	defer material_store_destroy(&host.materials)

	world_arena: mem_virtual.Arena
	if err := mem_virtual.arena_init_growing(&world_arena); err != nil {
		fmt.eprintf("Could not initialize world memory: %v\n", err)
		return false
	}
	defer mem_virtual.arena_destroy(&world_arena)

	host.world_arena = &world_arena
	host.allocators = Game_Allocators {
		persistent_allocator = allocator,
		world_allocator      = mem_virtual.arena_allocator(&world_arena),
	}

	state, err := new(State, allocator)
	if err != nil {
		fmt.eprintf("Could not allocate game state: %v\n", err)
		return false
	}
	defer free(state, allocator)

	defer game.shutdown(state, &host)
	if !game.init(state, &host) {
		fmt.eprintln("Game initialization failed.")
		return false
	}

	redraw_ctx := Modal_Redraw_Context{
		host      = &host,
		state_ptr = state,
		draw_fn   = rawptr(game.draw),
		draw_thunk = proc(fn: rawptr, s: rawptr, h: ^Host, d: ^Draw, f: Frame) -> bool {
			typed_draw := (proc(^State, ^Host, ^Draw, Frame) -> bool)(fn)
			return typed_draw((^State)(s), h, d, f)
		},
		odin_ctx = context,
	}
	watch_installed := false
	if !config.hidden && game.draw != nil {
		watch_installed = sdl.AddEventWatch(modal_resize_event_watch, &redraw_ctx)
	}
	defer if watch_installed {
		sdl.RemoveEventWatch(modal_resize_event_watch, &redraw_ctx)
	}

	host.last_frame_ns = platform_time()
	host.show_current = true

	for {
		switch run_frame(&host, game, config, state) {
		case .Continue:
		case .Quit:
			if host.clock.dropped_seconds > 0 {
				fmt.printf(
					"Dropped %.3f seconds of simulation time.\n",
					host.clock.dropped_seconds,
				)
			}
			return true
		case .Failed:
			return false
		}
	}
}

// Poll host input, advance the game's fixed updates, and present one frame.
// Frame scratch in context.temp_allocator is reset on return, including when
// drawing is skipped. Returns whether the main loop should continue, quit, or fail.
run_frame :: proc(
	host: ^Host,
	game: Game($State),
	config: Run_Config,
	state: ^State,
) -> Frame_Result {
	defer free_all(context.temp_allocator)

	frame_start := platform_time()
	events, polled := platform_poll(&host.platform, &host.input, &host.imgui)
	if !polled {
		return .Failed
	}
	if events.quit || host.quit_requested {
		return .Quit
	}

	if host.overlays_enabled {
		if host.diagnostics_hotkey in host.input.control_pressed {
			host.diagnostics_visible = !host.diagnostics_visible
		}
		when DEV_TOOLS_ENABLED {
			if host.inspector_hotkey in host.input.control_pressed {
				_ = inspector_toggle(host)
			}
		}
	}

	now := platform_time()
	elapsed := now - host.last_frame_ns
	host.last_frame_ns = now

	// Install validated shader, asset, config, and audio reloads strictly at the pre-update
	// boundary before simulation ticks and draw commands (compiled out in pure Release builds).
	reload_ns: u64 = 0
	when LIVE_RELOAD_ENABLED {
		reload_start := platform_time()
		material_store_poll_reloads(&host.materials, &host.textures, now)
		asset_store_poll_reloads(host, now)
		config_store_poll_reloads(host, now)
		audio_store_poll_reloads(&host.audio, now)
		reload_ns = platform_time() - reload_start
	}
	audio_store_update(&host.audio, now)

	update_start := platform_time()
	frame, ticks_run, ok := advance_game(
		host,
		game,
		config,
		state,
		elapsed,
		events.focus_changed,
		events.modal_stall,
	)
	update_ns := platform_time() - update_start
	if !ok {
		return .Failed
	}
	if host.quit_requested {
		return .Quit
	}

	draw_start := platform_time()
	ready, prepared := platform_prepare_draw(&host.platform)
	if !prepared {
		return .Failed
	}
	if !ready {
		return .Continue
	}

	draw_ctx := draw_context_begin(host, platform_draw_viewport(&host.platform))
	host.draw_active = true
	draw_ok := game.draw(state, host, &draw_ctx, frame)
	if draw_ok && host.overlays_enabled {
		draw_ok = host_draw_builtin_overlays(host, &draw_ctx)
	}
	host.draw_active = false

	if !draw_ok {
		draw_context_abort(&draw_ctx)
		return .Failed
	}

	if !draw_context_end(&draw_ctx) {
		return .Failed
	}
	imgui_backend_render_frame(host)
	draw_end := platform_time()
	draw_ns := draw_end - draw_start
	cpu_ns := draw_end - frame_start

	if host.quit_requested {
		return .Quit
	}

	present_start := platform_time()
	presented := platform_finish_draw(&host.platform)
	present_end := platform_time()
	if !presented {
		return .Failed
	}

	diagnostics_record_frame(
		host,
		present_end,
		elapsed,
		cpu_ns,
		reload_ns,
		update_ns,
		draw_ns,
		present_end - present_start,
		ticks_run,
		draw_ctx.stats,
	)
	return .Continue
}

// Advance game using the measured elapsed time and host interruption flags.
// Resets accumulated wall time on host suspension, focus transitions, or modal
// OS stalls without firing catch-up bursts or recording false dropped time.
// Returns draw interpolation data, executed tick count, and whether updates succeeded.
advance_game :: proc(
	host: ^Host,
	game: Game($State),
	config: Run_Config,
	state: ^State,
	elapsed: u64,
	focus_changed: bool,
	modal_stall: bool,
) -> (
	Frame,
	int,
	bool,
) {
	suspended := !host.platform.focused
	reset_clock := suspended || focus_changed || modal_stall
	if suspended || modal_stall {
		input_discard_events(&host.input)
	}
	if reset_clock {
		host.show_current = true
	}

	batch := schedule_ticks(&host.clock, elapsed, u64(config.tick_hz), reset_clock)
	dt := 1.0 / f32(config.tick_hz)
	ticks_run := 0

	for tick_index in 0 ..< batch.count {
		tick_pointer := input_pointer_for_tick(&host.input, tick_index, batch.count)
		if !game.update(state, host, {dt, input_snapshot_for_tick(&host.input, tick_pointer)}) {
			return {}, ticks_run, false
		}

		ticks_run += 1
		host.input.consumed_pointer = tick_pointer
		input_discard_events(&host.input)
		host.show_current = false
		if host.quit_requested {
			break
		}
	}

	if batch.count == 0 && !host.input.pointer.inside {
		host.input.consumed_pointer = {}
	}

	alpha := f32(1) if host.show_current else f32(batch.alpha)
	return {alpha, suspended, host.clock.dropped_seconds}, ticks_run, true
}
