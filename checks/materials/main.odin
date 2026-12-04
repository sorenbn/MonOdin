// M3 acceptance check (outside the framework implementation).
// Verifies Milestone 3 materials and live shader recompilation:
//   - HLSL 16-byte cbuffer straddling validation against Odin parameter structs
//   - Companion dxil.dll validation alongside dxc.exe
//   - Two independent fog material instances with standalone texture + noise t1/s1
//   - Ordinary atlas sprites drawn cleanly without custom materials
//   - Live async hidden DXC reload (CREATE_NO_WINDOW) for shader and #include edits
//   - DXC -O3 unused trailing uniform tolerance during live edits
//   - Syntax errors & incompatible binding/type changes preserve live materials with diagnostics
//   - Superseded compile results cannot overwrite newer working shaders
//
// Run interactively (`.\scripts\run.ps1 -Target Materials`) and edit assets/shaders/fog.hlsl
// or assets/shaders/sprite_common.hlsl while running, or pass `--verify` for automated checks.

package main

import "../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"
import "core:strings"

LOGICAL_W :: 640
LOGICAL_H :: 360
WINDOW_W :: 1280
WINDOW_H :: 720

// Matches assets/shaders/fog.hlsl cbuffer Fog_Params (48 bytes, 16-byte aligned).
Fog_Params :: struct {
	tint:    [4]f32, // Offset 0:  rgba fog tint
	motion:  [4]f32, // Offset 16: xy scroll velocity, z time, w UV warp amplitude
	shaping: [4]f32, // Offset 32: x tiling scale, y density, z edge softness, w reserved
}

// Invalid Odin parameter structs used solely by M3 layout validation checks.
Bad_Straddle_F32_Vec4 :: struct {
	a: f32,
	b: [4]f32, // Offset 4 in Odin vs offset 16 in HLSL cbuffer!
}

Bad_Straddle_Vec2_Vec3 :: struct {
	a: [2]f32,
	b: [3]f32, // Offset 8 in Odin vs offset 16 in HLSL cbuffer!
}

Good_Packed_Struct :: struct {
	a: f32,
	b: [3]f32, // Offset 4 -> fits in register 0 (4 + 12 = 16).
	c: [2]f32, // Offset 16 -> register 1 low half.
	d: [2]f32, // Offset 24 -> register 1 high half.
	e: [4]f32, // Offset 32 -> register 2.
}

Action :: enum {
	Reload_Now,
	Toggle_Diagnostics,
	Quit,
}

Verify_Step :: enum {
	Initial_Render,
	Wait_Include_Edit,
	Wait_Unused_Trailing,
	Wait_Syntax_Error,
	Wait_Incompatible_Binding,
	Wait_Incompatible_Type,
	Wait_Superseded_Race,
	Done,
}

State :: struct {
	verify_mode:        bool,
	step:               Verify_Step,
	step_frames:        int,
	expected_revision:  u32,
	temp_dir:           string,
	temp_fog_path:      string,
	temp_inc_path:      string,
	temp_bad_dxc_dir:   string,
	temp_bad_dxc_exe:   string,

	atlas_tex:          framework.Texture_Handle,
	atlas_regions:      [4]framework.Sprite_Region,
	fog_surface_tex:    framework.Texture_Handle,
	noise_tex:          framework.Texture_Handle,

	fog_shader:         framework.Shader_Handle,
	fog_left_mat:       framework.Material_Handle,
	fog_right_mat:      framework.Material_Handle,

	elapsed:          f32,
	show_diagnostics: bool,
	verify_passed:    bool,
}

// Create a 64x64 4-quadrant test sprite atlas (red, green, blue, white).
create_atlas_texture :: proc(host: ^framework.Host) -> (framework.Texture_Handle, [4]framework.Sprite_Region, bool) {
	pixels: [64 * 64]framework.Color
	colors := [4]framework.Color{
		{235, 64, 64, 255},
		{64, 220, 108, 255},
		{64, 132, 245, 255},
		{245, 245, 245, 255},
	}

	for q in 0 ..< 4 {
		qx := (q % 2) * 32
		qy := (q / 2) * 32
		for y in 0 ..< 32 {
			for x in 0 ..< 32 {
				pixels[(qy + y) * 64 + (qx + x)] = colors[q]
			}
		}
	}

	tex, ok := framework.create_texture_rgba(host, 64, 64, pixels[:], .Nearest)
	if !ok {
		return {}, {}, false
	}

	regions: [4]framework.Sprite_Region
	for q in 0 ..< 4 {
		regions[q] = framework.sprite_region(tex, {f32((q % 2) * 32), f32((q / 2) * 32), 32, 32})
	}
	return tex, regions, true
}

