// Milestone 7 acceptance check and interactive audio/text/diagnostics showcase (outside framework/).
//
// Verifies:
// - WAV loading, overlapping playback, generational voice handles, volume groups, pause/resume,
//   stop, world-scoped voice/sound cleanup on release_world_assets, and bounded voice-pool
//   recycling (> MAX_AUDIO_VOICES simultaneous triggers without unbounded allocation).
// - Graceful silent no-op audio fallback when no playback device is available (tested explicitly
//   via Run_Config.disable_audio_device = true).
// - Bitmap font loading (.font + PNG), text measurement (single-line, multi-line, scaled), and
//   crisp world-pass + native-resolution UI text rendering in both .Direct and .Canvas modes.
// - Bitmap-font diagnostics overlay with audio voice counts, entity/collision counts, and
//   on-screen reload-error visibility (draw_reload_error_banner) without a debugger.
//
// Usage:
//   .\scripts\run.ps1 -Target AudioText        -> Interactive audio + bitmap text + diagnostics sandbox
//   .\build\debug\audio_text.exe --verify      -> Automated M7 acceptance checks (hidden window)
package main

import "../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"
import "core:strings"

LOGICAL_WIDTH :: 640
LOGICAL_HEIGHT :: 360

Action :: enum {
	Play_Brick,
	Play_Paddle,
	Play_Wall,
	Play_Win,
	Play_Burst,
	Toggle_Pause,
	Stop_All,
	Vol_Down,
	Vol_Up,
	Toggle_Mode,
	Toggle_Scale,
	Toggle_Diagnostics,
	Quit,
}

Demo_Config :: struct {
	volume: f32,
}

Audio_Text_State :: struct {
	verify_mode:      bool,
	verify_silent:    bool,
	verify_step:      int,
	verify_failed:    bool,
	temp_cfg_dir:     string,
	temp_cfg_path:    string,
	temp_cfg:         framework.Config_Handle(Demo_Config),
	temp_wav_path:    string,
	watched_sfx:      framework.Sound_Handle,
	watched_orig_sz:  int,
	audio_reload_ok:  bool,
	camera:           framework.Camera,
	ui_font:          framework.Font_Handle,
	sfx_brick:        framework.Sound_Handle,
	sfx_paddle:       framework.Sound_Handle,
	sfx_wall:         framework.Sound_Handle,
	sfx_win:          framework.Sound_Handle,
	world_sfx:        framework.Sound_Handle,
	world_font:       framework.Font_Handle,
	paused_audio:     bool,
	show_diagnostics: bool,
	elapsed_time:     f32,
	burst_count:      int,
}

resolve_repo_file :: proc(host: ^framework.Host, rel_path: string) -> string {
	if os.is_file(rel_path) {
		return rel_path
	}

	base := framework.host_base_path(host)
	if len(base) > 0 {
		if packaged, err := filepath.join({base, rel_path}, context.temp_allocator); err == nil && os.is_file(packaged) {
			return packaged
		}
		if dev_path, err := filepath.join({base, "..", "..", rel_path}, context.temp_allocator); err == nil && os.is_file(dev_path) {
			return dev_path
		}
	}

	return rel_path
}

// Count how many pixels inside rect differ noticeably from bg_color.
count_non_bg_pixels :: proc(pixels: []framework.Color, width, height: i32, bg: framework.Color, x0, y0, x1, y1: int) -> int {
	cx0 := clamp(x0, 0, int(width))
	cy0 := clamp(y0, 0, int(height))
	cx1 := clamp(x1, 0, int(width))
	cy1 := clamp(y1, 0, int(height))
	count := 0

	for y in cy0 ..< cy1 {
		for x in cx0 ..< cx1 {
			px := pixels[y * int(width) + x]
			dr := abs(int(px[0]) - int(bg[0]))
			dg := abs(int(px[1]) - int(bg[1]))
			db := abs(int(px[2]) - int(bg[2]))
			if dr + dg + db > 25 {
				count += 1
			}
		}
	}
	return count
}

