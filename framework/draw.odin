package framework

import "core:fmt"
import "core:math"
import "core:mem"
import sdl "vendor:sdl3"

Flip_Axis :: enum {
	Horizontal,
	Vertical,
}

Flip :: distinct bit_set[Flip_Axis]

// 2D placement for a sprite.
Transform :: struct {
	position: [2]f32, // World (Y-up) or screen (Y-down) coordinates where the sprite pivot is placed.
	scale:    [2]f32, // Scale multiplier; {0, 0} defaults to {1, 1}.
	rotation: f32,    // Counter-clockwise radians in World (Y-up) passes; clockwise in Screen (Y-down) passes.
}

// Reference to a sub-rectangle of a texture atlas.
// source is in texture pixels (top-left origin). pivot is in source pixels relative to
// the region's bottom-left in World (Y-up) passes and top-left in Screen (Y-down) passes.
Sprite_Region :: struct {
	texture: Texture_Handle,
	source:  Rect,   // Source rectangle in texture pixels; zero width and height use the full texture.
	pivot:   [2]f32, // Pivot offset in source pixels ({w*0.5, h*0.5} is center in both spaces).
}

// Description of a single sprite draw submission.
Sprite_Draw :: struct {
	region:    Sprite_Region,
	transform: Transform,
	tint:      Color,             // RGBA tint multiplier; use WHITE for untinted drawing.
	flip:      Flip,              // Optional horizontal and/or vertical UV flip.
	filter:    Texture_Filter,    // .Default uses the texture's configured filter.
	blend:     Maybe(Blend_Mode), // nil uses the texture's configured blend mode.
	material:  Material_Handle,   // Zero value uses SDL's default batched sprite shader.
}

Pass_Kind :: enum {
	World,
	Screen,
	Target,
}

// Coordinate space used by a native-resolution screen/UI pass.
Screen_Space :: enum {
	Logical_Viewport, // Logical coordinates (0..logical_size) mapped to the playable viewport at native resolution.
	Native_Pixels,    // Physical drawable pixels (0..output_size) of the window backbuffer.
}

MAX_PASS_DEPTH :: 8

Render_Pass :: struct {
	kind:        Pass_Kind,
	target:      Texture_Handle, // Valid for .Target passes; zero for window backbuffer and internal canvas.
	sdl_target:  ^sdl.Texture,   // nil for window backbuffer, platform.canvas for .Canvas world, or user target.
	target_size: [2]i32,
	camera:      Camera,
	use_camera:  bool,
	view_offset: [2]f32,
	view_scale:  f32,
	clip_rect:   Maybe(Rect),
	snap_pixel:  bool,
}

// Borrowed per-frame drawing context passed to game.draw.
// Use explicit begin_world_pass / end_world_pass, begin_screen_pass / end_screen_pass,
// and begin_target_pass / end_target_pass calls to structure rendering.
Draw :: struct {
	host:                ^Host,
	viewport:            Presentation_Viewport,
	pass_stack:          [MAX_PASS_DEPTH]Render_Pass,
	pass_depth:          int,
	world_letterbox:     Color,
	active_render_state: ^sdl.GPURenderState,
	backbuffer_touched:  bool,
	stats:               Draw_Stats,
	last_batch:          Batch_Key,
	suppress_stats:      bool,
}

// Record one submitted draw operation and increment estimated_batches whenever
// pipeline, target, texture, filter, blend, material, or clip state changes.
draw_record_submission :: proc(draw: ^Draw, key: Batch_Key, is_sprite: bool) {
	if draw.suppress_stats {
		return
	}

	draw.stats.submissions += 1
	if is_sprite {
		draw.stats.sprite_draws += 1
	} else {
		draw.stats.primitive_draws += 1
	}

	if key != draw.last_batch {
		draw.stats.estimated_batches += 1
		draw.last_batch = key
	}
}

// Force the next submission to open a new estimated batch (e.g. after a pass
// switch or an in-use uniform update that flushes SDL's render queue).
draw_break_batch :: proc(draw: ^Draw) {
	if !draw.suppress_stats {
		draw.last_batch = {}
	}
}

// Construct a Sprite_Region from texture, source rectangle (in texture pixels),
// and pivot (in source pixels relative to source top-left).
sprite_region :: proc(
	texture: Texture_Handle,
	source: Rect = {},
	pivot: [2]f32 = {},
) -> Sprite_Region {
	return {texture = texture, source = source, pivot = pivot}
}

// Construct a Sprite_Region whose pivot is centered at {source.w * 0.5, source.h * 0.5}.
sprite_region_centered :: proc(texture: Texture_Handle, source: Rect) -> Sprite_Region {
	return {
		texture = texture,
		source  = source,
		pivot   = {source.w * 0.5, source.h * 0.5},
	}
}

// Initialize a frame Draw context targeting viewport on host.
draw_context_begin :: proc(host: ^Host, viewport: Presentation_Viewport) -> Draw {
	return {host = host, viewport = viewport}
}

// Clean up any open render passes after a failed game.draw so SDL and texture
// bound counts return to a valid state.
draw_context_abort :: proc(draw: ^Draw) {
	for draw.pass_depth > 0 {
		draw.pass_depth -= 1
		pass := &draw.pass_stack[draw.pass_depth]
		if pass.kind == .Target {
			if slot := texture_store_resolve(&draw.host.textures, pass.target); slot != nil && slot.bound_depth > 0 {
				slot.bound_depth -= 1
			}
		}
	}

	renderer := draw.host.platform.renderer
	if renderer != nil {
		if draw.active_render_state != nil {
			_ = sdl.SetGPURenderState(renderer, nil)
			draw.active_render_state = nil
		}
		_ = sdl.SetRenderClipRect(renderer, nil)
		_ = sdl.SetRenderTarget(renderer, nil)
	}
}

