package framework

import "core:fmt"
import "core:mem"
import mem_virtual "core:mem/virtual"

// Lifecycle callbacks for a game that defines State.
Game :: struct($State: typeid) {
	init:     proc(state: ^State, allocators: ^Game_Allocators) -> bool,
	update:   proc(state: ^State, allocators: ^Game_Allocators, tick: Tick) -> bool,
	draw:     proc(state: ^State, draw: Draw, frame: Frame) -> bool,
	shutdown: proc(state: ^State, allocators: ^Game_Allocators),
}

Window_Mode :: enum {
	Windowed,
	Fullscreen, // Exclusive fullscreen using a display mode.
	Borderless_Fullscreen, // Fullscreen at the desktop resolution.
}

Render_Mode :: enum {
	// Draw at the window's drawable resolution for smooth motion and sharp text.
	// Nearest-neighbor sprite filtering can keep pixel art crisp in this mode.
	Direct,

	// Draw into a texture at the logical resolution, then scale it to the window.
	// Use when the whole scene should share a low-resolution pixel grid.
	Canvas,
}

Run_Config :: struct {
	title:                         string,
	width, height:                 i32, // Initial window size or requested exclusive resolution.
	logical_width, logical_height: i32, // Game coordinate space. Both zero use width and height.
	window_mode:                   Window_Mode, // Defaults to Windowed.
	render_mode:                   Render_Mode, // Defaults to Direct.
	integer_scale:                 bool, // Use whole-number presentation scaling when it fits.
	tick_hz:                       int, // Zero selects 60.
	action_count:                  int,
	bindings:                      []Action_Binding,
	pause_action:                  Maybe(Action_Id),
}

Tick :: struct {
	dt:    f32, // Seconds per fixed update.
	input: Input,
}

Frame :: struct {
	alpha:           f32,
	paused:          bool,
	dropped_seconds: f64,
}

Runtime :: struct {
	platform:       Platform,
	clock:          Tick_Clock,
	input:          Input_State,
	last_frame_ns:  u64,
	paused:         bool,
	show_current:   bool,
	quit_requested: bool,
}

@(thread_local)
active_runtime: ^Runtime

// Request a clean exit from the active run on the calling thread.
// The current game callback continues until it returns.
request_quit :: proc() {
	if active_runtime != nil {
		active_runtime.quit_requested = true
	}
}

Frame_Result :: enum {
	Continue,
	Quit,
	Failed,
}

// Run game on the main thread with config until the window closes or the game requests quit.
// The framework allocates a zeroed State and passes it to each callback.
// Once init is called, shutdown runs even if init fails. Returns success on a clean exit.
// The loop resets context.temp_allocator each frame. Keep config data used by
// the loop in storage that outlives those resets.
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

		ok := run_game(game, config, mem.tracking_allocator(&tracking))
		if len(tracking.allocation_map) > 0 {
			for _, entry in tracking.allocation_map {
				fmt.eprintf(
					"Unreleased application allocation: %d bytes at %v\n",
					entry.size,
					entry.location,
				)
			}
			return false
		}

		return ok
	} else {
		return run_game(game, config, context.allocator)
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

	if action, ok := config.pause_action.?; ok {
		if int(action) < 0 || int(action) >= config.action_count {
			fmt.eprintln("The pause action is out of range.")
			return false
		}
	}

	return true
}

