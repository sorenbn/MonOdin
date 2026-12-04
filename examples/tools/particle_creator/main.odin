package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"

// Particle Creator Studio
// Live interactive workbench for designing MonOdin Particle_Config .cfg prefabs.
// Opens with the built-in F4 inspector active so you can tweak every slider, enum,
// and RGBA color swatch in real time and click Save to export reusable .cfg files.

VIEW_W :: 640
VIEW_H :: 360

PRESET_COUNT :: 5

Action :: enum {
	Drag_Emitter,
	Burst,
	Toggle_Orbit,
	Toggle_Sprite_Sheet,
	Cycle_Bg,
	Clear,
	Preset_1,
	Preset_2,
	Preset_3,
	Preset_4,
	Preset_5,
	Quit,
}

Preset_Slot :: struct {
	label:  string,
	rel:    string,
	handle: framework.Config_Handle(framework.Particle_Config),
}

State :: struct {
	camera:         framework.Camera,
	particles:      framework.Particle_System,
	emitter:        framework.Particle_Emitter_Handle,
	flipbook_tex:   framework.Texture_Handle,
	presets:        [PRESET_COUNT]Preset_Slot,
	active_preset:  int,
	emitter_origin: framework.Vec2,
	orbit_enabled:  bool,
	orbit_time:     f32,
	force_flipbook: bool,
	bg_index:       int,
}

resolve_creator_file :: proc(host: ^framework.Host, rel_path: string) -> string {
	if local, err := filepath.join({"examples", "tools", "particle_creator", rel_path}, context.temp_allocator); err == nil && os.is_file(local) {
		return local
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if dev, err := filepath.join({base, "..", "..", "examples", "tools", "particle_creator", rel_path}, context.temp_allocator); err == nil && os.is_file(dev) {
			return dev
		}
	}
	return rel_path
}

// Create a 64x16 4-frame procedural sparkle flipbook texture for testing sprite-sheet presets.
create_demo_flipbook :: proc(host: ^framework.Host) -> (framework.Texture_Handle, bool) {
	FRAME_SZ :: 16
	FRAMES :: 4
	TEX_W :: FRAME_SZ * FRAMES
	TEX_H :: FRAME_SZ

	pixels: [TEX_W * TEX_H]framework.Color
	for f in 0 ..< FRAMES {
		cx := f32(FRAME_SZ) * 0.5
		cy := f32(FRAME_SZ) * 0.5
		for y in 0 ..< FRAME_SZ {
			dy := (f32(y) + 0.5) - cy
			for x in 0 ..< FRAME_SZ {
				dx := (f32(x) + 0.5) - cx
				ax := abs(dx)
				ay := abs(dy)
				col := framework.TRANSPARENT

				switch f {
				case 0:
					if ax + ay <= 3.5 {
						col = framework.WHITE
					}
				case 1:
					if (ax <= 1.5 && ay <= 6.5) || (ay <= 1.5 && ax <= 6.5) || (ax + ay <= 4.0) {
						col = framework.WHITE
					}
				case 2:
					if (ax <= 1.5 && ay <= 7.0) || (ay <= 1.5 && ax <= 7.0) || (abs(ax - ay) <= 1.2 && ax <= 4.5) {
						col = framework.WHITE
					}
				case 3:
					d := math.sqrt(dx * dx + dy * dy)
					if d >= 4.0 && d <= 6.5 {
						col = framework.WHITE
					}
				}
				pixels[y * TEX_W + f * FRAME_SZ + x] = col
			}
		}
	}

	return framework.create_texture_rgba(host, TEX_W, TEX_H, pixels[:], .Nearest, .Alpha, .Application)
}

