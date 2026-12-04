package framework

import "core:math"
import "core:math/linalg"
import "core:math/rand"

// Convenience non-distinct alias for 2D floating-point vectors.
// Fully interchangeable with [2]f32 and core:math/linalg operations.
Vec2 :: [2]f32

// Return the Euclidean length (magnitude) of v.
vec2_length :: #force_inline proc "contextless" (v: Vec2) -> f32 {
	return linalg.length(v)
}

// Return the squared Euclidean length of v (avoids a square root for distance comparisons).
vec2_length_sq :: #force_inline proc "contextless" (v: Vec2) -> f32 {
	return linalg.length2(v)
}

// Return the Euclidean distance between points a and b.
vec2_distance :: #force_inline proc "contextless" (a, b: Vec2) -> f32 {
	return linalg.distance(a, b)
}

// Return the squared Euclidean distance between points a and b.
vec2_distance_sq :: #force_inline proc "contextless" (a, b: Vec2) -> f32 {
	return linalg.length2(b - a)
}

// Return a unit-length copy of v, or {0, 0} when v has zero length (safe against NaN).
vec2_normalize :: #force_inline proc "contextless" (v: Vec2) -> Vec2 {
	return linalg.normalize0(v)
}

// Clamp the length of v to at most max_length while preserving its direction.
vec2_clamp_length :: #force_inline proc "contextless" (v: Vec2, max_length: f32) -> Vec2 {
	if max_length <= 0 {
		return {}
	}
	return linalg.clamp_length(v, max_length)
}

// Return the 2D dot product of a and b.
vec2_dot :: #force_inline proc "contextless" (a, b: Vec2) -> f32 {
	return linalg.dot(a, b)
}

// Return the 2D scalar cross product (determinant) a.x * b.y - a.y * b.x.
// Positive when b is clockwise from a in MonOdin's X-right, Y-down coordinate space.
vec2_cross :: #force_inline proc "contextless" (a, b: Vec2) -> f32 {
	return a[0] * b[1] - a[1] * b[0]
}

// Return the 90-degree clockwise perpendicular vector {-v.y, v.x} in X-right, Y-down space.
vec2_perp :: #force_inline proc "contextless" (v: Vec2) -> Vec2 {
	return {-v[1], v[0]}
}

// Rotate v clockwise by radians in MonOdin's X-right, Y-down coordinate space.
vec2_rotate :: #force_inline proc "contextless" (v: Vec2, radians: f32) -> Vec2 {
	s, c := math.sincos(radians)
	return {v[0] * c - v[1] * s, v[0] * s + v[1] * c}
}

// Return a unit direction vector pointing at radians (0 = +X right, PI/2 = +Y down).
vec2_from_angle :: #force_inline proc "contextless" (radians: f32) -> Vec2 {
	s, c := math.sincos(radians)
	return {c, s}
}

// Return the clockwise angle of v in radians in [-PI, PI] (0 = +X right, PI/2 = +Y down).
vec2_angle :: #force_inline proc "contextless" (v: Vec2) -> f32 {
	return math.atan2(v[1], v[0])
}

// Linearly interpolate between vectors a and b by t (0 returns a, 1 returns b).
vec2_lerp :: #force_inline proc "contextless" (a, b: Vec2, t: f32) -> Vec2 {
	return a + (b - a) * t
}

// Reflect velocity or direction v across unit surface normal.
vec2_reflect :: #force_inline proc "contextless" (v, normal: Vec2) -> Vec2 {
	return linalg.reflect(v, normal)
}

// Wrap an angle in radians into the canonical range (-PI, PI].
angle_wrap :: proc "contextless" (radians: f32) -> f32 {
	a := math.mod(radians + math.PI, math.TAU)
	if a < 0 {
		a += math.TAU
	}
	return a - math.PI
}

// Return the shortest signed angular difference from -> to in radians within (-PI, PI].
angle_delta :: #force_inline proc "contextless" (from, to: f32) -> f32 {
	return angle_wrap(to - from)
}

// Interpolate along the shortest angular arc from from to to (both in radians) by t.
angle_lerp :: #force_inline proc "contextless" (from, to, t: f32) -> f32 {
	return from + angle_delta(from, to) * t
}

// Step an angle in radians from from toward to along the shortest arc by at most max_delta.
angle_move_toward :: proc "contextless" (from, to, max_delta: f32) -> f32 {
	if max_delta <= 0 {
		return from
	}
	delta := angle_delta(from, to)
	if abs(delta) <= max_delta {
		return to
	}
	return from + math.copy_sign(max_delta, delta)
}

// Smoothly approach target from current using frame-rate independent exponential damping.
// lambda controls responsiveness (higher = faster, e.g. 6..18); dt is in seconds.
damp_f32 :: #force_inline proc "contextless" (current, target, lambda, dt: f32) -> f32 {
	if dt <= 0 || lambda <= 0 {
		return current
	}
	return math.lerp(current, target, 1.0 - math.exp(-lambda * dt))
}

