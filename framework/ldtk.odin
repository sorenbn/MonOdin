package framework

import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"

// Kind of LDtk layer imported from a .ldtk project or external .ldtkl level.
Ldtk_Layer_Kind :: enum {
	Int_Grid,
	Tiles,
	Auto_Layer,
	Entities,
}

// Runtime value kind carried by one LDtk entity field instance.
Ldtk_Field_Kind :: enum {
	Null,
	Int,
	Float,
	Bool,
	String,
	Color,
	Point,
}

// One typed custom field attached to an imported LDtk entity instance.
Ldtk_Field :: struct {
	name:       string,
	type_name:  string,
	kind:       Ldtk_Field_Kind,
	int_val:    i64,
	float_val:  f64,
	bool_val:   bool,
	string_val: string,
	color_val:  Color,
	point_val:  [2]i32, // Grid coordinates {cx, cy} for LDtk Point fields.
}

// One entity spawn marker imported from an LDtk Entities layer.
Ldtk_Entity :: struct {
	identifier: string,
	iid:        string,
	position:   [2]f32, // Bottom-left world position in Y-up level space (adjusted by pivot and flipped from LDtk Y-down).
	raw_px:     [2]f32, // Raw LDtk pivot pixel position inside the level (original LDtk Y-down).
	pivot:      [2]f32, // Normalized pivot in [0..1].
	size:       [2]f32,
	fields:     []Ldtk_Field,
}

// One renderable tile imported from an LDtk Tiles, AutoLayer, or auto-tiled IntGrid layer.
Ldtk_Tile :: struct {
	pos:     [2]f32, // Bottom-left position in Y-up level space.
	src:     Rect,   // Source rectangle in tileset texture pixels.
	flip:    Flip,   // Horizontal and/or vertical UV flip decoded from LDtk's bitmask `f`.
	alpha:   f32,    // Per-tile opacity in [0..1].
	tile_id: int,
}

// One imported LDtk layer instance. Layers in Ldtk_Level.layers are stored bottom-to-top
// so iterating forward draws in the exact visual order shown in LDtk.
Ldtk_Layer :: struct {
	identifier:      string,
	kind:            Ldtk_Layer_Kind,
	grid_size:       int,
	cols:            int,
	rows:            int,
	level_height:    f32,    // Parent level height in pixels used to convert LDtk Y-down rows into Y-up world coordinates.
	offset:          [2]f32, // World-space layer offset (Y-up).
	opacity:         f32,
	visible:         bool,
	tileset_uid:     int,
	tileset_texture: Texture_Handle,
	int_grid:        []i32,
	tiles:           []Ldtk_Tile,
	entities:        []Ldtk_Entity,
}

// One imported LDtk level (either embedded inside .ldtk or loaded from an external .ldtkl file).
Ldtk_Level :: struct {
	uid:        int,
	identifier: string,
	iid:        string,
	world_pos:  [2]f32,
	size:       [2]f32,
	bg_color:   Color,
	layers:     []Ldtk_Layer, // Ordered bottom-to-top for natural back-to-front drawing.
}

// One tileset definition from an LDtk project and its deduplicated GPU texture handle.
Ldtk_Tileset :: struct {
	uid:            int,
	identifier:     string,
	rel_path:       string,
	resolved_path:  string,
	tile_grid_size: int,
	pixel_size:     [2]i32,
	texture:        Texture_Handle,
}

// Loaded LDtk project containing deduplicated tileset textures and imported levels.
// Release CPU memory and owned GPU textures with destroy_ldtk_map.
Ldtk_Map :: struct {
	allocator:  mem.Allocator,
	path:       string,
	bg_color:   Color,
	tilesets:   []Ldtk_Tileset,
	levels:     []Ldtk_Level,
	scope:      Asset_Scope,
	file_stamp: File_Stamp,
}

// Options passed to load_ldtk_map.
Ldtk_Load_Desc :: struct {
	scope:         Asset_Scope,    // Lifetime scope for loaded tileset textures (defaults to .World).
	filter:        Texture_Filter, // Sampling filter for tileset textures (.Default uses .Nearest for crisp tiles).
	skip_textures: bool,           // Set true to parse map data without loading GPU textures (e.g., headless data checks).
	level_filter:  string,         // Optional level identifier; empty loads all levels in the project.
}

