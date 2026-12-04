package framework

import "core:c"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import stbtt "vendor:stb/truetype"

FONT_ASCII_FIRST :: 32
FONT_ASCII_LAST :: 126
FONT_ASCII_COUNT :: FONT_ASCII_LAST - FONT_ASCII_FIRST + 1

// Generational handle identifying a loaded bitmap font owned by Host.
Font_Handle :: struct {
	index:      u32,
	generation: u32,
}

Font_Load_Desc :: struct {
	scope:  Asset_Scope,    // Defaults to .Application.
	filter: Texture_Filter, // Defaults to .Nearest when left .Default for crisp bitmap glyphs.
}

// Inclusive Unicode codepoint range [first ..= last] to bake into a TrueType font atlas.
Unicode_Range :: struct {
	first: rune,
	last:  rune,
}

// Convenience Unicode range covering Latin-1 Supplement (U+00A0..U+00FF: accented letters, symbols).
FONT_RANGE_LATIN_1 :: Unicode_Range{0x00A0, 0x00FF}

// Options passed to load_truetype_font and load_truetype_font_bytes.
Truetype_Font_Desc :: struct {
	pixel_height: f32,             // Target pixel height from ascender to descender (defaults to 24 when <= 0).
	scope:        Asset_Scope,     // Lifetime scope (.Application by default).
	filter:       Texture_Filter,  // Sampling filter (.Linear by default for smooth anti-aliased glyphs).
	oversample:   int,             // Oversampling factor (1 or 2; 0 selects 2 for crisp subpixel rendering).
	extra_ranges: []Unicode_Range, // Optional extra codepoint ranges baked in addition to printable ASCII 32..126.
}

Font_Info :: struct {
	texture:     Texture_Handle,
	line_height: f32,
	baseline:    f32,
	glyph_count: int,
	scope:       Asset_Scope,
}

Glyph_Metrics :: struct {
	source:   Rect,
	x_offset: f32,
	y_offset: f32,
	advance:  f32,
	valid:    bool,
}

Text_Align :: enum {
	Left,
	Center,
	Right,
}

// Styling options for draw_text. Zero-valued scale defaults to 1.0 and zero-valued color
// defaults to WHITE so callers can pass only the fields they want to customize.
Text_Draw_Desc :: struct {
	scale:         f32,
	color:         Color,
	align:         Text_Align,
	line_spacing:  f32,
	shadow_color:  Maybe(Color),
	shadow_offset: [2]f32, // Defaults to {1, 1} when shadow_color is set and offset is zero.
}

Font_Slot :: struct {
	texture:         Texture_Handle,
	filter:          Texture_Filter,
	scope:           Asset_Scope,
	line_height:     f32,
	baseline:        f32,
	letter_spacing:  f32,
	default_advance: f32,
	glyph_scale:     f32, // Sprite draw scale multiplier (1.0 for bitmap fonts, 1/oversample for oversampled TrueType).
	glyph_count:     int,
	ascii_glyphs:    [128]Glyph_Metrics,
	extra_glyphs:    map[rune]Glyph_Metrics,
	kerning:         map[u64]f32, // Scaled kerning advances keyed by (u64(r1) << 32) | u64(r2).
	generation:      u32,
	alive:           bool,
	internal:        bool,
}

Font_Store :: struct {
	allocator:    mem.Allocator,
	slots:        [dynamic]Font_Slot,
	free_slots:   [dynamic]u32,
	default_font: Font_Handle,
}