select_preset :: proc(state: ^State, host: ^framework.Host, idx: int) {
	clamped := clamp(idx, 0, PRESET_COUNT - 1)
	if clamped == state.active_preset {
		return
	}
	state.active_preset = clamped
	host.inspector.selected_config = clamped
	framework.particles_clear(&state.particles)

	cfg, _, _ := framework.config_get(host, state.presets[clamped].handle)
	framework.particles_set_emitter_config(&state.particles, state.emitter, cfg)
	tex := state.flipbook_tex if (state.force_flipbook || cfg.frame_count > 1) else framework.Texture_Handle{}
	framework.particles_set_emitter_texture(&state.particles, state.emitter, tex)
	framework.particles_restart_emitter(&state.particles, state.emitter)
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	alloc := framework.host_allocators(host).world_allocator
	state.camera = framework.camera_bottom_left({VIEW_W, VIEW_H})
	// Position emitter in the open left preview area so the right-docked F4 inspector never blocks it.
	state.emitter_origin = {VIEW_W * 0.34, VIEW_H * 0.48}

	tex, ok_tex := create_demo_flipbook(host)
	if !ok_tex {
		return false
	}
	state.flipbook_tex = tex

	preset_defs := [PRESET_COUNT]struct {
		label: string,
		rel:   string,
	}{
		{"Fire", "presets/fire.cfg"},
		{"Spark Burst", "presets/spark_burst.cfg"},
		{"Magic Aura (Local)", "presets/magic_aura.cfg"},
		{"Smoke", "presets/smoke.cfg"},
		{"Sprite Flipbook", "presets/sprite_flipbook.cfg"},
	}

	for pd, i in preset_defs {
		path := resolve_creator_file(host, pd.rel)
		h, ok := framework.register_particle_config(host, path, framework.particle_config_default(), watch = true)
		if !ok {
			return false
		}
		state.presets[i] = {
			label  = pd.label,
			rel    = pd.rel,
			handle = h,
		}
	}

	framework.particles_init(&state.particles, alloc, 4096)

	initial_cfg, _, _ := framework.config_get(host, state.presets[0].handle)
	state.emitter = framework.particles_add_emitter(&state.particles, state.emitter_origin, initial_cfg)

	// Open the F4 inspector immediately so the creator workbench is ready on launch.
	framework.inspector_set_open(host, true)
	host.inspector.selected_config = 0
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}

	// Sync active preset whenever the user clicks a different .cfg tab inside the F4 inspector.
	if host.inspector.selected_config >= 0 && host.inspector.selected_config < PRESET_COUNT &&
	   host.inspector.selected_config != state.active_preset {
		select_preset(state, host, host.inspector.selected_config)
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Preset_1)) {
		select_preset(state, host, 0)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Preset_2)) {
		select_preset(state, host, 1)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Preset_3)) {
		select_preset(state, host, 2)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Preset_4)) {
		select_preset(state, host, 3)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Preset_5)) {
		select_preset(state, host, 4)
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Orbit)) {
		state.orbit_enabled = !state.orbit_enabled
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Sprite_Sheet)) {
		state.force_flipbook = !state.force_flipbook
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Cycle_Bg)) {
		state.bg_index = (state.bg_index + 1) % 3
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Clear)) {
		framework.particles_clear(&state.particles)
	}

	// Always push live config from the F4 inspector / disk hot-reload into the preview emitter.
	cfg, _, _ := framework.config_get(host, state.presets[state.active_preset].handle)
	framework.particles_set_emitter_config(&state.particles, state.emitter, cfg)
	tex := state.flipbook_tex if (state.force_flipbook || cfg.frame_count > 1) else framework.Texture_Handle{}
	framework.particles_set_emitter_texture(&state.particles, state.emitter, tex)

	// Allow dragging the emitter around the preview viewport when the inspector doesn't own the mouse.
	if !framework.inspector_wants_mouse(host) && framework.action_value(tick.input, framework.Action_Id(Action.Drag_Emitter)) > 0.5 {
		if world_ptr, inside := framework.pointer_world_position(tick.input, state.camera); inside {
			state.emitter_origin = world_ptr
		}
	}

	emitter_pos := state.emitter_origin
	if state.orbit_enabled {
		state.orbit_time += tick.dt
		emitter_pos += {math.cos(state.orbit_time * 2.1) * 70, math.sin(state.orbit_time * 2.1) * 45}
	}
	framework.particles_set_emitter_pos(&state.particles, state.emitter, emitter_pos)

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Burst)) {
		em := framework.particles_resolve_emitter(&state.particles, state.emitter)
		if em != nil && (!em.active || cfg.emit_rate <= 0) {
			framework.particles_restart_emitter(&state.particles, state.emitter)
		} else {
			_ = framework.particles_emitter_burst(&state.particles, state.emitter)
		}
	}

	framework.particles_update(&state.particles, tick.dt)
	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	font := framework.host_default_font(host)
	bgs := [3]framework.Color{framework.OBSIDIAN, framework.SLATE_DARK, framework.LIGHT_SLATE_GRAY}
	bg := bgs[state.bg_index]

	if !framework.begin_world_pass(target, state.camera, bg) {
		return false
	}

	// Draw subtle reference grid over the preview area.
	grid_col := framework.color_with_alpha(framework.WHITE, 22 if state.bg_index < 2 else 45)
	for x := f32(32); x < VIEW_W; x += 32 {
		_ = framework.draw_line(target, {x, 0}, {x, VIEW_H}, grid_col)
	}
	for y := f32(32); y < VIEW_H; y += 32 {
		_ = framework.draw_line(target, {0, y}, {VIEW_W, y}, grid_col)
	}

	// Draw emitter origin marker and spawn-shape guide.
	em := framework.particles_resolve_emitter(&state.particles, state.emitter)
	if em != nil {
		ep := framework.vec2_lerp(em.prev_position, em.position, frame.alpha)
		guide := framework.color_with_alpha(framework.CYAN, 110)
		_ = framework.draw_line(target, ep - {6, 0}, ep + {6, 0}, guide)
		_ = framework.draw_line(target, ep - {0, 6}, ep + {0, 6}, guide)

		#partial switch em.config.shape {
		case .Box:
			w := abs(em.config.shape_size[0])
			h := abs(em.config.shape_size[1])
			_ = framework.draw_rect_outline(target, {ep[0] - w * 0.5, ep[1] - h * 0.5, w, h}, guide)
		case .Circle:
			rx := abs(em.config.shape_size[0])
			ry := abs(em.config.shape_size[1]) if abs(em.config.shape_size[1]) > 0 else rx
			_ = framework.draw_rect_outline(target, {ep[0] - rx, ep[1] - ry, rx * 2, ry * 2}, guide)
		case .Ring:
			outer_r := abs(em.config.shape_size[0])
			inner_r := clamp(abs(em.config.shape_size[1]), f32(0), outer_r)
			_ = framework.draw_rect_outline(target, {ep[0] - outer_r, ep[1] - outer_r, outer_r * 2, outer_r * 2}, guide)
			if inner_r > 0 {
				_ = framework.draw_rect_outline(target, {ep[0] - inner_r, ep[1] - inner_r, inner_r * 2, inner_r * 2}, framework.color_with_alpha(framework.GOLD, 95))
			}
		}
	}

	if !framework.particles_draw(target, &state.particles, frame.alpha) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	preset := state.presets[state.active_preset]
	cfg, _, _ := framework.config_get(host, preset.handle)
	text_fg := framework.WHITE if state.bg_index < 2 else framework.BLACK
	accent := framework.GOLD if state.bg_index < 2 else framework.NAVY

	hud_x := f32(12)
	_ = framework.draw_text(
		target,
		font,
		{hud_x, 10},
		fmt.tprintf("Particle Creator [%d]: %s", state.active_preset + 1, preset.label),
		{color = accent},
	)
	_ = framework.draw_text(
		target,
		font,
		{hud_x, 22},
		fmt.tprintf(
			"Active: %d/%d | %v | %s",
			framework.particles_count(&state.particles),
			framework.particles_capacity(&state.particles),
			cfg.space,
			"Flipbook 4f" if (state.force_flipbook || cfg.frame_count > 1) else fmt.tprintf("%v", cfg.visual),
		),
		{color = text_fg},
	)
	_ = framework.draw_text(
		target,
		font,
		{hud_x, 34},
		fmt.tprintf(
			"Loop: %s | Dur: %.2fs | Orbit: %s",
			"ON" if cfg.loop else "OFF",
			cfg.duration,
			"ON" if state.orbit_enabled else "OFF",
		),
		{color = text_fg},
	)
	_ = framework.draw_text(
		target,
		font,
		{hud_x, VIEW_H - 40},
		"Drag: Move Emitter | Space/RMB: Burst",
		{color = text_fg},
	)
	_ = framework.draw_text(
		target,
		font,
		{hud_x, VIEW_H - 28},
		"1-5: Presets | M: Orbit | T: Flipbook",
		{color = text_fg},
	)
	_ = framework.draw_text(
		target,
		font,
		{hud_x, VIEW_H - 16},
		"B: Bg | C: Clear | F4: Inspector (Save)",
		{color = text_fg},
	)

	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	if framework.texture_handle_valid(state.flipbook_tex) {
		_ = framework.destroy_texture(host, state.flipbook_tex)
		state.flipbook_tex = {}
	}
}

