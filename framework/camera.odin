package framework

import "core:math"

Rect :: struct {
	x, y: f32,
	w, h: f32,
}

// Aspect-preserving playable viewport computed in Odin without relying on SDL
// presentation state. All output coordinates are in drawable physical pixels.
Presentation_Viewport :: struct {
	logical_size:  [2]i32, // Requested logical game coordinates (e.g. 640x360).
	output_size:   [2]i32, // Drawable target dimensions in physical pixels.
	rect:          Rect,   // Playable letterboxed/pillarboxed destination rect in output pixels.
	scale:         f32,    // Uniform scale factor from logical units to output pixels.
	integer_scale: bool,   // True when whole-number scaling >= 1 fit inside output_size.
}

// Compute the aspect-preserving presentation viewport mapping logical_size into
// output_size. When prefer_integer_scale is true and output_size is at least as
// large as logical_size, selects the largest whole-number scale >= 1; otherwise
// falls back to a fractional aspect-preserving fit. Returns a zeroed viewport if
// either size has a non-positive dimension.
compute_presentation_viewport :: proc(
	logical_size: [2]i32,
	output_size: [2]i32,
	prefer_integer_scale: bool,
) -> Presentation_Viewport {
	if logical_size[0] <= 0 || logical_size[1] <= 0 || output_size[0] <= 0 || output_size[1] <= 0 {
		return {}
	}

	scale_x := f32(output_size[0]) / f32(logical_size[0])
	scale_y := f32(output_size[1]) / f32(logical_size[1])
	fit_scale := min(scale_x, scale_y)

	scale := fit_scale
	used_integer := false
	if prefer_integer_scale && fit_scale >= 1 {
		scale = math.floor(fit_scale)
		used_integer = true
	}

	dest_w := min(f32(logical_size[0]) * scale, f32(output_size[0]))
	dest_h := min(f32(logical_size[1]) * scale, f32(output_size[1]))
	offset_x := math.floor((f32(output_size[0]) - dest_w) * 0.5)
	offset_y := math.floor((f32(output_size[1]) - dest_h) * 0.5)

	return {
		logical_size  = logical_size,
		output_size   = output_size,
		rect          = {offset_x, offset_y, dest_w, dest_h},
		scale         = scale,
		integer_scale = used_integer,
	}
}

// Convert window_pos (in OS window points) into logical viewport coordinates
// using window_size (in OS window points) and viewport (in drawable pixels).
// Returns the logical coordinates and whether the point lies inside the playable area.
window_to_logical :: proc(
	window_pos: [2]f32,
	window_size: [2]i32,
	viewport: Presentation_Viewport,
) -> (
	logical_pos: [2]f32,
	inside: bool,
) {
	if window_size[0] <= 0 ||
	   window_size[1] <= 0 ||
	   viewport.scale <= 0 ||
	   viewport.logical_size[0] <= 0 ||
	   viewport.logical_size[1] <= 0 {
		return {}, false
	}

	dpi_x := f32(viewport.output_size[0]) / f32(window_size[0])
	dpi_y := f32(viewport.output_size[1]) / f32(window_size[1])
	pixel_pos := [2]f32{window_pos[0] * dpi_x, window_pos[1] * dpi_y}

	logical_pos = {
		(pixel_pos[0] - viewport.rect.x) / viewport.scale,
		(pixel_pos[1] - viewport.rect.y) / viewport.scale,
	}
	inside =
		logical_pos[0] >= 0 &&
		logical_pos[0] < f32(viewport.logical_size[0]) &&
		logical_pos[1] >= 0 &&
		logical_pos[1] < f32(viewport.logical_size[1])

	return logical_pos, inside
}

// Convert logical_pos (in logical viewport coordinates) back into OS window
// points using window_size and viewport. Returns {0, 0} if sizes are invalid.
logical_to_window :: proc(
	logical_pos: [2]f32,
	window_size: [2]i32,
	viewport: Presentation_Viewport,
) -> [2]f32 {
	if window_size[0] <= 0 ||
	   window_size[1] <= 0 ||
	   viewport.output_size[0] <= 0 ||
	   viewport.output_size[1] <= 0 ||
	   viewport.scale <= 0 {
		return {}
	}

	pixel_pos := [2]f32{
		viewport.rect.x + logical_pos[0] * viewport.scale,
		viewport.rect.y + logical_pos[1] * viewport.scale,
	}

	inv_dpi_x := f32(window_size[0]) / f32(viewport.output_size[0])
	inv_dpi_y := f32(window_size[1]) / f32(viewport.output_size[1])
	return {pixel_pos[0] * inv_dpi_x, pixel_pos[1] * inv_dpi_y}
}