// Compact embedded 5x7 pixel font for printable ASCII 32..126 used to build the host's
// built-in bitmap font (used by the diagnostics overlay and reload-error banners).
BUILTIN_FONT_5X7 := [FONT_ASCII_COUNT][7]u8{
	{0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00}, // ' '
	{0x04, 0x04, 0x04, 0x04, 0x04, 0x00, 0x04}, // '!'
	{0x0A, 0x0A, 0x0A, 0x00, 0x00, 0x00, 0x00}, // '"'
	{0x0A, 0x1F, 0x0A, 0x0A, 0x1F, 0x0A, 0x00}, // '#'
	{0x04, 0x0F, 0x14, 0x0E, 0x05, 0x1E, 0x04}, // '$'
	{0x18, 0x19, 0x02, 0x04, 0x08, 0x13, 0x03}, // '%'
	{0x0C, 0x12, 0x14, 0x08, 0x15, 0x12, 0x0D}, // '&'
	{0x04, 0x04, 0x08, 0x00, 0x00, 0x00, 0x00}, // '''
	{0x02, 0x04, 0x08, 0x08, 0x08, 0x04, 0x02}, // '('
	{0x08, 0x04, 0x02, 0x02, 0x02, 0x04, 0x08}, // ')'
	{0x00, 0x04, 0x15, 0x0E, 0x15, 0x04, 0x00}, // '*'
	{0x00, 0x04, 0x04, 0x1F, 0x04, 0x04, 0x00}, // '+'
	{0x00, 0x00, 0x00, 0x00, 0x04, 0x04, 0x08}, // ','
	{0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00}, // '-'
	{0x00, 0x00, 0x00, 0x00, 0x00, 0x0C, 0x0C}, // '.'
	{0x01, 0x01, 0x02, 0x04, 0x08, 0x10, 0x10}, // '/'
	{0x0E, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0E}, // '0'
	{0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E}, // '1'
	{0x0E, 0x11, 0x01, 0x06, 0x08, 0x10, 0x1F}, // '2'
	{0x1F, 0x02, 0x04, 0x06, 0x01, 0x11, 0x0E}, // '3'
	{0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02}, // '4'
	{0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E}, // '5'
	{0x06, 0x08, 0x10, 0x1E, 0x11, 0x11, 0x0E}, // '6'
	{0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08}, // '7'
	{0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E}, // '8'
	{0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C}, // '9'
	{0x00, 0x0C, 0x0C, 0x00, 0x0C, 0x0C, 0x00}, // ':'
	{0x00, 0x04, 0x04, 0x00, 0x04, 0x04, 0x08}, // ';'
	{0x02, 0x04, 0x08, 0x10, 0x08, 0x04, 0x02}, // '<'
	{0x00, 0x00, 0x1F, 0x00, 0x1F, 0x00, 0x00}, // '='
	{0x08, 0x04, 0x02, 0x01, 0x02, 0x04, 0x08}, // '>'
	{0x0E, 0x11, 0x01, 0x02, 0x04, 0x00, 0x04}, // '?'
	{0x0E, 0x11, 0x17, 0x15, 0x17, 0x10, 0x0E}, // '@'
	{0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11}, // 'A'
	{0x1E, 0x11, 0x11, 0x1E, 0x11, 0x11, 0x1E}, // 'B'
	{0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E}, // 'C'
	{0x1C, 0x12, 0x11, 0x11, 0x11, 0x12, 0x1C}, // 'D'
	{0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F}, // 'E'
	{0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10}, // 'F'
	{0x0E, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0F}, // 'G'
	{0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11}, // 'H'
	{0x0E, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E}, // 'I'
	{0x07, 0x02, 0x02, 0x02, 0x02, 0x12, 0x0C}, // 'J'
	{0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11}, // 'K'
	{0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F}, // 'L'
	{0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11}, // 'M'
	{0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11}, // 'N'
	{0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E}, // 'O'
	{0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10}, // 'P'
	{0x0E, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0D}, // 'Q'
	{0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11}, // 'R'
	{0x0F, 0x10, 0x10, 0x0E, 0x01, 0x01, 0x1E}, // 'S'
	{0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04}, // 'T'
	{0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E}, // 'U'
	{0x11, 0x11, 0x11, 0x11, 0x11, 0x0A, 0x04}, // 'V'
	{0x11, 0x11, 0x11, 0x15, 0x15, 0x1B, 0x11}, // 'W'
	{0x11, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x11}, // 'X'
	{0x11, 0x11, 0x0A, 0x04, 0x04, 0x04, 0x04}, // 'Y'
	{0x1F, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1F}, // 'Z'
	{0x0E, 0x08, 0x08, 0x08, 0x08, 0x08, 0x0E}, // '['
	{0x10, 0x10, 0x08, 0x04, 0x02, 0x01, 0x01}, // '\'
	{0x0E, 0x02, 0x02, 0x02, 0x02, 0x02, 0x0E}, // ']'
	{0x04, 0x0A, 0x11, 0x00, 0x00, 0x00, 0x00}, // '^'
	{0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F}, // '_'
	{0x08, 0x04, 0x02, 0x00, 0x00, 0x00, 0x00}, // '`'
	{0x00, 0x00, 0x0E, 0x01, 0x0F, 0x11, 0x0F}, // 'a'
	{0x10, 0x10, 0x1E, 0x11, 0x11, 0x11, 0x1E}, // 'b'
	{0x00, 0x00, 0x0E, 0x11, 0x10, 0x11, 0x0E}, // 'c'
	{0x01, 0x01, 0x0F, 0x11, 0x11, 0x11, 0x0F}, // 'd'
	{0x00, 0x00, 0x0E, 0x11, 0x1F, 0x10, 0x0E}, // 'e'
	{0x06, 0x08, 0x1E, 0x08, 0x08, 0x08, 0x08}, // 'f'
	{0x00, 0x00, 0x0F, 0x11, 0x0F, 0x01, 0x0E}, // 'g'
	{0x10, 0x10, 0x1E, 0x11, 0x11, 0x11, 0x11}, // 'h'
	{0x04, 0x00, 0x0C, 0x04, 0x04, 0x04, 0x0E}, // 'i'
	{0x02, 0x00, 0x06, 0x02, 0x02, 0x12, 0x0C}, // 'j'
	{0x10, 0x10, 0x12, 0x14, 0x18, 0x14, 0x12}, // 'k'
	{0x0C, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E}, // 'l'
	{0x00, 0x00, 0x1A, 0x15, 0x15, 0x11, 0x11}, // 'm'
	{0x00, 0x00, 0x1E, 0x11, 0x11, 0x11, 0x11}, // 'n'
	{0x00, 0x00, 0x0E, 0x11, 0x11, 0x11, 0x0E}, // 'o'
	{0x00, 0x00, 0x1E, 0x11, 0x1E, 0x10, 0x10}, // 'p'
	{0x00, 0x00, 0x0F, 0x11, 0x0F, 0x01, 0x01}, // 'q'
	{0x00, 0x00, 0x16, 0x19, 0x10, 0x10, 0x10}, // 'r'
	{0x00, 0x00, 0x0F, 0x10, 0x0E, 0x01, 0x1E}, // 's'
	{0x08, 0x08, 0x1E, 0x08, 0x08, 0x09, 0x06}, // 't'
	{0x00, 0x00, 0x11, 0x11, 0x11, 0x11, 0x0F}, // 'u'
	{0x00, 0x00, 0x11, 0x11, 0x11, 0x0A, 0x04}, // 'v'
	{0x00, 0x00, 0x11, 0x11, 0x15, 0x15, 0x0A}, // 'w'
	{0x00, 0x00, 0x11, 0x0A, 0x04, 0x0A, 0x11}, // 'x'
	{0x00, 0x00, 0x11, 0x11, 0x0F, 0x01, 0x0E}, // 'y'
	{0x00, 0x00, 0x1F, 0x02, 0x04, 0x08, 0x1F}, // 'z'
	{0x02, 0x04, 0x04, 0x08, 0x04, 0x04, 0x02}, // '{'
	{0x04, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04}, // '|'
	{0x08, 0x04, 0x04, 0x02, 0x04, 0x04, 0x08}, // '}'
	{0x00, 0x00, 0x08, 0x15, 0x02, 0x00, 0x00}, // '~'
}

