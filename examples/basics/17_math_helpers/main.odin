package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"

// Example 17: 2D Game Math Helpers (math2d.odin)
// Demonstrates damp (exponential smoothing), spring_step, move_toward, shortest-arc
// angle_move_toward, vec2_rotate / vec2_perp, rect_intersection, color_from_hsv,
// and rand_point_in_circle. Press F3 anytime for the built-in diagnostics overlay.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Burst,
	Toggle_Stiff,
	Quit,
}

Spark :: struct {
	pos:   framework.Vec2,
	vel:   framework.Vec2,
	color: framework.Color,
	life:  f32,
}

State :: struct {
	camera:       framework.Camera,
	target:       framework.Vec2,
	damped_pos:   framework.Vec2,
	spring_pos:   framework.Vec2,
	spring_vel:   framework.Vec2,
	linear_pos:   framework.Vec2,
	turret_angle: f32,
	hue:          f32,
	bouncy:       bool,
	sparks:       [48]Spark,
}

spawn_burst :: proc(state: ^State, origin: framework.Vec2) {
	for &s in state.sparks {
		offset := framework.rand_point_in_circle(10)
		dir := framework.rand_unit_vec2()
		speed := framework.rand_range_f32(45, 165)
		s = {
			pos   = origin + offset,
			vel   = dir * speed,
			color = framework.color_from_hsv(state.hue + framework.rand_range_f32(-30, 30), 0.78, 1.0),
			life  = framework.rand_range_f32(0.35, 0.85),
		}
	}
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	_ = host
	center := framework.Vec2{VIEW_W * 0.5, VIEW_H * 0.5}
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, center)
	state.target = center
	state.damped_pos = {180, 200}
	state.spring_pos = {180, 200}
	state.linear_pos = {180, 200}
	state.bouncy = true
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Stiff)) {
		state.bouncy = !state.bouncy
	}

	if p, inside := framework.pointer_world_position(tick.input, state.camera); inside {
		state.target = p
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Burst)) {
		spawn_burst(state, state.target)
	}

	state.hue = math.mod(state.hue + tick.dt * 45, 360)

	// 1. Frame-rate independent exponential damping.
	state.damped_pos = framework.damp(state.damped_pos, state.target, 7.5, tick.dt)

	// 2. Harmonic spring follower (bouncy vs critically damped feel).
	stiffness := f32(220) if state.bouncy else f32(220)
	damping := f32(9.5) if state.bouncy else f32(29.0)
	framework.spring_step(&state.spring_pos, &state.spring_vel, state.target, stiffness, damping, tick.dt)

	// 3. Constant-speed linear chase without overshoot.
	state.linear_pos = framework.move_toward(state.linear_pos, state.target, 140.0 * tick.dt)

	// 4. Shortest-arc turret aiming across the +/-PI wrap boundary.
	turret_pos := framework.Vec2{110, 145}
	desired_angle := framework.vec2_angle(state.target - turret_pos)
	state.turret_angle = framework.angle_move_toward(state.turret_angle, desired_angle, 3.6 * tick.dt)

	// 5. Update radial spark particles.
	for &s in state.sparks {
		if s.life <= 0 {
			continue
		}
		s.life = max(s.life - tick.dt, 0)
		s.vel = framework.damp(s.vel, framework.Vec2{}, 3.5, tick.dt)
		s.pos += s.vel * tick.dt
	}

	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, framework.OBSIDIAN) {
		return false
	}

	// Rect helpers: interactive overlap & intersection highlight zone.
	zone := framework.Rect{430, 90, 150, 130}
	cursor_box := framework.rect_from_center(state.target, {52, 38})
	inside_zone := framework.rect_contains(zone, state.target)
	_ = framework.draw_solid_rect(target, zone, framework.SLATE_DARK if inside_zone else framework.CHARCOAL)
	_ = framework.draw_rect_outline(target, zone, framework.CORNFLOWER_BLUE)
	_ = framework.draw_rect_outline(target, cursor_box, framework.color_with_alpha(framework.GOLD, 220))
	if inter, hit := framework.rect_intersection(zone, cursor_box); hit {
		_ = framework.draw_solid_rect(target, inter, framework.color_with_alpha(framework.CRIMSON, 150))
		_ = framework.draw_rect_outline(target, inter, framework.LIGHT_PINK)
	}

	// Turret with shortest-arc angle rotation + perpendicular barrel wings.
	turret_pos := framework.Vec2{110, 145}
	fwd := framework.vec2_from_angle(state.turret_angle)
	perp := framework.vec2_perp(fwd)
	_ = framework.draw_solid_rect(target, framework.rect_from_center(turret_pos, {26, 26}), framework.SLATE_DARK)
	_ = framework.draw_rect_outline(target, framework.rect_from_center(turret_pos, {26, 26}), framework.EMERALD)
	_ = framework.draw_line(target, turret_pos, turret_pos + fwd * 44, framework.EMERALD)
	_ = framework.draw_line(target, turret_pos + fwd * 22 - perp * 9, turret_pos + fwd * 22 + perp * 9, framework.CORNFLOWER_BLUE)
	_ = framework.draw_line(target, turret_pos, state.target, framework.color_with_alpha(framework.SLATE_GRAY, 120))

	// Followers: damped (cornflower blue), spring (HSV rainbow), linear (gold).
	_ = framework.draw_line(target, state.damped_pos, state.target, framework.color_with_alpha(framework.CORNFLOWER_BLUE, 90))
	_ = framework.draw_line(target, state.spring_pos, state.target, framework.color_with_alpha(framework.MEDIUM_ORCHID, 90))
	_ = framework.draw_line(target, state.linear_pos, state.target, framework.color_with_alpha(framework.GOLD, 90))

	_ = framework.draw_solid_rect(target, framework.rect_from_center(state.linear_pos, {14, 14}), framework.GOLD)
	_ = framework.draw_solid_rect(target, framework.rect_from_center(state.damped_pos, {16, 16}), framework.CORNFLOWER_BLUE)
	spring_col := framework.color_from_hsv(state.hue, 0.75, 0.98)
	_ = framework.draw_solid_rect(target, framework.rect_from_center(state.spring_pos, {18, 18}), spring_col)
	_ = framework.draw_rect_outline(target, framework.rect_from_center(state.spring_pos, {18, 18}), framework.WHITE)

	// Random circle burst sparks.
	for s in state.sparks {
		if s.life <= 0 {
			continue
		}
		a := u8(clamp(s.life * 320, f32(0), f32(255)))
		_ = framework.draw_solid_rect(target, framework.rect_from_center(s.pos, {4, 4}), framework.color_with_alpha(s.color, a))
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	spring_mode := "Bouncy (damping=9.5)" if state.bouncy else "Crisp (damping=29)"
	_ = framework.draw_text(target, font, {16, 12}, "17 2D MATH HELPERS", {scale = 1.5, color = framework.CORNFLOWER_BLUE})
	_ = framework.draw_text(target, font, {16, 30}, "Move Mouse: Aim & Follow | Click/Space: Spark Burst | S: Spring Damping | F3: Stats | Esc: Quit", {color = framework.LIGHT_STEEL_BLUE})
	_ = framework.draw_text(target, font, {110, 258}, fmt.tprintf("Turret %.0f deg", math.to_degrees(state.turret_angle)), {color = framework.EMERALD, align = .Center})
	_ = framework.draw_text(target, font, {505, 126}, "rect_intersection zone", {color = framework.CORNFLOWER_BLUE, align = .Center})
	_ = framework.draw_text(
		target,
		font,
		{16, VIEW_H - 18},
		fmt.tprintf("Blue: damp() | Rainbow: spring_step() [%s] | Gold: move_toward()", spring_mode),
		{color = framework.ALICE_BLUE},
	)
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = state
	_ = host
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Burst), .Mouse_Left},
		{framework.Action_Id(Action.Burst), .Key_Space},
		{framework.Action_Id(Action.Toggle_Stiff), .Key_S},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 17 - 2D Math Helpers",
		width          = 1280,
		height         = 720,
		logical_width  = VIEW_W,
		logical_height = VIEW_H,
		tick_hz        = 60,
		action_count   = len(Action),
		bindings       = bindings[:],
	}
	if !framework.run(game, cfg) {
		os.exit(1)
	}
}