// Create a standalone 64x64 opaque white fog surface texture (full [0, 1] UVs).
create_fog_surface_texture :: proc(host: ^framework.Host) -> (framework.Texture_Handle, bool) {
	pixels: [64 * 64]framework.Color
	for &p in pixels {
		p = framework.WHITE
	}

	return framework.create_texture_rgba(host, 64, 64, pixels[:], .Linear, .Alpha)
}

// Create a standalone tileable 64x64 smooth procedural noise texture for t1/s1 sampling.
create_noise_texture :: proc(host: ^framework.Host) -> (framework.Texture_Handle, bool) {
	pixels: [64 * 64]framework.Color
	TAU :: f32(math.TAU)

	for y in 0 ..< 64 {
		v := f32(y) / 64.0
		for x in 0 ..< 64 {
			u := f32(x) / 64.0
			// Periodic trigonometric noise guarantees seamless tiling under Repeat addressing.
			n1 := 0.5 + 0.25 * math.sin(u * TAU * 2.0 + math.cos(v * TAU * 2.0)) +
				0.25 * math.cos(v * TAU * 3.0 - math.sin(u * TAU * 2.0))
			n2 := 0.5 + 0.25 * math.cos((u + v) * TAU * 2.0) +
				0.25 * math.sin((u - v) * TAU * 3.0)
			r := u8(clamp(n1 * 255.0, 0, 255))
			g := u8(clamp(n2 * 255.0, 0, 255))
			b := u8(clamp((n1 * 0.5 + n2 * 0.5) * 255.0, 0, 255))
			pixels[y * 64 + x] = {r, g, b, 255}
		}
	}

	return framework.create_texture_rgba(host, 64, 64, pixels[:], .Linear, .None)
}

// M3 acceptance check: verify HLSL cbuffer 16-byte register straddling detection
// and companion dxil.dll validation.
verify_static_validators :: proc(state: ^State, host: ^framework.Host) -> bool {
	// 1. Bad_Straddle_F32_Vec4 must fail layout validation (offset 4 vs 16).
	_, err1, ok1 := framework.validate_uniform_struct(Bad_Straddle_F32_Vec4, context.temp_allocator)
	if ok1 || !strings.contains(err1, "offset 4") || !strings.contains(err1, "offset 16") {
		fmt.eprintf("FAIL: Bad_Straddle_F32_Vec4 should have failed with offset 4 vs 16 (ok=%v err=%s)\n", ok1, err1)
		return false
	}

	// 2. Bad_Straddle_Vec2_Vec3 must fail layout validation (offset 8 vs 16).
	_, err2, ok2 := framework.validate_uniform_struct(Bad_Straddle_Vec2_Vec3, context.temp_allocator)
	if ok2 || !strings.contains(err2, "offset 8") || !strings.contains(err2, "offset 16") {
		fmt.eprintf("FAIL: Bad_Straddle_Vec2_Vec3 should have failed with offset 8 vs 16 (ok=%v err=%s)\n", ok2, err2)
		return false
	}

	// 3. Good_Packed_Struct must pass layout validation.
	good_layout, err3, ok3 := framework.validate_uniform_struct(Good_Packed_Struct, context.temp_allocator)
	defer framework.uniform_layout_destroy(&good_layout)
	if !ok3 {
		fmt.eprintf("FAIL: Good_Packed_Struct unexpectedly rejected: %s\n", err3)
		return false
	}

	// 4. create_shader must reject a straddling struct before touching DXC/GPU.
	if _, created := framework.create_shader(host, {
		name         = "bad_layout_check",
		source_path  = state.temp_fog_path,
		uniform_type = Bad_Straddle_F32_Vec4,
	}); created {
		fmt.eprintln("FAIL: create_shader unexpectedly accepted Bad_Straddle_F32_Vec4.")
		return false
	}

	// 5. Missing dxil.dll beside dxc.exe must fail with an actionable dxil.dll diagnostic.
	dxil_err, dxil_ok := framework.validate_dxc_path(state.temp_bad_dxc_exe, context.temp_allocator)
	if dxil_ok || !strings.contains(dxil_err, "dxil.dll") {
		fmt.eprintf("FAIL: Missing dxil.dll check failed (ok=%v err=%s)\n", dxil_ok, dxil_err)
		return false
	}

	// Also verify reload_shader_now with missing dxil.dll reports diagnostic without crashing.
	framework.set_shader_compiler_path(host, state.temp_bad_dxc_exe)
	defer framework.set_shader_compiler_path(host, "")

	if _, created := framework.create_shader(host, {
		name         = "missing_dxil_check",
		source_path  = state.temp_fog_path,
		uniform_type = Fog_Params,
	}); created {
		fmt.eprintln("FAIL: create_shader unexpectedly succeeded without dxil.dll.")
		return false
	}

	// Verify precompiled DXIL loads without requiring DXC or dxil.dll (release workflow).
	precompiled_fog := "build/debug/shaders/fog.dxil"
	if !os.is_file(precompiled_fog) {
		base := framework.host_base_path(host)
		if len(base) > 0 {
			if joined, err := filepath.join({base, "shaders", "fog.dxil"}, context.temp_allocator); err == nil {
				precompiled_fog = joined
			}
		}
	}
	if os.is_file(precompiled_fog) {
		pre_sh, pre_ok := framework.create_shader(host, {
			name           = "precompiled_fog_check",
			dxil_path      = precompiled_fog,
			uniform_type   = Fog_Params,
			extra_textures = 1,
		})
		if !pre_ok {
			fmt.eprintln("FAIL: create_shader failed to load precompiled fog.dxil without DXC.")
			return false
		}
		_ = framework.destroy_shader(host, pre_sh)
	}

	return true
}

