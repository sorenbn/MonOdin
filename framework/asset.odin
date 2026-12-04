package framework

import "core:fmt"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strings"
import sdl "vendor:sdl3"

DEFAULT_ASSET_POLL_NS :: u64(50_000_000)      // 50 ms file poll interval.
DEFAULT_ASSET_DEBOUNCE_NS :: u64(75_000_000)  // 75 ms save debounce window.
MAX_ASSET_LOCK_RETRIES :: 12

// Options for loading a standalone PNG texture from disk.
Texture_Load_Desc :: struct {
	scope:  Asset_Scope,    // Defaults to .Application.
	filter: Texture_Filter, // Defaults to .Default (host default).
	blend:  Blend_Mode,     // Defaults to .Alpha.
	watch:  bool,           // Enable live reload polling when true.
}

// Options for loading a transactional sprite atlas (.atlas + PNG).
Atlas_Load_Desc :: struct {
	scope: Asset_Scope, // Defaults to .Application.
	watch: bool,        // Enable live transactional reload polling when true.
}

Atlas_Info :: struct {
	texture:      Texture_Handle,
	width:        i32,
	height:       i32,
	region_count: int,
	clip_count:   int,
	scope:        Asset_Scope,
	revision:     u32,
	watching:     bool,
}

Watched_Texture :: struct {
	handle:         Texture_Handle,
	path:           string,
	scope:          Asset_Scope,
	stamp:          File_Stamp,
	dirty:          bool,
	dirty_since_ns: u64,
	retry_count:    int,
	last_error:     string,
	watch:          bool,
}

Atlas_Region_Entry :: struct {
	name:  string,
	rect:  Rect,
	pivot: [2]f32,
}

Atlas_Clip_Entry :: struct {
	name:    string,
	looping: bool,
	frames:  [dynamic]Animation_Frame,
}

Atlas_Slot :: struct {
	texture:        Texture_Handle,
	atlas_path:     string,
	texture_path:   string,
	scope:          Asset_Scope,
	atlas_stamp:    File_Stamp,
	texture_stamp:  File_Stamp,
	regions:        [dynamic]Atlas_Region_Entry,
	clips:          [dynamic]Atlas_Clip_Entry,
	dirty:          bool,
	dirty_since_ns: u64,
	retry_count:    int,
	last_error:     string,
	watch:          bool,
	generation:     u32,
	revision:       u32,
	alive:          bool,
}

Asset_Store :: struct {
	allocator:        mem.Allocator,
	watched_textures: [dynamic]Watched_Texture,
	atlases:          [dynamic]Atlas_Slot,
	atlas_free:       [dynamic]u32,
	debounce_ns:      u64,
	poll_interval:    u64,
	last_poll_ns:     u64,
	reload_count:     u64,
}

// Initialize store using allocator and optional debounce_ms (0 selects 75 ms).
asset_store_init :: proc(store: ^Asset_Store, debounce_ms: int, allocator: mem.Allocator) {
	store.allocator = allocator
	store.watched_textures.allocator = allocator
	store.atlases.allocator = allocator
	store.atlas_free.allocator = allocator
	store.debounce_ns = u64(debounce_ms) * 1_000_000 if debounce_ms > 0 else DEFAULT_ASSET_DEBOUNCE_NS
	store.poll_interval = min(DEFAULT_ASSET_POLL_NS, store.debounce_ns)
}

// Release all metadata strings and arrays owned by store.
// Must run before texture_store_destroy on shutdown.
asset_store_destroy :: proc(store: ^Asset_Store, host: ^Host) {
	when ODIN_DEBUG {
		leaked_atlases := 0
		for a in store.atlases {
			if a.alive {
				leaked_atlases += 1
			}
		}
		if leaked_atlases > 0 {
			fmt.eprintf("Asset_Store shutdown cleaned up %d unreleased atlas(es).\n", leaked_atlases)
		}
	}

	for &slot, idx in store.atlases {
		if slot.alive {
			handle := Atlas_Handle{index = u32(idx), generation = slot.generation}
			_ = destroy_atlas_internal(host, handle, &slot)
		}
	}

	for &wt in store.watched_textures {
		delete(wt.path, store.allocator)
		delete(wt.last_error, store.allocator)
	}
	delete(store.watched_textures)
	delete(store.atlas_free)
	delete(store.atlases)
	store^ = {}
}

