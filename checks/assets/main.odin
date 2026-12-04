// M4 acceptance check (outside the framework implementation).
// Verifies Milestone 4 asset ownership, animation playback, and transactional live reload:
//   - Scoped Application vs World GPU asset ownership and repeated world reset stability
//   - Zero-extra-dependency PNG decoding (SDL 3.4 LoadPNG_IO -> RGBA32) and live texture reload
//   - Atomic transactional atlas + PNG repacking preserving Region_Handle & Clip_Handle
//   - Rejection of removed live regions, out-of-bounds rects, malformed metadata, corrupt PNGs
//   - Real Win32 ERROR_SHARING_VIOLATION lock tolerance and automatic retry recovery
//   - Multi-frame animation stepping and once-only completion events for non-looping clips
//   - Stable live GPU resource counts and zero leaks/bad frees across repeated reloads & resets
//
// Run interactively (`.\scripts\run.ps1 -Target Assets`) to test live atlas/PNG editing
// (F5 reloads immediately, F3 toggles diagnostics), or pass `--verify` for automated checks.

package main

import "../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"
import "core:strings"
import win32 "core:sys/windows"

LOGICAL_W :: 640
LOGICAL_H :: 360
WINDOW_W :: 1280
WINDOW_H :: 720

Sprite_Tint_Params :: struct {
	tint: [4]f32,
}

Action :: enum {
	Reload_Now,
	Reset_World,
	Toggle_Diagnostics,
	Quit,
}

Verify_Step :: enum {
	Initial_Render,
	Wait_Standalone_Reload,
	Wait_Atlas_Repack,
	Wait_Removed_Region_Error,
	Wait_Bounds_Error,
	Wait_Syntax_Error,
	Wait_Corrupt_Png_Error,
	Wait_Lock_Recovery,
	Done,
}

State :: struct {
	verify_mode:      bool,
	step:             Verify_Step,
	step_frames:      int,
	expected_tex_rev: u32,
	expected_atl_rev: u32,

	temp_dir:         string,
	standalone_path:  string,
	atlas_path:       string,
	atlas_png_path:   string,
	world_png_path:   string,
	world_atlas_path: string,
	lock_handle:      win32.HANDLE,

	standalone_tex:   framework.Texture_Handle,
	sprite_shader:    framework.Shader_Handle,
	sprite_material:  framework.Material_Handle,

	atlas:            framework.Atlas_Handle,
	hero_a:           framework.Region_Handle,
	hero_b:           framework.Region_Handle,
	pulse_clip:       framework.Clip_Handle,
	player:           framework.Animation_Player,

	world_tex:        framework.Texture_Handle,
	world_atlas:      framework.Atlas_Handle,
	world_resets:     int,
	show_diagnostics: bool,
	verify_passed:    bool,
}

// M4 acceptance check: verify multi-frame animation stepping and once-only completion events.
verify_animation_math :: proc() -> bool {
	dummy_clip := framework.Clip_Handle{atlas = {index = 0, generation = 1}, slot = 0}
	frames := [3]framework.Animation_Frame{
		{region = {atlas = dummy_clip.atlas, slot = 0}, duration = 0.1},
		{region = {atlas = dummy_clip.atlas, slot = 1}, duration = 0.1},
		{region = {atlas = dummy_clip.atlas, slot = 2}, duration = 0.1},
	}

	// 1. Non-looping multi-frame step + once-only completion.
	p := framework.animation_play(dummy_clip)
	ev1 := framework.advance_animation_frames(&p, frames[:], false, 0.25)
	if !ev1.frame_changed || ev1.frame_index != 2 || ev1.completed || p.finished {
		fmt.eprintf("FAIL [Anim non-loop multi-step]: got %v (finished=%v)\n", ev1, p.finished)
		return false
	}

	ev2 := framework.advance_animation_frames(&p, frames[:], false, 0.10)
	if !ev2.completed || ev2.frame_index != 2 || !p.finished || p.playing {
		fmt.eprintf("FAIL [Anim non-loop complete]: got %v (finished=%v)\n", ev2, p.finished)
		return false
	}

	ev3 := framework.advance_animation_frames(&p, frames[:], false, 0.10)
	if ev3.completed || ev3.frame_changed || ev3.frame_index != 2 {
		fmt.eprintf("FAIL [Anim completion fired twice]: got %v\n", ev3)
		return false
	}

	// Giant single step over all frames must complete strictly once.
	framework.animation_restart(&p)
	ev4 := framework.advance_animation_frames(&p, frames[:], false, 1.0)
	if !ev4.completed || ev4.frame_index != 2 || !p.finished {
		fmt.eprintf("FAIL [Anim giant non-loop step]: got %v\n", ev4)
		return false
	}

	// 2. Looping multi-frame wrap-around.
	lp := framework.animation_play(dummy_clip)
	lev := framework.advance_animation_frames(&lp, frames[:2], true, 0.35)
	if !lev.frame_changed || lev.frame_index != 1 || lev.loop_count != 1 || !lev.completed || lp.finished {
		fmt.eprintf("FAIL [Anim looping multi-step]: got %v (finished=%v)\n", lev, lp.finished)
		return false
	}

	return true
}

