package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"

// Example 03: Camera & Presentation Scaling
// Demonstrates camera_centered pan/zoom/rotation, pointer_world_position, snap_pixel,
// .Direct vs .Canvas render mode, integer scaling, and borderless fullscreen.

VIEW_W :: 480
VIEW_H :: 270

Action :: enum {
	Left, Right, Up, Down,
	Zoom_In, Zoom_Out,
	Rot_Left, Rot_Right,
	Toggle_Snap,
	Toggle_Mode,
	Toggle_Integer,
	Toggle_Fullscreen,
	Reset_Cam,
	Quit,
}

State :: struct {
	camera:        framework.Camera,
	pointer_world: [2]f32,
	pointer_in:    bool,
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	_ = host
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {0, 0}, zoom = 1.0)
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}

	pan := framework.Vec2{
		framework.action_value(tick.input, framework.Action_Id(Action.Right)) -
			framework.action_value(tick.input, framework.Action_Id(Action.Left)),
		framework.action_value(tick.input, framework.Action_Id(Action.Up)) -
			framework.action_value(tick.input, framework.Action_Id(Action.Down)),
	}
	state.camera.position += pan * (180 / framework.camera_zoom(state.camera)) * tick.dt

	zoom_dir := framework.action_value(tick.input, framework.Action_Id(Action.Zoom_In)) -
		framework.action_value(tick.input, framework.Action_Id(Action.Zoom_Out))
	if zoom_dir != 0 {
		state.camera.zoom = clamp(framework.camera_zoom(state.camera) * math.pow(2.0, zoom_dir * tick.dt), f32(0.4), f32(4.0))
	}

	rot_dir := framework.action_value(tick.input, framework.Action_Id(Action.Rot_Right)) -
		framework.action_value(tick.input, framework.Action_Id(Action.Rot_Left))
	state.camera.rotation += rot_dir * 1.4 * tick.dt

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Snap)) {
		state.camera.snap_pixel = !state.camera.snap_pixel
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Mode)) {
		next := framework.Render_Mode.Canvas if framework.host_render_mode(host) == .Direct else .Direct
		_ = framework.set_render_mode(host, next)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Integer)) {
		framework.set_integer_scale(host, !framework.host_integer_scale(host))
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Fullscreen)) {
		next := framework.Window_Mode.Windowed if framework.host_window_mode(host) != .Windowed else .Borderless_Fullscreen
		_ = framework.set_window_mode(host, next)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset_Cam)) {
		state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {0, 0}, zoom = 1.0)
	}

	state.pointer_world, state.pointer_in = framework.pointer_world_position(tick.input, state.camera)
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, framework.OBSIDIAN) {
		return false
	}

	// World-space coordinate grid around origin (0, 0).
	for i := -8; i <= 8; i += 1 {
		v := f32(i * 32)
		col := framework.DIM_GRAY if i == 0 else framework.SLATE_DARK
		_ = framework.draw_line(target, {v, -256}, {v, 256}, col)
		_ = framework.draw_line(target, {-256, v}, {256, v}, col)
	}

	// Landmarks at world coordinates.
	_ = framework.draw_solid_rect(target, {-24, -24, 48, 48}, framework.CORNFLOWER_BLUE)
	_ = framework.draw_solid_rect(target, {96, -48, 40, 40}, framework.EMERALD)
	_ = framework.draw_solid_rect(target, {-140, 40, 56, 36}, framework.CORAL)
	_ = framework.draw_text(target, font, {-22, -28}, "(0, 0)", {color = framework.WHITE})

	// World-space cursor crosshair mapped through pointer_world_position.
	if state.pointer_in {
		p := state.pointer_world
		_ = framework.draw_line(target, {p[0] - 8, p[1]}, {p[0] + 8, p[1]}, framework.GOLD)
		_ = framework.draw_line(target, {p[0], p[1] - 8}, {p[0], p[1] + 8}, framework.GOLD)
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	mode := "Canvas" if framework.host_render_mode(host) == .Canvas else "Direct"
	_ = framework.draw_solid_rect(target, {0, 0, VIEW_W, 38}, framework.color_with_alpha(framework.BLACK, 195))
	_ = framework.draw_text(target, font, {8, 6}, "03 CAMERA & SCALING", {color = framework.CORNFLOWER_BLUE})
	_ = framework.draw_text(target, font, {8, 18}, "WASD:Pan | Q/E:Zoom | Z/X:Rotate | S:Snap | M:Mode | I:IntScale | R:Reset", {color = framework.LIGHT_STEEL_BLUE})
	_ = framework.draw_text(
		target,
		font,
		{8, VIEW_H - 14},
		fmt.tprintf("Cam(%.0f,%.0f) Zoom:%.2fx Rot:%.0fdeg Snap:%v | %s Int:%v | MouseW(%.0f,%.0f)",
			state.camera.position[0], state.camera.position[1], framework.camera_zoom(state.camera),
			math.to_degrees(state.camera.rotation), state.camera.snap_pixel, mode, framework.host_integer_scale(host),
			state.pointer_world[0], state.pointer_world[1]),
		{color = framework.EMERALD},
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
		{framework.Action_Id(Action.Right), .Key_D},
		{framework.Action_Id(Action.Right), .Key_Right},
		{framework.Action_Id(Action.Up), .Key_W},
		{framework.Action_Id(Action.Up), .Key_Up},
		{framework.Action_Id(Action.Down), .Key_S},
		{framework.Action_Id(Action.Down), .Key_Down},
		{framework.Action_Id(Action.Zoom_In), .Key_E},
		{framework.Action_Id(Action.Zoom_Out), .Key_Q},
		{framework.Action_Id(Action.Rot_Left), .Key_Z},
		{framework.Action_Id(Action.Rot_Right), .Key_X},
		{framework.Action_Id(Action.Toggle_Snap), .Key_P},
		{framework.Action_Id(Action.Toggle_Mode), .Key_M},
		{framework.Action_Id(Action.Toggle_Integer), .Key_I},
		{framework.Action_Id(Action.Toggle_Fullscreen), .Key_F11},
		{framework.Action_Id(Action.Reset_Cam), .Key_R},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 03 - Camera & Scaling",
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
