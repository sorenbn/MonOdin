package framework

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:strconv"
import "core:strings"

UI_Hint_Kind :: enum {
	None,
	Slider,
}

// Inline UI hint parsed from a line such as "[Slider(0, 45)]" above a config field.
UI_Hint :: struct {
	kind: UI_Hint_Kind,
	min:  f64,
	max:  f64,
}

Config_Field_Kind :: enum {
	Float,
	Int,
	Uint,
	Bool,
	String,
	Enum,
	Array_Float,
	Array_Int,
	Array_Uint,
}

// Per-field reflection and UI hint metadata exposed for a debug inspector.
Config_Field_Meta :: struct {
	name:        string,
	kind:        Config_Field_Kind,
	type_id:     typeid,
	offset:      uintptr,
	size:        int,
	elem_count:  int,
	hint:        UI_Hint,
	source_line: int,
	from_file:   bool,
}

// Optional numeric min/max constraint enforced on a config field during load/reload.
Config_Constraint :: struct {
	field:   string,
	has_min: bool,
	min_val: f64,
	has_max: bool,
	max_val: f64,
}

Parsed_Config_Field :: struct {
	name:  string,
	value: string,
	hint:  UI_Hint,
	line:  int,
}

Parsed_Config :: struct {
	allocator:   mem.Allocator,
	record_name: string,
	header_line: int,
	fields:      [dynamic]Parsed_Config_Field,
}

// Release all memory owned by parsed.
parsed_config_destroy :: proc(parsed: ^Parsed_Config) {
	alloc := parsed.allocator
	delete(parsed.record_name, alloc)
	for f in parsed.fields {
		delete(f.name, alloc)
		delete(f.value, alloc)
	}
	delete(parsed.fields)
	parsed^ = {}
}

// Strip a # comment that sits outside double-quoted string literals and trim spaces.
strip_config_comment :: proc(raw_line: string) -> string {
	line := strings.trim_right(raw_line, "\r")
	in_quotes := false
	escaped := false

	for i := 0; i < len(line); i += 1 {
		ch := line[i]
		if escaped {
			escaped = false
			continue
		}
		if ch == '\\' && in_quotes {
			escaped = true
			continue
		}
		if ch == '"' {
			in_quotes = !in_quotes
			continue
		}
		if ch == '#' && !in_quotes {
			line = line[:i]
			break
		}
	}

	return strings.trim_space(line)
}

// Parse an inline UI hint line such as "[Slider(0, 45)]".
parse_ui_hint :: proc(
	source_name: string,
	line_num: int,
	line: string,
	allocator: mem.Allocator,
) -> (
	hint: UI_Hint,
	err_msg: string,
	ok: bool,
) {
	if !strings.has_prefix(line, "[") || !strings.has_suffix(line, "]") {
		return {}, fmt.aprintf("%s:%d: malformed hint '%s' (missing closing ']').", source_name, line_num, line, allocator = allocator), false
	}

	inner := strings.trim_space(line[1 : len(line) - 1])
	if !strings.has_prefix(inner, "Slider(") || !strings.has_suffix(inner, ")") {
		return {}, fmt.aprintf("%s:%d: unsupported or malformed UI hint '[%s]' (expected '[Slider(min, max)]').", source_name, line_num, inner, allocator = allocator), false
	}

	args := strings.trim_space(inner[len("Slider(") : len(inner) - 1])
	comma := strings.index_byte(args, ',')
	if comma <= 0 || comma >= len(args) - 1 {
		return {}, fmt.aprintf("%s:%d: Slider hint requires two numbers 'Slider(min, max)'.", source_name, line_num, allocator = allocator), false
	}

	min_str := strings.trim_space(args[:comma])
	max_str := strings.trim_space(args[comma + 1:])
	min_v, ok_min := strconv.parse_f64(min_str)
	max_v, ok_max := strconv.parse_f64(max_str)
	if !ok_min || !ok_max || math.is_nan(min_v) || math.is_nan(max_v) || math.is_inf(min_v, 0) || math.is_inf(max_v, 0) {
		return {}, fmt.aprintf("%s:%d: Slider bounds must be finite numbers.", source_name, line_num, allocator = allocator), false
	}
	if min_v >= max_v {
		return {}, fmt.aprintf("%s:%d: Slider min (%g) must be less than max (%g).", source_name, line_num, min_v, max_v, allocator = allocator), false
	}

	return {kind = .Slider, min = min_v, max = max_v}, "", true
}