// Decode a PNG file from disk into a new static RGBA32 SDL_Texture without extra
// C libraries (using Win32 sharing-tolerant read + SDL 3.4's built-in SDL_LoadPNG_IO).
// Returns sharing_locked = true when the file is transiently locked or empty mid-save.
decode_png_to_sdl_texture :: proc(
	renderer: ^sdl.Renderer,
	path: string,
	allocator: mem.Allocator,
) -> (
	tex: ^sdl.Texture,
	width, height: i32,
	sharing_locked: bool,
	err_msg: string,
	ok: bool,
) {
	bytes, locked, read_ok := read_file_tolerant(path, context.temp_allocator)
	if locked {
		return nil, 0, 0, true, "", false
	}
	if !read_ok {
		return nil, 0, 0, false, fmt.aprintf("Could not read PNG file '%s'.", path, allocator = allocator), false
	}
	if len(bytes) == 0 {
		// Editors performing non-atomic truncate-then-write briefly leave a 0-byte file.
		return nil, 0, 0, true, "", false
	}

	io := sdl.IOFromConstMem(raw_data(bytes), uint(len(bytes)))
	if io == nil {
		return nil, 0, 0, false, fmt.aprintf("SDL_IOFromConstMem failed for '%s': %s", path, sdl.GetError(), allocator = allocator), false
	}

	surface := sdl.LoadPNG_IO(io, true)
	if surface == nil {
		return nil, 0, 0, false, fmt.aprintf("Failed to decode PNG '%s': %s", path, sdl.GetError(), allocator = allocator), false
	}
	defer sdl.DestroySurface(surface)

	rgba := surface
	defer if rgba != surface && rgba != nil {
		sdl.DestroySurface(rgba)
	}
	if surface.format != .RGBA32 {
		rgba = sdl.ConvertSurface(surface, .RGBA32)
		if rgba == nil {
			return nil, 0, 0, false, fmt.aprintf("Failed to convert PNG '%s' to RGBA32: %s", path, sdl.GetError(), allocator = allocator), false
		}
	}

	w := i32(rgba.w)
	h := i32(rgba.h)
	if w < 1 || h < 1 {
		return nil, 0, 0, false, fmt.aprintf("PNG '%s' has invalid dimensions %dx%d.", path, w, h, allocator = allocator), false
	}

	created := sdl.CreateTexture(renderer, .RGBA32, .STATIC, w, h)
	if created == nil {
		return nil, 0, 0, false, fmt.aprintf("Failed to create GPU texture for '%s': %s", path, sdl.GetError(), allocator = allocator), false
	}

	if !sdl.UpdateTexture(created, nil, rgba.pixels, rgba.pitch) {
		sdl.DestroyTexture(created)
		return nil, 0, 0, false, fmt.aprintf("Failed to upload PNG '%s': %s", path, sdl.GetError(), allocator = allocator), false
	}

	return created, w, h, false, "", true
}

// Save an RGBA32 pixel buffer to disk as a PNG file using SDL 3.4's built-in SavePNG.
// Useful for generating fixture textures or screenshots without extra libraries.
save_png_rgba :: proc(path: string, width, height: i32, pixels: []Color) -> bool {
	if width < 1 || height < 1 || len(pixels) < int(width) * int(height) {
		fmt.eprintln("save_png_rgba requires positive dimensions and matching pixel buffer.")
		return false
	}

	surface := sdl.CreateSurfaceFrom(width, height, .RGBA32, raw_data(pixels), width * 4)
	if surface == nil {
		return sdl_check(false, "Create surface for PNG save")
	}
	defer sdl.DestroySurface(surface)

	cpath := fmt.ctprintf("%s", path)
	return sdl_check(sdl.SavePNG(surface, cpath), fmt.tprintf("Save PNG '%s'", path))
}

// Load a standalone PNG image from disk into a GPU texture owned by host.
// Uses SDL 3.4's built-in PNG decoder converted to RGBA32. When desc.watch is true,
// edits to path automatically replace the live GPU texture at top-of-frame while
// preserving the returned Texture_Handle and incrementing its revision.
load_texture_png :: proc(
	host: ^Host,
	path: string,
	desc: Texture_Load_Desc = {},
) -> (
	Texture_Handle,
	bool,
) {
	store := &host.textures
	assets := &host.assets

	clean_path, clean_err := filepath.clean(path, context.temp_allocator)
	if clean_err != nil || len(clean_path) == 0 {
		fmt.eprintf("Invalid texture path '%s'.\n", path)
		return {}, false
	}

	stamp: File_Stamp
	when LIVE_RELOAD_ENABLED {
		if desc.watch {
			stamp, _, _ = query_file_stamp(clean_path)
		}
	}
	sdl_tex, w, h, _, dec_err, dec_ok := decode_png_to_sdl_texture(
		store.renderer,
		clean_path,
		context.temp_allocator,
	)
	if !dec_ok {
		if len(dec_err) > 0 {
			fmt.eprintln(dec_err)
		} else {
			fmt.eprintf("Texture '%s' could not be read (locked or empty).\n", clean_path)
		}
		return {}, false
	}

	scale_mode := resolve_sdl_scale_mode(desc.filter, store.default_filter)
	blend_mode := resolve_sdl_blend_mode(desc.blend)
	if !sdl_check(sdl.SetTextureScaleMode(sdl_tex, scale_mode), "Set PNG texture filter") ||
	   !sdl_check(sdl.SetTextureBlendMode(sdl_tex, blend_mode), "Set PNG texture blend") {
		sdl.DestroyTexture(sdl_tex)
		return {}, false
	}

	handle, ok := texture_store_insert(
		store,
		sdl_tex,
		w,
		h,
		desc.filter,
		desc.blend,
		scale_mode,
		blend_mode,
		.Static,
		desc.scope,
	)
	if !ok {
		sdl.DestroyTexture(sdl_tex)
		return {}, false
	}

	when LIVE_RELOAD_ENABLED {
		if desc.watch {
			append(
				&assets.watched_textures,
				Watched_Texture{
					handle = handle,
					path   = strings.clone(clean_path, assets.allocator),
					scope  = desc.scope,
					stamp  = stamp,
					watch  = true,
				},
			)
		}
	} else {
		_ = assets
		_ = stamp
	}
	return handle, true
}

