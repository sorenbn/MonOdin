package framework

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:path/filepath"
import "core:strings"

// Active tab shown by the built-in pure-Odin in-game inspector.
Inspector_Tab :: enum {
	Configs,
	Entities,
}

// One key-value detail row supplied by game code for a selected entity in draw_inspector.
Inspector_Row :: struct {
	label: string,
	value: string,
	color: Color, // Zero color uses default light foreground.
}

// Summary entry describing one live entity for the Entity tab of draw_inspector.
Inspector_Entity_Entry :: struct {
	id:       Entity_Id,
	name:     string,
	tag:      string,
	position: [2]f32,
	size:     [2]f32,
	active:   bool,
}

// Optional callbacks letting any game expose its entities and custom fields to the
// Entity tab of draw_inspector. Leave zeroed for Config-only inspection.
Inspector_Entity_Hooks :: struct {
	user_data:     rawptr,
	list_entities: proc(user_data: rawptr, out: ^[dynamic]Inspector_Entity_Entry),
	inspect_rows:  proc(user_data: rawptr, id: Entity_Id, out: ^[dynamic]Inspector_Row),
}

// Host-owned state for the pure-Odin immediate-mode config/entity inspector.
// Zero per-frame heap allocations; all transient UI formatting uses context.temp_allocator.
Inspector_State :: struct {
	open:             bool,
	tab:              Inspector_Tab,
	panel_rect:       Rect,
	custom_pos:       bool,
	dragging_panel:   bool,
	drag_offset:      [2]f32,
	selected_config:  int,
	selected_entity:  Entity_Id,
	scroll_y:         f32,
	scroll_content_h: f32,
	active_slider_id: u64,
	wants_mouse:      bool,
	status_buf:       [160]u8,
	status_len:       int,
	status_is_error:  bool,
	status_conflict:  bool,
	status_until_ns:  u64,
}

// Register optional entity listing and row callbacks used by the Host-owned F4 inspector.
// Call once in init (or pass zeroed hooks to detach). No-op when DEV_TOOLS_ENABLED is false.
set_inspector_entity_hooks :: proc(host: ^Host, hooks: Inspector_Entity_Hooks) {
	when DEV_TOOLS_ENABLED {
		if host != nil {
			host.inspector_hooks = hooks
		}
	} else {
		_ = host
		_ = hooks
	}
}

// Open or close the in-game inspector panel. No-op when DEV_TOOLS_ENABLED is false.
inspector_set_open :: proc(host: ^Host, open: bool) {
	when DEV_TOOLS_ENABLED {
		if host == nil {
			return
		}
		host.inspector.open = open
		if !open {
			host.inspector.dragging_panel = false
			host.inspector.active_slider_id = 0
			host.inspector.wants_mouse = false
		}
	} else {
		_ = host
		_ = open
	}
}

// Toggle the in-game inspector open/closed and return the new open state.
// Always returns false when DEV_TOOLS_ENABLED is false.
inspector_toggle :: proc(host: ^Host) -> bool {
	when DEV_TOOLS_ENABLED {
		if host == nil {
			return false
		}
		inspector_set_open(host, !host.inspector.open)
		return host.inspector.open
	} else {
		_ = host
		return false
	}
}

// Return whether the in-game inspector is currently open.
// Always returns false when DEV_TOOLS_ENABLED is false.
inspector_is_open :: proc(host: ^Host) -> bool {
	when DEV_TOOLS_ENABLED {
		return host != nil && host.inspector.open
	} else {
		_ = host
		return false
	}
}

// Return whether the inspector currently owns pointer hover or an active drag/slider.
// Game code can check this to avoid triggering world clicks while interacting with the panel.
inspector_wants_mouse :: proc(host: ^Host) -> bool {
	when DEV_TOOLS_ENABLED {
		return host != nil && host.inspector.open && host.inspector.wants_mouse
	} else {
		_ = host
		return false
	}
}

// Programmatically select an entity in the inspector's Entity tab.
inspector_select_entity :: proc(host: ^Host, id: Entity_Id) {
	when DEV_TOOLS_ENABLED {
		if host != nil {
			host.inspector.selected_entity = id
		}
	} else {
		_ = host
		_ = id
	}
}

// Return the currently selected Entity_Id in the inspector (zero if none).
inspector_selected_entity :: proc(host: ^Host) -> Entity_Id {
	when DEV_TOOLS_ENABLED {
		if host != nil {
			return host.inspector.selected_entity
		}
		return {}
	} else {
		_ = host
		return {}
	}
}

// Pick the topmost entity whose {position, size} AABB contains world_pos (using hooks.list_entities),
// select it in the inspector, and switch to the Entities tab if found.
inspector_pick_entity_at :: proc(
	host: ^Host,
	world_pos: [2]f32,
	hooks: Inspector_Entity_Hooks,
) -> (
	Entity_Id,
	bool,
) {
	when DEV_TOOLS_ENABLED {
		if host == nil || hooks.list_entities == nil {
			return {}, false
		}

		entries := make([dynamic]Inspector_Entity_Entry, 0, 32, context.temp_allocator)
		hooks.list_entities(hooks.user_data, &entries)

		for i := len(entries) - 1; i >= 0; i -= 1 {
			e := entries[i]
			w := max(e.size[0], f32(8))
			h := max(e.size[1], f32(8))
			if world_pos[0] >= e.position[0] &&
			   world_pos[0] <= e.position[0] + w &&
			   world_pos[1] >= e.position[1] &&
			   world_pos[1] <= e.position[1] + h {
				host.inspector.selected_entity = e.id
				host.inspector.tab = .Entities
				return e.id, true
			}
		}
		return {}, false
	} else {
		_ = host
		_ = world_pos
		_ = hooks
		return {}, false
	}
}

// Internal helper: store a short status toast message inside Inspector_State without heap allocation.
inspector_set_status :: proc(
	st: ^Inspector_State,
	msg: string,
	is_error: bool,
	conflict: bool,
	duration_ns: u64 = 4_000_000_000,
) {
	n := min(len(msg), len(st.status_buf))
	if n > 0 {
		copy(st.status_buf[:n], msg[:n])
	}
	st.status_len = n
	st.status_is_error = is_error
	st.status_conflict = conflict
	st.status_until_ns = platform_time() + duration_ns
}

// Internal helper: return whether point lies inside rect.
inspector_pt_in_rect :: proc(pt: [2]f32, r: Rect) -> bool {
	return pt[0] >= r.x && pt[0] <= r.x + r.w && pt[1] >= r.y && pt[1] <= r.y + r.h
}

