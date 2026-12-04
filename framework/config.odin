package framework

import "base:runtime"
import "core:fmt"
import "core:mem"
import mem_virtual "core:mem/virtual"
import "core:os"
import "core:path/filepath"
import "core:strings"
import win32 "core:sys/windows"

DEFAULT_CONFIG_POLL_NS :: u64(50_000_000)      // 50 ms file poll interval.
DEFAULT_CONFIG_DEBOUNCE_NS :: u64(75_000_000)  // 75 ms save debounce window.
MAX_CONFIG_LOCK_RETRIES :: 12

// Policy controlling how config_save handles a file modified externally since last load/save.
Config_Save_Conflict :: enum {
	Reject_External_Changes, // Refuse to overwrite if disk File_Stamp changed externally.
	Force_Overwrite,         // Overwrite the file on disk regardless of external edits.
}

// Outcome returned by config_save and config_save_by_id.
Config_Save_Status :: enum {
	Saved,
	Invalid_Handle,
	External_Conflict,
	Write_Failed,
}

// Documents when game code should apply a validated config reload.
Config_Reload_Policy :: enum {
	Immediate, // Apply on revision change at the pre-update boundary.
	On_Spawn,  // Apply when spawning new entities.
	On_Reset,  // Apply on world reset (for values requiring world reconstruction).
}

// Untyped generational identifier used by inspection tools to query any registered config.
Config_Id :: struct {
	index:      u32,
	generation: u32,
}

// Compile-time typed handle referencing a registered config struct T owned by Host.
Config_Handle :: struct($T: typeid) {
	id: Config_Id,
}

// Descriptor passed to register_config for a typed Odin config struct T.
Config_Desc :: struct($T: typeid) {
	record_name: string,                                          // Expected header name in file (defaults to Odin type name).
	path:        string,                                          // Path to the line-based config file.
	defaults:    T,                                               // Default values applied before reading file fields.
	policy:      Config_Reload_Policy,                            // Reload application policy metadata.
	constraints: []Config_Constraint,                             // Optional per-field numeric min/max bounds.
	validator:   proc(value: ^T, err: ^strings.Builder) -> bool,  // Optional semantic validator run before publish.
	watch:       bool,                                            // Enable live file watching.
}

// Read-only inspector metadata for one registered config record.
Config_Meta :: struct {
	id:          Config_Id,
	record_name: string,
	path:        string,
	policy:      Config_Reload_Policy,
	revision:    u32,
	type_id:     typeid,
	fields:      []Config_Field_Meta,
	last_error:  string,
}

Config_Validator_Thunk :: #type proc(fn: rawptr, value: rawptr, err: ^strings.Builder) -> bool

Config_Slot :: struct {
	record_name:     string,
	path:            string,
	type_id:         typeid,
	struct_size:     int,
	struct_align:    int,
	policy:          Config_Reload_Policy,
	defaults_buf:    []u8,
	live_buf:        []u8,
	fields:          [dynamic]Config_Field_Meta,
	constraints:     [dynamic]Config_Constraint,
	validator_fn:    rawptr,
	validator_thunk: Config_Validator_Thunk,
	stamp:           File_Stamp,
	dirty:           bool,
	dirty_since_ns:  u64,
	retry_count:     int,
	last_error:      string,
	watch:           bool,
	generation:      u32,
	revision:        u32,
	alive:           bool,
}

Config_Store :: struct {
	allocator:      mem.Allocator,
	string_arena:   mem_virtual.Arena,
	string_pool:    mem.Allocator,
	interned:       [dynamic]string,
	slots:          [dynamic]Config_Slot,
	debounce_ns:    u64,
	poll_interval:  u64,
	last_poll_ns:   u64,
	reload_count:   u64,
	arena_ready:    bool,
}

// Return whether id carries a non-zero generation.
config_id_valid :: proc(id: Config_Id) -> bool {
	return id.generation != 0
}

// Return whether handle carries a non-zero generation.
config_handle_valid :: proc(handle: Config_Handle($T)) -> bool {
	return handle.id.generation != 0
}