// Parse a "#RRGGBB" or "#RRGGBBAA" hex color string into a framework Color.
ldtk_parse_hex_color :: proc(hex: string, fallback: Color = {20, 24, 34, 255}) -> Color {
	s := strings.trim_space(hex)
	if len(s) > 0 && s[0] == '#' {
		s = s[1:]
	}
	if len(s) != 6 && len(s) != 8 {
		return fallback
	}

	r, ok_r := strconv.parse_u64_of_base(s[0:2], 16)
	g, ok_g := strconv.parse_u64_of_base(s[2:4], 16)
	b, ok_b := strconv.parse_u64_of_base(s[4:6], 16)
	if !ok_r || !ok_g || !ok_b {
		return fallback
	}

	a: u64 = 255
	if len(s) == 8 {
		parsed_a, ok_a := strconv.parse_u64_of_base(s[6:8], 16)
		if ok_a {
			a = parsed_a
		}
	}
	return {u8(r), u8(g), u8(b), u8(a)}
}

// Internal JSON helper: read an integer field from a JSON object with fallback.
ldtk_json_int :: proc(obj: json.Object, key: string, fallback: int = 0) -> int {
	val, exists := obj[key]
	if !exists {
		return fallback
	}
	#partial switch v in val {
	case json.Integer:
		return int(v)
	case json.Float:
		return int(math.round(v))
	}
	return fallback
}

// Internal JSON helper: read a float field from a JSON object with fallback.
ldtk_json_f32 :: proc(obj: json.Object, key: string, fallback: f32 = 0) -> f32 {
	val, exists := obj[key]
	if !exists {
		return fallback
	}
	#partial switch v in val {
	case json.Float:
		return f32(v)
	case json.Integer:
		return f32(v)
	}
	return fallback
}

// Internal JSON helper: read a bool field from a JSON object with fallback.
ldtk_json_bool :: proc(obj: json.Object, key: string, fallback: bool = false) -> bool {
	val, exists := obj[key]
	if !exists {
		return fallback
	}
	if b, ok := val.(json.Boolean); ok {
		return bool(b)
	}
	return fallback
}

// Internal JSON helper: read a string field from a JSON object (returns "" if missing or null).
ldtk_json_string :: proc(obj: json.Object, key: string) -> string {
	val, exists := obj[key]
	if !exists {
		return ""
	}
	if s, ok := val.(json.String); ok {
		return string(s)
	}
	return ""
}

// Internal JSON helper: read a 2-element numeric array as [2]f32.
ldtk_json_vec2 :: proc(obj: json.Object, key: string, fallback: [2]f32 = {}) -> [2]f32 {
	val, exists := obj[key]
	if !exists {
		return fallback
	}
	arr, ok := val.(json.Array)
	if !ok || len(arr) < 2 {
		return fallback
	}
	res := fallback
	for i in 0 ..< 2 {
		#partial switch v in arr[i] {
		case json.Float:
			res[i] = f32(v)
		case json.Integer:
			res[i] = f32(v)
		}
	}
	return res
}

// Internal helper: find a loaded tileset's texture handle and tile grid size by UID.
ldtk_lookup_tileset :: proc(tilesets: []Ldtk_Tileset, uid: int) -> (Texture_Handle, int, bool) {
	for ts in tilesets {
		if ts.uid == uid {
			return ts.texture, ts.tile_grid_size, true
		}
	}
	return {}, 0, false
}

// Internal helper: parse one LDtk tile array (gridTiles or autoLayerTiles) into dst.
ldtk_parse_tiles :: proc(
	arr: json.Array,
	grid_size: int,
	level_h: f32,
	allocator: mem.Allocator,
) -> []Ldtk_Tile {
	if len(arr) == 0 {
		return nil
	}

	tiles := make([]Ldtk_Tile, len(arr), allocator)
	out_idx := 0
	gs := f32(max(grid_size, 1))

	for entry in arr {
		t_obj, ok := entry.(json.Object)
		if !ok {
			continue
		}
		px := ldtk_json_vec2(t_obj, "px")
		src := ldtk_json_vec2(t_obj, "src")
		f_bits := ldtk_json_int(t_obj, "f", 0)
		flip: Flip
		if (f_bits & 1) != 0 {
			flip += {.Horizontal}
		}
		if (f_bits & 2) != 0 {
			flip += {.Vertical}
		}
		alpha := ldtk_json_f32(t_obj, "a", 1.0)
		if alpha < 0 {
			alpha = 0
		} else if alpha > 1 {
			alpha = 1
		}

		tiles[out_idx] = {
			pos     = {px[0], level_h - px[1] - gs},
			src     = {src[0], src[1], gs, gs},
			flip    = flip,
			alpha   = alpha,
			tile_id = ldtk_json_int(t_obj, "t", 0),
		}
		out_idx += 1
	}

	return tiles[:out_idx]
}

