package framework

import "base:runtime"
import "core:fmt"
import "core:mem"
import "core:strconv"
import "core:strings"

MAX_UNIFORM_BYTES :: 1024
MAX_MATERIAL_EXTRA_TEXTURES :: 4

Uniform_Scalar_Kind :: enum {
	Float,
	Int,
	Uint,
}

Uniform_Field :: struct {
	name:        string,
	scalar:      Uniform_Scalar_Kind,
	rows:        int,
	cols:        int,
	odin_offset: int,
	hlsl_offset: int,
	size:        int,
}

Uniform_Layout :: struct {
	type_id:     typeid,
	struct_size: int,
	padded_size: int,
	fields:      [dynamic]Uniform_Field,
}

Binding_Kind :: enum {
	CBuffer,
	Texture,
	Sampler,
	Other,
}

Reflected_Binding :: struct {
	name:  string,
	kind:  Binding_Kind,
	slot:  int,
	space: int,
	count: int,
}

Reflected_CBuffer_Field :: struct {
	name:      string,
	hlsl_type: string,
	scalar:    Uniform_Scalar_Kind,
	rows:      int,
	cols:      int,
	offset:    int,
}

Shader_Reflection :: struct {
	allocator:           mem.Allocator,
	has_color_input:     bool,
	has_uv_input:        bool,
	invalid_input:       string,
	has_sv_target0:      bool,
	has_cbuffer:         bool,
	cbuffer_size:        int,
	cbuffer_fields:      [dynamic]Reflected_CBuffer_Field,
	bindings:            [dynamic]Reflected_Binding,
	max_texture_slot:    int,
	max_sampler_slot:    int,
	num_samplers:        u32,
	num_uniform_buffers: u32,
}

// Release all memory owned by layout.
uniform_layout_destroy :: proc(layout: ^Uniform_Layout) {
	delete(layout.fields)
	layout^ = {}
}

// Release all memory owned by refl.
shader_reflection_destroy :: proc(refl: ^Shader_Reflection) {
	if len(refl.invalid_input) > 0 {
		delete(refl.invalid_input, refl.allocator)
	}
	delete(refl.cbuffer_fields)
	delete(refl.bindings)
	refl^ = {}
}

// Classify an Odin scalar or fixed vector/matrix type into its HLSL cbuffer element
// description. Returns false for types unsupported in HLSL constant buffers.
classify_odin_uniform_type :: proc(
	ti: ^runtime.Type_Info,
) -> (
	scalar: Uniform_Scalar_Kind,
	rows: int,
	cols: int,
	elem_size: int,
	ok: bool,
) {
	base := runtime.type_info_base(ti)

	#partial switch v in base.variant {
	case runtime.Type_Info_Float:
		if base.size == 4 {
			return .Float, 1, 1, 4, true
		}
	case runtime.Type_Info_Integer:
		if base.size == 4 {
			return (.Int if v.signed else .Uint), 1, 1, 4, true
		}
	case runtime.Type_Info_Array:
		if v.count >= 1 && v.count <= 4 {
			elem_scalar, elem_rows, elem_cols, _, elem_ok := classify_odin_uniform_type(v.elem)
			if elem_ok && elem_rows == 1 && elem_cols == 1 {
				return elem_scalar, 1, v.count, v.count * 4, true
			}
		}
	case runtime.Type_Info_Matrix:
		if v.row_count >= 1 && v.row_count <= 4 && v.column_count >= 1 && v.column_count <= 4 {
			elem_scalar, elem_rows, elem_cols, _, elem_ok := classify_odin_uniform_type(v.elem)
			if elem_ok && elem_rows == 1 && elem_cols == 1 {
				return elem_scalar, v.row_count, v.column_count, base.size, true
			}
		}
	}

	return {}, 0, 0, 0, false
}

// Advance offset past a 16-byte HLSL cbuffer register boundary whenever placing
// a vector of size elem_size would straddle a 16-byte register.
hlsl_cbuffer_align :: proc(offset: int, elem_size: int, force_register: bool) -> int {
	if force_register || (offset % 16 != 0 && (offset % 16) + elem_size > 16) {
		return ((offset + 15) / 16) * 16
	}

	return offset
}

