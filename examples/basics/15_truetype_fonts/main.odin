package main

import "../../../framework"
import "core:fmt"
import "core:os"

// Example 15: TrueType (.ttf / .otf) Fonts & Kerning
// Demonstrates load_truetype_font (via vendor:stb/truetype), 2x oversampled glyph baking,
// Latin-1 extended Unicode ranges, pair kerning, alignment, drop shadows, and measure_text.

VIEW_W :: 960
VIEW_H :: 540

Action :: enum {
	Toggle_Bounds,
	Quit,
}

State :: struct {
	camera:      framework.Camera,
	font_title:  framework.Font_Handle,
	font_body:   framework.Font_Handle,
	font_mono:   framework.Font_Handle,
	show_bounds: bool,
}

find_windows_font :: proc(candidates: []string) -> string {
	for c in candidates {
		if os.is_file(c) {
			return c
		}
	}
	return ""
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.show_bounds = true

	sans := find_windows_font({
		`C:\Windows\Fonts\segoeui.ttf`,
		`C:\Windows\Fonts\arial.ttf`,
		`C:\Windows\Fonts\calibri.ttf`,
	})
	mono := find_windows_font({
		`C:\Windows\Fonts\consola.ttf`,
		`C:\Windows\Fonts\lucon.ttf`,
		sans,
	})
	if len(sans) == 0 {
		fmt.eprintln("Could not locate a Windows system .ttf font.")
		return false
	}

	latin1 := [?]framework.Unicode_Range{framework.FONT_RANGE_LATIN_1}
	ok: bool
	if state.font_title, ok = framework.load_truetype_font(host, sans, {
		pixel_height = 46,
		oversample   = 2,
		extra_ranges = latin1[:],
	}); !ok {
		return false
	}
	if state.font_body, ok = framework.load_truetype_font(host, sans, {
		pixel_height = 24,
		oversample   = 2,
		extra_ranges = latin1[:],
	}); !ok {
		return false
	}
	if state.font_mono, ok = framework.load_truetype_font(host, mono, {
		pixel_height = 18,
		oversample   = 2,
	}); !ok {
		return false
	}
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Bounds)) {
		state.show_bounds = !state.show_bounds
	}
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	shadow := framework.color_with_alpha(framework.BLACK, 220)

	if !framework.begin_world_pass(target, state.camera, framework.OBSIDIAN) {
		return false
	}
	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	_ = framework.draw_text(target, state.font_title, {36, 28}, "15 TrueType Fonts & Kerning", {color = framework.CORNFLOWER_BLUE, shadow_color = shadow, shadow_offset = {2, 2}})
	_ = framework.draw_text(target, state.font_mono, {36, 86}, "Space: Toggle measure_text bounding boxes | Esc: Quit", {color = framework.LIGHT_SLATE_GRAY})

	// Showcase kerning pairs + Latin-1 accented glyphs.
	samples := [?]struct{ font: framework.Font_Handle, pos: [2]f32, text: string, color: framework.Color }{
		{state.font_title, {36, 138}, "AVATAR · WAVE · To · We · Ty", framework.GOLD},
		{state.font_body,  {36, 204}, "Latin-1 Supplement: Café · Ångström · Über · Señor · ±90° · © MonOdin", framework.EMERALD},
		{state.font_body,  {36, 256}, "Multi-line TrueType text shares the exact same\nmeasure_text() and draw_text() API as pixel .font assets.", framework.ALICE_BLUE},
	}

	for s in samples {
		if state.show_bounds {
			sz := framework.measure_text(host, s.font, s.text, 1.0, 4.0)
			_ = framework.draw_rect_outline(target, {s.pos[0], s.pos[1], sz[0], sz[1]}, framework.color_with_alpha(framework.MEDIUM_ORCHID, 180))
		}
		_ = framework.draw_text(target, s.font, s.pos, s.text, {color = s.color, line_spacing = 4.0, shadow_color = shadow})
	}

	// Alignment showcase.
	_ = framework.draw_line(target, {VIEW_W * 0.5, 344}, {VIEW_W * 0.5, 456}, framework.DIM_GRAY)
	_ = framework.draw_text(target, state.font_body, {VIEW_W * 0.5, 350}, "Left-aligned at center guide", {color = framework.CORNFLOWER_BLUE, align = .Left})
	_ = framework.draw_text(target, state.font_body, {VIEW_W * 0.5, 384}, "Centered on guide", {color = framework.GOLD, align = .Center})
	_ = framework.draw_text(target, state.font_body, {VIEW_W * 0.5, 418}, "Right-aligned at center guide", {color = framework.CORAL, align = .Right})

	ti, _ := framework.font_info(host, state.font_title)
	bi, _ := framework.font_info(host, state.font_body)
	_ = framework.draw_text(
		target,
		state.font_mono,
		{36, VIEW_H - 36},
		fmt.tprintf("Title atlas: %d glyphs (line_h=%.1f) | Body atlas: %d glyphs (line_h=%.1f) | 2x oversampled", ti.glyph_count, ti.line_height, bi.glyph_count, bi.line_height),
		{color = framework.LIGHT_SLATE_GRAY},
	)

	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = framework.destroy_font(host, state.font_title)
	_ = framework.destroy_font(host, state.font_body)
	_ = framework.destroy_font(host, state.font_mono)
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Toggle_Bounds), .Key_Space},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 15 - TrueType Fonts",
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
