package framework

import "core:fmt"
import "core:math"
import "core:mem"
import sdl "vendor:sdl3"

// Stable generational handle referencing a texture or render target owned by Host.
// A zero-valued Texture_Handle{} is always invalid.
Texture_Handle :: struct {
	index:      u32,
	generation: u32,
}

// Application-level default sampling filter.
Filter_Mode :: enum {
	Linear,
	Nearest,
}

// Per-texture or per-draw sampling filter. Default inherits the host's Filter_Mode.
Texture_Filter :: enum {
	Default,
	Nearest,
	Linear,
}

// Blending policy for textures and sprites.
Blend_Mode :: enum {
	Alpha,               // Standard straight-alpha blending (srcRGB * srcA + dstRGB * (1 - srcA)).
	Premultiplied_Alpha, // Premultiplied blending (srcRGBA + dstRGBA * (1 - srcA)) for transparent targets.
	Additive,            // Additive blending (srcRGB * srcA + dstRGB).
	None,                // Overwrite destination pixels without blending.
}

Texture_Usage :: enum {
	Static,
	Render_Target,
}

// Ownership lifetime scope for GPU and file-backed assets.
// Application assets survive world resets; World assets are freed by release_world_assets.
Asset_Scope :: enum {
	Application,
	World,
}

Texture_Info :: struct {
	width, height: i32,
	filter:        Texture_Filter,
	blend:         Blend_Mode,
	usage:         Texture_Usage,
	scope:         Asset_Scope,
	revision:      u32,
}

Texture_Slot :: struct {
	sdl_texture:       ^sdl.Texture,
	width, height:     i32,
	filter:            Texture_Filter,
	blend:             Blend_Mode,
	active_scale_mode: sdl.ScaleMode,
	active_blend_mode: sdl.BlendMode,
	usage:             Texture_Usage,
	scope:             Asset_Scope,
	generation:        u32,
	revision:          u32,
	bound_depth:       int,
	alive:             bool,
}

Texture_Store :: struct {
	renderer:                ^sdl.Renderer,
	slots:                   [dynamic]Texture_Slot,
	free_list:               [dynamic]u32,
	default_filter:          Filter_Mode,
	white_texture:           Texture_Handle,
	particle_circle_texture: Texture_Handle,
	particle_glow_texture:   Texture_Handle,
}

// Return whether slot index idx belongs to one of Host's built-in internal textures.
texture_store_is_builtin :: proc(store: ^Texture_Store, idx: u32) -> bool {
	return(
		(store.white_texture.generation != 0 && idx == store.white_texture.index) ||
		(store.particle_circle_texture.generation != 0 && idx == store.particle_circle_texture.index) ||
		(store.particle_glow_texture.generation != 0 && idx == store.particle_glow_texture.index) \
	)
}

// Return whether handle carries a non-zero generation (does not check live store membership).
texture_handle_valid :: proc(handle: Texture_Handle) -> bool {
	return handle.generation != 0
}

// Map filter (resolved against default_filter when .Default) to SDL's ScaleMode.
resolve_sdl_scale_mode :: proc(filter: Texture_Filter, default_filter: Filter_Mode) -> sdl.ScaleMode {
	switch filter {
	case .Nearest:
		return .NEAREST
	case .Linear:
		return .LINEAR
	case .Default:
		return .NEAREST if default_filter == .Nearest else .LINEAR
	}

	return .LINEAR
}

// Map a framework Blend_Mode to SDL's BlendMode bitset.
resolve_sdl_blend_mode :: proc(blend: Blend_Mode) -> sdl.BlendMode {
	switch blend {
	case .Alpha:
		return sdl.BLENDMODE_BLEND
	case .Premultiplied_Alpha:
		return sdl.BLENDMODE_BLEND_PREMULTIPLIED
	case .Additive:
		return sdl.BLENDMODE_ADD
	case .None:
		return sdl.BLENDMODE_NONE
	}

	return sdl.BLENDMODE_BLEND
}

