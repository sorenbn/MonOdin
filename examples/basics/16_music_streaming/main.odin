package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"

// Example 16: OGG & WAV Streaming Music
// Demonstrates play_music (chunked disk streaming for both .ogg Vorbis and .wav files),
// seamless dual-deck crossfading, pause/resume, seek, smooth ducking, and fade-out stop.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Track_1,
	Track_2,
	Toggle_Pause,
	Toggle_Duck,
	Seek_Back,
	Seek_Forward,
	Stop_Fade,
	Vol_Down,
	Vol_Up,
	Quit,
}

State :: struct {
	camera:        framework.Camera,
	current_track: int,
	ducked:        bool,
	last_msg:      string,
}

track_path :: proc(host: ^framework.Host, track: int) -> string {
	if track == 2 {
		return resolve_local(host, "assets/action_theme.wav")
	}
	return resolve_local(host, "assets/calm_theme.wav")
}

resolve_local :: proc(host: ^framework.Host, rel: string) -> string {
	if p, err := filepath.join({"examples", "basics", "16_music_streaming", rel}, context.temp_allocator); err == nil && os.is_file(p) {
		return p
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if p, err := filepath.join({base, "..", "..", "examples", "basics", "16_music_streaming", rel}, context.temp_allocator); err == nil && os.is_file(p) {
			return p
		}
	}
	return rel
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.current_track = 1
	state.last_msg = "Streaming calm_theme.wav (drop any .ogg file to stream Vorbis too!)"
	_ = framework.play_music(host, track_path(host, 1), loop = true, volume = 0.85, fade_seconds = 0.5)
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Track_1)) {
		state.current_track = 1
		_ = framework.play_music(host, track_path(host, 1), loop = true, volume = 0.85, fade_seconds = 1.2)
		state.last_msg = "Fading in (1.2s) -> calm_theme.wav"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Track_2)) {
		state.current_track = 2
		_ = framework.play_music(host, track_path(host, 2), loop = true, volume = 0.85, fade_seconds = 1.2)
		state.last_msg = "Fading in (1.2s) -> action_theme.wav"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Pause)) {
		info := framework.music_info(host)
		if info.state == .Stopped {
			_ = framework.play_music(host, track_path(host, state.current_track), loop = true, volume = 0.85, fade_seconds = 1.0)
			state.last_msg = "Fading music back in (1.0s)..."
		} else if info.fading_out {
			framework.resume_music(host)
			state.last_msg = "Reversed fade-out -> fading back in!"
		} else if info.state == .Paused {
			framework.resume_music(host)
			state.last_msg = "Resumed music stream"
		} else if info.state == .Playing {
			framework.pause_music(host)
			state.last_msg = "Paused music stream"
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Duck)) {
		state.ducked = !state.ducked
		framework.set_music_ducking(host, 0.28 if state.ducked else 1.0, ramp_seconds = 0.35)
		state.last_msg = "Ducked music to 28% (0.35s ramp)" if state.ducked else "Restored music ducking to 100%"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Seek_Back)) {
		info := framework.music_info(host)
		_ = framework.seek_music(host, max(info.position_seconds - 1.0, 0))
		state.last_msg = "Seeked -1.0s"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Seek_Forward)) {
		info := framework.music_info(host)
		_ = framework.seek_music(host, info.position_seconds + 1.0)
		state.last_msg = "Seeked +1.0s"
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Stop_Fade)) {
		info := framework.music_info(host)
		if info.state == .Stopped {
			_ = framework.play_music(host, track_path(host, state.current_track), loop = true, volume = 0.85, fade_seconds = 1.0)
			state.last_msg = "Fading music back in (1.0s)..."
		} else if info.fading_out {
			framework.resume_music(host)
			state.last_msg = "Reversed fade-out -> fading back in!"
		} else {
			framework.stop_music(host, fade_out_seconds = 1.0)
			state.last_msg = "Fading out music (1.0s)... press S, Space, or 1/2 to fade back in"
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Vol_Down)) {
		framework.set_audio_group_volume(host, .Music, max(framework.audio_group_volume(host, .Music) - 0.1, 0))
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Vol_Up)) {
		framework.set_audio_group_volume(host, .Music, min(framework.audio_group_volume(host, .Music) + 0.1, 1.5))
	}
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)
	info := framework.music_info(host)

	if !framework.begin_world_pass(target, state.camera, framework.OBSIDIAN) {
		return false
	}

	// Draw live streaming playback progress bar.
	bar := framework.Rect{64, 178, VIEW_W - 128, 26}
	frac := clamp(info.position_seconds / max(info.duration_seconds, f32(0.001)), f32(0), f32(1))
	_ = framework.draw_solid_rect(target, bar, framework.CHARCOAL)
	_ = framework.draw_solid_rect(target, {bar.x, bar.y, bar.w * frac, bar.h}, framework.CORNFLOWER_BLUE if info.state == .Playing else framework.GOLD)
	_ = framework.draw_rect_outline(target, bar, framework.SLATE_GRAY)

	// Fade envelope meter + Ducking meter bars.
	fbar := framework.Rect{64, 224, 220, 14}
	_ = framework.draw_solid_rect(target, fbar, framework.CHARCOAL)
	_ = framework.draw_solid_rect(target, {fbar.x, fbar.y, fbar.w * clamp(info.fade_gain, f32(0), f32(1)), fbar.h}, framework.CORNFLOWER_BLUE)
	_ = framework.draw_rect_outline(target, fbar, framework.SLATE_GRAY)

	dbar := framework.Rect{64, 248, 220, 14}
	_ = framework.draw_solid_rect(target, dbar, framework.CHARCOAL)
	_ = framework.draw_solid_rect(target, {dbar.x, dbar.y, dbar.w * clamp(info.duck_multiplier, f32(0), f32(1)), dbar.h}, framework.EMERALD)
	_ = framework.draw_rect_outline(target, dbar, framework.SLATE_GRAY)

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	codec_str := "OGG Vorbis" if info.codec == .Ogg_Vorbis else ("WAV Stream" if info.codec == .Wav_Stream else "None")
	state_str := "Fading Out" if info.fading_out else ("Playing" if info.state == .Playing else ("Paused" if info.state == .Paused else "Stopped"))
	track_name := filepath.base(info.path) if len(info.path) > 0 else "None"
	vol_pct := int(math.round(framework.audio_group_volume(host, .Music) * 100))

	_ = framework.draw_text(target, font, {16, 12}, "16 STREAMING MUSIC (.OGG + .WAV)", {scale = 1.5, color = framework.CORNFLOWER_BLUE})
	_ = framework.draw_text(target, font, {16, 30}, "1/2: Crossfade | Space: Pause/Play | S: Fade Out/In | D: Duck | Left/Right: Seek | [/]: Vol", {color = framework.LIGHT_STEEL_BLUE})
	_ = framework.draw_text(target, font, {VIEW_W * 0.5, 118}, state.last_msg, {scale = 1.15, color = framework.GOLD, align = .Center})
	_ = framework.draw_text(
		target,
		font,
		{64, 156},
		fmt.tprintf("Track: %s [%s | %s | %d Hz %dch]", track_name, codec_str, state_str, info.sample_rate, info.channels),
		{color = framework.ALICE_BLUE},
	)
	_ = framework.draw_text(
		target,
		font,
		{VIEW_W - 64, 156},
		fmt.tprintf("%.2f / %.2f s", info.position_seconds, info.duration_seconds),
		{color = framework.EMERALD, align = .Right},
	)
	_ = framework.draw_text(
		target,
		font,
		{296, 226},
		fmt.tprintf("Fade: %.0f%% | Crossfade: %v", info.fade_gain * 100, info.crossfading),
		{color = framework.CORNFLOWER_BLUE},
	)
	_ = framework.draw_text(
		target,
		font,
		{296, 250},
		fmt.tprintf("Duck: %.0f%% | Music Vol: %d%%", info.duck_multiplier * 100, vol_pct),
		{color = framework.LIGHT_STEEL_BLUE},
	)
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = state
	framework.stop_music(host)
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Track_1), .Key_1},
		{framework.Action_Id(Action.Track_2), .Key_2},
		{framework.Action_Id(Action.Toggle_Pause), .Key_Space},
		{framework.Action_Id(Action.Toggle_Duck), .Key_D},
		{framework.Action_Id(Action.Seek_Back), .Key_Left},
		{framework.Action_Id(Action.Seek_Forward), .Key_Right},
		{framework.Action_Id(Action.Stop_Fade), .Key_S},
		{framework.Action_Id(Action.Vol_Down), .Key_Left_Bracket},
		{framework.Action_Id(Action.Vol_Up), .Key_Right_Bracket},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 16 - Streaming Music",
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
