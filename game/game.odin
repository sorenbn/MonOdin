package main

import "../framework"
import "core:fmt"
import "core:os"
import "core:path/filepath"

GAME_WIDTH :: 640
GAME_HEIGHT :: 360
ARENA_MARGIN_X :: f32(24)
ARENA_TOP :: f32(58)
ARENA_BOTTOM :: f32(344)
WALL_THICKNESS :: f32(4)

PADDLE_WIDTH :: f32(48)
PADDLE_HEIGHT :: f32(8)
PADDLE_Y :: f32(328)
PADDLE_SPEED :: f32(240)

BALL_RADIUS :: f32(5)

BRICK_COLS :: 14
BRICK_ROWS :: 4
BRICK_WIDTH :: f32(36)
BRICK_HEIGHT :: f32(12)
BRICK_GAP_X :: f32(4)
BRICK_GAP_Y :: f32(4)

Action :: enum {
	Left,
	Right,
	Pointer,
	Reset,
	Pause,
	Toggle_Render_Mode,
	Toggle_Integer_Scale,
	Toggle_Fullscreen,
	Toggle_Diagnostics,
	Reload_Assets,
	Quit,
}

Sprite_Atlas :: struct {
	handle:     framework.Atlas_Handle,
	white:      framework.Region_Handle,
	paddle:     framework.Region_Handle,
	brick:      framework.Region_Handle,
	ball_pulse: framework.Clip_Handle,
}

Game_State :: struct {
	atlas:            Sprite_Atlas,
	world:            ^World_State,
	paused:           bool,
	show_diagnostics: bool,
}

World_State :: struct {
	camera:            framework.Camera,
	paddle_x:          f32,
	previous_paddle_x: f32,
	ball_anim:         framework.Animation_Player,
}

// Resolve a repo-relative asset path from either the working directory or relative
// to build/<cfg>/ when launched directly from the output directory.
resolve_asset_path :: proc(host: ^framework.Host, rel_path: string) -> string {
	if os.is_file(rel_path) {
		return rel_path
	}

	base := framework.host_base_path(host)
	if len(base) > 0 {
		if packaged, err := filepath.join({base, rel_path}, context.temp_allocator); err == nil && os.is_file(packaged) {
			return packaged
		}
		if dev_path, err := filepath.join({base, "..", "..", rel_path}, context.temp_allocator); err == nil && os.is_file(dev_path) {
			return dev_path
		}
	}

	return rel_path
}

// Load the application-scoped brick-breaker PNG sprite atlas and resolve stable
// region/clip handles that survive live atlas repacks.
load_showcase_atlas :: proc(host: ^framework.Host) -> (Sprite_Atlas, bool) {
	atlas_path := resolve_asset_path(host, "assets/sprites/brick_breaker.atlas")
	handle, ok := framework.load_atlas(host, atlas_path, {scope = .Application, watch = true})
	if !ok {
		return {}, false
	}

	white, ok_w := framework.atlas_find_region(host, handle, "white")
	paddle, ok_p := framework.atlas_find_region(host, handle, "paddle")
	brick, ok_b := framework.atlas_find_region(host, handle, "brick")
	ball_pulse, ok_c := framework.atlas_find_clip(host, handle, "ball_pulse")
	if !ok_w || !ok_p || !ok_b || !ok_c {
		fmt.eprintln("Brick-breaker atlas is missing required regions (white, paddle, brick) or clip (ball_pulse).")
		_ = framework.destroy_atlas(host, handle)
		return {}, false
	}

	return {
		handle     = handle,
		white      = white,
		paddle     = paddle,
		brick      = brick,
		ball_pulse = ball_pulse,
	}, true
}

// Initialize persistent game assets and the initial brick-breaker world.
// state points to the game's zeroed storage. Returns false if setup fails.
init :: proc(state: ^Game_State, host: ^framework.Host) -> bool {
	atlas, ok := load_showcase_atlas(host)
	if !ok {
		return false
	}
	state.atlas = atlas

	return reset_world(state, host)
}