// Initialize store using renderer and default_filter, allocating slot tables with
// allocator and creating the built-in 1x1 white texture. Returns false on failure.
texture_store_init :: proc(
	store: ^Texture_Store,
	renderer: ^sdl.Renderer,
	default_filter: Filter_Mode,
	allocator: mem.Allocator,
) -> bool {
	store.renderer = renderer
	store.default_filter = default_filter
	store.slots.allocator = allocator
	store.free_list.allocator = allocator

	white_pixel := [1]Color{WHITE}
	white, ok := texture_store_create_rgba(store, 1, 1, white_pixel[:], .Nearest, .Alpha, .Application)
	if !ok {
		texture_store_destroy(store)
		return false
	}
	store.white_texture = white

	// Built-in 32x32 anti-aliased white disc for crisp circle particles without external PNGs.
	CIRCLE_SIZE :: 32
	circle_pixels: [CIRCLE_SIZE * CIRCLE_SIZE]Color
	c_center := f32(CIRCLE_SIZE) * 0.5
	c_radius := c_center - 1.5
	for y in 0 ..< CIRCLE_SIZE {
		dy := (f32(y) + 0.5) - c_center
		for x in 0 ..< CIRCLE_SIZE {
			dx := (f32(x) + 0.5) - c_center
			dist := math.sqrt(dx * dx + dy * dy)
			a := clamp((c_radius + 0.75 - dist) / 1.5, f32(0), f32(1))
			circle_pixels[y * CIRCLE_SIZE + x] = {255, 255, 255, u8(math.round(a * 255.0))}
		}
	}
	circle_tex, circle_ok := texture_store_create_rgba(
		store,
		CIRCLE_SIZE,
		CIRCLE_SIZE,
		circle_pixels[:],
		.Linear,
		.Alpha,
		.Application,
	)
	if !circle_ok {
		texture_store_destroy(store)
		return false
	}
	store.particle_circle_texture = circle_tex

	// Built-in 64x64 smooth radial soft-glow texture reaching zero alpha before the border.
	GLOW_SIZE :: 64
	glow_pixels: [GLOW_SIZE * GLOW_SIZE]Color
	g_center := f32(GLOW_SIZE) * 0.5
	g_radius := g_center - 1.5
	for y in 0 ..< GLOW_SIZE {
		dy := (f32(y) + 0.5) - g_center
		for x in 0 ..< GLOW_SIZE {
			dx := (f32(x) + 0.5) - g_center
			t := clamp(1.0 - math.sqrt(dx * dx + dy * dy) / g_radius, f32(0), f32(1))
			a := math.pow(t, f32(2.2))
			glow_pixels[y * GLOW_SIZE + x] = {255, 255, 255, u8(math.round(a * 255.0))}
		}
	}
	glow_tex, glow_ok := texture_store_create_rgba(
		store,
		GLOW_SIZE,
		GLOW_SIZE,
		glow_pixels[:],
		.Linear,
		.Alpha,
		.Application,
	)
	if !glow_ok {
		texture_store_destroy(store)
		return false
	}
	store.particle_glow_texture = glow_tex

	return true
}

// Release all SDL textures and backing arrays owned by store.
// In debug builds, logs a diagnostic if user-created textures were left undestroyed.
texture_store_destroy :: proc(store: ^Texture_Store) {
	when ODIN_DEBUG {
		leaked := 0
		for slot, idx in store.slots {
			if slot.alive && !texture_store_is_builtin(store, u32(idx)) {
				leaked += 1
			}
		}
		if leaked > 0 {
			fmt.eprintf("Texture_Store shutdown cleaned up %d unreleased user texture(s).\n", leaked)
		}
	}

	for &slot in store.slots {
		if slot.sdl_texture != nil {
			sdl.DestroyTexture(slot.sdl_texture)
			slot.sdl_texture = nil
		}
		slot.alive = false
	}

	delete(store.free_list)
	delete(store.slots)
	store^ = {}
}