// Return the most recent reload diagnostic for a file-backed texture, or "" if healthy.
texture_last_error :: proc(host: ^Host, handle: Texture_Handle) -> string {
	for wt in host.assets.watched_textures {
		if wt.handle == handle {
			return wt.last_error
		}
	}

	return ""
}

// Remove any watched-texture record associated with handle when handle is destroyed.
asset_store_unwatch_texture :: proc(store: ^Asset_Store, handle: Texture_Handle) {
	for i := len(store.watched_textures) - 1; i >= 0; i -= 1 {
		if store.watched_textures[i].handle == handle {
			delete(store.watched_textures[i].path, store.allocator)
			delete(store.watched_textures[i].last_error, store.allocator)
			ordered_remove(&store.watched_textures, i)
		}
	}
}

// Return whether handle is the texture owned by a live Atlas_Slot.
asset_store_owns_atlas_texture :: proc(store: ^Asset_Store, handle: Texture_Handle) -> bool {
	for slot in store.atlases {
		if slot.alive && slot.texture == handle {
			return true
		}
	}

	return false
}

// Resolve handle to a live Atlas_Slot, or nil if invalid or destroyed.
atlas_store_resolve :: proc(store: ^Asset_Store, handle: Atlas_Handle) -> ^Atlas_Slot {
	if handle.generation == 0 || int(handle.index) >= len(store.atlases) {
		return nil
	}

	slot := &store.atlases[handle.index]
	if !slot.alive || slot.generation != handle.generation {
		return nil
	}

	return slot
}

// Resolve an atlas's relative texture path against the .atlas file's directory.
resolve_atlas_texture_path :: proc(
	atlas_path: string,
	tex_rel: string,
	allocator: mem.Allocator,
) -> (
	string,
	bool,
) {
	if os.is_absolute_path(tex_rel) {
		cleaned, err := filepath.clean(tex_rel, allocator)
		return cleaned, err == nil
	}

	atlas_dir := filepath.dir(atlas_path)
	joined, join_err := filepath.join({atlas_dir, tex_rel}, context.temp_allocator)
	if join_err != nil {
		return "", false
	}

	cleaned, clean_err := filepath.clean(joined, allocator)
	return cleaned, clean_err == nil
}

// Populate an Atlas_Slot's region and clip tables from parsed metadata.
atlas_slot_populate :: proc(
	slot: ^Atlas_Slot,
	handle: Atlas_Handle,
	parsed: ^Parsed_Atlas,
	allocator: mem.Allocator,
) {
	slot.regions.allocator = allocator
	slot.clips.allocator = allocator

	for r in parsed.regions {
		append(
			&slot.regions,
			Atlas_Region_Entry{
				name  = strings.clone(r.name, allocator),
				rect  = r.rect,
				pivot = r.pivot,
			},
		)
	}

	for c in parsed.clips {
		entry := Atlas_Clip_Entry {
			name    = strings.clone(c.name, allocator),
			looping = c.looping,
		}
		entry.frames.allocator = allocator
		for f in c.frames {
			reg_slot := u32(0)
			for r_entry, idx in slot.regions {
				if r_entry.name == f.region_name {
					reg_slot = u32(idx)
					break
				}
			}
			append(
				&entry.frames,
				Animation_Frame{
					region   = {atlas = handle, slot = reg_slot},
					duration = f.duration,
				},
			)
		}
		append(&slot.clips, entry)
	}
}

// Release all heap strings/slices owned by an Atlas_Slot (without touching its texture).
atlas_slot_release_metadata :: proc(slot: ^Atlas_Slot, allocator: mem.Allocator) {
	delete(slot.atlas_path, allocator)
	delete(slot.texture_path, allocator)
	delete(slot.last_error, allocator)
	for r in slot.regions {
		delete(r.name, allocator)
	}
	delete(slot.regions)
	for &c in slot.clips {
		delete(c.name, allocator)
		delete(c.frames)
	}
	delete(slot.clips)

	slot.atlas_path = ""
	slot.texture_path = ""
	slot.last_error = ""
	slot.regions = {}
	slot.clips = {}
}