// Replace the current world in state, releasing any world-scoped GPU assets before
// resetting the world arena while keeping application-owned atlas assets alive.
reset_world :: proc(state: ^Game_State, host: ^framework.Host) -> bool {
	allocators := framework.host_allocators(host)
	state.world = nil
	state.paused = false
	framework.release_world_assets(host)
	framework.reset_world_memory(allocators)

	world, err := new(World_State, allocators.world_allocator)
	if err != nil {
		fmt.eprintf("Could not allocate the brick-breaker world: %v\n", err)
		return false
	}

	world.camera = framework.Camera{}
	world.paddle_x = GAME_WIDTH * 0.5
	world.previous_paddle_x = world.paddle_x
	world.ball_anim = framework.animation_play(state.atlas.ball_pulse)
	state.world = world
	return true
}

// Handle game controls and presentation toggles, then advance the paddle and ball
// animation by tick.dt while play is active. Quit and Reset remain responsive while paused.
update :: proc(state: ^Game_State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Render_Mode)) {
		next_mode := framework.Render_Mode.Canvas if framework.host_render_mode(host) == .Direct else .Direct
		if !framework.set_render_mode(host, next_mode) {
			return false
		}
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Integer_Scale)) {
		framework.set_integer_scale(host, !framework.host_integer_scale(host))
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Fullscreen)) {
		next_window := framework.Window_Mode.Windowed if framework.host_window_mode(host) != .Windowed else .Borderless_Fullscreen
		if !framework.set_window_mode(host, next_window) {
			return false
		}
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Diagnostics)) {
		state.show_diagnostics = !state.show_diagnostics
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reload_Assets)) {
		framework.reload_assets_now(host)
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset)) {
		return reset_world(state, host)
	}

	world := state.world
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Pause)) {
		state.paused = !state.paused
		world.previous_paddle_x = world.paddle_x
		return true
	}
	if state.paused {
		return true
	}

	world.previous_paddle_x = world.paddle_x

	mouse_drag := framework.action_value(tick.input, framework.Action_Id(Action.Pointer)) > 0
	if pointer_world, inside := framework.pointer_world_position(tick.input, world.camera); mouse_drag && inside {
		world.paddle_x = pointer_world[0]
	} else {
		right := framework.action_value(tick.input, framework.Action_Id(Action.Right))
		left := framework.action_value(tick.input, framework.Action_Id(Action.Left))
		world.paddle_x += (right - left) * PADDLE_SPEED * tick.dt
	}

	min_x := ARENA_MARGIN_X + WALL_THICKNESS + PADDLE_WIDTH * 0.5
	max_x := f32(GAME_WIDTH) - ARENA_MARGIN_X - WALL_THICKNESS - PADDLE_WIDTH * 0.5
	world.paddle_x = clamp(world.paddle_x, min_x, max_x)

	_ = framework.advance_animation(host, &world.ball_anim, tick.dt)
	return true
}