// Internal helper: build a stable widget ID from config index, field index, and sub-element index.
inspector_widget_id :: proc(config_idx, field_idx, sub_idx: int) -> u64 {
	return (u64(u32(config_idx) + 1) << 32) | (u64(u16(field_idx) + 1) << 16) | u64(u16(sub_idx) + 1)
}

// Internal helper: write a scalar numeric value back into a candidate config field pointer.
inspector_write_scalar_f64 :: proc(ptr: rawptr, kind: Config_Field_Kind, size: int, val: f64) -> bool {
	switch kind {
	case .Float:
		if size == 4 {
			(^f32)(ptr)^ = f32(val)
			return true
		}
		if size == 8 {
			(^f64)(ptr)^ = val
			return true
		}
	case .Int:
		rounded := i64(math.round(val))
		switch size {
		case 1:
			(^i8)(ptr)^ = i8(clamp(rounded, i64(min(i8)), i64(max(i8))))
			return true
		case 2:
			(^i16)(ptr)^ = i16(clamp(rounded, i64(min(i16)), i64(max(i16))))
			return true
		case 4:
			(^i32)(ptr)^ = i32(clamp(rounded, i64(min(i32)), i64(max(i32))))
			return true
		case 8:
			(^i64)(ptr)^ = rounded
			return true
		}
	case .Uint:
		clamped := max(math.round(val), f64(0))
		switch size {
		case 1:
			(^u8)(ptr)^ = u8(min(clamped, f64(max(u8))))
			return true
		case 2:
			(^u16)(ptr)^ = u16(min(clamped, f64(max(u16))))
			return true
		case 4:
			(^u32)(ptr)^ = u32(min(clamped, f64(max(u32))))
			return true
		case 8:
			(^u64)(ptr)^ = u64(clamped)
			return true
		}
	case .Bool, .String, .Enum, .Array_Float, .Array_Int, .Array_Uint:
	}
	return false
}

// Internal helper: read a single numeric array component at index comp_idx as f64.
inspector_read_array_elem_f64 :: proc(ptr: rawptr, f: Config_Field_Meta, comp_idx: int) -> f64 {
	elem_sz := f.size / max(f.elem_count, 1)
	ep := rawptr(uintptr(ptr) + uintptr(comp_idx * elem_sz))
	switch f.kind {
	case .Array_Float:
		return f64((^f32)(ep)^) if elem_sz == 4 else (^f64)(ep)^
	case .Array_Int:
		switch elem_sz {
		case 1:
			return f64((^i8)(ep)^)
		case 2:
			return f64((^i16)(ep)^)
		case 4:
			return f64((^i32)(ep)^)
		case 8:
			return f64((^i64)(ep)^)
		}
	case .Array_Uint:
		switch elem_sz {
		case 1:
			return f64((^u8)(ep)^)
		case 2:
			return f64((^u16)(ep)^)
		case 4:
			return f64((^u32)(ep)^)
		case 8:
			return f64((^u64)(ep)^)
		}
	case .Float, .Int, .Uint, .Bool, .String, .Enum:
	}
	return 0
}

// Internal helper: write a single numeric array component at index comp_idx.
inspector_write_array_elem_f64 :: proc(ptr: rawptr, f: Config_Field_Meta, comp_idx: int, val: f64) {
	elem_sz := f.size / max(f.elem_count, 1)
	ep := rawptr(uintptr(ptr) + uintptr(comp_idx * elem_sz))
	switch f.kind {
	case .Array_Float:
		if elem_sz == 4 {
			(^f32)(ep)^ = f32(val)
		} else {
			(^f64)(ep)^ = val
		}
	case .Array_Int:
		_ = inspector_write_scalar_f64(ep, .Int, elem_sz, val)
	case .Array_Uint:
		_ = inspector_write_scalar_f64(ep, .Uint, elem_sz, val)
	case .Float, .Int, .Uint, .Bool, .String, .Enum:
	}
}

// Internal helper: draw a compact clickable button in native window pixels and return true on click.
inspector_button :: proc(
	draw: ^Draw,
	font: Font_Handle,
	rect: Rect,
	label: string,
	mouse: Native_Mouse,
	scale: f32,
	clip: Maybe(Rect),
	bg: Color,
	bg_hover: Color,
	border: Color,
	fg: Color,
) -> (
	clicked: bool,
	ok: bool,
) {
	hovered := mouse.inside && inspector_pt_in_rect(mouse.position, rect)
	if c, has_c := clip.?; has_c && !inspector_pt_in_rect(mouse.position, c) {
		hovered = false
	}

	fill := bg_hover if hovered else bg
	if !draw_solid_rect(draw, rect, fill) || !draw_rect_outline(draw, rect, border) {
		return false, false
	}

	text_sz := measure_text(draw.host, font, label, scale)
	tx := rect.x + max((rect.w - text_sz[0]) * 0.5, f32(2))
	ty := rect.y + max((rect.h - text_sz[1]) * 0.5, f32(1))
	if !draw_text(draw, font, {tx, ty}, label, {scale = scale, color = fg}) {
		return false, false
	}

	return hovered && mouse.left_pressed, true
}

// Internal helper: apply a mutated candidate buffer through config_apply_bytes and surface any error.
inspector_commit_candidate :: proc(host: ^Host, id: Config_Id, cand: []u8) {
	err_msg, ok := config_apply_bytes(host, id, cand)
	if !ok {
		inspector_set_status(&host.inspector, err_msg, is_error = true, conflict = false)
	}
}

// Internal helper: step an enum field forward or backward by delta (+1 or -1).
inspector_step_enum :: proc(ptr: rawptr, f: Config_Field_Meta, delta: int) -> bool {
	ti := runtime.type_info_base(type_info_of(f.type_id))
	enum_info, ok := ti.variant.(runtime.Type_Info_Enum)
	if !ok || len(enum_info.values) == 0 {
		return false
	}

	cur_val: i64
	switch f.size {
	case 1:
		cur_val = i64((^i8)(ptr)^)
	case 2:
		cur_val = i64((^i16)(ptr)^)
	case 4:
		cur_val = i64((^i32)(ptr)^)
	case 8:
		cur_val = (^i64)(ptr)^
	case:
		return false
	}

	cur_idx := 0
	for ev, i in enum_info.values {
		if i64(ev) == cur_val {
			cur_idx = i
			break
		}
	}

	n := len(enum_info.values)
	next_idx := ((cur_idx + delta) % n + n) % n
	next_val := i64(enum_info.values[next_idx])
	switch f.size {
	case 1:
		(^i8)(ptr)^ = i8(next_val)
	case 2:
		(^i16)(ptr)^ = i16(next_val)
	case 4:
		(^i32)(ptr)^ = i32(next_val)
	case 8:
		(^i64)(ptr)^ = next_val
	}
	return true
}