// Allocate a new Font_Slot in store and return its index and generation.
font_store_alloc_slot :: proc(store: ^Font_Store) -> (u32, u32) {
	if len(store.free_slots) > 0 {
		idx := pop(&store.free_slots)
		gen := store.slots[idx].generation
		if gen == 0 {
			gen = 1
		}
		return idx, gen
	}

	idx := u32(len(store.slots))
	append(&store.slots, Font_Slot{generation = 1})
	return idx, 1
}

// Initialize Host's Font_Store and upload the built-in crisp bitmap font texture.
// Must run after texture_store_init.
font_store_init :: proc(store: ^Font_Store, host: ^Host, allocator: mem.Allocator) -> bool {
	store^ = {}
	store.allocator = allocator
	store.slots.allocator = allocator
	store.free_slots.allocator = allocator

	// Build an internal 128x60 RGBA32 texture containing 16x6 cells of 8x10 pixels.
	COLS :: 16
	ROWS :: 6
	CELL_W :: 8
	CELL_H :: 10
	IMG_W :: COLS * CELL_W
	IMG_H :: ROWS * CELL_H

	pixels := make([]Color, IMG_W * IMG_H, context.temp_allocator)

	for i in 0 ..< FONT_ASCII_COUNT {
		cp := rune(FONT_ASCII_FIRST + i)
		cx := (i % COLS) * CELL_W
		cy := (i / COLS) * CELL_H
		descender := cp == 'g' || cp == 'j' || cp == 'p' || cp == 'q' || cp == 'y' || cp == ',' || cp == ';'
		y_shift := 2 if descender else 1

		for gy in 0 ..< 7 {
			row_bits := BUILTIN_FONT_5X7[i][gy]
			for gx in 0 ..< 5 {
				if ((row_bits >> uint(4 - gx)) & 1) != 0 {
					px := cx + 1 + gx
					py := cy + y_shift + gy
					pixels[py * IMG_W + px] = WHITE
				}
			}
		}
	}

	tex, ok := create_texture_rgba(host, IMG_W, IMG_H, pixels, .Nearest, .Alpha, .Application)
	if !ok {
		return false
	}

	idx, gen := font_store_alloc_slot(store)
	slot := &store.slots[idx]
	slot^ = {
		texture         = tex,
		filter          = .Nearest,
		scope           = .Application,
		line_height     = 10,
		baseline        = 8,
		letter_spacing  = 1,
		default_advance = 5,
		glyph_count     = FONT_ASCII_COUNT,
		generation      = gen,
		alive           = true,
		internal        = true,
	}

	// Fixed-width 5px advance for clean tabular alignment in diagnostics overlays.
	for i in 0 ..< FONT_ASCII_COUNT {
		cp := FONT_ASCII_FIRST + i
		cx := (i % COLS) * CELL_W
		cy := (i / COLS) * CELL_H
		if cp == ' ' {
			slot.ascii_glyphs[cp] = {advance = 5, valid = true}
		} else {
			slot.ascii_glyphs[cp] = {
				source  = {f32(cx + 1), f32(cy + 1), 5, 8},
				advance = 5,
				valid   = true,
			}
		}
	}

	store.default_font = {index = idx, generation = gen}
	return true
}

// Destroy a single Font_Slot, releasing its owned texture and extra glyph map.
destroy_font_slot :: proc(store: ^Font_Store, host: ^Host, idx: u32) {
	slot := &store.slots[idx]
	if !slot.alive {
		return
	}

	if texture_handle_valid(slot.texture) {
		_ = destroy_texture(host, slot.texture)
	}
	delete(slot.extra_glyphs)
	slot.extra_glyphs = nil
	delete(slot.kerning)
	slot.kerning = nil
	slot.texture = {}
	slot.alive = false
	slot.internal = false
	slot.generation += 1
	if slot.generation == 0 {
		slot.generation = 1
	}
	append(&store.free_slots, idx)
}