// Resolve handle to a live Texture_Slot in store, returning nil if stale or invalid.
texture_store_resolve :: proc(store: ^Texture_Store, handle: Texture_Handle) -> ^Texture_Slot {
	if handle.generation == 0 || int(handle.index) >= len(store.slots) {
		return nil
	}

	slot := &store.slots[handle.index]
	if !slot.alive || slot.generation != handle.generation {
		return nil
	}

	return slot
}

// Allocate or reuse a slot in store and populate it with an SDL texture.
texture_store_insert :: proc(
	store: ^Texture_Store,
	sdl_texture: ^sdl.Texture,
	width, height: i32,
	filter: Texture_Filter,
	blend: Blend_Mode,
	scale_mode: sdl.ScaleMode,
	blend_mode: sdl.BlendMode,
	usage: Texture_Usage,
	scope: Asset_Scope,
) -> (
	Texture_Handle,
	bool,
) {
	index: u32
	if len(store.free_list) > 0 {
		index = pop(&store.free_list)
		slot := &store.slots[index]
		gen := slot.generation
		if gen == 0 {
			gen = 1
		}
		slot^ = {
			sdl_texture       = sdl_texture,
			width             = width,
			height            = height,
			filter            = filter,
			blend             = blend,
			active_scale_mode = scale_mode,
			active_blend_mode = blend_mode,
			usage             = usage,
			scope             = scope,
			generation        = gen,
			revision          = 1,
			alive             = true,
		}
		return {index = index, generation = gen}, true
	}

	index = u32(len(store.slots))
	slot := Texture_Slot {
		sdl_texture       = sdl_texture,
		width             = width,
		height            = height,
		filter            = filter,
		blend             = blend,
		active_scale_mode = scale_mode,
		active_blend_mode = blend_mode,
		usage             = usage,
		scope             = scope,
		generation        = 1,
		revision          = 1,
		alive             = true,
	}
	_, err := append(&store.slots, slot)
	if err != nil {
		return {}, false
	}

	return {index = index, generation = 1}, true
}

// Create a static RGBA32 texture in store from pixels (length >= width * height).
texture_store_create_rgba :: proc(
	store: ^Texture_Store,
	width, height: i32,
	pixels: []Color,
	filter: Texture_Filter,
	blend: Blend_Mode,
	scope: Asset_Scope,
) -> (
	Texture_Handle,
	bool,
) {
	if store.renderer == nil || width < 1 || height < 1 {
		fmt.eprintln("Invalid texture dimensions or uninitialized renderer.")
		return {}, false
	}

	expected_pixels := int(width) * int(height)
	if len(pixels) < expected_pixels {
		fmt.eprintf(
			"Pixel buffer too small for %dx%d texture (got %d pixels, need %d).\n",
			width,
			height,
			len(pixels),
			expected_pixels,
		)
		return {}, false
	}

	texture := sdl.CreateTexture(store.renderer, .RGBA32, .STATIC, width, height)
	if texture == nil {
		sdl_check(false, "Create RGBA texture")
		return {}, false
	}

	scale_mode := resolve_sdl_scale_mode(filter, store.default_filter)
	blend_mode := resolve_sdl_blend_mode(blend)

	if !sdl_check(sdl.UpdateTexture(texture, nil, raw_data(pixels), width * 4), "Upload RGBA pixels") ||
	   !sdl_check(sdl.SetTextureScaleMode(texture, scale_mode), "Set texture scale mode") ||
	   !sdl_check(sdl.SetTextureBlendMode(texture, blend_mode), "Set texture blend mode") {
		sdl.DestroyTexture(texture)
		return {}, false
	}

	handle, ok := texture_store_insert(
		store,
		texture,
		width,
		height,
		filter,
		blend,
		scale_mode,
		blend_mode,
		.Static,
		scope,
	)
	if !ok {
		sdl.DestroyTexture(texture)
		return {}, false
	}

	return handle, true
}