// Internal helper: parse one LDtk entity fieldInstances array.
ldtk_parse_fields :: proc(arr: json.Array, allocator: mem.Allocator) -> []Ldtk_Field {
	if len(arr) == 0 {
		return nil
	}

	fields := make([]Ldtk_Field, len(arr), allocator)
	out_idx := 0
	for entry in arr {
		f_obj, ok := entry.(json.Object)
		if !ok {
			continue
		}

		name := ldtk_json_string(f_obj, "__identifier")
		type_name := ldtk_json_string(f_obj, "__type")
		fld := Ldtk_Field{
			name      = strings.clone(name, allocator),
			type_name = strings.clone(type_name, allocator),
			kind      = .Null,
		}

		raw_val, has_val := f_obj["__value"]
		if has_val && raw_val != nil {
			switch v in raw_val {
			case json.Null:
				fld.kind = .Null
			case json.Integer:
				if type_name == "Float" {
					fld.kind = .Float
					fld.float_val = f64(v)
				} else {
					fld.kind = .Int
					fld.int_val = i64(v)
				}
			case json.Float:
				if type_name == "Int" {
					fld.kind = .Int
					fld.int_val = i64(math.round(v))
				} else {
					fld.kind = .Float
					fld.float_val = f64(v)
				}
			case json.Boolean:
				fld.kind = .Bool
				fld.bool_val = bool(v)
			case json.String:
				s := string(v)
				if type_name == "Color" {
					fld.kind = .Color
					fld.color_val = ldtk_parse_hex_color(s, WHITE)
					fld.string_val = strings.clone(s, allocator)
				} else {
					fld.kind = .String
					fld.string_val = strings.clone(s, allocator)
				}
			case json.Object:
				if type_name == "Point" {
					fld.kind = .Point
					fld.point_val = {i32(ldtk_json_int(v, "cx", 0)), i32(ldtk_json_int(v, "cy", 0))}
				}
			case json.Array:
				// Nested array fields are left as .Null in v1.
			}
		}

		fields[out_idx] = fld
		out_idx += 1
	}

	return fields[:out_idx]
}

