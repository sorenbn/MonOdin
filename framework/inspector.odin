package framework

import imgui "../third_party/imgui"
import "base:runtime"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:path/filepath"
import "core:strings"

when !DEV_TOOLS_ENABLED {
	_ :: imgui.Vec2
	_ :: runtime.Type_Info
	_ :: fmt.Info
	_ :: mem.Allocator
	_ :: filepath.SEPARATOR
	_ :: strings.Builder
}

// Active tab shown by the built-in Dear ImGui F4 inspector.
Inspector_Tab :: enum {
	Configs,
	Entities,
	Perf,
}

// One key-value detail row supplied by game code for a selected entity in the F4 inspector.
Inspector_Row :: struct {
	label: string,
	value: string,
	color: Color, // Zero color uses default light foreground.
}

// Summary entry describing one live entity for the Entity tab of the F4 inspector.
Inspector_Entity_Entry :: struct {
	id:       Entity_Id,
	name:     string,
	tag:      string,
	position: [2]f32,
	size:     [2]f32,
	active:   bool,
}

// Optional callbacks letting any game expose its entities and custom fields to the
// Entity tab of the F4 inspector. Leave zeroed for Config-only inspection.
Inspector_Entity_Hooks :: struct {
	user_data:     rawptr,
	list_entities: proc(user_data: rawptr, out: ^[dynamic]Inspector_Entity_Entry),
	inspect_rows:  proc(user_data: rawptr, id: Entity_Id, out: ^[dynamic]Inspector_Row),
}