// Clear any active custom GPU render state on draw so subsequent untextured draws,
// default sprites, or canvas composites use SDL's standard 2D pipeline.
draw_clear_material :: proc(draw: ^Draw) -> bool {
	if draw.active_render_state == nil {
		return true
	}

	if !sdl_check(sdl.SetGPURenderState(draw.host.platform.renderer, nil), "Reset material state") {
		return false
	}

	draw.active_render_state = nil
	return true
}

// Bind the GPU render state for sprite_material (or reset to nil for ordinary sprites),
// validating primary/extra texture compatibility and uploading uniforms only when dirty.
draw_apply_material :: proc(
	draw: ^Draw,
	material_handle: Material_Handle,
	primary_texture: Texture_Handle,
) -> bool {
	if !material_handle_valid(material_handle) {
		return draw_clear_material(draw)
	}

	mat := material_store_resolve(&draw.host.materials, material_handle)
	if mat == nil || mat.sdl_render_state == nil {
		fmt.eprintln("draw_sprite called with an invalid or destroyed Material_Handle.")
		return false
	}

	if texture_handle_valid(mat.primary_texture) && mat.primary_texture != primary_texture {
		fmt.eprintln("Sprite_Region texture does not match material's fixed primary_texture.")
		return false
	}

	for i in 0 ..< mat.extra_count {
		extra_slot := texture_store_resolve(&draw.host.textures, mat.extra_textures[i].texture)
		if extra_slot == nil {
			fmt.eprintln("Material references an invalid or destroyed additional texture.")
			return false
		}
		if extra_slot.bound_depth > 0 {
			fmt.eprintln("Cannot sample a material's additional render target while its pass is active.")
			return false
		}
	}

	if mat.uniform_dirty && mat.uniform_size > 0 {
		if !sdl_check(
			sdl.SetGPURenderStateFragmentUniforms(
				mat.sdl_render_state,
				0,
				&mat.uniform_bytes[0],
				mat.uniform_size,
			),
			"Upload material fragment uniforms",
		) {
			return false
		}
		mat.uniform_dirty = false
		if !draw.suppress_stats {
			draw.stats.uniform_uploads += 1
		}
		draw_break_batch(draw)
	}

	if draw.active_render_state != mat.sdl_render_state {
		if !sdl_check(
			sdl.SetGPURenderState(draw.host.platform.renderer, mat.sdl_render_state),
			"Bind material state",
		) {
			return false
		}
		draw.active_render_state = mat.sdl_render_state
		if !draw.suppress_stats {
			draw.stats.material_binds += 1
		}
	}

	return true
}

// Finalize a frame Draw context after game.draw succeeds.
// Fails if any render pass was left open. Clears untouched backbuffers to black.
draw_context_end :: proc(draw: ^Draw) -> bool {
	if draw.pass_depth != 0 {
		fmt.eprintf("game.draw returned with %d unclosed render pass(es).\n", draw.pass_depth)
		draw_context_abort(draw)
		return false
	}

	if !draw_clear_material(draw) {
		return false
	}

	renderer := draw.host.platform.renderer
	if !draw.backbuffer_touched {
		backbuffer_rect := sdl.Rect{0, 0, draw.viewport.output_size[0], draw.viewport.output_size[1]}
		if !sdl_check(sdl.SetRenderTarget(renderer, nil), "Bind window backbuffer") ||
		   !sdl_check(sdl.SetRenderViewport(renderer, &backbuffer_rect), "Set backbuffer viewport") ||
		   !sdl_check(sdl.SetRenderClipRect(renderer, nil), "Clear clip rect") ||
		   !sdl_check(sdl.SetRenderDrawColor(renderer, 0, 0, 0, 255), "Set default clear color") ||
		   !sdl_check(sdl.RenderClear(renderer), "Clear untouched backbuffer") {
			return false
		}
	}

	return true
}

// Return the active presentation viewport for this frame's drawing target.
draw_viewport :: proc(draw: ^Draw) -> Presentation_Viewport {
	return draw.viewport
}

// Return the currently active Render_Pass on draw, or nil if no pass is open.
draw_current_pass :: proc(draw: ^Draw) -> ^Render_Pass {
	if draw.pass_depth <= 0 {
		return nil
	}

	return &draw.pass_stack[draw.pass_depth - 1]
}

// Convert a float Rect to an integer SDL_Rect rounded to pixel edges.
rect_to_sdl_rect :: proc(r: Rect) -> sdl.Rect {
	x0 := i32(math.floor(r.x))
	y0 := i32(math.floor(r.y))
	x1 := i32(math.ceil(r.x + r.w))
	y1 := i32(math.ceil(r.y + r.h))
	return {x0, y0, max(x1 - x0, 0), max(y1 - y0, 0)}
}

// Bind pass's SDL render target, viewport, and optional clip rect.
apply_render_pass :: proc(renderer: ^sdl.Renderer, pass: ^Render_Pass) -> bool {
	if !sdl_check(sdl.SetRenderTarget(renderer, pass.sdl_target), "Bind pass render target") {
		return false
	}

	viewport_rect := sdl.Rect{0, 0, pass.target_size[0], pass.target_size[1]}
	if !sdl_check(sdl.SetRenderViewport(renderer, &viewport_rect), "Set pass viewport") {
		return false
	}

	if clip, has_clip := pass.clip_rect.?; has_clip {
		sdl_clip := rect_to_sdl_rect(clip)
		if !sdl_check(sdl.SetRenderClipRect(renderer, &sdl_clip), "Set pass clip rect") {
			return false
		}
	} else {
		if !sdl_check(sdl.SetRenderClipRect(renderer, nil), "Clear pass clip rect") {
			return false
		}
	}

	return true
}

