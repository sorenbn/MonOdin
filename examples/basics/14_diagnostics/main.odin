package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"

// Example 14: Diagnostics Overlay & Batching Profiler
// Demonstrates draw_diagnostics_overlay (F3), host_set_world_diagnostics, and how
// sorting sprite draws by texture collapses hundreds of submissions into minimal batches.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Toggle_Diagnostics,
	Toggle_Sort,
	More_Sprites,
	Fewer_Sprites,
	Quit,
}

State :: struct {
	camera:           framework.Camera,
	tex_a:            framework.Texture_Handle,
	tex_b:            framework.Texture_Handle,
	show_diagnostics: bool,
	sort_by_texture:  bool,
	sprite_count:     int,
	time:             f32,
}

make_solid_tex :: proc(host: ^framework.Host, col: framework.Color) -> (framework.Texture_Handle, bool) {
	px: [8 * 8]framework.Color
	for &p in px {
		p = col
	}
	return framework.create_texture_rgba(host, 8, 8, px[:], .Nearest, .Alpha, .Application)
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.show_diagnostics = true
	state.sort_by_texture = true
	state.sprite_count = 200

	ok: bool
	if state.tex_a, ok = make_solid_tex(host, {97, 175, 239, 255}); !ok { return false }
	if state.tex_b, ok = make_solid_tex(host, {229, 192, 123, 255}); !ok { return false }
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Diagnostics)) {
		state.show_diagnostics = !state.show_diagnostics
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Sort)) {
		state.sort_by_texture = !state.sort_by_texture
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.More_Sprites)) {
		state.sprite_count = min(state.sprite_count + 100, 1000)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Fewer_Sprites)) {
		state.sprite_count = max(state.sprite_count - 100, 20)
	}

	state.time += tick.dt
	// Report custom game world stats so they appear in the F3 diagnostics overlay.
	framework.host_set_world_diagnostics(host, state.sprite_count, {queries = 4, candidates_checked = u32(state.sprite_count / 2), narrow_phase_tests = 12, hits = 3})
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, {18, 22, 32, 255}) {
		return false
	}

	cols := 25
	if state.sort_by_texture {
		// Grouped by texture -> 2 estimated batches regardless of sprite count!
		for pass in 0 ..< 2 {
			tex := state.tex_a if pass == 0 else state.tex_b
			for i in 0 ..< state.sprite_count {
				if (i % 2) != pass {
					continue
				}
				x := f32(48 + (i % cols) * 22)
				y := f32(190 + (i / cols) * 14) + math.sin(state.time * 3 + f32(i) * 0.2) * 3
				_ = framework.draw_sprite(target, {region = framework.sprite_region(tex), transform = {position = {x, y}, scale = {1.5, 1.5}}, tint = framework.WHITE})
			}
		}
	} else {
		// Interleaved textures -> every sprite breaks the batch!
		for i in 0 ..< state.sprite_count {
			tex := state.tex_a if (i % 2) == 0 else state.tex_b
			x := f32(48 + (i % cols) * 22)
			y := f32(190 + (i / cols) * 14) + math.sin(state.time * 3 + f32(i) * 0.2) * 3
			_ = framework.draw_sprite(target, {region = framework.sprite_region(tex), transform = {position = {x, y}, scale = {1.5, 1.5}}, tint = framework.WHITE})
		}
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	mode := "Sorted by Texture (2 batches!)" if state.sort_by_texture else "Interleaved (1 batch per sprite!)"
	_ = framework.draw_text(target, font, {16, VIEW_H - 34}, fmt.tprintf("14 DIAGNOSTICS | Sprites: %d | Order: %s", state.sprite_count, mode), {color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, VIEW_H - 18}, "Space: Toggle Batch Sorting | [/]: -/+ 100 Sprites | F3: Toggle Overlay | Esc: Quit", {color = {180, 192, 210, 255}})
	if !framework.end_screen_pass(target) {
		return false
	}

	if state.show_diagnostics {
		return framework.draw_diagnostics_overlay(target, host, {12, 12})
	}
	return true
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = framework.destroy_texture(host, state.tex_a)
	_ = framework.destroy_texture(host, state.tex_b)
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Toggle_Diagnostics), .Key_F3},
		{framework.Action_Id(Action.Toggle_Sort), .Key_Space},
		{framework.Action_Id(Action.Fewer_Sprites), .Key_Left_Bracket},
		{framework.Action_Id(Action.More_Sprites), .Key_Right_Bracket},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 14 - Diagnostics & Batching",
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