// Internal helper: return display label for one Config_Reload_Policy.
inspector_policy_label :: proc(policy: Config_Reload_Policy) -> string {
	switch policy {
	case .Immediate:
		return "Immediate"
	case .On_Spawn:
		return "On_Spawn"
	case .On_Reset:
		return "On_Reset"
	}
	return "Immediate"
}

// Internal helper: pick a comfortable stepper increment for a numeric field without slider bounds.
inspector_default_step :: proc(kind: Config_Field_Kind, cur: f64) -> f64 {
	if kind == .Int || kind == .Uint || kind == .Array_Int || kind == .Array_Uint {
		return 1
	}
	mag := abs(cur)
	if mag >= 100 {
		return 10
	}
	if mag >= 10 {
		return 1
	}
	return 0.1
}

// Draw and update the built-in pure-Odin in-game Config & Entity Inspector panel in crisp
// native window pixels. Compiles out to a zero-cost no-op when DEV_TOOLS_ENABLED is false
// (default in Release builds; opt in with `-define:MONODIN_DEV_TOOLS=true` / `-DevTools`).
//
// Safe to call at the end of draw() after gameplay and HUD passes. Suppresses draw stats
// automatically so dev UI never skews gameplay batch or submission counters.
draw_inspector :: proc(
	draw: ^Draw,
	host: ^Host,
	entities: Inspector_Entity_Hooks = {},
) -> bool {
	when !DEV_TOOLS_ENABLED {
		_ = draw
		_ = host
		_ = entities
		return true
	} else {
		if draw == nil || host == nil {
			return false
		}

		st := &host.inspector
		if !st.open {
			st.wants_mouse = false
			st.dragging_panel = false
			st.active_slider_id = 0
			return true
		}

		prev_suppress := draw.suppress_stats
		draw.suppress_stats = true
		defer draw.suppress_stats = prev_suppress

		opened_pass := false
		if draw.pass_depth == 0 {
			if !begin_screen_pass(draw, .Native_Pixels) {
				return false
			}
			opened_pass = true
		}
		defer if opened_pass {
			_ = end_screen_pass(draw)
		}

		pass := draw_current_pass(draw)
		win_w := f32(pass.target_size[0])
		win_h := f32(pass.target_size[1])
		if win_w <= 64 || win_h <= 64 {
			return true
		}

		// Compute crisp DPI-aware UI scale (~1.5x–2x on desktop, stepping down on compact windows).
		ui_scale: f32 = 1.5
		if host.platform.window_size[0] > 0 {
			dpi := f32(host.platform.window_pixels[0]) / f32(host.platform.window_size[0])
			ui_scale = max(f32(1.5), math.round(dpi * 3) * 0.5)
		}
		if win_w < 820 {
			ui_scale = 1.0
		}

		pad := f32(8) * ui_scale
		row_h := f32(18) * ui_scale
		title_h := f32(20) * ui_scale
		panel_w := min(f32(310) * ui_scale, win_w - pad * 2)
		panel_h := min(win_h - pad * 2, max(f32(280) * ui_scale, win_h * 0.84))

		if !st.custom_pos || st.panel_rect.w <= 0 {
			st.panel_rect = {
				x = win_w - panel_w - pad,
				y = pad,
				w = panel_w,
				h = panel_h,
			}
		} else {
			st.panel_rect.w = panel_w
			st.panel_rect.h = panel_h
			st.panel_rect.x = clamp(st.panel_rect.x, 0, max(win_w - panel_w, f32(0)))
			st.panel_rect.y = clamp(st.panel_rect.y, 0, max(win_h - panel_h, f32(0)))
		}

		mouse := host_native_mouse(host)
		if !mouse.left_down {
			st.dragging_panel = false
			st.active_slider_id = 0
		}

		// Handle title-bar drag to reposition the inspector window.
		title_rect := Rect{st.panel_rect.x, st.panel_rect.y, st.panel_rect.w, title_h}
		close_sz := title_h - f32(4) * ui_scale
		close_rect := Rect{
			x = st.panel_rect.x + st.panel_rect.w - close_sz - f32(3) * ui_scale,
			y = st.panel_rect.y + f32(2) * ui_scale,
			w = close_sz,
			h = close_sz,
		}

		if mouse.left_pressed &&
		   mouse.inside &&
		   inspector_pt_in_rect(mouse.position, title_rect) &&
		   !inspector_pt_in_rect(mouse.position, close_rect) {
			st.dragging_panel = true
			st.custom_pos = true
			st.drag_offset = {mouse.position[0] - st.panel_rect.x, mouse.position[1] - st.panel_rect.y}
		}
		if st.dragging_panel {
			st.panel_rect.x = clamp(mouse.position[0] - st.drag_offset[0], 0, max(win_w - panel_w, f32(0)))
			st.panel_rect.y = clamp(mouse.position[1] - st.drag_offset[1], 0, max(win_h - panel_h, f32(0)))
			title_rect = {st.panel_rect.x, st.panel_rect.y, st.panel_rect.w, title_h}
			close_rect.x = st.panel_rect.x + st.panel_rect.w - close_sz - f32(3) * ui_scale
			close_rect.y = st.panel_rect.y + f32(2) * ui_scale
		}

		st.wants_mouse = st.dragging_panel ||
			st.active_slider_id != 0 ||
			(mouse.inside && inspector_pt_in_rect(mouse.position, st.panel_rect))

		// Palette (One Monokai dark).
		c_bg := Color{24, 27, 34, 238}
		c_header := Color{34, 39, 50, 248}
		c_border := Color{72, 82, 102, 255}
		c_btn := Color{44, 50, 64, 255}
		c_btn_hover := Color{60, 69, 88, 255}
		c_accent := Color{97, 175, 239, 255}
		c_accent_dim := Color{52, 92, 134, 255}
		c_green := Color{152, 195, 121, 255}
		c_green_bg := Color{42, 74, 52, 255}
		c_green_hover := Color{54, 96, 66, 255}
		c_red := Color{224, 108, 117, 255}
		c_red_bg := Color{92, 38, 44, 255}
		c_red_hover := Color{122, 48, 56, 255}
		c_gold := Color{229, 192, 123, 255}
		c_text := Color{226, 232, 240, 255}
		c_muted := Color{148, 163, 184, 255}

		font := host_default_font(host)

		// Panel background & title bar.
		if !draw_solid_rect(draw, st.panel_rect, c_bg) ||
		   !draw_rect_outline(draw, st.panel_rect, c_border) ||
		   !draw_solid_rect(draw, title_rect, c_header) ||
		   !draw_text(
				   draw,
				   font,
				   {title_rect.x + pad, title_rect.y + (title_h - f32(8) * ui_scale) * 0.5},
				   "MONODIN INSPECTOR",
				   {scale = ui_scale, color = c_accent},
			   ) {
			return false
		}

		if close_clicked, btn_ok := inspector_button(
			draw,
			font,
			close_rect,
			"X",
			mouse,
			ui_scale,
			nil,
			c_btn,
			c_red_hover,
			c_border,
			c_text,
		); !btn_ok {
			return false
		} else if close_clicked {
			inspector_set_open(host, false)
			return true
		}

		// Top-level tabs: Configs | Entities.
		cursor_y := st.panel_rect.y + title_h + f32(4) * ui_scale
		tab_w := (st.panel_rect.w - pad * 3) * 0.5
		tab_h := f32(16) * ui_scale
		cfg_tab_rect := Rect{st.panel_rect.x + pad, cursor_y, tab_w, tab_h}
		ent_tab_rect := Rect{st.panel_rect.x + pad * 2 + tab_w, cursor_y, tab_w, tab_h}

		cfg_label := fmt.tprintf("Configs (%d)", config_count(host))
		if clicked, ok := inspector_button(
			draw,
			font,
			cfg_tab_rect,
			cfg_label,
			mouse,
			ui_scale,
			nil,
			c_accent_dim if st.tab == .Configs else c_btn,
			c_accent_dim if st.tab == .Configs else c_btn_hover,
			c_accent if st.tab == .Configs else c_border,
			c_text,
		); !ok {
			return false
		} else if clicked {
			st.tab = .Configs
			st.scroll_y = 0
		}

		if clicked, ok := inspector_button(
			draw,
			font,
			ent_tab_rect,
			"Entities",
			mouse,
			ui_scale,
			nil,
			c_accent_dim if st.tab == .Entities else c_btn,
			c_accent_dim if st.tab == .Entities else c_btn_hover,
			c_accent if st.tab == .Entities else c_border,
			c_text,
		); !ok {
			return false
		} else if clicked {
			st.tab = .Entities
			st.scroll_y = 0
		}

		cursor_y += tab_h + f32(6) * ui_scale

		// Reserve bottom status bar if a toast is active.
		now_ns := platform_time()
		has_status := st.status_len > 0 && now_ns <= st.status_until_ns
		status_h := f32(22) * ui_scale if has_status else f32(0)

		content_rect := Rect{
			x = st.panel_rect.x + f32(2),
			y = cursor_y,
			w = st.panel_rect.w - f32(4),
			h = max(st.panel_rect.y + st.panel_rect.h - cursor_y - status_h - f32(4) * ui_scale, f32(24)),
		}

		// Mouse-wheel scrolling inside the content area.
		if mouse.inside && inspector_pt_in_rect(mouse.position, content_rect) && mouse.wheel_y != 0 {
			st.scroll_y -= mouse.wheel_y * f32(28) * ui_scale
		}
		max_scroll := max(st.scroll_content_h - content_rect.h, f32(0))
		st.scroll_y = clamp(st.scroll_y, 0, max_scroll)

		if !set_draw_clip_rect(draw, content_rect) {
			return false
		}

		content_start_y := content_rect.y + f32(2) * ui_scale - st.scroll_y
		y := content_start_y
		inner_x := st.panel_rect.x + pad
		inner_w := st.panel_rect.w - pad * 2

		switch st.tab {
		case .Configs:
			ok: bool
			y, ok = inspector_draw_configs_tab(
				draw,
				host,
				font,
				mouse,
				ui_scale,
				pad,
				row_h,
				inner_x,
				inner_w,
				y,
				content_rect,
				c_btn,
				c_btn_hover,
				c_border,
				c_accent,
				c_accent_dim,
				c_green,
				c_green_bg,
				c_green_hover,
				c_red,
				c_red_bg,
				c_red_hover,
				c_gold,
				c_text,
				c_muted,
			)
			if !ok {
				_ = set_draw_clip_rect(draw, nil)
				return false
			}
		case .Entities:
			ok: bool
			y, ok = inspector_draw_entities_tab(
				draw,
				host,
				font,
				mouse,
				entities,
				ui_scale,
				pad,
				row_h,
				inner_x,
				inner_w,
				y,
				content_rect,
				c_btn,
				c_btn_hover,
				c_border,
				c_accent,
				c_accent_dim,
				c_gold,
				c_text,
				c_muted,
			)
			if !ok {
				_ = set_draw_clip_rect(draw, nil)
				return false
			}
		}

		st.scroll_content_h = (y - content_start_y) + f32(8) * ui_scale
		if !set_draw_clip_rect(draw, nil) {
			return false
		}

		// Subtle scrollbar indicator when content exceeds panel height.
		if st.scroll_content_h > content_rect.h {
			bar_w := f32(4) * ui_scale
			frac := clamp(content_rect.h / st.scroll_content_h, f32(0.1), f32(1))
			thumb_h := content_rect.h * frac
			scroll_t := st.scroll_y / max(st.scroll_content_h - content_rect.h, f32(1))
			thumb_y := content_rect.y + scroll_t * (content_rect.h - thumb_h)
			_ = draw_solid_rect(
				draw,
				{st.panel_rect.x + st.panel_rect.w - bar_w - f32(2), thumb_y, bar_w, thumb_h},
				{110, 125, 150, 180},
			)
		}

		// Status toast footer.
		if has_status {
			bar_rect := Rect{
				x = st.panel_rect.x + pad,
				y = st.panel_rect.y + st.panel_rect.h - status_h - f32(2) * ui_scale,
				w = inner_w,
				h = status_h - f32(2) * ui_scale,
			}
			toast_bg := c_red_bg if st.status_is_error else c_green_bg
			toast_border := c_red if st.status_is_error else c_green
			toast_fg := c_red if st.status_is_error else c_green
			status_str := string(st.status_buf[:st.status_len])
			max_chars := max(int((bar_rect.w - f32(8) * ui_scale) / (f32(8) * ui_scale)), 12)
			if len(status_str) > max_chars {
				status_str = status_str[:max_chars]
			}

			if !draw_solid_rect(draw, bar_rect, toast_bg) ||
			   !draw_rect_outline(draw, bar_rect, toast_border) ||
			   !draw_text(
					   draw,
					   font,
					   {bar_rect.x + f32(4) * ui_scale, bar_rect.y + (bar_rect.h - f32(8) * ui_scale) * 0.5},
					   status_str,
					   {scale = ui_scale, color = toast_fg},
				   ) {
				return false
			}
		}

		return true
	}
}

