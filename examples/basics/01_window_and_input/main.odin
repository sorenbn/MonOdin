package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"

// Example 01: Window & Input
// Demonstrates the Game lifecycle callbacks, unified keyboard/mouse/gamepad Action_Bindings,
// analog action_value, discrete action_pressed/released edges, and logical pointer tracking.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Left,
	Right,
	Up,
	Down,
	Boost,
	Pulse,
	Quit,
}

State :: struct {
	camera:       framework.Camera,
	pos:          [2]f32,
	pointer:      [2]f32,
	pointer_in:   bool,
	boost_held:   bool,
	pulse_radius: f32,
	pulse_origin: [2]f32,
	press_count:  int,
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	_ = host
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.pos = {VIEW_W * 0.5, VIEW_H * 0.5}
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}

	move := [2]f32{
		framework.action_value(tick.input, framework.Action_Id(Action.Right)) -
			framework.action_value(tick.input, framework.Action_Id(Action.Left)),
		framework.action_value(tick.input, framework.Action_Id(Action.Down)) -
			framework.action_value(tick.input, framework.Action_Id(Action.Up)),
	}
	mag := math.hypot(move[0], move[1])
	if mag > 1 {
		move /= mag
	}

	state.boost_held = framework.action_value(tick.input, framework.Action_Id(Action.Boost)) > 0
	speed := f32(280) if state.boost_held else f32(150)
	state.pos += move * speed * tick.dt
	state.pos[0] = clamp(state.pos[0], 24, VIEW_W - 24)
	state.pos[1] = clamp(state.pos[1], 56, VIEW_H - 24)

	state.pointer = tick.input.pointer.position
	state.pointer_in = tick.input.pointer.inside

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Pulse)) {
		state.press_count += 1
		state.pulse_origin = state.pointer if state.pointer_in else state.pos
		state.pulse_radius = 6
	}
	if state.pulse_radius > 0 {
		state.pulse_radius += 180 * tick.dt
		if state.pulse_radius > 80 {
			state.pulse_radius = 0
		}
	}

	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, {18, 22, 32, 255}) {
		return false
	}

	if state.pointer_in {
		_ = framework.draw_line(target, state.pos, state.pointer, {97, 175, 239, 140})
		_ = framework.draw_rect_outline(target, {state.pointer[0] - 6, state.pointer[1] - 6, 12, 12}, {229, 192, 123, 255})
	}

	if state.pulse_radius > 0 {
		r := state.pulse_radius
		_ = framework.draw_rect_outline(
			target,
			{state.pulse_origin[0] - r, state.pulse_origin[1] - r, r * 2, r * 2},
			{152, 195, 121, 220},
		)
	}

	box_col := framework.Color{229, 192, 123, 255} if state.boost_held else framework.Color{97, 175, 239, 255}
	_ = framework.draw_solid_rect(target, {state.pos[0] - 14, state.pos[1] - 14, 28, 28}, box_col)
	_ = framework.draw_rect_outline(target, {state.pos[0] - 14, state.pos[1] - 14, 28, 28}, framework.WHITE)

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	_ = framework.draw_text(target, font, {16, 12}, "01 WINDOW & INPUT", {scale = 1.5, color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, 30}, "WASD/Arrows/Stick: Move | Shift: Boost | Space/Click: Pulse | Esc: Quit", {color = {180, 192, 210, 255}})
	_ = framework.draw_text(
		target,
		font,
		{16, VIEW_H - 18},
		fmt.tprintf("Pos (%.0f, %.0f) | Pointer (%.0f, %.0f) in=%v | Pulses: %d", state.pos[0], state.pos[1], state.pointer[0], state.pointer[1], state.pointer_in, state.press_count),
		{color = {152, 195, 121, 255}},
	)
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = state
	_ = host
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Left), .Key_A},
		{framework.Action_Id(Action.Left), .Key_Left},
		{framework.Action_Id(Action.Left), .Stick_Left},
		{framework.Action_Id(Action.Right), .Key_D},
		{framework.Action_Id(Action.Right), .Key_Right},
		{framework.Action_Id(Action.Right), .Stick_Right},
		{framework.Action_Id(Action.Up), .Key_W},
		{framework.Action_Id(Action.Up), .Key_Up},
		{framework.Action_Id(Action.Up), .Stick_Up},
		{framework.Action_Id(Action.Down), .Key_S},
		{framework.Action_Id(Action.Down), .Key_Down},
		{framework.Action_Id(Action.Down), .Stick_Down},
		{framework.Action_Id(Action.Boost), .Key_Left_Shift},
		{framework.Action_Id(Action.Boost), .Pad_Left_Shoulder},
		{framework.Action_Id(Action.Pulse), .Key_Space},
		{framework.Action_Id(Action.Pulse), .Mouse_Left},
		{framework.Action_Id(Action.Pulse), .Pad_South},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 01 - Window & Input",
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