// Release all fonts owned by store (must run before texture_store_destroy on shutdown).
font_store_destroy :: proc(store: ^Font_Store, host: ^Host) {
	when ODIN_DEBUG {
		leaked := 0
		for s in store.slots {
			if s.alive && !s.internal {
				leaked += 1
			}
		}
		if leaked > 0 {
			fmt.eprintf("Font_Store shutdown cleaned up %d unreleased font(s).\n", leaked)
		}
	}

	for &slot, idx in store.slots {
		if slot.alive {
			destroy_font_slot(store, host, u32(idx))
		}
	}

	delete(store.free_slots)
	delete(store.slots)
	store^ = {}
}

// Release all .World-scoped bitmap fonts and their textures before world memory resets.
font_release_world_fonts :: proc(store: ^Font_Store, host: ^Host) {
	for &slot, idx in store.slots {
		if slot.alive && !slot.internal && slot.scope == .World {
			destroy_font_slot(store, host, u32(idx))
		}
	}
}

// Return the count of live user-loaded bitmap fonts on host (excluding the built-in default font).
font_store_count :: proc(store: ^Font_Store) -> int {
	count := 0
	for s in store.slots {
		if s.alive && !s.internal {
			count += 1
		}
	}
	return count
}

// Resolve a Font_Handle to its live Font_Slot, or nil if invalid or destroyed.
font_resolve :: proc(store: ^Font_Store, handle: Font_Handle) -> ^Font_Slot {
	if handle.generation == 0 || int(handle.index) >= len(store.slots) {
		return nil
	}
	slot := &store.slots[handle.index]
	if !slot.alive || slot.generation != handle.generation {
		return nil
	}
	return slot
}

// Return the handle to Host's built-in crisp bitmap font (always valid while Host is open).
host_default_font :: proc(host: ^Host) -> Font_Handle {
	return host.fonts.default_font
}