demo_init :: proc(state: ^Audio_Text_State, host: ^framework.Host) -> bool {
	state.camera = framework.Camera{}
	state.show_diagnostics = true

	font, font_ok := framework.load_bitmap_font(host, resolve_repo_file(host, "examples/games/brick_breaker/assets/fonts/ui_font.font"), {scope = .Application, filter = .Nearest})
	if !font_ok {
		return false
	}
	state.ui_font = font

	ok: bool
	if state.sfx_brick, ok = framework.load_sound(host, resolve_repo_file(host, "examples/games/brick_breaker/assets/audio/brick_hit.wav")); !ok {
		return false
	}
	if state.sfx_paddle, ok = framework.load_sound(host, resolve_repo_file(host, "examples/games/brick_breaker/assets/audio/paddle_hit.wav")); !ok {
		return false
	}
	if state.sfx_wall, ok = framework.load_sound(host, resolve_repo_file(host, "examples/games/brick_breaker/assets/audio/wall_hit.wav")); !ok {
		return false
	}
	if state.sfx_win, ok = framework.load_sound(host, resolve_repo_file(host, "examples/games/brick_breaker/assets/audio/win.wav")); !ok {
		return false
	}

	if state.verify_mode {
		if !run_verify_audio_and_font_checks(state, host) {
			state.verify_failed = true
			framework.request_quit(host)
			return true
		}

		// Register a temporary config file so draw pass can verify visible reload error banners.
		alloc := framework.host_allocators(host).persistent_allocator
		pid := os.get_pid()
		tmp_root, _ := os.temp_dir(context.temp_allocator)
		dir, _ := filepath.join({tmp_root, fmt.tprintf("monodin_m7_verify_%d", pid)}, context.temp_allocator)
		_ = os.make_directory_all(dir)
		cfg_path, _ := filepath.join({dir, "demo.cfg"}, context.temp_allocator)
		_ = os.write_entire_file(cfg_path, transmute([]u8)string("Demo_Config:\nvolume: 0.8\n"))

		state.temp_cfg_dir = strings.clone(dir, alloc)
		state.temp_cfg_path = strings.clone(cfg_path, alloc)

		constraints := [?]framework.Config_Constraint{
			{field = "volume", has_min = true, min_val = 0, has_max = true, max_val = 1},
		}
		cfg_h, cfg_ok := framework.register_config(
			host,
			framework.Config_Desc(Demo_Config){
				path        = state.temp_cfg_path,
				defaults    = {volume = 0.8},
				policy      = .Immediate,
				constraints = constraints[:],
				watch       = true,
			},
		)
		if !cfg_ok {
			fmt.eprintln("FAIL: could not register temporary M7 verification config.")
			state.verify_failed = true
			framework.request_quit(host)
			return true
		}
		state.temp_cfg = cfg_h

		// Trigger an invalid config edit right away to verify reload-error banner visibility.
		_ = os.write_entire_file(state.temp_cfg_path, transmute([]u8)string("Demo_Config:\nvolume: 999.0\n"))
		framework.reload_configs_now(host)

		// Set up watched WAV file in temp dir to verify live WAV audio hot reload.
		wav_path, _ := filepath.join({dir, "live_sfx.wav"}, context.temp_allocator)
		brick_bytes, b_err := os.read_entire_file(resolve_repo_file(host, "examples/games/brick_breaker/assets/audio/brick_hit.wav"), context.temp_allocator)
		win_bytes, w_err := os.read_entire_file(resolve_repo_file(host, "examples/games/brick_breaker/assets/audio/win.wav"), context.temp_allocator)
		if b_err != nil || w_err != nil || os.write_entire_file(wav_path, brick_bytes) != nil {
			fmt.eprintln("FAIL: could not stage temp WAV for audio hot reload verification.")
			state.verify_failed = true
			framework.request_quit(host)
			return true
		}
		state.temp_wav_path = strings.clone(wav_path, alloc)
		wsnd, wsnd_ok := framework.load_sound(host, state.temp_wav_path, {scope = .Application, watch = true})
		if !wsnd_ok {
			fmt.eprintln("FAIL: could not load watched temp WAV.")
			state.verify_failed = true
			framework.request_quit(host)
			return true
		}
		state.watched_sfx = wsnd
		if info, ok_i := framework.sound_info(host, wsnd); ok_i {
			state.watched_orig_sz = info.byte_size
		}
		// Overwrite with win.wav and trigger immediate reload; verified on verify_step == 1.
		_ = os.write_entire_file(state.temp_wav_path, win_bytes)
		framework.reload_audio_now(host)
	}

	return true
}

