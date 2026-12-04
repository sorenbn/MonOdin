// M2 acceptance check (outside the framework implementation).
// Verifies Milestone 2 presentation and sprite rendering: atlas frames, off-center
// scaled/rotated pivots, transparency submission order, premultiplied offscreen
// target compositing (no double-alpha halos), nested target pass restoration in
// .Canvas mode, .Canvas world + native-resolution UI coexistence, camera/viewport
// math (including fractional-fit fallback and high DPI), and live texture/target
// handle lifecycle.
//
// Run interactively to inspect visually, or pass --verify for hidden-window
// automated pixel and coordinate checks.

package main

import "../../framework"
import "core:fmt"
import "core:math"
import "core:os"

LOGICAL_W :: 320
LOGICAL_H :: 180
WINDOW_W :: 960
WINDOW_H :: 540

Action :: enum {
	Toggle_Mode,
	Toggle_Integer,
	Toggle_Snap,
	Toggle_Fullscreen,
	Zoom_In,
	Zoom_Out,
	Rotate_Left,
	Rotate_Right,
	Reset_Camera,
	Quit,
}

Verify_Stage :: enum {
	Canvas_Scene,
	Direct_Scene,
	Done,
}

State :: struct {
	verify_mode:   bool,
	stage:         Verify_Stage,
	atlas:         framework.Texture_Handle,
	offscreen:     framework.Texture_Handle,
	white_region:  framework.Sprite_Region,
	quad_regions:  [4]framework.Sprite_Region,
	arm_region:    framework.Sprite_Region,
	camera:        framework.Camera,
	angle:         f32,
	verify_passed: bool,
	verify_failed: bool,
}

// Create a 64x64 RGBA test atlas: four 16x16 color quadrants (red, green, blue, white)
// in the top-left 32x32, a padded white pixel, and a 16x8 solid cyan arm sprite at (0, 32)
// with an off-center pivot at {4, 4}.
create_test_atlas :: proc(host: ^framework.Host) -> (State_Atlas, bool) {
	pixels: [64 * 64]framework.Color

	set_px :: proc(buf: ^[64 * 64]framework.Color, x, y: int, c: framework.Color) {
		buf[y * 64 + x] = c
	}

	quad_colors := [4]framework.Color{
		{255, 0, 0, 255},
		{0, 255, 0, 255},
		{0, 0, 255, 255},
		{255, 255, 255, 255},
	}

	for q in 0 ..< 4 {
		qx := (q % 2) * 16
		qy := (q / 2) * 16
		for y in 0 ..< 16 {
			for x in 0 ..< 16 {
				set_px(&pixels, qx + x, qy + y, quad_colors[q])
			}
		}
	}

	// Asymmetric 16x8 arm sprite at (0, 32): orange tip on the right half, cyan base on left.
	for y in 0 ..< 8 {
		for x in 0 ..< 16 {
			c := framework.Color{0, 220, 220, 255}
			if x >= 8 {
				c = {255, 160, 0, 255}
			}
			set_px(&pixels, x, 32 + y, c)
		}
	}

	tex, ok := framework.create_texture_rgba(host, 64, 64, pixels[:], .Nearest)
	if !ok {
		return {}, false
	}

	out := State_Atlas {
		texture      = tex,
		white_region = framework.sprite_region(tex, {20, 20, 1, 1}),
		arm_region   = framework.sprite_region(tex, {0, 32, 16, 8}, {4, 4}),
	}
	for q in 0 ..< 4 {
		out.quad_regions[q] = framework.sprite_region(
			tex,
			{f32((q % 2) * 16), f32((q / 2) * 16), 16, 16},
			{0, 0},
		)
	}
	return out, true
}

State_Atlas :: struct {
	texture:      framework.Texture_Handle,
	white_region: framework.Sprite_Region,
	quad_regions: [4]framework.Sprite_Region,
	arm_region:   framework.Sprite_Region,
}

