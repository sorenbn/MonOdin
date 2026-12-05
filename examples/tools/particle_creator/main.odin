package main

import "../../../framework"
import imgui "../../../third_party/imgui"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"
import "core:strings"

// Particle Creator Studio
// Live interactive Dear ImGui workbench for designing MonOdin Particle_Config .cfg prefabs.
// Edit every parameter with draggable/typeable sliders, HSV color wheels, and dropdowns,
// test World vs Local space with mouse drag or auto-orbit, and Save / Export .cfg prefabs.

when !framework.DEV_TOOLS_ENABLED {
	_ :: imgui.Vec2
	_ :: fmt.Info
	_ :: strings.Builder
}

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
	camera:           framework.Camera,
	particles:        framework.Particle_System,
	emitter:          framework.Particle_Emitter_Handle,
	flipbook_tex:     framework.Texture_Handle,
	presets:          [PRESET_COUNT]Preset_Slot,
	active_preset:    int,
	emitter_origin:   framework.Vec2,
	orbit_enabled:    bool,
	orbit_time:       f32,
	force_flipbook:   bool,
	bg_index:         int,
	save_as_buf:      [128]u8,
	status_buf:       [160]u8,
	status_len:       int,
	status_is_error:  bool,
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

resolve_presets_dir :: proc(host: ^framework.Host) -> string {
	if local, err := filepath.join({"examples", "tools", "particle_creator", "presets"}, context.temp_allocator); err == nil && os.is_dir(local) {
		return local
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if dev, err := filepath.join({base, "..", "..", "examples", "tools", "particle_creator", "presets"}, context.temp_allocator); err == nil && os.is_dir(dev) {
			return dev
		}
	}
	return "presets"
}