write_text_file :: proc(path: string, content: string) -> bool {
	return os.write_entire_file(path, transmute([]u8)content) == nil
}

// Create isolated temporary shader & include files for automated M3 reload verification
// so repository assets are never mutated during --verify runs.
setup_verify_scratch_files :: proc(state: ^State, alloc: ^framework.Game_Allocators) -> bool {
	tmp_base, tmp_err := os.temp_dir(context.temp_allocator)
	if tmp_err != nil || len(tmp_base) == 0 {
		return false
	}

	pid := os.get_pid()
	dir := fmt.aprintf("%s\\monodin_m3_verify_%d", tmp_base, pid, allocator = alloc.persistent_allocator)
	_ = os.make_directory(dir)

	bad_dxc_dir := fmt.aprintf("%s\\no_dxil", dir, allocator = alloc.persistent_allocator)
	_ = os.make_directory(bad_dxc_dir)
	bad_dxc_exe := fmt.aprintf("%s\\dxc.exe", bad_dxc_dir, allocator = alloc.persistent_allocator)
	if !write_text_file(bad_dxc_exe, "placeholder") {
		return false
	}

	inc_path := fmt.aprintf("%s\\fog_inc.hlsl", dir, allocator = alloc.persistent_allocator)
	fog_path := fmt.aprintf("%s\\fog_live.hlsl", dir, allocator = alloc.persistent_allocator)

	inc_src := `Texture2D sprite_texture : register(t0, space2);
SamplerState sprite_sampler : register(s0, space2);
struct Fragment_Input { float4 color : TEXCOORD0; float2 uv : TEXCOORD1; };
float3 tint_boost(float3 c) { return c; }
`
	fog_src := `#include "fog_inc.hlsl"
Texture2D noise_texture : register(t1, space2);
SamplerState noise_sampler : register(s1, space2);
cbuffer Fog_Params : register(b0, space3)
{
    float4 tint;
    float4 motion;
    float4 shaping;
};
float4 main(Fragment_Input input) : SV_Target0
{
    float4 n = noise_texture.Sample(noise_sampler, input.uv * max(shaping.x, 1.0) + motion.xy * motion.z);
    float4 base_col = sprite_texture.Sample(sprite_sampler, saturate(input.uv + (n.rg - 0.5) * motion.w));
    float3 rgb = tint_boost(base_col.rgb * input.color.rgb * tint.rgb);
    return float4(rgb, saturate(tint.a * max(shaping.y, 0.5)));
}
`
	if !write_text_file(inc_path, inc_src) || !write_text_file(fog_path, fog_src) {
		return false
	}

	state.temp_dir = dir
	state.temp_inc_path = inc_path
	state.temp_fog_path = fog_path
	state.temp_bad_dxc_dir = bad_dxc_dir
	state.temp_bad_dxc_exe = bad_dxc_exe
	return true
}