// Internal helper: parse one LDtk layerInstances array into bottom-to-top Ldtk_Layer slices.
ldtk_parse_layers :: proc(
	arr: json.Array,
	tilesets: []Ldtk_Tileset,
	level_h: f32,
	allocator: mem.Allocator,
) -> []Ldtk_Layer {
	if len(arr) == 0 {
		return nil
	}

	// LDtk stores layerInstances top-to-bottom (0 = foreground); reverse to bottom-to-top.
	layers := make([]Ldtk_Layer, len(arr), allocator)
	out_idx := 0

	for i := len(arr) - 1; i >= 0; i -= 1 {
		l_obj, ok := arr[i].(json.Object)
		if !ok {
			continue
		}

		type_str := ldtk_json_string(l_obj, "__type")
		kind := Ldtk_Layer_Kind.Tiles
		switch type_str {
		case "IntGrid":
			kind = .Int_Grid
		case "Tiles":
			kind = .Tiles
		case "AutoLayer":
			kind = .Auto_Layer
		case "Entities":
			kind = .Entities
		}

		grid_size := max(ldtk_json_int(l_obj, "__gridSize", 16), 1)
		cols := max(ldtk_json_int(l_obj, "__cWid", 0), 0)
		rows := max(ldtk_json_int(l_obj, "__cHei", 0), 0)
		ts_uid := ldtk_json_int(l_obj, "__tilesetDefUid", -1)
		ts_tex, ts_grid, has_ts := ldtk_lookup_tileset(tilesets, ts_uid)
		tile_px := ts_grid if (has_ts && ts_grid > 0) else grid_size

		layer := Ldtk_Layer{
			identifier      = strings.clone(ldtk_json_string(l_obj, "__identifier"), allocator),
			kind            = kind,
			grid_size       = grid_size,
			cols            = cols,
			rows            = rows,
			level_height    = level_h,
			offset          = {f32(ldtk_json_int(l_obj, "__pxTotalOffsetX", 0)), -f32(ldtk_json_int(l_obj, "__pxTotalOffsetY", 0))},
			opacity         = clamp(ldtk_json_f32(l_obj, "__opacity", 1.0), f32(0), f32(1)),
			visible         = ldtk_json_bool(l_obj, "visible", true),
			tileset_uid     = ts_uid,
			tileset_texture = ts_tex,
		}

		// Parse intGridCsv if present.
		if csv_val, has_csv := l_obj["intGridCsv"]; has_csv {
			if csv_arr, is_arr := csv_val.(json.Array); is_arr && len(csv_arr) > 0 {
				grid := make([]i32, len(csv_arr), allocator)
				for cell, ci in csv_arr {
					#partial switch v in cell {
					case json.Integer:
						grid[ci] = i32(v)
					case json.Float:
						grid[ci] = i32(math.round(v))
					}
				}
				layer.int_grid = grid
			}
		}

		// Parse tiles from gridTiles (Tiles layer) or autoLayerTiles (AutoLayer / IntGrid with rules).
		if gt_val, has_gt := l_obj["gridTiles"]; has_gt {
			if gt_arr, is_arr := gt_val.(json.Array); is_arr && len(gt_arr) > 0 {
				layer.tiles = ldtk_parse_tiles(gt_arr, tile_px, level_h, allocator)
			}
		}
		if len(layer.tiles) == 0 {
			if at_val, has_at := l_obj["autoLayerTiles"]; has_at {
				if at_arr, is_arr := at_val.(json.Array); is_arr && len(at_arr) > 0 {
					layer.tiles = ldtk_parse_tiles(at_arr, tile_px, level_h, allocator)
				}
			}
		}

		// Parse entityInstances if present.
		if ent_val, has_ent := l_obj["entityInstances"]; has_ent {
			if ent_arr, is_arr := ent_val.(json.Array); is_arr && len(ent_arr) > 0 {
				ents := make([]Ldtk_Entity, len(ent_arr), allocator)
				e_out := 0
				for e_entry in ent_arr {
					e_obj, e_ok := e_entry.(json.Object)
					if !e_ok {
						continue
					}
					raw_px := ldtk_json_vec2(e_obj, "px")
					pivot := ldtk_json_vec2(e_obj, "__pivot", {0, 0})
					w := f32(ldtk_json_int(e_obj, "width", grid_size))
					h := f32(ldtk_json_int(e_obj, "height", grid_size))
					top_left := [2]f32{raw_px[0] - pivot[0] * w, raw_px[1] - pivot[1] * h}
					bottom_left := [2]f32{top_left[0], level_h - top_left[1] - h}

					ent_fields: []Ldtk_Field
					if fi_val, has_fi := e_obj["fieldInstances"]; has_fi {
						if fi_arr, fi_ok := fi_val.(json.Array); fi_ok {
							ent_fields = ldtk_parse_fields(fi_arr, allocator)
						}
					}

					ents[e_out] = {
						identifier = strings.clone(ldtk_json_string(e_obj, "__identifier"), allocator),
						iid        = strings.clone(ldtk_json_string(e_obj, "iid"), allocator),
						position   = bottom_left,
						raw_px     = raw_px,
						pivot      = pivot,
						size       = {w, h},
						fields     = ent_fields,
					}
					e_out += 1
				}
				layer.entities = ents[:e_out]
			}
		}

		layers[out_idx] = layer
		out_idx += 1
	}

	return layers[:out_idx]
}