set_creator_status :: proc(state: ^State, msg: string, is_error: bool) {
	n := min(len(msg), len(state.status_buf))
	if n > 0 {
		copy(state.status_buf[:n], msg[:n])
	}
	state.status_len = n
	state.status_is_error = is_error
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

// Generic Dear ImGui enum dropdown helper.
imgui_enum_combo :: proc(label: cstring, val: ^$E) -> bool {
	when framework.DEV_TOOLS_ENABLED {
		preview := fmt.ctprintf("%v", val^)
		changed := false
		if imgui.BeginCombo(label, preview) {
			for ev in E {
				is_sel := ev == val^
				item := fmt.ctprintf("%v", ev)
				if imgui.Selectable(item, is_sel) && !is_sel {
					val^ = ev
					changed = true
				}
				if is_sel {
					imgui.SetItemDefaultFocus()
				}
			}
			imgui.EndCombo()
		}
		return changed
	} else {
		_ = label
		_ = val
		return false
	}
}

// Dear ImGui HSV color wheel + alpha editor for framework.Color.
imgui_color_wheel :: proc(label: cstring, col: ^framework.Color) -> bool {
	when framework.DEV_TOOLS_ENABLED {
		c4 := [4]f32{
			f32(col[0]) / 255.0,
			f32(col[1]) / 255.0,
			f32(col[2]) / 255.0,
			f32(col[3]) / 255.0,
		}
		flags := imgui.ColorEditFlags{.PickerHueWheel, .AlphaBar, .AlphaPreviewHalf, .Uint8}
		if imgui.ColorEdit4(label, &c4, flags) {
			col^ = {
				u8(clamp(math.round(c4[0] * 255.0), 0, 255)),
				u8(clamp(math.round(c4[1] * 255.0), 0, 255)),
				u8(clamp(math.round(c4[2] * 255.0), 0, 255)),
				u8(clamp(math.round(c4[3] * 255.0), 0, 255)),
			}
			return true
		}
		return false
	} else {
		_ = label
		_ = col
		return false
	}
}

// Dedicated Dear ImGui Particle Creator Studio panel docked on the right side of the window.
draw_creator_imgui :: proc(user_data: rawptr, host: ^framework.Host) {
	when framework.DEV_TOOLS_ENABLED {
		state := (^State)(user_data)
		if state == nil {
			return
		}

		win_sz := host.platform.window_size
		panel_w := min(f32(430), f32(win_sz[0]) * 0.44)
		panel_h := f32(win_sz[1]) - 24
		imgui.SetNextWindowPos({f32(win_sz[0]) - panel_w - 12, 12}, .FirstUseEver)
		imgui.SetNextWindowSize({panel_w, panel_h}, .FirstUseEver)

		if !imgui.Begin("Particle Creator Studio") {
			imgui.End()
			return
		}
		defer imgui.End()

		// Preset selector buttons
		for i in 0 ..< PRESET_COUNT {
			if i > 0 && i != 3 {
				imgui.SameLine()
			}
			is_active := i == state.active_preset
			if is_active {
				imgui.PushStyleColorImVec4(.Button, {0.22, 0.45, 0.72, 1.0})
			}
			lbl := fmt.ctprintf("%d: %s", i + 1, state.presets[i].label)
			if imgui.Button(lbl) {
				select_preset(state, host, i)
			}
			if is_active {
				imgui.PopStyleColor()
			}
		}

		preset := state.presets[state.active_preset]
		cfg, _, _ := framework.config_get(host, preset.handle)
		dirty := false

		imgui.Separator()

		// Quick actions bar
		if imgui.Button("Burst / Restart") {
			em := framework.particles_resolve_emitter(&state.particles, state.emitter)
			if em != nil && (!em.active || cfg.emit_rate <= 0) {
				framework.particles_restart_emitter(&state.particles, state.emitter)
			} else {
				_ = framework.particles_emitter_burst(&state.particles, state.emitter)
			}
		}
		imgui.SameLine()
		if imgui.Button("Clear") {
			framework.particles_clear(&state.particles)
		}
		imgui.SameLine()
		_ = imgui.Checkbox("Orbit", &state.orbit_enabled)
		imgui.SameLine()
		_ = imgui.Checkbox("4f Sheet", &state.force_flipbook)

		bg_names := [3]cstring{"Obsidian (Dark)", "Slate Dark", "Light Slate"}
		if imgui.BeginCombo("Backdrop", bg_names[state.bg_index]) {
			for b_lbl, bi in bg_names {
				if imgui.Selectable(b_lbl, bi == state.bg_index) {
					state.bg_index = bi
				}
			}
			imgui.EndCombo()
		}

		// Save & Save As .cfg prefab bar
		imgui.Separator()
		if imgui.Button("Save Prefab") {
			res := framework.config_save(host, preset.handle, .Force_Overwrite)
			if res == .Saved {
				set_creator_status(state, fmt.tprintf("Saved %s", preset.rel), false)
			} else {
				set_creator_status(state, "Failed to save preset file.", true)
			}
		}
		imgui.SameLine()
		if imgui.Button("Reload") {
			framework.reload_configs_now(host)
			set_creator_status(state, "Reloaded preset from disk.", false)
		}
		imgui.SameLine()
		imgui.TextDisabled("%d / %d", i32(framework.particles_count(&state.particles)), i32(framework.particles_capacity(&state.particles)))

		imgui.SetNextItemWidth(imgui.GetContentRegionAvail().x - 96)
		_ = imgui.InputText("##SaveAsName", cstring(&state.save_as_buf[0]), len(state.save_as_buf))
		imgui.SameLine()
		if imgui.Button("Save As .cfg") {
			raw_name := strings.trim_space(string(cstring(&state.save_as_buf[0])))
			if len(raw_name) == 0 {
				set_creator_status(state, "Enter a filename (e.g. explosion.cfg).", true)
			} else {
				fname := raw_name if strings.has_suffix(raw_name, ".cfg") else fmt.tprintf("%s.cfg", raw_name)
				dir := resolve_presets_dir(host)
				out_path, j_err := filepath.join({dir, fname}, context.temp_allocator)
				if j_err != nil {
					set_creator_status(state, "Invalid export path.", true)
				} else if formatted, ok_fmt := framework.format_config_to_string(host, preset.handle.id, context.temp_allocator); ok_fmt {
					if w_err := os.write_entire_file(out_path, transmute([]u8)formatted); w_err == nil {
						set_creator_status(state, fmt.tprintf("Exported %s", out_path), false)
					} else {
						set_creator_status(state, fmt.tprintf("Write failed: %v", w_err), true)
					}
				}
			}
		}

		if state.status_len > 0 {
			msg := strings.clone_to_cstring(string(state.status_buf[:state.status_len]), context.temp_allocator)
			col := imgui.Vec4{1.0, 0.45, 0.45, 1.0} if state.status_is_error else imgui.Vec4{0.42, 0.92, 0.62, 1.0}
			imgui.TextColored(col, "%s", msg)
		}

		imgui.Separator()

		// Grouped collapsible parameter editors
		if imgui.BeginChild("ParticleParamsScroll", {0, 0}) {
			if imgui.CollapsingHeader("Emission & Timing", {.DefaultOpen}) {
				dirty = imgui_enum_combo("Shape", &cfg.shape) || dirty
				dirty = imgui.DragFloat2("Shape Size", &cfg.shape_size, 0.5, 0, 300, "%.1f") || dirty
				dirty = imgui_enum_combo("Space", &cfg.space) || dirty
				dirty = imgui.SliderFloat("Emit Rate (/s)", &cfg.emit_rate, 0, 300, "%.1f") || dirty
				bc := i32(cfg.burst_count)
				if imgui.SliderInt("Burst Count", &bc, 0, 200) {
					cfg.burst_count = int(bc)
					dirty = true
				}
				dirty = imgui.SliderFloat("Duration (s)", &cfg.duration, 0, 10, "%.2f") || dirty
				dirty = imgui.Checkbox("Loop", &cfg.loop) || dirty
			}

			if imgui.CollapsingHeader("Motion & Gravity", {.DefaultOpen}) {
				dirty = imgui.SliderFloat("Lifetime Min", &cfg.lifetime_min, 0.05, 5.0, "%.2f s") || dirty
				dirty = imgui.SliderFloat("Lifetime Max", &cfg.lifetime_max, 0.05, 5.0, "%.2f s") || dirty
				dirty = imgui.SliderFloat("Speed Min", &cfg.speed_min, 0, 500, "%.1f") || dirty
				dirty = imgui.SliderFloat("Speed Max", &cfg.speed_max, 0, 500, "%.1f") || dirty
				dirty = imgui.SliderFloat("Angle Min", &cfg.angle_min_deg, 0, 360, "%.0f deg") || dirty
				dirty = imgui.SliderFloat("Angle Max", &cfg.angle_max_deg, 0, 360, "%.0f deg") || dirty
				dirty = imgui.DragFloat2("Gravity (X, Y)", &cfg.gravity, 2.0, -1000, 1000, "%.1f") || dirty
				dirty = imgui.SliderFloat("Drag", &cfg.drag, 0, 12, "%.2f") || dirty
				dirty = imgui.Checkbox("Align to Velocity", &cfg.align_to_velocity) || dirty
				if !cfg.align_to_velocity {
					dirty = imgui.SliderFloat("Rot Min", &cfg.rotation_min_deg, 0, 360, "%.0f deg") || dirty
					dirty = imgui.SliderFloat("Rot Max", &cfg.rotation_max_deg, 0, 360, "%.0f deg") || dirty
					dirty = imgui.SliderFloat("Ang Vel Min", &cfg.angular_vel_min_deg, -360, 360, "%.0f deg/s") || dirty
					dirty = imgui.SliderFloat("Ang Vel Max", &cfg.angular_vel_max_deg, -360, 360, "%.0f deg/s") || dirty
				}
			}

			if imgui.CollapsingHeader("Size & Color", {.DefaultOpen}) {
				dirty = imgui.SliderFloat("Size Start Min", &cfg.size_start_min, 0.5, 96, "%.1f") || dirty
				dirty = imgui.SliderFloat("Size Start Max", &cfg.size_start_max, 0.5, 96, "%.1f") || dirty
				dirty = imgui.SliderFloat("Size End Min", &cfg.size_end_min, 0, 96, "%.1f") || dirty
				dirty = imgui.SliderFloat("Size End Max", &cfg.size_end_max, 0, 96, "%.1f") || dirty
				dirty = imgui_enum_combo("Size Ease", &cfg.size_ease) || dirty
				dirty = imgui.SliderFloat("Aspect Ratio", &cfg.aspect, 0.1, 6.0, "%.2f") || dirty
				dirty = imgui_color_wheel("Color Start", &cfg.color_start) || dirty
				dirty = imgui_color_wheel("Color End", &cfg.color_end) || dirty
				dirty = imgui_enum_combo("Color Ease", &cfg.color_ease) || dirty
			}

			if imgui.CollapsingHeader("Visuals & Flipbook") {
				dirty = imgui_enum_combo("Built-in Visual", &cfg.visual) || dirty
				dirty = imgui_enum_combo("Blend Mode", &cfg.blend) || dirty
				dirty = imgui_enum_combo("Filter", &cfg.filter) || dirty
				dirty = imgui.DragFloat4("Frame Rect", &cfg.frame_rect, 1, 0, 2048, "%.0f") || dirty
				fc := i32(cfg.frame_count)
				if imgui.SliderInt("Frame Count", &fc, 1, 16) {
					cfg.frame_count = int(fc)
					dirty = true
				}
				fcols := i32(cfg.frame_cols)
				if imgui.SliderInt("Frame Cols", &fcols, 0, 16) {
					cfg.frame_cols = int(fcols)
					dirty = true
				}
				dirty = imgui.SliderFloat("Flipbook FPS", &cfg.frame_fps, 0, 60, "%.1f") || dirty
				dirty = imgui.Checkbox("Animate Frames", &cfg.animate_frames) || dirty
				dirty = imgui.Checkbox("Random Start Frame", &cfg.random_start_frame) || dirty
			}
		}
		imgui.EndChild()

		if dirty {
			err_msg, ok := framework.config_set(host, preset.handle, cfg)
			if !ok {
				set_creator_status(state, err_msg, true)
			}
		}
	} else {
		_ = user_data
		_ = host
	}
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	alloc := framework.host_allocators(host).world_allocator
	state.camera = framework.camera_bottom_left({VIEW_W, VIEW_H})
	// Position emitter in the open left preview area beside the right-docked studio panel.
	state.emitter_origin = {VIEW_W * 0.32, VIEW_H * 0.48}

	default_export := "my_particle.cfg"
	copy(state.save_as_buf[:len(default_export)], default_export)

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
		{"Magic Aura", "presets/magic_aura.cfg"},
		{"Smoke", "presets/smoke.cfg"},
		{"Flipbook", "presets/sprite_flipbook.cfg"},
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

	// Register our dedicated ImGui studio panel (F4 generic inspector remains available on demand).
	framework.set_imgui_draw_callback(host, state, draw_creator_imgui)
	return true
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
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

	// Push live config from ImGui / disk hot-reload into the preview emitter.
	cfg, _, _ := framework.config_get(host, state.presets[state.active_preset].handle)
	framework.particles_set_emitter_config(&state.particles, state.emitter, cfg)
	tex := state.flipbook_tex if (state.force_flipbook || cfg.frame_count > 1) else framework.Texture_Handle{}
	framework.particles_set_emitter_texture(&state.particles, state.emitter, tex)

	// Allow dragging the emitter around the preview viewport when ImGui doesn't own the mouse.
	if !framework.imgui_wants_mouse(host) && framework.action_value(tick.input, framework.Action_Id(Action.Drag_Emitter)) > 0.5 {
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

	text_fg := framework.WHITE if state.bg_index < 2 else framework.BLACK
	_ = framework.draw_text(
		target,
		font,
		{12, VIEW_H - 16},
		"Drag: Move Emitter | Space/RMB: Burst | 1-5: Presets | M: Orbit",
		{color = text_fg},
	)

	return framework.end_screen_pass(target)
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	framework.set_imgui_draw_callback(host, nil, nil)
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