// 2D camera mapping Y-up world coordinates (X right, Y up, counter-clockwise rotation)
// into Y-down logical screen space ({0, 0} top-left, {logical_w, logical_h} bottom-right).
// Use camera_centered or camera_bottom_left for standard 2D views.
Camera :: struct {
	position:   [2]f32, // World point anchored at origin (Y-up).
	origin:     [2]f32, // Anchor in logical viewport coordinates (Y-down screen space).
	zoom:       f32,    // Scale factor (> 0). Zero or negative is treated as 1.
	rotation:   f32,    // Counter-clockwise camera rotation in radians (X right, Y up).
	snap_pixel: bool,   // Snap draw placement to whole logical pixels during rendering.
}

// Return a camera whose anchor sits at the center of logical_size.
// With default position = {0, 0}, world origin sits at screen center; pass
// position = {logical_w * 0.5, logical_h * 0.5} to place {0, 0} at bottom-left.
camera_centered :: proc(
	logical_size: [2]i32,
	position: [2]f32 = {},
	zoom: f32 = 1,
	rotation: f32 = 0,
	snap_pixel: bool = false,
) -> Camera {
	return {
		position   = position,
		origin     = {f32(logical_size[0]) * 0.5, f32(logical_size[1]) * 0.5},
		zoom       = zoom,
		rotation   = rotation,
		snap_pixel = snap_pixel,
	}
}

// Return a Y-up camera anchored at the bottom-left corner of logical_size so world
// {0, 0} maps to bottom-left and {logical_w, logical_h} maps to top-right.
camera_bottom_left :: proc(
	logical_size: [2]i32,
	position: [2]f32 = {},
	zoom: f32 = 1,
	rotation: f32 = 0,
	snap_pixel: bool = false,
) -> Camera {
	return {
		position   = position,
		origin     = {0, f32(logical_size[1])},
		zoom       = zoom,
		rotation   = rotation,
		snap_pixel = snap_pixel,
	}
}

// Return camera's effective positive zoom factor, defaulting non-positive values to 1.
camera_zoom :: proc(camera: Camera) -> f32 {
	return camera.zoom if camera.zoom > 0 else 1
}

// Convert world_pos (Y-up world units) to logical screen coordinates (Y-down) using camera.
// Pure transform usable without a window or active renderer pass.
world_to_screen :: proc(camera: Camera, world_pos: [2]f32) -> [2]f32 {
	zoom := camera_zoom(camera)
	delta := world_pos - camera.position

	if camera.rotation == 0 {
		return {camera.origin[0] + delta[0] * zoom, camera.origin[1] - delta[1] * zoom}
	}

	c := math.cos(-camera.rotation)
	s := math.sin(-camera.rotation)
	rotated := [2]f32{
		delta[0] * c - delta[1] * s,
		delta[0] * s + delta[1] * c,
	}
	return {camera.origin[0] + rotated[0] * zoom, camera.origin[1] - rotated[1] * zoom}
}

// Convert screen_pos (Y-down logical screen coordinates) to Y-up world coordinates using camera.
// Exact inverse of world_to_screen; usable without a window or active renderer pass.
screen_to_world :: proc(camera: Camera, screen_pos: [2]f32) -> [2]f32 {
	zoom := camera_zoom(camera)
	unscaled := [2]f32{
		(screen_pos[0] - camera.origin[0]) / zoom,
		-(screen_pos[1] - camera.origin[1]) / zoom,
	}

	if camera.rotation == 0 {
		return unscaled + camera.position
	}

	c := math.cos(camera.rotation)
	s := math.sin(camera.rotation)
	rotated := [2]f32{
		unscaled[0] * c - unscaled[1] * s,
		unscaled[0] * s + unscaled[1] * c,
	}
	return rotated + camera.position
}

// Convert window_pos (in OS window points) directly to world coordinates through
// viewport and camera. Returns the world point and whether it lies inside the
// playable presentation viewport.
window_to_world :: proc(
	window_pos: [2]f32,
	window_size: [2]i32,
	viewport: Presentation_Viewport,
	camera: Camera,
) -> (
	world_pos: [2]f32,
	inside: bool,
) {
	logical_pos, in_bounds := window_to_logical(window_pos, window_size, viewport)
	return screen_to_world(camera, logical_pos), in_bounds
}

// Convert world_pos directly into OS window points through camera and viewport.
world_to_window :: proc(
	world_pos: [2]f32,
	window_size: [2]i32,
	viewport: Presentation_Viewport,
	camera: Camera,
) -> [2]f32 {
	logical_pos := world_to_screen(camera, world_pos)
	return logical_to_window(logical_pos, window_size, viewport)
}

// Convert input's logical pointer position into world coordinates using camera.
// Returns the world position and whether the pointer is inside the playable viewport.
pointer_world_position :: proc(input: Input, camera: Camera) -> (world_pos: [2]f32, inside: bool) {
	if !input.pointer.inside {
		return {}, false
	}

	return screen_to_world(camera, input.pointer.position), true
}