// Load a bitmap font from a MonOdin .font metadata file and its companion PNG texture.
// Supports both explicit per-glyph lines (`glyph <cp>: x y w h xoff yoff advance`) and
// uniform sheets (`grid: cell_w cell_h cols first_char count`). Returns false on error.
load_bitmap_font :: proc(
	host: ^Host,
	path: string,
	desc: Font_Load_Desc = {},
) -> (
	Font_Handle,
	bool,
) {
	bytes, err := os.read_entire_file(path, context.temp_allocator)
	if err != nil {
		fmt.eprintf("Could not read bitmap font '%s': %v\n", path, err)
		return {}, false
	}

	content := string(bytes)
	texture_rel := ""
	line_height: f32 = 0
	baseline: f32 = 0
	letter_spacing: f32 = 0
	default_advance: f32 = 0

	has_grid := false
	grid_cw, grid_ch, grid_cols, grid_first, grid_count: int

	Parsed_Glyph :: struct {
		cp:      rune,
		metrics: Glyph_Metrics,
		line_no: int,
	}
	parsed_glyphs := make([dynamic]Parsed_Glyph, 0, 128, context.temp_allocator)

	line_no := 0
	rest := content
	for len(rest) > 0 {
		line: string
		if nl := strings.index_byte(rest, '\n'); nl >= 0 {
			line = rest[:nl]
			rest = rest[nl + 1:]
		} else {
			line = rest
			rest = ""
		}
		line_no += 1

		trimmed := strings.trim_space(line)
		if len(trimmed) == 0 || trimmed[0] == '#' {
			continue
		}

		colon := strings.index_byte(trimmed, ':')
		if colon < 0 {
			fmt.eprintf("%s:%d: expected 'key: value' in bitmap font file.\n", path, line_no)
			return {}, false
		}

		key := strings.trim_space(trimmed[:colon])
		val := strings.trim_space(trimmed[colon + 1:])

		switch {
		case key == "texture":
			texture_rel = val
		case key == "line_height":
			v, ok := strconv.parse_f32(val)
			if !ok || v <= 0 {
				fmt.eprintf("%s:%d: invalid line_height '%s'.\n", path, line_no, val)
				return {}, false
			}
			line_height = v
		case key == "baseline":
			v, ok := strconv.parse_f32(val)
			if !ok || v < 0 {
				fmt.eprintf("%s:%d: invalid baseline '%s'.\n", path, line_no, val)
				return {}, false
			}
			baseline = v
		case key == "letter_spacing":
			v, ok := strconv.parse_f32(val)
			if !ok {
				fmt.eprintf("%s:%d: invalid letter_spacing '%s'.\n", path, line_no, val)
				return {}, false
			}
			letter_spacing = v
		case key == "default_advance":
			v, ok := strconv.parse_f32(val)
			if !ok || v < 0 {
				fmt.eprintf("%s:%d: invalid default_advance '%s'.\n", path, line_no, val)
				return {}, false
			}
			default_advance = v
		case key == "grid":
			parts := strings.fields(val, context.temp_allocator)
			if len(parts) != 5 {
				fmt.eprintf("%s:%d: grid requires 5 integers (cell_w cell_h cols first_char count).\n", path, line_no)
				return {}, false
			}
			cw, ok0 := strconv.parse_int(parts[0])
			ch, ok1 := strconv.parse_int(parts[1])
			cols, ok2 := strconv.parse_int(parts[2])
			first_c, ok3 := strconv.parse_int(parts[3])
			cnt, ok4 := strconv.parse_int(parts[4])
			if !ok0 || !ok1 || !ok2 || !ok3 || !ok4 || cw <= 0 || ch <= 0 || cols <= 0 || cnt <= 0 {
				fmt.eprintf("%s:%d: invalid grid parameters '%s'.\n", path, line_no, val)
				return {}, false
			}
			has_grid = true
			grid_cw, grid_ch, grid_cols, grid_first, grid_count = cw, ch, cols, first_c, cnt
		case strings.has_prefix(key, "glyph "):
			cp_str := strings.trim_space(key[len("glyph "):])
			cp_int, ok_cp := strconv.parse_int(cp_str)
			if !ok_cp || cp_int < 0 {
				fmt.eprintf("%s:%d: invalid glyph codepoint '%s'.\n", path, line_no, cp_str)
				return {}, false
			}
			parts := strings.fields(val, context.temp_allocator)
			if len(parts) != 7 {
				fmt.eprintf("%s:%d: glyph requires 7 numbers (x y w h xoff yoff advance).\n", path, line_no)
				return {}, false
			}
			gx, ok0 := strconv.parse_f32(parts[0])
			gy, ok1 := strconv.parse_f32(parts[1])
			gw, ok2 := strconv.parse_f32(parts[2])
			gh, ok3 := strconv.parse_f32(parts[3])
			xo, ok4 := strconv.parse_f32(parts[4])
			yo, ok5 := strconv.parse_f32(parts[5])
			adv, ok6 := strconv.parse_f32(parts[6])
			if !ok0 || !ok1 || !ok2 || !ok3 || !ok4 || !ok5 || !ok6 || gw < 0 || gh < 0 || adv < 0 {
				fmt.eprintf("%s:%d: invalid glyph metrics '%s'.\n", path, line_no, val)
				return {}, false
			}
			append(
				&parsed_glyphs,
				Parsed_Glyph{
					cp      = rune(cp_int),
					metrics = {
						source   = {gx, gy, gw, gh},
						x_offset = xo,
						y_offset = yo,
						advance  = adv,
						valid    = true,
					},
					line_no = line_no,
				},
			)
		case:
			fmt.eprintf("%s:%d: unknown bitmap font key '%s'.\n", path, line_no, key)
			return {}, false
		}
	}

	if len(texture_rel) == 0 {
		fmt.eprintf("%s: bitmap font is missing required 'texture:' path.\n", path)
		return {}, false
	}

	font_dir := filepath.dir(path)
	tex_path := texture_rel
	if !os.is_absolute_path(texture_rel) && len(font_dir) > 0 && font_dir != "." {
		if joined, jerr := filepath.join({font_dir, texture_rel}, context.temp_allocator); jerr == nil {
			tex_path = joined
		}
	}

	filter := desc.filter
	if filter == .Default {
		filter = .Nearest
	}

	tex_handle, tex_ok := load_texture_png(host, tex_path, {scope = desc.scope, filter = filter, blend = .Alpha})
	if !tex_ok {
		return {}, false
	}

	tex_info, info_ok := texture_info(host, tex_handle)
	if !info_ok {
		_ = destroy_texture(host, tex_handle)
		return {}, false
	}

	if has_grid {
		if line_height <= 0 {
			line_height = f32(grid_ch)
		}
		if default_advance <= 0 {
			default_advance = f32(grid_cw)
		}
		for i in 0 ..< grid_count {
			col := i % grid_cols
			row := i / grid_cols
			gx := f32(col * grid_cw)
			gy := f32(row * grid_ch)
			append(
				&parsed_glyphs,
				Parsed_Glyph{
					cp      = rune(grid_first + i),
					metrics = {
						source  = {gx, gy, f32(grid_cw), f32(grid_ch)},
						advance = f32(grid_cw),
						valid   = true,
					},
				},
			)
		}
	}

	if len(parsed_glyphs) == 0 {
		fmt.eprintf("%s: bitmap font defines no glyphs.\n", path)
		_ = destroy_texture(host, tex_handle)
		return {}, false
	}

	if line_height <= 0 {
		line_height = 10
	}
	if baseline <= 0 {
		baseline = line_height * 0.8
	}
	if default_advance <= 0 {
		default_advance = line_height * 0.5
	}

	// Validate all glyph rectangles fit inside the loaded texture.
	tex_w := f32(tex_info.width)
	tex_h := f32(tex_info.height)
	for g in parsed_glyphs {
		r := g.metrics.source
		if r.w > 0 && r.h > 0 {
			if r.x < 0 || r.y < 0 || r.x + r.w > tex_w || r.y + r.h > tex_h {
				fmt.eprintf(
					"%s:%d: glyph %d rect (%.0f, %.0f, %.0f, %.0f) exceeds %.0fx%.0f font texture.\n",
					path,
					g.line_no,
					int(g.cp),
					r.x,
					r.y,
					r.w,
					r.h,
					tex_w,
					tex_h,
				)
				_ = destroy_texture(host, tex_handle)
				return {}, false
			}
		}
	}

	store := &host.fonts
	idx, gen := font_store_alloc_slot(store)
	slot := &store.slots[idx]
	slot^ = {
		texture         = tex_handle,
		filter          = filter,
		scope           = desc.scope,
		line_height     = line_height,
		baseline        = baseline,
		letter_spacing  = letter_spacing,
		default_advance = default_advance,
		generation      = gen,
		alive           = true,
		internal        = false,
	}

	has_non_ascii := false
	for g in parsed_glyphs {
		if g.cp >= 0 && g.cp < 128 {
			if !slot.ascii_glyphs[int(g.cp)].valid {
				slot.glyph_count += 1
			}
			slot.ascii_glyphs[int(g.cp)] = g.metrics
		} else {
			if !has_non_ascii {
				slot.extra_glyphs = make(map[rune]Glyph_Metrics, 16, store.allocator)
				has_non_ascii = true
			}
			if _, exists := slot.extra_glyphs[g.cp]; !exists {
				slot.glyph_count += 1
			}
			slot.extra_glyphs[g.cp] = g.metrics
		}
	}

	return {index = idx, generation = gen}, true
}