// M2 acceptance check: pure presentation viewport, fractional-fit fallback,
// high-DPI pointer conversion, and camera screen_to_world / world_to_screen math.
verify_viewport_and_camera_math :: proc() -> bool {
	near :: proc(a, b: f32, eps: f32 = 0.001) -> bool {
		return abs(a - b) <= eps
	}

	// 1. Integer scale when output fits (960x540 for 320x180 -> exact 3x).
	vp_int := framework.compute_presentation_viewport({320, 180}, {960, 540}, true)
	if !vp_int.integer_scale || vp_int.scale != 3 || vp_int.rect != {0, 0, 960, 540} {
		fmt.eprintf("Expected 3x integer viewport, got %v\n", vp_int)
		return false
	}

	// 2. Integer scale letterboxing (1000x600 for 320x180 -> 3x centered at {20, 30}).
	vp_box := framework.compute_presentation_viewport({320, 180}, {1000, 600}, true)
	if !vp_box.integer_scale || vp_box.scale != 3 || vp_box.rect != {20, 30, 960, 540} {
		fmt.eprintf("Expected 3x letterboxed viewport {20, 30, 960, 540}, got %v\n", vp_box)
		return false
	}

	// 3. Fractional-fit fallback when window is smaller than logical resolution (160x100 for 320x180 -> 0.5x).
	vp_small := framework.compute_presentation_viewport({320, 180}, {160, 100}, true)
	if vp_small.integer_scale || !near(vp_small.scale, 0.5) || !near(vp_small.rect.w, 160) || !near(vp_small.rect.h, 90) || !near(vp_small.rect.y, 5) {
		fmt.eprintf("Fractional-fit fallback failed: %v\n", vp_small)
		return false
	}

	// 4. High-DPI pointer mapping (150% DPI: window_size 800x480 -> output_size 1200x720, logical 320x180).
	vp_dpi := framework.compute_presentation_viewport({320, 180}, {1200, 720}, false)
	// scale = min(1200/320=3.75, 720/180=4) = 3.75, rect = {0, 22, 1200, 675}
	// Click inside top letterbox bar (window y=5 -> pixel y=7.5 < 22) must report inside = false.
	_, inside_bar := framework.window_to_logical({400, 5}, {800, 480}, vp_dpi)
	if inside_bar {
		fmt.eprintln("Pointer inside letterbox bar unexpectedly reported inside = true.")
		return false
	}

	// Click center of window (400, 240 -> pixel 600, 360) must map near logical center (160, 90).
	center_logical, inside_center := framework.window_to_logical({400, 240}, {800, 480}, vp_dpi)
	if !inside_center || !near(center_logical[0], 160, 0.5) || !near(center_logical[1], 90, 0.5) {
		fmt.eprintf("High-DPI center mapping failed: %v (inside=%v)\n", center_logical, inside_center)
		return false
	}

	// 5. Camera Y-up orientation and screen_to_world / world_to_screen exact round-trip.
	bl_cam := framework.camera_bottom_left({320, 180})
	bl_origin := framework.world_to_screen(bl_cam, {0, 0})
	bl_top_right := framework.world_to_screen(bl_cam, {320, 180})
	if !near(bl_origin[0], 0, 0.01) || !near(bl_origin[1], 180, 0.01) ||
	   !near(bl_top_right[0], 320, 0.01) || !near(bl_top_right[1], 0, 0.01) {
		fmt.eprintf("Y-up bottom-left camera failed: origin=%v top_right=%v\n", bl_origin, bl_top_right)
		return false
	}

	cam := framework.camera_centered({320, 180}, {42.5, -18.25}, 2.25, 0.73)
	test_point := [2]f32{117.4, -63.8}
	screen_pt := framework.world_to_screen(cam, test_point)
	round_trip := framework.screen_to_world(cam, screen_pt)
	if !near(round_trip[0], test_point[0], 0.01) || !near(round_trip[1], test_point[1], 0.01) {
		fmt.eprintf("Camera round-trip mismatch: expected %v, got %v\n", test_point, round_trip)
		return false
	}

	// 6. Full window <-> world round-trip under high DPI + camera transform.
	win_pt := framework.world_to_window(test_point, {800, 480}, vp_dpi, cam)
	world_rt, _ := framework.window_to_world(win_pt, {800, 480}, vp_dpi, cam)
	if !near(world_rt[0], test_point[0], 0.01) || !near(world_rt[1], test_point[1], 0.01) {
		fmt.eprintf("Window-to-world round-trip mismatch: expected %v, got %v\n", test_point, world_rt)
		return false
	}

	return true
}