// Initialize store with allocator, an append-only persistent string interning arena,
// and optional debounce_ms (0 selects 75 ms). Returns false if arena init fails.
config_store_init :: proc(store: ^Config_Store, debounce_ms: int, allocator: mem.Allocator) -> bool {
	if err := mem_virtual.arena_init_growing(&store.string_arena); err != nil {
		fmt.eprintf("Could not initialize config string pool: %v\n", err)
		return false
	}

	store.allocator = allocator
	store.string_pool = mem_virtual.arena_allocator(&store.string_arena)
	store.interned.allocator = allocator
	store.slots.allocator = allocator
	store.debounce_ns = u64(debounce_ms) * 1_000_000 if debounce_ms > 0 else DEFAULT_CONFIG_DEBOUNCE_NS
	store.poll_interval = min(DEFAULT_CONFIG_POLL_NS, store.debounce_ns)
	store.arena_ready = true
	return true
}

// Release all registered configs and destroy the append-only string interning arena.
config_store_destroy :: proc(store: ^Config_Store) {
	for &slot in store.slots {
		delete(slot.record_name, store.allocator)
		delete(slot.path, store.allocator)
		delete(slot.last_error, store.allocator)
		delete(slot.fields)
		for c in slot.constraints {
			delete(c.field, store.allocator)
		}
		delete(slot.constraints)
		mem.free_bytes(slot.defaults_buf, store.allocator)
		mem.free_bytes(slot.live_buf, store.allocator)
	}

	delete(store.slots)
	delete(store.interned)
	if store.arena_ready {
		mem_virtual.arena_destroy(&store.string_arena)
	}
	store^ = {}
}

// Intern a string into store's append-only pool (deduplicating identical values)
// so slices copied by game code stay valid across all subsequent live reloads.
config_intern_string :: proc(store: ^Config_Store, value: string) -> string {
	if len(value) == 0 {
		return ""
	}
	for existing in store.interned {
		if existing == value {
			return existing
		}
	}

	cloned := strings.clone(value, store.string_pool)
	append(&store.interned, cloned)
	return cloned
}

// Intern all string fields inside a struct buffer through store's persistent pool
// so default and parsed string fields share identical lifetime guarantees.
intern_struct_strings :: proc(store: ^Config_Store, buf: rawptr, fields: []Config_Field_Meta) {
	for f in fields {
		if f.kind == .String {
			ptr := (^string)(uintptr(buf) + f.offset)
			ptr^ = config_intern_string(store, ptr^)
		}
	}
}

// Resolve id to a live Config_Slot, or nil if invalid.
config_store_resolve :: proc(store: ^Config_Store, id: Config_Id) -> ^Config_Slot {
	if id.generation == 0 || int(id.index) >= len(store.slots) {
		return nil
	}

	slot := &store.slots[id.index]
	if !slot.alive || slot.generation != id.generation {
		return nil
	}

	return slot
}

// Replace slot.last_error cleanly on store.allocator.
config_slot_set_error :: proc(store: ^Config_Store, slot: ^Config_Slot, msg: string) {
	delete(slot.last_error, store.allocator)
	slot.last_error = strings.clone(msg, store.allocator) if len(msg) > 0 else ""
}

// Extract the short Odin struct name (without package qualifier) for default record_name.
default_record_name :: proc(T: typeid) -> string {
	ti := type_info_of(T)
	if named, ok := ti.variant.(runtime.Type_Info_Named); ok && len(named.name) > 0 {
		return named.name
	}
	return fmt.tprintf("%v", T)
}

// Validate and apply candidate file text into temporary struct/metadata buffers.
// Only mutates candidate outputs; caller swaps into slot on success.
evaluate_config_candidate :: proc(
	store: ^Config_Store,
	slot: ^Config_Slot,
	text: string,
	cand_buf: []u8,
	cand_fields: []Config_Field_Meta,
) -> (
	err_msg: string,
	ok: bool,
) {
	parsed, parse_err, parse_ok := parse_config_text(slot.path, text, context.temp_allocator)
	defer parsed_config_destroy(&parsed)
	if !parse_ok {
		return parse_err, false
	}

	// Start from registered struct defaults before applying file overrides.
	mem.copy(raw_data(cand_buf), raw_data(slot.defaults_buf), slot.struct_size)
	copy(cand_fields, slot.fields[:])

	// Parse string fields into temp first so failed reloads do not pollute the persistent pool.
	apply_err, apply_ok := apply_parsed_config(
		slot.path,
		slot.record_name,
		&parsed,
		raw_data(cand_buf),
		cand_fields,
		slot.constraints[:],
		context.temp_allocator,
		context.temp_allocator,
	)
	if !apply_ok {
		return apply_err, false
	}

	if slot.validator_fn != nil && slot.validator_thunk != nil {
		b: strings.Builder
		strings.builder_init(&b, context.temp_allocator)
		if !slot.validator_thunk(slot.validator_fn, raw_data(cand_buf), &b) {
			reason := strings.trim_space(strings.to_string(b))
			if len(reason) == 0 {
				reason = "semantic validation failed"
			}
			return fmt.tprintf("%s: %s", slot.path, reason), false
		}
	}

	// Validation succeeded: intern all candidate string fields in the persistent pool.
	intern_struct_strings(store, raw_data(cand_buf), cand_fields)
	return "", true
}