// Parse one line-based config file into a Parsed_Config record with UI hints and
// line numbers. Rejects missing headers, duplicate fields, and malformed or orphan hints.
parse_config_text :: proc(
	source_name: string,
	text: string,
	allocator: mem.Allocator,
) -> (
	parsed: Parsed_Config,
	err_msg: string,
	ok: bool,
) {
	parsed.allocator = allocator
	parsed.fields.allocator = allocator

	has_header := false
	pending_hint: UI_Hint
	pending_hint_line := 0

	line_num := 0
	remaining := text

	for len(remaining) > 0 {
		raw_line: string
		if nl := strings.index_byte(remaining, '\n'); nl >= 0 {
			raw_line = remaining[:nl]
			remaining = remaining[nl + 1:]
		} else {
			raw_line = remaining
			remaining = ""
		}
		line_num += 1

		line := strip_config_comment(raw_line)
		if len(line) == 0 {
			continue
		}

		if !has_header {
			if !strings.has_suffix(line, ":") {
				parsed_config_destroy(&parsed)
				return {}, fmt.aprintf("%s:%d: expected record header '<Record_Name>:', got '%s'.", source_name, line_num, line, allocator = allocator), false
			}
			rec := strings.trim_space(line[:len(line) - 1])
			if len(rec) == 0 || strings.index_byte(rec, ':') >= 0 || strings.index_byte(rec, ' ') >= 0 {
				parsed_config_destroy(&parsed)
				return {}, fmt.aprintf("%s:%d: invalid record header '%s'.", source_name, line_num, line, allocator = allocator), false
			}

			parsed.record_name = strings.clone(rec, allocator)
			parsed.header_line = line_num
			has_header = true
			continue
		}

		if strings.has_prefix(line, "[") {
			if pending_hint.kind != .None {
				parsed_config_destroy(&parsed)
				return {}, fmt.aprintf("%s:%d: consecutive UI hint before a field (previous hint at line %d).", source_name, line_num, pending_hint_line, allocator = allocator), false
			}
			hint, hint_err, hint_ok := parse_ui_hint(source_name, line_num, line, allocator)
			if !hint_ok {
				parsed_config_destroy(&parsed)
				return {}, hint_err, false
			}
			pending_hint = hint
			pending_hint_line = line_num
			continue
		}

		colon := strings.index_byte(line, ':')
		if colon <= 0 {
			parsed_config_destroy(&parsed)
			return {}, fmt.aprintf("%s:%d: expected 'name: value', got '%s'.", source_name, line_num, line, allocator = allocator), false
		}

		name := strings.trim_space(line[:colon])
		value := strings.trim_space(line[colon + 1:])
		if len(name) == 0 {
			parsed_config_destroy(&parsed)
			return {}, fmt.aprintf("%s:%d: field name cannot be empty.", source_name, line_num, allocator = allocator), false
		}
		if len(value) == 0 {
			parsed_config_destroy(&parsed)
			return {}, fmt.aprintf("%s:%d: field '%s' is missing a value.", source_name, line_num, name, allocator = allocator), false
		}

		for existing in parsed.fields {
			if existing.name == name {
				parsed_config_destroy(&parsed)
				return {}, fmt.aprintf("%s:%d: duplicate field '%s' (first defined at line %d).", source_name, line_num, name, existing.line, allocator = allocator), false
			}
		}

		append(
			&parsed.fields,
			Parsed_Config_Field{
				name  = strings.clone(name, allocator),
				value = strings.clone(value, allocator),
				hint  = pending_hint,
				line  = line_num,
			},
		)
		pending_hint = {}
		pending_hint_line = 0
	}

	if !has_header {
		parsed_config_destroy(&parsed)
		return {}, fmt.aprintf("%s: config file is empty (missing '<Record_Name>:' header).", source_name, allocator = allocator), false
	}

	if pending_hint.kind != .None {
		parsed_config_destroy(&parsed)
		return {}, fmt.aprintf("%s:%d: trailing UI hint has no following field.", source_name, pending_hint_line, allocator = allocator), false
	}

	return parsed, "", true
}

