package main

import "../../../framework"
import "core:fmt"
import "core:os"
import "core:path/filepath"

// Example 05: Frame Animation
// Demonstrates Animation_Frame slices, Animation_Player, advance_animation_frames,
// looping vs one-shot playback, playback speed scaling, and animation_restart.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Clip_Loop,
	Clip_Once,
	Toggle_Pause,
	Slower,
	Faster,
	Restart,
	Quit,
}

State :: struct {
	camera:     framework.Camera,
	atlas:      framework.Atlas_Handle,
	frames:     [4]framework.Animation_Frame,
	player:     framework.Animation_Player,
	looping:    bool,
	completions: int,
}

resolve_local :: proc(host: ^framework.Host, rel: string) -> string {
	if p, err := filepath.join({"examples", "basics", "05_animation", rel}, context.temp_allocator); err == nil && os.is_file(p) {
		return p
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if p, err := filepath.join({base, "..", "..", "examples", "basics", "05_animation", rel}, context.temp_allocator); err == nil && os.is_file(p) {
			return p
		}
	}
	return rel
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.looping = true

	atlas, ok := framework.load_atlas(host, resolve_local(host, "assets/brick_breaker.atlas"), {scope = .Application, watch = true})
	if !ok {
		return false
	}
	state.atlas = atlas

	r0, _ := framework.atlas_find_region(host, atlas, "ball_0")
	r1, _ := framework.atlas_find_region(host, atlas, "ball_1")
	r2, _ := framework.atlas_find_region(host, atlas, "ball_2")
	r3, _ := framework.atlas_find_region(host, atlas, "ball_3")

	state.frames = {
		{region = r0, duration = 0.16},
		{region = r1, duration = 0.16},
		{region = r2, duration = 0.16},
		{region = r3, duration = 0.16},
	}
	state.player = {speed = 1.0, playing = true}
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Clip_Loop)) {
		state.looping = true
		framework.animation_restart(&state.player)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Clip_Once)) {
		state.looping = false
		framework.animation_restart(&state.player)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Pause)) {
		state.player.playing = !state.player.playing
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Slower)) {
		state.player.speed = max(state.player.speed - 0.25, 0.25)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Faster)) {
		state.player.speed = min(state.player.speed + 0.25, 4.0)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Restart)) {
		framework.animation_restart(&state.player)
	}

	ev := framework.advance_animation_frames(&state.player, state.frames[:], state.looping, tick.dt)
	if ev.completed {
		state.completions += 1
	}
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, framework.OBSIDIAN) {
		return false
	}

	// Draw the active animated sprite magnified above center.
	cur_region := state.frames[state.player.frame_index].region
	if sp, ok := framework.atlas_region_sprite(host, cur_region); ok {
		_ = framework.draw_sprite(target, {
			region    = sp,
			transform = {position = {VIEW_W * 0.5, 195}, scale = {8, 8}},
			tint      = framework.WHITE,
		})
	}

	// Draw all 4 frames as a timeline strip near the bottom highlighting the active frame.
	for af, i in state.frames {
		cx := f32(200 + i * 80)
		cy := f32(80)
		active := i == state.player.frame_index
		slot := framework.rect_from_center({cx, cy}, {48, 48})
		_ = framework.draw_solid_rect(target, slot, framework.SLATE_DARK if active else framework.CHARCOAL)
		_ = framework.draw_rect_outline(target, slot, framework.EMERALD if active else framework.DIM_GRAY)
		if sp, ok := framework.atlas_region_sprite(host, af.region); ok {
			_ = framework.draw_sprite(target, {region = sp, transform = {position = {cx, cy}, scale = {3, 3}}, tint = framework.WHITE})
		}
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	mode := "Looping" if state.looping else "One-Shot"
	_ = framework.draw_text(target, font, {16, 12}, "05 FRAME ANIMATION", {scale = 1.5, color = framework.CORNFLOWER_BLUE})
	_ = framework.draw_text(target, font, {16, 30}, "1: Loop | 2: One-Shot | Space: Pause | [/]: Speed | R: Restart | Esc: Quit", {color = framework.LIGHT_STEEL_BLUE})
	_ = framework.draw_text(
		target,
		font,
		{VIEW_W * 0.5, 224},
		fmt.tprintf("Mode: %s | Frame: %d/%d | Speed: %.2fx | Playing: %v | Finished: %v | Loops: %d",
			mode, state.player.frame_index + 1, len(state.frames), state.player.speed, state.player.playing, state.player.finished, state.completions),
		{color = framework.GOLD, align = .Center},
	)
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = framework.destroy_atlas(host, state.atlas)
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Clip_Loop), .Key_1},
		{framework.Action_Id(Action.Clip_Once), .Key_2},
		{framework.Action_Id(Action.Toggle_Pause), .Key_Space},
		{framework.Action_Id(Action.Slower), .Key_Left_Bracket},
		{framework.Action_Id(Action.Faster), .Key_Right_Bracket},
		{framework.Action_Id(Action.Restart), .Key_R},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 05 - Animation",
		width          = 1280,
		height         = 720,
		logical_width  = VIEW_W,
		logical_height = VIEW_H,
		default_filter = .Nearest,
		tick_hz        = 60,
		action_count   = len(Action),
		bindings       = bindings[:],
	}
	if !framework.run(game, cfg) {
		os.exit(1)
	}
}