run_verify_audio_and_font_checks :: proc(state: ^Audio_Text_State, host: ^framework.Host) -> bool {
	if state.verify_silent && framework.audio_device_available(host) {
		fmt.eprintln("FAIL: expected silent fallback mode when disable_audio_device = true.")
		return false
	}

	// 1. Validate loaded sound metadata.
	sinfo, sok := framework.sound_info(host, state.sfx_brick)
	if !sok || sinfo.sample_rate != 44100 || sinfo.channels != 1 || sinfo.duration_seconds <= 0 {
		fmt.eprintf("FAIL: unexpected brick_hit.wav info: %v (ok=%v)\n", sinfo, sok)
		return false
	}

	// 2. Overlapping playback: trigger 6 simultaneous brick/win sounds.
	v_handles: [6]framework.Voice_Handle
	for i in 0 ..< 6 {
		v_handles[i] = framework.play_sound(host, state.sfx_win, .SFX, 0.25, 1.0 + f32(i) * 0.05)
		if !framework.voice_active(host, v_handles[i]) {
			fmt.eprintf("FAIL: overlapping voice %d did not become active.\n", i)
			return false
		}
	}
	diag := framework.host_diagnostics(host)
	if diag.audio.active_voices < 6 {
		fmt.eprintf("FAIL: expected >= 6 overlapping active voices, got %d.\n", diag.audio.active_voices)
		return false
	}

	// 3. Volume groups + pause/resume + stop safety.
	framework.set_master_volume(host, 0.8)
	framework.set_audio_group_volume(host, .SFX, 0.5)
	if abs(framework.master_volume(host) - 0.8) > 1e-4 || abs(framework.audio_group_volume(host, .SFX) - 0.5) > 1e-4 {
		fmt.eprintln("FAIL: audio master/group volume getter mismatch.")
		return false
	}

	framework.pause_audio_group(host, .SFX)
	if !framework.voice_paused(host, v_handles[0]) {
		fmt.eprintln("FAIL: pause_audio_group(.SFX) did not pause active SFX voice.")
		return false
	}
	diag = framework.host_diagnostics(host)
	if diag.audio.paused_voices < 6 {
		fmt.eprintf("FAIL: expected >= 6 paused voices, got %d.\n", diag.audio.paused_voices)
		return false
	}

	framework.resume_audio_group(host, .SFX)
	if framework.voice_paused(host, v_handles[0]) {
		fmt.eprintln("FAIL: resume_audio_group(.SFX) did not resume paused voice.")
		return false
	}

	// 4. Bounded voice pool stress test: trigger 40 sounds (> MAX_AUDIO_VOICES = 32).
	first_burst := framework.play_sound(host, state.sfx_win, .SFX, 0.15)
	for _ in 0 ..< 40 {
		_ = framework.play_sound(host, state.sfx_win, .SFX, 0.15)
	}
	diag = framework.host_diagnostics(host)
	if diag.audio.active_voices > framework.MAX_AUDIO_VOICES {
		fmt.eprintf("FAIL: voice pool exceeded MAX_AUDIO_VOICES (%d > %d).\n", diag.audio.active_voices, framework.MAX_AUDIO_VOICES)
		return false
	}
	if framework.voice_active(host, first_burst) {
		fmt.eprintln("FAIL: oldest stolen voice handle was not invalidated when pool wrapped.")
		return false
	}

	framework.stop_all_sounds(host)
	diag = framework.host_diagnostics(host)
	if diag.audio.active_voices != 0 {
		fmt.eprintf("FAIL: stop_all_sounds left %d active voices.\n", diag.audio.active_voices)
		return false
	}

	// 5. World-scoped audio & font cleanup via release_world_assets(host).
	wsfx, wsfx_ok := framework.load_sound(host, resolve_repo_file(host, "examples/games/brick_breaker/assets/audio/win.wav"), {scope = .World})
	wfont, wf_ok := framework.load_bitmap_font(host, resolve_repo_file(host, "examples/games/brick_breaker/assets/fonts/ui_font.font"), {scope = .World})
	if !wsfx_ok || !wf_ok {
		fmt.eprintln("FAIL: could not load .World-scoped sound/font.")
		return false
	}
	wvoice := framework.play_sound(host, wsfx, .SFX, 0.2, 1.0, true)
	app_voice := framework.play_sound(host, state.sfx_win, .UI, 0.2)

	framework.release_world_assets(host)
	if framework.sound_valid(host, wsfx) || framework.voice_active(host, wvoice) || framework.font_valid(host, wfont) {
		fmt.eprintln("FAIL: release_world_assets did not stop/free .World sound, voice, and font.")
		return false
	}
	if !framework.sound_valid(host, state.sfx_win) || !framework.font_valid(host, state.ui_font) {
		fmt.eprintln("FAIL: release_world_assets erroneously released .Application assets.")
		return false
	}
	_ = framework.stop_voice(host, app_voice)

	// 6. Bitmap font metrics & multi-line measurement checks.
	finfo, fi_ok := framework.font_info(host, state.ui_font)
	if !fi_ok || finfo.glyph_count < 90 || finfo.line_height <= 0 {
		fmt.eprintf("FAIL: unexpected ui_font info: %v (ok=%v)\n", finfo, fi_ok)
		return false
	}

	m1 := framework.measure_text(host, state.ui_font, "SCORE 01234", 1.0)
	m2 := framework.measure_text(host, state.ui_font, "SCORE 01234", 2.0)
	mm := framework.measure_text(host, state.ui_font, "LINE 1\nLINE 2\nLINE 3", 1.0, 2.0)
	if m1[0] <= 0 || m1[1] <= 0 || abs(m2[0] - m1[0] * 2) > 1e-3 || mm[1] <= m1[1] * 2 {
		fmt.eprintf("FAIL: measure_text returned unexpected sizes: m1=%v m2=%v mm=%v\n", m1, m2, mm)
		return false
	}

	// 7. TrueType (.ttf) font baking, Latin-1 range, kerning, and cleanup verification.
	sys_ttf := `C:\Windows\Fonts\segoeui.ttf`
	if !os.is_file(sys_ttf) {
		sys_ttf = `C:\Windows\Fonts\arial.ttf`
	}
	if os.is_file(sys_ttf) {
		latin1 := [?]framework.Unicode_Range{framework.FONT_RANGE_LATIN_1}
		ttf, ttf_ok := framework.load_truetype_font(host, sys_ttf, {
			pixel_height = 28,
			oversample   = 2,
			extra_ranges = latin1[:],
		})
		if !ttf_ok {
			fmt.eprintf("FAIL: load_truetype_font failed for '%s'.\n", sys_ttf)
			return false
		}
		t_info, ti_ok := framework.font_info(host, ttf)
		t_sz := framework.measure_text(host, ttf, "AVATAR Café", 1.0)
		if !ti_ok || t_info.glyph_count < 180 || t_sz[0] <= 0 || t_sz[1] <= 0 {
			fmt.eprintf("FAIL: unexpected TrueType metrics: info=%v sz=%v\n", t_info, t_sz)
			_ = framework.destroy_font(host, ttf)
			return false
		}
		if !framework.destroy_font(host, ttf) || framework.font_valid(host, ttf) {
			fmt.eprintln("FAIL: destroy_font did not release TrueType font cleanly.")
			return false
		}
	}

	// 8. Streaming music (.wav + .ogg detection, seek, pause/resume, ducking, crossfade, stop).
	track_a := resolve_repo_file(host, "examples/basics/16_music_streaming/assets/calm_theme.wav")
	track_b := resolve_repo_file(host, "examples/basics/16_music_streaming/assets/action_theme.wav")
	if os.is_file(track_a) && os.is_file(track_b) {
		if !framework.play_music(host, track_a, loop = true, volume = 0.25) {
			fmt.eprintln("FAIL: play_music(calm_theme.wav) failed.")
			return false
		}
		mi := framework.music_info(host)
		if mi.state != .Playing || mi.codec != .Wav_Stream || mi.duration_seconds < 3.5 {
			fmt.eprintf("FAIL: unexpected music_info after play_music: %v\n", mi)
			framework.stop_music(host)
			return false
		}
		if !framework.seek_music(host, 1.5) {
			fmt.eprintln("FAIL: seek_music failed.")
			framework.stop_music(host)
			return false
		}
		framework.pause_music(host)
		if framework.music_info(host).state != .Paused || framework.music_is_playing(host) {
			fmt.eprintln("FAIL: pause_music did not transition state to .Paused.")
			framework.stop_music(host)
			return false
		}
		framework.resume_music(host)
		framework.set_music_ducking(host, 0.3, ramp_seconds = 0.0)
		if abs(framework.music_info(host).duck_multiplier - 0.3) > 1e-3 {
			fmt.eprintln("FAIL: set_music_ducking(0.3, 0) did not apply immediately.")
			framework.stop_music(host)
			return false
		}
		framework.set_music_ducking(host, 1.0, ramp_seconds = 0.0)
		if !framework.play_music(host, track_b, loop = true, volume = 0.25, fade_seconds = 0.25) {
			fmt.eprintln("FAIL: crossfade play_music(action_theme.wav) failed.")
			framework.stop_music(host)
			return false
		}
		if !framework.music_info(host).crossfading {
			fmt.eprintln("FAIL: expected crossfading == true during dual-deck transition.")
			framework.stop_music(host)
			return false
		}
		// Verify fade-out to stop followed by fade back in ramps fade_gain cleanly from 0 -> 1.
		framework.stop_music(host, fade_out_seconds = 0.2)
		now_t := framework.platform_time()
		for _ in 0 ..< 10 {
			now_t += 50_000_000 // +50 ms virtual steps
			framework.music_store_update(&host.audio, now_t)
		}
		if framework.music_info(host).state != .Stopped {
			fmt.eprintln("FAIL: fade-out did not reach .Stopped cleanly.")
			framework.stop_music(host)
			return false
		}
		if !framework.play_music(host, track_a, loop = true, volume = 0.25, fade_seconds = 0.2) {
			fmt.eprintln("FAIL: play_music fade-in after fade-out failed.")
			return false
		}
		now_t = host.audio.music.last_time_ns
		for _ in 0 ..< 10 {
			now_t += 50_000_000
			framework.music_store_update(&host.audio, now_t)
		}
		if framework.music_info(host).state != .Playing || framework.music_info(host).fade_gain < 0.99 {
			fmt.eprintf("FAIL: music did not fade back in to 1.0 (state=%v, fade=%.2f).\n", framework.music_info(host).state, framework.music_info(host).fade_gain)
			framework.stop_music(host)
			return false
		}
		// Verify mid-fade-out reversal via resume_music ramps fade_gain back up to 1.0.
		framework.stop_music(host, fade_out_seconds = 0.4)
		now_t = host.audio.music.last_time_ns
		for _ in 0 ..< 3 {
			now_t += 50_000_000
			framework.music_store_update(&host.audio, now_t)
		}
		if !framework.music_info(host).fading_out {
			fmt.eprintln("FAIL: expected fading_out == true mid-fade-out.")
			framework.stop_music(host)
			return false
		}
		framework.resume_music(host)
		now_t = host.audio.music.last_time_ns
		for _ in 0 ..< 20 {
			now_t += 50_000_000
			framework.music_store_update(&host.audio, now_t)
		}
		rev_info := framework.music_info(host)
		if rev_info.state != .Playing || rev_info.fading_out || rev_info.fade_gain < 0.99 {
			fmt.eprintf("FAIL: resume_music did not reverse mid-fade-out (info=%v).\n", rev_info)
			framework.stop_music(host)
			return false
		}
		host.audio.music.last_time_ns = framework.platform_time()
		framework.stop_music(host)
		if framework.music_info(host).state != .Stopped {
			fmt.eprintln("FAIL: stop_music did not stop music cleanly.")
			return false
		}
	}

	return true
}

