package main

import "../../../framework"
import "core:fmt"
import "core:os"

// Example 18: General-Purpose Tweening & Sequences (tween.odin)
// Demonstrates both:
//   1) Zero-allocation value-type Tween(f32) / Tween(Color) with core:math/ease curves
//   2) Managed Tween_Group with Vec2/Color/Rect sequences (tween_then_*) and owner cancel.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Replay_Curves,
	Reverse_Curves,
	Cycle_Loop,
	Pause_Toggle,
	Trigger_Sequence,
	Cancel_Owner,
	Quit,
}

Curve_Track :: struct {
	label: string,
	pos:   framework.Tween(f32),
	tint:  framework.Tween(framework.Color),
}

CARD_OWNER :: framework.Entity_Id{index = 42, generation = 1}

State :: struct {
	camera:     framework.Camera,
	loop_mode:  framework.Tween_Loop,
	paused:     bool,
	tracks:     [6]Curve_Track,
	group:      framework.Tween_Group,
	card_pos:   framework.Tween_Handle,
	card_rect:  framework.Tween_Handle,
	card_color: framework.Tween_Handle,
	seq_runs:   int,
}

reset_tracks :: proc(state: ^State) {
	curves := [6]struct {
		name: string,
		ease: framework.Ease,
		c0:   framework.Color,
		c1:   framework.Color,
	}{
		{"Linear", .Linear, {97, 175, 239, 255}, {229, 192, 123, 255}},
		{"Cubic_Out", .Cubic_Out, {86, 182, 194, 255}, {152, 195, 121, 255}},
		{"Sine_In_Out", .Sine_In_Out, {198, 120, 221, 255}, {97, 175, 239, 255}},
		{"Back_Out", .Back_Out, {224, 108, 117, 255}, {229, 192, 123, 255}},
		{"Elastic_Out", .Elastic_Out, {152, 195, 121, 255}, {86, 182, 194, 255}},
		{"Bounce_Out", .Bounce_Out, {229, 192, 123, 255}, {224, 108, 117, 255}},
	}

	for spec, i in curves {
		state.tracks[i] = {
			label = spec.name,
			pos   = framework.tween_make(f32(105), f32(315), duration = 1.4, ease_kind = spec.ease, delay = f32(i) * 0.06, loop_mode = state.loop_mode),
			tint  = framework.tween_make(spec.c0, spec.c1, duration = 1.4, ease_kind = spec.ease, delay = f32(i) * 0.06, loop_mode = state.loop_mode),
		}
		state.tracks[i].pos.paused = state.paused
		state.tracks[i].tint.paused = state.paused
	}
}