main :: proc() {
	game := framework.Game(State){
		init     = init,
		update   = update,
		draw     = draw,
		shutdown = shutdown,
	}

	bindings := [?]framework.Action_Binding{
		{action = framework.Action_Id(Action.Drag_Emitter), control = .Mouse_Left},
		{action = framework.Action_Id(Action.Burst), control = .Key_Space},
		{action = framework.Action_Id(Action.Burst), control = .Mouse_Right},
		{action = framework.Action_Id(Action.Toggle_Orbit), control = .Key_M},
		{action = framework.Action_Id(Action.Toggle_Sprite_Sheet), control = .Key_T},
		{action = framework.Action_Id(Action.Cycle_Bg), control = .Key_B},
		{action = framework.Action_Id(Action.Clear), control = .Key_C},
		{action = framework.Action_Id(Action.Preset_1), control = .Key_1},
		{action = framework.Action_Id(Action.Preset_2), control = .Key_2},
		{action = framework.Action_Id(Action.Preset_3), control = .Key_3},
		{action = framework.Action_Id(Action.Preset_4), control = .Key_4},
		{action = framework.Action_Id(Action.Preset_5), control = .Key_5},
		{action = framework.Action_Id(Action.Quit), control = .Key_Escape},
	}

	cfg := framework.Run_Config{
		title          = "MonOdin - Particle Creator",
		width          = 1280,
		height         = 720,
		logical_width  = VIEW_W,
		logical_height = VIEW_H,
		render_mode    = .Direct,
		action_count   = len(Action),
		bindings       = bindings[:],
	}

	_ = framework.run(game, cfg)
}