// Load a sprite atlas (.atlas metadata + referenced PNG texture) as one validated
// resource group owned by host. Release with destroy_atlas (or release_world_assets
// when desc.scope == .World).
load_atlas :: proc(
	host: ^Host,
	path: string,
	desc: Atlas_Load_Desc = {},
) -> (
	Atlas_Handle,
	bool,
) {
	assets := &host.assets
	tex_store := &host.textures

	clean_atlas, clean_err := filepath.clean(path, context.temp_allocator)
	if clean_err != nil || len(clean_atlas) == 0 {
		fmt.eprintf("Invalid atlas path '%s'.\n", path)
		return {}, false
	}

	atlas_stamp: File_Stamp
	when LIVE_RELOAD_ENABLED {
		if desc.watch {
			atlas_stamp, _, _ = query_file_stamp(clean_atlas)
		}
	}
	atlas_bytes, _, read_ok := read_file_tolerant(clean_atlas, context.temp_allocator)
	if !read_ok || len(atlas_bytes) == 0 {
		fmt.eprintf("Could not read atlas metadata '%s'.\n", clean_atlas)
		return {}, false
	}

	parsed, parse_err, parse_ok := parse_atlas_text(clean_atlas, string(atlas_bytes), context.temp_allocator)
	defer parsed_atlas_destroy(&parsed)
	if !parse_ok {
		fmt.eprintln(parse_err)
		return {}, false
	}

	tex_path, path_ok := resolve_atlas_texture_path(clean_atlas, parsed.texture_path, context.temp_allocator)
	if !path_ok {
		fmt.eprintf("Could not resolve atlas texture path '%s'.\n", parsed.texture_path)
		return {}, false
	}

	tex_stamp: File_Stamp
	when LIVE_RELOAD_ENABLED {
		if desc.watch {
			tex_stamp, _, _ = query_file_stamp(tex_path)
		}
	}
	sdl_tex, tex_w, tex_h, _, dec_err, dec_ok := decode_png_to_sdl_texture(
		tex_store.renderer,
		tex_path,
		context.temp_allocator,
	)
	if !dec_ok {
		if len(dec_err) > 0 {
			fmt.eprintln(dec_err)
		} else {
			fmt.eprintf("Atlas texture '%s' could not be read.\n", tex_path)
		}
		return {}, false
	}

	bounds_err, bounds_ok := validate_atlas_bounds(clean_atlas, &parsed, tex_w, tex_h, context.temp_allocator)
	if !bounds_ok {
		sdl.DestroyTexture(sdl_tex)
		fmt.eprintln(bounds_err)
		return {}, false
	}

	scale_mode := resolve_sdl_scale_mode(parsed.filter, tex_store.default_filter)
	blend_mode := resolve_sdl_blend_mode(parsed.blend)
	if !sdl_check(sdl.SetTextureScaleMode(sdl_tex, scale_mode), "Set atlas texture filter") ||
	   !sdl_check(sdl.SetTextureBlendMode(sdl_tex, blend_mode), "Set atlas texture blend") {
		sdl.DestroyTexture(sdl_tex)
		return {}, false
	}

	tex_handle, tex_ok := texture_store_insert(
		tex_store,
		sdl_tex,
		tex_w,
		tex_h,
		parsed.filter,
		parsed.blend,
		scale_mode,
		blend_mode,
		.Static,
		desc.scope,
	)
	if !tex_ok {
		sdl.DestroyTexture(sdl_tex)
		return {}, false
	}

	index: u32
	gen: u32 = 1
	if len(assets.atlas_free) > 0 {
		index = pop(&assets.atlas_free)
		gen = assets.atlases[index].generation
		if gen == 0 {
			gen = 1
		}
		assets.atlases[index] = {}
	} else {
		index = u32(len(assets.atlases))
		append(&assets.atlases, Atlas_Slot{})
	}

	handle := Atlas_Handle{index = index, generation = gen}
	slot := &assets.atlases[index]
	slot^ = {
		texture       = tex_handle,
		atlas_path    = strings.clone(clean_atlas, assets.allocator),
		texture_path  = strings.clone(tex_path, assets.allocator),
		scope         = desc.scope,
		atlas_stamp   = atlas_stamp,
		texture_stamp = tex_stamp,
		watch         = desc.watch when LIVE_RELOAD_ENABLED else false,
		generation    = gen,
		revision      = 1,
		alive         = true,
	}
	atlas_slot_populate(slot, handle, &parsed, assets.allocator)
	return handle, true
}

// Internal helper destroying an atlas slot and its owned texture.
destroy_atlas_internal :: proc(host: ^Host, handle: Atlas_Handle, slot: ^Atlas_Slot) -> bool {
	assets := &host.assets
	tex_handle := slot.texture

	if material_store_references_texture(&host.materials, tex_handle) {
		fmt.eprintf("Cannot destroy atlas '%s' while a live material still references its texture.\n", slot.atlas_path)
		return false
	}

	// Mark slot not alive before destroying its texture so destroy_texture allows it.
	slot.alive = false
	slot.texture = {}
	_ = destroy_texture(host, tex_handle)

	atlas_slot_release_metadata(slot, assets.allocator)
	slot.generation += 1
	if slot.generation == 0 {
		slot.generation = 1
	}
	append(&assets.atlas_free, handle.index)
	return true
}

// Destroy an atlas and its owned PNG texture, invalidating its Atlas_Handle and
// any Region_Handle or Clip_Handle derived from it. Call outside an active draw.
destroy_atlas :: proc(host: ^Host, handle: Atlas_Handle) -> bool {
	if host.draw_active {
		fmt.eprintln("Cannot destroy an atlas while draw is active.")
		return false
	}

	slot := atlas_store_resolve(&host.assets, handle)
	if slot == nil {
		return false
	}

	return destroy_atlas_internal(host, handle, slot)
}