// Create a static RGBA32 GPU texture on host from pixels (row-major, 4 bytes per pixel).
// filter defaults to the host's default_filter; blend defaults to standard alpha blending.
// The caller owns the returned handle and should release it with destroy_texture (or
// release_world_assets when scope == .World).
create_texture_rgba :: proc(
	host: ^Host,
	width, height: i32,
	pixels: []Color,
	filter: Texture_Filter = .Default,
	blend: Blend_Mode = .Alpha,
	scope: Asset_Scope = .Application,
) -> (
	Texture_Handle,
	bool,
) {
	return texture_store_create_rgba(&host.textures, width, height, pixels, filter, blend, scope)
}

// Create an offscreen render-target texture on host with dimensions width x height.
// blend defaults to .Premultiplied_Alpha so transparent offscreen targets composite
// over the scene without double-alpha darkening halos. Release with destroy_texture
// (or release_world_assets when scope == .World).
create_render_target :: proc(
	host: ^Host,
	width, height: i32,
	filter: Texture_Filter = .Default,
	blend: Blend_Mode = .Premultiplied_Alpha,
	scope: Asset_Scope = .Application,
) -> (
	Texture_Handle,
	bool,
) {
	store := &host.textures
	if store.renderer == nil || width < 1 || height < 1 {
		fmt.eprintln("Invalid render target dimensions or uninitialized renderer.")
		return {}, false
	}

	texture := sdl.CreateTexture(store.renderer, .RGBA32, .TARGET, width, height)
	if texture == nil {
		sdl_check(false, "Create render target")
		return {}, false
	}

	scale_mode := resolve_sdl_scale_mode(filter, store.default_filter)
	blend_mode := resolve_sdl_blend_mode(blend)

	if !sdl_check(sdl.SetTextureScaleMode(texture, scale_mode), "Set render target scale mode") ||
	   !sdl_check(sdl.SetTextureBlendMode(texture, blend_mode), "Set render target blend mode") {
		sdl.DestroyTexture(texture)
		return {}, false
	}

	handle, ok := texture_store_insert(
		store,
		texture,
		width,
		height,
		filter,
		blend,
		scale_mode,
		blend_mode,
		.Render_Target,
		scope,
	)
	if !ok {
		sdl.DestroyTexture(texture)
		return {}, false
	}

	return handle, true
}

// Resize an existing render target while preserving its Texture_Handle and incrementing
// its revision. Fails if handle is invalid, not a render target, currently bound in a
// draw pass, or if dimensions are non-positive.
resize_render_target :: proc(host: ^Host, handle: Texture_Handle, width, height: i32) -> bool {
	if width < 1 || height < 1 {
		fmt.eprintln("Render target dimensions must be positive.")
		return false
	}

	store := &host.textures
	slot := texture_store_resolve(store, handle)
	if slot == nil || slot.usage != .Render_Target {
		fmt.eprintln("Cannot resize invalid or non-target texture handle.")
		return false
	}
	if slot.bound_depth > 0 {
		fmt.eprintln("Cannot resize a render target while its pass is active.")
		return false
	}
	if slot.width == width && slot.height == height {
		return true
	}

	replacement := sdl.CreateTexture(store.renderer, .RGBA32, .TARGET, width, height)
	if replacement == nil {
		return sdl_check(false, "Resize render target")
	}

	scale_mode := resolve_sdl_scale_mode(slot.filter, store.default_filter)
	blend_mode := resolve_sdl_blend_mode(slot.blend)

	if !sdl_check(sdl.SetTextureScaleMode(replacement, scale_mode), "Set resized target scale mode") ||
	   !sdl_check(sdl.SetTextureBlendMode(replacement, blend_mode), "Set resized target blend mode") {
		sdl.DestroyTexture(replacement)
		return false
	}

	sdl.DestroyTexture(slot.sdl_texture)
	slot.sdl_texture = replacement
	slot.width = width
	slot.height = height
	slot.active_scale_mode = scale_mode
	slot.active_blend_mode = blend_mode
	slot.revision += 1
	return material_store_refresh_texture(&host.materials, store, handle)
}