// Load an LDtk (.ldtk) project file (including optional external .ldtkl level files) using
// Odin's stdlib core:encoding/json. When host != nil and !desc.skip_textures, automatically
// loads and deduplicates each tileset PNG through load_texture_png.
// Release CPU memory and owned GPU textures with destroy_ldtk_map.
load_ldtk_map :: proc(
	host: ^Host,
	path: string,
	desc: Ldtk_Load_Desc = {},
	allocator: mem.Allocator = {},
) -> (
	result: Ldtk_Map,
	ok: bool,
) {
	alloc := allocator
	if alloc.procedure == nil {
		if host != nil {
			alloc = host_allocators(host).persistent_allocator
		} else {
			alloc = context.allocator
		}
	}

	clean_path, clean_err := filepath.clean(path, context.temp_allocator)
	if clean_err != nil || len(clean_path) == 0 {
		fmt.eprintf("Invalid LDtk path '%s'.\n", path)
		return {}, false
	}

	raw_bytes, read_err := os.read_entire_file(clean_path, context.temp_allocator)
	if read_err != nil || len(raw_bytes) == 0 {
		fmt.eprintf("Could not read LDtk file '%s'.\n", clean_path)
		return {}, false
	}

	parsed, parse_err := json.parse(raw_bytes, allocator = context.temp_allocator)
	if parse_err != .None {
		fmt.eprintf("Could not parse LDtk JSON '%s': %v\n", clean_path, parse_err)
		return {}, false
	}

	root, root_ok := parsed.(json.Object)
	if !root_ok {
		fmt.eprintf("LDtk root JSON in '%s' is not an object.\n", clean_path)
		return {}, false
	}

	base_dir := filepath.dir(clean_path)
	should_load_tex := host != nil && !desc.skip_textures
	tex_filter := desc.filter if desc.filter != .Default else .Nearest
	project_bg := ldtk_parse_hex_color(ldtk_json_string(root, "bgColor"))
	external_levels := ldtk_json_bool(root, "externalLevels", false)

	// Parse tileset definitions and load deduplicated GPU textures.
	tilesets_dyn := make([dynamic]Ldtk_Tileset, 0, 8, alloc)
	if defs_val, has_defs := root["defs"]; has_defs {
		if defs_obj, defs_ok := defs_val.(json.Object); defs_ok {
			if ts_val, has_ts := defs_obj["tilesets"]; has_ts {
				if ts_arr, ts_ok := ts_val.(json.Array); ts_ok {
					for entry in ts_arr {
						ts_obj, entry_ok := entry.(json.Object)
						if !entry_ok {
							continue
						}
						rel := ldtk_json_string(ts_obj, "relPath")
						resolved := ""
						tex_handle: Texture_Handle
						if len(rel) > 0 {
							joined, j_err := filepath.join({base_dir, rel}, context.temp_allocator)
							if j_err == nil {
								resolved = joined
							}
							if should_load_tex && len(resolved) > 0 {
								tex, tex_ok := load_texture_png(
									host,
									resolved,
									{
										filter = tex_filter,
										blend  = .Alpha,
										scope  = desc.scope,
										watch  = false,
									},
								)
								if !tex_ok {
									// Roll back already-loaded tileset textures cleanly.
									for existing in tilesets_dyn {
										if texture_handle_valid(existing.texture) {
											_ = destroy_texture(host, existing.texture)
										}
										delete(existing.identifier, alloc)
										delete(existing.rel_path, alloc)
										delete(existing.resolved_path, alloc)
									}
									delete(tilesets_dyn)
									return {}, false
								}
								tex_handle = tex
							}
						}

						append(&tilesets_dyn, Ldtk_Tileset{
							uid            = ldtk_json_int(ts_obj, "uid", 0),
							identifier     = strings.clone(ldtk_json_string(ts_obj, "identifier"), alloc),
							rel_path       = strings.clone(rel, alloc),
							resolved_path  = strings.clone(resolved, alloc),
							tile_grid_size = max(ldtk_json_int(ts_obj, "tileGridSize", 16), 1),
							pixel_size     = {i32(ldtk_json_int(ts_obj, "pxWid", 0)), i32(ldtk_json_int(ts_obj, "pxHei", 0))},
							texture        = tex_handle,
						})
					}
				}
			}
		}
	}

	// Parse levels (supporting embedded layerInstances and external .ldtkl files).
	levels_dyn := make([dynamic]Ldtk_Level, 0, 8, alloc)
	if lvls_val, has_lvls := root["levels"]; has_lvls {
		if lvls_arr, lvls_ok := lvls_val.(json.Array); lvls_ok {
			for entry in lvls_arr {
				l_obj, entry_ok := entry.(json.Object)
				if !entry_ok {
					continue
				}

				ident := ldtk_json_string(l_obj, "identifier")
				if len(desc.level_filter) > 0 && ident != desc.level_filter {
					continue
				}

				level_obj := l_obj
				if external_levels {
					ext_rel := ldtk_json_string(l_obj, "externalRelPath")
					if len(ext_rel) > 0 {
						ext_path, j_err := filepath.join({base_dir, ext_rel}, context.temp_allocator)
						if j_err == nil {
							if ext_bytes, ext_err := os.read_entire_file(ext_path, context.temp_allocator); ext_err == nil && len(ext_bytes) > 0 {
								if ext_parsed, ep_err := json.parse(ext_bytes, allocator = context.temp_allocator); ep_err == .None {
									if ext_obj, eo_ok := ext_parsed.(json.Object); eo_ok {
										level_obj = ext_obj
									}
								}
							}
						}
					}
				}

				bg_str := ldtk_json_string(level_obj, "__bgColor")
				if len(bg_str) == 0 {
					bg_str = ldtk_json_string(level_obj, "bgColor")
				}

				level_w := f32(ldtk_json_int(level_obj, "pxWid", 0))
				level_h := f32(ldtk_json_int(level_obj, "pxHei", 0))

				layers: []Ldtk_Layer
				if li_val, has_li := level_obj["layerInstances"]; has_li {
					if li_arr, li_ok := li_val.(json.Array); li_ok {
						layers = ldtk_parse_layers(li_arr, tilesets_dyn[:], level_h, alloc)
					}
				}

				append(&levels_dyn, Ldtk_Level{
					uid        = ldtk_json_int(level_obj, "uid", 0),
					identifier = strings.clone(ident, alloc),
					iid        = strings.clone(ldtk_json_string(level_obj, "iid"), alloc),
					world_pos  = {f32(ldtk_json_int(level_obj, "worldX", 0)), -f32(ldtk_json_int(level_obj, "worldY", 0))},
					size       = {level_w, level_h},
					bg_color   = ldtk_parse_hex_color(bg_str, project_bg),
					layers     = layers,
				})
			}
		}
	}

	stamp: File_Stamp
	when LIVE_RELOAD_ENABLED {
		stamp, _, _ = query_file_stamp(clean_path)
	}

	result = {
		allocator  = alloc,
		path       = strings.clone(clean_path, alloc),
		bg_color   = project_bg,
		tilesets   = tilesets_dyn[:],
		levels     = levels_dyn[:],
		scope      = desc.scope,
		file_stamp = stamp,
	}
	return result, true
}