// Run the validated game with allocator as the default for persistent storage.
// The runtime owns the active world's arena. Returns false if startup or a frame fails.
run_game :: proc(game: Game($State), config: Run_Config, allocator: mem.Allocator) -> bool {
	context.allocator = allocator
	defer free_all(context.temp_allocator)

	runtime: Runtime
	if !input_init(&runtime.input, config.action_count, config.bindings, allocator) {
		fmt.eprintln("Could not allocate input state.")
		return false
	}
	defer input_destroy(&runtime.input, allocator)

	defer platform_close(&runtime.platform)
	if !platform_open(&runtime.platform, config) {
		return false
	}

	world_arena: mem_virtual.Arena
	if err := mem_virtual.arena_init_growing(&world_arena); err != nil {
		fmt.eprintf("Could not initialize world memory: %v\n", err)
		return false
	}
	defer mem_virtual.arena_destroy(&world_arena)

	allocators := Game_Allocators {
		persistent_allocator = allocator,
		world_allocator      = mem_virtual.arena_allocator(&world_arena),
	}

	state, err := new(State, allocator)
	if err != nil {
		fmt.eprintf("Could not allocate game state: %v\n", err)
		return false
	}
	defer free(state, allocator)

	previous_runtime := active_runtime
	active_runtime = &runtime
	defer active_runtime = previous_runtime

	defer game.shutdown(state, &allocators)
	if !game.init(state, &allocators) {
		fmt.eprintln("Game initialization failed.")
		return false
	}

	runtime.last_frame_ns = platform_time()
	runtime.show_current = true

	for {
		switch run_frame(&runtime, game, config, state, &allocators) {
		case .Continue:
		case .Quit:
			if runtime.clock.dropped_seconds > 0 {
				fmt.printf(
					"Dropped %.3f seconds of simulation time.\n",
					runtime.clock.dropped_seconds,
				)
			}
			return true
		case .Failed:
			return false
		}
	}
}

// Poll runtime input, advance the game's fixed updates, and present one frame.
// State and allocators are owned by run_game. Frame scratch in
// context.temp_allocator is reset on return, including when drawing is skipped.
// The result tells the caller whether to continue.
run_frame :: proc(
	runtime: ^Runtime,
	game: Game($State),
	config: Run_Config,
	state: ^State,
	allocators: ^Game_Allocators,
) -> Frame_Result {
	defer free_all(context.temp_allocator)

	events, polled := platform_poll(&runtime.platform, &runtime.input)
	if !polled {
		return .Failed
	}
	if events.quit || runtime.quit_requested {
		return .Quit
	}

	now := platform_time()
	elapsed := now - runtime.last_frame_ns
	runtime.last_frame_ns = now

	frame, ok := advance_game(
		runtime,
		game,
		config,
		state,
		allocators,
		elapsed,
		events.focus_changed,
	)
	if !ok {
		return .Failed
	}
	if runtime.quit_requested {
		return .Quit
	}

	ready, prepared := platform_prepare_draw(&runtime.platform)
	if !prepared {
		return .Failed
	}
	if !ready {
		return .Continue
	}

	if !game.draw(state, platform_draw_context(&runtime.platform), frame) {
		return .Failed
	}
	if runtime.quit_requested {
		return .Quit
	}

	return .Continue if platform_finish_draw(&runtime.platform) else .Failed
}


// Advance game using the measured elapsed time and any focus change. Updates
// use borrowed state and allocators. Returns draw information and update success.
advance_game :: proc(
	runtime: ^Runtime,
	game: Game($State),
	config: Run_Config,
	state: ^State,
	allocators: ^Game_Allocators,
	elapsed: u64,
	focus_changed: bool,
) -> (
	Frame,
	bool,
) {
	pause_changed := false
	if action, ok := config.pause_action.?; ok && runtime.platform.focused {
		pause_changed = input_take_toggle(&runtime.input, action)
		if pause_changed {
			runtime.paused = !runtime.paused
		}
	}

	suspended := runtime.paused || !runtime.platform.focused
	reset_clock := suspended || pause_changed || focus_changed
	if suspended || pause_changed {
		input_discard_events(&runtime.input)
	}
	if reset_clock {
		runtime.show_current = true
	}

	batch := schedule_ticks(&runtime.clock, elapsed, u64(config.tick_hz), reset_clock)
	dt := 1.0 / f32(config.tick_hz)

	for _ in 0 ..< batch.count {
		if !game.update(state, allocators, {dt, input_snapshot(&runtime.input)}) {
			return {}, false
		}
		input_discard_events(&runtime.input)
		runtime.show_current = false
		if runtime.quit_requested {
			break
		}
	}

	alpha := f32(1) if runtime.show_current else f32(batch.alpha)
	return {alpha, suspended, runtime.clock.dropped_seconds}, true
}