// Validate that Odin struct type T matches HLSL cbuffer 16-byte register-packing
// rules at every field offset (catching straddling mismatches such as f32 followed
// directly by [4]f32). Passing T == nil produces an empty layout for shaders without
// uniforms. Returns the computed layout, an error string allocated with allocator on
// failure, and success.
validate_uniform_struct :: proc(
	T: typeid,
	allocator: mem.Allocator,
) -> (
	layout: Uniform_Layout,
	err_msg: string,
	ok: bool,
) {
	if T == nil {
		return {}, "", true
	}

	ti := runtime.type_info_base(type_info_of(T))
	struct_info, is_struct := ti.variant.(runtime.Type_Info_Struct)
	if !is_struct {
		return {}, fmt.aprintf("Uniform parameter type %v must be a struct.", T, allocator = allocator), false
	}

	if ti.size <= 0 || ti.size > MAX_UNIFORM_BYTES {
		return {}, fmt.aprintf(
			"Uniform struct %v size %d must be between 1 and %d bytes.",
			T,
			ti.size,
			MAX_UNIFORM_BYTES,
			allocator = allocator,
		), false
	}

	layout.type_id = T
	layout.struct_size = ti.size
	layout.padded_size = ((ti.size + 15) / 16) * 16
	layout.fields.allocator = allocator

	hlsl_cursor := 0
	for i in 0 ..< struct_info.field_count {
		field_name := struct_info.names[i]
		field_ti := struct_info.types[i]
		odin_offset := int(struct_info.offsets[i])

		scalar, rows, cols, elem_size, supported := classify_odin_uniform_type(field_ti)
		if !supported {
			uniform_layout_destroy(&layout)
			return {}, fmt.aprintf(
				"Uniform struct %v field '%s' has unsupported HLSL cbuffer type %v (use f32/i32/u32, [2..4] vectors, or matrices).",
				T,
				field_name,
				field_ti.id,
				allocator = allocator,
			), false
		}

		// Matrices always start on a 16-byte register boundary in HLSL cbuffers.
		force_reg := rows > 1
		hlsl_offset := hlsl_cbuffer_align(hlsl_cursor, elem_size, force_reg)

		if odin_offset != hlsl_offset {
			uniform_layout_destroy(&layout)
			return {}, fmt.aprintf(
				"Uniform struct %v field '%s' sits at byte offset %d in Odin, but HLSL cbuffer packing places it at byte offset %d (16-byte register boundary). Insert explicit padding or reorder fields.",
				T,
				field_name,
				odin_offset,
				hlsl_offset,
				allocator = allocator,
			), false
		}

		append(
			&layout.fields,
			Uniform_Field{
				name        = field_name,
				scalar      = scalar,
				rows        = rows,
				cols        = cols,
				odin_offset = odin_offset,
				hlsl_offset = hlsl_offset,
				size        = elem_size,
			},
		)

		if rows > 1 {
			hlsl_cursor = hlsl_offset + ((elem_size + 15) / 16) * 16
		} else {
			hlsl_cursor = hlsl_offset + elem_size
		}
	}

	return layout, "", true
}

// Parse an HLSL scalar/vector/matrix type token from DXC disassembly (e.g. "float4",
// "int2", "uint", "float4x4"). Returns false if the type token is unrecognized.
parse_hlsl_type_token :: proc(
	token: string,
) -> (
	scalar: Uniform_Scalar_Kind,
	rows: int,
	cols: int,
	ok: bool,
) {
	rest: string
	if strings.has_prefix(token, "float") {
		scalar = .Float
		rest = token[5:]
	} else if strings.has_prefix(token, "int") {
		scalar = .Int
		rest = token[3:]
	} else if strings.has_prefix(token, "uint") {
		scalar = .Uint
		rest = token[4:]
	} else {
		return {}, 0, 0, false
	}

	if len(rest) == 0 {
		return scalar, 1, 1, true
	}

	if len(rest) == 1 && rest[0] >= '1' && rest[0] <= '4' {
		return scalar, 1, int(rest[0] - '0'), true
	}

	if len(rest) == 3 &&
	   rest[0] >= '1' &&
	   rest[0] <= '4' &&
	   rest[1] == 'x' &&
	   rest[2] >= '1' &&
	   rest[2] <= '4' {
		return scalar, int(rest[0] - '0'), int(rest[2] - '0'), true
	}

	return {}, 0, 0, false
}