// Destroy a user-owned texture or render target and invalidate its handle.
// Fails if handle is stale, refers to the host's built-in white texture, or is
// currently bound as an active render target.
destroy_texture :: proc(host: ^Host, handle: Texture_Handle) -> bool {
	store := &host.textures
	if handle == store.white_texture ||
	   handle == store.particle_circle_texture ||
	   handle == store.particle_glow_texture {
		fmt.eprintln("Cannot destroy a host built-in texture.")
		return false
	}

	slot := texture_store_resolve(store, handle)
	if slot == nil {
		return false
	}
	if slot.bound_depth > 0 {
		fmt.eprintln("Cannot destroy a render target while its pass is active.")
		return false
	}
	if material_store_references_texture(&host.materials, handle) {
		fmt.eprintln("Cannot destroy a texture while a live material still references it.")
		return false
	}
	if asset_store_owns_atlas_texture(&host.assets, handle) {
		fmt.eprintln("Cannot destroy an atlas texture directly; call destroy_atlas instead.")
		return false
	}

	asset_store_unwatch_texture(&host.assets, handle)

	if slot.sdl_texture != nil {
		sdl.DestroyTexture(slot.sdl_texture)
		slot.sdl_texture = nil
	}

	slot.alive = false
	slot.generation += 1
	if slot.generation == 0 {
		slot.generation = 1
	}

	append(&store.free_list, handle.index)
	return true
}

// Atomically replace a live texture slot's SDL_Texture in place (preserving its
// Texture_Handle and incrementing revision) and refresh any dependent materials.
// Caller transfers ownership of replacement_tex on success; on failure, replacement_tex
// is NOT destroyed so the caller can clean it up cleanly.
texture_store_replace_live :: proc(
	host: ^Host,
	handle: Texture_Handle,
	replacement_tex: ^sdl.Texture,
	width, height: i32,
	filter: Texture_Filter,
	blend: Blend_Mode,
) -> bool {
	store := &host.textures
	slot := texture_store_resolve(store, handle)
	if slot == nil || slot.bound_depth > 0 {
		return false
	}

	scale_mode := resolve_sdl_scale_mode(filter, store.default_filter)
	blend_mode := resolve_sdl_blend_mode(blend)
	if !sdl_check(sdl.SetTextureScaleMode(replacement_tex, scale_mode), "Set replacement texture filter") ||
	   !sdl_check(sdl.SetTextureBlendMode(replacement_tex, blend_mode), "Set replacement texture blend") {
		return false
	}

	old_tex := slot.sdl_texture
	old_w := slot.width
	old_h := slot.height
	old_filter := slot.filter
	old_blend := slot.blend
	old_scale := slot.active_scale_mode
	old_blend_sdl := slot.active_blend_mode

	slot.sdl_texture = replacement_tex
	slot.width = width
	slot.height = height
	slot.filter = filter
	slot.blend = blend
	slot.active_scale_mode = scale_mode
	slot.active_blend_mode = blend_mode
	slot.revision += 1

	if !material_store_refresh_texture(&host.materials, store, handle) {
		// Roll back slot if dependent materials failed to rebuild.
		slot.sdl_texture = old_tex
		slot.width = old_w
		slot.height = old_h
		slot.filter = old_filter
		slot.blend = old_blend
		slot.active_scale_mode = old_scale
		slot.active_blend_mode = old_blend_sdl
		slot.revision -= 1
		return false
	}

	if old_tex != nil {
		sdl.DestroyTexture(old_tex)
	}
	return true
}