// Draw the world pass (batched arena walls, bricks, paddle, and animated ball)
// followed by a native-resolution screen/UI pass. Returns false on a draw error.
draw :: proc(
	state: ^Game_State,
	host: ^framework.Host,
	target: ^framework.Draw,
	frame: framework.Frame,
) -> bool {
	world := state.world
	paddle_x := world.previous_paddle_x + (world.paddle_x - world.previous_paddle_x) * frame.alpha

	white_region, ok_w := framework.atlas_region_sprite(host, state.atlas.white)
	brick_region, ok_b := framework.atlas_region_sprite(host, state.atlas.brick)
	paddle_region, ok_p := framework.atlas_region_sprite(host, state.atlas.paddle)
	ball_region, ok_ball := framework.animation_current_region(host, world.ball_anim)
	if !ok_w || !ok_b || !ok_p || !ok_ball {
		return false
	}

	if !framework.begin_world_pass(target, world.camera, framework.Color{17, 24, 39, 255}) {
		return false
	}

	// Arena walls drawn via the atlas's 1x1 white region so they batch with all sprites.
	wall_color := framework.Color{51, 65, 85, 255}
	arena_w := f32(GAME_WIDTH) - ARENA_MARGIN_X * 2
	arena_h := ARENA_BOTTOM - ARENA_TOP
	if !framework.draw_solid_rect(target, {ARENA_MARGIN_X, ARENA_TOP, arena_w, WALL_THICKNESS}, wall_color, white_region) ||
	   !framework.draw_solid_rect(target, {ARENA_MARGIN_X, ARENA_TOP, WALL_THICKNESS, arena_h}, wall_color, white_region) ||
	   !framework.draw_solid_rect(target, {f32(GAME_WIDTH) - ARENA_MARGIN_X - WALL_THICKNESS, ARENA_TOP, WALL_THICKNESS, arena_h}, wall_color, white_region) {
		return false
	}

	row_colors := [BRICK_ROWS]framework.Color{
		{248, 113, 113, 255},
		{251, 191, 36, 255},
		{52, 211, 153, 255},
		{96, 165, 250, 255},
	}

	total_bricks_w := f32(BRICK_COLS) * BRICK_WIDTH + f32(BRICK_COLS - 1) * BRICK_GAP_X
	brick_start_x := (f32(GAME_WIDTH) - total_bricks_w) * 0.5 + BRICK_WIDTH * 0.5
	brick_start_y := ARENA_TOP + WALL_THICKNESS + 24

	for row in 0 ..< BRICK_ROWS {
		for col in 0 ..< BRICK_COLS {
			bx := brick_start_x + f32(col) * (BRICK_WIDTH + BRICK_GAP_X)
			by := brick_start_y + f32(row) * (BRICK_HEIGHT + BRICK_GAP_Y)
			if !framework.draw_sprite(
				target,
				{
					region    = brick_region,
					transform = {position = {bx, by}, scale = {1, 1}},
					tint      = row_colors[row],
				},
			) {
				return false
			}
		}
	}

	if !framework.draw_sprite(
		   target,
		   {
			   region    = paddle_region,
			   transform = {position = {paddle_x, PADDLE_Y}, scale = {1, 1}},
			   tint      = framework.WHITE,
		   },
	   ) ||
	   !framework.draw_sprite(
			   target,
			   {
				   region    = ball_region,
				   transform = {
					   position = {paddle_x, PADDLE_Y - PADDLE_HEIGHT * 0.5 - BALL_RADIUS - 2},
					   scale    = {1, 1},
				   },
				   tint = framework.WHITE,
			   },
		   ) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	// Native-resolution screen/UI pass aligned to the playable presentation viewport.
	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	ink := framework.Color{206, 218, 234, 255}
	accent := framework.Color{97, 218, 199, 255}
	mode_label := "Canvas" if framework.host_render_mode(host) == .Canvas else "Direct"
	scale_label := "Integer" if framework.host_integer_scale(host) else "Fit"
	status := fmt.tprintf("Mode: %s (%s)   M: Mode   I: Scale   F3: Stats   F5: Reload   F11: FS", mode_label, scale_label)

	if !framework.draw_line(target, {ARENA_MARGIN_X, 48}, {f32(GAME_WIDTH) - ARENA_MARGIN_X, 48}, accent) ||
	   !framework.draw_debug_text(target, {ARENA_MARGIN_X, 10}, "BRICK BREAKER", ink) ||
	   !framework.draw_debug_text(target, {ARENA_MARGIN_X, 22}, "Arrows / A D / gamepad / mouse drag   P: Pause   R: Reset   Esc: Quit", ink) ||
	   !framework.draw_debug_text(target, {ARENA_MARGIN_X, 34}, status, ink) {
		return false
	}

	if state.paused || frame.suspended {
		label := "PAUSED" if state.paused else "SUSPENDED"
		if !framework.draw_debug_text(target, {GAME_WIDTH * 0.5 - 24, GAME_HEIGHT * 0.5}, label, ink) {
			return false
		}
	}

	if !framework.end_screen_pass(target) {
		return false
	}

	if state.show_diagnostics {
		return framework.draw_diagnostics_overlay(target, host)
	}

	return true
}

// Release game-owned GPU atlases and world state before host shutdown.
// state points to game storage and may be only partially initialized.
shutdown :: proc(state: ^Game_State, host: ^framework.Host) {
	if framework.atlas_handle_valid(state.atlas.handle) {
		_ = framework.destroy_atlas(host, state.atlas.handle)
		state.atlas = {}
	}

	state.world = nil
	framework.release_world_assets(host)
	framework.reset_world_memory(framework.host_allocators(host))
}