// M2 acceptance check: verify texture/render-target handle lifecycle, resize revision
// increment, and stale handle rejection.
verify_texture_handles :: proc(host: ^framework.Host) -> bool {
	rt, ok := framework.create_render_target(host, 32, 32)
	if !ok {
		return false
	}

	info0, ok0 := framework.texture_info(host, rt)
	if !ok0 || info0.width != 32 || info0.height != 32 || info0.revision != 1 {
		fmt.eprintf("Unexpected initial render target info: %v\n", info0)
		_ = framework.destroy_texture(host, rt)
		return false
	}

	if !framework.resize_render_target(host, rt, 64, 48) {
		_ = framework.destroy_texture(host, rt)
		return false
	}

	info1, ok1 := framework.texture_info(host, rt)
	if !ok1 || info1.width != 64 || info1.height != 48 || info1.revision != 2 {
		fmt.eprintf("Unexpected resized render target info: %v\n", info1)
		_ = framework.destroy_texture(host, rt)
		return false
	}

	if !framework.destroy_texture(host, rt) {
		return false
	}

	if _, still_valid := framework.texture_info(host, rt); still_valid {
		fmt.eprintln("Destroyed texture handle unexpectedly resolved as valid.")
		return false
	}

	// Reusing the freed slot must produce a new generation so old handle stays stale.
	rt2, ok2 := framework.create_render_target(host, 16, 16)
	if !ok2 {
		return false
	}
	defer _ = framework.destroy_texture(host, rt2)

	if rt2 == rt {
		fmt.eprintln("Reused texture slot did not increment handle generation.")
		return false
	}
	if _, still_valid := framework.texture_info(host, rt); still_valid {
		fmt.eprintln("Stale texture handle resolved to a reused slot.")
		return false
	}

	return true
}

// Sample pixel (x, y) from an RGBA buffer and verify each RGB channel is within tolerance.
expect_pixel :: proc(
	pixels: []framework.Color,
	width, height: i32,
	x, y: i32,
	expected: [3]u8,
	tolerance: int,
	label: string,
) -> bool {
	if x < 0 || x >= width || y < 0 || y >= height {
		fmt.eprintf("[%s] Sample (%d, %d) out of bounds (%dx%d).\n", label, x, y, width, height)
		return false
	}

	actual := pixels[int(y) * int(width) + int(x)]
	dr := abs(int(actual[0]) - int(expected[0]))
	dg := abs(int(actual[1]) - int(expected[1]))
	db := abs(int(actual[2]) - int(expected[2]))
	if dr > tolerance || dg > tolerance || db > tolerance {
		fmt.eprintf(
			"[%s] Pixel (%d, %d): expected RGB(%d, %d, %d) +/- %d, got RGBA(%d, %d, %d, %d).\n",
			label,
			x,
			y,
			expected[0],
			expected[1],
			expected[2],
			tolerance,
			actual[0],
			actual[1],
			actual[2],
			actual[3],
		)
		return false
	}

	return true
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.verify_mode = g_verify_mode

	if state.verify_mode {
		if !verify_viewport_and_camera_math() || !verify_texture_handles(host) {
			state.verify_failed = true
			return false
		}
	}

	atlas, atlas_ok := create_test_atlas(host)
	if !atlas_ok {
		return false
	}
	state.atlas = atlas.texture
	state.white_region = atlas.white_region
	state.quad_regions = atlas.quad_regions
	state.arm_region = atlas.arm_region

	offscreen, rt_ok := framework.create_render_target(host, 64, 64, .Nearest, .Premultiplied_Alpha)
	if !rt_ok {
		return false
	}
	state.offscreen = offscreen
	state.camera = framework.camera_bottom_left({LOGICAL_W, LOGICAL_H})
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if state.verify_mode {
		switch state.stage {
		case .Canvas_Scene:
		case .Direct_Scene:
			if framework.host_render_mode(host) != .Direct {
				if !framework.set_render_mode(host, .Direct) {
					state.verify_failed = true
					return false
				}
			}
		case .Done:
			framework.request_quit(host)
		}
		return true
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Mode)) {
		next := framework.Render_Mode.Direct if framework.host_render_mode(host) == .Canvas else .Canvas
		if !framework.set_render_mode(host, next) {
			return false
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Integer)) {
		framework.set_integer_scale(host, !framework.host_integer_scale(host))
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Snap)) {
		state.camera.snap_pixel = !state.camera.snap_pixel
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Fullscreen)) {
		next := framework.Window_Mode.Windowed if framework.host_window_mode(host) != .Windowed else .Borderless_Fullscreen
		if !framework.set_window_mode(host, next) {
			return false
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset_Camera)) {
		state.camera = framework.camera_bottom_left({LOGICAL_W, LOGICAL_H})
	}

	zoom_delta := framework.action_value(tick.input, framework.Action_Id(Action.Zoom_In)) -
		framework.action_value(tick.input, framework.Action_Id(Action.Zoom_Out))
	if zoom_delta != 0 {
		if state.camera.zoom <= 0 {
			state.camera.zoom = 1
			state.camera.origin = {LOGICAL_W * 0.5, LOGICAL_H * 0.5}
			state.camera.position = {LOGICAL_W * 0.5, LOGICAL_H * 0.5}
		}
		state.camera.zoom = clamp(state.camera.zoom + zoom_delta * tick.dt, 0.5, 3.0)
	}

	rot_delta := framework.action_value(tick.input, framework.Action_Id(Action.Rotate_Right)) -
		framework.action_value(tick.input, framework.Action_Id(Action.Rotate_Left))
	if rot_delta != 0 {
		if state.camera.zoom <= 0 {
			state.camera.zoom = 1
			state.camera.origin = {LOGICAL_W * 0.5, LOGICAL_H * 0.5}
			state.camera.position = {LOGICAL_W * 0.5, LOGICAL_H * 0.5}
		}
		state.camera.rotation += rot_delta * tick.dt
	}

	state.angle += 0.9 * tick.dt
	return true
}

