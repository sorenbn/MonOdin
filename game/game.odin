package main

import "../framework"
import "core:fmt"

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
BALL_SPIN_RATE :: f32(2.4) // Radians per second.

BRICK_COLS :: 14
BRICK_ROWS :: 4
BRICK_WIDTH :: f32(36)
BRICK_HEIGHT :: f32(12)
BRICK_GAP_X :: f32(4)
BRICK_GAP_Y :: f32(4)

ATLAS_WIDTH :: 64
ATLAS_HEIGHT :: 32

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
	Quit,
}

Sprite_Atlas :: struct {
	texture: framework.Texture_Handle,
	white:   framework.Sprite_Region,
	paddle:  framework.Sprite_Region,
	brick:   framework.Sprite_Region,
	ball:    framework.Sprite_Region,
}

Game_State :: struct {
	atlas:            Sprite_Atlas,
	world:            ^World_State,
	paused:           bool,
	show_diagnostics: bool,
}

World_State :: struct {
	camera:              framework.Camera,
	paddle_x:            f32,
	previous_paddle_x:   f32,
	ball_angle:          f32,
	previous_ball_angle: f32,
}

// Build a procedural 64x32 RGBA sprite atlas containing a padded white pixel,
// paddle, brick, and ball sprite regions. Caller owns the returned texture handle.
create_showcase_atlas :: proc(host: ^framework.Host) -> (Sprite_Atlas, bool) {
	pixels: [ATLAS_WIDTH * ATLAS_HEIGHT]framework.Color

	set_pixel :: proc(buf: ^[ATLAS_WIDTH * ATLAS_HEIGHT]framework.Color, x, y: int, c: framework.Color) {
		buf[y * ATLAS_WIDTH + x] = c
	}

	// 4x4 padded white block at (1, 1); sample inner (2, 2, 1, 1) to prevent edge bleeding.
	for y in 1 ..< 5 {
		for x in 1 ..< 5 {
			set_pixel(&pixels, x, y, framework.WHITE)
		}
	}

	// Paddle sprite (48x8) at (8, 2).
	for y in 0 ..< 8 {
		for x in 0 ..< 48 {
			is_corner := (x == 0 || x == 47) && (y == 0 || y == 7)
			if is_corner {
				continue
			}

			color := framework.Color{97, 218, 199, 255}
			if y == 0 || y == 1 {
				color = {184, 245, 236, 255}
			} else if y >= 6 {
				color = {54, 152, 142, 255}
			}
			if x < 6 || x >= 42 {
				color = {246, 189, 96, 255}
			}
			set_pixel(&pixels, 8 + x, 2 + y, color)
		}
	}

	// Brick sprite (36x12) at (2, 14), authored in grayscale so tint colors each row.
	for y in 0 ..< 12 {
		for x in 0 ..< 36 {
			shade := u8(215)
			if y <= 1 || x <= 1 {
				shade = 255
			} else if y >= 10 || x >= 34 {
				shade = 140
			}
			set_pixel(&pixels, 2 + x, 14 + y, {shade, shade, shade, 255})
		}
	}

	// Ball sprite (10x10) at (44, 14) with an off-center specular glint so rotation is visible.
	for y in 0 ..< 10 {
		for x in 0 ..< 10 {
			dx := f32(x) + 0.5 - 5.0
			dy := f32(y) + 0.5 - 5.0
			dist_sq := dx * dx + dy * dy
			if dist_sq > 23.0 {
				continue
			}

			color := framework.Color{242, 246, 252, 255}
			if dx > 0.5 && dy < -0.5 {
				color = {125, 211, 252, 255}
			} else if dist_sq > 14.0 {
				color = {166, 186, 210, 255}
			}
			set_pixel(&pixels, 44 + x, 14 + y, color)
		}
	}

	texture, ok := framework.create_texture_rgba(host, ATLAS_WIDTH, ATLAS_HEIGHT, pixels[:], .Nearest)
	if !ok {
		return {}, false
	}

	atlas := Sprite_Atlas {
		texture = texture,
		white   = framework.sprite_region(texture, {2, 2, 1, 1}),
		paddle  = framework.sprite_region_centered(texture, {8, 2, 48, 8}),
		brick   = framework.sprite_region_centered(texture, {2, 14, 36, 12}),
		ball    = framework.sprite_region_centered(texture, {44, 14, 10, 10}),
	}
	return atlas, true
}