// Return metadata (texture handle, dimensions, region/clip counts, scope, revision)
// for a live Atlas_Handle. Second result is false if stale or invalid.
atlas_info :: proc(host: ^Host, handle: Atlas_Handle) -> (Atlas_Info, bool) {
	slot := atlas_store_resolve(&host.assets, handle)
	if slot == nil {
		return {}, false
	}

	tex, ok := texture_info(host, slot.texture)
	if !ok {
		return {}, false
	}

	return {
		texture      = slot.texture,
		width        = tex.width,
		height       = tex.height,
		region_count = len(slot.regions),
		clip_count   = len(slot.clips),
		scope        = slot.scope,
		revision     = slot.revision,
		watching     = slot.watch,
	}, true
}

// Return the most recent reload diagnostic for an atlas, or "" when healthy.
atlas_last_error :: proc(host: ^Host, handle: Atlas_Handle) -> string {
	slot := atlas_store_resolve(&host.assets, handle)
	if slot == nil {
		return ""
	}

	return slot.last_error
}

// Look up a named sprite region inside atlas and return a stable Region_Handle
// that survives compatible live atlas repacks. Second result is false if not found.
atlas_find_region :: proc(
	host: ^Host,
	atlas: Atlas_Handle,
	name: string,
) -> (
	Region_Handle,
	bool,
) {
	slot := atlas_store_resolve(&host.assets, atlas)
	if slot == nil {
		return {}, false
	}

	for r, idx in slot.regions {
		if r.name == name {
			return {atlas = atlas, slot = u32(idx)}, true
		}
	}

	return {}, false
}

// Resolve a stable Region_Handle to its current live Sprite_Region in O(1) time.
// Returns false if the owning atlas was destroyed or the handle is invalid.
atlas_region_sprite :: proc(host: ^Host, region: Region_Handle) -> (Sprite_Region, bool) {
	slot := atlas_store_resolve(&host.assets, region.atlas)
	if slot == nil || int(region.slot) >= len(slot.regions) {
		return {}, false
	}

	entry := slot.regions[region.slot]
	return {
		texture = slot.texture,
		source  = entry.rect,
		pivot   = entry.pivot,
	}, true
}

// Look up a named animation clip inside atlas and return a stable Clip_Handle
// that survives compatible live atlas reloads. Second result is false if not found.
atlas_find_clip :: proc(
	host: ^Host,
	atlas: Atlas_Handle,
	name: string,
) -> (
	Clip_Handle,
	bool,
) {
	slot := atlas_store_resolve(&host.assets, atlas)
	if slot == nil {
		return {}, false
	}

	for c, idx in slot.clips {
		if c.name == name {
			return {atlas = atlas, slot = u32(idx)}, true
		}
	}

	return {}, false
}

// Advance player explicitly by dt seconds using the live clip frames stored in host.
// Safe across live atlas reloads (including clip length edits).
advance_animation :: proc(
	host: ^Host,
	player: ^Animation_Player,
	dt: f32,
) -> Animation_Event {
	slot := atlas_store_resolve(&host.assets, player.clip.atlas)
	if slot == nil || int(player.clip.slot) >= len(slot.clips) {
		return {}
	}

	clip := &slot.clips[player.clip.slot]
	return advance_animation_frames(player, clip.frames[:], clip.looping, dt)
}

// Resolve the Sprite_Region for player's current animation frame in O(1) time.
animation_current_region :: proc(host: ^Host, player: Animation_Player) -> (Sprite_Region, bool) {
	slot := atlas_store_resolve(&host.assets, player.clip.atlas)
	if slot == nil || int(player.clip.slot) >= len(slot.clips) {
		return {}, false
	}

	clip := &slot.clips[player.clip.slot]
	if len(clip.frames) == 0 {
		return {}, false
	}

	frame_idx := clamp(player.frame_index, 0, len(clip.frames) - 1)
	return atlas_region_sprite(host, clip.frames[frame_idx].region)
}

// Destroy all .World-scoped audio, fonts, atlases, and textures owned by host while keeping all
// .Application-scoped assets intact. Call before reset_world_memory during a world reset.
release_world_assets :: proc(host: ^Host) {
	if host.draw_active {
		fmt.eprintln("Cannot release world assets while draw is active.")
		return
	}

	audio_release_world_sounds(&host.audio)
	font_release_world_fonts(&host.fonts, host)

	assets := &host.assets
	for &slot, idx in assets.atlases {
		if slot.alive && slot.scope == .World {
			handle := Atlas_Handle{index = u32(idx), generation = slot.generation}
			_ = destroy_atlas_internal(host, handle, &slot)
		}
	}

	tex_store := &host.textures
	for idx in 0 ..< len(tex_store.slots) {
		slot := &tex_store.slots[idx]
		if !slot.alive || slot.scope != .World || texture_store_is_builtin(tex_store, u32(idx)) {
			continue
		}
		handle := Texture_Handle{index = u32(idx), generation = slot.generation}
		_ = destroy_texture(host, handle)
	}
}