// Bake a TrueType/OpenType (.ttf / .otf) font from raw in-memory bytes into a GPU glyph
// atlas with optional 2x oversampling and pair kerning. Returns a standard Font_Handle
// usable with draw_text, measure_text, font_info, and destroy_font.
load_truetype_font_bytes :: proc(
	host: ^Host,
	ttf_bytes: []u8,
	desc: Truetype_Font_Desc = {},
) -> (
	Font_Handle,
	bool,
) {
	if host == nil || len(ttf_bytes) == 0 {
		fmt.eprintln("load_truetype_font_bytes received empty font data.")
		return {}, false
	}

	offset := stbtt.GetFontOffsetForIndex(raw_data(ttf_bytes), 0)
	if offset < 0 {
		fmt.eprintln("Invalid TrueType/OpenType font data (could not locate font offset).")
		return {}, false
	}

	fi: stbtt.fontinfo
	if !stbtt.InitFont(&fi, raw_data(ttf_bytes), offset) {
		fmt.eprintln("stb_truetype failed to initialize TrueType font.")
		return {}, false
	}

	pixel_height := desc.pixel_height if desc.pixel_height > 0 else f32(24)
	oversample := 2 if desc.oversample <= 0 else clamp(desc.oversample, 1, 2)
	filter := desc.filter if desc.filter != .Default else .Linear

	scale := stbtt.ScaleForPixelHeight(&fi, pixel_height)
	ascent_i, descent_i, line_gap_i: c.int
	stbtt.GetFontVMetrics(&fi, &ascent_i, &descent_i, &line_gap_i)
	baseline := f32(ascent_i) * scale
	line_height := f32(ascent_i - descent_i + line_gap_i) * scale
	if line_height <= 0 {
		line_height = pixel_height
	}

	// Build unified codepoint range list: always include printable ASCII 32..126 first.
	ranges_spec := make([dynamic]Unicode_Range, 0, 1 + len(desc.extra_ranges), context.temp_allocator)
	append(&ranges_spec, Unicode_Range{FONT_ASCII_FIRST, FONT_ASCII_LAST})
	for r in desc.extra_ranges {
		if r.last >= r.first && r.first >= 0 {
			append(&ranges_spec, r)
		}
	}

	total_chars := 0
	for r in ranges_spec {
		total_chars += int(r.last - r.first) + 1
	}

	packed_buf := make([]stbtt.packedchar, total_chars, context.temp_allocator)
	pack_ranges := make([]stbtt.pack_range, len(ranges_spec), context.temp_allocator)
	cursor := 0
	for r, i in ranges_spec {
		count := int(r.last - r.first) + 1
		pack_ranges[i] = {
			font_size                        = pixel_height,
			first_unicode_codepoint_in_range = c.int(r.first),
			num_chars                        = c.int(count),
			chardata_for_range               = &packed_buf[cursor],
		}
		cursor += count
	}

	// Grow power-of-two atlas dimensions until all requested glyphs pack cleanly.
	atlas_sizes := [?]i32{256, 512, 1024, 2048}
	atlas_w: i32 = 0
	atlas_h: i32 = 0
	alpha_pixels: []u8
	packed_ok := false

	for dim in atlas_sizes {
		buf := make([]u8, int(dim) * int(dim), context.temp_allocator)
		pc: stbtt.pack_context
		if !stbtt.PackBegin(&pc, raw_data(buf), c.int(dim), c.int(dim), 0, 1, nil) {
			continue
		}
		stbtt.PackSetOversampling(&pc, c.uint(oversample), c.uint(oversample))
		ok := stbtt.PackFontRanges(&pc, raw_data(ttf_bytes), 0, raw_data(pack_ranges), c.int(len(pack_ranges)))
		stbtt.PackEnd(&pc)
		if ok {
			atlas_w = dim
			atlas_h = dim
			alpha_pixels = buf
			packed_ok = true
			break
		}
	}

	if !packed_ok {
		fmt.eprintf("TrueType font (%.1f px, %d glyphs) exceeded 2048x2048 atlas limit.\n", pixel_height, total_chars)
		return {}, false
	}

	// Expand 1-channel coverage bitmap to RGBA32 (white RGB with alpha coverage) for tinted draw_sprite.
	rgba := make([]Color, int(atlas_w) * int(atlas_h), context.temp_allocator)
	for a, i in alpha_pixels {
		rgba[i] = {255, 255, 255, a}
	}

	tex_handle, tex_ok := create_texture_rgba(host, atlas_w, atlas_h, rgba, filter, .Alpha, desc.scope)
	if !tex_ok {
		return {}, false
	}

	store := &host.fonts
	idx, gen := font_store_alloc_slot(store)
	slot := &store.slots[idx]
	slot^ = {
		texture         = tex_handle,
		filter          = filter,
		scope           = desc.scope,
		line_height     = line_height,
		baseline        = baseline,
		letter_spacing  = 0,
		default_advance = pixel_height * 0.5,
		glyph_scale     = 1.0 / f32(oversample),
		generation      = gen,
		alive           = true,
		internal        = false,
	}

	baked_runes := make([dynamic]rune, 0, total_chars, context.temp_allocator)
	has_non_ascii := false
	cursor = 0
	for r in ranges_spec {
		count := int(r.last - r.first) + 1
		for k in 0 ..< count {
			cp := rune(int(r.first) + k)
			pc := packed_buf[cursor + k]
			gm := Glyph_Metrics{
				source = {
					x = f32(pc.x0),
					y = f32(pc.y0),
					w = f32(pc.x1 - pc.x0),
					h = f32(pc.y1 - pc.y0),
				},
				x_offset = pc.xoff,
				y_offset = baseline + pc.yoff,
				advance  = pc.xadvance,
				valid    = true,
			}
			if cp >= 0 && cp < 128 {
				if !slot.ascii_glyphs[int(cp)].valid {
					slot.glyph_count += 1
				}
				slot.ascii_glyphs[int(cp)] = gm
			} else {
				if !has_non_ascii {
					slot.extra_glyphs = make(map[rune]Glyph_Metrics, 32, store.allocator)
					has_non_ascii = true
				}
				if _, exists := slot.extra_glyphs[cp]; !exists {
					slot.glyph_count += 1
				}
				slot.extra_glyphs[cp] = gm
			}
			append(&baked_runes, cp)
		}
		cursor += count
	}

	// Cache non-zero kerning pairs across baked glyphs for fast O(1) lookup in measure_text & draw_text.
	if len(baked_runes) <= 512 {
		for r1 in baked_runes {
			for r2 in baked_runes {
				kern := stbtt.GetCodepointKernAdvance(&fi, r1, r2)
				if kern != 0 {
					if slot.kerning == nil {
						slot.kerning = make(map[u64]f32, 128, store.allocator)
					}
					key := (u64(u32(r1)) << 32) | u64(u32(r2))
					slot.kerning[key] = f32(kern) * scale
				}
			}
		}
	}

	return {index = idx, generation = gen}, true
}