// Clean and normalize a config file path into allocator.
clean_config_path :: proc(path: string, allocator: mem.Allocator) -> (string, bool) {
	cleaned, err := filepath.clean(path, allocator)
	return cleaned, err == nil && len(cleaned) > 0
}

// Register a typed Odin config struct T with host, load its initial values from
// desc.path on top of desc.defaults, run constraints and optional semantic validator,
// and publish revision 1. Returns false with a diagnostic if schema, parse, or validation fails.
register_config :: proc(host: ^Host, desc: Config_Desc($T)) -> (Config_Handle(T), bool) {
	store := &host.configs
	alloc := store.allocator

	if len(desc.path) == 0 {
		fmt.eprintln("register_config requires a non-empty file path.")
		return {}, false
	}

	fields, schema_err, schema_ok := build_config_field_schema(T, alloc)
	if !schema_ok {
		fmt.eprintln(schema_err)
		delete(schema_err, alloc)
		return {}, false
	}

	clean_path, clean_ok := clean_config_path(desc.path, context.temp_allocator)
	if !clean_ok {
		delete(fields)
		fmt.eprintf("Invalid config path '%s'.\n", desc.path)
		return {}, false
	}

	stamp, _, _ := query_file_stamp(clean_path)
	raw_bytes, _, read_ok := read_file_tolerant(clean_path, context.temp_allocator)
	if !read_ok || len(raw_bytes) == 0 {
		delete(fields)
		fmt.eprintf("Could not read config file '%s'.\n", clean_path)
		return {}, false
	}

	struct_size := size_of(T)
	struct_align := align_of(T)
	defaults_buf, d_err := mem.alloc_bytes(struct_size, struct_align, alloc)
	live_buf, l_err := mem.alloc_bytes(struct_size, struct_align, alloc)
	if d_err != nil || l_err != nil {
		mem.free_bytes(defaults_buf, alloc)
		mem.free_bytes(live_buf, alloc)
		delete(fields)
		return {}, false
	}

	defaults_val := desc.defaults
	mem.copy(raw_data(defaults_buf), &defaults_val, struct_size)
	intern_struct_strings(store, raw_data(defaults_buf), fields[:])

	rec_name := desc.record_name if len(desc.record_name) > 0 else default_record_name(T)
	constraints: [dynamic]Config_Constraint
	constraints.allocator = alloc
	for c in desc.constraints {
		append(
			&constraints,
			Config_Constraint{
				field   = strings.clone(c.field, alloc),
				has_min = c.has_min,
				min_val = c.min_val,
				has_max = c.has_max,
				max_val = c.max_val,
			},
		)
	}

	thunk: Config_Validator_Thunk = nil
	if desc.validator != nil {
		thunk = proc(fn: rawptr, value: rawptr, err: ^strings.Builder) -> bool {
			typed_fn := (proc(^T, ^strings.Builder) -> bool)(fn)
			return typed_fn((^T)(value), err)
		}
	}

	slot := Config_Slot {
		record_name     = strings.clone(rec_name, alloc),
		path            = strings.clone(clean_path, alloc),
		type_id         = T,
		struct_size     = struct_size,
		struct_align    = struct_align,
		policy          = desc.policy,
		defaults_buf    = defaults_buf,
		live_buf        = live_buf,
		fields          = fields,
		constraints     = constraints,
		validator_fn    = rawptr(desc.validator),
		validator_thunk = thunk,
		stamp           = stamp,
		watch           = desc.watch when LIVE_RELOAD_ENABLED else false,
		generation      = 1,
		revision        = 1,
		alive           = true,
	}

	cand_fields, _ := make([]Config_Field_Meta, len(slot.fields), context.temp_allocator)
	eval_err, eval_ok := evaluate_config_candidate(
		store,
		&slot,
		string(raw_bytes),
		slot.live_buf,
		cand_fields,
	)
	if !eval_ok {
		fmt.eprintln(eval_err)
		delete(slot.record_name, alloc)
		delete(slot.path, alloc)
		delete(slot.fields)
		for c in slot.constraints {
			delete(c.field, alloc)
		}
		delete(slot.constraints)
		mem.free_bytes(slot.defaults_buf, alloc)
		mem.free_bytes(slot.live_buf, alloc)
		return {}, false
	}

	copy(slot.fields[:], cand_fields)
	index := u32(len(store.slots))
	append(&store.slots, slot)
	return {id = {index = index, generation = 1}}, true
}