// Parse an HLSL bind token such as "cb0,space3", "t1,space2", or "s0,space2".
parse_hlsl_bind :: proc(token: string) -> (prefix: string, slot: int, space: int, ok: bool) {
	comma := strings.index_byte(token, ',')
	if comma < 0 {
		return "", 0, 0, false
	}

	reg_part := token[:comma]
	space_part := token[comma + 1:]
	if !strings.has_prefix(space_part, "space") {
		return "", 0, 0, false
	}

	space_val, space_ok := strconv.parse_int(space_part[5:])
	if !space_ok {
		return "", 0, 0, false
	}

	digit_start := 0
	for digit_start < len(reg_part) && (reg_part[digit_start] < '0' || reg_part[digit_start] > '9') {
		digit_start += 1
	}
	if digit_start == 0 || digit_start >= len(reg_part) {
		return "", 0, 0, false
	}

	slot_val, slot_ok := strconv.parse_int(reg_part[digit_start:])
	if !slot_ok {
		return "", 0, 0, false
	}

	return reg_part[:digit_start], slot_val, space_val, true
}

// Parse DXC disassembly header comments (-Fc output) into a Shader_Reflection
// describing input/output signatures, cbuffer fields and offsets, and resource bindings.
parse_dxil_disassembly :: proc(
	asm_text: string,
	allocator: mem.Allocator,
) -> (
	refl: Shader_Reflection,
	err_msg: string,
	ok: bool,
) {
	Section :: enum {
		None,
		Input_Sig,
		Output_Sig,
		Buffer_Defs,
		Resource_Bindings,
	}

	refl.allocator = allocator
	refl.cbuffer_fields.allocator = allocator
	refl.bindings.allocator = allocator
	refl.max_texture_slot = -1
	refl.max_sampler_slot = -1

	section := Section.None
	in_cbuffer_struct := false
	seen_first_input_sig := false
	seen_first_output_sig := false

	remaining := asm_text
	for len(remaining) > 0 {
		line: string
		if nl := strings.index_byte(remaining, '\n'); nl >= 0 {
			line = remaining[:nl]
			remaining = remaining[nl + 1:]
		} else {
			line = remaining
			remaining = ""
		}

		line = strings.trim_right(line, "\r")
		// Stop scanning once LLVM IR begins; all reflection metadata precedes target datalayout.
		if strings.has_prefix(line, "target datalayout") || strings.has_prefix(line, "define ") {
			break
		}

		if !strings.has_prefix(line, ";") {
			continue
		}

		body := strings.trim_space(line[1:])
		if len(body) == 0 {
			continue
		}

		if body == "Input signature:" {
			section = .None if seen_first_input_sig else .Input_Sig
			seen_first_input_sig = true
			continue
		}
		if body == "Output signature:" {
			section = .None if seen_first_output_sig else .Output_Sig
			seen_first_output_sig = true
			continue
		}
		if body == "Buffer Definitions:" {
			section = .Buffer_Defs
			in_cbuffer_struct = false
			continue
		}
		if body == "Resource Bindings:" {
			section = .Resource_Bindings
			continue
		}
		if strings.has_prefix(body, "ViewId state:") ||
		   strings.has_prefix(body, "Pipeline Runtime Information:") ||
		   strings.has_prefix(body, "shader hash:") {
			section = .None
			continue
		}

		if strings.has_prefix(body, "Name ") || strings.has_prefix(body, "---") {
			continue
		}

		switch section {
		case .None:
		case .Input_Sig:
			fields := strings.fields(body, context.temp_allocator)
			if len(fields) >= 2 {
				sem_name := fields[0]
				sem_idx, idx_ok := strconv.parse_int(fields[1])
				if idx_ok {
					if sem_name == "TEXCOORD" && sem_idx == 0 {
						refl.has_color_input = true
					} else if sem_name == "TEXCOORD" && sem_idx == 1 {
						refl.has_uv_input = true
					} else if sem_name == "SV_Position" && sem_idx == 0 {
						// Optional screen-space position semantic supported by D3D12.
					} else if refl.invalid_input == "" {
						refl.invalid_input = fmt.aprintf(
							"%s%d",
							sem_name,
							sem_idx,
							allocator = allocator,
						)
					}
				}
			}

		case .Output_Sig:
			fields := strings.fields(body, context.temp_allocator)
			if len(fields) >= 2 && fields[0] == "SV_Target" && fields[1] == "0" {
				refl.has_sv_target0 = true
			}

		case .Buffer_Defs:
			if strings.has_prefix(body, "struct ") {
				in_cbuffer_struct = true
				continue
			}
			if strings.has_prefix(body, "}") {
				if in_cbuffer_struct {
					if size_idx := strings.index(body, "Size:"); size_idx >= 0 {
						size_str := strings.trim_space(body[size_idx + 5:])
						if sz, sz_ok := strconv.parse_int(size_str); sz_ok {
							refl.cbuffer_size = sz
						}
					}
					in_cbuffer_struct = false
				}
				continue
			}
			if in_cbuffer_struct {
				// Example line: "float4 tint;  ; Offset:    0"
				if off_idx := strings.index(body, "; Offset:"); off_idx >= 0 {
					decl := strings.trim_space(body[:off_idx])
					off_str := strings.trim_space(body[off_idx + 9:])
					offset_val, off_ok := strconv.parse_int(off_str)
					if !off_ok {
						continue
					}

					// Strip trailing semicolon from declaration.
					decl = strings.trim_right(decl, "; ")
					parts := strings.fields(decl, context.temp_allocator)
					if len(parts) < 2 {
						continue
					}

					// Handle optional row_major / column_major qualifiers.
					type_tok := parts[0]
					name_tok := parts[1]
					if (type_tok == "row_major" || type_tok == "column_major") && len(parts) >= 3 {
						type_tok = parts[1]
						name_tok = parts[2]
					}

					scalar, rows, cols, type_ok := parse_hlsl_type_token(type_tok)
					if !type_ok {
						shader_reflection_destroy(&refl)
						return {}, fmt.aprintf(
							"Unsupported HLSL cbuffer field type '%s' for '%s'.",
							type_tok,
							name_tok,
							allocator = allocator,
						), false
					}

					append(
						&refl.cbuffer_fields,
						Reflected_CBuffer_Field{
							name      = name_tok,
							hlsl_type = type_tok,
							scalar    = scalar,
							rows      = rows,
							cols      = cols,
							offset    = offset_val,
						},
					)
				}
			}

		case .Resource_Bindings:
			// Columns: Name Type Format Dim ID HLSL_Bind Count
			cols := strings.fields(body, context.temp_allocator)
			if len(cols) < 7 {
				continue
			}

			name := cols[0]
			type_str := cols[1]
			bind_str := cols[5]
			count_val, count_ok := strconv.parse_int(cols[6])
			if !count_ok {
				continue
			}

			_, slot, space, bind_ok := parse_hlsl_bind(bind_str)
			if !bind_ok {
				continue
			}

			kind := Binding_Kind.Other
			switch type_str {
			case "cbuffer":
				kind = .CBuffer
				refl.has_cbuffer = true
			case "texture":
				kind = .Texture
				if slot > refl.max_texture_slot {
					refl.max_texture_slot = slot
				}
			case "sampler":
				kind = .Sampler
				if slot > refl.max_sampler_slot {
					refl.max_sampler_slot = slot
				}
			}

			append(
				&refl.bindings,
				Reflected_Binding{
					name  = name,
					kind  = kind,
					slot  = slot,
					space = space,
					count = count_val,
				},
			)
		}
	}

	// SDL's 2D GPU renderer always supplies primary texture t0/s0 plus any extra textures t1..tN.
	max_slot := max(refl.max_texture_slot, refl.max_sampler_slot)
	refl.num_samplers = u32(max(max_slot + 1, 1))
	refl.num_uniform_buffers = 1 if refl.has_cbuffer else 0
	return refl, "", true
}