// Load a TrueType/OpenType (.ttf / .otf) font file from disk, bake its glyphs into a GPU
// atlas at desc.pixel_height with kerning, and return a Font_Handle owned by host.
// Release with destroy_font (or release_world_assets for .World-scoped fonts).
load_truetype_font :: proc(
	host: ^Host,
	path: string,
	desc: Truetype_Font_Desc = {},
) -> (
	Font_Handle,
	bool,
) {
	raw_bytes, read_err := os.read_entire_file(path, context.temp_allocator)
	if read_err != nil || len(raw_bytes) == 0 {
		fmt.eprintf("Could not read TrueType font file '%s'.\n", path)
		return {}, false
	}
	return load_truetype_font_bytes(host, raw_bytes, desc)
}

// Destroy a user-loaded bitmap font and release its texture. Cannot destroy the built-in default font.
destroy_font :: proc(host: ^Host, handle: Font_Handle) -> bool {
	slot := font_resolve(&host.fonts, handle)
	if slot == nil || slot.internal {
		return false
	}
	destroy_font_slot(&host.fonts, host, handle.index)
	return true
}

// Return whether handle refers to a currently live bitmap font on host.
font_valid :: proc(host: ^Host, handle: Font_Handle) -> bool {
	return font_resolve(&host.fonts, handle) != nil
}

// Query texture, line metrics, glyph count, and scope of a live bitmap font.
font_info :: proc(host: ^Host, handle: Font_Handle) -> (Font_Info, bool) {
	slot := font_resolve(&host.fonts, handle)
	if slot == nil {
		return {}, false
	}

	return {
		texture     = slot.texture,
		line_height = slot.line_height,
		baseline    = slot.baseline,
		glyph_count = slot.glyph_count,
		scope       = slot.scope,
	}, true
}

// Look up glyph metrics for r in slot, falling back to '?' or a blank default advance.
font_lookup_glyph :: proc(slot: ^Font_Slot, r: rune) -> Glyph_Metrics {
	if r >= 0 && r < 128 {
		if g := slot.ascii_glyphs[int(r)]; g.valid {
			return g
		}
	} else if slot.extra_glyphs != nil {
		if g, ok := slot.extra_glyphs[r]; ok && g.valid {
			return g
		}
	}

	if q := slot.ascii_glyphs['?']; q.valid {
		return q
	}
	return {advance = slot.default_advance, valid = true}
}

// Return the unscaled kerning adjustment between consecutive runes prev_r and cur_r.
font_kern_advance :: proc(slot: ^Font_Slot, prev_r, cur_r: rune) -> f32 {
	if slot.kerning == nil {
		return 0
	}
	key := (u64(u32(prev_r)) << 32) | u64(u32(cur_r))
	return slot.kerning[key]
}

// Measure the unscaled width of a single line (no newline characters) in slot.
font_measure_line_unscaled :: proc(slot: ^Font_Slot, line: string) -> f32 {
	width: f32 = 0
	count := 0
	prev_r: rune
	for r in line {
		if r == '\r' {
			continue
		}
		if count > 0 {
			width += slot.letter_spacing + font_kern_advance(slot, prev_r, r)
		}
		g := font_lookup_glyph(slot, r)
		width += g.advance
		prev_r = r
		count += 1
	}
	return width
}