// Internal helper: draw and handle interaction for the Configs tab inside draw_inspector.
inspector_draw_configs_tab :: proc(
	draw: ^Draw,
	host: ^Host,
	font: Font_Handle,
	mouse: Native_Mouse,
	ui_scale, pad, row_h, inner_x, inner_w, start_y: f32,
	clip: Rect,
	c_btn, c_btn_hover, c_border, c_accent, c_accent_dim: Color,
	c_green, c_green_bg, c_green_hover, c_red, c_red_bg, c_red_hover, c_gold, c_text, c_muted: Color,
) -> (
	next_y: f32,
	ok: bool,
) {
	st := &host.inspector
	y := start_y
	total_cfgs := config_count(host)
	if total_cfgs == 0 {
		if !draw_text(draw, font, {inner_x, y + f32(4) * ui_scale}, "No configs registered.", {scale = ui_scale, color = c_muted}) {
			return y, false
		}
		return y + row_h, true
	}

	// Config selector strip (wrapping pills).
	if st.selected_config < 0 || st.selected_config >= total_cfgs {
		st.selected_config = 0
	}

	pill_x := inner_x
	pill_h := f32(15) * ui_scale
	pill_gap := f32(4) * ui_scale
	for i in 0 ..< total_cfgs {
		meta, meta_ok := config_meta_at(host, i)
		if !meta_ok {
			continue
		}
		label := fmt.tprintf("%s r%d", meta.record_name, meta.revision)
		label_w := measure_text(host, font, label, ui_scale)[0] + f32(10) * ui_scale
		if pill_x > inner_x && pill_x + label_w > inner_x + inner_w {
			pill_x = inner_x
			y += pill_h + pill_gap
		}
		r := Rect{pill_x, y, min(label_w, inner_w), pill_h}
		selected := i == st.selected_config
		bg := c_accent_dim if selected else c_btn
		bdr := c_accent if selected else c_border
		if len(meta.last_error) > 0 {
			bdr = c_red
		}
		if clicked, b_ok := inspector_button(draw, font, r, label, mouse, ui_scale, clip, bg, c_btn_hover, bdr, c_text); !b_ok {
			return y, false
		} else if clicked {
			st.selected_config = i
			st.status_conflict = false
		}
		pill_x += r.w + pill_gap
	}
	y += pill_h + f32(6) * ui_scale

	meta, meta_ok := config_meta_at(host, st.selected_config)
	if !meta_ok {
		return y, true
	}
	slot := config_store_resolve(&host.configs, meta.id)
	if slot == nil {
		return y, true
	}

	// File + policy summary line.
	file_label := filepath.base(meta.path)
	header_line := fmt.tprintf("%s | %s", file_label, inspector_policy_label(meta.policy))
	if !draw_text(draw, font, {inner_x, y}, header_line, {scale = ui_scale, color = c_muted}) {
		return y, false
	}
	y += f32(12) * ui_scale

	// Action buttons: [Save] [Force?] [Reset] [Reload?]
	act_h := f32(16) * ui_scale
	bx := inner_x
	save_w := f32(52) * ui_scale
	if clicked, b_ok := inspector_button(
		draw,
		font,
		{bx, y, save_w, act_h},
		"Save",
		mouse,
		ui_scale,
		clip,
		c_green_bg,
		c_green_hover,
		c_green,
		c_text,
	); !b_ok {
		return y, false
	} else if clicked {
		res := config_save_by_id(host, meta.id, .Reject_External_Changes)
		switch res {
		case .Saved:
			inspector_set_status(st, fmt.tprintf("Saved %s", file_label), false, false)
		case .External_Conflict:
			inspector_set_status(st, "External file edit! Click Force to overwrite.", true, true, 8_000_000_000)
		case .Invalid_Handle, .Write_Failed:
			inspector_set_status(st, fmt.tprintf("Failed saving %s", file_label), true, false)
		}
	}
	bx += save_w + f32(4) * ui_scale

	if st.status_conflict {
		force_w := f32(56) * ui_scale
		if clicked, b_ok := inspector_button(
			draw,
			font,
			{bx, y, force_w, act_h},
			"Force",
			mouse,
			ui_scale,
			clip,
			c_red_bg,
			c_red_hover,
			c_red,
			c_text,
		); !b_ok {
			return y, false
		} else if clicked {
			res := config_save_by_id(host, meta.id, .Force_Overwrite)
			if res == .Saved {
				inspector_set_status(st, fmt.tprintf("Force-saved %s", file_label), false, false)
			} else {
				inspector_set_status(st, "Force save failed.", true, false)
			}
		}
		bx += force_w + f32(4) * ui_scale
	}

	reset_w := f32(54) * ui_scale
	if clicked, b_ok := inspector_button(
		draw,
		font,
		{bx, y, reset_w, act_h},
		"Reset",
		mouse,
		ui_scale,
		clip,
		c_btn,
		c_btn_hover,
		c_border,
		c_gold,
	); !b_ok {
		return y, false
	} else if clicked {
		if config_reset_defaults(host, meta.id) {
			inspector_set_status(st, "Reset to registered defaults.", false, false)
		}
	}
	bx += reset_w + f32(4) * ui_scale

	when LIVE_RELOAD_ENABLED {
		reload_w := f32(60) * ui_scale
		if clicked, b_ok := inspector_button(
			draw,
			font,
			{bx, y, reload_w, act_h},
			"Reload",
			mouse,
			ui_scale,
			clip,
			c_btn,
			c_btn_hover,
			c_border,
			c_accent,
		); !b_ok {
			return y, false
		} else if clicked {
			reload_configs_now(host)
			inspector_set_status(st, "Queued config reload.", false, false)
		}
	}

	y += act_h + f32(6) * ui_scale

	// Inline reload error banner for this config if present.
	if len(meta.last_error) > 0 {
		err_h := f32(18) * ui_scale
		err_rect := Rect{inner_x, y, inner_w, err_h}
		max_chars := max(int((inner_w - f32(8) * ui_scale) / (f32(8) * ui_scale)), 12)
		snippet := meta.last_error[:min(len(meta.last_error), max_chars)]
		if !draw_solid_rect(draw, err_rect, c_red_bg) ||
		   !draw_rect_outline(draw, err_rect, c_red) ||
		   !draw_text(draw, font, {err_rect.x + f32(4) * ui_scale, err_rect.y + f32(5) * ui_scale}, snippet, {scale = ui_scale, color = c_red}) {
			return y, false
		}
		y += err_h + f32(4) * ui_scale
	}

	// Render each reflected field.
	for f, f_idx in meta.fields {
		field_ptr := rawptr(uintptr(raw_data(slot.live_buf)) + f.offset)

		switch f.kind {
		case .Float, .Int, .Uint:
			cur_val, _ := config_read_scalar_f64(field_ptr, f.kind, f.size)
			has_range := f.hint.kind == .Slider
			range_min := f.hint.min
			range_max := f.hint.max
			if !has_range {
				if c, has_c := config_field_constraint(host, meta.id, f.name); has_c && c.has_min && c.has_max && c.max_val > c.min_val {
					has_range = true
					range_min = c.min_val
					range_max = c.max_val
				}
			}

			val_str := fmt.tprintf("%.3g", cur_val) if f.kind == .Float else fmt.tprintf("%.0f", cur_val)
			if has_range {
				// Slider widget (label + value on top, draggable track below).
				block_h := f32(28) * ui_scale
				if y + block_h >= clip.y && y <= clip.y + clip.h {
					if !draw_text(draw, font, {inner_x, y}, f.name, {scale = ui_scale, color = c_text}) ||
					   !draw_text(draw, font, {inner_x + inner_w, y}, val_str, {scale = ui_scale, color = c_accent, align = .Right}) {
						return y, false
					}

					track := Rect{inner_x, y + f32(11) * ui_scale, inner_w, f32(12) * ui_scale}
					wid := inspector_widget_id(st.selected_config, f_idx, 0)
					hovered := mouse.inside && inspector_pt_in_rect(mouse.position, track) && inspector_pt_in_rect(mouse.position, clip)
					if hovered && mouse.left_pressed {
						st.active_slider_id = wid
					}

					dragging := st.active_slider_id == wid && mouse.left_down
					if dragging && track.w > 1 {
						t := clamp(f64((mouse.position[0] - track.x) / track.w), f64(0), f64(1))
						new_val := range_min + t * (range_max - range_min)
						if f.kind != .Float {
							new_val = math.round(new_val)
						}
						if abs(new_val - cur_val) > 1e-6 {
							cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
							if alloc_err == nil {
								mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
								cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
								if inspector_write_scalar_f64(cand_f, f.kind, f.size, new_val) {
									inspector_commit_candidate(host, meta.id, cand)
									cur_val, _ = config_read_scalar_f64(field_ptr, f.kind, f.size)
								}
							}
						}
					}

					t_draw := clamp(f32((cur_val - range_min) / max(range_max - range_min, 1e-9)), f32(0), f32(1))
					fill_w := track.w * t_draw
					thumb_w := f32(6) * ui_scale
					thumb_x := clamp(track.x + fill_w - thumb_w * 0.5, track.x, track.x + track.w - thumb_w)

					if !draw_solid_rect(draw, track, {36, 42, 54, 255}) ||
					   !draw_solid_rect(draw, {track.x, track.y, fill_w, track.h}, c_accent_dim if !dragging else c_accent) ||
					   !draw_rect_outline(draw, track, c_accent if (hovered || dragging) else c_border) ||
					   !draw_solid_rect(draw, {thumb_x, track.y - f32(1), thumb_w, track.h + f32(2)}, c_text) {
						return y, false
					}
				}
				y += block_h + f32(3) * ui_scale
			} else {
				// Stepper widget: label | [-] value [+].
				if y + row_h >= clip.y && y <= clip.y + clip.h {
					btn_w := f32(16) * ui_scale
					val_w := f32(58) * ui_scale
					plus_r := Rect{inner_x + inner_w - btn_w, y, btn_w, row_h - f32(2) * ui_scale}
					minus_r := Rect{plus_r.x - val_w - btn_w, y, btn_w, row_h - f32(2) * ui_scale}

					if !draw_text(draw, font, {inner_x, y + f32(4) * ui_scale}, f.name, {scale = ui_scale, color = c_text}) ||
					   !draw_text(draw, font, {minus_r.x + btn_w + val_w * 0.5, y + f32(4) * ui_scale}, val_str, {scale = ui_scale, color = c_accent, align = .Center}) {
						return y, false
					}

					step := inspector_default_step(f.kind, cur_val)
					delta: f64 = 0
					if clicked, b_ok := inspector_button(draw, font, minus_r, "-", mouse, ui_scale, clip, c_btn, c_btn_hover, c_border, c_text); !b_ok {
						return y, false
					} else if clicked {
						delta = -step
					}
					if clicked, b_ok := inspector_button(draw, font, plus_r, "+", mouse, ui_scale, clip, c_btn, c_btn_hover, c_border, c_text); !b_ok {
						return y, false
					} else if clicked {
						delta = step
					}

					if delta != 0 {
						cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
						if alloc_err == nil {
							mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
							cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
							if inspector_write_scalar_f64(cand_f, f.kind, f.size, cur_val + delta) {
								inspector_commit_candidate(host, meta.id, cand)
							}
						}
					}
				}
				y += row_h + f32(2) * ui_scale
			}

		case .Bool:
			val := (^bool)(field_ptr)^
			if y + row_h >= clip.y && y <= clip.y + clip.h {
				toggle_w := f32(44) * ui_scale
				toggle_r := Rect{inner_x + inner_w - toggle_w, y, toggle_w, row_h - f32(2) * ui_scale}
				if !draw_text(draw, font, {inner_x, y + f32(4) * ui_scale}, f.name, {scale = ui_scale, color = c_text}) {
					return y, false
				}
				if clicked, b_ok := inspector_button(
					draw,
					font,
					toggle_r,
					"ON" if val else "OFF",
					mouse,
					ui_scale,
					clip,
					c_green_bg if val else c_btn,
					c_green_hover if val else c_btn_hover,
					c_green if val else c_border,
					c_green if val else c_muted,
				); !b_ok {
					return y, false
				} else if clicked {
					cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
					if alloc_err == nil {
						mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
						cand_f := (^bool)(uintptr(raw_data(cand)) + f.offset)
						cand_f^ = !val
						inspector_commit_candidate(host, meta.id, cand)
					}
				}
			}
			y += row_h + f32(2) * ui_scale

		case .Enum:
			if y + row_h >= clip.y && y <= clip.y + clip.h {
				b_val: strings.Builder
				strings.builder_init(&b_val, context.temp_allocator)
				write_config_field_value(&b_val, field_ptr, f)
				enum_str := strings.to_string(b_val)

				btn_w := f32(16) * ui_scale
				val_w := f32(96) * ui_scale
				next_r := Rect{inner_x + inner_w - btn_w, y, btn_w, row_h - f32(2) * ui_scale}
				prev_r := Rect{next_r.x - val_w - btn_w, y, btn_w, row_h - f32(2) * ui_scale}

				if !draw_text(draw, font, {inner_x, y + f32(4) * ui_scale}, f.name, {scale = ui_scale, color = c_text}) ||
				   !draw_text(draw, font, {prev_r.x + btn_w + val_w * 0.5, y + f32(4) * ui_scale}, enum_str, {scale = ui_scale, color = c_gold, align = .Center}) {
					return y, false
				}

				delta := 0
				if clicked, b_ok := inspector_button(draw, font, prev_r, "<", mouse, ui_scale, clip, c_btn, c_btn_hover, c_border, c_text); !b_ok {
					return y, false
				} else if clicked {
					delta = -1
				}
				if clicked, b_ok := inspector_button(draw, font, next_r, ">", mouse, ui_scale, clip, c_btn, c_btn_hover, c_border, c_text); !b_ok {
					return y, false
				} else if clicked {
					delta = 1
				}
				if delta != 0 {
					cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
					if alloc_err == nil {
						mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
						cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
						if inspector_step_enum(cand_f, f, delta) {
							inspector_commit_candidate(host, meta.id, cand)
						}
					}
				}
			}
			y += row_h + f32(2) * ui_scale

		case .String:
			if y + row_h >= clip.y && y <= clip.y + clip.h {
				s := (^string)(field_ptr)^
				disp := fmt.tprintf("\"%s\"", s)
				if !draw_text(draw, font, {inner_x, y + f32(4) * ui_scale}, f.name, {scale = ui_scale, color = c_text}) ||
				   !draw_text(draw, font, {inner_x + inner_w, y + f32(4) * ui_scale}, disp, {scale = ui_scale, color = c_green, align = .Right}) {
					return y, false
				}
			}
			y += row_h + f32(2) * ui_scale

		case .Array_Float, .Array_Int, .Array_Uint:
			count := min(f.elem_count, 4)
			is_u8_color := f.kind == .Array_Uint && f.size == 4 && count == 4
			has_arr_slider := f.hint.kind == .Slider && f.hint.max > f.hint.min
			arr_min := f.hint.min if has_arr_slider else f64(0)
			arr_max := f.hint.max if has_arr_slider else f64(255)
			use_sliders := has_arr_slider || is_u8_color

			block_h := (f32(12) * ui_scale + f32(16) * ui_scale) if use_sliders else (f32(12) * ui_scale + row_h)
			if y + block_h >= clip.y && y <= clip.y + clip.h {
				if !draw_text(draw, font, {inner_x, y}, f.name, {scale = ui_scale, color = c_text}) {
					return y, false
				}

				// Show a tiny RGBA color swatch preview for 4-element color arrays.
				if f.elem_count == 4 {
					swatch_col: Color
					show_swatch := false
					if is_u8_color {
						swatch_col = (^Color)(field_ptr)^
						show_swatch = true
					} else if f.kind == .Array_Float && f.size == 16 {
						raw_f := (^[4]f32)(field_ptr)^
						swatch_col = {
							u8(clamp(raw_f[0], 0, 1) * 255),
							u8(clamp(raw_f[1], 0, 1) * 255),
							u8(clamp(raw_f[2], 0, 1) * 255),
							u8(clamp(raw_f[3], 0, 1) * 255),
						}
						show_swatch = true
					}
					if show_swatch {
						sw := Rect{inner_x + inner_w - f32(24) * ui_scale, y, f32(24) * ui_scale, f32(9) * ui_scale}
						_ = draw_solid_rect(draw, sw, swatch_col)
						_ = draw_rect_outline(draw, sw, c_border)
					}
				}

				comp_y := y + f32(11) * ui_scale
				gap := f32(3) * ui_scale
				cell_w := (inner_w - gap * f32(max(count - 1, 0))) / f32(max(count, 1))

				if use_sliders {
					rgba_fills := [4]Color{{205, 65, 65, 255}, {65, 190, 95, 255}, {75, 135, 235, 255}, {165, 175, 190, 255}}
					rgba_tags := [4]string{"R", "G", "B", "A"}
					xy_tags := [4]string{"X", "Y", "Z", "W"}

					for ci in 0 ..< count {
						cx := inner_x + f32(ci) * (cell_w + gap)
						cv := inspector_read_array_elem_f64(field_ptr, f, ci)
						track := Rect{cx, comp_y, cell_w, f32(14) * ui_scale}
						wid := inspector_widget_id(st.selected_config, f_idx, ci + 1)

						hovered := mouse.inside && inspector_pt_in_rect(mouse.position, track) && inspector_pt_in_rect(mouse.position, clip)
						if hovered && mouse.left_pressed {
							st.active_slider_id = wid
						}

						dragging := st.active_slider_id == wid && mouse.left_down
						if dragging && track.w > 1 {
							t := clamp(f64((mouse.position[0] - track.x) / track.w), f64(0), f64(1))
							new_val := arr_min + t * (arr_max - arr_min)
							if f.kind != .Array_Float {
								new_val = math.round(new_val)
							}
							if abs(new_val - cv) > 1e-5 {
								cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
								if alloc_err == nil {
									mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
									cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
									inspector_write_array_elem_f64(cand_f, f, ci, new_val)
									inspector_commit_candidate(host, meta.id, cand)
									cv = inspector_read_array_elem_f64(field_ptr, f, ci)
								}
							}
						}

						t_draw := clamp(f32((cv - arr_min) / max(arr_max - arr_min, 1e-9)), f32(0), f32(1))
						fill_w := track.w * t_draw
						fill_col := rgba_fills[ci] if is_u8_color else (c_accent if dragging else c_accent_dim)
						tag := rgba_tags[ci] if is_u8_color else xy_tags[ci]
						val_lbl := fmt.tprintf("%s:%.0f", tag, cv) if (is_u8_color || f.kind != .Array_Float || abs(cv) >= 10) else fmt.tprintf("%s:%.1f", tag, cv)

						if !draw_solid_rect(draw, track, {36, 42, 54, 255}) ||
						   !draw_solid_rect(draw, {track.x, track.y, fill_w, track.h}, fill_col) ||
						   !draw_rect_outline(draw, track, c_accent if (hovered || dragging) else c_border) ||
						   !draw_text(draw, font, {track.x + track.w * 0.5, track.y + f32(3) * ui_scale}, val_lbl, {scale = ui_scale, color = c_text, align = .Center}) {
							return y, false
						}
					}
				} else {
					btn_w := f32(12) * ui_scale
					for ci in 0 ..< count {
						cx := inner_x + f32(ci) * (cell_w + gap)
						cv := inspector_read_array_elem_f64(field_ptr, f, ci)
						c_str := fmt.tprintf("%.2g", cv) if f.kind == .Array_Float else fmt.tprintf("%.0f", cv)

						m_r := Rect{cx, comp_y, btn_w, row_h - f32(3) * ui_scale}
						p_r := Rect{cx + cell_w - btn_w, comp_y, btn_w, row_h - f32(3) * ui_scale}

						if !draw_text(draw, font, {cx + cell_w * 0.5, comp_y + f32(3) * ui_scale}, c_str, {scale = ui_scale, color = c_accent, align = .Center}) {
							return y, false
						}

						step := inspector_default_step(f.kind, cv)
						delta: f64 = 0
						if clicked, b_ok := inspector_button(draw, font, m_r, "-", mouse, ui_scale, clip, c_btn, c_btn_hover, c_border, c_text); !b_ok {
							return y, false
						} else if clicked {
							delta = -step
						}
						if clicked, b_ok := inspector_button(draw, font, p_r, "+", mouse, ui_scale, clip, c_btn, c_btn_hover, c_border, c_text); !b_ok {
							return y, false
						} else if clicked {
							delta = step
						}

						if delta != 0 {
							cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
							if alloc_err == nil {
								mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
								cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
								inspector_write_array_elem_f64(cand_f, f, ci, cv + delta)
								inspector_commit_candidate(host, meta.id, cand)
							}
						}
					}
				}
			}
			y += block_h + f32(3) * ui_scale
		}
	}

	_ = pad
	return y, true
}