// Return metadata (dimensions, filter, blend, usage, scope, revision) for a live texture handle.
// The second return value is false if handle is invalid or destroyed.
texture_info :: proc(host: ^Host, handle: Texture_Handle) -> (Texture_Info, bool) {
	slot := texture_store_resolve(&host.textures, handle)
	if slot == nil {
		return {}, false
	}

	return {
		width    = slot.width,
		height   = slot.height,
		filter   = slot.filter,
		blend    = slot.blend,
		usage    = slot.usage,
		scope    = slot.scope,
		revision = slot.revision,
	}, true
}

// Update the default sampling filter stored on handle (.Default, .Nearest, or .Linear).
// Returns false if handle is invalid or SDL fails to apply the mode.
set_texture_filter :: proc(host: ^Host, handle: Texture_Handle, filter: Texture_Filter) -> bool {
	store := &host.textures
	slot := texture_store_resolve(store, handle)
	if slot == nil {
		return false
	}

	scale_mode := resolve_sdl_scale_mode(filter, store.default_filter)
	if slot.active_scale_mode != scale_mode {
		if !sdl_check(sdl.SetTextureScaleMode(slot.sdl_texture, scale_mode), "Set texture filter") {
			return false
		}
		slot.active_scale_mode = scale_mode
	}

	slot.filter = filter
	return true
}

// Update the default blending policy stored on handle.
// Returns false if handle is invalid or SDL fails to apply the mode.
set_texture_blend :: proc(host: ^Host, handle: Texture_Handle, blend: Blend_Mode) -> bool {
	slot := texture_store_resolve(&host.textures, handle)
	if slot == nil {
		return false
	}

	blend_mode := resolve_sdl_blend_mode(blend)
	if slot.active_blend_mode != blend_mode {
		if !sdl_check(sdl.SetTextureBlendMode(slot.sdl_texture, blend_mode), "Set texture blend mode") {
			return false
		}
		slot.active_blend_mode = blend_mode
	}

	slot.blend = blend
	return true
}

// Update host's application-wide default texture filter and reapply it to every
// live texture configured with .Default, as well as the logical canvas if applicable.
// Returns false if SDL fails to update a texture's scale mode.
set_default_texture_filter :: proc(host: ^Host, filter: Filter_Mode) -> bool {
	host.textures.default_filter = filter
	host.platform.default_filter = filter

	scale_mode := resolve_sdl_scale_mode(.Default, filter)
	for &slot in host.textures.slots {
		if !slot.alive || slot.filter != .Default {
			continue
		}
		if slot.active_scale_mode != scale_mode {
			if !sdl_check(
				sdl.SetTextureScaleMode(slot.sdl_texture, scale_mode),
				"Update default texture filter",
			) {
				return false
			}
			slot.active_scale_mode = scale_mode
		}
	}

	return platform_apply_canvas_filter(&host.platform)
}

// Return the handle of the host's built-in 1x1 opaque white texture.
host_white_texture :: proc(host: ^Host) -> Texture_Handle {
	return host.textures.white_texture
}

// Return the handle of the host's built-in 32x32 anti-aliased white circle particle texture.
host_particle_circle_texture :: proc(host: ^Host) -> Texture_Handle {
	return host.textures.particle_circle_texture
}

// Return the handle of the host's built-in 64x64 radial soft-glow particle texture.
host_particle_glow_texture :: proc(host: ^Host) -> Texture_Handle {
	return host.textures.particle_glow_texture
}

// Return a 1x1 white Sprite_Region backed by the host's built-in white texture.
// Pass a 1x1 white region inside your own sprite atlas to draw_solid_rect instead
// when solid quads should merge into the same GPU batch as adjacent atlas sprites.
host_white_region :: proc(host: ^Host) -> Sprite_Region {
	return {texture = host.textures.white_texture, source = {0, 0, 1, 1}, pivot = {0, 0}}
}
