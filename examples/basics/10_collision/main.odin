package main

import "../../../framework"
import "core:fmt"
import "core:math/linalg"
import "core:os"

// Example 10: 2D Collision Queries & Spatial Grid
// Interactive visual playground for swept Circle, Raycast, and swept AABB queries
// against AABB, Circle, and Segment obstacles, comparing linear vs Spatial_Grid_Provider.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Mode_Sweep_Circle,
	Mode_Raycast,
	Mode_Sweep_AABB,
	Toggle_Grid,
	Quit,
}

Query_Mode :: enum {
	Sweep_Circle,
	Raycast,
	Sweep_AABB,
}

State :: struct {
	camera:    framework.Camera,
	colliders: [dynamic]framework.Collider,
	grid:      framework.Spatial_Grid_Provider,
	use_grid:  bool,
	mode:      Query_Mode,
	origin:    [2]f32,
	target_pt: [2]f32,
	counters:  framework.Collision_Counters,
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	alloc := framework.host_allocators(host).world_allocator
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	state.colliders.allocator = alloc
	state.origin = {110, 190}
	state.target_pt = {480, 190}
	state.use_grid = true

	// Populate a variety of AABB, Circle, and Segment obstacles.
	obstacles := [?]framework.Shape{
		framework.AABB{min = {220, 100}, max = {284, 168}},
		framework.AABB{min = {370, 210}, max = {470, 250}},
		framework.Circle{center = {330, 140}, radius = 28},
		framework.Circle{center = {260, 260}, radius = 22},
		framework.Segment{a = {430, 95}, b = {530, 165}},
		framework.Segment{a = {520, 230}, b = {580, 290}},
	}
	for shape, i in obstacles {
		append(&state.colliders, framework.Collider{
			entity   = {index = u32(i + 1), generation = 1},
			shape    = shape,
			category = framework.COLLISION_MASK_ALL,
			active   = true,
		})
	}

	framework.spatial_grid_init(&state.grid, alloc, 48)
	framework.spatial_grid_build(&state.grid, state.colliders[:])
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Mode_Sweep_Circle)) {
		state.mode = .Sweep_Circle
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Mode_Raycast)) {
		state.mode = .Raycast
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Mode_Sweep_AABB)) {
		state.mode = .Sweep_AABB
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Grid)) {
		state.use_grid = !state.use_grid
	}

	if p, inside := framework.pointer_world_position(tick.input, state.camera); inside {
		state.target_pt = p
	}
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, {18, 22, 32, 255}) {
		return false
	}

	// Draw obstacles.
	for col in state.colliders {
		switch s in col.shape {
		case framework.AABB:
			r := framework.Rect{s.min[0], s.min[1], s.max[0] - s.min[0], s.max[1] - s.min[1]}
			_ = framework.draw_solid_rect(target, r, {42, 52, 72, 255})
			_ = framework.draw_rect_outline(target, r, {110, 130, 165, 255})
		case framework.Circle:
			r := framework.Rect{s.center[0] - s.radius, s.center[1] - s.radius, s.radius * 2, s.radius * 2}
			_ = framework.draw_solid_rect(target, r, {48, 62, 78, 220})
			_ = framework.draw_rect_outline(target, r, {86, 182, 194, 255})
		case framework.Segment:
			_ = framework.draw_line(target, s.a, s.b, {229, 192, 123, 255})
		}
	}

	// Execute live query from origin to cursor using either Spatial_Grid_Provider or Linear_Collider_Provider.
	linear := framework.Linear_Collider_Provider{colliders = state.colliders[:]}
	source: framework.Collider_Source = &state.grid if state.use_grid else linear
	state.counters = {}
	delta := state.target_pt - state.origin
	hit: framework.World_Hit
	has_hit := false

	switch state.mode {
	case .Sweep_Circle:
		radius := f32(12)
		hit, has_hit = framework.world_sweep_circle(source, {center = state.origin, radius = radius}, delta, counters = &state.counters)
		end_pos := state.origin + delta * (hit.t if has_hit else 1)
		_ = framework.draw_line(target, state.origin, state.target_pt, {72, 82, 102, 160})
		_ = framework.draw_rect_outline(target, {state.origin[0] - radius, state.origin[1] - radius, radius * 2, radius * 2}, {97, 175, 239, 255})
		_ = framework.draw_solid_rect(target, {end_pos[0] - radius, end_pos[1] - radius, radius * 2, radius * 2}, {224, 108, 117, 200} if has_hit else {152, 195, 121, 200})
	case .Raycast:
		dist := linalg.length(delta)
		if dist > 1e-4 {
			hit, has_hit = framework.world_raycast(source, {origin = state.origin, direction = delta / dist, max_distance = dist}, counters = &state.counters)
		}
		end_pt := hit.point if has_hit else state.target_pt
		_ = framework.draw_line(target, state.origin, end_pt, {224, 108, 117, 255} if has_hit else {152, 195, 121, 255})
	case .Sweep_AABB:
		half := [2]f32{14, 10}
		box := framework.AABB{min = state.origin - half, max = state.origin + half}
		hit, has_hit = framework.world_sweep_aabb(source, box, delta, counters = &state.counters)
		end_pos := state.origin + delta * (hit.t if has_hit else 1)
		_ = framework.draw_line(target, state.origin, state.target_pt, {72, 82, 102, 160})
		_ = framework.draw_rect_outline(target, {state.origin[0] - half[0], state.origin[1] - half[1], half[0] * 2, half[1] * 2}, {97, 175, 239, 255})
		_ = framework.draw_solid_rect(target, {end_pos[0] - half[0], end_pos[1] - half[1], half[0] * 2, half[1] * 2}, {224, 108, 117, 200} if has_hit else {152, 195, 121, 200})
	}

	// Visualize contact point and surface normal arrow.
	if has_hit {
		_ = framework.draw_solid_rect(target, {hit.point[0] - 3, hit.point[1] - 3, 6, 6}, {229, 192, 123, 255})
		_ = framework.draw_line(target, hit.point, hit.point + hit.normal * 24, {229, 192, 123, 255})
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	mode_name := "Sweep Circle" if state.mode == .Sweep_Circle else ("Raycast" if state.mode == .Raycast else "Sweep AABB")
	broad := "SpatialGrid(48)" if state.use_grid else "Linear"
	_ = framework.draw_text(target, font, {16, 12}, "10 2D COLLISION PLAYGROUND", {scale = 1.5, color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, 30}, "Move Mouse to aim | 1: Sweep Circle | 2: Raycast | 3: Sweep AABB | G: Toggle Grid/Linear | Esc: Quit", {color = {180, 192, 210, 255}})
	_ = framework.draw_text(
		target,
		font,
		{16, VIEW_H - 18},
		fmt.tprintf("Mode: %s | Broad-phase: %s | Candidates: %d | Narrow: %d | Hit: %v (t=%.2f)",
			mode_name, broad, state.counters.candidates_checked, state.counters.narrow_phase_tests, has_hit, hit.t if has_hit else 1),
		{color = {152, 195, 121, 255}},
	)
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	state.colliders = {}
	state.grid = {}
	framework.reset_world_memory(framework.host_allocators(host))
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Mode_Sweep_Circle), .Key_1},
		{framework.Action_Id(Action.Mode_Raycast), .Key_2},
		{framework.Action_Id(Action.Mode_Sweep_AABB), .Key_3},
		{framework.Action_Id(Action.Toggle_Grid), .Key_G},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 10 - Collision",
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