// Begin the top-level world pass using camera.
// In .Canvas mode, draws target the logical-resolution canvas texture and composite
// onto the window backbuffer during end_world_pass. In .Direct mode, draws target
// the native window backbuffer clipped to the aspect-preserving viewport.
// Must be closed with end_world_pass. Returns false on misuse or SDL error.
begin_world_pass :: proc(
	draw: ^Draw,
	camera: Camera = {},
	clear_color: Maybe(Color) = nil,
	letterbox_color: Color = BLACK,
) -> bool {
	if draw.pass_depth != 0 {
		fmt.eprintln("begin_world_pass must be called at top level (no active pass).")
		return false
	}

	platform := &draw.host.platform
	renderer := platform.renderer
	draw.world_letterbox = letterbox_color

	if platform.render_mode == .Canvas && platform.canvas != nil {
		pass := Render_Pass {
			kind        = .World,
			sdl_target  = platform.canvas,
			target_size = platform.logical_size,
			camera      = camera,
			use_camera  = true,
			view_offset = {0, 0},
			view_scale  = 1,
			clip_rect   = nil,
			snap_pixel  = camera.snap_pixel,
		}
		if !apply_render_pass(renderer, &pass) {
			return false
		}

		if color, has_clear := clear_color.?; has_clear {
			if !sdl_check(
				   sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]),
				   "Set canvas clear color",
			   ) ||
			   !sdl_check(sdl.RenderClear(renderer), "Clear world canvas") {
				return false
			}
		}

		draw.pass_stack[0] = pass
		draw.pass_depth = 1
		if !draw.suppress_stats {
			draw.stats.pass_switches += 1
		}
		draw_break_batch(draw)
		return true
	}

	backbuffer_rect := sdl.Rect{0, 0, draw.viewport.output_size[0], draw.viewport.output_size[1]}
	if !sdl_check(sdl.SetRenderTarget(renderer, nil), "Bind window backbuffer") ||
	   !sdl_check(sdl.SetRenderViewport(renderer, &backbuffer_rect), "Set backbuffer viewport") ||
	   !sdl_check(sdl.SetRenderClipRect(renderer, nil), "Clear clip rect") ||
	   !sdl_check(
			   sdl.SetRenderDrawColor(
				   renderer,
				   letterbox_color[0],
				   letterbox_color[1],
				   letterbox_color[2],
				   letterbox_color[3],
			   ),
			   "Set letterbox color",
		   ) ||
	   !sdl_check(sdl.RenderClear(renderer), "Clear letterbox background") {
		return false
	}
	draw.backbuffer_touched = true

	pass := Render_Pass {
		kind        = .World,
		sdl_target  = nil,
		target_size = draw.viewport.output_size,
		camera      = camera,
		use_camera  = true,
		view_offset = {draw.viewport.rect.x, draw.viewport.rect.y},
		view_scale  = draw.viewport.scale,
		clip_rect   = draw.viewport.rect,
		snap_pixel  = camera.snap_pixel,
	}
	if !apply_render_pass(renderer, &pass) {
		return false
	}

	if color, has_clear := clear_color.?; has_clear {
		play_rect := sdl.FRect {
			draw.viewport.rect.x,
			draw.viewport.rect.y,
			draw.viewport.rect.w,
			draw.viewport.rect.h,
		}
		if !sdl_check(sdl.SetRenderDrawBlendMode(renderer, sdl.BLENDMODE_NONE), "Set clear blend") ||
		   !sdl_check(
				   sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]),
				   "Set world clear color",
			   ) ||
		   !sdl_check(sdl.RenderFillRect(renderer, &play_rect), "Clear playable viewport") {
			return false
		}
	}

	draw.pass_stack[0] = pass
	draw.pass_depth = 1
	if !draw.suppress_stats {
		draw.stats.pass_switches += 1
	}
	draw_break_batch(draw)
	return true
}

// End the active world pass. In .Canvas mode, composites the logical canvas onto
// the window backbuffer inside the aspect-preserving presentation viewport.
// Returns false if no world pass is active on top of the stack or SDL fails.
end_world_pass :: proc(draw: ^Draw) -> bool {
	pass := draw_current_pass(draw)
	if pass == nil || pass.kind != .World {
		fmt.eprintln("end_world_pass called without a matching active world pass.")
		return false
	}

	platform := &draw.host.platform
	renderer := platform.renderer
	was_canvas := pass.sdl_target != nil
	draw.pass_depth -= 1

	if !draw_clear_material(draw) {
		return false
	}

	backbuffer_rect := sdl.Rect{0, 0, draw.viewport.output_size[0], draw.viewport.output_size[1]}
	if !sdl_check(sdl.SetRenderTarget(renderer, nil), "Restore window backbuffer") ||
	   !sdl_check(sdl.SetRenderViewport(renderer, &backbuffer_rect), "Set backbuffer viewport") ||
	   !sdl_check(sdl.SetRenderClipRect(renderer, nil), "Clear world clip rect") {
		return false
	}

	if was_canvas && platform.canvas != nil {
		if !platform_apply_canvas_filter(platform) {
			return false
		}

		dst := sdl.FRect {
			draw.viewport.rect.x,
			draw.viewport.rect.y,
			draw.viewport.rect.w,
			draw.viewport.rect.h,
		}
		bg := draw.world_letterbox
		if !sdl_check(sdl.SetRenderDrawColor(renderer, bg[0], bg[1], bg[2], bg[3]), "Set letterbox color") ||
		   !sdl_check(sdl.RenderClear(renderer), "Clear letterbox background") ||
		   !sdl_check(sdl.RenderTexture(renderer, platform.canvas, nil, &dst), "Composite logical canvas") {
			return false
		}
		draw.backbuffer_touched = true
	}

	return true
}

