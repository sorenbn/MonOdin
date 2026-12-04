package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"

// Example 11: Audio & Pooled Voices
// Demonstrates load_sound, play_sound with pitch/volume, 32-voice overlapping bursts,
// Audio_Group (.SFX / .UI) volume control, pause/resume, and stop_all_sounds.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Play_1, Play_2, Play_3, Play_4,
	Burst,
	Toggle_Pause,
	Stop_All,
	Vol_Down,
	Vol_Up,
	Quit,
}

State :: struct {
	camera:   framework.Camera,
	sfx_1:    framework.Sound_Handle,
	sfx_2:    framework.Sound_Handle,
	sfx_3:    framework.Sound_Handle,
	sfx_4:    framework.Sound_Handle,
	paused:   bool,
	last_msg: string,
}

resolve_local :: proc(host: ^framework.Host, rel: string) -> string {
	if p, err := filepath.join({"examples", "basics", "11_audio", rel}, context.temp_allocator); err == nil && os.is_file(p) {
		return p
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if p, err := filepath.join({base, "..", "..", "examples", "basics", "11_audio", rel}, context.temp_allocator); err == nil && os.is_file(p) {
			return p
		}
	}
	return rel
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.last_msg = "Press 1-4 or B to play WAV sounds"

	ok: bool
	if state.sfx_1, ok = framework.load_sound(host, resolve_local(host, "assets/brick_hit.wav"), {watch = true}); !ok { return false }
	if state.sfx_2, ok = framework.load_sound(host, resolve_local(host, "assets/paddle_hit.wav"), {watch = true}); !ok { return false }
	if state.sfx_3, ok = framework.load_sound(host, resolve_local(host, "assets/wall_hit.wav"), {watch = true}); !ok { return false }
	if state.sfx_4, ok = framework.load_sound(host, resolve_local(host, "assets/win.wav"), {watch = true}); !ok { return false }
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Play_1)) {
		_ = framework.play_sound(host, state.sfx_1, .SFX, 0.9)
		state.last_msg = "Played brick_hit.wav (.SFX)"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Play_2)) {
		_ = framework.play_sound(host, state.sfx_2, .SFX, 0.9)
		state.last_msg = "Played paddle_hit.wav (.SFX)"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Play_3)) {
		_ = framework.play_sound(host, state.sfx_3, .SFX, 0.9)
		state.last_msg = "Played wall_hit.wav (.SFX)"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Play_4)) {
		_ = framework.play_sound(host, state.sfx_4, .UI, 0.85)
		state.last_msg = "Played win.wav (.UI)"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Burst)) {
		for i in 0 ..< 8 {
			_ = framework.play_sound(host, state.sfx_1, .SFX, 0.45, 0.75 + f32(i) * 0.12)
		}
		state.last_msg = "Played 8-voice pitch-stepped overlap burst!"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Pause)) {
		state.paused = !state.paused
		if state.paused {
			framework.pause_all_sounds(host)
			state.last_msg = "Paused all active voices"
		} else {
			framework.resume_all_sounds(host)
			state.last_msg = "Resumed all voices"
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Stop_All)) {
		state.paused = false
		framework.stop_all_sounds(host)
		state.last_msg = "Stopped all voices"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Vol_Down)) {
		framework.set_audio_group_volume(host, .SFX, max(framework.audio_group_volume(host, .SFX) - 0.1, 0))
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Vol_Up)) {
		framework.set_audio_group_volume(host, .SFX, min(framework.audio_group_volume(host, .SFX) + 0.1, 1.5))
	}
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)
	diag := framework.host_diagnostics(host)
	au := diag.audio

	if !framework.begin_world_pass(target, state.camera, {18, 22, 32, 255}) {
		return false
	}

	// Visualize the 32-voice pool occupancy as a live bar of slots.
	for i in 0 ..< au.voice_capacity {
		x := f32(64 + i * 16)
		active := i < au.active_voices
		col := framework.Color{229, 192, 123, 255} if (active && state.paused) else (framework.Color{152, 195, 121, 255} if active else framework.Color{38, 44, 60, 255})
		_ = framework.draw_solid_rect(target, {x, 165, 12, 48}, col)
		_ = framework.draw_rect_outline(target, {x, 165, 12, 48}, {72, 82, 102, 255})
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	vol_pct := int(math.round(framework.audio_group_volume(host, .SFX) * 100))
	_ = framework.draw_text(target, font, {16, 12}, "11 AUDIO & VOICE POOL", {scale = 1.5, color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, 30}, "1-4: Play WAVs | B: 8x Pitch Burst | P: Pause/Resume | S: Stop | [/]: SFX Volume | Esc: Quit", {color = {180, 192, 210, 255}})
	_ = framework.draw_text(target, font, {VIEW_W * 0.5, 125}, state.last_msg, {scale = 1.25, color = {229, 192, 123, 255}, align = .Center})
	_ = framework.draw_text(
		target,
		font,
		{VIEW_W * 0.5, 235},
		fmt.tprintf("Device: %s | Active Voices: %d/%d | SFX Group Volume: %d%%", framework.audio_device_name(host), au.active_voices, au.voice_capacity, vol_pct),
		{color = {152, 195, 121, 255}, align = .Center},
	)
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	framework.stop_all_sounds(host)
	_ = framework.destroy_sound(host, state.sfx_1)
	_ = framework.destroy_sound(host, state.sfx_2)
	_ = framework.destroy_sound(host, state.sfx_3)
	_ = framework.destroy_sound(host, state.sfx_4)
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Play_1), .Key_1},
		{framework.Action_Id(Action.Play_2), .Key_2},
		{framework.Action_Id(Action.Play_3), .Key_3},
		{framework.Action_Id(Action.Play_4), .Key_4},
		{framework.Action_Id(Action.Burst), .Key_B},
		{framework.Action_Id(Action.Toggle_Pause), .Key_P},
		{framework.Action_Id(Action.Stop_All), .Key_S},
		{framework.Action_Id(Action.Vol_Down), .Key_Left_Bracket},
		{framework.Action_Id(Action.Vol_Up), .Key_Right_Bracket},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 11 - Audio",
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