write_solid_png :: proc(path: string, w, h: i32, color: framework.Color) -> bool {
	pixels, err := make([]framework.Color, int(w) * int(h), context.temp_allocator)
	if err != nil {
		return false
	}
	for &p in pixels {
		p = color
	}
	return framework.save_png_rgba(path, w, h, pixels)
}

write_two_tile_png :: proc(
	path: string,
	w, h: i32,
	r1: [4]int,
	c1: framework.Color,
	r2: [4]int,
	c2: framework.Color,
) -> bool {
	pixels, err := make([]framework.Color, int(w) * int(h), context.temp_allocator)
	if err != nil {
		return false
	}
	for y in r1[1] ..< r1[1] + r1[3] {
		for x in r1[0] ..< r1[0] + r1[2] {
			pixels[y * int(w) + x] = c1
		}
	}
	for y in r2[1] ..< r2[1] + r2[3] {
		for x in r2[0] ..< r2[0] + r2[2] {
			pixels[y * int(w) + x] = c2
		}
	}
	return framework.save_png_rgba(path, w, h, pixels)
}

write_text :: proc(path, content: string) -> bool {
	return os.write_entire_file(path, transmute([]u8)content) == nil
}

setup_verify_files :: proc(state: ^State, alloc: ^framework.Game_Allocators) -> bool {
	tmp_base, tmp_err := os.temp_dir(context.temp_allocator)
	if tmp_err != nil || len(tmp_base) == 0 {
		return false
	}

	pid := os.get_pid()
	dir := fmt.aprintf("%s\\monodin_m4_verify_%d", tmp_base, pid, allocator = alloc.persistent_allocator)
	_ = os.make_directory(dir)

	state.temp_dir = dir
	state.standalone_path = fmt.aprintf("%s\\standalone.png", dir, allocator = alloc.persistent_allocator)
	state.atlas_png_path = fmt.aprintf("%s\\pack.png", dir, allocator = alloc.persistent_allocator)
	state.atlas_path = fmt.aprintf("%s\\pack.atlas", dir, allocator = alloc.persistent_allocator)
	state.world_png_path = fmt.aprintf("%s\\world_temp.png", dir, allocator = alloc.persistent_allocator)
	state.world_atlas_path = fmt.aprintf("%s\\world_temp.atlas", dir, allocator = alloc.persistent_allocator)

	if !write_solid_png(state.standalone_path, 32, 32, {32, 96, 240, 255}) ||
	   !write_two_tile_png(state.atlas_png_path, 64, 32, {0, 0, 32, 32}, {240, 48, 48, 255}, {32, 0, 32, 32}, {48, 224, 96, 255}) ||
	   !write_solid_png(state.world_png_path, 16, 16, {180, 180, 240, 255}) {
		return false
	}

	pack_atlas := `texture: pack.png
filter: nearest

region hero_a:
    rect: 0, 0, 32, 32
    pivot: center

region hero_b:
    rect: 32, 0, 32, 32
    pivot: center

clip pulse:
    loop: true
    frame: hero_a, 0.50
    frame: hero_b, 0.50
`
	world_atlas := `texture: world_temp.png
filter: nearest

region tile:
    rect: 0, 0, 16, 16
`
	return write_text(state.atlas_path, pack_atlas) && write_text(state.world_atlas_path, world_atlas)
}