// Read the currently published typed value and monotonic revision for handle.
// Returned strings point into the host's append-only intern pool and stay valid
// across all subsequent live reloads.
config_get :: proc(host: ^Host, handle: Config_Handle($T)) -> (value: T, revision: u32, ok: bool) {
	slot := config_store_resolve(&host.configs, handle.id)
	if slot == nil || slot.type_id != T {
		return {}, 0, false
	}

	mem.copy(&value, raw_data(slot.live_buf), size_of(T))
	return value, slot.revision, true
}

// Return the current monotonic revision number for handle (0 if invalid).
config_revision :: proc(host: ^Host, handle: Config_Handle($T)) -> u32 {
	slot := config_store_resolve(&host.configs, handle.id)
	if slot == nil || slot.type_id != T {
		return 0
	}

	return slot.revision
}

// Return the most recent reload error diagnostic for handle, or "" when healthy.
config_last_error :: proc(host: ^Host, handle: Config_Handle($T)) -> string {
	slot := config_store_resolve(&host.configs, handle.id)
	if slot == nil || slot.type_id != T {
		return ""
	}

	return slot.last_error
}

// Return the total number of registered config records on host.
config_count :: proc(host: ^Host) -> int {
	return len(host.configs.slots)
}

// Return read-only inspector metadata (fields, Odin types, UI hints, revision,
// reload policy, and any error) for the registered config at index.
config_meta_at :: proc(host: ^Host, index: int) -> (Config_Meta, bool) {
	if index < 0 || index >= len(host.configs.slots) {
		return {}, false
	}

	slot := &host.configs.slots[index]
	if !slot.alive {
		return {}, false
	}

	return {
		id          = {index = u32(index), generation = slot.generation},
		record_name = slot.record_name,
		path        = slot.path,
		policy      = slot.policy,
		revision    = slot.revision,
		type_id     = slot.type_id,
		fields      = slot.fields[:],
		last_error  = slot.last_error,
	}, true
}

// Return read-only inspector metadata for a typed Config_Handle.
config_meta :: proc(host: ^Host, handle: Config_Handle($T)) -> (Config_Meta, bool) {
	slot := config_store_resolve(&host.configs, handle.id)
	if slot == nil || slot.type_id != T {
		return {}, false
	}

	return config_meta_at(host, int(handle.id.index))
}

// Look up one field's reflection and UI hint metadata inside meta by name.
config_find_field :: proc(meta: Config_Meta, name: string) -> (Config_Field_Meta, bool) {
	for f in meta.fields {
		if f.name == name {
			return f, true
		}
	}

	return {}, false
}

// Return a validated Odin `any` referencing the live published value of field_name
// on config id (intended for debug inspectors). Valid until the next pre-update reload.
config_read_field_any :: proc(host: ^Host, id: Config_Id, field_name: string) -> (any, bool) {
	slot := config_store_resolve(&host.configs, id)
	if slot == nil {
		return nil, false
	}

	for f in slot.fields {
		if f.name == field_name {
			ptr := rawptr(uintptr(raw_data(slot.live_buf)) + f.offset)
			return any{data = ptr, id = f.type_id}, true
		}
	}

	return nil, false
}

// Read a scalar numeric field value as f64 for constraint checking and serialization.
config_read_scalar_f64 :: proc(ptr: rawptr, kind: Config_Field_Kind, size: int) -> (f64, bool) {
	switch kind {
	case .Float:
		if size == 4 {
			return f64((^f32)(ptr)^), true
		}
		if size == 8 {
			return (^f64)(ptr)^, true
		}
	case .Int:
		switch size {
		case 1:
			return f64((^i8)(ptr)^), true
		case 2:
			return f64((^i16)(ptr)^), true
		case 4:
			return f64((^i32)(ptr)^), true
		case 8:
			return f64((^i64)(ptr)^), true
		}
	case .Uint:
		switch size {
		case 1:
			return f64((^u8)(ptr)^), true
		case 2:
			return f64((^u16)(ptr)^), true
		case 4:
			return f64((^u32)(ptr)^), true
		case 8:
			return f64((^u64)(ptr)^), true
		}
	case .Bool, .String, .Enum, .Array_Float, .Array_Int, .Array_Uint:
	}
	return 0, false
}