// Begin a top-level native-resolution screen/UI pass directly on the window backbuffer.
// space selects whether draw coordinates are in logical viewport units (.Logical_Viewport)
// aligned to the playable bounds, or raw physical drawable pixels (.Native_Pixels).
// Must be closed with end_screen_pass. Returns false on misuse or SDL error.
begin_screen_pass :: proc(
	draw: ^Draw,
	space: Screen_Space = .Logical_Viewport,
	clear_color: Maybe(Color) = nil,
	clip_to_viewport: bool = false,
) -> bool {
	if draw.pass_depth != 0 {
		fmt.eprintln("begin_screen_pass must be called at top level (no active pass).")
		return false
	}

	renderer := draw.host.platform.renderer
	clip: Maybe(Rect) = draw.viewport.rect if clip_to_viewport else nil

	pass := Render_Pass {
		kind        = .Screen,
		sdl_target  = nil,
		target_size = draw.viewport.output_size,
		use_camera  = false,
		view_offset = {draw.viewport.rect.x, draw.viewport.rect.y} if space == .Logical_Viewport else {0, 0},
		view_scale  = draw.viewport.scale if space == .Logical_Viewport else 1,
		clip_rect   = clip,
		snap_pixel  = false,
	}

	if color, has_clear := clear_color.?; has_clear {
		backbuffer_rect := sdl.Rect{0, 0, draw.viewport.output_size[0], draw.viewport.output_size[1]}
		if !sdl_check(sdl.SetRenderTarget(renderer, nil), "Bind window backbuffer") ||
		   !sdl_check(sdl.SetRenderViewport(renderer, &backbuffer_rect), "Set backbuffer viewport") ||
		   !sdl_check(sdl.SetRenderClipRect(renderer, nil), "Clear clip rect") ||
		   !sdl_check(
				   sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]),
				   "Set screen clear color",
			   ) ||
		   !sdl_check(sdl.RenderClear(renderer), "Clear screen pass") {
			return false
		}
	}

	if !apply_render_pass(renderer, &pass) {
		return false
	}

	draw.backbuffer_touched = true
	draw.pass_stack[0] = pass
	draw.pass_depth = 1
	if !draw.suppress_stats {
		draw.stats.pass_switches += 1
	}
	draw_break_batch(draw)
	return true
}

// End the active screen/UI pass and clear any clip rectangle.
// Returns false if no screen pass is active on top of the stack or SDL fails.
end_screen_pass :: proc(draw: ^Draw) -> bool {
	pass := draw_current_pass(draw)
	if pass == nil || pass.kind != .Screen {
		fmt.eprintln("end_screen_pass called without a matching active screen pass.")
		return false
	}

	draw.pass_depth -= 1
	if !draw_clear_material(draw) {
		return false
	}

	return sdl_check(sdl.SetRenderClipRect(draw.host.platform.renderer, nil), "Clear screen clip rect")
}

// Update the clip rectangle on the currently active render pass (in target pixel
// coordinates), or clear clipping when clip is nil.
set_draw_clip_rect :: proc(draw: ^Draw, clip: Maybe(Rect)) -> bool {
	pass := draw_current_pass(draw)
	if pass == nil {
		return false
	}

	pass.clip_rect = clip
	renderer := draw.host.platform.renderer
	if rect, has_clip := clip.?; has_clip {
		sdl_clip := sdl.Rect{
			x = i32(math.floor(rect.x)),
			y = i32(math.floor(rect.y)),
			w = max(i32(math.ceil(rect.w)), 0),
			h = max(i32(math.ceil(rect.h)), 0),
		}
		if !sdl_check(sdl.SetRenderClipRect(renderer, &sdl_clip), "Set draw clip rect") {
			return false
		}
	} else if !sdl_check(sdl.SetRenderClipRect(renderer, nil), "Clear draw clip rect") {
		return false
	}

	draw_break_batch(draw)
	return true
}

// Begin rendering into an offscreen render-target texture handle.
// May be called either at top level or nested inside an active world, screen, or
// outer target pass; end_target_pass restores the previously active backing target.
// Fails if target is invalid, not a render target, already active on the pass stack,
// or if MAX_PASS_DEPTH would be exceeded.
begin_target_pass :: proc(
	draw: ^Draw,
	target: Texture_Handle,
	clear_color: Maybe(Color) = nil,
	camera: Camera = {},
	use_camera: bool = false,
) -> bool {
	if draw.pass_depth >= MAX_PASS_DEPTH {
		fmt.eprintln("Exceeded maximum nested render pass depth.")
		return false
	}

	slot := texture_store_resolve(&draw.host.textures, target)
	if slot == nil || slot.usage != .Render_Target {
		fmt.eprintln("begin_target_pass requires a live render-target texture handle.")
		return false
	}
	if slot.bound_depth > 0 {
		fmt.eprintln("Render target is already active on the pass stack; feedback requires separate textures.")
		return false
	}

	if !draw_clear_material(draw) {
		return false
	}

	renderer := draw.host.platform.renderer
	pass := Render_Pass {
		kind        = .Target,
		target      = target,
		sdl_target  = slot.sdl_texture,
		target_size = {slot.width, slot.height},
		camera      = camera,
		use_camera  = use_camera,
		view_offset = {0, 0},
		view_scale  = 1,
		clip_rect   = nil,
		snap_pixel  = camera.snap_pixel if use_camera else false,
	}

	if !apply_render_pass(renderer, &pass) {
		return false
	}

	if color, has_clear := clear_color.?; has_clear {
		if !sdl_check(
			   sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]),
			   "Set render target clear color",
		   ) ||
		   !sdl_check(sdl.RenderClear(renderer), "Clear render target") {
			return false
		}
	}

	slot.bound_depth += 1
	draw.pass_stack[draw.pass_depth] = pass
	draw.pass_depth += 1
	if !draw.suppress_stats {
		draw.stats.pass_switches += 1
	}
	draw_break_batch(draw)
	return true
}

