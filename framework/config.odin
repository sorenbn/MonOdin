package framework

import "base:runtime"
import "core:fmt"
import "core:mem"
import mem_virtual "core:mem/virtual"
import "core:path/filepath"
import "core:strings"

DEFAULT_CONFIG_POLL_NS :: u64(50_000_000)      // 50 ms file poll interval.
DEFAULT_CONFIG_DEBOUNCE_NS :: u64(75_000_000)  // 75 ms save debounce window.
MAX_CONFIG_LOCK_RETRIES :: 12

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
		watch           = desc.watch,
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

// Mark all watched configs dirty so they reload on the next pre-update boundary
// without waiting for the debounce window.
reload_configs_now :: proc(host: ^Host) {
	for &slot in host.configs.slots {
		if slot.alive && slot.watch {
			slot.dirty = true
			slot.dirty_since_ns = 0
			slot.retry_count = 0
		}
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
