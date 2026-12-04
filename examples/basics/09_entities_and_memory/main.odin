package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"

// Example 09: Generational Entity Pool & World Arena Memory
// Demonstrates Entity_Pool spawn/get/destroy, immediate deactivation with deferred
// flush_entity_pool compaction, stale Entity_Id protection, and O(1) reset_world_memory.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Spawn_Batch,
	Destroy_Tracked,
	Reset_World,
	Quit,
}

Bouncer :: struct {
	using header: framework.Entity_Header,
	pos:          [2]f32,
	vel:          [2]f32,
	color:        framework.Color,
}

World :: struct {
	pool:        framework.Entity_Pool(Bouncer),
	tracked_id:  framework.Entity_Id,
	spawn_seq:   int,
}

State :: struct {
	camera:      framework.Camera,
	world:       ^World,
	reset_count: int,
}

spawn_one :: proc(w: ^World) -> framework.Entity_Id {
	w.spawn_seq += 1
	angle := f32(w.spawn_seq) * 0.73
	palette := [?]framework.Color{
		{97, 175, 239, 255},
		{152, 195, 121, 255},
		{229, 192, 123, 255},
		{198, 120, 221, 255},
		{224, 108, 117, 255},
	}
	return framework.spawn_entity(&w.pool, Bouncer{
		pos   = {VIEW_W * 0.5, VIEW_H * 0.5},
		vel   = {math.cos(angle) * 140, math.sin(angle) * 140},
		color = palette[w.spawn_seq % len(palette)],
	})
}

reset_world :: proc(state: ^State, host: ^framework.Host) {
	allocs := framework.host_allocators(host)
	state.world = nil
	framework.reset_world_memory(allocs)

	w := new(World, allocs.world_allocator)
	framework.entity_pool_init(&w.pool, allocs.world_allocator, 64)
	for _ in 0 ..< 12 {
		w.tracked_id = spawn_one(w)
	}
	state.world = w
	state.reset_count += 1
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})
	reset_world(state, host)
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}

	w := state.world
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Spawn_Batch)) {
		for _ in 0 ..< 8 {
			w.tracked_id = spawn_one(w)
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Destroy_Tracked)) {
		// Destroying tracked_id leaves the handle stale; future entity_get returns nil even if its slot is reused!
		_ = framework.destroy_entity(&w.pool, w.tracked_id)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset_World)) {
		reset_world(state, host)
		return true
	}

	for &b in framework.entity_dense_slice(&w.pool) {
		b.pos += b.vel * tick.dt
		if b.pos[0] < 24 || b.pos[0] > VIEW_W - 24 {
			b.vel[0] = -b.vel[0]
			b.pos[0] = clamp(b.pos[0], 24, VIEW_W - 24)
		}
		if b.pos[1] < 56 || b.pos[1] > VIEW_H - 32 {
			b.vel[1] = -b.vel[1]
			b.pos[1] = clamp(b.pos[1], 56, VIEW_H - 32)
		}
	}

	framework.flush_entity_pool(&w.pool)
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)
	w := state.world

	if !framework.begin_world_pass(target, state.camera, {18, 22, 32, 255}) {
		return false
	}

	_ = framework.draw_rect_outline(target, {16, 48, VIEW_W - 32, VIEW_H - 72}, {68, 76, 92, 255})
	for b in framework.entity_dense_slice(&w.pool) {
		r := framework.Rect{b.pos[0] - 8, b.pos[1] - 8, 16, 16}
		_ = framework.draw_solid_rect(target, r, b.color)
		if b.id == w.tracked_id {
			_ = framework.draw_rect_outline(target, {r.x - 3, r.y - 3, r.w + 6, r.h + 6}, framework.WHITE)
		}
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	tracked_alive := framework.entity_get(&w.pool, w.tracked_id) != nil
	diag := framework.host_diagnostics(host)
	_ = framework.draw_text(target, font, {16, 12}, "09 ENTITIES & WORLD MEMORY", {scale = 1.5, color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, 30}, "Space: Spawn +8 | X: Destroy Tracked (white outline) | R: O(1) Reset World Arena | Esc: Quit", {color = {180, 192, 210, 255}})
	_ = framework.draw_text(
		target,
		font,
		{16, VIEW_H - 18},
		fmt.tprintf("Live: %d | Tracked #%d:%d alive=%v | World Arena: %d B | Resets: %d",
			framework.entity_count(&w.pool), w.tracked_id.index, w.tracked_id.generation, tracked_alive,
			diag.memory.world_arena_used, state.reset_count),
		{color = {152, 195, 121, 255}},
	)
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	state.world = nil
	framework.reset_world_memory(framework.host_allocators(host))
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Spawn_Batch), .Key_Space},
		{framework.Action_Id(Action.Destroy_Tracked), .Key_X},
		{framework.Action_Id(Action.Reset_World), .Key_R},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 09 - Entities & Memory",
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