demo_update :: proc(state: ^Audio_Text_State, host: ^framework.Host, tick: framework.Tick) -> bool {
	state.elapsed_time += tick.dt

	if state.verify_mode {
		if state.verify_step == 1 {
			if !state.audio_reload_ok {
				info, info_ok := framework.sound_info(host, state.watched_sfx)
				if !info_ok || info.revision < 2 || info.byte_size == state.watched_orig_sz {
					fmt.eprintf("FAIL: watched WAV did not hot-reload (ok=%v rev=%d sz=%d vs %d).\n", info_ok, info.revision, info.byte_size, state.watched_orig_sz)
					state.verify_failed = true
					framework.request_quit(host)
					return true
				}
				// Corrupt WAV next and verify previous revision stays intact with error diagnostic.
				_ = os.write_entire_file(state.temp_wav_path, transmute([]u8)string("NOT_A_WAV_FILE"))
				framework.reload_audio_now(host)
				state.audio_reload_ok = true
			}
			if !framework.set_render_mode(host, .Canvas) {
				state.verify_failed = true
				framework.request_quit(host)
			}
		} else if state.verify_step >= 2 {
			// Confirm corrupt WAV failed safely without losing revision 2.
			if framework.sound_revision(host, state.watched_sfx) != 2 || len(framework.sound_last_error(host, state.watched_sfx)) == 0 {
				fmt.eprintf("FAIL: corrupt WAV did not preserve rev 2 with error (rev=%d, err='%s').\n", framework.sound_revision(host, state.watched_sfx), framework.sound_last_error(host, state.watched_sfx))
				state.verify_failed = true
			}
			framework.request_quit(host)
		}
		return true
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Diagnostics)) {
		state.show_diagnostics = !state.show_diagnostics
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Mode)) {
		next := framework.Render_Mode.Canvas if framework.host_render_mode(host) == .Direct else .Direct
		if !framework.set_render_mode(host, next) {
			return false
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Scale)) {
		framework.set_integer_scale(host, !framework.host_integer_scale(host))
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Play_Brick)) {
		_ = framework.play_sound(host, state.sfx_brick, .SFX, 0.85)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Play_Paddle)) {
		_ = framework.play_sound(host, state.sfx_paddle, .SFX, 0.85)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Play_Wall)) {
		_ = framework.play_sound(host, state.sfx_wall, .SFX, 0.85)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Play_Win)) {
		_ = framework.play_sound(host, state.sfx_win, .UI, 0.8)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Play_Burst)) {
		state.burst_count += 1
		for i in 0 ..< 6 {
			_ = framework.play_sound(host, state.sfx_brick, .SFX, 0.5, 0.85 + f32(i) * 0.12)
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Pause)) {
		state.paused_audio = !state.paused_audio
		if state.paused_audio {
			framework.pause_all_sounds(host)
		} else {
			framework.resume_all_sounds(host)
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Stop_All)) {
		state.paused_audio = false
		framework.stop_all_sounds(host)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Vol_Down)) {
		framework.set_audio_group_volume(host, .SFX, max(framework.audio_group_volume(host, .SFX) - 0.1, 0.0))
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Vol_Up)) {
		framework.set_audio_group_volume(host, .SFX, min(framework.audio_group_volume(host, .SFX) + 0.1, 1.5))
	}

	return true
}