// Host-owned state for the Dear ImGui Config, Entity, and Perf inspector.
Inspector_State :: struct {
	open:               bool,
	tab:                Inspector_Tab,
	selected_config:    int,
	selected_entity:    Entity_Id,
	status_buf:         [160]u8,
	status_len:         int,
	status_is_error:    bool,
	status_conflict:    bool,
	status_until_ns:    u64,
	frame_history:      [120]f32,
	frame_history_idx:  int,
	frame_history_fill: int,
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

// Open or close the in-game F4 inspector panel. No-op when DEV_TOOLS_ENABLED is false.
inspector_set_open :: proc(host: ^Host, open: bool) {
	when DEV_TOOLS_ENABLED {
		if host != nil {
			host.inspector.open = open
		}
	} else {
		_ = host
		_ = open
	}
}

// Toggle the in-game F4 inspector open/closed and return the new open state.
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

// Return whether the in-game F4 inspector is currently open.
// Always returns false when DEV_TOOLS_ENABLED is false.
inspector_is_open :: proc(host: ^Host) -> bool {
	when DEV_TOOLS_ENABLED {
		return host != nil && host.inspector.open
	} else {
		_ = host
		return false
	}
}

// Return whether Dear ImGui dev tools currently own pointer hover or an active drag/widget.
// Game code can check this to avoid triggering world clicks while interacting with dev UI.
inspector_wants_mouse :: proc(host: ^Host) -> bool {
	return imgui_wants_mouse(host)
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

// Compatibility stub: Host now automatically renders the Dear ImGui F4 inspector after game.draw.
// Kept so existing code calling draw_inspector continues to compile cleanly.
draw_inspector :: proc(draw: ^Draw, host: ^Host, hooks: Inspector_Entity_Hooks = {}) -> bool {
	_ = draw
	if hooks.list_entities != nil || hooks.inspect_rows != nil {
		set_inspector_entity_hooks(host, hooks)
	}
	return true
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
		clamped := max(i64(math.round(val)), i64(0))
		switch size {
		case 1:
			(^u8)(ptr)^ = u8(clamp(clamped, i64(0), i64(max(u8))))
			return true
		case 2:
			(^u16)(ptr)^ = u16(clamp(clamped, i64(0), i64(max(u16))))
			return true
		case 4:
			(^u32)(ptr)^ = u32(clamp(clamped, i64(0), i64(max(u32))))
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

// Internal helper: read an enum field's current signed value.
inspector_read_enum_i64 :: proc(ptr: rawptr, size: int) -> i64 {
	switch size {
	case 1:
		return i64((^i8)(ptr)^)
	case 2:
		return i64((^i16)(ptr)^)
	case 4:
		return i64((^i32)(ptr)^)
	case 8:
		return (^i64)(ptr)^
	}
	return 0
}

// Internal helper: write an enum field's integer value.
inspector_write_enum_i64 :: proc(ptr: rawptr, size: int, val: i64) {
	switch size {
	case 1:
		(^i8)(ptr)^ = i8(val)
	case 2:
		(^i16)(ptr)^ = i16(val)
	case 4:
		(^i32)(ptr)^ = i32(val)
	case 8:
		(^i64)(ptr)^ = val
	}
}

// Internal helper: validate and publish a candidate config buffer via config_apply_bytes.
inspector_commit_candidate :: proc(host: ^Host, id: Config_Id, cand: []u8) {
	err_msg, ok := config_apply_bytes(host, id, cand)
	if !ok {
		inspector_set_status(&host.inspector, err_msg, true, false)
	}
}

// Render reflected Dear ImGui widgets for every field of registered config id.
// Reusable by custom ImGui tools in addition to the built-in F4 Inspector.
inspector_draw_config_fields_imgui :: proc(host: ^Host, id: Config_Id) {
	when DEV_TOOLS_ENABLED {
		slot := config_store_resolve(&host.configs, id)
		if slot == nil {
			return
		}

		for f, f_idx in slot.fields {
			field_ptr := rawptr(uintptr(raw_data(slot.live_buf)) + f.offset)
			imgui.PushIDInt(i32(f_idx))
			defer imgui.PopID()

			label := strings.clone_to_cstring(f.name, context.temp_allocator)

			switch f.kind {
			case .Float, .Int, .Uint:
				cur_val, _ := config_read_scalar_f64(field_ptr, f.kind, f.size)
				has_range := false
				range_min: f64 = 0
				range_max: f64 = 1

				if f.hint.kind == .Slider && f.hint.max > f.hint.min {
					has_range = true
					range_min = f.hint.min
					range_max = f.hint.max
				} else {
					for c in slot.constraints {
						if c.field == f.name && c.has_min && c.has_max && c.max_val > c.min_val {
							has_range = true
							range_min = c.min_val
							range_max = c.max_val
							break
						}
					}
				}

				changed := false
				new_val := cur_val
				if f.kind == .Float {
					vf := f32(cur_val)
					if has_range {
						changed = imgui.SliderFloat(label, &vf, f32(range_min), f32(range_max), "%.3g")
					} else {
						speed := max(f32(abs(cur_val)) * 0.02, f32(0.1))
						changed = imgui.DragFloat(label, &vf, speed, 0, 0, "%.3g")
					}
					new_val = f64(vf)
				} else {
					vi := i32(math.round(cur_val))
					if has_range {
						changed = imgui.SliderInt(label, &vi, i32(math.round(range_min)), i32(math.round(range_max)))
					} else {
						min_v := i32(0) if f.kind == .Uint else i32(0)
						max_v := i32(0)
						changed = imgui.DragInt(label, &vi, 0.5, min_v, max_v)
					}
					new_val = f64(vi)
				}

				if changed && abs(new_val - cur_val) > 1e-6 {
					cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
					if alloc_err == nil {
						mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
						cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
						if inspector_write_scalar_f64(cand_f, f.kind, f.size, new_val) {
							inspector_commit_candidate(host, id, cand)
						}
					}
				}

			case .Bool:
				val := (^bool)(field_ptr)^
				if imgui.Checkbox(label, &val) {
					cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
					if alloc_err == nil {
						mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
						cand_f := (^bool)(uintptr(raw_data(cand)) + f.offset)
						cand_f^ = val
						inspector_commit_candidate(host, id, cand)
					}
				}

			case .Enum:
				ti := runtime.type_info_base(type_info_of(f.type_id))
				if enum_info, ok := ti.variant.(runtime.Type_Info_Enum); ok && len(enum_info.values) > 0 {
					cur_v := inspector_read_enum_i64(field_ptr, f.size)
					preview := ""
					for ev, idx in enum_info.values {
						if i64(ev) == cur_v && idx < len(enum_info.names) {
							preview = enum_info.names[idx]
							break
						}
					}
					preview_c := strings.clone_to_cstring(preview, context.temp_allocator)
					if imgui.BeginCombo(label, preview_c) {
						for ev, idx in enum_info.values {
							if idx >= len(enum_info.names) {
								continue
							}
							is_sel := i64(ev) == cur_v
							item_c := strings.clone_to_cstring(enum_info.names[idx], context.temp_allocator)
							if imgui.Selectable(item_c, is_sel) && !is_sel {
								cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
								if alloc_err == nil {
									mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
									cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
									inspector_write_enum_i64(cand_f, f.size, i64(ev))
									inspector_commit_candidate(host, id, cand)
								}
							}
							if is_sel {
								imgui.SetItemDefaultFocus()
							}
						}
						imgui.EndCombo()
					}
				}

			case .String:
				s := (^string)(field_ptr)^
				buf: [256]u8
				copy_len := min(len(s), len(buf) - 1)
				if copy_len > 0 {
					copy(buf[:copy_len], s[:copy_len])
				}
				buf[copy_len] = 0
				if imgui.InputText(label, cstring(&buf[0]), len(buf), {.EnterReturnsTrue}) {
					new_str := string(cstring(&buf[0]))
					cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
					if alloc_err == nil {
						mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
						cand_f := (^string)(uintptr(raw_data(cand)) + f.offset)
						cand_f^ = new_str
						inspector_commit_candidate(host, id, cand)
					}
				}

			case .Array_Float, .Array_Int, .Array_Uint:
				count := min(f.elem_count, 4)
				is_u8_color := f.kind == .Array_Uint && f.size == 4 && count == 4
				is_f32_color := f.kind == .Array_Float && f.size == 16 && count == 4 &&
					(strings.contains(f.name, "color") || strings.contains(f.name, "tint"))

				if is_u8_color || is_f32_color {
					col: [4]f32
					if is_u8_color {
						raw := (^Color)(field_ptr)^
						col = {f32(raw[0]) / 255.0, f32(raw[1]) / 255.0, f32(raw[2]) / 255.0, f32(raw[3]) / 255.0}
					} else {
						col = (^[4]f32)(field_ptr)^
					}

					flags := imgui.ColorEditFlags{.PickerHueWheel, .AlphaBar, .AlphaPreviewHalf, .Uint8}
					if imgui.ColorEdit4(label, &col, flags) {
						cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
						if alloc_err == nil {
							mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
							cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
							if is_u8_color {
								(^Color)(cand_f)^ = {
									u8(clamp(math.round(col[0] * 255.0), 0, 255)),
									u8(clamp(math.round(col[1] * 255.0), 0, 255)),
									u8(clamp(math.round(col[2] * 255.0), 0, 255)),
									u8(clamp(math.round(col[3] * 255.0), 0, 255)),
								}
							} else {
								(^[4]f32)(cand_f)^ = col
							}
							inspector_commit_candidate(host, id, cand)
						}
					}
				} else if f.kind == .Array_Float {
					vals: [4]f32
					for ci in 0 ..< count {
						vals[ci] = f32(inspector_read_array_elem_f64(field_ptr, f, ci))
					}
					has_slider := f.hint.kind == .Slider && f.hint.max > f.hint.min
					changed := false
					switch count {
					case 2:
						v2 := [2]f32{vals[0], vals[1]}
						if has_slider {
							changed = imgui.SliderFloat2(label, &v2, f32(f.hint.min), f32(f.hint.max), "%.2f")
						} else {
							changed = imgui.DragFloat2(label, &v2, 0.5, 0, 0, "%.2f")
						}
						vals[0], vals[1] = v2[0], v2[1]
					case 3:
						v3 := [3]f32{vals[0], vals[1], vals[2]}
						if has_slider {
							changed = imgui.SliderFloat3(label, &v3, f32(f.hint.min), f32(f.hint.max), "%.2f")
						} else {
							changed = imgui.DragFloat3(label, &v3, 0.5, 0, 0, "%.2f")
						}
						vals[0], vals[1], vals[2] = v3[0], v3[1], v3[2]
					case 4:
						if has_slider {
							changed = imgui.SliderFloat4(label, &vals, f32(f.hint.min), f32(f.hint.max), "%.2f")
						} else {
							changed = imgui.DragFloat4(label, &vals, 0.5, 0, 0, "%.2f")
						}
					}
					if changed {
						cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
						if alloc_err == nil {
							mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
							cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
							for ci in 0 ..< count {
								inspector_write_array_elem_f64(cand_f, f, ci, f64(vals[ci]))
							}
							inspector_commit_candidate(host, id, cand)
						}
					}
				} else {
					vals: [4]i32
					for ci in 0 ..< count {
						vals[ci] = i32(math.round(inspector_read_array_elem_f64(field_ptr, f, ci)))
					}
					has_slider := f.hint.kind == .Slider && f.hint.max > f.hint.min
					changed := false
					switch count {
					case 2:
						v2 := [2]i32{vals[0], vals[1]}
						if has_slider {
							changed = imgui.SliderInt2(label, &v2, i32(f.hint.min), i32(f.hint.max))
						} else {
							changed = imgui.DragInt2(label, &v2, 0.5)
						}
						vals[0], vals[1] = v2[0], v2[1]
					case 3:
						v3 := [3]i32{vals[0], vals[1], vals[2]}
						if has_slider {
							changed = imgui.SliderInt3(label, &v3, i32(f.hint.min), i32(f.hint.max))
						} else {
							changed = imgui.DragInt3(label, &v3, 0.5)
						}
						vals[0], vals[1], vals[2] = v3[0], v3[1], v3[2]
					case 4:
						if has_slider {
							changed = imgui.SliderInt4(label, &vals, i32(f.hint.min), i32(f.hint.max))
						} else {
							changed = imgui.DragInt4(label, &vals, 0.5)
						}
					}
					if changed {
						cand, alloc_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
						if alloc_err == nil {
							mem.copy(raw_data(cand), raw_data(slot.live_buf), slot.struct_size)
							cand_f := rawptr(uintptr(raw_data(cand)) + f.offset)
							for ci in 0 ..< count {
								inspector_write_array_elem_f64(cand_f, f, ci, f64(vals[ci]))
							}
							inspector_commit_candidate(host, id, cand)
						}
					}
				}
			}
		}
	} else {
		_ = host
		_ = id
	}
}

// Render the built-in Dear ImGui F4 Inspector window (Configs, Entities, and Perf tabs).
// Called automatically by imgui_backend_render_frame when host.inspector.open is true.
inspector_draw_imgui :: proc(host: ^Host) {
	when DEV_TOOLS_ENABLED {
		if host == nil {
			return
		}

		st := &host.inspector
		diag := host_diagnostics(host)

		// Record rolling frame time history for the Perf tab plot.
		st.frame_history[st.frame_history_idx] = f32(diag.timings.frame_ms)
		st.frame_history_idx = (st.frame_history_idx + 1) % len(st.frame_history)
		if st.frame_history_fill < len(st.frame_history) {
			st.frame_history_fill += 1
		}

		win_sz := host.platform.window_size
		init_w := min(f32(390), f32(win_sz[0]) * 0.42)
		init_h := min(f32(620), f32(win_sz[1]) * 0.88)
		imgui.SetNextWindowPos({f32(win_sz[0]) - init_w - 14, 14}, .FirstUseEver)
		imgui.SetNextWindowSize({init_w, init_h}, .FirstUseEver)

		if !imgui.Begin("MonOdin Inspector (F4)", &st.open) {
			imgui.End()
			return
		}
		defer imgui.End()

		if imgui.BeginTabBar("InspectorTabs") {
			if imgui.BeginTabItem("Configs") {
				st.tab = .Configs
				inspector_draw_configs_tab_imgui(host)
				imgui.EndTabItem()
			}
			if imgui.BeginTabItem("Entities") {
				st.tab = .Entities
				inspector_draw_entities_tab_imgui(host, host.inspector_hooks)
				imgui.EndTabItem()
			}
			if imgui.BeginTabItem("Perf") {
				st.tab = .Perf
				inspector_draw_perf_tab_imgui(host, diag)
				imgui.EndTabItem()
			}
			imgui.EndTabBar()
		}
	} else {
		_ = host
	}
}

// Internal helper: draw the Configs tab inside the Dear ImGui F4 inspector.
inspector_draw_configs_tab_imgui :: proc(host: ^Host) {
	when DEV_TOOLS_ENABLED {
		st := &host.inspector
		total_cfgs := config_count(host)
		metas := make([dynamic]Config_Meta, 0, total_cfgs, context.temp_allocator)
		for idx in 0 ..< total_cfgs {
			if meta, ok := config_meta_at(host, idx); ok {
				append(&metas, meta)
			}
		}

		if len(metas) == 0 {
			imgui.TextDisabled("No registered configs.")
			return
		}

		if st.selected_config < 0 || st.selected_config >= len(metas) {
			st.selected_config = 0
		}
		meta := metas[st.selected_config]

		cur_label := fmt.ctprintf("%s (%s)", meta.record_name, filepath.base(meta.path))
		imgui.SetNextItemWidth(-1)
		if imgui.BeginCombo("##ConfigSelect", cur_label) {
			for m, i in metas {
				is_sel := i == st.selected_config
				lbl := fmt.ctprintf("%s (%s)##cfg_%d", m.record_name, filepath.base(m.path), i)
				if imgui.Selectable(lbl, is_sel) {
					st.selected_config = i
					st.status_conflict = false
					meta = m
				}
				if is_sel {
					imgui.SetItemDefaultFocus()
				}
			}
			imgui.EndCombo()
		}

		imgui.TextDisabled("%s | rev %d | %v", meta.path, meta.revision, meta.policy)

		if imgui.Button("Save") {
			res := config_save_by_id(host, meta.id, .Reject_External_Changes)
			switch res {
			case .Saved:
				inspector_set_status(st, fmt.tprintf("Saved %s", filepath.base(meta.path)), false, false)
			case .External_Conflict:
				inspector_set_status(st, "File changed on disk! Click Force Save or Reload.", true, true, 8_000_000_000)
			case .Invalid_Handle, .Write_Failed:
				inspector_set_status(st, "Save failed (check write permissions).", true, false)
			}
		}
		if st.status_conflict {
			imgui.SameLine()
			if imgui.Button("Force Save") {
				if config_save_by_id(host, meta.id, .Force_Overwrite) == .Saved {
					inspector_set_status(st, fmt.tprintf("Force-saved %s", filepath.base(meta.path)), false, false)
				} else {
					inspector_set_status(st, "Force save failed.", true, false)
				}
			}
		}
		imgui.SameLine()
		if imgui.Button("Reload") {
			reload_configs_now(host)
			inspector_set_status(st, "Reloaded configs from disk.", false, false)
		}

		now := platform_time()
		if st.status_len > 0 && now < st.status_until_ns {
			msg := strings.clone_to_cstring(string(st.status_buf[:st.status_len]), context.temp_allocator)
			col := imgui.Vec4{1.0, 0.45, 0.45, 1.0} if st.status_is_error else imgui.Vec4{0.42, 0.92, 0.62, 1.0}
			imgui.TextColored(col, "%s", msg)
		}
		if len(meta.last_error) > 0 {
			err_c := strings.clone_to_cstring(meta.last_error, context.temp_allocator)
			imgui.TextColored({1.0, 0.45, 0.45, 1.0}, "Error: %s", err_c)
		}

		imgui.Separator()
		if imgui.BeginChild("ConfigFieldsScroll", {0, 0}) {
			inspector_draw_config_fields_imgui(host, meta.id)
		}
		imgui.EndChild()
	} else {
		_ = host
	}
}

// Internal helper: draw the Entities tab inside the Dear ImGui F4 inspector.
inspector_draw_entities_tab_imgui :: proc(host: ^Host, hooks: Inspector_Entity_Hooks) {
	when DEV_TOOLS_ENABLED {
		st := &host.inspector
		if hooks.list_entities == nil {
			imgui.TextDisabled("No entity hooks registered.")
			imgui.TextDisabled("Call set_inspector_entity_hooks(host, ...) in init().")
			return
		}

		entries := make([dynamic]Inspector_Entity_Entry, 0, 64, context.temp_allocator)
		hooks.list_entities(hooks.user_data, &entries)
		imgui.Text("Live Entities: %d", i32(len(entries)))

		list_h := max(imgui.GetContentRegionAvail().y * 0.48, f32(100))
		if imgui.BeginChild("EntityList", {0, list_h}, {.Borders}) {
			for e, idx in entries {
				is_sel := e.id == st.selected_entity && entity_id_valid(st.selected_entity)
				tag_part := fmt.tprintf(" [%s]", e.tag) if len(e.tag) > 0 else ""
				lbl := fmt.ctprintf("%s%s  (%.0f, %.0f)##ent_%d", e.name, tag_part, e.position[0], e.position[1], idx)
				if imgui.Selectable(lbl, is_sel) {
					st.selected_entity = e.id
				}
			}
		}
		imgui.EndChild()

		imgui.Separator()
		if !entity_id_valid(st.selected_entity) {
			imgui.TextDisabled("Select an entity above to inspect details.")
			return
		}

		if hooks.inspect_rows != nil {
			rows := make([dynamic]Inspector_Row, 0, 16, context.temp_allocator)
			hooks.inspect_rows(hooks.user_data, st.selected_entity, &rows)
			if imgui.BeginChild("EntityDetails", {0, 0}) {
				for r in rows {
					lbl_c := strings.clone_to_cstring(r.label, context.temp_allocator)
					val_c := strings.clone_to_cstring(r.value, context.temp_allocator)
					imgui.TextDisabled("%s:", lbl_c)
					imgui.SameLine()
					if r.color != (Color{}) {
						imgui.TextColored(
							{f32(r.color[0]) / 255.0, f32(r.color[1]) / 255.0, f32(r.color[2]) / 255.0, f32(r.color[3]) / 255.0},
							"%s",
							val_c,
						)
					} else {
						imgui.TextUnformatted(val_c)
					}
				}
			}
			imgui.EndChild()
		}
	} else {
		_ = host
		_ = hooks
	}
}

// Internal helper: draw the Perf tab inside the Dear ImGui F4 inspector.
inspector_draw_perf_tab_imgui :: proc(host: ^Host, diag: Diagnostics) {
	when DEV_TOOLS_ENABLED {
		st := &host.inspector
		imgui.Text("FPS: %.1f   Frame: %.2f ms", diag.timings.fps, diag.timings.frame_ms)
		imgui.TextDisabled(
			"CPU: %.2f ms  Upd: %.2f ms  Draw: %.2f ms  Pres: %.2f ms",
			diag.timings.cpu_ms,
			diag.timings.update_ms,
			diag.timings.draw_ms,
			diag.timings.present_ms,
		)

		if st.frame_history_fill > 1 {
			overlay := fmt.ctprintf("%.2f ms (60Hz = 16.67ms)", diag.timings.frame_ms)
			imgui.PlotLines(
				"##FrameTime",
				&st.frame_history[0],
				i32(st.frame_history_fill),
				i32(st.frame_history_idx % max(st.frame_history_fill, 1)),
				overlay,
				0,
				33.33,
				{-1, 72},
			)
		}

		imgui.Separator()
		imgui.Text("Draw: %d submissions (~%d est. batches)", i32(diag.draw.submissions), i32(diag.draw.estimated_batches))
		imgui.TextDisabled("Sprites: %d | Primitives: %d", i32(diag.draw.sprite_draws), i32(diag.draw.primitive_draws))
		imgui.Text("World: %d entities | %d queries (%d hits)", i32(diag.world.entity_count), i32(diag.world.collision.queries), i32(diag.world.collision.hits))
		imgui.Separator()
		imgui.Text(
			"Memory: World %.1f KB | Temp %.1f KB | App %.1f KB",
			f64(diag.memory.world_arena_used) / 1024.0,
			f64(diag.memory.temp_used) / 1024.0,
			f64(diag.memory.persistent_bytes) / 1024.0,
		)
		imgui.TextDisabled(
			"Assets: %d tex, %d RT, %d shaders, %d mats, %d fonts, %d sfx",
			i32(diag.resources.textures),
			i32(diag.resources.render_targets),
			i32(diag.resources.shaders),
			i32(diag.resources.materials),
			i32(diag.resources.fonts),
			i32(diag.audio.sounds_loaded),
		)
	} else {
		_ = host
		_ = diag
	}
}
