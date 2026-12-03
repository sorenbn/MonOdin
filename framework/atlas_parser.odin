package framework

import "core:fmt"
import "core:mem"
import "core:strconv"
import "core:strings"

Parsed_Atlas_Region :: struct {
	name:      string,
	rect:      Rect,
	pivot:     [2]f32,
	has_rect:  bool,
	line:      int,
}

Parsed_Clip_Frame :: struct {
	region_name: string,
	duration:    f32,
	line:        int,
}

Parsed_Atlas_Clip :: struct {
	name:    string,
	looping: bool,
	frames:  [dynamic]Parsed_Clip_Frame,
	line:    int,
}

Parsed_Atlas :: struct {
	allocator:    mem.Allocator,
	texture_path: string,
	filter:       Texture_Filter,
	blend:        Blend_Mode,
	regions:      [dynamic]Parsed_Atlas_Region,
	clips:        [dynamic]Parsed_Atlas_Clip,
}

// Release all strings and arrays owned by parsed.
parsed_atlas_destroy :: proc(parsed: ^Parsed_Atlas) {
	alloc := parsed.allocator
	delete(parsed.texture_path, alloc)
	for r in parsed.regions {
		delete(r.name, alloc)
	}
	delete(parsed.regions)

	for &c in parsed.clips {
		delete(c.name, alloc)
		for f in c.frames {
			delete(f.region_name, alloc)
		}
		delete(c.frames)
	}
	delete(parsed.clips)
	parsed^ = {}
}

// Strip a trailing # comment from one metadata line and trim surrounding whitespace.
strip_atlas_comment :: proc(line: string) -> string {
	trimmed := strings.trim_right(line, "\r")
	if hash := strings.index_byte(trimmed, '#'); hash >= 0 {
		trimmed = trimmed[:hash]
	}
	return strings.trim_space(trimmed)
}

// Parse a comma-separated list of floats into out. Returns false if count or syntax mismatches.
parse_csv_floats :: proc(text: string, out: []f32) -> bool {
	remaining := text
	for i in 0 ..< len(out) {
		part: string
		if comma := strings.index_byte(remaining, ','); comma >= 0 {
			part = strings.trim_space(remaining[:comma])
			remaining = remaining[comma + 1:]
		} else {
			if i != len(out) - 1 {
				return false
			}
			part = strings.trim_space(remaining)
			remaining = ""
		}

		val, ok := strconv.parse_f32(part)
		if !ok {
			return false
		}
		out[i] = val
	}

	return len(strings.trim_space(remaining)) == 0
}