// Measure the bounding box {width, height} of text rendered with font at scale and line_spacing.
// Handles multi-line '\n' strings accurately; returns {0, 0} if font is invalid or text is empty.
measure_text :: proc(
	host: ^Host,
	font: Font_Handle,
	text: string,
	scale: f32 = 1.0,
	line_spacing: f32 = 0.0,
) -> [2]f32 {
	slot := font_resolve(&host.fonts, font)
	if slot == nil || len(text) == 0 {
		return {}
	}

	s := scale if scale > 0 else f32(1.0)
	max_w: f32 = 0
	lines := 0
	rest := text
	for {
		line: string
		has_more := false
		if nl := strings.index_byte(rest, '\n'); nl >= 0 {
			line = rest[:nl]
			rest = rest[nl + 1:]
			has_more = true
		} else {
			line = rest
		}

		lw := font_measure_line_unscaled(slot, line)
		if lw > max_w {
			max_w = lw
		}
		lines += 1
		if !has_more {
			break
		}
	}

	total_h := f32(lines) * slot.line_height + f32(max(lines - 1, 0)) * line_spacing
	return {max_w * s, total_h * s}
}

// Internal helper to submit all glyphs of text in a single color pass through draw_sprite.
draw_text_pass :: proc(
	draw: ^Draw,
	slot: ^Font_Slot,
	position: [2]f32,
	text: string,
	scale: f32,
	color: Color,
	align: Text_Align,
	line_spacing: f32,
) -> bool {
	pass := draw_current_pass(draw)
	snap := pass != nil && (pass.kind == .Screen || pass.snap_pixel)
	step_y := (slot.line_height + line_spacing) * scale

	line_idx := 0
	rest := text
	for {
		line: string
		has_more := false
		if nl := strings.index_byte(rest, '\n'); nl >= 0 {
			line = rest[:nl]
			rest = rest[nl + 1:]
			has_more = true
		} else {
			line = rest
		}

		pen_x := position[0]
		if align != .Left {
			lw := font_measure_line_unscaled(slot, line) * scale
			if align == .Center {
				pen_x -= lw * 0.5
			} else if align == .Right {
				pen_x -= lw
			}
		}
		y_up := pass.use_camera
		pen_y := (position[1] - f32(line_idx) * step_y) if y_up else (position[1] + f32(line_idx) * step_y)

		if snap {
			pen_x = math.round(pen_x)
			pen_y = math.round(pen_y)
		}

		glyph_scale := slot.glyph_scale if slot.glyph_scale > 0 else f32(1.0)
		sprite_scale := scale * glyph_scale
		glyph_idx := 0
		prev_r: rune
		for r in line {
			if r == '\r' {
				continue
			}
			if glyph_idx > 0 {
				pen_x += (slot.letter_spacing + font_kern_advance(slot, prev_r, r)) * scale
			}
			g := font_lookup_glyph(slot, r)

			if g.source.w > 0 && g.source.h > 0 {
				gx := pen_x + g.x_offset * scale
				gy := (pen_y - g.y_offset * scale - g.source.h * sprite_scale) if y_up else (pen_y + g.y_offset * scale)
				if !draw_sprite(
					draw,
					{
						region = {
							texture = slot.texture,
							source  = g.source,
							pivot   = {0, 0},
						},
						transform = {
							position = {gx, gy},
							scale    = {sprite_scale, sprite_scale},
						},
						tint   = color,
						filter = slot.filter,
					},
				) {
					return false
				}
			}

			pen_x += g.advance * scale
			prev_r = r
			glyph_idx += 1
		}

		line_idx += 1
		if !has_more {
			break
		}
	}

	return true
}

// Draw bitmap text inside any active World, Screen, or Target render pass using font.
// All glyphs submit as batched sprites sharing font's texture. Supports alignment,
// multi-line '\n' text, scaling, and optional crisp drop shadows.
draw_text :: proc(
	draw: ^Draw,
	font: Font_Handle,
	position: [2]f32,
	text: string,
	desc: Text_Draw_Desc = {},
) -> bool {
	if draw_current_pass(draw) == nil {
		fmt.eprintln("draw_text called without an active render pass.")
		return false
	}

	slot := font_resolve(&draw.host.fonts, font)
	if slot == nil {
		fmt.eprintln("draw_text called with an invalid Font_Handle.")
		return false
	}
	if len(text) == 0 {
		return true
	}

	scale := desc.scale if desc.scale > 0 else f32(1.0)
	color := desc.color
	if color == {} {
		color = WHITE
	}

	if shadow, has_shadow := desc.shadow_color.?; has_shadow {
		off := desc.shadow_offset
		if off == {} {
			off = {1, 1}
		}
		pass := draw_current_pass(draw)
		shadow_delta := [2]f32{off[0] * scale, (-off[1] * scale) if (pass != nil && pass.use_camera) else (off[1] * scale)}
		if !draw_text_pass(
			draw,
			slot,
			position + shadow_delta,
			text,
			scale,
			shadow,
			desc.align,
			desc.line_spacing,
		) {
			return false
		}
	}

	return draw_text_pass(draw, slot, position, text, scale, color, desc.align, desc.line_spacing)
}