// Mark all watched standalone textures and atlases dirty so they reload on the next
// top-of-frame reload pass without waiting for file modification polling.
// No-op when LIVE_RELOAD_ENABLED is false (default in Release builds).
reload_assets_now :: proc(host: ^Host) {
	when LIVE_RELOAD_ENABLED {
		for &wt in host.assets.watched_textures {
			if wt.watch {
				wt.dirty = true
				wt.dirty_since_ns = 0
				wt.retry_count = 0
			}
		}
		for &slot in host.assets.atlases {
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

// Replace a watched standalone texture's last_error string cleanly.
watched_texture_set_error :: proc(store: ^Asset_Store, wt: ^Watched_Texture, msg: string) {
	delete(wt.last_error, store.allocator)
	wt.last_error = strings.clone(msg, store.allocator) if len(msg) > 0 else ""
}

// Replace an Atlas_Slot's last_error string cleanly.
atlas_set_error :: proc(store: ^Asset_Store, slot: ^Atlas_Slot, msg: string) {
	delete(slot.last_error, store.allocator)
	slot.last_error = strings.clone(msg, store.allocator) if len(msg) > 0 else ""
}

// Execute a single-texture live reload candidate -> validate -> replace transaction.
reload_watched_texture :: proc(host: ^Host, wt: ^Watched_Texture, now_ns: u64) {
	assets := &host.assets
	slot := texture_store_resolve(&host.textures, wt.handle)
	if slot == nil {
		wt.dirty = false
		return
	}

	stamp, stamp_locked, exists := query_file_stamp(wt.path)
	if stamp_locked || !exists {
		if wt.retry_count < MAX_ASSET_LOCK_RETRIES {
			wt.retry_count += 1
			wt.dirty_since_ns = now_ns
			return
		}
		err := fmt.tprintf("Texture '%s' unavailable during reload (locked or missing).", wt.path)
		watched_texture_set_error(assets, wt, err)
		fmt.eprintln(err)
		wt.dirty = false
		return
	}

	candidate_tex, w, h, read_locked, dec_err, dec_ok := decode_png_to_sdl_texture(
		host.textures.renderer,
		wt.path,
		context.temp_allocator,
	)
	if read_locked {
		if wt.retry_count < MAX_ASSET_LOCK_RETRIES {
			wt.retry_count += 1
			wt.dirty_since_ns = now_ns
			return
		}
		err := fmt.tprintf("Texture '%s' remained locked after %d retries.", wt.path, MAX_ASSET_LOCK_RETRIES)
		watched_texture_set_error(assets, wt, err)
		fmt.eprintln(err)
		wt.dirty = false
		return
	}

	if !dec_ok {
		// Transient partial write during non-atomic editor save: retry briefly before reporting.
		if wt.retry_count < 3 {
			wt.retry_count += 1
			wt.dirty_since_ns = now_ns
			return
		}
		watched_texture_set_error(assets, wt, dec_err)
		fmt.eprintf("Texture reload failed (keeping revision %d): %s\n", slot.revision, dec_err)
		wt.stamp = stamp
		wt.dirty = false
		return
	}

	if !texture_store_replace_live(host, wt.handle, candidate_tex, w, h, slot.filter, slot.blend) {
		sdl.DestroyTexture(candidate_tex)
		err := fmt.tprintf("Failed to install reloaded texture '%s'; keeping previous version.", wt.path)
		watched_texture_set_error(assets, wt, err)
		fmt.eprintln(err)
		wt.dirty = false
		return
	}

	wt.stamp = stamp
	wt.dirty = false
	wt.retry_count = 0
	watched_texture_set_error(assets, wt, "")
	assets.reload_count += 1
	fmt.printf("Reloaded texture '%s' (revision %d).\n", wt.path, slot.revision)
}

// Execute an atomic transactional reload for one atlas (.atlas metadata + PNG texture).
// Validates syntax, PNG decoding, bounds, and live region/clip name preservation before
// committing both texture and metadata together; any failure leaves live assets untouched.
reload_atlas_transaction :: proc(
	host: ^Host,
	handle: Atlas_Handle,
	slot: ^Atlas_Slot,
	now_ns: u64,
) {
	assets := &host.assets
	alloc := assets.allocator

	atlas_stamp, atlas_locked, atlas_exists := query_file_stamp(slot.atlas_path)
	if atlas_locked || !atlas_exists {
		if slot.retry_count < MAX_ASSET_LOCK_RETRIES {
			slot.retry_count += 1
			slot.dirty_since_ns = now_ns
			return
		}
		err := fmt.tprintf("Atlas '%s' unavailable during reload (locked or missing).", slot.atlas_path)
		atlas_set_error(assets, slot, err)
		fmt.eprintln(err)
		slot.dirty = false
		return
	}

	atlas_bytes, read_locked, read_ok := read_file_tolerant(slot.atlas_path, context.temp_allocator)
	if read_locked || (read_ok && len(atlas_bytes) == 0) {
		if slot.retry_count < MAX_ASSET_LOCK_RETRIES {
			slot.retry_count += 1
			slot.dirty_since_ns = now_ns
			return
		}
		err := fmt.tprintf("Atlas '%s' remained locked or empty during reload.", slot.atlas_path)
		atlas_set_error(assets, slot, err)
		fmt.eprintln(err)
		slot.dirty = false
		return
	}
	if !read_ok {
		err := fmt.tprintf("Could not read atlas '%s' during reload.", slot.atlas_path)
		atlas_set_error(assets, slot, err)
		fmt.eprintln(err)
		slot.dirty = false
		return
	}

	parsed, parse_err, parse_ok := parse_atlas_text(slot.atlas_path, string(atlas_bytes), context.temp_allocator)
	defer parsed_atlas_destroy(&parsed)
	if !parse_ok {
		atlas_set_error(assets, slot, parse_err)
		fmt.eprintf("Atlas reload failed (keeping revision %d): %s\n", slot.revision, parse_err)
		slot.atlas_stamp = atlas_stamp
		slot.dirty = false
		return
	}

	// Dependency check: preserve every existing live region name and clip name so
	// handles held by game code never dangle or silently point at the wrong sprite.
	for live_region in slot.regions {
		still_exists := false
		for cand in parsed.regions {
			if cand.name == live_region.name {
				still_exists = true
				break
			}
		}
		if !still_exists {
			err := fmt.tprintf(
				"%s: reload removed live region '%s'; keeping previous atlas.",
				slot.atlas_path,
				live_region.name,
			)
			atlas_set_error(assets, slot, err)
			fmt.eprintln(err)
			slot.atlas_stamp = atlas_stamp
			slot.dirty = false
			return
		}
	}

	for live_clip in slot.clips {
		still_exists := false
		for cand in parsed.clips {
			if cand.name == live_clip.name {
				still_exists = true
				break
			}
		}
		if !still_exists {
			err := fmt.tprintf(
				"%s: reload removed live animation clip '%s'; keeping previous atlas.",
				slot.atlas_path,
				live_clip.name,
			)
			atlas_set_error(assets, slot, err)
			fmt.eprintln(err)
			slot.atlas_stamp = atlas_stamp
			slot.dirty = false
			return
		}
	}

	cand_tex_path, path_ok := resolve_atlas_texture_path(slot.atlas_path, parsed.texture_path, context.temp_allocator)
	if !path_ok {
		err := fmt.tprintf("%s: invalid texture path '%s'.", slot.atlas_path, parsed.texture_path)
		atlas_set_error(assets, slot, err)
		fmt.eprintln(err)
		slot.atlas_stamp = atlas_stamp
		slot.dirty = false
		return
	}

	tex_stamp, tex_locked, tex_exists := query_file_stamp(cand_tex_path)
	if tex_locked || !tex_exists {
		if slot.retry_count < MAX_ASSET_LOCK_RETRIES {
			slot.retry_count += 1
			slot.dirty_since_ns = now_ns
			return
		}
		err := fmt.tprintf("Atlas texture '%s' unavailable during reload.", cand_tex_path)
		atlas_set_error(assets, slot, err)
		fmt.eprintln(err)
		slot.dirty = false
		return
	}

	cand_tex, cand_w, cand_h, png_locked, dec_err, dec_ok := decode_png_to_sdl_texture(
		host.textures.renderer,
		cand_tex_path,
		context.temp_allocator,
	)
	if png_locked {
		if slot.retry_count < MAX_ASSET_LOCK_RETRIES {
			slot.retry_count += 1
			slot.dirty_since_ns = now_ns
			return
		}
		err := fmt.tprintf("Atlas texture '%s' remained locked after %d retries.", cand_tex_path, MAX_ASSET_LOCK_RETRIES)
		atlas_set_error(assets, slot, err)
		fmt.eprintln(err)
		slot.dirty = false
		return
	}
	if !dec_ok {
		if slot.retry_count < 3 {
			slot.retry_count += 1
			slot.dirty_since_ns = now_ns
			return
		}
		atlas_set_error(assets, slot, dec_err)
		fmt.eprintf("Atlas reload failed (keeping revision %d): %s\n", slot.revision, dec_err)
		slot.atlas_stamp = atlas_stamp
		slot.texture_stamp = tex_stamp
		slot.dirty = false
		return
	}

	bounds_err, bounds_ok := validate_atlas_bounds(slot.atlas_path, &parsed, cand_w, cand_h, context.temp_allocator)
	if !bounds_ok {
		sdl.DestroyTexture(cand_tex)
		atlas_set_error(assets, slot, bounds_err)
		fmt.eprintf("Atlas reload failed (keeping revision %d): %s\n", slot.revision, bounds_err)
		slot.atlas_stamp = atlas_stamp
		slot.texture_stamp = tex_stamp
		slot.dirty = false
		return
	}

	// Commit texture replacement first; if it fails, metadata remains untouched.
	if !texture_store_replace_live(host, slot.texture, cand_tex, cand_w, cand_h, parsed.filter, parsed.blend) {
		sdl.DestroyTexture(cand_tex)
		err := fmt.tprintf("Atlas '%s': failed to install candidate GPU texture.", slot.atlas_path)
		atlas_set_error(assets, slot, err)
		fmt.eprintln(err)
		slot.dirty = false
		return
	}

	// Update existing region slots in place by name so Region_Handles stay stable,
	// and append any newly introduced regions.
	for cand in parsed.regions {
		updated := false
		for &existing in slot.regions {
			if existing.name == cand.name {
				existing.rect = cand.rect
				existing.pivot = cand.pivot
				updated = true
				break
			}
		}
		if !updated {
			append(
				&slot.regions,
				Atlas_Region_Entry{
					name  = strings.clone(cand.name, alloc),
					rect  = cand.rect,
					pivot = cand.pivot,
				},
			)
		}
	}

	// Update existing clip slots in place by name so Clip_Handles stay stable,
	// and append any newly introduced clips.
	for cand in parsed.clips {
		target_idx := -1
		for existing, idx in slot.clips {
			if existing.name == cand.name {
				target_idx = idx
				break
			}
		}
		if target_idx < 0 {
			entry := Atlas_Clip_Entry {
				name    = strings.clone(cand.name, alloc),
				looping = cand.looping,
			}
			entry.frames.allocator = alloc
			append(&slot.clips, entry)
			target_idx = len(slot.clips) - 1
		}

		clip_entry := &slot.clips[target_idx]
		clip_entry.looping = cand.looping
		clear(&clip_entry.frames)
		for f in cand.frames {
			reg_slot := u32(0)
			for r_entry, idx in slot.regions {
				if r_entry.name == f.region_name {
					reg_slot = u32(idx)
					break
				}
			}
			append(
				&clip_entry.frames,
				Animation_Frame{
					region   = {atlas = handle, slot = reg_slot},
					duration = f.duration,
				},
			)
		}
	}

	delete(slot.texture_path, alloc)
	slot.texture_path = strings.clone(cand_tex_path, alloc)
	slot.atlas_stamp = atlas_stamp
	slot.texture_stamp = tex_stamp
	slot.dirty = false
	slot.retry_count = 0
	slot.revision += 1
	atlas_set_error(assets, slot, "")
	assets.reload_count += 1
	fmt.printf("Reloaded atlas '%s' (revision %d, %dx%d).\n", slot.atlas_path, slot.revision, cand_w, cand_h)
}

// Top-of-frame main-thread service: poll watched textures and atlases with debouncing
// and apply validated transactional reloads strictly before platform_prepare_draw.
asset_store_poll_reloads :: proc(host: ^Host, now_ns: u64) {
	assets := &host.assets
	poll_due := assets.last_poll_ns == 0 || (now_ns - assets.last_poll_ns) >= assets.poll_interval
	if poll_due {
		assets.last_poll_ns = now_ns
	}

	for &wt in assets.watched_textures {
		if !wt.watch {
			continue
		}

		if poll_due {
			stamp, locked, exists := query_file_stamp(wt.path)
			if locked {
				wt.dirty = true
				if wt.dirty_since_ns != 0 {
					wt.dirty_since_ns = now_ns
				}
			} else if exists && stamp != wt.stamp {
				wt.stamp = stamp
				wt.dirty = true
				if wt.dirty_since_ns != 0 {
					wt.dirty_since_ns = now_ns
				}
				wt.retry_count = 0
			}
		}

		if wt.dirty && (wt.dirty_since_ns == 0 || (now_ns - wt.dirty_since_ns) >= assets.debounce_ns) {
			reload_watched_texture(host, &wt, now_ns)
		}
	}

	for &slot, idx in assets.atlases {
		if !slot.alive || !slot.watch {
			continue
		}

		if poll_due {
			a_stamp, a_locked, a_exists := query_file_stamp(slot.atlas_path)
			t_stamp, t_locked, t_exists := query_file_stamp(slot.texture_path)
			changed := false
			if a_locked || t_locked {
				changed = true
			}
			if a_exists && a_stamp != slot.atlas_stamp {
				slot.atlas_stamp = a_stamp
				changed = true
			}
			if t_exists && t_stamp != slot.texture_stamp {
				slot.texture_stamp = t_stamp
				changed = true
			}
			if changed {
				slot.dirty = true
				if slot.dirty_since_ns != 0 {
					slot.dirty_since_ns = now_ns
				}
				slot.retry_count = 0
			}
		}

		if slot.dirty && (slot.dirty_since_ns == 0 || (now_ns - slot.dirty_since_ns) >= assets.debounce_ns) {
			handle := Atlas_Handle{index = u32(idx), generation = slot.generation}
			reload_atlas_transaction(host, handle, &slot, now_ns)
		}
	}
}

// Count active asset reload errors across watched textures and atlases.
host_asset_reload_errors :: proc(host: ^Host) -> int {
	count := 0
	for wt in host.assets.watched_textures {
		if len(wt.last_error) > 0 {
			count += 1
		}
	}
	for slot in host.assets.atlases {
		if slot.alive && len(slot.last_error) > 0 {
			count += 1
		}
	}
	return count
}
