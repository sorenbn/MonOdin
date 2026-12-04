package main

import "../../../framework"
import "core:fmt"
import "core:os"
import "core:path/filepath"

// Example 07: Custom HLSL Shaders & Materials
// Demonstrates create_shader (validated 16-byte HLSL cbuffer layout), create_material,
// per-frame set_material_params, toggling materials, and F5 live shader hot-reload.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Toggle_Shader,
	Reload_Shader,
	Quit,
}

// Matches `cbuffer Wave_Params : register(b0, space3)` in wave.hlsl byte-for-byte.
Wave_Params :: struct {
	tint: [4]f32,
	wave: [4]f32, // {time, frequency, amplitude, glow}
}

State :: struct {
	camera:         framework.Camera,
	checker_tex:    framework.Texture_Handle,
	shader:         framework.Shader_Handle,
	material:       framework.Material_Handle,
	shader_enabled: bool,
	time:           f32,
}

resolve_local :: proc(host: ^framework.Host, rel: string) -> string {
	if p, err := filepath.join({"examples", "basics", "07_shaders_and_materials", rel}, context.temp_allocator); err == nil && os.is_file(p) {
		return p
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if p, err := filepath.join({base, "..", "..", "examples", "basics", "07_shaders_and_materials", rel}, context.temp_allocator); err == nil && os.is_file(p) {
			return p
		}
	}
	return rel
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.shader_enabled = true

	// Build a crisp 64x64 procedural gradient+checker texture.
	pixels: [64 * 64]framework.Color
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			tile := ((x / 8) + (y / 8)) % 2 == 0
			r := u8(60 + x * 3)
			g := u8(120 + y * 2)
			b := u8(230)
			if !tile {
				r /= 2
				g /= 2
				b /= 2
			}
			pixels[y * 64 + x] = {r, g, b, 255}
		}
	}
	tex, ok_t := framework.create_texture_rgba(host, 64, 64, pixels[:], .Linear, .Alpha, .Application)
	if !ok_t {
		return false
	}
	state.checker_tex = tex

	// Compile wave.hlsl at startup and watch for live edits in Debug builds.
	sh, ok_s := framework.create_shader(
		host,
		{
			name           = "wave_demo",
			source_path    = resolve_local(host, "wave.hlsl"),
			entrypoint     = "main",
			uniform_type   = typeid_of(Wave_Params),
			extra_textures = 0,
			watch          = true,
		},
	)
	if !ok_s {
		return false
	}
	state.shader = sh

	mat, ok_m := framework.create_material(host, {shader = sh})
	if !ok_m {
		return false
	}
	state.material = mat
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Shader)) {
		state.shader_enabled = !state.shader_enabled
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reload_Shader)) {
		_ = framework.reload_shader_now(host, state.shader)
	}

	state.time += tick.dt
	params := Wave_Params{
		tint = {1.0, 0.96, 1.0, 1.0},
		wave = {state.time, 14.0, 0.045, 0.85},
	}
	_ = framework.set_material_params(host, state.material, &params)
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, {18, 22, 32, 255}) {
		return false
	}

	// Left: raw sprite with default pipeline.
	_ = framework.draw_sprite(target, {
		region    = framework.sprite_region(state.checker_tex, pivot = {32, 32}),
		transform = {position = {190, 185}, scale = {2.6, 2.6}},
		tint      = framework.WHITE,
	})

	// Right: same texture rendered with custom HLSL material.
	_ = framework.draw_sprite(target, {
		region    = framework.sprite_region(state.checker_tex, pivot = {32, 32}),
		transform = {position = {450, 185}, scale = {2.6, 2.6}},
		tint      = framework.WHITE,
		material  = state.material if state.shader_enabled else {},
	})

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	_ = framework.draw_text(target, font, {16, 12}, "07 SHADERS & MATERIALS", {scale = 1.5, color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, 30}, "Space: Toggle Material | F5: Reload wave.hlsl (edits auto-reload in Debug) | Esc: Quit", {color = {180, 192, 210, 255}})
	_ = framework.draw_text(target, font, {190, 290}, "Default Sprite Shader", {color = {180, 192, 210, 255}, align = .Center})
	sh_info, _ := framework.shader_info(host, state.shader)
	_ = framework.draw_text(target, font, {450, 290}, fmt.tprintf("Custom HLSL (rev %d, on=%v)", sh_info.revision, state.shader_enabled), {color = {152, 195, 121, 255}, align = .Center})
	if !framework.end_screen_pass(target) {
		return false
	}

	return framework.draw_reload_error_banner(target, host)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = framework.destroy_material(host, state.material)
	_ = framework.destroy_shader(host, state.shader)
	_ = framework.destroy_texture(host, state.checker_tex)
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Toggle_Shader), .Key_Space},
		{framework.Action_Id(Action.Reload_Shader), .Key_F5},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 07 - Shaders & Materials",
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
