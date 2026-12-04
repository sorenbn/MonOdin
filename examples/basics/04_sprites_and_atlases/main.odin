package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"

// Example 04: Sprites, Atlases & Asset Scopes
// Demonstrates loading an .atlas sheet + procedural RGBA texture, pivots, scaling,
// clockwise rotation, horizontal/vertical flips, tinting, and World-scope reset.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Toggle_Flip,
	Reset_World_Assets,
	Quit,
}

State :: struct {
	camera:        framework.Camera,
	atlas:         framework.Atlas_Handle,
	paddle_region: framework.Region_Handle,
	brick_region:  framework.Region_Handle,
	ball_region:   framework.Region_Handle,
	world_checker: framework.Texture_Handle,
	flip_x:        bool,
	reset_count:   int,
	time:          f32,
}

resolve_local :: proc(host: ^framework.Host, rel: string) -> string {
	if p, err := filepath.join({"examples", "basics", "04_sprites_and_atlases", rel}, context.temp_allocator); err == nil && os.is_file(p) {
		return p
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if p, err := filepath.join({base, "..", "..", "examples", "basics", "04_sprites_and_atlases", rel}, context.temp_allocator); err == nil && os.is_file(p) {
			return p
		}
	}
	return rel
}

create_world_checker :: proc(host: ^framework.Host) -> (framework.Texture_Handle, bool) {
	pixels: [16 * 16]framework.Color
	for y in 0 ..< 16 {
		for x in 0 ..< 16 {
			dark := ((x / 4) + (y / 4)) % 2 == 0
			pixels[y * 16 + x] = {56, 189, 248, 255} if dark else {30, 58, 92, 255}
		}
	}
	return framework.create_texture_rgba(host, 16, 16, pixels[:], .Nearest, .Alpha, .World)
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})

	atlas, ok := framework.load_atlas(host, resolve_local(host, "assets/brick_breaker.atlas"), {scope = .Application, watch = true})
	if !ok {
		return false
	}
	state.atlas = atlas
	state.paddle_region, _ = framework.atlas_find_region(host, atlas, "paddle")
	state.brick_region, _ = framework.atlas_find_region(host, atlas, "brick")
	state.ball_region, _ = framework.atlas_find_region(host, atlas, "ball_0")

	tex, ok_t := create_world_checker(host)
	if !ok_t {
		return false
	}
	state.world_checker = tex
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Flip)) {
		state.flip_x = !state.flip_x
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset_World_Assets)) {
		// Releasing World-scoped assets leaves the Application-scoped atlas untouched.
		framework.release_world_assets(host)
		if tex, ok := create_world_checker(host); ok {
			state.world_checker = tex
			state.reset_count += 1
		}
	}
	state.time += tick.dt
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	paddle_sp, _ := framework.atlas_region_sprite(host, state.paddle_region)
	brick_sp, _ := framework.atlas_region_sprite(host, state.brick_region)
	ball_sp, _ := framework.atlas_region_sprite(host, state.ball_region)

	if !framework.begin_world_pass(target, state.camera, {18, 22, 32, 255}) {
		return false
	}

	flip: framework.Flip
	if state.flip_x {
		flip += {.Horizontal}
	}

	// 1. Rotating centered-pivot sprite from .atlas.
	_ = framework.draw_sprite(target, {
		region    = paddle_sp,
		transform = {position = {130, 175}, scale = {2, 2}, rotation = state.time * 1.4},
		tint      = {97, 175, 239, 255},
		flip      = flip,
	})

	// 2. Tinted + scaled brick row sharing the same atlas (1 GPU batch!).
	tints := [?]framework.Color{{248, 113, 113, 255}, {251, 191, 36, 255}, {52, 211, 153, 255}, {198, 120, 221, 255}}
	for col, i in tints {
		s := f32(1.4) + math.sin(state.time * 3 + f32(i)) * 0.25
		_ = framework.draw_sprite(target, {
			region    = brick_sp,
			transform = {position = {280 + f32(i) * 58, 175}, scale = {s, s}},
			tint      = col,
			flip      = flip,
		})
	}

	// 3. Ball sprite orbiting its center.
	_ = framework.draw_sprite(target, {
		region    = ball_sp,
		transform = {position = {130 + math.cos(state.time * 2) * 55, 175 + math.sin(state.time * 2) * 55}, scale = {2.5, 2.5}},
		tint      = framework.WHITE,
	})

	// 4. Procedural World-scoped texture (rebuilt on R).
	_ = framework.draw_sprite(target, {
		region    = framework.sprite_region(state.world_checker, pivot = {8, 8}),
		transform = {position = {560, 175}, scale = {3.5, 3.5}, rotation = -state.time * 0.8},
		tint      = framework.WHITE,
		flip      = flip,
	})

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	_ = framework.draw_text(target, font, {16, 12}, "04 SPRITES, ATLASES & SCOPES", {scale = 1.5, color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, 30}, "Space: Toggle Horizontal Flip | R: Release & Recreate World-Scoped Texture | Esc: Quit", {color = {180, 192, 210, 255}})
	_ = framework.draw_text(target, font, {130, 255}, "Atlas + Rotation", {color = {152, 195, 121, 255}, align = .Center})
	_ = framework.draw_text(target, font, {368, 255}, "Same Atlas (Batched Tints)", {color = {152, 195, 121, 255}, align = .Center})
	_ = framework.draw_text(target, font, {560, 255}, fmt.tprintf("World Scope (r%d)", state.reset_count), {color = {229, 192, 123, 255}, align = .Center})
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = framework.destroy_atlas(host, state.atlas)
	framework.release_world_assets(host)
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Toggle_Flip), .Key_Space},
		{framework.Action_Id(Action.Reset_World_Assets), .Key_R},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 04 - Sprites & Atlases",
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