// Parse a MonOdin line-based .atlas metadata document into Parsed_Atlas.
// Validates syntax, unique region/clip names, positive rect/duration values, and
// clip frame references. On failure, returns a diagnostic with path and line number.
parse_atlas_text :: proc(
	source_name: string,
	text: string,
	allocator: mem.Allocator,
) -> (
	parsed: Parsed_Atlas,
	err_msg: string,
	ok: bool,
) {
	Section :: enum {
		Top,
		Region,
		Clip,
	}

	parsed.allocator = allocator
	parsed.filter = .Default
	parsed.blend = .Alpha
	parsed.regions.allocator = allocator
	parsed.clips.allocator = allocator

	section := Section.Top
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

		line := strip_atlas_comment(raw_line)
		if len(line) == 0 {
			continue
		}

		// Block headers: "region <name>:" or "clip <name>:"
		if strings.has_prefix(line, "region ") && strings.has_suffix(line, ":") {
			name := strings.trim_space(line[len("region ") : len(line) - 1])
			if len(name) == 0 {
				parsed_atlas_destroy(&parsed)
				return {}, fmt.aprintf("%s:%d: region header is missing a name.", source_name, line_num, allocator = allocator), false
			}
			for existing in parsed.regions {
				if existing.name == name {
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: duplicate region name '%s'.", source_name, line_num, name, allocator = allocator), false
				}
			}

			append(&parsed.regions, Parsed_Atlas_Region{name = strings.clone(name, allocator), line = line_num})
			section = .Region
			continue
		}

		if strings.has_prefix(line, "clip ") && strings.has_suffix(line, ":") {
			name := strings.trim_space(line[len("clip ") : len(line) - 1])
			if len(name) == 0 {
				parsed_atlas_destroy(&parsed)
				return {}, fmt.aprintf("%s:%d: clip header is missing a name.", source_name, line_num, allocator = allocator), false
			}
			for existing in parsed.clips {
				if existing.name == name {
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: duplicate clip name '%s'.", source_name, line_num, name, allocator = allocator), false
				}
			}

			clip := Parsed_Atlas_Clip {
				name    = strings.clone(name, allocator),
				looping = true,
				line    = line_num,
			}
			clip.frames.allocator = allocator
			append(&parsed.clips, clip)
			section = .Clip
			continue
		}

		colon := strings.index_byte(line, ':')
		if colon <= 0 {
			parsed_atlas_destroy(&parsed)
			return {}, fmt.aprintf("%s:%d: expected 'key: value' or section header, got '%s'.", source_name, line_num, line, allocator = allocator), false
		}

		key := strings.trim_space(line[:colon])
		value := strings.trim_space(line[colon + 1:])

		switch section {
		case .Top:
			switch key {
			case "texture":
				if len(value) == 0 {
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: texture path cannot be empty.", source_name, line_num, allocator = allocator), false
				}
				delete(parsed.texture_path, allocator)
				parsed.texture_path = strings.clone(value, allocator)

			case "filter":
				switch strings.to_lower(value, context.temp_allocator) {
				case "default":
					parsed.filter = .Default
				case "nearest":
					parsed.filter = .Nearest
				case "linear":
					parsed.filter = .Linear
				case:
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: unknown filter '%s' (expected default, nearest, or linear).", source_name, line_num, value, allocator = allocator), false
				}

			case "blend":
				switch strings.to_lower(value, context.temp_allocator) {
				case "alpha":
					parsed.blend = .Alpha
				case "premultiplied":
					parsed.blend = .Premultiplied_Alpha
				case "additive":
					parsed.blend = .Additive
				case "none":
					parsed.blend = .None
				case:
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: unknown blend mode '%s' (expected alpha, premultiplied, additive, or none).", source_name, line_num, value, allocator = allocator), false
				}

			case:
				parsed_atlas_destroy(&parsed)
				return {}, fmt.aprintf("%s:%d: unknown top-level key '%s'.", source_name, line_num, key, allocator = allocator), false
			}

		case .Region:
			region := &parsed.regions[len(parsed.regions) - 1]
			switch key {
			case "rect":
				vals: [4]f32
				if !parse_csv_floats(value, vals[:]) {
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: rect expects 'x, y, w, h' numbers.", source_name, line_num, allocator = allocator), false
				}
				if vals[0] < 0 || vals[1] < 0 || vals[2] <= 0 || vals[3] <= 0 {
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: rect must have non-negative origin and positive width/height.", source_name, line_num, allocator = allocator), false
				}
				region.rect = {vals[0], vals[1], vals[2], vals[3]}
				region.has_rect = true

			case "pivot":
				if strings.equal_fold(value, "center") {
					if !region.has_rect {
						parsed_atlas_destroy(&parsed)
						return {}, fmt.aprintf("%s:%d: 'pivot: center' must appear after 'rect:'.", source_name, line_num, allocator = allocator), false
					}
					region.pivot = {region.rect.w * 0.5, region.rect.h * 0.5}
				} else {
					vals: [2]f32
					if !parse_csv_floats(value, vals[:]) {
						parsed_atlas_destroy(&parsed)
						return {}, fmt.aprintf("%s:%d: pivot expects 'px, py' numbers or 'center'.", source_name, line_num, allocator = allocator), false
					}
					region.pivot = vals
				}

			case:
				parsed_atlas_destroy(&parsed)
				return {}, fmt.aprintf("%s:%d: unknown region key '%s'.", source_name, line_num, key, allocator = allocator), false
			}

		case .Clip:
			clip := &parsed.clips[len(parsed.clips) - 1]
			switch key {
			case "loop":
				switch strings.to_lower(value, context.temp_allocator) {
				case "true":
					clip.looping = true
				case "false":
					clip.looping = false
				case:
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: loop must be 'true' or 'false'.", source_name, line_num, allocator = allocator), false
				}

			case "frame":
				comma := strings.index_byte(value, ',')
				if comma <= 0 {
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: frame expects '<region_name>, <duration_seconds>'.", source_name, line_num, allocator = allocator), false
				}
				reg_name := strings.trim_space(value[:comma])
				dur_str := strings.trim_space(value[comma + 1:])
				dur, dur_ok := strconv.parse_f32(dur_str)
				if len(reg_name) == 0 || !dur_ok || dur <= 0 {
					parsed_atlas_destroy(&parsed)
					return {}, fmt.aprintf("%s:%d: frame requires a region name and positive duration in seconds.", source_name, line_num, allocator = allocator), false
				}
				append(
					&clip.frames,
					Parsed_Clip_Frame{
						region_name = strings.clone(reg_name, allocator),
						duration    = dur,
						line        = line_num,
					},
				)

			case:
				parsed_atlas_destroy(&parsed)
				return {}, fmt.aprintf("%s:%d: unknown clip key '%s'.", source_name, line_num, key, allocator = allocator), false
			}
		}
	}

	if len(parsed.texture_path) == 0 {
		parsed_atlas_destroy(&parsed)
		return {}, fmt.aprintf("%s: missing required 'texture: <path>' declaration.", source_name, allocator = allocator), false
	}

	if len(parsed.regions) == 0 {
		parsed_atlas_destroy(&parsed)
		return {}, fmt.aprintf("%s: atlas must define at least one region.", source_name, allocator = allocator), false
	}

	for r in parsed.regions {
		if !r.has_rect {
			err := fmt.aprintf("%s:%d: region '%s' is missing required 'rect:'.", source_name, r.line, r.name, allocator = allocator)
			parsed_atlas_destroy(&parsed)
			return {}, err, false
		}
	}

	for c in parsed.clips {
		if len(c.frames) == 0 {
			err := fmt.aprintf("%s:%d: clip '%s' must define at least one frame.", source_name, c.line, c.name, allocator = allocator)
			parsed_atlas_destroy(&parsed)
			return {}, err, false
		}
		for f in c.frames {
			found := false
			for r in parsed.regions {
				if r.name == f.region_name {
					found = true
					break
				}
			}
			if !found {
				err := fmt.aprintf(
					"%s:%d: clip '%s' references unknown region '%s'.",
					source_name,
					f.line,
					c.name,
					f.region_name,
					allocator = allocator,
				)
				parsed_atlas_destroy(&parsed)
				return {}, err, false
			}
		}
	}

	return parsed, "", true
}

// Validate that every parsed region rectangle lies within [0, tex_w] x [0, tex_h].
validate_atlas_bounds :: proc(
	source_name: string,
	parsed: ^Parsed_Atlas,
	tex_w, tex_h: i32,
	allocator: mem.Allocator,
) -> (
	err_msg: string,
	ok: bool,
) {
	for r in parsed.regions {
		if r.rect.x + r.rect.w > f32(tex_w) || r.rect.y + r.rect.h > f32(tex_h) {
			return fmt.aprintf(
				"%s:%d: region '%s' rect (%.0f, %.0f, %.0f, %.0f) exceeds %dx%d texture dimensions.",
				source_name,
				r.line,
				r.name,
				r.rect.x,
				r.rect.y,
				r.rect.w,
				r.rect.h,
				tex_w,
				tex_h,
				allocator = allocator,
			), false
		}
	}

	return "", true
}