// Validate an untyped candidate byte buffer for config id against all registered
// constraints and semantic validators, intern any string fields, publish into live
// storage, and increment revision. Keeps existing live values untouched on failure.
config_apply_bytes :: proc(host: ^Host, id: Config_Id, cand_bytes: []u8) -> (err_msg: string, ok: bool) {
	store := &host.configs
	slot := config_store_resolve(store, id)
	if slot == nil || len(cand_bytes) != slot.struct_size {
		return "invalid config handle or candidate size", false
	}

	cand_ptr := raw_data(cand_bytes)

	// Check numeric min/max constraints.
	for c in slot.constraints {
		for f in slot.fields {
			if f.name != c.field {
				continue
			}
			f_ptr := rawptr(uintptr(cand_ptr) + f.offset)
			if val, is_num := config_read_scalar_f64(f_ptr, f.kind, f.size); is_num {
				if c.has_min && val < c.min_val {
					return fmt.tprintf("%s: field '%s' value %g is below minimum %g.", slot.path, f.name, val, c.min_val), false
				}
				if c.has_max && val > c.max_val {
					return fmt.tprintf("%s: field '%s' value %g exceeds maximum %g.", slot.path, f.name, val, c.max_val), false
				}
			}
			break
		}
	}

	// Run optional semantic validator before publishing.
	if slot.validator_fn != nil && slot.validator_thunk != nil {
		b: strings.Builder
		strings.builder_init(&b, context.temp_allocator)
		if !slot.validator_thunk(slot.validator_fn, cand_ptr, &b) {
			reason := strings.trim_space(strings.to_string(b))
			if len(reason) == 0 {
				reason = "semantic validation failed"
			}
			return fmt.tprintf("%s: %s", slot.path, reason), false
		}
	}

	// Intern all string fields in the append-only persistent pool so slices never dangle.
	intern_struct_strings(store, cand_ptr, slot.fields[:])

	changed := mem.compare(slot.live_buf, cand_bytes) != 0
	mem.copy(raw_data(slot.live_buf), cand_ptr, slot.struct_size)
	config_slot_set_error(store, slot, "")
	if changed {
		slot.revision += 1
	}
	return "", true
}

// Validate an in-memory config value against all registered constraints and semantic
// validators, intern any string fields, publish into live storage, and increment revision.
// Keeps existing live values untouched on validation failure.
config_set :: proc(host: ^Host, handle: Config_Handle($T), value: T) -> (err_msg: string, ok: bool) {
	slot := config_store_resolve(&host.configs, handle.id)
	if slot == nil || slot.type_id != typeid_of(T) {
		return "invalid config handle", false
	}

	cand := value
	return config_apply_bytes(host, handle.id, ([^]u8)(&cand)[:size_of(T)])
}

// Reset the live values of config id back to its registered defaults and increment revision.
config_reset_defaults :: proc(host: ^Host, id: Config_Id) -> bool {
	slot := config_store_resolve(&host.configs, id)
	if slot == nil || len(slot.defaults_buf) != slot.struct_size {
		return false
	}

	cand, err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
	if err != nil {
		return false
	}
	mem.copy(raw_data(cand), raw_data(slot.defaults_buf), slot.struct_size)
	_, ok := config_apply_bytes(host, id, cand)
	return ok
}

// Return optional min/max constraint bounds registered for field_name on config id.
config_field_constraint :: proc(host: ^Host, id: Config_Id, field_name: string) -> (Config_Constraint, bool) {
	slot := config_store_resolve(&host.configs, id)
	if slot == nil {
		return {}, false
	}
	for c in slot.constraints {
		if c.field == field_name {
			return c, true
		}
	}
	return {}, false
}