// Classify one Odin struct field type for config parsing and reflection metadata.
classify_config_field_type :: proc(
	ti: ^runtime.Type_Info,
) -> (
	kind: Config_Field_Kind,
	elem_count: int,
	ok: bool,
) {
	base := runtime.type_info_base(ti)

	#partial switch v in base.variant {
	case runtime.Type_Info_Float:
		if base.size == 4 || base.size == 8 {
			return .Float, 1, true
		}
	case runtime.Type_Info_Integer:
		if base.size == 1 || base.size == 2 || base.size == 4 || base.size == 8 {
			return (.Int if v.signed else .Uint), 1, true
		}
	case runtime.Type_Info_Boolean:
		if base.size == 1 {
			return .Bool, 1, true
		}
	case runtime.Type_Info_String:
		if !v.is_cstring {
			return .String, 1, true
		}
	case runtime.Type_Info_Enum:
		return .Enum, 1, true
	case runtime.Type_Info_Array:
		if v.count >= 1 && v.count <= 16 {
			elem_base := runtime.type_info_base(v.elem)
			#partial switch ev in elem_base.variant {
			case runtime.Type_Info_Float:
				if elem_base.size == 4 || elem_base.size == 8 {
					return .Array_Float, v.count, true
				}
			case runtime.Type_Info_Integer:
				if elem_base.size == 1 || elem_base.size == 2 || elem_base.size == 4 || elem_base.size == 8 {
					return (.Array_Int if ev.signed else .Array_Uint), v.count, true
				}
			}
		}
	}

	return {}, 0, false
}

// Inspect Odin struct type T and construct its Config_Field_Meta descriptor list.
// Rejects non-structs or fields containing pointers, slices, dynamic arrays, or maps.
build_config_field_schema :: proc(
	T: typeid,
	allocator: mem.Allocator,
) -> (
	fields: [dynamic]Config_Field_Meta,
	err_msg: string,
	ok: bool,
) {
	ti := runtime.type_info_base(type_info_of(T))
	struct_info, is_struct := ti.variant.(runtime.Type_Info_Struct)
	if !is_struct {
		return {}, fmt.aprintf("Config type %v must be a struct.", T, allocator = allocator), false
	}

	fields.allocator = allocator
	for i in 0 ..< struct_info.field_count {
		name := struct_info.names[i]
		field_ti := struct_info.types[i]
		kind, count, supported := classify_config_field_type(field_ti)
		if !supported {
			delete(fields)
			return {}, fmt.aprintf(
				"Config struct %v field '%s' has unsupported type %v (use numbers, bool, string, enum, or fixed numeric arrays).",
				T,
				name,
				field_ti.id,
				allocator = allocator,
			), false
		}

		append(
			&fields,
			Config_Field_Meta{
				name       = name,
				kind       = kind,
				type_id    = field_ti.id,
				offset     = struct_info.offsets[i],
				size       = field_ti.size,
				elem_count = count,
			},
		)
	}

	return fields, "", true
}

// Write a parsed floating-point number into a f32 or f64 destination pointer.
write_float_value :: proc(dst: rawptr, size: int, val: f64) -> bool {
	if math.is_nan(val) || math.is_inf(val, 0) {
		return false
	}
	switch size {
	case 4:
		(^f32)(dst)^ = f32(val)
		return true
	case 8:
		(^f64)(dst)^ = val
		return true
	}
	return false
}