cleanup_verify_scratch_files :: proc(state: ^State, alloc: ^framework.Game_Allocators) {
	if len(state.temp_fog_path) > 0 {
		_ = os.remove(state.temp_fog_path)
		delete(state.temp_fog_path, alloc.persistent_allocator)
	}
	if len(state.temp_inc_path) > 0 {
		_ = os.remove(state.temp_inc_path)
		delete(state.temp_inc_path, alloc.persistent_allocator)
	}
	if len(state.temp_bad_dxc_exe) > 0 {
		_ = os.remove(state.temp_bad_dxc_exe)
		delete(state.temp_bad_dxc_exe, alloc.persistent_allocator)
	}
	if len(state.temp_bad_dxc_dir) > 0 {
		_ = os.remove(state.temp_bad_dxc_dir)
		delete(state.temp_bad_dxc_dir, alloc.persistent_allocator)
	}
	if len(state.temp_dir) > 0 {
		_ = os.remove(state.temp_dir)
		delete(state.temp_dir, alloc.persistent_allocator)
	}
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.verify_mode = g_verify_mode
	alloc := framework.host_allocators(host)

	if state.verify_mode {
		if !setup_verify_scratch_files(state, alloc) {
			fmt.eprintln("Failed to prepare temporary M3 shader verification files.")
			return false
		}
		if !verify_static_validators(state, host) {
			return false
		}
	}

	atlas, regions, atlas_ok := create_atlas_texture(host)
	if !atlas_ok {
		return false
	}
	state.atlas_tex = atlas
	state.atlas_regions = regions

	fog_surface, surf_ok := create_fog_surface_texture(host)
	if !surf_ok {
		return false
	}
	state.fog_surface_tex = fog_surface

	noise, noise_ok := create_noise_texture(host)
	if !noise_ok {
		return false
	}
	state.noise_tex = noise

	source_path := state.temp_fog_path
	dxil_path := ""
	if !state.verify_mode {
		// Locate examples/games/brick_breaker/assets/shaders/fog.hlsl from either the working directory or relative to build/<cfg>/.
		candidate := "examples/games/brick_breaker/assets/shaders/fog.hlsl"
		if !os.is_file(candidate) {
			base := framework.host_base_path(host)
			if len(base) > 0 {
				if joined, err := filepath.join({base, "..", "..", "assets", "shaders", "fog.hlsl"}, context.temp_allocator); err == nil && os.is_file(joined) {
					candidate = joined
				}
			}
		}
		abs_src, _ := filepath.clean(candidate, context.temp_allocator)
		source_path = abs_src
	}

	shader, shader_ok := framework.create_shader(
		host,
		{
			name           = "fog",
			source_path    = source_path,
			dxil_path      = dxil_path,
			entrypoint     = "main",
			uniform_type   = Fog_Params,
			extra_textures = 1,
			watch          = true,
		},
	)
	if !shader_ok {
		return false
	}
	state.fog_shader = shader

	extra := [1]framework.Material_Texture_Binding{
		{texture = state.noise_tex, filter = .Linear, address = .Repeat},
	}

	left_mat, left_ok := framework.create_material(
		host,
		{
			shader          = state.fog_shader,
			primary_texture = state.fog_surface_tex,
			extra_textures  = extra[:],
		},
	)
	if !left_ok {
		return false
	}
	state.fog_left_mat = left_mat

	right_mat, right_ok := framework.create_material(
		host,
		{
			shader          = state.fog_shader,
			primary_texture = state.fog_surface_tex,
			extra_textures  = extra[:],
		},
	)
	if !right_ok {
		return false
	}
	state.fog_right_mat = right_mat

	return update_fog_uniforms(state, host)
}

