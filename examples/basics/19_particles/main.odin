package main

import "../../../framework"
import "core:fmt"
import "core:math"

// Example 19: 2D Particle System
// Demonstrates Host's built-in Square/Circle/Soft_Glow particle visuals,
// World-space trails vs Local-space attached auras, random start frame + flipbook
// sprite-sheet animation, and one-shot bursts on click.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Burst,
	Toggle_Orbit,
	Quit,
}

State :: struct {
	camera:          framework.Camera,
	particles:       framework.Particle_System,
	flipbook_tex:    framework.Texture_Handle,
	world_emitter:   framework.Particle_Emitter_Handle,
	local_emitter:   framework.Particle_Emitter_Handle,
	sprite_emitter:  framework.Particle_Emitter_Handle,
	burst_cfg:       framework.Particle_Config,
	orbit_time:      f32,
	orbit_enabled:   bool,
}

// Generate a crisp 4-frame 64x16 procedural sparkle/diamond flipbook texture (4 frames of 16x16).
create_sparkle_flipbook :: proc(host: ^framework.Host) -> (framework.Texture_Handle, bool) {
	FRAME_SZ :: 16
	FRAMES :: 4
	TEX_W :: FRAME_SZ * FRAMES
	TEX_H :: FRAME_SZ

	pixels: [TEX_W * TEX_H]framework.Color
	for f in 0 ..< FRAMES {
		cx := f32(FRAME_SZ) * 0.5
		cy := f32(FRAME_SZ) * 0.5
		for y in 0 ..< FRAME_SZ {
			dy := (f32(y) + 0.5) - cy
			for x in 0 ..< FRAME_SZ {
				dx := (f32(x) + 0.5) - cx
				ax := abs(dx)
				ay := abs(dy)
				col := framework.TRANSPARENT

				switch f {
				case 0:
					// Small diamond seed
					if ax + ay <= 3.5 {
						col = framework.WHITE
					}
				case 1:
					// Expanding 4-point star
					if (ax <= 1.5 && ay <= 6.5) || (ay <= 1.5 && ax <= 6.5) || (ax + ay <= 4.0) {
						col = framework.WHITE
					}
				case 2:
					// Full crisp cross + diagonal glint
					if (ax <= 1.5 && ay <= 7.0) || (ay <= 1.5 && ax <= 7.0) || (abs(ax - ay) <= 1.2 && ax <= 4.5) {
						col = framework.WHITE
					}
				case 3:
					// Hollow fading ring burst
					d := math.sqrt(dx * dx + dy * dy)
					if d >= 4.0 && d <= 6.5 {
						col = framework.WHITE
					}
				}
				pixels[y * TEX_W + f * FRAME_SZ + x] = col
			}
		}
	}

	return framework.create_texture_rgba(host, TEX_W, TEX_H, pixels[:], .Nearest, .Alpha, .Application)
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	alloc := framework.host_allocators(host).world_allocator
	state.camera = framework.camera_bottom_left({VIEW_W, VIEW_H})
	state.orbit_enabled = true

	tex, ok := create_sparkle_flipbook(host)
	if !ok {
		return false
	}
	state.flipbook_tex = tex

	framework.particles_init(&state.particles, alloc, 2048)

	// 1. World-space comet trail (built-in Soft_Glow + Additive).
	world_cfg := framework.Particle_Config{
		shape          = .Circle,
		shape_size     = {5, 5},
		space          = .World,
		emit_rate      = 75,
		lifetime_min   = 0.55,
		lifetime_max   = 0.95,
		speed_min      = 12,
		speed_max      = 35,
		angle_min_deg  = 60,
		angle_max_deg  = 120,
		gravity        = {0, 35},
		drag           = 1.2,
		size_start_min = 12,
		size_start_max = 18,
		size_end_min   = 2,
		size_end_max   = 5,
		size_ease      = .Quadratic_Out,
		aspect         = 1,
		color_start    = framework.GOLD,
		color_end      = framework.color_with_alpha(framework.ORANGE_RED, 0),
		color_ease     = .Linear,
		visual         = .Soft_Glow,
		blend          = .Additive,
	}
	state.world_emitter = framework.particles_add_emitter(&state.particles, {140, 180}, world_cfg)

	// 2. Local-space ring aura (particles travel with the orbiting orb).
	local_cfg := framework.Particle_Config{
		shape          = .Ring,
		shape_size     = {22, 16},
		space          = .Local,
		emit_rate      = 55,
		lifetime_min   = 0.4,
		lifetime_max   = 0.75,
		speed_min      = 8,
		speed_max      = 24,
		angle_min_deg  = 0,
		angle_max_deg  = 360,
		drag           = 2.0,
		size_start_min = 6,
		size_start_max = 10,
		size_end_min   = 1,
		size_end_max   = 3,
		size_ease      = .Cubic_Out,
		aspect         = 1,
		color_start    = framework.AQUA,
		color_end      = framework.color_with_alpha(framework.ROYAL_BLUE, 0),
		color_ease     = .Linear,
		visual         = .Circle,
		blend          = .Additive,
	}
	state.local_emitter = framework.particles_add_emitter(&state.particles, {320, 180}, local_cfg)

	// 3. Flipbook sprite-sheet emitter with random start frames + animated cycling.
	sprite_cfg := framework.Particle_Config{
		shape               = .Box,
		shape_size          = {60, 14},
		space               = .World,
		emit_rate           = 28,
		lifetime_min        = 0.7,
		lifetime_max        = 1.2,
		speed_min           = 35,
		speed_max           = 85,
		angle_min_deg       = 70,
		angle_max_deg       = 110,
		gravity             = {0, -60},
		drag                = 0.4,
		rotation_min_deg    = 0,
		rotation_max_deg    = 360,
		angular_vel_min_deg = -120,
		angular_vel_max_deg = 120,
		size_start_min      = 12,
		size_start_max      = 18,
		size_end_min        = 4,
		size_end_max        = 8,
		size_ease           = .Quadratic_In,
		aspect              = 1,
		color_start         = framework.HOT_PINK,
		color_end           = framework.color_with_alpha(framework.VIOLET, 0),
		color_ease          = .Linear,
		blend               = .Additive,
		filter              = .Nearest,
		frame_count         = 4,
		frame_cols          = 4,
		frame_fps           = 8,
		animate_frames      = true,
		random_start_frame  = true,
	}
	state.sprite_emitter = framework.particles_add_emitter(&state.particles, {510, 145}, sprite_cfg, state.flipbook_tex)

	// 4. Velocity-aligned spark burst config used on Left Click / Space.
	state.burst_cfg = {
		shape             = .Point,
		space             = .World,
		burst_count       = 36,
		lifetime_min      = 0.35,
		lifetime_max      = 0.75,
		speed_min         = 70,
		speed_max         = 220,
		angle_min_deg     = 0,
		angle_max_deg     = 360,
		gravity           = {0, -260},
		drag              = 1.8,
		align_to_velocity = true,
		size_start_min    = 3,
		size_start_max    = 5,
		size_end_min      = 1,
		size_end_max      = 2,
		size_ease         = .Linear,
		aspect            = 3.0,
		color_start       = framework.YELLOW,
		color_end         = framework.color_with_alpha(framework.CRIMSON, 0),
		color_ease        = .Quadratic_In,
		visual            = .Square,
		blend             = .Additive,
	}

	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Orbit)) {
		state.orbit_enabled = !state.orbit_enabled
	}

	if state.orbit_enabled {
		state.orbit_time += tick.dt
	}

	orbit_r := f32(42)
	world_pos := framework.Vec2{140 + math.cos(state.orbit_time * 2.2) * orbit_r, 180 + math.sin(state.orbit_time * 2.2) * orbit_r}
	local_pos := framework.Vec2{320 + math.cos(state.orbit_time * 2.2) * orbit_r, 180 + math.sin(state.orbit_time * 2.2) * orbit_r}
	framework.particles_set_emitter_pos(&state.particles, state.world_emitter, world_pos)
	framework.particles_set_emitter_pos(&state.particles, state.local_emitter, local_pos)

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Burst)) {
		pos := framework.Vec2{VIEW_W * 0.5, VIEW_H * 0.5}
		if world_ptr, inside := framework.pointer_world_position(tick.input, state.camera); inside {
			pos = world_ptr
		}
		framework.particles_burst(&state.particles, pos, state.burst_cfg)
	}

	framework.particles_update(&state.particles, tick.dt)
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, framework.OBSIDIAN) {
		return false
	}

	// Draw subtle guide rings for the two orbiting emitters.
	orbit_r := f32(42)
	w_pos := framework.Vec2{140 + math.cos(state.orbit_time * 2.2) * orbit_r, 180 + math.sin(state.orbit_time * 2.2) * orbit_r}
	l_pos := framework.Vec2{320 + math.cos(state.orbit_time * 2.2) * orbit_r, 180 + math.sin(state.orbit_time * 2.2) * orbit_r}
	_ = framework.draw_solid_rect(target, {w_pos[0] - 3, w_pos[1] - 3, 6, 6}, framework.WHITE)
	_ = framework.draw_solid_rect(target, {l_pos[0] - 3, l_pos[1] - 3, 6, 6}, framework.WHITE)

	if !framework.particles_draw(target, &state.particles, frame.alpha) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	_ = framework.draw_text(target, font, {14, 12}, "19: 2D Particle System (Click/Space = Spark Burst, M = Pause Orbit)", {color = framework.WHITE})
	_ = framework.draw_text(
		target,
		font,
		{14, 26},
		fmt.tprintf("Active particles: %d / %d", framework.particles_count(&state.particles), framework.particles_capacity(&state.particles)),
		{color = framework.SKY_BLUE},
	)
	_ = framework.draw_text(target, font, {75, 290}, "World Space\n(Soft_Glow)", {color = framework.GOLD})
	_ = framework.draw_text(target, font, {260, 290}, "Local Space\n(Circle Ring)", {color = framework.AQUA})
	_ = framework.draw_text(target, font, {440, 290}, "Flipbook Sheet\n(Random Start)", {color = framework.HOT_PINK})

	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	if framework.texture_handle_valid(state.flipbook_tex) {
		_ = framework.destroy_texture(host, state.flipbook_tex)
		state.flipbook_tex = {}
	}
}

main :: proc() {
	game := framework.Game(State){
		init     = init,
		update   = update,
		draw     = draw,
		shutdown = shutdown,
	}

	bindings := [?]framework.Action_Binding{
		{action = framework.Action_Id(Action.Burst), control = .Mouse_Left},
		{action = framework.Action_Id(Action.Burst), control = .Key_Space},
		{action = framework.Action_Id(Action.Toggle_Orbit), control = .Key_M},
		{action = framework.Action_Id(Action.Quit), control = .Key_Escape},
	}

	cfg := framework.Run_Config{
		title          = "MonOdin 19 - Particles",
		width          = 1280,
		height         = 720,
		logical_width  = VIEW_W,
		logical_height = VIEW_H,
		render_mode    = .Direct,
		action_count   = len(Action),
		bindings       = bindings[:],
	}

	_ = framework.run(game, cfg)
}
