package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"

// Example 02: Shapes & Render Passes
// Contrasts begin_world_pass, begin_screen_pass(.Logical_Viewport), and
// begin_screen_pass(.Native_Pixels), plus primitives and set_draw_clip_rect.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Toggle_Clip,
	Quit,
}

State :: struct {
	camera:       framework.Camera,
	clip_enabled: bool,
	time:         f32,
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	_ = host
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.clip_enabled = true
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Clip)) {
		state.clip_enabled = !state.clip_enabled
	}
	state.time += tick.dt
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	// 1. World pass: coordinates transformed by camera.
	if !framework.begin_world_pass(target, state.camera, framework.OBSIDIAN) {
		return false
	}

	// Grid lines in world space.
	for x := f32(64); x < VIEW_W; x += 64 {
		_ = framework.draw_line(target, {x, 0}, {x, VIEW_H}, framework.SLATE_DARK)
	}
	for y := f32(64); y < VIEW_H; y += 64 {
		_ = framework.draw_line(target, {0, y}, {VIEW_W, y}, framework.SLATE_DARK)
	}

	// Animated shapes in world space.
	bob := math.sin(state.time * 2.5) * 24
	_ = framework.draw_solid_rect(target, {72, 130 + bob, 96, 64}, framework.CORNFLOWER_BLUE)
	_ = framework.draw_rect_outline(target, {72, 130 + bob, 96, 64}, framework.WHITE)
	_ = framework.draw_line(target, {72, 130 + bob}, {168, 194 + bob}, framework.GOLD)

	if !framework.end_world_pass(target) {
		return false
	}

	// 2. Logical-viewport screen pass: scales with the playable viewport (0..640 x 0..360).
	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	_ = framework.draw_text(target, font, {16, 12}, "02 SHAPES & PASSES", {scale = 1.5, color = framework.CORNFLOWER_BLUE})
	_ = framework.draw_text(target, font, {16, 30}, "Space: Toggle scissor clip box | Resize window to compare Logical vs Native passes | Esc: Quit", {color = framework.LIGHT_STEEL_BLUE})
	_ = framework.draw_text(target, font, {72, 92}, "World Pass", {color = framework.EMERALD})
	if !framework.end_screen_pass(target) {
		return false
	}

	// 3. Native-pixels screen pass: 1:1 physical drawable window pixels (ideal for crisp UI / debug tools).
	if !framework.begin_screen_pass(target, .Native_Pixels) {
		return false
	}

	win := framework.host_window_pixels(host)
	clip_box := framework.Rect{f32(win[0]) * 0.54, f32(win[1]) * 0.28, f32(win[0]) * 0.38, f32(win[1]) * 0.48}
	_ = framework.draw_solid_rect(target, clip_box, framework.color_with_alpha(framework.SLATE_DARK, 220))
	_ = framework.draw_rect_outline(target, clip_box, framework.CORAL if state.clip_enabled else framework.EMERALD)

	if state.clip_enabled {
		_ = framework.set_draw_clip_rect(target, clip_box)
	}
	slide := math.sin(state.time * 1.8) * 90
	for i in 0 ..< 5 {
		ry := clip_box.y + 24 + f32(i) * 44
		_ = framework.draw_solid_rect(target, {clip_box.x - 40 + slide, ry, clip_box.w + 80, 24}, framework.color_with_alpha(framework.MEDIUM_ORCHID, 200))
		_ = framework.draw_text(target, font, {clip_box.x + 12 + slide, ry + 6}, fmt.tprintf("Clipped native bar #%d (clip=%v)", i + 1, state.clip_enabled), {scale = 1.5, color = framework.WHITE})
	}
	if state.clip_enabled {
		_ = framework.set_draw_clip_rect(target, nil)
	}

	badge := fmt.tprintf("Native Pixels: %dx%d", win[0], win[1])
	_ = framework.draw_text(target, font, {f32(win[0]) - 16, f32(win[1]) - 24}, badge, {scale = 1.5, color = framework.GOLD, align = .Right})

	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = state
	_ = host
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Toggle_Clip), .Key_Space},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 02 - Shapes & Passes",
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