// Release all CPU memory and GPU tileset textures owned by ldtk_map.
// Safe to call on a zeroed or already-destroyed Ldtk_Map.
destroy_ldtk_map :: proc(host: ^Host, ldtk_map: ^Ldtk_Map) {
	if ldtk_map == nil {
		return
	}

	alloc := ldtk_map.allocator
	if alloc.procedure != nil {
		for &lvl in ldtk_map.levels {
			for &layer in lvl.layers {
				for &ent in layer.entities {
					for &fld in ent.fields {
						delete(fld.name, alloc)
						delete(fld.type_name, alloc)
						delete(fld.string_val, alloc)
					}
					delete(ent.fields, alloc)
					delete(ent.identifier, alloc)
					delete(ent.iid, alloc)
				}
				delete(layer.entities, alloc)
				delete(layer.tiles, alloc)
				delete(layer.int_grid, alloc)
				delete(layer.identifier, alloc)
			}
			delete(lvl.layers, alloc)
			delete(lvl.identifier, alloc)
			delete(lvl.iid, alloc)
		}
		delete(ldtk_map.levels, alloc)

		for &ts in ldtk_map.tilesets {
			if host != nil && texture_handle_valid(ts.texture) {
				_ = destroy_texture(host, ts.texture)
			}
			delete(ts.identifier, alloc)
			delete(ts.rel_path, alloc)
			delete(ts.resolved_path, alloc)
		}
		delete(ldtk_map.tilesets, alloc)
		delete(ldtk_map.path, alloc)
	} else if host != nil {
		for &ts in ldtk_map.tilesets {
			if texture_handle_valid(ts.texture) {
				_ = destroy_texture(host, ts.texture)
			}
		}
	}

	ldtk_map^ = {}
}

// Check whether the source .ldtk file on disk has changed since load_ldtk_map (and update
// the stored stamp when changed). Always returns false when LIVE_RELOAD_ENABLED is false.
ldtk_map_has_changed :: proc(ldtk_map: ^Ldtk_Map) -> bool {
	when LIVE_RELOAD_ENABLED {
		if ldtk_map == nil || len(ldtk_map.path) == 0 {
			return false
		}
		stamp, locked, exists := query_file_stamp(ldtk_map.path)
		if !locked && exists && stamp != ldtk_map.file_stamp {
			ldtk_map.file_stamp = stamp
			return true
		}
		return false
	} else {
		_ = ldtk_map
		return false
	}
}