update_fog_uniforms :: proc(state: ^State, host: ^framework.Host) -> bool {
	left_params := Fog_Params {
		tint    = {0.10, 0.90, 1.00, 1.0}, // Cyan fog instance
		motion  = {0.12, 0.05, state.elapsed, 0.04},
		shaping = {2.0, 1.15, 0.0 if state.verify_mode else 0.35, 0},
	}
	right_params := Fog_Params {
		tint    = {1.00, 0.60, 0.10, 1.0}, // Amber fog instance
		motion  = {-0.08, 0.14, state.elapsed, 0.07},
		shaping = {3.2, 1.15, 0.0 if state.verify_mode else 0.35, 0},
	}

	return(
		framework.set_material_params(host, state.fog_left_mat, &left_params) &&
		framework.set_material_params(host, state.fog_right_mat, &right_params) \
	)
}

sample_rgb :: proc(pixels: []framework.Color, w, h, x, y: i32) -> [3]u8 {
	px := pixels[int(y) * int(w) + int(x)]
	return {px[0], px[1], px[2]}
}

check_rgb_close :: proc(
	actual: [3]u8,
	expected: [3]u8,
	tol: int,
	label: string,
) -> bool {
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
			_ = framework.reload_shader_now(host, state.fog_shader)
		}
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Diagnostics)) {
			state.show_diagnostics = !state.show_diagnostics
		}
		state.elapsed += tick.dt
		return update_fog_uniforms(state, host)
	}

	if state.step == .Done {
		framework.request_quit(host)
		return true
	}

	return update_fog_uniforms(state, host)
}