// Internal helper: draw and handle interaction for the Entities tab inside draw_inspector.
inspector_draw_entities_tab :: proc(
	draw: ^Draw,
	host: ^Host,
	font: Font_Handle,
	mouse: Native_Mouse,
	hooks: Inspector_Entity_Hooks,
	ui_scale, pad, row_h, inner_x, inner_w, start_y: f32,
	clip: Rect,
	c_btn, c_btn_hover, c_border, c_accent, c_accent_dim, c_gold, c_text, c_muted: Color,
) -> (
	next_y: f32,
	ok: bool,
) {
	st := &host.inspector
	y := start_y

	if hooks.list_entities == nil {
		if !draw_text(draw, font, {inner_x, y + f32(4) * ui_scale}, "Pass Inspector_Entity_Hooks", {scale = ui_scale, color = c_muted}) ||
		   !draw_text(draw, font, {inner_x, y + f32(16) * ui_scale}, "to inspect live entities.", {scale = ui_scale, color = c_muted}) {
			return y, false
		}
		return y + f32(30) * ui_scale, true
	}

	entries := make([dynamic]Inspector_Entity_Entry, 0, 64, context.temp_allocator)
	hooks.list_entities(hooks.user_data, &entries)

	summary := fmt.tprintf("Live entities: %d", len(entries))
	if !draw_text(draw, font, {inner_x, y}, summary, {scale = ui_scale, color = c_muted}) {
		return y, false
	}
	y += f32(13) * ui_scale

	// Auto-select first entity if current selection is absent or no longer listed.
	selected_entry: Inspector_Entity_Entry
	has_selected := false
	for e in entries {
		if e.id == st.selected_entity {
			selected_entry = e
			has_selected = true
			break
		}
	}
	if !has_selected && len(entries) > 0 {
		st.selected_entity = entries[0].id
		selected_entry = entries[0]
		has_selected = true
	}

	// Selected entity detail card at the top so it is always easy to inspect without scrolling past 60 bricks.
	if has_selected {
		rows := make([dynamic]Inspector_Row, 0, 16, context.temp_allocator)
		if hooks.inspect_rows != nil {
			hooks.inspect_rows(hooks.user_data, selected_entry.id, &rows)
		}

		card_line_h := f32(12) * ui_scale
		card_lines := 3 + len(rows)
		card_h := f32(card_lines) * card_line_h + f32(10) * ui_scale
		card_r := Rect{inner_x, y, inner_w, card_h}

		if y + card_h >= clip.y && y <= clip.y + clip.h {
			if !draw_solid_rect(draw, card_r, {30, 35, 46, 255}) ||
			   !draw_rect_outline(draw, card_r, c_accent) {
				return y, false
			}

			cy := y + f32(5) * ui_scale
			title := fmt.tprintf("#%d:%d  %s", selected_entry.id.index, selected_entry.id.generation, selected_entry.name)
			if !draw_text(draw, font, {inner_x + f32(5) * ui_scale, cy}, title, {scale = ui_scale, color = c_accent}) {
				return y, false
			}
			cy += card_line_h

			pos_line := fmt.tprintf("pos (%.1f, %.1f)  sz (%.0f, %.0f)", selected_entry.position[0], selected_entry.position[1], selected_entry.size[0], selected_entry.size[1])
			if !draw_text(draw, font, {inner_x + f32(5) * ui_scale, cy}, pos_line, {scale = ui_scale, color = c_text}) {
				return y, false
			}
			cy += card_line_h

			tag_line := fmt.tprintf("tag: %s  active: %v", selected_entry.tag if len(selected_entry.tag) > 0 else "-", selected_entry.active)
			if !draw_text(draw, font, {inner_x + f32(5) * ui_scale, cy}, tag_line, {scale = ui_scale, color = c_gold}) {
				return y, false
			}
			cy += card_line_h

			for r in rows {
				col := r.color if r.color[3] > 0 else c_text
				if !draw_text(draw, font, {inner_x + f32(5) * ui_scale, cy}, r.label, {scale = ui_scale, color = c_muted}) ||
				   !draw_text(draw, font, {inner_x + inner_w - f32(5) * ui_scale, cy}, r.value, {scale = ui_scale, color = col, align = .Right}) {
					return y, false
				}
				cy += card_line_h
			}
		}
		y += card_h + f32(6) * ui_scale
	}

	// Scrollable entity list.
	item_h := f32(15) * ui_scale
	for e in entries {
		if y + item_h >= clip.y && y <= clip.y + clip.h {
			r := Rect{inner_x, y, inner_w, item_h}
			selected := e.id == st.selected_entity
			hovered := mouse.inside && inspector_pt_in_rect(mouse.position, r) && inspector_pt_in_rect(mouse.position, clip)
			bg := c_accent_dim if selected else (c_btn_hover if hovered else c_btn)
			bdr := c_accent if selected else c_border

			if !draw_solid_rect(draw, r, bg) || !draw_rect_outline(draw, r, bdr) {
				return y, false
			}

			left_txt := fmt.tprintf("#%d %s", e.id.index, e.name)
			right_txt := fmt.tprintf("(%.0f,%.0f)", e.position[0], e.position[1])
			ty := r.y + (r.h - f32(8) * ui_scale) * 0.5
			if !draw_text(draw, font, {r.x + f32(4) * ui_scale, ty}, left_txt, {scale = ui_scale, color = c_text}) ||
			   !draw_text(draw, font, {r.x + r.w - f32(4) * ui_scale, ty}, right_txt, {scale = ui_scale, color = c_muted, align = .Right}) {
				return y, false
			}

			if hovered && mouse.left_pressed {
				st.selected_entity = e.id
			}
		}
		y += item_h + f32(2) * ui_scale
	}

	_ = pad
	_ = row_h
	return y, true
}
