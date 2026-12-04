package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"

// Example 12: Bitmap Fonts & Text Rendering
// Demonstrates built-in host_default_font + custom load_bitmap_font (.font + PNG),
// measure_text bounding boxes, left/center/right alignment, multiline spacing,
// drop shadows, and world-space vs screen-space text.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Quit,
}

State :: struct {
	camera:      framework.Camera,
	custom_font: framework.Font_Handle,
	time:        f32,
}

resolve_local :: proc(host: ^framework.Host, rel: string) -> string {
	if p, err := filepath.join({"examples", "basics", "12_bitmap_text", rel}, context.temp_allocator); err == nil && os.is_file(p) {
		return p
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if p, err := filepath.join({base, "..", "..", "examples", "basics", "12_bitmap_text", rel}, context.temp_allocator); err == nil && os.is_file(p) {
			return p
		}
	}
	return rel
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})

	font, ok := framework.load_bitmap_font(host, resolve_local(host, "assets/ui_font.font"), {scope = .Application})
	if !ok {
		return false
	}
	state.custom_font = font
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	state.time += tick.dt
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	builtin := framework.host_default_font(host)
	shadow := framework.color_with_alpha(framework.BLACK, 220)

	// 1. World-space bitmap text (moves with camera & world coordinates).
	if !framework.begin_world_pass(target, state.camera, framework.OBSIDIAN) {
		return false
	}

	bob := math.sin(state.time * 2.5) * 10
	world_msg := "WORLD-SPACE LABEL\nMOVES WITH CAMERA"
	wsz := framework.measure_text(host, state.custom_font, world_msg, 1.25, 3)
	text_top_y := f32(125) + bob
	box := framework.Rect{VIEW_W * 0.5 - wsz[0] * 0.5 - 10, text_top_y - wsz[1] - 8, wsz[0] + 20, wsz[1] + 16}
	_ = framework.draw_solid_rect(target, box, framework.SLATE_DARK)
	_ = framework.draw_rect_outline(target, box, framework.CORNFLOWER_BLUE)
	_ = framework.draw_text(
		target,
		state.custom_font,
		{VIEW_W * 0.5, text_top_y},
		world_msg,
		{scale = 1.25, color = framework.LIGHT_SKY_BLUE, align = .Center, line_spacing = 3, shadow_color = shadow},
	)

	if !framework.end_world_pass(target) {
		return false
	}

	// 2. Screen-space bitmap text (crisp HUD alignment & measured bounding box).
	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	_ = framework.draw_text(target, state.custom_font, {16, 12}, "12 BITMAP FONTS & TEXT", {scale = 1.5, color = framework.CORNFLOWER_BLUE, shadow_color = shadow})
	_ = framework.draw_text(target, builtin, {16, 32}, "Built-in 8x8 font vs custom ui_font.font + PNG | Esc: Quit", {color = framework.LIGHT_STEEL_BLUE})

	// Left, Center, Right alignment anchored to vertical guide lines.
	_ = framework.draw_line(target, {320, 62}, {320, 195}, framework.DIM_GRAY)
	_ = framework.draw_text(target, state.custom_font, {320, 72}, "LEFT ALIGNED (.Left)", {scale = 1.25, color = framework.EMERALD, align = .Left, shadow_color = shadow})
	_ = framework.draw_text(target, state.custom_font, {320, 102}, "CENTER ALIGNED (.Center)", {scale = 1.25, color = framework.GOLD, align = .Center, shadow_color = shadow})
	_ = framework.draw_text(target, state.custom_font, {320, 132}, "RIGHT ALIGNED (.Right)", {scale = 1.25, color = framework.CORAL, align = .Right, shadow_color = shadow})

	// Exact measure_text box visualization.
	sample := "MEASURED\nMULTILINE"
	msz := framework.measure_text(host, builtin, sample, 1.5, 4)
	mr := framework.Rect{36, 92, msz[0], msz[1]}
	_ = framework.draw_rect_outline(target, mr, framework.MEDIUM_ORCHID)
	_ = framework.draw_text(target, builtin, {mr.x, mr.y}, sample, {scale = 1.5, color = framework.WHITE, line_spacing = 4})
	_ = framework.draw_text(target, builtin, {mr.x, mr.y + mr.h + 6}, fmt.tprintf("measure_text: %.0fx%.0f", msz[0], msz[1]), {color = framework.MEDIUM_ORCHID})

	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = framework.destroy_font(host, state.custom_font)
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 12 - Bitmap Text",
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