// Find a loaded LDtk level by its identifier string.
ldtk_find_level :: proc(ldtk_map: ^Ldtk_Map, identifier: string) -> (^Ldtk_Level, bool) {
	if ldtk_map == nil {
		return nil, false
	}
	for &lvl in ldtk_map.levels {
		if lvl.identifier == identifier {
			return &lvl, true
		}
	}
	return nil, false
}

// Find a layer inside level by its identifier string.
ldtk_find_layer :: proc(level: ^Ldtk_Level, identifier: string) -> (^Ldtk_Layer, bool) {
	if level == nil {
		return nil, false
	}
	for &layer in level.layers {
		if layer.identifier == identifier {
			return &layer, true
		}
	}
	return nil, false
}

// Look up a custom field on entity by name.
ldtk_entity_field :: proc(entity: ^Ldtk_Entity, name: string) -> (Ldtk_Field, bool) {
	if entity == nil {
		return {}, false
	}
	for f in entity.fields {
		if f.name == name {
			return f, true
		}
	}
	return {}, false
}

// Read an integer custom field from entity, returning fallback if missing or a different kind.
ldtk_field_int :: proc(entity: ^Ldtk_Entity, name: string, fallback: i64 = 0) -> i64 {
	if f, ok := ldtk_entity_field(entity, name); ok {
		if f.kind == .Int {
			return f.int_val
		}
		if f.kind == .Float {
			return i64(math.round(f.float_val))
		}
	}
	return fallback
}

// Read a float custom field from entity, returning fallback if missing or a different kind.
ldtk_field_float :: proc(entity: ^Ldtk_Entity, name: string, fallback: f32 = 0) -> f32 {
	if f, ok := ldtk_entity_field(entity, name); ok {
		if f.kind == .Float {
			return f32(f.float_val)
		}
		if f.kind == .Int {
			return f32(f.int_val)
		}
	}
	return fallback
}

// Read a boolean custom field from entity, returning fallback if missing or a different kind.
ldtk_field_bool :: proc(entity: ^Ldtk_Entity, name: string, fallback: bool = false) -> bool {
	if f, ok := ldtk_entity_field(entity, name); ok && f.kind == .Bool {
		return f.bool_val
	}
	return fallback
}

// Read a string (or enum) custom field from entity, returning fallback if missing.
ldtk_field_string :: proc(entity: ^Ldtk_Entity, name: string, fallback: string = "") -> string {
	if f, ok := ldtk_entity_field(entity, name); ok && (f.kind == .String || f.kind == .Color) {
		return f.string_val
	}
	return fallback
}

// Read a Color custom field from entity, returning fallback if missing.
ldtk_field_color :: proc(entity: ^Ldtk_Entity, name: string, fallback: Color = WHITE) -> Color {
	if f, ok := ldtk_entity_field(entity, name); ok && f.kind == .Color {
		return f.color_val
	}
	return fallback
}

// Read a grid Point ({cx, cy}) custom field from entity, returning fallback if missing.
ldtk_field_point :: proc(entity: ^Ldtk_Entity, name: string, fallback: [2]i32 = {}) -> ([2]i32, bool) {
	if f, ok := ldtk_entity_field(entity, name); ok && f.kind == .Point {
		return f.point_val, true
	}
	return fallback, false
}

// Internal helper: return whether cell_val matches any value in match_values (or > 0 if match_values is empty).
ldtk_cell_matches :: proc(cell_val: i32, match_values: []i32) -> bool {
	if len(match_values) == 0 {
		return cell_val > 0
	}
	for v in match_values {
		if cell_val == v {
			return true
		}
	}
	return false
}