cleanup_verify_files :: proc(state: ^State, alloc: ^framework.Game_Allocators) {
	if state.lock_handle != nil && state.lock_handle != win32.INVALID_HANDLE_VALUE {
		win32.CloseHandle(state.lock_handle)
		state.lock_handle = nil
	}

	paths := [?]^string{
		&state.standalone_path,
		&state.atlas_png_path,
		&state.atlas_path,
		&state.world_png_path,
		&state.world_atlas_path,
		&state.temp_dir,
	}
	for p in paths {
		if len(p^) > 0 {
			_ = os.remove(p^)
			delete(p^, alloc.persistent_allocator)
			p^ = ""
		}
	}
}

resolve_repo_path :: proc(host: ^framework.Host, rel: string) -> string {
	if os.is_file(rel) {
		return rel
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if joined, err := filepath.join({base, "..", "..", rel}, context.temp_allocator); err == nil && os.is_file(joined) {
			return joined
		}
		if packaged, err := filepath.join({base, rel}, context.temp_allocator); err == nil && os.is_file(packaged) {
			return packaged
		}
	}
	return rel
}

// Verify repeated World-scoped asset load + release_world_assets cycles leave live
// GPU resource counts identical to baseline with zero leaks.
verify_world_scope_cycles :: proc(state: ^State, host: ^framework.Host) -> bool {
	baseline := framework.host_diagnostics(host).resources

	for _ in 0 ..< 10 {
		w_tex, ok1 := framework.load_texture_png(host, state.world_png_path, {scope = .World, watch = false})
		w_atl, ok2 := framework.load_atlas(host, state.world_atlas_path, {scope = .World, watch = false})
		if !ok1 || !ok2 {
			fmt.eprintln("FAIL [World scope cycle]: failed to load world-scoped assets.")
			return false
		}

		mid := framework.host_diagnostics(host).resources
		if mid.textures != baseline.textures + 2 || mid.atlases != baseline.atlases + 1 {
			fmt.eprintf("FAIL [World scope cycle]: unexpected mid counts %v vs baseline %v\n", mid, baseline)
			return false
		}

		framework.release_world_assets(host)
		framework.reset_world_memory(framework.host_allocators(host))

		if _, still_tex := framework.texture_info(host, w_tex); still_tex {
			fmt.eprintln("FAIL [World scope cycle]: world texture survived release_world_assets.")
			return false
		}
		if _, still_atl := framework.atlas_info(host, w_atl); still_atl {
			fmt.eprintln("FAIL [World scope cycle]: world atlas survived release_world_assets.")
			return false
		}
	}

	after := framework.host_diagnostics(host).resources
	if after.textures != baseline.textures || after.atlases != baseline.atlases {
		fmt.eprintf("FAIL [World scope leak]: counts grew from %v to %v\n", baseline, after)
		return false
	}

	return true
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.verify_mode = g_verify_mode
	alloc := framework.host_allocators(host)

	if state.verify_mode {
		if !verify_animation_math() {
			return false
		}
		if !setup_verify_files(state, alloc) {
			fmt.eprintln("Failed to set up M4 temporary verification assets.")
			return false
		}
	}

	// Load a standalone PNG texture (Application scope, live watched).
	standalone_path := state.standalone_path if state.verify_mode else resolve_repo_path(host, "examples/games/brick_breaker/assets/sprites/brick_breaker.png")
	standalone, s_ok := framework.load_texture_png(
		host,
		standalone_path,
		{scope = .Application, filter = .Nearest, watch = true},
	)
	if !s_ok {
		return false
	}
	state.standalone_tex = standalone

	// Bind standalone texture through a custom shader material so we verify atlas
	// repacks do not disturb standalone shader appearance.
	shader_dxil := resolve_repo_path(host, "build/debug/shaders/default_sprite.dxil")
	shader_src := resolve_repo_path(host, "assets/shaders/default_sprite.hlsl")
	sh, sh_ok := framework.create_shader(
		host,
		{
			name         = "default_sprite",
			dxil_path    = shader_dxil if os.is_file(shader_dxil) else "",
			source_path  = shader_src,
			uniform_type = Sprite_Tint_Params,
		},
	)
	if !sh_ok {
		return false
	}
	state.sprite_shader = sh

	mat, mat_ok := framework.create_material(
		host,
		{
			shader          = state.sprite_shader,
			primary_texture = state.standalone_tex,
		},
	)
	if !mat_ok {
		return false
	}
	state.sprite_material = mat
	tint := Sprite_Tint_Params{tint = {1, 1, 1, 1}}
	if !framework.set_material_params(host, state.sprite_material, &tint) {
		return false
	}

	// Load the sprite atlas + clips (Application scope, live transactional watch).
	atlas_path := state.atlas_path if state.verify_mode else resolve_repo_path(host, "examples/games/brick_breaker/assets/sprites/brick_breaker.atlas")
	atlas, a_ok := framework.load_atlas(host, atlas_path, {scope = .Application, watch = true})
	if !a_ok {
		return false
	}
	state.atlas = atlas

	reg_a_name := "hero_a" if state.verify_mode else "paddle"
	reg_b_name := "hero_b" if state.verify_mode else "brick"
	clip_name := "pulse" if state.verify_mode else "ball_pulse"

	reg_a, ok_a := framework.atlas_find_region(host, state.atlas, reg_a_name)
	reg_b, ok_b := framework.atlas_find_region(host, state.atlas, reg_b_name)
	clip, ok_c := framework.atlas_find_clip(host, state.atlas, clip_name)
	if !ok_a || !ok_b || !ok_c {
		fmt.eprintln("Atlas missing expected demo regions/clip.")
		return false
	}
	state.hero_a = reg_a
	state.hero_b = reg_b
	state.pulse_clip = clip
	state.player = framework.animation_play(state.pulse_clip)

	if state.verify_mode {
		return verify_world_scope_cycles(state, host)
	}

	return true
}