// Smoothly approach target vector from current using frame-rate independent exponential damping.
// lambda controls responsiveness (higher = faster); dt is in seconds.
damp_vec2 :: #force_inline proc "contextless" (current, target: Vec2, lambda, dt: f32) -> Vec2 {
	if dt <= 0 || lambda <= 0 {
		return current
	}
	t := 1.0 - math.exp(-lambda * dt)
	return current + (target - current) * t
}

// Smoothly approach target color from current using frame-rate independent exponential damping.
// lambda controls responsiveness (higher = faster); dt is in seconds.
damp_color :: #force_inline proc "contextless" (current, target: Color, lambda, dt: f32) -> Color {
	if dt <= 0 || lambda <= 0 {
		return current
	}
	return color_lerp(current, target, 1.0 - math.exp(-lambda * dt))
}

// Frame-rate independent exponential smoothing for f32, Vec2 ([2]f32), and Color.
damp :: proc {
	damp_f32,
	damp_vec2,
	damp_color,
}

// Move scalar current toward target by at most max_delta without overshooting.
move_toward_f32 :: proc "contextless" (current, target, max_delta: f32) -> f32 {
	if max_delta <= 0 {
		return current
	}
	diff := target - current
	if abs(diff) <= max_delta {
		return target
	}
	return current + math.copy_sign(max_delta, diff)
}

// Move 2D point current toward target by at most max_delta units without overshooting.
move_toward_vec2 :: proc "contextless" (current, target: Vec2, max_delta: f32) -> Vec2 {
	if max_delta <= 0 {
		return current
	}
	diff := target - current
	dist_sq := linalg.length2(diff)
	if dist_sq == 0 || dist_sq <= max_delta * max_delta {
		return target
	}
	return current + diff * (max_delta / math.sqrt(dist_sq))
}

// Move current toward target by at most max_delta without overshooting (f32 or Vec2).
move_toward :: proc {
	move_toward_f32,
	move_toward_vec2,
}

// Advance a damped scalar spring by dt seconds using semi-implicit Euler integration.
// stiffness controls pull strength (e.g. 120..400); damping controls settling (e.g. 12..30).
spring_step_f32 :: proc "contextless" (value, velocity: ^f32, target, stiffness, damping, dt: f32) {
	if value == nil || velocity == nil || dt <= 0 {
		return
	}
	accel := (target - value^) * stiffness - velocity^ * damping
	velocity^ += accel * dt
	value^ += velocity^ * dt
}

// Advance a damped 2D vector spring by dt seconds using semi-implicit Euler integration.
// stiffness controls pull strength (e.g. 120..400); damping controls settling (e.g. 12..30).
spring_step_vec2 :: proc "contextless" (value, velocity: ^Vec2, target: Vec2, stiffness, damping, dt: f32) {
	if value == nil || velocity == nil || dt <= 0 {
		return
	}
	accel := (target - value^) * stiffness - velocity^ * damping
	velocity^ += accel * dt
	value^ += velocity^ * dt
}

// Advance a damped harmonic spring (f32 or Vec2) toward target by dt seconds.
spring_step :: proc {
	spring_step_f32,
	spring_step_vec2,
}

// Build a Rect centered at center with width size[0] and height size[1].
rect_from_center :: #force_inline proc "contextless" (center, size: Vec2) -> Rect {
	return {
		x = center[0] - size[0] * 0.5,
		y = center[1] - size[1] * 0.5,
		w = size[0],
		h = size[1],
	}
}

// Return the center point of rectangle r.
rect_center :: #force_inline proc "contextless" (r: Rect) -> Vec2 {
	return {r.x + r.w * 0.5, r.y + r.h * 0.5}
}

// Return the width and height of rectangle r as a Vec2.
rect_size :: #force_inline proc "contextless" (r: Rect) -> Vec2 {
	return {r.w, r.h}
}

// Return whether point p lies inside rectangle r (inclusive left/top, exclusive right/bottom).
rect_contains :: #force_inline proc "contextless" (r: Rect, p: Vec2) -> bool {
	return p[0] >= r.x && p[0] < r.x + r.w && p[1] >= r.y && p[1] < r.y + r.h
}

// Return whether rectangles a and b have a non-empty overlapping area.
rect_overlaps :: #force_inline proc "contextless" (a, b: Rect) -> bool {
	return a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y
}

// Return the overlapping intersection rectangle of a and b and whether they overlap.
rect_intersection :: proc "contextless" (a, b: Rect) -> (Rect, bool) {
	x0 := max(a.x, b.x)
	y0 := max(a.y, b.y)
	x1 := min(a.x + a.w, b.x + b.w)
	y1 := min(a.y + a.h, b.y + b.h)
	if x1 <= x0 || y1 <= y0 {
		return {}, false
	}
	return {x0, y0, x1 - x0, y1 - y0}, true
}

