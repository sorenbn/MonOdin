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

	move := framework.Vec2{
		framework.action_value(tick.input, framework.Action_Id(Action.Right)) -
			framework.action_value(tick.input, framework.Action_Id(Action.Left)),
		framework.action_value(tick.input, framework.Action_Id(Action.Up)) -
			framework.action_value(tick.input, framework.Action_Id(Action.Down)),
	}
	state.player_pos += move * 180 * tick.dt
	state.player_pos = framework.rect_clamp_point({-300, -170, 600, 340}, state.player_pos)
	state.main_cam.position = framework.damp(state.main_cam.position, state.player_pos, 8.0, tick.dt)
	state.time += tick.dt
	return true
}

draw_scene_geometry :: proc(target: ^framework.Draw, state: ^State) {
	// Arena boundary and landmarks.
	_ = framework.draw_rect_outline(target, {-320, -190, 640, 380}, framework.SLATE_GRAY)
	_ = framework.draw_solid_rect(target, {-220, -120, 72, 48}, framework.CORAL)
	_ = framework.draw_solid_rect(target, {140, -100, 80, 64}, framework.EMERALD)
	_ = framework.draw_solid_rect(target, {-160, 70, 90, 50}, framework.MEDIUM_ORCHID)
	_ = framework.draw_solid_rect(target, {120, 80, 60, 60}, framework.GOLD)

	// Orbiting beacon.
	beacon := framework.Vec2{math.cos(state.time * 1.4) * 100, math.sin(state.time * 1.4) * 70}
	_ = framework.draw_solid_rect(target, framework.rect_from_center(beacon, {20, 20}), framework.TURQUOISE)

	// Player marker.
	player_rect := framework.rect_from_center(state.player_pos, {24, 24})
	_ = framework.draw_solid_rect(target, player_rect, framework.CORNFLOWER_BLUE)
	_ = framework.draw_rect_outline(target, player_rect, framework.WHITE)
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	// 1. Render zoomed-out overview into the offscreen minimap texture.
	if !framework.begin_target_pass(target, state.minimap_tex, framework.color_darken(framework.OBSIDIAN, 0.35), state.minimap_cam, true) {
		return false
	}
	draw_scene_geometry(target, state)
	if !framework.end_target_pass(target) {
		return false
	}

	// 2. Render main camera view into the window.
	if !framework.begin_world_pass(target, state.main_cam, framework.OBSIDIAN) {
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
	_ = framework.draw_text(target, font, {16, 12}, "06 OFFSCREEN RENDER TARGETS", {scale = 1.5, color = framework.CORNFLOWER_BLUE})
	_ = framework.draw_text(target, font, {16, 30}, "WASD/Arrows: Move across the world and watch the offscreen minimap update live | Esc: Quit", {color = framework.LIGHT_STEEL_BLUE})

	map_rect := framework.Rect{VIEW_W - MINIMAP_W - 14, 48, MINIMAP_W, MINIMAP_H}
	_ = framework.draw_sprite(target, {
		region    = framework.sprite_region(state.minimap_tex),
		transform = {position = {map_rect.x, map_rect.y}, scale = {1, 1}},
		tint      = framework.WHITE,
	})
	_ = framework.draw_rect_outline(target, map_rect, framework.CORNFLOWER_BLUE)
	_ = framework.draw_text(target, font, {map_rect.x + 4, map_rect.y + MINIMAP_H + 4}, "Offscreen Target (160x90)", {color = framework.GOLD})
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
