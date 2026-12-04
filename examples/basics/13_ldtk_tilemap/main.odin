package main

import "../../../framework"
import "core:fmt"
import "core:os"
import "core:path/filepath"

// Example 13: LDtk Tilemap Importer & Greedy Collision Merging
// Demonstrates load_ldtk_map, draw_ldtk_level, greedy rectangle-merged IntGrid AABBs
// (ldtk_build_merged_aabbs), and inspecting imported LDtk entity spawn markers & fields.

VIEW_W :: 480
VIEW_H :: 270

Action :: enum {
	Left, Right, Up, Down,
	Toggle_Colliders,
	Toggle_Entities,
	Quit,
}

State :: struct {
	camera:         framework.Camera,
	ldtk_map:       framework.Ldtk_Map,
	solid_aabbs:    []framework.AABB,
	one_way_aabbs:  []framework.AABB,
	raw_solid_cnt:  int,
	show_colliders: bool,
	show_entities:  bool,
}

resolve_local :: proc(host: ^framework.Host, rel: string) -> string {
	if p, err := filepath.join({"examples", "basics", "13_ldtk_tilemap", rel}, context.temp_allocator); err == nil && os.is_file(p) {
		return p
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if p, err := filepath.join({base, "..", "..", "examples", "basics", "13_ldtk_tilemap", rel}, context.temp_allocator); err == nil && os.is_file(p) {
			return p
		}
	}
	return rel
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	alloc := framework.host_allocators(host).world_allocator
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5}, snap_pixel = true)
	state.show_colliders = true
	state.show_entities = true

	m, ok := framework.load_ldtk_map(host, resolve_local(host, "assets/world.ldtk"), {scope = .Application, filter = .Nearest})
	if !ok {
		return false
	}
	state.ldtk_map = m

	if lvl, has_lvl := framework.ldtk_find_level(&state.ldtk_map, "Level_0"); has_lvl {
		if col, has_col := framework.ldtk_find_layer(lvl, "Collision"); has_col {
			for cell in col.int_grid {
				if cell == 1 {
					state.raw_solid_cnt += 1
				}
			}
			solids := [?]i32{1}
			one_ways := [?]i32{2}
			state.solid_aabbs = framework.ldtk_build_merged_aabbs(col, solids[:], alloc)
			state.one_way_aabbs = framework.ldtk_build_merged_aabbs(col, one_ways[:], alloc)
		}
	}
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Colliders)) {
		state.show_colliders = !state.show_colliders
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Entities)) {
		state.show_entities = !state.show_entities
	}

	pan := framework.Vec2{
		framework.action_value(tick.input, framework.Action_Id(Action.Right)) -
			framework.action_value(tick.input, framework.Action_Id(Action.Left)),
		framework.action_value(tick.input, framework.Action_Id(Action.Up)) -
			framework.action_value(tick.input, framework.Action_Id(Action.Down)),
	}
	state.camera.position += pan * 200 * tick.dt
	if len(state.ldtk_map.levels) > 0 {
		sz := state.ldtk_map.levels[0].size
		state.camera.position[0] = clamp(state.camera.position[0], VIEW_W * 0.5, max(sz[0] - VIEW_W * 0.5, VIEW_W * 0.5))
		state.camera.position[1] = clamp(state.camera.position[1], VIEW_H * 0.5, max(sz[1] - VIEW_H * 0.5, VIEW_H * 0.5))
	}
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)

	if !framework.begin_world_pass(target, state.camera, state.ldtk_map.bg_color) {
		return false
	}

	if len(state.ldtk_map.levels) > 0 {
		lvl := &state.ldtk_map.levels[0]
		_ = framework.draw_ldtk_level(target, lvl)

		// Overlay greedy rectangle-merged AABBs (green = solid, gold = one-way).
		if state.show_colliders {
			for b in state.solid_aabbs {
				_ = framework.draw_rect_outline(target, framework.aabb_to_rect(b), framework.EMERALD)
			}
			for b in state.one_way_aabbs {
				_ = framework.draw_rect_outline(target, {b.min[0], max(b.max[1] - 6, b.min[1]), b.max[0] - b.min[0], 6}, framework.GOLD)
			}
		}

		// Overlay LDtk entity markers & custom fields.
		if state.show_entities {
			if ent_layer, has_ent := framework.ldtk_find_layer(lvl, "Entities"); has_ent {
				for &e in ent_layer.entities {
					_ = framework.draw_rect_outline(target, {e.position[0], e.position[1], e.size[0], e.size[1]}, framework.CORNFLOWER_BLUE)
					label := e.identifier
					if e.identifier == "Coin" {
						label = fmt.tprintf("Coin:%d", framework.ldtk_field_int(&e, "points"))
					}
					_ = framework.draw_text(target, font, {e.position[0], e.position[1] + e.size[1] + 10}, label, {color = framework.LIGHT_SKY_BLUE})
				}
			}
		}
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	hud_bg := framework.color_with_alpha(framework.BLACK, 195)
	_ = framework.draw_solid_rect(target, {0, 0, VIEW_W, 30}, hud_bg)
	_ = framework.draw_text(target, font, {8, 5}, "13 LDTK TILEMAP & MERGED COLLIDERS", {color = framework.CORNFLOWER_BLUE})
	_ = framework.draw_text(target, font, {8, 17}, "WASD/Arrows: Pan | C: Toggle AABBs | E: Toggle Entities | Esc: Quit", {color = framework.LIGHT_STEEL_BLUE})
	_ = framework.draw_solid_rect(target, {0, VIEW_H - 16, VIEW_W, 16}, hud_bg)
	_ = framework.draw_text(
		target,
		font,
		{8, VIEW_H - 12},
		fmt.tprintf("Greedy Merge: %d solid tiles -> %d AABBs (+%d one-way)", state.raw_solid_cnt, len(state.solid_aabbs), len(state.one_way_aabbs)),
		{color = framework.EMERALD},
	)
	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	framework.destroy_ldtk_map(host, &state.ldtk_map)
	state.solid_aabbs = nil
	state.one_way_aabbs = nil
	framework.reset_world_memory(framework.host_allocators(host))
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Left), .Key_A},
		{framework.Action_Id(Action.Left), .Key_Left},
		{framework.Action_Id(Action.Right), .Key_D},
		{framework.Action_Id(Action.Right), .Key_Right},
		{framework.Action_Id(Action.Up), .Key_W},
		{framework.Action_Id(Action.Up), .Key_Up},
		{framework.Action_Id(Action.Down), .Key_S},
		{framework.Action_Id(Action.Down), .Key_Down},
		{framework.Action_Id(Action.Toggle_Colliders), .Key_C},
		{framework.Action_Id(Action.Toggle_Entities), .Key_E},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 13 - LDtk Tilemap",
		width          = 1152,
		height         = 648,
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