// Expand rectangle r outward by amount on all four sides (negative values shrink).
rect_expand :: #force_inline proc "contextless" (r: Rect, amount: f32) -> Rect {
	w := max(r.w + amount * 2, f32(0))
	h := max(r.h + amount * 2, f32(0))
	return {r.x - amount, r.y - amount, w, h}
}

// Inset rectangle r inward by amount on all four sides, clamping dimensions to >= 0.
rect_inset :: #force_inline proc "contextless" (r: Rect, amount: f32) -> Rect {
	return rect_expand(r, -amount)
}

// Clamp point p so it stays within rectangle r's bounds.
rect_clamp_point :: #force_inline proc "contextless" (r: Rect, p: Vec2) -> Vec2 {
	return {
		clamp(p[0], r.x, r.x + max(r.w, f32(0))),
		clamp(p[1], r.y, r.y + max(r.h, f32(0))),
	}
}

// Linearly interpolate between rectangles a and b component-wise by t.
rect_lerp :: #force_inline proc "contextless" (a, b: Rect, t: f32) -> Rect {
	return {
		x = math.lerp(a.x, b.x, t),
		y = math.lerp(a.y, b.y, t),
		w = math.lerp(a.w, b.w, t),
		h = math.lerp(a.h, b.h, t),
	}
}

// Convert a Rect (x, y, w, h) to a collision AABB (min, max).
rect_to_aabb :: #force_inline proc "contextless" (r: Rect) -> AABB {
	return {min = {r.x, r.y}, max = {r.x + r.w, r.y + r.h}}
}

// Convert a collision AABB (min, max) to a Rect (x, y, w, h).
aabb_to_rect :: #force_inline proc "contextless" (box: AABB) -> Rect {
	return {x = box.min[0], y = box.min[1], w = box.max[0] - box.min[0], h = box.max[1] - box.min[1]}
}

// Linearly interpolate between RGBA colors a and b by t (clamped to [0..1]).
color_lerp :: #force_inline proc "contextless" (a, b: Color, t: f32) -> Color {
	u := clamp(t, f32(0), f32(1))
	return {
		u8(math.round(math.lerp(f32(a[0]), f32(b[0]), u))),
		u8(math.round(math.lerp(f32(a[1]), f32(b[1]), u))),
		u8(math.round(math.lerp(f32(a[2]), f32(b[2]), u))),
		u8(math.round(math.lerp(f32(a[3]), f32(b[3]), u))),
	}
}

// Return a copy of color c with its alpha channel replaced by alpha (0..255).
color_with_alpha :: #force_inline proc "contextless" (c: Color, alpha: u8) -> Color {
	return {c[0], c[1], c[2], alpha}
}

// Convert HSV color coordinates (hue in degrees [0..360), saturation [0..1], value [0..1])
// plus optional alpha (0..255) into an RGBA Color.
color_from_hsv :: proc "contextless" (h_deg, s, v: f32, alpha: u8 = 255) -> Color {
	sat := clamp(s, f32(0), f32(1))
	val := clamp(v, f32(0), f32(1))
	hue := math.mod(h_deg, f32(360))
	if hue < 0 {
		hue += 360
	}

	c := val * sat
	x := c * (1.0 - abs(math.mod(hue / 60.0, f32(2)) - 1.0))
	m := val - c

	r, g, b: f32
	switch {
	case hue < 60:
		r, g, b = c, x, 0
	case hue < 120:
		r, g, b = x, c, 0
	case hue < 180:
		r, g, b = 0, c, x
	case hue < 240:
		r, g, b = 0, x, c
	case hue < 300:
		r, g, b = x, 0, c
	case:
		r, g, b = c, 0, x
	}

	return {
		u8(clamp(math.round((r + m) * 255.0), f32(0), f32(255))),
		u8(clamp(math.round((g + m) * 255.0), f32(0), f32(255))),
		u8(clamp(math.round((b + m) * 255.0), f32(0), f32(255))),
		alpha,
	}
}

// Return a uniform random f32 in [lo, hi] using gen (defaults to context.random_generator).
rand_range_f32 :: proc(lo, hi: f32, gen := context.random_generator) -> f32 {
	if hi <= lo {
		return lo
	}
	return rand.float32_range(lo, hi, gen)
}

// Return a uniform random integer in the inclusive range [lo, hi] using gen.
rand_range_int :: proc(lo, hi: int, gen := context.random_generator) -> int {
	if hi <= lo {
		return lo
	}
	return lo + rand.int_max(hi - lo + 1, gen)
}

// Return a uniformly distributed 2D unit direction vector using gen.
rand_unit_vec2 :: proc(gen := context.random_generator) -> Vec2 {
	return vec2_from_angle(rand.float32_range(0, math.TAU, gen))
}

// Return a uniformly distributed random point inside a circle of radius centered at {0, 0}.
rand_point_in_circle :: proc(radius: f32, gen := context.random_generator) -> Vec2 {
	if radius <= 0 {
		return {}
	}
	angle := rand.float32_range(0, math.TAU, gen)
	dist := math.sqrt(rand.float32(gen)) * radius
	return vec2_from_angle(angle) * dist
}