// End the active offscreen target pass and restore the previously active backing
// target (such as the logical canvas in .Canvas mode, the window backbuffer, or an
// enclosing offscreen target) along with its viewport and clip rectangle.
end_target_pass :: proc(draw: ^Draw) -> bool {
	pass := draw_current_pass(draw)
	if pass == nil || pass.kind != .Target {
		fmt.eprintln("end_target_pass called without a matching active target pass.")
		return false
	}

	if slot := texture_store_resolve(&draw.host.textures, pass.target); slot != nil && slot.bound_depth > 0 {
		slot.bound_depth -= 1
	}

	draw.pass_depth -= 1
	draw_break_batch(draw)
	if !draw_clear_material(draw) {
		return false
	}

	renderer := draw.host.platform.renderer

	if draw.pass_depth > 0 {
		parent := &draw.pass_stack[draw.pass_depth - 1]
		return apply_render_pass(renderer, parent)
	}

	backbuffer_rect := sdl.Rect{0, 0, draw.viewport.output_size[0], draw.viewport.output_size[1]}
	return(
		sdl_check(sdl.SetRenderTarget(renderer, nil), "Restore window backbuffer") &&
		sdl_check(sdl.SetRenderViewport(renderer, &backbuffer_rect), "Set backbuffer viewport") &&
		sdl_check(sdl.SetRenderClipRect(renderer, nil), "Clear clip rect") \
	)
}

// Clear the currently active render pass to color. Respects playable viewport
// bounds in a .Direct world pass so letterbox bars stay intact.
clear_pass :: proc(draw: ^Draw, color: Color) -> bool {
	pass := draw_current_pass(draw)
	if pass == nil {
		fmt.eprintln("clear_pass requires an active render pass.")
		return false
	}

	if !draw_clear_material(draw) {
		return false
	}

	renderer := draw.host.platform.renderer
	if pass.kind == .World && pass.sdl_target == nil {
		play_rect := sdl.FRect {
			draw.viewport.rect.x,
			draw.viewport.rect.y,
			draw.viewport.rect.w,
			draw.viewport.rect.h,
		}
		return(
			sdl_check(sdl.SetRenderDrawBlendMode(renderer, sdl.BLENDMODE_NONE), "Set clear blend") &&
			sdl_check(sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]), "Set clear color") &&
			sdl_check(sdl.RenderFillRect(renderer, &play_rect), "Clear playable viewport") \
		)
	}

	return(
		sdl_check(sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]), "Set clear color") &&
		sdl_check(sdl.RenderClear(renderer), "Clear render pass") \
	)
}

// Map a point from pass/world space into logical pass coordinates (before viewport offset/scale).
pass_to_logical :: proc(pass: ^Render_Pass, pos: [2]f32) -> [2]f32 {
	if pass.use_camera {
		return world_to_screen(pass.camera, pos)
	}

	return pos
}

// Map a logical pass coordinate into target pixel coordinates.
logical_to_target_pixel :: proc(pass: ^Render_Pass, logical_pos: [2]f32) -> [2]f32 {
	return pass.view_offset + logical_pos * pass.view_scale
}

// Convert RGBA u8 color to normalized SDL FColor, premultiplying RGB by alpha when
// compositing with .Premultiplied_Alpha so tinted render targets stay halo-free.
color_to_sdl_fcolor :: proc(color: Color, blend: Blend_Mode) -> sdl.FColor {
	r := f32(color[0]) / 255.0
	g := f32(color[1]) / 255.0
	b := f32(color[2]) / 255.0
	a := f32(color[3]) / 255.0

	if blend == .Premultiplied_Alpha {
		r *= a
		g *= a
		b *= a
	}

	return {r, g, b, a}
}

// Apply cached texture scale and blend modes to slot only when they actually change.
prepare_texture_state :: proc(
	store: ^Texture_Store,
	slot: ^Texture_Slot,
	filter_override: Texture_Filter,
	blend_override: Maybe(Blend_Mode),
) -> (
	effective_blend: Blend_Mode,
	ok: bool,
) {
	effective_filter := filter_override if filter_override != .Default else slot.filter
	scale_mode := resolve_sdl_scale_mode(effective_filter, store.default_filter)
	if slot.active_scale_mode != scale_mode {
		if !sdl_check(sdl.SetTextureScaleMode(slot.sdl_texture, scale_mode), "Apply sprite scale mode") {
			return {}, false
		}
		slot.active_scale_mode = scale_mode
	}

	effective_blend = blend_override.? or_else slot.blend
	blend_mode := resolve_sdl_blend_mode(effective_blend)
	if slot.active_blend_mode != blend_mode {
		if !sdl_check(sdl.SetTextureBlendMode(slot.sdl_texture, blend_mode), "Apply sprite blend mode") {
			return {}, false
		}
		slot.active_blend_mode = blend_mode
	}

	return effective_blend, true
}