// Write a parsed signed integer into a 1/2/4/8-byte signed integer destination.
write_int_value :: proc(dst: rawptr, size: int, val: i64) -> bool {
	switch size {
	case 1:
		if val < i64(min(i8)) || val > i64(max(i8)) { return false }
		(^i8)(dst)^ = i8(val)
		return true
	case 2:
		if val < i64(min(i16)) || val > i64(max(i16)) { return false }
		(^i16)(dst)^ = i16(val)
		return true
	case 4:
		if val < i64(min(i32)) || val > i64(max(i32)) { return false }
		(^i32)(dst)^ = i32(val)
		return true
	case 8:
		(^i64)(dst)^ = val
		return true
	}
	return false
}

// Write a parsed unsigned integer into a 1/2/4/8-byte unsigned integer destination.
write_uint_value :: proc(dst: rawptr, size: int, val: u64) -> bool {
	switch size {
	case 1:
		if val > u64(max(u8)) { return false }
		(^u8)(dst)^ = u8(val)
		return true
	case 2:
		if val > u64(max(u16)) { return false }
		(^u16)(dst)^ = u16(val)
		return true
	case 4:
		if val > u64(max(u32)) { return false }
		(^u32)(dst)^ = u32(val)
		return true
	case 8:
		(^u64)(dst)^ = val
		return true
	}
	return false
}

// Unescape a double-quoted config string literal into an interned copy allocated
// from string_pool (so copied string slices survive all subsequent live reloads).
parse_quoted_string :: proc(
	raw: string,
	string_pool: mem.Allocator,
) -> (
	result: string,
	ok: bool,
) {
	if len(raw) < 2 || raw[0] != '"' || raw[len(raw) - 1] != '"' {
		return "", false
	}

	b: strings.Builder
	strings.builder_init(&b, context.temp_allocator)

	inner := raw[1 : len(raw) - 1]
	for i := 0; i < len(inner); i += 1 {
		ch := inner[i]
		if ch == '\\' {
			if i + 1 >= len(inner) {
				return "", false
			}
			i += 1
			switch inner[i] {
			case '"':
				strings.write_byte(&b, '"')
			case '\\':
				strings.write_byte(&b, '\\')
			case 'n':
				strings.write_byte(&b, '\n')
			case 't':
				strings.write_byte(&b, '\t')
			case:
				return "", false
			}
		} else if ch == '"' {
			return "", false
		} else {
			strings.write_byte(&b, ch)
		}
	}

	return strings.clone(strings.to_string(b), string_pool), true
}

// Split a bracketed list "[a, b, c]" into trimmed element tokens.
parse_bracket_list :: proc(raw: string, allocator: mem.Allocator) -> (items: [dynamic]string, ok: bool) {
	if !strings.has_prefix(raw, "[") || !strings.has_suffix(raw, "]") {
		return {}, false
	}

	inner := strings.trim_space(raw[1 : len(raw) - 1])
	if len(inner) == 0 {
		return {}, false
	}

	items.allocator = allocator
	remaining := inner
	for {
		if comma := strings.index_byte(remaining, ','); comma >= 0 {
			part := strings.trim_space(remaining[:comma])
			if len(part) == 0 {
				return {}, false
			}
			append(&items, part)
			remaining = remaining[comma + 1:]
		} else {
			part := strings.trim_space(remaining)
			if len(part) == 0 {
				return {}, false
			}
			append(&items, part)
			break
		}
	}

	return items, true
}