// Build 2D greedy rectangle-merged collision AABBs from layer.int_grid for all cells matching
// match_values (or any non-zero cell when match_values is empty). Merging contiguous tile
// runs into minimal rectangles eliminates internal tile-seam snags and shrinks broad-phase counts.
ldtk_build_merged_aabbs :: proc(
	layer: ^Ldtk_Layer,
	match_values: []i32,
	allocator: mem.Allocator,
	world_offset: [2]f32 = {},
) -> []AABB {
	if layer == nil || layer.cols <= 0 || layer.rows <= 0 || len(layer.int_grid) < layer.cols * layer.rows {
		return nil
	}

	cols := layer.cols
	rows := layer.rows
	gs := f32(max(layer.grid_size, 1))
	base := world_offset + layer.offset

	visited := make([]bool, cols * rows, context.temp_allocator)
	out := make([dynamic]AABB, 0, 32, allocator)

	for r in 0 ..< rows {
		for c in 0 ..< cols {
			idx := r * cols + c
			if visited[idx] || !ldtk_cell_matches(layer.int_grid[idx], match_values) {
				continue
			}

			// Expand horizontally across contiguous matching unvisited cells.
			w := 1
			for c + w < cols {
				n_idx := r * cols + (c + w)
				if visited[n_idx] || !ldtk_cell_matches(layer.int_grid[n_idx], match_values) {
					break
				}
				w += 1
			}

			// Expand vertically downward while the entire horizontal span [c ..< c+w] matches.
			h := 1
			for r + h < rows {
				row_ok := true
				for dx in 0 ..< w {
					n_idx := (r + h) * cols + (c + dx)
					if visited[n_idx] || !ldtk_cell_matches(layer.int_grid[n_idx], match_values) {
						row_ok = false
						break
					}
				}
				if !row_ok {
					break
				}
				h += 1
			}

			for dy in 0 ..< h {
				for dx in 0 ..< w {
					visited[(r + dy) * cols + (c + dx)] = true
				}
			}

			grid_h := layer.level_height if layer.level_height > 0 else f32(rows) * gs
			min_pt := [2]f32{base[0] + f32(c) * gs, base[1] + (grid_h - f32(r + h) * gs)}
			max_pt := [2]f32{min_pt[0] + f32(w) * gs, min_pt[1] + f32(h) * gs}
			append(&out, AABB{min = min_pt, max = max_pt})
		}
	}

	return out[:]
}

// Build greedy rectangle-merged AABBs from layer.int_grid and append them directly as
// active framework Collider entries into out (ready for Spatial_Grid_Provider or sweeps).
// Returns the number of merged colliders appended.
ldtk_append_colliders :: proc(
	out: ^[dynamic]Collider,
	layer: ^Ldtk_Layer,
	match_values: []i32,
	category: Collision_Mask,
	base_entity_index: u32 = 0xFFFF_0000,
	world_offset: [2]f32 = {},
) -> int {
	boxes := ldtk_build_merged_aabbs(layer, match_values, context.temp_allocator, world_offset)
	for box, i in boxes {
		append(out, Collider{
			entity   = {index = base_entity_index + u32(i), generation = 1},
			shape    = box,
			category = category,
			active   = true,
		})
	}
	return len(boxes)
}

// Draw all tiles in one LDtk layer via batched draw_sprite submissions inside an active
// world or target pass. Returns true immediately if the layer is hidden or has no tiles.
draw_ldtk_layer :: proc(
	draw: ^Draw,
	layer: ^Ldtk_Layer,
	origin: [2]f32 = {},
	tint: Color = WHITE,
) -> bool {
	if layer == nil || !layer.visible || len(layer.tiles) == 0 || !texture_handle_valid(layer.tileset_texture) {
		return true
	}

	base := origin + layer.offset
	for tile in layer.tiles {
		alpha_f := clamp(layer.opacity * tile.alpha, f32(0), f32(1))
		if alpha_f <= 0 {
			continue
		}
		tile_tint := tint
		tile_tint[3] = u8(math.round(f32(tint[3]) * alpha_f))

		if !draw_sprite(
			draw,
			{
				region = {
					texture = layer.tileset_texture,
					source  = tile.src,
				},
				transform = {
					position = base + tile.pos,
					scale    = {1, 1},
				},
				tint = tile_tint,
				flip = tile.flip,
			},
		) {
			return false
		}
	}
	return true
}

// Draw all visible tile and auto-layers in level in bottom-to-top order inside an active
// world or target pass.
draw_ldtk_level :: proc(
	draw: ^Draw,
	level: ^Ldtk_Level,
	origin: [2]f32 = {},
	tint: Color = WHITE,
) -> bool {
	if level == nil {
		return true
	}
	for &layer in level.layers {
		if !draw_ldtk_layer(draw, &layer, origin, tint) {
			return false
		}
	}
	return true
}