// Draw a textured sprite quad inside the active render pass using SDL's batched
// geometry path. Adjacent sprites sharing a texture, filter, and blend mode merge
// into one GPU draw call even when their source regions, transforms, or tints differ.
// Fails if no pass is active, the texture handle is invalid, or the texture is
// currently bound as an active render target.
draw_sprite :: proc(draw: ^Draw, sprite: Sprite_Draw) -> bool {
	pass := draw_current_pass(draw)
	if pass == nil {
		fmt.eprintln("draw_sprite requires an active render pass.")
		return false
	}

	store := &draw.host.textures
	slot := texture_store_resolve(store, sprite.region.texture)
	if slot == nil {
		fmt.eprintln("draw_sprite called with an invalid or destroyed texture handle.")
		return false
	}
	if slot.bound_depth > 0 {
		fmt.eprintln("Cannot sample a render target while its pass is active; call end_target_pass first.")
		return false
	}

	src := sprite.region.source
	if src.w == 0 && src.h == 0 {
		src = {0, 0, f32(slot.width), f32(slot.height)}
	}
	if src.w <= 0 || src.h <= 0 {
		fmt.eprintln("draw_sprite source rectangle must have positive width and height.")
		return false
	}

	effective_blend, state_ok := prepare_texture_state(store, slot, sprite.filter, sprite.blend)
	if !state_ok {
		return false
	}

	if !draw_apply_material(draw, sprite.material, sprite.region.texture) {
		return false
	}

	scale := sprite.transform.scale
	if scale[0] == 0 && scale[1] == 0 {
		scale = {1, 1}
	}

	pivot := sprite.region.pivot
	x0 := -pivot[0] * scale[0]
	x1 := (src.w - pivot[0]) * scale[0]
	local_corners: [4][2]f32
	if pass.use_camera {
		// World (Y-up): UV top (v0) maps to +Y (top), UV bottom (v1) maps to -Y (bottom).
		y_bot := -pivot[1] * scale[1]
		y_top := (src.h - pivot[1]) * scale[1]
		local_corners = {
			{x0, y_top},
			{x1, y_top},
			{x1, y_bot},
			{x0, y_bot},
		}
	} else {
		// Screen / unprojected target (Y-down): UV top (v0) maps to y0, UV bottom (v1) to y1.
		y0 := -pivot[1] * scale[1]
		y1 := (src.h - pivot[1]) * scale[1]
		local_corners = {
			{x0, y0},
			{x1, y0},
			{x1, y1},
			{x0, y1},
		}
	}

	pos := sprite.transform.position
	rot := sprite.transform.rotation
	cos_r := f32(1)
	sin_r := f32(0)
	if rot != 0 {
		cos_r = math.cos(rot)
		sin_r = math.sin(rot)
	}

	snap_delta: [2]f32
	if pass.snap_pixel {
		logical_anchor := pass_to_logical(pass, pos)
		snap_delta = {
			math.round(logical_anchor[0]) - logical_anchor[0],
			math.round(logical_anchor[1]) - logical_anchor[1],
		}
	}

	tex_w := f32(slot.width)
	tex_h := f32(slot.height)
	src_x0 := src.x
	src_y0 := src.y
	src_x1 := src.x + src.w
	src_y1 := src.y + src.h

	if slot.active_scale_mode == .NEAREST {
		// Inset interior atlas edges by a tiny sub-texel epsilon so D3D12 point
		// sampling cannot round across exact texel boundaries into neighbor tiles.
		eps_x := min(f32(0.005), src.w * 0.25)
		eps_y := min(f32(0.005), src.h * 0.25)
		if src_x0 > 0 {
			src_x0 += eps_x
		}
		if src_x1 < tex_w {
			src_x1 -= eps_x
		}
		if src_y0 > 0 {
			src_y0 += eps_y
		}
		if src_y1 < tex_h {
			src_y1 -= eps_y
		}
	}

	inv_w := 1.0 / tex_w
	inv_h := 1.0 / tex_h
	u0 := src_x0 * inv_w
	v0 := src_y0 * inv_h
	u1 := src_x1 * inv_w
	v1 := src_y1 * inv_h

	if .Horizontal in sprite.flip {
		u0, u1 = u1, u0
	}
	if .Vertical in sprite.flip {
		v0, v1 = v1, v0
	}

	uvs := [4]sdl.FPoint{
		{u0, v0},
		{u1, v0},
		{u1, v1},
		{u0, v1},
	}

	fcolor := color_to_sdl_fcolor(sprite.tint, effective_blend)
	vertices: [4]sdl.Vertex
	for i in 0 ..< 4 {
		lc := local_corners[i]
		world_corner := [2]f32{
			pos[0] + lc[0] * cos_r - lc[1] * sin_r,
			pos[1] + lc[0] * sin_r + lc[1] * cos_r,
		}
		logical_corner := pass_to_logical(pass, world_corner) + snap_delta
		pixel_corner := logical_to_target_pixel(pass, logical_corner)
		vertices[i] = {
			position  = {pixel_corner[0], pixel_corner[1]},
			color     = fcolor,
			tex_coord = uvs[i],
		}
	}

	indices := [6]i32{0, 1, 2, 0, 2, 3}
	if !sdl_check(
		sdl.RenderGeometry(
			draw.host.platform.renderer,
			slot.sdl_texture,
			&vertices[0],
			4,
			&indices[0],
			6,
		),
		"Draw sprite",
	) {
		return false
	}

	clip, has_clip := pass.clip_rect.?
	draw_record_submission(
		draw,
		{
			pipeline     = .Sprite,
			sdl_target   = pass.sdl_target,
			texture      = sprite.region.texture,
			scale_mode   = slot.active_scale_mode,
			blend_mode   = slot.active_blend_mode,
			render_state = draw.active_render_state,
			has_clip     = has_clip,
			clip_rect    = clip,
		},
		true,
	)
	return true
}

// Draw a solid colored quad using the textured sprite pipeline so it can batch
// alongside surrounding sprites. Pass a 1x1 white Sprite_Region inside your sprite
// atlas to merge directly into that atlas's batch, or omit white_region to use the
// host's built-in 1x1 white texture. pivot is in rect-local units relative to top-left.
draw_solid_rect :: proc(
	draw: ^Draw,
	rect: Rect,
	color: Color,
	white_region: Sprite_Region = {},
	rotation: f32 = 0,
	pivot: [2]f32 = {},
	blend: Maybe(Blend_Mode) = nil,
) -> bool {
	region := white_region
	if !texture_handle_valid(region.texture) {
		region = host_white_region(draw.host)
	}

	src_w := region.source.w
	src_h := region.source.h
	if src_w == 0 && src_h == 0 {
		info, ok := texture_info(draw.host, region.texture)
		if !ok {
			fmt.eprintln("draw_solid_rect called with an invalid white_region texture.")
			return false
		}
		src_w = f32(info.width)
		src_h = f32(info.height)
	}
	if src_w <= 0 || src_h <= 0 {
		fmt.eprintln("draw_solid_rect white_region must have positive dimensions.")
		return false
	}

	scale_x := rect.w / src_w
	scale_y := rect.h / src_h
	region.pivot = {
		pivot[0] / scale_x if scale_x != 0 else 0,
		pivot[1] / scale_y if scale_y != 0 else 0,
	}

	return draw_sprite(
		draw,
		{
			region = region,
			transform = {
				position = {rect.x + pivot[0], rect.y + pivot[1]},
				scale    = {scale_x, scale_y},
				rotation = rotation,
			},
			tint  = color,
			blend = blend,
		},
	)
}