sample_rgb :: proc(pixels: []framework.Color, w, h, x, y: i32) -> [3]u8 {
	px := pixels[int(y) * int(w) + int(x)]
	return {px[0], px[1], px[2]}
}

expect_rgb :: proc(actual, expected: [3]u8, tol: int, label: string) -> bool {
	if abs(int(actual[0]) - int(expected[0])) > tol ||
	   abs(int(actual[1]) - int(expected[1])) > tol ||
	   abs(int(actual[2]) - int(expected[2])) > tol {
		fmt.eprintf("FAIL [%s]: expected RGB%v +/- %d, got RGB%v\n", label, expected, tol, actual)
		return false
	}
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if !state.verify_mode {
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
			framework.request_quit(host)
			return true
		}
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Reload_Now)) {
			framework.reload_assets_now(host)
		}
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset_World)) {
			framework.release_world_assets(host)
			framework.reset_world_memory(framework.host_allocators(host))
			state.world_resets += 1
		}
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Diagnostics)) {
			state.show_diagnostics = !state.show_diagnostics
		}
		_ = framework.advance_animation(host, &state.player, tick.dt)
		return true
	}

	if state.step == .Done {
		framework.request_quit(host)
	}
	return true
}

advance_verify_draw :: proc(
	state: ^State,
	host: ^framework.Host,
	target: ^framework.Draw,
) -> bool {
	vp := framework.draw_viewport(target)
	lx :: proc(vp: framework.Presentation_Viewport, x: f32) -> i32 {
		return i32(math.floor(vp.rect.x + x * vp.scale))
	}
	ly :: proc(vp: framework.Presentation_Viewport, y: f32) -> i32 {
		return i32(math.floor(vp.rect.y + y * vp.scale))
	}

	tex_info, t_ok := framework.texture_info(host, state.standalone_tex)
	atl_info, a_ok := framework.atlas_info(host, state.atlas)
	if !t_ok || !a_ok {
		return false
	}

	state.step_frames += 1
	if state.step_frames > 240 {
		fmt.eprintf(
			"FAIL: M4 verify timed out in step %v (tex_rev=%d atl_rev=%d tex_err=%s atl_err=%s)\n",
			state.step,
			tex_info.revision,
			atl_info.revision,
			framework.texture_last_error(host, state.standalone_tex),
			framework.atlas_last_error(host, state.atlas),
		)
		return false
	}

	switch state.step {
	case .Initial_Render:
		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		// Standalone shader quad at (80, 150) is blue; atlas hero_a at (260, 150) is red; hero_b at (400, 150) is green.
		if !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 110), ly(vp, 180)), {32, 96, 240}, 3, "Initial standalone blue") ||
		   !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 260), ly(vp, 180)), {240, 48, 48}, 3, "Initial atlas hero_a red") ||
		   !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 400), ly(vp, 180)), {48, 224, 96}, 3, "Initial atlas hero_b green") {
			return false
		}

		// Step 1: Replace standalone PNG with YELLOW -> handle stays identical, revision becomes 2.
		if !write_solid_png(state.standalone_path, 32, 32, {245, 225, 40, 255}) {
			return false
		}
		framework.reload_assets_now(host)
		state.expected_tex_rev = tex_info.revision + 1
		state.step = .Wait_Standalone_Reload
		state.step_frames = 0

	case .Wait_Standalone_Reload:
		if tex_info.revision < state.expected_tex_rev {
			return true
		}

		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		if !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 110), ly(vp, 180)), {245, 225, 40}, 3, "Reloaded standalone yellow") {
			return false
		}

		// Step 2: Repack atlas to 96x64 moving hero_a -> (64,32) CYAN and hero_b -> (0,32) MAGENTA!
		if !write_two_tile_png(state.atlas_png_path, 96, 64, {64, 32, 32, 32}, {40, 220, 235, 255}, {0, 32, 32, 32}, {235, 50, 220, 255}) {
			return false
		}
		repacked_atlas := `texture: pack.png
filter: nearest

region hero_b:
    rect: 0, 32, 32, 32
    pivot: center

region hero_a:
    rect: 64, 32, 32, 32
    pivot: center

clip pulse:
    loop: true
    frame: hero_a, 0.25
    frame: hero_b, 0.25
`
		if !write_text(state.atlas_path, repacked_atlas) {
			return false
		}
		framework.reload_assets_now(host)
		state.expected_atl_rev = atl_info.revision + 1
		state.step = .Wait_Atlas_Repack
		state.step_frames = 0

	case .Wait_Atlas_Repack:
		if atl_info.revision < state.expected_atl_rev {
			return true
		}
		if atl_info.width != 96 || atl_info.height != 64 {
			fmt.eprintf("FAIL [Atlas repack dimensions]: expected 96x64, got %dx%d\n", atl_info.width, atl_info.height)
			return false
		}

		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		// Existing Region_Handles & Clip_Handle updated atomically; standalone shader quad stays YELLOW!
		if !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 110), ly(vp, 180)), {245, 225, 40}, 3, "Standalone shader preserved after repack") ||
		   !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 260), ly(vp, 180)), {40, 220, 235}, 3, "Repacked hero_a cyan") ||
		   !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 400), ly(vp, 180)), {235, 50, 220}, 3, "Repacked hero_b magenta") {
			return false
		}

		// Step 3: Remove live region hero_a -> must reject and preserve live CYAN atlas!
		removed_region := `texture: pack.png
region hero_b:
    rect: 0, 32, 32, 32
clip pulse:
    frame: hero_b, 0.25
`
		if !write_text(state.atlas_path, removed_region) {
			return false
		}
		framework.reload_assets_now(host)
		state.step = .Wait_Removed_Region_Error
		state.step_frames = 0

	case .Wait_Removed_Region_Error:
		err := framework.atlas_last_error(host, state.atlas)
		if !strings.contains(err, "hero_a") {
			return true
		}
		if atl_info.revision != state.expected_atl_rev {
			fmt.eprintln("FAIL [Removed region]: atlas revision changed on rejected reload.")
			return false
		}

		// Step 4: Out-of-bounds rect exceeding 96x64 PNG -> must reject and preserve live atlas!
		oob_atlas := `texture: pack.png
region hero_a:
    rect: 80, 32, 32, 32
region hero_b:
    rect: 0, 32, 32, 32
clip pulse:
    frame: hero_a, 0.25
`
		if !write_text(state.atlas_path, oob_atlas) {
			return false
		}
		framework.reload_assets_now(host)
		state.step = .Wait_Bounds_Error
		state.step_frames = 0

	case .Wait_Bounds_Error:
		err := framework.atlas_last_error(host, state.atlas)
		if !strings.contains(err, "exceeds 96x64") {
			return true
		}

		// Step 5: Malformed syntax -> must reject with file:line error and preserve live atlas!
		if !write_text(state.atlas_path, "this is not valid atlas syntax\n") {
			return false
		}
		framework.reload_assets_now(host)
		state.step = .Wait_Syntax_Error
		state.step_frames = 0

	case .Wait_Syntax_Error:
		err := framework.atlas_last_error(host, state.atlas)
		if !strings.contains(err, ":1:") {
			return true
		}

		// Step 6: Restore valid atlas text, corrupt PNG bytes -> must reject and preserve live CYAN!
		valid_atlas := `texture: pack.png
region hero_a:
    rect: 64, 32, 32, 32
    pivot: center
region hero_b:
    rect: 0, 32, 32, 32
    pivot: center
clip pulse:
    frame: hero_a, 0.25
    frame: hero_b, 0.25
`
		if !write_text(state.atlas_path, valid_atlas) || !write_text(state.atlas_png_path, "NOT_A_PNG_DATA") {
			return false
		}
		framework.reload_assets_now(host)
		state.step = .Wait_Corrupt_Png_Error
		state.step_frames = 0

	case .Wait_Corrupt_Png_Error:
		err := framework.atlas_last_error(host, state.atlas)
		if !strings.contains(err, "decode PNG") {
			return true
		}

		// Confirm live CYAN pixels stayed untouched across ALL FOUR failure modes!
		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		if !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 260), ly(vp, 180)), {40, 220, 235}, 3, "Preserved cyan after errors") {
			return false
		}

		// Step 7: Real Win32 ERROR_SHARING_VIOLATION exclusive lock + recovery on standalone.png!
		wide := win32.utf8_to_wstring(state.standalone_path, context.temp_allocator)
		state.lock_handle = win32.CreateFileW(
			wide,
			win32.GENERIC_READ | win32.GENERIC_WRITE,
			0, // Exclusive lock: triggers ERROR_SHARING_VIOLATION for any concurrent reader!
			nil,
			win32.OPEN_EXISTING,
			win32.FILE_ATTRIBUTE_NORMAL,
			nil,
		)
		if state.lock_handle == win32.INVALID_HANDLE_VALUE {
			fmt.eprintln("FAIL [Sharing lock setup]: could not acquire exclusive handle.")
			return false
		}
		framework.reload_assets_now(host)
		state.expected_tex_rev = tex_info.revision + 1
		state.step = .Wait_Lock_Recovery
		state.step_frames = 0

	case .Wait_Lock_Recovery:
		// Keep file locked for 2 frames to ensure sharing-violation retries cleanly without failing,
		// then release lock and write LIME PNG so the pending retry completes automatically!
		if state.step_frames == 3 && state.lock_handle != nil {
			win32.CloseHandle(state.lock_handle)
			state.lock_handle = nil
			if !write_solid_png(state.standalone_path, 32, 32, {80, 240, 80, 255}) {
				return false
			}
		}

		if tex_info.revision < state.expected_tex_rev {
			return true
		}

		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		if !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 110), ly(vp, 180)), {80, 240, 80}, 3, "Recovered lime after sharing lock") {
			return false
		}

		// Confirm repeated reloads did not leak GPU textures or atlases!
		res := framework.host_diagnostics(host).resources
		if res.textures != 2 || res.atlases != 1 {
			fmt.eprintf("FAIL [Resource count stability]: expected 2 tex / 1 atl, got %v\n", res)
			return false
		}

		state.verify_passed = true
		state.step = .Done
		framework.request_quit(host)

	case .Done:
	}

	return true
}