// Validate a shader's parsed reflection against SDL's 2D renderer binding contract,
// expected extra texture count, and the registered Odin Uniform_Layout.
// Tolerates DXC -O3 shrinking or omitting unused trailing uniform fields as long as
// every active reflected field matches an Odin field at the exact same offset and type.
validate_shader_reflection :: proc(
	refl: ^Shader_Reflection,
	layout: ^Uniform_Layout,
	max_extra_textures: int,
	allocator: mem.Allocator,
) -> (
	err_msg: string,
	ok: bool,
) {
	if refl.invalid_input != "" {
		return fmt.aprintf(
			"Shader uses unsupported vertex input semantic '%s'. SDL's 2D renderer provides TEXCOORD0 (color) and TEXCOORD1 (uv).",
			refl.invalid_input,
			allocator = allocator,
		), false
	}

	if !refl.has_sv_target0 {
		return fmt.aprintf(
			"Fragment shader must output SV_Target0.",
			allocator = allocator,
		), false
	}

	cbuffer_count := 0
	for binding in refl.bindings {
		switch binding.kind {
		case .Texture:
			if binding.space != 2 || binding.count != 1 {
				return fmt.aprintf(
					"Texture '%s' must bind to register(tN, space2) with count 1 (found t%d,space%d count %d).",
					binding.name,
					binding.slot,
					binding.space,
					binding.count,
					allocator = allocator,
				), false
			}
			if binding.slot < 0 || binding.slot > max_extra_textures {
				return fmt.aprintf(
					"Texture '%s' binds slot t%d,space2, but shader contract allows t0..t%d (%d extra texture(s)).",
					binding.name,
					binding.slot,
					max_extra_textures,
					max_extra_textures,
					allocator = allocator,
				), false
			}

		case .Sampler:
			if binding.space != 2 || binding.count != 1 {
				return fmt.aprintf(
					"Sampler '%s' must bind to register(sN, space2) with count 1 (found s%d,space%d count %d).",
					binding.name,
					binding.slot,
					binding.space,
					binding.count,
					allocator = allocator,
				), false
			}
			if binding.slot < 0 || binding.slot > max_extra_textures {
				return fmt.aprintf(
					"Sampler '%s' binds slot s%d,space2, but shader contract allows s0..s%d (%d extra texture(s)).",
					binding.name,
					binding.slot,
					max_extra_textures,
					max_extra_textures,
					allocator = allocator,
				), false
			}

		case .CBuffer:
			if binding.space != 3 || binding.slot != 0 || binding.count != 1 {
				return fmt.aprintf(
					"Uniform buffer '%s' must bind to register(b0, space3) (found cb%d,space%d count %d).",
					binding.name,
					binding.slot,
					binding.space,
					binding.count,
					allocator = allocator,
				), false
			}
			cbuffer_count += 1

		case .Other:
			return fmt.aprintf(
				"Unsupported shader resource binding '%s' (slot %d, space %d).",
				binding.name,
				binding.slot,
				binding.space,
				allocator = allocator,
			), false
		}
	}

	if cbuffer_count > 1 {
		return fmt.aprintf(
			"Shader declares %d constant buffers; only register(b0, space3) is supported.",
			cbuffer_count,
			allocator = allocator,
		), false
	}

	if refl.has_cbuffer {
		if layout.type_id == nil {
			return fmt.aprintf(
				"Shader declares cbuffer b0,space3 (%d bytes), but no Odin uniform_type was registered.",
				refl.cbuffer_size,
				allocator = allocator,
			), false
		}

		if refl.cbuffer_size > layout.padded_size {
			return fmt.aprintf(
				"Shader cbuffer size (%d bytes) exceeds Odin struct %v padded size (%d bytes).",
				refl.cbuffer_size,
				layout.type_id,
				layout.padded_size,
				allocator = allocator,
			), false
		}

		for hlsl_field in refl.cbuffer_fields {
			matched := false
			for odin_field in layout.fields {
				if odin_field.odin_offset == hlsl_field.offset {
					if odin_field.scalar != hlsl_field.scalar ||
					   odin_field.rows != hlsl_field.rows ||
					   odin_field.cols != hlsl_field.cols {
						return fmt.aprintf(
							"Shader uniform '%s' (%s at offset %d) does not match Odin field '%s' (%v %dx%d at offset %d).",
							hlsl_field.name,
							hlsl_field.hlsl_type,
							hlsl_field.offset,
							odin_field.name,
							odin_field.scalar,
							odin_field.rows,
							odin_field.cols,
							odin_field.odin_offset,
							allocator = allocator,
						), false
					}
					matched = true
					break
				}
			}

			if !matched {
				return fmt.aprintf(
					"Shader uniform '%s' (%s at byte offset %d) has no matching field at offset %d in Odin struct %v.",
					hlsl_field.name,
					hlsl_field.hlsl_type,
					hlsl_field.offset,
					hlsl_field.offset,
					layout.type_id,
					allocator = allocator,
				), false
			}
		}
	}

	return "", true
}