// Initialize persistent game textures and the initial brick-breaker world.
// state points to the game's zeroed storage. Returns false if setup fails.
init :: proc(state: ^Game_State, host: ^framework.Host) -> bool {
	atlas, ok := create_showcase_atlas(host)
	if !ok {
		return false
	}
	state.atlas = atlas

	return reset_world(state, host)
}

// Replace the current world in state using host's world allocator and clear pause.
// Returns false if the new world could not be allocated.
reset_world :: proc(state: ^Game_State, host: ^framework.Host) -> bool {
	allocators := framework.host_allocators(host)
	state.world = nil
	state.paused = false
	framework.reset_world_memory(allocators)

	world, err := new(World_State, allocators.world_allocator)
	if err != nil {
		fmt.eprintf("Could not allocate the brick-breaker world: %v\n", err)
		return false
	}

	world.camera = framework.Camera{}
	world.paddle_x = GAME_WIDTH * 0.5
	world.previous_paddle_x = world.paddle_x
	state.world = world
	return true
}

// Handle game controls and presentation toggles, then advance the paddle and ball
// placeholder by tick.dt while play is active. Quit and Reset remain responsive while paused.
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

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset)) {
		return reset_world(state, host)
	}

	world := state.world
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Pause)) {
		state.paused = !state.paused
		world.previous_paddle_x = world.paddle_x
		world.previous_ball_angle = world.ball_angle
		return true
	}
	if state.paused {
		return true
	}

	world.previous_paddle_x = world.paddle_x
	world.previous_ball_angle = world.ball_angle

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
	world.ball_angle += BALL_SPIN_RATE * tick.dt
	return true
}

// Draw the world pass (batched arena walls, bricks, paddle, and rotating ball)
// followed by a native-resolution screen/UI pass. Returns false on a draw error.
draw :: proc(
	state: ^Game_State,
	host: ^framework.Host,
	target: ^framework.Draw,
	frame: framework.Frame,
) -> bool {
	world := state.world
	paddle_x := world.previous_paddle_x + (world.paddle_x - world.previous_paddle_x) * frame.alpha
	ball_angle := world.previous_ball_angle + (world.ball_angle - world.previous_ball_angle) * frame.alpha

	if !framework.begin_world_pass(target, world.camera, framework.Color{17, 24, 39, 255}) {
		return false
	}

	// Arena walls drawn via the atlas's 1x1 white region so they batch with all sprites.
	wall_color := framework.Color{51, 65, 85, 255}
	arena_w := f32(GAME_WIDTH) - ARENA_MARGIN_X * 2
	arena_h := ARENA_BOTTOM - ARENA_TOP
	if !framework.draw_solid_rect(target, {ARENA_MARGIN_X, ARENA_TOP, arena_w, WALL_THICKNESS}, wall_color, state.atlas.white) ||
	   !framework.draw_solid_rect(target, {ARENA_MARGIN_X, ARENA_TOP, WALL_THICKNESS, arena_h}, wall_color, state.atlas.white) ||
	   !framework.draw_solid_rect(target, {f32(GAME_WIDTH) - ARENA_MARGIN_X - WALL_THICKNESS, ARENA_TOP, WALL_THICKNESS, arena_h}, wall_color, state.atlas.white) {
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
					region    = state.atlas.brick,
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
			   region    = state.atlas.paddle,
			   transform = {position = {paddle_x, PADDLE_Y}, scale = {1, 1}},
			   tint      = framework.WHITE,
		   },
	   ) ||
	   !framework.draw_sprite(
			   target,
			   {
				   region    = state.atlas.ball,
				   transform = {
					   position = {paddle_x, PADDLE_Y - PADDLE_HEIGHT * 0.5 - BALL_RADIUS - 2},
					   scale    = {1, 1},
					   rotation = ball_angle,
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
	status := fmt.tprintf("Mode: %s (%s)   M: Mode   I: Scale   F11: Fullscreen   F3: Stats", mode_label, scale_label)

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

// Release game-owned GPU textures and world state before host shutdown.
// state points to game storage and may be only partially initialized.
shutdown :: proc(state: ^Game_State, host: ^framework.Host) {
	if framework.texture_handle_valid(state.atlas.texture) {
		_ = framework.destroy_texture(host, state.atlas.texture)
		state.atlas = {}
	}

	state.world = nil
	framework.reset_world_memory(framework.host_allocators(host))
}