// Fill rect in the active pass's coordinate space using SDL's untextured solid path.
// Note: untextured rectangles bind SDL's solid pipeline and split adjacent sprite
// batches; use draw_solid_rect with an atlas white region when batching with sprites.
draw_rect :: proc(draw: ^Draw, rect: Rect, color: Color) -> bool {
	pass := draw_current_pass(draw)
	if pass == nil {
		fmt.eprintln("draw_rect requires an active render pass.")
		return false
	}
	if !draw_clear_material(draw) {
		return false
	}

	renderer := draw.host.platform.renderer
	blend := sdl.BLENDMODE_BLEND if color[3] < 255 else sdl.BLENDMODE_NONE
	if !sdl_check(sdl.SetRenderDrawBlendMode(renderer, blend), "Set rectangle blend") {
		return false
	}

	if pass.use_camera && pass.camera.rotation != 0 {
		snap_delta: [2]f32
		if pass.snap_pixel {
			logical_origin := pass_to_logical(pass, {rect.x, rect.y})
			snap_delta = {
				math.round(logical_origin[0]) - logical_origin[0],
				math.round(logical_origin[1]) - logical_origin[1],
			}
		}

		corners := [4][2]f32{
			{rect.x, rect.y},
			{rect.x + rect.w, rect.y},
			{rect.x + rect.w, rect.y + rect.h},
			{rect.x, rect.y + rect.h},
		}
		fcolor := color_to_sdl_fcolor(color, .Alpha)
		vertices: [4]sdl.Vertex
		for i in 0 ..< 4 {
			logical_corner := pass_to_logical(pass, corners[i]) + snap_delta
			pixel_corner := logical_to_target_pixel(pass, logical_corner)
			vertices[i] = {position = {pixel_corner[0], pixel_corner[1]}, color = fcolor}
		}
		indices := [6]i32{0, 1, 2, 0, 2, 3}
		if !sdl_check(
			sdl.RenderGeometry(renderer, nil, &vertices[0], 4, &indices[0], 6),
			"Draw rotated rectangle",
		) {
			return false
		}
		clip, has_clip := pass.clip_rect.?
		draw_record_submission(
			draw,
			{
				pipeline   = .Primitive,
				sdl_target = pass.sdl_target,
				blend_mode = blend,
				has_clip   = has_clip,
				clip_rect  = clip,
			},
			false,
		)
		return true
	}

	logical_min := pass_to_logical(pass, {rect.x, rect.y})
	logical_max := pass_to_logical(pass, {rect.x + rect.w, rect.y + rect.h})
	if pass.snap_pixel {
		dx := math.round(logical_min[0]) - logical_min[0]
		dy := math.round(logical_min[1]) - logical_min[1]
		logical_min += {dx, dy}
		logical_max += {dx, dy}
	}

	p0 := logical_to_target_pixel(pass, logical_min)
	p1 := logical_to_target_pixel(pass, logical_max)
	bounds := sdl.FRect{
		min(p0[0], p1[0]),
		min(p0[1], p1[1]),
		abs(p1[0] - p0[0]),
		abs(p1[1] - p0[1]),
	}

	if !sdl_check(sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]), "Set rectangle color") ||
	   !sdl_check(sdl.RenderFillRect(renderer, &bounds), "Draw rectangle") {
		return false
	}

	clip, has_clip := pass.clip_rect.?
	draw_record_submission(
		draw,
		{
			pipeline   = .Primitive,
			sdl_target = pass.sdl_target,
			blend_mode = blend,
			has_clip   = has_clip,
			clip_rect  = clip,
		},
		false,
	)
	return true
}

// Draw a 1-pixel wireframe outline around rect in the active pass's coordinate space.
// Untextured line draws split adjacent sprite batches.
draw_rect_outline :: proc(draw: ^Draw, rect: Rect, color: Color) -> bool {
	p0 := [2]f32{rect.x, rect.y}
	p1 := [2]f32{rect.x + rect.w, rect.y}
	p2 := [2]f32{rect.x + rect.w, rect.y + rect.h}
	p3 := [2]f32{rect.x, rect.y + rect.h}

	return(
		draw_line(draw, p0, p1, color) &&
		draw_line(draw, p1, p2, color) &&
		draw_line(draw, p2, p3, color) &&
		draw_line(draw, p3, p0, color) \
	)
}

// Draw a line segment from start to end in the active pass's coordinate space.
// Note: untextured lines bind SDL's solid pipeline and split adjacent sprite batches.
draw_line :: proc(draw: ^Draw, start, end: [2]f32, color: Color) -> bool {
	pass := draw_current_pass(draw)
	if pass == nil {
		fmt.eprintln("draw_line requires an active render pass.")
		return false
	}
	if !draw_clear_material(draw) {
		return false
	}

	logical_start := pass_to_logical(pass, start)
	logical_end := pass_to_logical(pass, end)
	if pass.snap_pixel {
		logical_start = {math.round(logical_start[0]), math.round(logical_start[1])}
		logical_end = {math.round(logical_end[0]), math.round(logical_end[1])}
	}

	p0 := logical_to_target_pixel(pass, logical_start)
	p1 := logical_to_target_pixel(pass, logical_end)

	renderer := draw.host.platform.renderer
	blend := sdl.BLENDMODE_BLEND if color[3] < 255 else sdl.BLENDMODE_NONE
	if !sdl_check(sdl.SetRenderDrawBlendMode(renderer, blend), "Set line blend") ||
	   !sdl_check(sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]), "Set line color") ||
	   !sdl_check(sdl.RenderLine(renderer, p0[0], p0[1], p1[0], p1[1]), "Draw line") {
		return false
	}

	clip, has_clip := pass.clip_rect.?
	draw_record_submission(
		draw,
		{
			pipeline   = .Primitive,
			sdl_target = pass.sdl_target,
			blend_mode = blend,
			has_clip   = has_clip,
			clip_rect  = clip,
		},
		false,
	)
	return true
}