start_card_sequence :: proc(state: ^State) {
	framework.tween_cancel_owner(&state.group, CARD_OWNER)
	state.seq_runs += 1

	// Chain Vec2 motion: drop in -> hold -> slide right -> bounce home.
	state.card_pos = framework.tween_start_vec2(
		&state.group,
		{485, 86},
		{485, 178},
		duration = 0.55,
		ease_kind = .Back_Out,
		owner = CARD_OWNER,
	)
	_ = framework.tween_then_wait(&state.group, state.card_pos, 0.25)
	_ = framework.tween_then_vec2(&state.group, state.card_pos, {548, 228}, 0.5, .Cubic_In_Out)
	_ = framework.tween_then_vec2(&state.group, state.card_pos, {485, 178}, 0.65, .Elastic_Out)

	// Chain Rect size & Color transition owned by the same entity id.
	state.card_rect = framework.tween_start_rect(
		&state.group,
		{0, 0, 56, 30},
		{0, 0, 128, 52},
		duration = 0.5,
		ease_kind = .Back_Out,
		owner = CARD_OWNER,
	)
	_ = framework.tween_then_wait(&state.group, state.card_rect, 0.25)
	_ = framework.tween_then_rect(&state.group, state.card_rect, {0, 0, 108, 44}, 0.55, .Cubic_Out)

	state.card_color = framework.tween_start_color(
		&state.group,
		{97, 175, 239, 255},
		{152, 195, 121, 255},
		duration = 0.6,
		ease_kind = .Sine_In_Out,
		owner = CARD_OWNER,
	)
	_ = framework.tween_then_color(&state.group, state.card_color, {198, 120, 221, 255}, 0.7, .Cubic_In_Out)
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.loop_mode = .Ping_Pong
	framework.tween_group_init(&state.group, framework.host_allocators(host).persistent_allocator)
	reset_tracks(state)
	start_card_sequence(state)
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Replay_Curves)) {
		for &tr in state.tracks {
			framework.tween_reset(&tr.pos)
			framework.tween_reset(&tr.tint)
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reverse_Curves)) {
		for &tr in state.tracks {
			framework.tween_reverse(&tr.pos)
			framework.tween_reverse(&tr.tint)
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Cycle_Loop)) {
		switch state.loop_mode {
		case .Once:
			state.loop_mode = .Loop
		case .Loop:
			state.loop_mode = .Ping_Pong
		case .Ping_Pong:
			state.loop_mode = .Once
		}
		reset_tracks(state)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Pause_Toggle)) {
		state.paused = !state.paused
		for &tr in state.tracks {
			tr.pos.paused = state.paused
			tr.tint.paused = state.paused
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Trigger_Sequence)) {
		start_card_sequence(state)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Cancel_Owner)) {
		framework.tween_cancel_owner(&state.group, CARD_OWNER)
	}

	for &tr in state.tracks {
		_, _ = framework.tween_step(&tr.pos, tick.dt)
		_, _ = framework.tween_step(&tr.tint, tick.dt)
	}
	framework.tween_group_update(&state.group, tick.dt)
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, {18, 22, 32, 255}) {
		return false
	}

	// Left panel: Inline value-type Tween(f32) + Tween(Color) tracks.
	_ = framework.draw_solid_rect(target, {16, 62, 336, 254}, {24, 30, 44, 255})
	_ = framework.draw_rect_outline(target, {16, 62, 336, 254}, {56, 68, 92, 255})

	for tr, i in state.tracks {
		y := f32(94 + i * 38)
		x := framework.tween_value(tr.pos)
		col := framework.tween_value(tr.tint)

		_ = framework.draw_line(target, {105, y}, {315, y}, {52, 62, 84, 255})
		_ = framework.draw_solid_rect(target, framework.rect_from_center({x, y}, {16, 16}), col)
		_ = framework.draw_rect_outline(target, framework.rect_from_center({x, y}, {16, 16}), framework.WHITE)
	}

	// Right panel: Managed Tween_Group sequence (Vec2 + Rect + Color).
	_ = framework.draw_solid_rect(target, {368, 62, 256, 254}, {24, 30, 44, 255})
	_ = framework.draw_rect_outline(target, {368, 62, 256, 254}, {56, 68, 92, 255})

	pos, pos_ok := framework.tween_get_vec2(&state.group, state.card_pos)
	sz_r, sz_ok := framework.tween_get_rect(&state.group, state.card_rect)
	col, col_ok := framework.tween_get_color(&state.group, state.card_color)
	if pos_ok && sz_ok && col_ok {
		card := framework.rect_from_center(pos, {sz_r.w, sz_r.h})
		_ = framework.draw_solid_rect(target, card, col)
		_ = framework.draw_rect_outline(target, card, framework.WHITE)
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	mode_str := "Once" if state.loop_mode == .Once else ("Loop" if state.loop_mode == .Loop else "Ping_Pong")
	_ = framework.draw_text(target, font, {16, 12}, "18 TWEENING & SEQUENCES", {scale = 1.5, color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, 30}, "Space: Replay | R: Reverse | M: Loop Mode | P: Pause | T/Click: Sequence | C: Cancel Owner", {color = {180, 192, 210, 255}})
	_ = framework.draw_text(target, font, {26, 68}, fmt.tprintf("Value Tweens [%s | paused=%v]", mode_str, state.paused), {color = {229, 192, 123, 255}})
	_ = framework.draw_text(target, font, {378, 68}, fmt.tprintf("Tween_Group Sequence (active=%d)", framework.tween_group_active_count(&state.group)), {color = {152, 195, 121, 255}})

	for tr, i in state.tracks {
		y := f32(89 + i * 38)
		_ = framework.draw_text(target, font, {24, y}, tr.label, {color = {203, 213, 225, 255}})
	}

	if pos_ok {
		_ = framework.draw_text(target, font, {pos[0], pos[1] - 4}, fmt.tprintf("SEQ #%d", state.seq_runs), {color = {18, 22, 32, 255}, align = .Center})
	} else {
		_ = framework.draw_text(target, font, {496, 184}, "Cancelled! Press T or Click", {color = {224, 108, 117, 255}, align = .Center})
	}
	_ = framework.draw_text(target, font, {16, VIEW_H - 18}, "Built on core:math/ease (31 curves) | Zero raw pointers | F3: Built-in Diagnostics", {color = {148, 163, 184, 255}})
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = host
	framework.tween_group_destroy(&state.group)
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Replay_Curves), .Key_Space},
		{framework.Action_Id(Action.Reverse_Curves), .Key_R},
		{framework.Action_Id(Action.Cycle_Loop), .Key_M},
		{framework.Action_Id(Action.Pause_Toggle), .Key_P},
		{framework.Action_Id(Action.Trigger_Sequence), .Key_T},
		{framework.Action_Id(Action.Trigger_Sequence), .Mouse_Left},
		{framework.Action_Id(Action.Cancel_Owner), .Key_C},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 18 - Tweening & Sequences",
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