// Drive the multi-stage async live-reload verification state machine from draw
// (after capturing and verifying each stage's rendered backbuffer pixels).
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

	info, info_ok := framework.shader_info(host, state.fog_shader)
	if !info_ok {
		return false
	}

	state.step_frames += 1
	if state.step_frames > 300 {
		fmt.eprintf(
			"FAIL: M3 verify timed out in step %v (rev=%d compiling=%v err=%s)\n",
			state.step,
			info.revision,
			info.compiling,
			framework.shader_last_error(host, state.fog_shader),
		)
		return false
	}

	switch state.step {
	case .Initial_Render:
		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}

		// Verify ordinary atlas sprites rendered accurately without material interference.
		if !check_rgb_close(sample_rgb(pixels, w, h, lx(vp, 48), ly(vp, 64)), {235, 64, 64}, 3, "Atlas red") ||
		   !check_rgb_close(sample_rgb(pixels, w, h, lx(vp, 108), ly(vp, 64)), {64, 220, 108}, 3, "Atlas green") ||
		   !check_rgb_close(sample_rgb(pixels, w, h, lx(vp, 168), ly(vp, 64)), {64, 132, 245}, 3, "Atlas blue") ||
		   !check_rgb_close(sample_rgb(pixels, w, h, lx(vp, 228), ly(vp, 64)), {245, 245, 245}, 3, "Atlas white") {
			return false
		}

		// Verify two independent fog instances: left is cyan (B >> R), right is amber (R >> B).
		left_px := sample_rgb(pixels, w, h, lx(vp, 140), ly(vp, 210))
		right_px := sample_rgb(pixels, w, h, lx(vp, 440), ly(vp, 210))
		if !(int(left_px[2]) > 200 && int(left_px[0]) < 60) {
			fmt.eprintf("FAIL [Left cyan fog]: got RGB%v\n", left_px)
			return false
		}
		if !(int(right_px[0]) > 200 && int(right_px[2]) < 60) {
			fmt.eprintf("FAIL [Right amber fog]: got RGB%v\n", right_px)
			return false
		}

		// Next: edit the #include file to invert RGB channels so include dependency tracking is verified!
		edited_inc := `Texture2D sprite_texture : register(t0, space2);
SamplerState sprite_sampler : register(s0, space2);
struct Fragment_Input { float4 color : TEXCOORD0; float2 uv : TEXCOORD1; };
float3 tint_boost(float3 c) { return float3(1.0, 1.0, 1.0) - c; }
`
		if !write_text_file(state.temp_inc_path, edited_inc) {
			return false
		}
		state.expected_revision = info.revision + 1
		state.step = .Wait_Include_Edit
		state.step_frames = 0

	case .Wait_Include_Edit:
		if info.revision < state.expected_revision {
			return true
		}

		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		// Left cyan inverted -> strong red, low blue!
		left_px := sample_rgb(pixels, w, h, lx(vp, 140), ly(vp, 210))
		if !(int(left_px[0]) > 180 && int(left_px[2]) < 60) {
			fmt.eprintf("FAIL [Include live reload]: expected inverted cyan (red), got RGB%v\n", left_px)
			return false
		}

		// Next: edit fog shader to drop the trailing 'shaping' uniform (DXC -O3 shrinks cbuffer 48 -> 32).
		unused_trailing := `#include "fog_inc.hlsl"
Texture2D noise_texture : register(t1, space2);
SamplerState noise_sampler : register(s1, space2);
cbuffer Fog_Params : register(b0, space3)
{
    float4 tint;
    float4 motion;
    float4 shaping; // intentionally unused so DXC -O3 shrinks cbuffer
};
float4 main(Fragment_Input input) : SV_Target0
{
    float4 n = noise_texture.Sample(noise_sampler, input.uv + motion.xy * motion.z);
    float4 base_col = sprite_texture.Sample(sprite_sampler, input.uv);
    return float4(base_col.rgb * tint.rgb * (0.9 + 0.1 * n.r), 1.0);
}
`
		if !write_text_file(state.temp_fog_path, unused_trailing) {
			return false
		}
		state.expected_revision = info.revision + 1
		state.step = .Wait_Unused_Trailing
		state.step_frames = 0

	case .Wait_Unused_Trailing:
		if info.revision < state.expected_revision {
			return true
		}
		if len(framework.shader_last_error(host, state.fog_shader)) > 0 {
			fmt.eprintf("FAIL [Unused trailing uniform]: unexpected error %s\n", framework.shader_last_error(host, state.fog_shader))
			return false
		}

		// Verify rendered pixels returned to non-inverted cyan on left!
		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		left_px := sample_rgb(pixels, w, h, lx(vp, 140), ly(vp, 210))
		if !(int(left_px[2]) > 200 && int(left_px[0]) < 60) {
			fmt.eprintf("FAIL [Unused trailing uniform pixels]: expected cyan, got RGB%v\n", left_px)
			return false
		}

		// Next: introduce a syntax error and verify old shader stays alive with file/line diagnostics.
		syntax_err := `#include "fog_inc.hlsl"
float4 main(Fragment_Input input) : SV_Target0
{
    return undeclared_identifier_xyz;
}
`
		if !write_text_file(state.temp_fog_path, syntax_err) {
			return false
		}
		_ = framework.reload_shader_now(host, state.fog_shader)
		state.expected_revision = info.revision
		state.step = .Wait_Syntax_Error
		state.step_frames = 0

	case .Wait_Syntax_Error:
		err := framework.shader_last_error(host, state.fog_shader)
		if info.compiling || len(err) == 0 {
			return true
		}
		if info.revision != state.expected_revision {
			fmt.eprintln("FAIL [Syntax error]: shader revision changed on invalid edit.")
			return false
		}
		if !strings.contains(err, "fog_live.hlsl") {
			fmt.eprintf("FAIL [Syntax error]: diagnostic missing source file/line info: %s\n", err)
			return false
		}

		// Previous cyan fog must still be rendering untouched!
		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		left_px := sample_rgb(pixels, w, h, lx(vp, 140), ly(vp, 210))
		if !(int(left_px[2]) > 200 && int(left_px[0]) < 60) {
			fmt.eprintf("FAIL [Syntax error preservation]: live shader corrupted, got RGB%v\n", left_px)
			return false
		}

		// Next: incompatible extra texture slot t2,space2 (contract allows only t0..t1).
		bad_bind := `#include "fog_inc.hlsl"
Texture2D noise_texture : register(t1, space2);
SamplerState noise_sampler : register(s1, space2);
Texture2D extra_undeclared : register(t2, space2);
SamplerState extra_sampler : register(s2, space2);
float4 main(Fragment_Input input) : SV_Target0
{
    return noise_texture.Sample(noise_sampler, input.uv) * extra_undeclared.Sample(extra_sampler, input.uv);
}
`
		if !write_text_file(state.temp_fog_path, bad_bind) {
			return false
		}
		_ = framework.reload_shader_now(host, state.fog_shader)
		state.step = .Wait_Incompatible_Binding
		state.step_frames = 0

	case .Wait_Incompatible_Binding:
		err := framework.shader_last_error(host, state.fog_shader)
		if info.compiling || !strings.contains(err, "2,space2") {
			return true
		}
		if info.revision != state.expected_revision {
			fmt.eprintln("FAIL [Incompatible binding]: revision changed despite invalid slot 2 binding.")
			return false
		}

		// Next: incompatible uniform type (int4 tint instead of float4 tint at offset 0).
		bad_type := `#include "fog_inc.hlsl"
cbuffer Fog_Params : register(b0, space3)
{
    int4 tint;
};
float4 main(Fragment_Input input) : SV_Target0
{
    return float4(tint) * 0.01 + sprite_texture.Sample(sprite_sampler, input.uv);
}
`
		if !write_text_file(state.temp_fog_path, bad_type) {
			return false
		}
		_ = framework.reload_shader_now(host, state.fog_shader)
		state.step = .Wait_Incompatible_Type
		state.step_frames = 0

	case .Wait_Incompatible_Type:
		err := framework.shader_last_error(host, state.fog_shader)
		if info.compiling || !strings.contains(err, "int4") {
			return true
		}
		if info.revision != state.expected_revision {
			fmt.eprintln("FAIL [Incompatible type]: revision changed despite int4 mismatch.")
			return false
		}

		// Next: superseded compile check!
		// Dispatch a failing compile (seq N), immediately overwrite with a valid solid-magenta
		// shader and dispatch seq N+1 so seq N is superseded and must not clobber seq N+1!
		broken_first := `float4 main() : SV_Target0 { return broken_old_edit; }`
		valid_second := `#include "fog_inc.hlsl"
cbuffer Fog_Params : register(b0, space3)
{
    float4 tint;
};
float4 main(Fragment_Input input) : SV_Target0
{
    return float4(0.95, 0.15, 0.95, 1.0) * sprite_texture.Sample(sprite_sampler, input.uv) * (tint.a);
}
`
		if !write_text_file(state.temp_fog_path, broken_first) {
			return false
		}
		_ = framework.reload_shader_now(host, state.fog_shader)
		if !write_text_file(state.temp_fog_path, valid_second) {
			return false
		}
		_ = framework.reload_shader_now(host, state.fog_shader)
		state.expected_revision = info.revision + 1
		state.step = .Wait_Superseded_Race
		state.step_frames = 0

	case .Wait_Superseded_Race:
		if info.revision < state.expected_revision || info.compiling {
			return true
		}
		if len(framework.shader_last_error(host, state.fog_shader)) > 0 {
			fmt.eprintf("FAIL [Superseded race]: older error leaked into newer shader: %s\n", framework.shader_last_error(host, state.fog_shader))
			return false
		}

		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		left_px := sample_rgb(pixels, w, h, lx(vp, 140), ly(vp, 210))
		if !check_rgb_close(left_px, {242, 38, 242}, 6, "Superseded winner magenta") {
			return false
		}

		// Verify live diagnostics counters: 4 atlas sprites merge into 1 batch + 2 fog materials = 3 est. batches.
		diag := framework.host_diagnostics(host)
		if diag.draw.sprite_draws != 6 ||
		   diag.draw.estimated_batches != 3 ||
		   diag.draw.material_binds != 2 ||
		   diag.resources.textures != 3 ||
		   diag.resources.shaders != 1 ||
		   diag.resources.materials != 2 ||
		   diag.memory.process_working_set == 0 {
			fmt.eprintf("FAIL [Diagnostics counters]: unexpected snapshot %v\n", diag)
			return false
		}

		// Verify draw_diagnostics_overlay renders cleanly without perturbing game draw stats.
		stats_before := target.stats
		if !framework.draw_diagnostics_overlay(target, host) {
			fmt.eprintln("FAIL [Diagnostics overlay]: draw_diagnostics_overlay returned false.")
			return false
		}
		if target.stats != stats_before {
			fmt.eprintf("FAIL [Diagnostics overlay]: overlay perturbed draw stats (%v -> %v)\n", stats_before, target.stats)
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

	if !framework.begin_world_pass(target, framework.Camera{}, framework.Color{16, 20, 30, 255}) {
		return false
	}

	// 1. Ordinary atlas sprites (material = {}) drawn adjacently so SDL merges them into one batch.
	for i in 0 ..< 4 {
		if !framework.draw_sprite(
			target,
			{
				region    = state.atlas_regions[i],
				transform = {position = {32 + f32(i) * 60, 48}, scale = {1, 1}},
				tint      = framework.WHITE,
			},
		) {
			return false
		}
	}

	// 2. Two independent fog instances sharing fog_shader via separate Material_Handles
	//    on a standalone full-UV texture (never an unclamped atlas sub-region).
	fog_region := framework.sprite_region(state.fog_surface_tex, {0, 0, 64, 64})
	if !framework.draw_sprite(
		   target,
		   {
			   region    = fog_region,
			   transform = {position = {40, 140}, scale = {4, 2.5}},
			   tint      = framework.WHITE,
			   material  = state.fog_left_mat,
		   },
	   ) ||
	   !framework.draw_sprite(
			   target,
			   {
				   region    = fog_region,
				   transform = {position = {340, 140}, scale = {4, 2.5}},
				   tint      = framework.WHITE,
				   material  = state.fog_right_mat,
			   },
		   ) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !state.verify_mode {
		if !framework.begin_screen_pass(target, .Logical_Viewport) {
			return false
		}

		info, _ := framework.shader_info(host, state.fog_shader)
		err := framework.shader_last_error(host, state.fog_shader)
		ink := framework.Color{216, 226, 240, 255}
		header := fmt.tprintf(
			"M3 Materials & Live Shader Reload | fog.hlsl rev %d | R: Reload | F3: Stats | Esc: Quit",
			info.revision,
		)

		if !framework.draw_debug_text(target, {24, 14}, header, ink) ||
		   !framework.draw_debug_text(target, {32, 34}, "ATLAS SPRITES (DEFAULT BATCHED PATH)", ink) ||
		   !framework.draw_debug_text(target, {40, 124}, "FOG INSTANCE A (CYAN)", ink) ||
		   !framework.draw_debug_text(target, {340, 124}, "FOG INSTANCE B (AMBER)", ink) {
			return false
		}

		if len(err) > 0 {
			first_line := err
			if nl := strings.index_byte(err, '\n'); nl >= 0 {
				first_line = err[:nl]
			}
			if !framework.draw_debug_text(target, {24, 326}, first_line, {255, 110, 110, 255}) {
				return false
			}
		} else {
			if !framework.draw_debug_text(
				target,
				{24, 326},
				"Edit examples/games/brick_breaker/assets/shaders/fog.hlsl to reload live.",
				{120, 220, 180, 255},
			) {
				return false
			}
		}

		if !framework.end_screen_pass(target) {
			return false
		}

		if state.show_diagnostics {
			if !framework.draw_diagnostics_overlay(target, host, {10, 44}) {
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
	if framework.material_handle_valid(state.fog_right_mat) {
		_ = framework.destroy_material(host, state.fog_right_mat)
		state.fog_right_mat = {}
	}
	if framework.material_handle_valid(state.fog_left_mat) {
		_ = framework.destroy_material(host, state.fog_left_mat)
		state.fog_left_mat = {}
	}
	if framework.shader_handle_valid(state.fog_shader) {
		_ = framework.destroy_shader(host, state.fog_shader)
		state.fog_shader = {}
	}
	if framework.texture_handle_valid(state.noise_tex) {
		_ = framework.destroy_texture(host, state.noise_tex)
		state.noise_tex = {}
	}
	if framework.texture_handle_valid(state.fog_surface_tex) {
		_ = framework.destroy_texture(host, state.fog_surface_tex)
		state.fog_surface_tex = {}
	}
	if framework.texture_handle_valid(state.atlas_tex) {
		_ = framework.destroy_texture(host, state.atlas_tex)
		state.atlas_tex = {}
	}

	cleanup_verify_scratch_files(state, framework.host_allocators(host))

	if state.verify_mode && state.verify_passed {
		fmt.println("M3 materials and live shader reload acceptance checks passed.")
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
		{framework.Action_Id(Action.Reload_Now), .Key_R},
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
		title              = "MonOdin - M3 Materials & Live Shader Reload",
		width              = WINDOW_W,
		height             = WINDOW_H,
		logical_width      = LOGICAL_W,
		logical_height     = LOGICAL_H,
		render_mode        = .Direct,
		default_filter     = .Nearest,
		shader_debounce_ms = 20 if g_verify_mode else 75,
		hidden             = g_verify_mode,
		tick_hz            = 60,
		action_count       = len(Action),
		bindings           = bindings[:],
	}

	if !framework.run(game, config) {
		os.exit(1)
	}
}