// Format a single typed scalar/array/enum/string config field value into builder b.
write_config_field_value :: proc(b: ^strings.Builder, ptr: rawptr, f: Config_Field_Meta) {
	switch f.kind {
	case .Float:
		if f.size == 4 {
			fmt.sbprintf(b, "%g", (^f32)(ptr)^)
		} else {
			fmt.sbprintf(b, "%g", (^f64)(ptr)^)
		}
	case .Int:
		switch f.size {
		case 1:
			fmt.sbprintf(b, "%d", (^i8)(ptr)^)
		case 2:
			fmt.sbprintf(b, "%d", (^i16)(ptr)^)
		case 4:
			fmt.sbprintf(b, "%d", (^i32)(ptr)^)
		case 8:
			fmt.sbprintf(b, "%d", (^i64)(ptr)^)
		}
	case .Uint:
		switch f.size {
		case 1:
			fmt.sbprintf(b, "%d", (^u8)(ptr)^)
		case 2:
			fmt.sbprintf(b, "%d", (^u16)(ptr)^)
		case 4:
			fmt.sbprintf(b, "%d", (^u32)(ptr)^)
		case 8:
			fmt.sbprintf(b, "%d", (^u64)(ptr)^)
		}
	case .Bool:
		strings.write_string(b, "true" if (^bool)(ptr)^ else "false")
	case .String:
		s := (^string)(ptr)^
		strings.write_byte(b, '"')
		for i in 0 ..< len(s) {
			ch := s[i]
			switch ch {
			case '"':
				strings.write_string(b, `\"`)
			case '\\':
				strings.write_string(b, `\\`)
			case '\n':
				strings.write_string(b, `\n`)
			case '\r':
				strings.write_string(b, `\r`)
			case '\t':
				strings.write_string(b, `\t`)
			case:
				strings.write_byte(b, ch)
			}
		}
		strings.write_byte(b, '"')
	case .Enum:
		ti := runtime.type_info_base(type_info_of(f.type_id))
		if enum_info, ok := ti.variant.(runtime.Type_Info_Enum); ok {
			val: i64
			switch f.size {
			case 1:
				val = i64((^i8)(ptr)^)
			case 2:
				val = i64((^i16)(ptr)^)
			case 4:
				val = i64((^i32)(ptr)^)
			case 8:
				val = (^i64)(ptr)^
			}
			for ev, idx in enum_info.values {
				if i64(ev) == val && idx < len(enum_info.names) {
					strings.write_string(b, enum_info.names[idx])
					return
				}
			}
			fmt.sbprintf(b, "%d", val)
		}
	case .Array_Float:
		elem_sz := f.size / max(f.elem_count, 1)
		strings.write_byte(b, '[')
		for i in 0 ..< f.elem_count {
			if i > 0 {
				strings.write_string(b, ", ")
			}
			ep := rawptr(uintptr(ptr) + uintptr(i * elem_sz))
			if elem_sz == 4 {
				fmt.sbprintf(b, "%g", (^f32)(ep)^)
			} else {
				fmt.sbprintf(b, "%g", (^f64)(ep)^)
			}
		}
		strings.write_byte(b, ']')
	case .Array_Int:
		elem_sz := f.size / max(f.elem_count, 1)
		strings.write_byte(b, '[')
		for i in 0 ..< f.elem_count {
			if i > 0 {
				strings.write_string(b, ", ")
			}
			ep := rawptr(uintptr(ptr) + uintptr(i * elem_sz))
			switch elem_sz {
			case 1:
				fmt.sbprintf(b, "%d", (^i8)(ep)^)
			case 2:
				fmt.sbprintf(b, "%d", (^i16)(ep)^)
			case 4:
				fmt.sbprintf(b, "%d", (^i32)(ep)^)
			case 8:
				fmt.sbprintf(b, "%d", (^i64)(ep)^)
			}
		}
		strings.write_byte(b, ']')
	case .Array_Uint:
		elem_sz := f.size / max(f.elem_count, 1)
		strings.write_byte(b, '[')
		for i in 0 ..< f.elem_count {
			if i > 0 {
				strings.write_string(b, ", ")
			}
			ep := rawptr(uintptr(ptr) + uintptr(i * elem_sz))
			switch elem_sz {
			case 1:
				fmt.sbprintf(b, "%d", (^u8)(ep)^)
			case 2:
				fmt.sbprintf(b, "%d", (^u16)(ep)^)
			case 4:
				fmt.sbprintf(b, "%d", (^u32)(ep)^)
			case 8:
				fmt.sbprintf(b, "%d", (^u64)(ep)^)
			}
		}
		strings.write_byte(b, ']')
	}
}