draw :: proc(
	state: ^State,
	host: ^framework.Host,
	target: ^framework.Draw,
	frame: framework.Frame,
) -> bool {
	_ = frame
	arm_rotation := f32(math.PI * 0.5) if state.verify_mode else state.angle

	if !framework.begin_world_pass(target, state.camera, framework.Color{20, 24, 34, 255}) {
		return false
	}

	// 1. Four atlas regions drawn adjacently without changing materials.
	for i in 0 ..< 4 {
		if !framework.draw_sprite(
			target,
			{
				region    = state.quad_regions[i],
				transform = {position = {16 + f32(i) * 20, 16}, scale = {1, 1}},
				tint      = framework.WHITE,
			},
		) {
			return false
		}
	}

	// 2. Scaled (2x) and rotated (90 deg CCW in verify mode) asymmetric sprite around pivot {4, 4}.
	// At anchor {140, 24}, local x=[-8, +24], y=[-8, +8] rotates CCW 90 deg to:
	//   world x in [132, 148], world y in [16, 48] (Y-up)
	// Cyan base spans y in [16, 32], orange tip spans y in [32, 48].
	if !framework.draw_sprite(
		target,
		{
			region    = state.arm_region,
			transform = {position = {140, 24}, scale = {2, 2}, rotation = arm_rotation},
			tint      = framework.WHITE,
		},
	) {
		return false
	}

	// 3. Overlapping transparent sprites verifying submission order:
	// Left pair (16, 64): Red opaque underneath, Blue 75% (a=192) on top -> ~(63, 0, 192).
	// Right pair (48, 64): Blue opaque underneath, Red 75% (a=192) on top -> ~(192, 0, 63).
	if !framework.draw_sprite(target, {region = state.quad_regions[0], transform = {position = {16, 64}}, tint = framework.WHITE}) ||
	   !framework.draw_sprite(target, {region = state.quad_regions[2], transform = {position = {16, 64}}, tint = {255, 255, 255, 192}}) ||
	   !framework.draw_sprite(target, {region = state.quad_regions[2], transform = {position = {48, 64}}, tint = framework.WHITE}) ||
	   !framework.draw_sprite(target, {region = state.quad_regions[0], transform = {position = {48, 64}}, tint = {255, 255, 255, 192}}) {
		return false
	}

	// 4. Nested offscreen render target pass inside the world pass.
	// Clear to transparent {0, 0, 0, 0} and draw:
	//   - Left half (0..32): 50% alpha white (tests halo-free premultiplied composite over white)
	//   - Right half (32..64): opaque magenta (tests nested target sampling & restoration)
	if !framework.begin_target_pass(target, state.offscreen, framework.TRANSPARENT) {
		return false
	}
	if !framework.draw_solid_rect(target, {0, 0, 32, 64}, {255, 255, 255, 128}, state.white_region) ||
	   !framework.draw_solid_rect(target, {32, 0, 32, 64}, {255, 0, 255, 255}, state.white_region) {
		return false
	}
	// Closing target pass must restore platform.canvas (in .Canvas mode) or window backbuffer (.Direct).
	if !framework.end_target_pass(target) {
		return false
	}

	// Draw a solid white backdrop at (16, 100, 32, 32) and composite the premultiplied
	// offscreen target right on top so its left half (50% white) sits over white.
	if !framework.draw_solid_rect(target, {16, 100, 32, 32}, framework.WHITE, state.white_region) ||
	   !framework.draw_sprite(
			   target,
			   {
				   region    = framework.sprite_region(state.offscreen, {0, 0, 64, 64}),
				   transform = {position = {16, 100}, scale = {1, 1}},
				   tint      = framework.WHITE,
			   },
		   ) {
		return false
	}

	// Post-restore world draw: yellow 12x12 block at (100, 100). If end_target_pass
	// mistakenly reset SDL target to nil instead of platform.canvas, this draw would
	// be overwritten by end_world_pass compositing platform.canvas!
	if !framework.draw_solid_rect(target, {100, 100, 12, 12}, {255, 255, 0, 255}, state.white_region) {
		return false
	}

	// 1-logical-pixel vertical green bar at logical x=200 (expands to 3 physical pixels in 3x .Canvas).
	if !framework.draw_solid_rect(target, {200, 20, 1, 60}, {0, 255, 0, 255}, state.white_region) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	// 5. Native-resolution screen/UI pass coexisting with the .Canvas world pass in one frame.
	vp := framework.draw_viewport(target)
	native_bar_x := i32(math.floor(vp.rect.x + 230 * vp.scale))
	native_bar_y := i32(math.floor(vp.rect.y + (f32(LOGICAL_H) - 80) * vp.scale))
	native_bar_h := i32(math.floor(60 * vp.scale))

	if !framework.begin_screen_pass(target, .Native_Pixels) {
		return false
	}

	// Strictly 1-physical-pixel vertical white bar directly on the native window backbuffer.
	if !framework.draw_rect(
		target,
		{f32(native_bar_x), f32(native_bar_y), 1, f32(native_bar_h)},
		framework.WHITE,
	) {
		return false
	}
	if !framework.end_screen_pass(target) {
		return false
	}

	// Logical-viewport UI overlay text aligned to playable bounds.
	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	if !state.verify_mode {
		mode_str := "Canvas" if framework.host_render_mode(host) == .Canvas else "Direct"
		label := fmt.tprintf("M2 Presentation (%s)  M:Mode I:Int S:Snap F3:Stats F11:FS Esc:Quit", mode_str)
		if !framework.draw_debug_text(target, {8, 166}, label, {220, 230, 245, 255}) {
			return false
		}
	}
	if !framework.end_screen_pass(target) {
		return false
	}

	if state.verify_mode && (state.stage == .Canvas_Scene || state.stage == .Direct_Scene) {
		is_direct := state.stage == .Direct_Scene
		if is_direct && framework.host_render_mode(host) != .Direct {
			return true
		}

		pixels, w, h, read_ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !read_ok {
			state.verify_failed = true
			return false
		}

		mode_tag := "Direct" if is_direct else "Canvas"
		lx :: proc(vp: framework.Presentation_Viewport, x: f32) -> i32 {
			return i32(math.floor(vp.rect.x + x * vp.scale))
		}
		ly :: proc(vp: framework.Presentation_Viewport, y: f32) -> i32 {
			return i32(math.floor(vp.rect.y + (f32(LOGICAL_H) - y) * vp.scale))
		}

		ok := true
		// Atlas quadrants
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 24), ly(vp, 24), {255, 0, 0}, 2, fmt.tprintf("%s Atlas Q0 red", mode_tag))
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 44), ly(vp, 24), {0, 255, 0}, 2, fmt.tprintf("%s Atlas Q1 green", mode_tag))
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 64), ly(vp, 24), {0, 0, 255}, 2, fmt.tprintf("%s Atlas Q2 blue", mode_tag))
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 84), ly(vp, 24), {255, 255, 255}, 2, fmt.tprintf("%s Atlas Q3 white", mode_tag))

		// Pivoted + scaled + rotated arm around (140, 24)
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 140), ly(vp, 24), {0, 220, 220}, 3, fmt.tprintf("%s Rotated arm cyan pivot", mode_tag))
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 140), ly(vp, 40), {255, 160, 0}, 3, fmt.tprintf("%s Rotated arm orange tip", mode_tag))
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 156), ly(vp, 24), {20, 24, 34}, 3, fmt.tprintf("%s Unrotated arm location empty", mode_tag))

		// Transparency submission order (Red->Blue75 vs Blue->Red75)
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 24), ly(vp, 72), {63, 0, 192}, 4, fmt.tprintf("%s Order: red under blue75", mode_tag))
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 56), ly(vp, 72), {192, 0, 63}, 4, fmt.tprintf("%s Order: blue under red75", mode_tag))

		// Premultiplied offscreen target over white backdrop: MUST be pure white (255,255,255), NOT darkened gray!
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 28), ly(vp, 116), {255, 255, 255}, 2, fmt.tprintf("%s Premultiplied offscreen halo-free white", mode_tag))

		// Offscreen target magenta right half sampled into world pass
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 64), ly(vp, 116), {255, 0, 255}, 2, fmt.tprintf("%s Sampled offscreen magenta", mode_tag))

		// Yellow block drawn AFTER end_target_pass proves active world target was restored cleanly
		ok = ok && expect_pixel(pixels, w, h, lx(vp, 106), ly(vp, 106), {255, 255, 0}, 2, fmt.tprintf("%s Post-target-restore world draw", mode_tag))

		// Coexistence proof (scale >= 2):
		//   1) World pass 1-logical-px bar at x=200 covers floor(vp.scale) physical pixels in .Canvas mode.
		world_bar_x := lx(vp, 200)
		bar_mid_y := ly(vp, 40)
		bar_span := i32(math.floor(vp.scale))
		if !is_direct && bar_span >= 2 {
			ok = ok && expect_pixel(pixels, w, h, world_bar_x, bar_mid_y, {0, 255, 0}, 2, "Canvas world bar left px")
			ok = ok && expect_pixel(pixels, w, h, world_bar_x + bar_span - 1, bar_mid_y, {0, 255, 0}, 2, "Canvas world bar right px")
			ok = ok && expect_pixel(pixels, w, h, world_bar_x + bar_span, bar_mid_y, {20, 24, 34}, 2, "Canvas world bar outside")
		}
		//   2) Native screen pass bar is strictly 1 physical pixel wide in BOTH .Canvas and .Direct!
		ok = ok && expect_pixel(pixels, w, h, native_bar_x - 1, bar_mid_y, {20, 24, 34}, 2, fmt.tprintf("%s Native UI left neighbor", mode_tag))
		ok = ok && expect_pixel(pixels, w, h, native_bar_x, bar_mid_y, {255, 255, 255}, 2, fmt.tprintf("%s Native UI 1px bar", mode_tag))
		ok = ok && expect_pixel(pixels, w, h, native_bar_x + 1, bar_mid_y, {20, 24, 34}, 2, fmt.tprintf("%s Native UI right neighbor", mode_tag))

		if !ok {
			state.verify_failed = true
			return false
		}

		if !is_direct {
			state.stage = .Direct_Scene
		} else {
			state.verify_passed = true
			state.stage = .Done
			framework.request_quit(host)
		}
	}

	return true
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	if framework.texture_handle_valid(state.offscreen) {
		_ = framework.destroy_texture(host, state.offscreen)
		state.offscreen = {}
	}
	if framework.texture_handle_valid(state.atlas) {
		_ = framework.destroy_texture(host, state.atlas)
		state.atlas = {}
	}
	if state.verify_mode && state.verify_passed {
		fmt.println("M2 presentation acceptance checks passed.")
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
		{framework.Action_Id(Action.Toggle_Mode), .Key_M},
		{framework.Action_Id(Action.Toggle_Integer), .Key_I},
		{framework.Action_Id(Action.Toggle_Snap), .Key_S},
		{framework.Action_Id(Action.Toggle_Fullscreen), .Key_F11},
		{framework.Action_Id(Action.Zoom_In), .Key_Equals},
		{framework.Action_Id(Action.Zoom_Out), .Key_Minus},
		{framework.Action_Id(Action.Rotate_Left), .Key_Q},
		{framework.Action_Id(Action.Rotate_Right), .Key_E},
		{framework.Action_Id(Action.Reset_Camera), .Key_R},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State) {
		init     = init,
		update   = update,
		draw     = draw,
		shutdown = shutdown,
	}

	config := framework.Run_Config {
		title          = "MonOdin - M2 Presentation Acceptance",
		width          = WINDOW_W,
		height         = WINDOW_H,
		logical_width  = LOGICAL_W,
		logical_height = LOGICAL_H,
		render_mode    = .Canvas,
		integer_scale  = true,
		default_filter = .Nearest,
		hidden         = g_verify_mode,
		tick_hz        = 60,
		action_count   = len(Action),
		bindings       = bindings[:],
	}

	if !framework.run(game, config) {
		os.exit(1)
	}
}