demo_draw :: proc(state: ^Audio_Text_State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	bg := framework.Color{16, 23, 38, 255}
	shadow := framework.Color{6, 9, 16, 220}

	// World pass with world-space bitmap text.
	if !framework.begin_world_pass(target, state.camera, bg) {
		return false
	}

	bob_y := 220 + math.sin(state.elapsed_time * 2.5) * 8
	world_box := framework.Rect{190, bob_y - 18, 260, 44}
	if !framework.draw_solid_rect(target, world_box, {30, 41, 59, 255}) ||
	   !framework.draw_rect_outline(target, world_box, {56, 189, 248, 255}) ||
	   !framework.draw_text(
			   target,
			   state.ui_font,
			   {320, bob_y - 6},
			   "WORLD-SPACE BITMAP LABEL\nBATCHED WITH FONT TEXTURE",
			   {scale = 1.25, color = {125, 211, 252, 255}, align = .Center, line_spacing = 2, shadow_color = shadow},
		   ) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	// Native-resolution screen/UI pass.
	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	mode_str := "Canvas" if framework.host_render_mode(host) == .Canvas else "Direct"
	audio_str := framework.audio_device_name(host)
	vol_pct := int(math.round(framework.audio_group_volume(host, .SFX) * 100))

	if !framework.draw_text(target, state.ui_font, {24, 14}, "M7 AUDIO, BITMAP TEXT & DIAGNOSTICS", {scale = 1.5, color = {97, 218, 199, 255}, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {616, 16}, fmt.tprintf("MODE: %s", mode_str), {scale = 1.25, color = {251, 191, 36, 255}, align = .Right, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {24, 34}, "1-4: Play WAV | B: 6x Overlap Burst | P: Pause | S: Stop | [/]: SFX Vol | M: Mode | F3: Stats", {scale = 1.0, color = {203, 213, 225, 255}}) ||
	   !framework.draw_text(target, state.ui_font, {24, 48}, fmt.tprintf("Audio Device: %s | SFX Volume: %d%% | Bursts: %d", audio_str, vol_pct, state.burst_count), {scale = 1.0, color = {148, 163, 184, 255}}) {
		return false
	}

	if !framework.end_screen_pass(target) {
		return false
	}

	if !framework.draw_reload_error_banner(target, host) {
		return false
	}

	if state.show_diagnostics {
		if !framework.draw_diagnostics_overlay(target, host, {12, 130}) {
			return false
		}
	}

	// In verify mode, capture pixels in both .Direct (step 0) and .Canvas (step 1, after
	// demo_update switches render mode and triggers the corrupt-WAV reload check).
	can_capture := (state.verify_step == 0) ||
		(state.verify_step == 1 && state.audio_reload_ok && framework.host_render_mode(host) == .Canvas)
	if state.verify_mode && can_capture {
		pixels, w, h, cap_ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !cap_ok {
			fmt.eprintln("FAIL: backbuffer pixel capture failed.")
			state.verify_failed = true
			framework.request_quit(host)
			return true
		}

		// Verify top HUD region has rendered glyph pixels.
		top_pixels := count_non_bg_pixels(pixels, w, h, bg, 20, 10, int(w) - 20, int(h) / 5)
		// Verify bottom reload-error banner rendered.
		bot_pixels := count_non_bg_pixels(pixels, w, h, bg, 8, int(h) - 80, int(w) - 8, int(h))
		diag := framework.host_diagnostics(host)

		if top_pixels < 100 || bot_pixels < 100 || diag.resources.config_reload_errors < 1 {
			fmt.eprintf(
				"FAIL: M7 render verify step %d (%s): top_px=%d bot_px=%d cfg_errs=%d\n",
				state.verify_step,
				mode_str,
				top_pixels,
				bot_pixels,
				diag.resources.config_reload_errors,
			)
			state.verify_failed = true
			framework.request_quit(host)
			return true
		}

		state.verify_step += 1
	}

	return true
}

demo_shutdown :: proc(state: ^Audio_Text_State, host: ^framework.Host) {
	framework.stop_all_sounds(host)
	_ = framework.destroy_sound(host, state.sfx_brick)
	_ = framework.destroy_sound(host, state.sfx_paddle)
	_ = framework.destroy_sound(host, state.sfx_wall)
	_ = framework.destroy_sound(host, state.sfx_win)
	_ = framework.destroy_sound(host, state.watched_sfx)
	_ = framework.destroy_font(host, state.ui_font)

	if len(state.temp_wav_path) > 0 {
		_ = os.remove(state.temp_wav_path)
		delete(state.temp_wav_path, framework.host_allocators(host).persistent_allocator)
		state.temp_wav_path = ""
	}
	if len(state.temp_cfg_path) > 0 {
		_ = os.remove(state.temp_cfg_path)
		delete(state.temp_cfg_path, framework.host_allocators(host).persistent_allocator)
		state.temp_cfg_path = ""
	}
	if len(state.temp_cfg_dir) > 0 {
		_ = os.remove(state.temp_cfg_dir)
		delete(state.temp_cfg_dir, framework.host_allocators(host).persistent_allocator)
		state.temp_cfg_dir = ""
	}

	framework.release_world_assets(host)
	framework.reset_world_memory(framework.host_allocators(host))
}

run_verify_pass :: proc(disable_audio: bool) -> bool {
	label := "silent fallback" if disable_audio else "live audio"
	cfg := framework.Run_Config{
		title                = "MonOdin M7 Verify",
		width                = LOGICAL_WIDTH * 2,
		height               = LOGICAL_HEIGHT * 2,
		tick_hz              = 60,
		logical_width        = LOGICAL_WIDTH,
		logical_height       = LOGICAL_HEIGHT,
		window_mode          = .Windowed,
		render_mode          = .Direct,
		hidden               = true,
		disable_audio_device = disable_audio,
		config_debounce_ms   = 1,
		action_count         = len(Action),
	}

	Verify_Wrapper :: struct {
		inner: Audio_Text_State,
	}

	// Use module-level flag? No — keep zero globals by embedding mode in a tiny per-run Game wrapper!
	// Simply pass different init procs for live vs silent verification.
	init_live :: proc(s: ^Audio_Text_State, host: ^framework.Host) -> bool {
		s.verify_mode = true
		s.verify_silent = false
		return demo_init(s, host)
	}
	init_silent :: proc(s: ^Audio_Text_State, host: ^framework.Host) -> bool {
		s.verify_mode = true
		s.verify_silent = true
		return demo_init(s, host)
	}

	passed := true
	shutdown_check :: proc(s: ^Audio_Text_State, host: ^framework.Host) {
		demo_shutdown(s, host)
		if s.verify_failed || s.verify_step < 2 {
			fmt.eprintf("FAIL: M7 verify pass incomplete (failed=%v, steps=%d).\n", s.verify_failed, s.verify_step)
			os.exit(1)
		}
	}

	game := framework.Game(Audio_Text_State){
		init     = init_silent if disable_audio else init_live,
		update   = demo_update,
		draw     = demo_draw,
		shutdown = shutdown_check,
	}

	if !framework.run(game, cfg) {
		fmt.eprintf("FAIL: M7 %s verification host loop returned false.\n", label)
		passed = false
	} else {
		fmt.printf("M7 %s verification pass PASSED.\n", label)
	}
	return passed
}

main :: proc() {
	for arg in os.args[1:] {
		if arg == "--verify" {
			ok1 := run_verify_pass(false)
			ok2 := run_verify_pass(true)
			if !ok1 || !ok2 {
				os.exit(1)
			}
			fmt.println("M7 audio, bitmap text, and diagnostics acceptance checks PASSED.")
			os.exit(0)
		}
	}

	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Play_Brick), .Key_1},
		{framework.Action_Id(Action.Play_Paddle), .Key_2},
		{framework.Action_Id(Action.Play_Wall), .Key_3},
		{framework.Action_Id(Action.Play_Win), .Key_4},
		{framework.Action_Id(Action.Play_Burst), .Key_B},
		{framework.Action_Id(Action.Toggle_Pause), .Key_P},
		{framework.Action_Id(Action.Stop_All), .Key_S},
		{framework.Action_Id(Action.Vol_Down), .Key_Left_Bracket},
		{framework.Action_Id(Action.Vol_Up), .Key_Right_Bracket},
		{framework.Action_Id(Action.Toggle_Mode), .Key_M},
		{framework.Action_Id(Action.Toggle_Scale), .Key_I},
		{framework.Action_Id(Action.Toggle_Diagnostics), .Key_F3},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	config := framework.Run_Config{
		title          = "MonOdin — Audio, Bitmap Text & Diagnostics",
		width          = LOGICAL_WIDTH * 2,
		height         = LOGICAL_HEIGHT * 2,
		tick_hz        = 60,
		logical_width  = LOGICAL_WIDTH,
		logical_height = LOGICAL_HEIGHT,
		window_mode    = .Windowed,
		render_mode    = .Direct,
		action_count   = len(Action),
		bindings       = bindings[:],
	}

	game := framework.Game(Audio_Text_State){
		init     = demo_init,
		update   = demo_update,
		draw     = demo_draw,
		shutdown = demo_shutdown,
	}

	if !framework.run(game, config) {
		os.exit(1)
	}
}
