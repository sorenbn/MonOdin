package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"

// Example 08: Typed Configs & Pure-Odin In-Game Inspector
// Demonstrates register_config with [Slider(min, max)] hints, constraints, live F4
// inspector sliders/toggles/Save, and custom Entity tab hooks.

VIEW_W :: 640
VIEW_H :: 360

Action :: enum {
	Toggle_Inspector,
	Reload_Configs,
	Quit,
}

Orbit_Config :: struct {
	orbit_speed:   f32,
	orbit_radius:  f32,
	box_size:      f32,
	orbiter_count: int,
	show_trails:   bool,
	tint:          framework.Color,
	label:         string,
}

State :: struct {
	camera: framework.Camera,
	cfg:    framework.Config_Handle(Orbit_Config),
	angle:  f32,
	cached: Orbit_Config,
}

resolve_local :: proc(host: ^framework.Host, rel: string) -> string {
	if p, err := filepath.join({"examples", "basics", "08_configs_and_inspector", rel}, context.temp_allocator); err == nil && os.is_file(p) {
		return p
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if p, err := filepath.join({base, "..", "..", "examples", "basics", "08_configs_and_inspector", rel}, context.temp_allocator); err == nil && os.is_file(p) {
			return p
		}
	}
	return rel
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_centered({VIEW_W, VIEW_H}, {VIEW_W * 0.5, VIEW_H * 0.5})

	constraints := [?]framework.Config_Constraint{
		{field = "orbit_speed", has_min = true, min_val = 0.2, has_max = true, max_val = 5.0},
		{field = "orbit_radius", has_min = true, min_val = 24, has_max = true, max_val = 130},
		{field = "box_size", has_min = true, min_val = 8, has_max = true, max_val = 48},
		{field = "orbiter_count", has_min = true, min_val = 1, has_max = true, max_val = 8},
	}
	h, ok := framework.register_config(
		host,
		framework.Config_Desc(Orbit_Config){
			path        = resolve_local(host, "orbit.cfg"),
			defaults    = {orbit_speed = 1.6, orbit_radius = 78, box_size = 26, orbiter_count = 5, show_trails = true, tint = {97, 175, 239, 255}, label = "Live Tunable"},
			policy      = .Immediate,
			constraints = constraints[:],
			watch       = true,
		},
	)
	if !ok {
		return false
	}
	state.cfg = h
	framework.inspector_set_open(host, true)
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Inspector)) {
		_ = framework.inspector_toggle(host)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reload_Configs)) {
		framework.reload_configs_now(host)
	}

	c, _, _ := framework.config_get(host, state.cfg)
	state.cached = c
	state.angle += c.orbit_speed * tick.dt
	return true
}

list_orbiters :: proc(ud: rawptr, out: ^[dynamic]framework.Inspector_Entity_Entry) {
	st := (^State)(ud)
	c := st.cached
	center := [2]f32{220, 195}
	for i in 0 ..< c.orbiter_count {
		a := st.angle + f32(i) * (math.TAU / f32(max(c.orbiter_count, 1)))
		p := center + [2]f32{math.cos(a), math.sin(a)} * c.orbit_radius
		append(out, framework.Inspector_Entity_Entry{
			id       = {index = u32(i + 1), generation = 1},
			name     = fmt.tprintf("Orbiter_%d", i + 1),
			tag      = "orbit",
			position = p,
			size     = {c.box_size, c.box_size},
			active   = true,
		})
	}
}

inspect_orbiter :: proc(ud: rawptr, id: framework.Entity_Id, out: ^[dynamic]framework.Inspector_Row) {
	st := (^State)(ud)
	c := st.cached
	idx := int(id.index) - 1
	a := st.angle + f32(idx) * (math.TAU / f32(max(c.orbiter_count, 1)))
	append(out, framework.Inspector_Row{label = "angle_deg", value = fmt.tprintf("%.1f", math.mod(math.to_degrees(a), 360))})
	append(out, framework.Inspector_Row{label = "radius", value = fmt.tprintf("%.1f px", c.orbit_radius)})
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	font := framework.host_default_font(host)
	c, rev, _ := framework.config_get(host, state.cfg)
	center := [2]f32{220, 195}

	if !framework.begin_world_pass(target, state.camera, {18, 22, 32, 255}) {
		return false
	}

	if c.show_trails {
		r := c.orbit_radius
		_ = framework.draw_rect_outline(target, {center[0] - r, center[1] - r, r * 2, r * 2}, {48, 56, 74, 255})
	}
	_ = framework.draw_solid_rect(target, {center[0] - 4, center[1] - 4, 8, 8}, {229, 192, 123, 255})

	for i in 0 ..< c.orbiter_count {
		a := state.angle + f32(i) * (math.TAU / f32(max(c.orbiter_count, 1)))
		p := center + [2]f32{math.cos(a), math.sin(a)} * c.orbit_radius
		if c.show_trails {
			_ = framework.draw_line(target, center, p, {72, 82, 102, 160})
		}
		half := c.box_size * 0.5
		_ = framework.draw_solid_rect(target, {p[0] - half, p[1] - half, c.box_size, c.box_size}, c.tint)
		_ = framework.draw_rect_outline(target, {p[0] - half, p[1] - half, c.box_size, c.box_size}, framework.WHITE)
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}
	_ = framework.draw_text(target, font, {16, 12}, "08 CONFIGS & INSPECTOR", {scale = 1.5, color = {97, 175, 239, 255}})
	_ = framework.draw_text(target, font, {16, 30}, "Drag sliders & click Save in the F4 panel | F4: Toggle Inspector | F5: Reload | Esc: Quit", {color = {180, 192, 210, 255}})
	_ = framework.draw_text(target, font, {16, VIEW_H - 18}, fmt.tprintf("Config '%s' rev %d | Note: Inspector compiles out in pure Release (use -DevTools)", c.label, rev), {color = {152, 195, 121, 255}})
	if !framework.end_screen_pass(target) {
		return false
	}

	_ = framework.draw_reload_error_banner(target, host)
	return framework.draw_inspector(target, host, {user_data = state, list_entities = list_orbiters, inspect_rows = inspect_orbiter})
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	_ = state
	_ = host
}

main :: proc() {
	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Toggle_Inspector), .Key_F4},
		{framework.Action_Id(Action.Reload_Configs), .Key_F5},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State){init = init, update = update, draw = draw, shutdown = shutdown}
	cfg := framework.Run_Config{
		title          = "MonOdin Basic 08 - Configs & Inspector",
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
