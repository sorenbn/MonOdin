package main

import "../../../framework"
import "core:math"
import "core:os"

// Example 06: Offscreen Render Targets
// Demonstrates create_render_target, begin_target_pass / end_target_pass, and
// compositing a live offscreen minimap texture into the screen HUD.

VIEW_W :: 640
VIEW_H :: 360
MINIMAP_W :: 160
MINIMAP_H :: 90

Action :: enum {
	Left, Right, Up, Down,
	Quit,
}

State :: struct {
	main_cam:    framework.Camera,
	minimap_cam: framework.Camera,
	minimap_tex: framework.Texture_Handle,
	player_pos:  [2]f32,
	time:        f32,
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.main_cam = framework.camera_centered({VIEW_W, VIEW_H}, {0, 0}, zoom = 1.25)
	state.minimap_cam = framework.camera_centered({MINIMAP_W, MINIMAP_H}, {0, 0}, zoom = 0.22)
	state.player_pos = {0, 0}

	rt, ok := framework.create_render_target(host, MINIMAP_W, MINIMAP_H, .Nearest, .Alpha, .Application)
	if !ok {
		return false
	}
	state.minimap_tex = rt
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
	state.player_pos += move * 180 * tick.dt
	state.player_pos[0] = clamp(state.player_pos[0], -300, 300)
	state.player_pos[1] = clamp(state.player_pos[1], -170, 170)
	state.main_cam.position += (state.player_pos - state.main_cam.position) * min(8 * tick.dt, 1)
	state.time += tick.dt
	return true
}

draw_scene_geometry :: proc(target: ^framework.Draw, state: ^State) {
	// Arena boundary and landmarks.
	_ = framework.draw_rect_outline(target, {-320, -190, 640, 380}, {72, 82, 102, 255})
	_ = framework.draw_solid_rect(target, {-220, -120, 72, 48}, {224, 108, 117, 255})
	_ = framework.draw_solid_rect(target, {140, -100, 80, 64}, {152, 195, 121, 255})
	_ = framework.draw_solid_rect(target, {-160, 70, 90, 50}, {198, 120, 221, 255})
	_ = framework.draw_solid_rect(target, {120, 80, 60, 60}, {229, 192, 123, 255})

	// Orbiting beacon.
	bx := math.cos(state.time * 1.4) * 100
	by := math.sin(state.time * 1.4) * 70
	_ = framework.draw_solid_rect(target, {bx - 10, by - 10, 20, 20}, {86, 182, 194, 255})

	// Player marker.
	p := state.player_pos
	_ = framework.draw_solid_rect(target, {p[0] - 12, p[1] - 12, 24, 24}, {97, 175, 239, 255})
	_ = framework.draw_rect_outline(target, {p[0] - 12, p[1] - 12, 24, 24}, framework.WHITE)
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	// 1. Render zoomed-out overview into the offscreen minimap texture.
	if !framework.begin_target_pass(target, state.minimap_tex, framework.Color{12, 16, 24, 255}, state.minimap_cam, true) {
		return false
	}
	draw_scene_geometry(target, state)
	if !framework.end_target_pass(target) {
		return false
	}

	// 2. Render main camera view into the window.
	if !framework.begin_world_pass(target, state.main_cam, {18, 22, 32, 255}) {
		return false
	}
	draw_scene_geometry(target, state)
	if !framework.end_world_pass(target) {
		return false
	}

	// 3. Draw HUD + live minimap texture in the top-right corner.
	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	_ = framework.draw_text(target, font, {16, 12}, "06 OFFSCREEN RENDER TARGETS", {scale = 1.5, color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, 30}, "WASD/Arrows: Move across the world and watch the offscreen minimap update live | Esc: Quit", {color = {180, 192, 210, 255}})

	map_rect := framework.Rect{VIEW_W - MINIMAP_W - 14, 48, MINIMAP_W, MINIMAP_H}
	_ = framework.draw_sprite(target, {
		region    = framework.sprite_region(state.minimap_tex),
		transform = {position = {map_rect.x, map_rect.y}, scale = {1, 1}},
		tint      = framework.WHITE,
	})
	_ = framework.draw_rect_outline(target, map_rect, {97, 175, 239, 255})
	_ = framework.draw_text(target, font, {map_rect.x + 4, map_rect.y + MINIMAP_H + 4}, "Offscreen Target (160x90)", {color = {229, 192, 123, 255}})
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = framework.destroy_texture(host, state.minimap_tex)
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
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 06 - Render Targets",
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