// Serialize a registered config record (including its [Slider(min, max)] UI hints) into
// MonOdin's line-based .cfg text format allocated with allocator.
format_config_to_string :: proc(host: ^Host, id: Config_Id, allocator: mem.Allocator) -> (string, bool) {
	slot := config_store_resolve(&host.configs, id)
	if slot == nil {
		return "", false
	}

	b: strings.Builder
	strings.builder_init(&b, allocator)
	fmt.sbprintf(&b, "%s:\n", slot.record_name)

	for f, idx in slot.fields {
		if idx > 0 && f.hint.kind != .None {
			strings.write_byte(&b, '\n')
		}
		if f.hint.kind == .Slider {
			fmt.sbprintf(&b, "[Slider(%g, %g)]\n", f.hint.min, f.hint.max)
		}
		fmt.sbprintf(&b, "%s: ", f.name)
		ptr := rawptr(uintptr(raw_data(slot.live_buf)) + f.offset)
		write_config_field_value(&b, ptr, f)
		strings.write_byte(&b, '\n')
	}

	return strings.to_string(b), true
}

// Atomically write data to path by writing a sibling temp file and replacing path via
// Win32 MoveFileExW(MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH).
write_file_atomic :: proc(path: string, data: []u8) -> bool {
	tmp_path := fmt.tprintf("%s.monodin_tmp", path)
	if err := os.write_entire_file(tmp_path, data); err != nil {
		fmt.eprintf("Could not write temporary config file '%s': %v\n", tmp_path, err)
		return false
	}

	tmp_w := win32.utf8_to_wstring(tmp_path, context.temp_allocator)
	dst_w := win32.utf8_to_wstring(path, context.temp_allocator)
	flags := win32.DWORD(win32.MOVEFILE_REPLACE_EXISTING | win32.MOVEFILE_WRITE_THROUGH)
	if !win32.MoveFileExW(tmp_w, dst_w, flags) {
		fmt.eprintf("Atomic replace failed for '%s' (Win32 error %d).\n", path, win32.GetLastError())
		_ = os.remove(tmp_path)
		return false
	}

	return true
}

// Save the live values and UI hints of config id back to its source .cfg file atomically.
// Checks for external on-disk modifications when conflict == .Reject_External_Changes, and
// updates the tracked File_Stamp on success so saving does not trigger a spurious reload.
config_save_by_id :: proc(
	host: ^Host,
	id: Config_Id,
	conflict: Config_Save_Conflict = .Reject_External_Changes,
) -> Config_Save_Status {
	slot := config_store_resolve(&host.configs, id)
	if slot == nil || len(slot.path) == 0 {
		return .Invalid_Handle
	}

	if conflict == .Reject_External_Changes {
		disk_stamp, locked, exists := query_file_stamp(slot.path)
		if locked || (exists && disk_stamp != slot.stamp) {
			return .External_Conflict
		}
	}

	text, ok := format_config_to_string(host, id, context.temp_allocator)
	if !ok {
		return .Write_Failed
	}

	if !write_file_atomic(slot.path, transmute([]u8)text) {
		return .Write_Failed
	}

	if new_stamp, _, exists := query_file_stamp(slot.path); exists {
		slot.stamp = new_stamp
	}
	slot.dirty = false
	slot.retry_count = 0
	return .Saved
}

// Save the live values and UI hints of typed config handle back to its source .cfg file
// atomically. See config_save_by_id for conflict-handling semantics.
config_save :: proc(
	host: ^Host,
	handle: Config_Handle($T),
	conflict: Config_Save_Conflict = .Reject_External_Changes,
) -> Config_Save_Status {
	return config_save_by_id(host, handle.id, conflict)
}

// Mark all watched configs dirty so they reload on the next pre-update boundary
// without waiting for the debounce window.
// No-op when LIVE_RELOAD_ENABLED is false (default in Release builds).
reload_configs_now :: proc(host: ^Host) {
	when LIVE_RELOAD_ENABLED {
		for &slot in host.configs.slots {
			if slot.alive && slot.watch {
				slot.dirty = true
				slot.dirty_since_ns = 0
				slot.retry_count = 0
			}
		}
	} else {
		_ = host
	}
}