draw :: proc(
	state: ^State,
	host: ^framework.Host,
	target: ^framework.Draw,
	frame: framework.Frame,
) -> bool {
	_ = frame

	reg_a, ok_a := framework.atlas_region_sprite(host, state.hero_a)
	reg_b, ok_b := framework.atlas_region_sprite(host, state.hero_b)
	anim_reg, ok_anim := framework.animation_current_region(host, state.player)
	if !ok_a || !ok_b || !ok_anim {
		return false
	}

	if !framework.begin_world_pass(target, framework.Camera{}, framework.Color{18, 22, 32, 255}) {
		return false
	}

	// Standalone PNG rendered via custom material.
	if !framework.draw_sprite(
		target,
		{
			region    = framework.sprite_region(state.standalone_tex),
			transform = {position = {80, 150}, scale = {2, 2}},
			tint      = framework.WHITE,
			material  = state.sprite_material,
		},
	) {
		return false
	}

	// Named atlas regions + animated clip player.
	if !framework.draw_sprite(target, {region = reg_a, transform = {position = {260, 180}, scale = {2, 2}}, tint = framework.WHITE}) ||
	   !framework.draw_sprite(target, {region = reg_b, transform = {position = {400, 180}, scale = {2, 2}}, tint = framework.WHITE}) ||
	   !framework.draw_sprite(target, {region = anim_reg, transform = {position = {540, 180}, scale = {2, 2}}, tint = framework.WHITE}) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !state.verify_mode {
		if !framework.begin_screen_pass(target, .Logical_Viewport) {
			return false
		}

		t_info, _ := framework.texture_info(host, state.standalone_tex)
		a_info, _ := framework.atlas_info(host, state.atlas)
		ink := framework.Color{216, 226, 240, 255}
		header := fmt.tprintf(
			"M4 Assets & Animation | tex rev %d | atlas rev %d | F5: Reload | R: Reset | F3: Stats | Esc: Quit",
			t_info.revision,
			a_info.revision,
		)
		if !framework.draw_debug_text(target, {20, 14}, header, ink) ||
		   !framework.draw_debug_text(target, {72, 128}, "STANDALONE PNG", ink) ||
		   !framework.draw_debug_text(target, {226, 128}, "ATLAS REGION A", ink) ||
		   !framework.draw_debug_text(target, {366, 128}, "ATLAS REGION B", ink) ||
		   !framework.draw_debug_text(target, {500, 128}, "ANIMATION CLIP", ink) {
			return false
		}

		if !framework.end_screen_pass(target) {
			return false
		}

		if state.show_diagnostics {
			if !framework.draw_diagnostics_overlay(target, host, {10, 40}) {
				return false
			}
		}
	}

	if state.verify_mode {
		return advance_verify_draw(state, host, target)
	}

	return true
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	if framework.atlas_handle_valid(state.atlas) {
		_ = framework.destroy_atlas(host, state.atlas)
		state.atlas = {}
	}
	if framework.material_handle_valid(state.sprite_material) {
		_ = framework.destroy_material(host, state.sprite_material)
		state.sprite_material = {}
	}
	if framework.shader_handle_valid(state.sprite_shader) {
		_ = framework.destroy_shader(host, state.sprite_shader)
		state.sprite_shader = {}
	}
	if framework.texture_handle_valid(state.standalone_tex) {
		_ = framework.destroy_texture(host, state.standalone_tex)
		state.standalone_tex = {}
	}

	framework.release_world_assets(host)
	cleanup_verify_files(state, framework.host_allocators(host))

	if state.verify_mode && state.verify_passed {
		fmt.println("M4 asset ownership, animation, and live reload acceptance checks passed.")
	}
}

g_verify_mode: bool

main :: proc() {
	for arg in os.args[1:] {
		if arg == "--verify" {
			g_verify_mode = true
		} else {
			fmt.eprintf("Unknown argument: %s\n", arg)
			os.exit(1)
		}
	}

	bindings := [?]framework.Action_Binding {
		{framework.Action_Id(Action.Reload_Now), .Key_F5},
		{framework.Action_Id(Action.Reset_World), .Key_R},
		{framework.Action_Id(Action.Toggle_Diagnostics), .Key_F3},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State) {
		init     = init,
		update   = update,
		draw     = draw,
		shutdown = shutdown,
	}

	config := framework.Run_Config {
		title             = "MonOdin - M4 Assets & Animation",
		width             = WINDOW_W,
		height            = WINDOW_H,
		logical_width     = LOGICAL_W,
		logical_height    = LOGICAL_H,
		render_mode       = .Direct,
		default_filter    = .Nearest,
		asset_debounce_ms = 20 if g_verify_mode else 75,
		hidden            = g_verify_mode,
		tick_hz           = 60,
		action_count      = len(Action),
		bindings          = bindings[:],
	}

	if !framework.run(game, config) {
		os.exit(1)
	}
}