// Read a numeric scalar field's value as f64 for constraint checking.
read_scalar_as_f64 :: proc(ptr: rawptr, meta: Config_Field_Meta) -> (val: f64, is_numeric: bool) {
	switch meta.kind {
	case .Float:
		if meta.size == 4 { return f64((^f32)(ptr)^), true }
		if meta.size == 8 { return (^f64)(ptr)^, true }
	case .Int:
		switch meta.size {
		case 1: return f64((^i8)(ptr)^), true
		case 2: return f64((^i16)(ptr)^), true
		case 4: return f64((^i32)(ptr)^), true
		case 8: return f64((^i64)(ptr)^), true
		}
	case .Uint:
		switch meta.size {
		case 1: return f64((^u8)(ptr)^), true
		case 2: return f64((^u16)(ptr)^), true
		case 4: return f64((^u32)(ptr)^), true
		case 8: return f64((^u64)(ptr)^), true
		}
	case .Bool, .String, .Enum, .Array_Float, .Array_Int, .Array_Uint:
	}
	return 0, false
}

// Apply a Parsed_Config onto a candidate struct buffer (pre-initialized with defaults),
// populate candidate field metadata (hints and source lines), and enforce numeric
// constraints. Interns any string values in string_pool. Returns exact file:line errors.
apply_parsed_config :: proc(
	source_name: string,
	expected_record: string,
	parsed: ^Parsed_Config,
	dst_struct: rawptr,
	fields_meta: []Config_Field_Meta,
	constraints: []Config_Constraint,
	string_pool: mem.Allocator,
	err_allocator: mem.Allocator,
) -> (
	err_msg: string,
	ok: bool,
) {
	if parsed.record_name != expected_record {
		return fmt.aprintf(
			"%s:%d: record header '%s' does not match expected '%s'.",
			source_name,
			parsed.header_line,
			parsed.record_name,
			expected_record,
			allocator = err_allocator,
		), false
	}

	for &m in fields_meta {
		m.hint = {}
		m.source_line = 0
		m.from_file = false
	}

	for pf in parsed.fields {
		meta_idx := -1
		for m, idx in fields_meta {
			if m.name == pf.name {
				meta_idx = idx
				break
			}
		}
		if meta_idx < 0 {
			return fmt.aprintf(
				"%s:%d: unknown field '%s' for record '%s'.",
				source_name,
				pf.line,
				pf.name,
				expected_record,
				allocator = err_allocator,
			), false
		}

		meta := &fields_meta[meta_idx]
		field_ptr := rawptr(uintptr(dst_struct) + meta.offset)

		if pf.hint.kind == .Slider {
			is_numeric :=
				meta.kind == .Float ||
				meta.kind == .Int ||
				meta.kind == .Uint ||
				meta.kind == .Array_Float ||
				meta.kind == .Array_Int ||
				meta.kind == .Array_Uint
			if !is_numeric {
				return fmt.aprintf(
					"%s:%d: Slider hint on field '%s' requires a numeric scalar or numeric array field.",
					source_name,
					pf.line,
					pf.name,
					allocator = err_allocator,
				), false
			}
		}

		switch meta.kind {
		case .Float:
			val, val_ok := strconv.parse_f64(pf.value)
			if !val_ok || !write_float_value(field_ptr, meta.size, val) {
				return fmt.aprintf("%s:%d: invalid float value '%s' for field '%s'.", source_name, pf.line, pf.value, pf.name, allocator = err_allocator), false
			}

		case .Int:
			val, val_ok := strconv.parse_i64(pf.value)
			if !val_ok || !write_int_value(field_ptr, meta.size, val) {
				return fmt.aprintf("%s:%d: invalid integer value '%s' for field '%s'.", source_name, pf.line, pf.value, pf.name, allocator = err_allocator), false
			}

		case .Uint:
			val, val_ok := strconv.parse_u64(pf.value)
			if !val_ok || !write_uint_value(field_ptr, meta.size, val) {
				return fmt.aprintf("%s:%d: invalid unsigned integer '%s' for field '%s'.", source_name, pf.line, pf.value, pf.name, allocator = err_allocator), false
			}

		case .Bool:
			if pf.value == "true" {
				(^bool)(field_ptr)^ = true
			} else if pf.value == "false" {
				(^bool)(field_ptr)^ = false
			} else {
				return fmt.aprintf("%s:%d: invalid boolean '%s' for field '%s' (expected true or false).", source_name, pf.line, pf.value, pf.name, allocator = err_allocator), false
			}

		case .String:
			interned, str_ok := parse_quoted_string(pf.value, string_pool)
			if !str_ok {
				return fmt.aprintf("%s:%d: invalid quoted string '%s' for field '%s'.", source_name, pf.line, pf.value, pf.name, allocator = err_allocator), false
			}
			(^string)(field_ptr)^ = interned

		case .Enum:
			ti := runtime.type_info_base(type_info_of(meta.type_id))
			enum_info := ti.variant.(runtime.Type_Info_Enum)
			found := false
			for enum_name, idx in enum_info.names {
				if enum_name == pf.value {
					enum_val := enum_info.values[idx]
					base_ti := runtime.type_info_base(enum_info.base)
					int_info := base_ti.variant.(runtime.Type_Info_Integer)
					if int_info.signed {
						_ = write_int_value(field_ptr, base_ti.size, i64(enum_val))
					} else {
						_ = write_uint_value(field_ptr, base_ti.size, u64(enum_val))
					}
					found = true
					break
				}
			}
			if !found {
				return fmt.aprintf("%s:%d: unknown enum value '%s' for field '%s'.", source_name, pf.line, pf.value, pf.name, allocator = err_allocator), false
			}

		case .Array_Float, .Array_Int, .Array_Uint:
			items, list_ok := parse_bracket_list(pf.value, context.temp_allocator)
			if !list_ok || len(items) != meta.elem_count {
				return fmt.aprintf(
					"%s:%d: field '%s' expects a bracketed list of %d number(s), got '%s'.",
					source_name,
					pf.line,
					pf.name,
					meta.elem_count,
					pf.value,
					allocator = err_allocator,
				), false
			}

			elem_size := meta.size / meta.elem_count
			for item, i in items {
				elem_ptr := rawptr(uintptr(field_ptr) + uintptr(i * elem_size))
				switch meta.kind {
				case .Array_Float:
					v, ok_v := strconv.parse_f64(item)
					if !ok_v || !write_float_value(elem_ptr, elem_size, v) {
						return fmt.aprintf("%s:%d: invalid float element '%s' in field '%s'.", source_name, pf.line, item, pf.name, allocator = err_allocator), false
					}
				case .Array_Int:
					v, ok_v := strconv.parse_i64(item)
					if !ok_v || !write_int_value(elem_ptr, elem_size, v) {
						return fmt.aprintf("%s:%d: invalid int element '%s' in field '%s'.", source_name, pf.line, item, pf.name, allocator = err_allocator), false
					}
				case .Array_Uint:
					v, ok_v := strconv.parse_u64(item)
					if !ok_v || !write_uint_value(elem_ptr, elem_size, v) {
						return fmt.aprintf("%s:%d: invalid uint element '%s' in field '%s'.", source_name, pf.line, item, pf.name, allocator = err_allocator), false
					}
				case .Float, .Int, .Uint, .Bool, .String, .Enum:
				}
			}
		}

		meta.hint = pf.hint
		meta.source_line = pf.line
		meta.from_file = true
	}

	// Enforce declared per-field numeric constraints on the resolved struct values.
	for c in constraints {
		for m in fields_meta {
			if m.name != c.field {
				continue
			}
			field_ptr := rawptr(uintptr(dst_struct) + m.offset)
			val, is_num := read_scalar_as_f64(field_ptr, m)
			if !is_num {
				continue
			}
			if c.has_min && val < c.min_val {
				return fmt.aprintf(
					"%s: field '%s' value %g is below minimum %g.",
					source_name,
					c.field,
					val,
					c.min_val,
					allocator = err_allocator,
				), false
			}
			if c.has_max && val > c.max_val {
				return fmt.aprintf(
					"%s: field '%s' value %g exceeds maximum %g.",
					source_name,
					c.field,
					val,
					c.max_val,
					allocator = err_allocator,
				), false
			}
		}
	}

	return "", true
}