// Count registered configs currently holding a reload diagnostic error.
host_config_reload_errors :: proc(host: ^Host) -> int {
	count := 0
	for slot in host.configs.slots {
		if slot.alive && len(slot.last_error) > 0 {
			count += 1
		}
	}
	return count
}

// Attempt to reload one config slot atomically, keeping previous live values AND
// previous UI hints untouched if reading, parsing, constraints, or semantic validation fail.
reload_config_slot :: proc(store: ^Config_Store, slot: ^Config_Slot, now_ns: u64) {
	stamp, stamp_locked, exists := query_file_stamp(slot.path)
	if stamp_locked || !exists {
		if slot.retry_count < MAX_CONFIG_LOCK_RETRIES {
			slot.retry_count += 1
			slot.dirty_since_ns = now_ns
			return
		}
		err := fmt.tprintf("Config '%s' unavailable during reload (locked or missing).", slot.path)
		config_slot_set_error(store, slot, err)
		fmt.eprintln(err)
		slot.dirty = false
		return
	}

	raw_bytes, read_locked, read_ok := read_file_tolerant(slot.path, context.temp_allocator)
	if read_locked || (read_ok && len(raw_bytes) == 0) {
		if slot.retry_count < MAX_CONFIG_LOCK_RETRIES {
			slot.retry_count += 1
			slot.dirty_since_ns = now_ns
			return
		}
		err := fmt.tprintf("Config '%s' remained locked or empty during reload.", slot.path)
		config_slot_set_error(store, slot, err)
		fmt.eprintln(err)
		slot.dirty = false
		return
	}
	if !read_ok {
		err := fmt.tprintf("Could not read config '%s' during reload.", slot.path)
		config_slot_set_error(store, slot, err)
		fmt.eprintln(err)
		slot.dirty = false
		return
	}

	cand_buf, buf_err := mem.alloc_bytes(slot.struct_size, slot.struct_align, context.temp_allocator)
	cand_fields, fld_err := make([]Config_Field_Meta, len(slot.fields), context.temp_allocator)
	if buf_err != nil || fld_err != nil {
		slot.dirty = false
		return
	}

	eval_err, eval_ok := evaluate_config_candidate(store, slot, string(raw_bytes), cand_buf, cand_fields)
	if !eval_ok {
		config_slot_set_error(store, slot, eval_err)
		fmt.eprintf("Config '%s' reload failed (keeping revision %d): %s\n", slot.record_name, slot.revision, eval_err)
		slot.stamp = stamp
		slot.dirty = false
		return
	}

	// Atomic publish at pre-update boundary; only bump revision when values or metadata changed.
	changed := mem.compare(slot.live_buf, cand_buf) != 0
	if !changed {
		for f, i in cand_fields {
			if f.hint != slot.fields[i].hint || f.from_file != slot.fields[i].from_file {
				changed = true
				break
			}
		}
	}

	mem.copy(raw_data(slot.live_buf), raw_data(cand_buf), slot.struct_size)
	copy(slot.fields[:], cand_fields)
	slot.stamp = stamp
	slot.dirty = false
	slot.retry_count = 0
	config_slot_set_error(store, slot, "")
	if changed {
		slot.revision += 1
		store.reload_count += 1
		fmt.printf("Reloaded config '%s' (revision %d).\n", slot.record_name, slot.revision)
	}
}

// Pre-update boundary service: poll watched config files with debouncing and
// publish validated updates before any simulation ticks run for the frame.
config_store_poll_reloads :: proc(host: ^Host, now_ns: u64) {
	store := &host.configs
	poll_due := store.last_poll_ns == 0 || (now_ns - store.last_poll_ns) >= store.poll_interval
	if poll_due {
		store.last_poll_ns = now_ns
	}

	for &slot in store.slots {
		if !slot.alive || !slot.watch {
			continue
		}

		if poll_due {
			stamp, locked, exists := query_file_stamp(slot.path)
			if locked {
				slot.dirty = true
				if slot.dirty_since_ns != 0 {
					slot.dirty_since_ns = now_ns
				}
			} else if exists && stamp != slot.stamp {
				slot.stamp = stamp
				slot.dirty = true
				if slot.dirty_since_ns != 0 {
					slot.dirty_since_ns = now_ns
				}
				slot.retry_count = 0
			}
		}

		if slot.dirty && (slot.dirty_since_ns == 0 || (now_ns - slot.dirty_since_ns) >= store.debounce_ns) {
			reload_config_slot(store, &slot, now_ns)
		}
	}
}