// Draw small diagnostic bitmap text at position in the active pass's coordinate space.
// Scales crisp 8px debug characters by the active pass scale when larger than 1x.
draw_debug_text :: proc(draw: ^Draw, position: [2]f32, text: string, color: Color) -> bool {
	pass := draw_current_pass(draw)
	if pass == nil {
		fmt.eprintln("draw_debug_text requires an active render pass.")
		return false
	}
	if !draw_clear_material(draw) {
		return false
	}

	logical_pos := pass_to_logical(pass, position)
	if pass.snap_pixel {
		logical_pos = {math.round(logical_pos[0]), math.round(logical_pos[1])}
	}
	pixel_pos := logical_to_target_pixel(pass, logical_pos)

	text_scale := pass.view_scale * (camera_zoom(pass.camera) if pass.use_camera else 1)
	if text_scale <= 0 {
		text_scale = 1
	}

	renderer := draw.host.platform.renderer
	label := fmt.ctprintf("%s", text)

	if text_scale != 1 {
		scaled_w := max(i32(math.floor(f32(pass.target_size[0]) / text_scale)), 1)
		scaled_h := max(i32(math.floor(f32(pass.target_size[1]) / text_scale)), 1)
		for scaled_w > 1 && i32(math.ceil(f32(scaled_w) * text_scale)) > pass.target_size[0] {
			scaled_w -= 1
		}
		for scaled_h > 1 && i32(math.ceil(f32(scaled_h) * text_scale)) > pass.target_size[1] {
			scaled_h -= 1
		}
		scaled_vp := sdl.Rect{0, 0, scaled_w, scaled_h}

		if text_scale > 1 {
			if !sdl_check(sdl.SetRenderViewport(renderer, &scaled_vp), "Set debug text viewport") ||
			   !sdl_check(sdl.SetRenderScale(renderer, text_scale, text_scale), "Set debug text scale") {
				return false
			}
		} else {
			if !sdl_check(sdl.SetRenderScale(renderer, text_scale, text_scale), "Set debug text scale") ||
			   !sdl_check(sdl.SetRenderViewport(renderer, &scaled_vp), "Set debug text viewport") {
				return false
			}
		}
		defer {
			_ = sdl.SetRenderScale(renderer, 1, 1)
			_ = apply_render_pass(renderer, pass)
		}

		if clip, has_clip := pass.clip_rect.?; has_clip {
			scaled_clip := sdl.Rect {
				i32(math.floor(clip.x / text_scale)),
				i32(math.floor(clip.y / text_scale)),
				max(i32(math.ceil(clip.w / text_scale)), 0),
				max(i32(math.ceil(clip.h / text_scale)), 0),
			}
			if !sdl_check(sdl.SetRenderClipRect(renderer, &scaled_clip), "Set debug text clip rect") {
				return false
			}
		}

		if !sdl_check(sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]), "Set text color") ||
		   !sdl_check(
				   sdl.RenderDebugText(renderer, pixel_pos[0] / text_scale, pixel_pos[1] / text_scale, label),
				   "Draw debug text",
			   ) {
			return false
		}
	} else {
		if !sdl_check(sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]), "Set text color") ||
		   !sdl_check(sdl.RenderDebugText(renderer, pixel_pos[0], pixel_pos[1], label), "Draw debug text") {
			return false
		}
	}

	clip, has_clip := pass.clip_rect.?
	draw_record_submission(
		draw,
		{
			pipeline   = .Debug_Text,
			sdl_target = pass.sdl_target,
			has_clip   = has_clip,
			clip_rect  = clip,
		},
		false,
	)
	return true
}

// Read back the window backbuffer's rendered pixels as RGBA32 into a newly allocated
// slice (owned by caller, freed with allocator). Must be called inside game.draw
// after closing all passes (pass_depth == 0) and before presentation.
capture_backbuffer_rgba :: proc(
	draw: ^Draw,
	allocator: mem.Allocator,
) -> (
	pixels: []Color,
	width, height: i32,
	ok: bool,
) {
	if draw.pass_depth != 0 {
		fmt.eprintln("capture_backbuffer_rgba must be called after closing all active render passes.")
		return nil, 0, 0, false
	}

	renderer := draw.host.platform.renderer
	surface := sdl.RenderReadPixels(renderer, nil)
	if surface == nil {
		sdl_check(false, "Read backbuffer pixels")
		return nil, 0, 0, false
	}
	defer sdl.DestroySurface(surface)

	rgba := surface
	defer if rgba != surface && rgba != nil {
		sdl.DestroySurface(rgba)
	}
	if surface.format != .RGBA32 {
		rgba = sdl.ConvertSurface(surface, .RGBA32)
		if rgba == nil {
			sdl_check(false, "Convert backbuffer pixels to RGBA32")
			return nil, 0, 0, false
		}
	}

	width = i32(rgba.w)
	height = i32(rgba.h)
	out, err := make([]Color, int(width) * int(height), allocator)
	if err != nil {
		return nil, 0, 0, false
	}

	src_bytes := ([^]u8)(rgba.pixels)
	pitch := int(rgba.pitch)
	row_bytes := int(width) * size_of(Color)
	for y in 0 ..< int(height) {
		mem.copy(&out[y * int(width)], &src_bytes[y * pitch], row_bytes)
	}

	return out, width, height, true
}
