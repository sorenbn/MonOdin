package framework

import "core:math"
import "core:math/linalg"
import "core:mem"

// 2D collision shapes, narrow-phase tests, linear candidate filtering, and world queries.
// Pure Odin with zero SDL dependency so it can run headlessly.
//
// Supported query matrix:
//   Point tests:
//     - point_in_circle, point_in_aabb
//   Static overlaps (Contact normal points from B toward A):
//     - overlap_circle_circle, overlap_circle_aabb, overlap_aabb_aabb
//   Ray & segment casts (bounded to [0, max_distance] / [a, b], t in [0, 1]):
//     - ray_vs_circle, ray_vs_aabb, ray_vs_segment
//     - segment_vs_circle, segment_vs_aabb, segment_vs_segment
//   Sweeps (continuous time-of-impact t in [0, 1]):
//     - sweep_circle_circle
//     - sweep_circle_aabb    (exact rounded-Minkowski: 4 flat offset faces + 4 corner circles)
//     - sweep_circle_segment (capsule sweep: 2 parallel sides + 2 endpoint circles)
//     - sweep_aabb_aabb      (exact Minkowski slab sweep)
//   World queries (linear candidate filtering + narrow phase + counters):
//     - world_overlap_circle, world_overlap_aabb
//     - world_raycast, world_segment_cast
//     - world_sweep_circle   (with simultaneous-contact tie-breaking & flush-seam normal clamping)
//     - world_sweep_aabb

COLLISION_EPS :: f32(1e-5)
SWEEP_TIE_EPS :: f32(1e-4)
SEAM_EPS :: f32(1e-2)

Circle :: struct {
	center: [2]f32,
	radius: f32,
}

AABB :: struct {
	min: [2]f32,
	max: [2]f32,
}

Segment :: struct {
	a: [2]f32,
	b: [2]f32,
}

// Bounded ray starting at origin along direction up to max_distance world units.
Ray :: struct {
	origin:       [2]f32,
	direction:    [2]f32,
	max_distance: f32,
}

Shape :: union {
	Circle,
	AABB,
	Segment,
}

Contact_Feature :: enum {
	None,
	Face,
	Corner,
}

// Result of a static overlap test between shape A and shape B.
// normal is a unit vector pointing from B toward A (minimum push-out direction for A).
Contact :: struct {
	hit:         bool,
	normal:      [2]f32,
	penetration: f32,
	point:       [2]f32,
}

// Result of a bounded ray or segment cast.
// t is the normalized travel fraction in [0, 1]; distance is in world units.
Cast_Hit :: struct {
	hit:                 bool,
	t:                   f32,
	distance:            f32,
	point:               [2]f32,
	normal:              [2]f32,
	started_overlapping: bool,
}

// Result of a continuous shape sweep along displacement delta.
// position is the swept shape's center at time of impact t in [0, 1].
Sweep_Hit :: struct {
	hit:                 bool,
	t:                   f32,
	position:            [2]f32,
	point:               [2]f32,
	normal:              [2]f32,
	feature:             Contact_Feature,
	started_overlapping: bool,
}

Collision_Mask :: distinct u32

COLLISION_MASK_ALL :: Collision_Mask(0xFFFF_FFFF)

// Static or moving collider entry supplied to world collision queries.
Collider :: struct {
	entity:   Entity_Id,
	shape:    Shape,
	category: Collision_Mask,
	active:   bool,
}

// Filter controlling which colliders participate in a collision query.
Query_Filter :: struct {
	mask:   Collision_Mask,
	ignore: Entity_Id,
}

// Candidate and narrow-phase work counters collected across collision queries.
Collision_Counters :: struct {
	queries:            u32,
	candidates_checked: u32,
	narrow_phase_tests: u32,
	hits:               u32,
}

// World query result combining geometric hit data with the hit collider's entity metadata.
World_Hit :: struct {
	entity:              Entity_Id,
	collider_index:      int,
	category:            Collision_Mask,
	t:                   f32,
	distance:            f32,
	position:            [2]f32,
	point:               [2]f32,
	normal:              [2]f32,
	penetration:         f32,
	feature:             Contact_Feature,
	started_overlapping: bool,
}

// Linear collider candidate provider. Kept separate from narrow-phase geometry so a
// spatial grid can be swapped in without changing narrow-phase code.
Linear_Collider_Provider :: struct {
	colliders: []Collider,
}

Spatial_Grid_Entry :: struct {
	collider_index: i32,
	next:           i32,
}

// Uniform 2D grid broad-phase candidate provider. Reuses backing arrays across rebuilds
// so steady-state ticks perform zero heap allocations and O(1) stamp-based deduplication.
Spatial_Grid_Provider :: struct {
	allocator:   mem.Allocator,
	colliders:   []Collider,
	cell_size:   f32,
	inv_cell:    f32,
	origin:      [2]f32,
	cols:        int,
	rows:        int,
	cell_heads:  [dynamic]i32,
	entries:     [dynamic]Spatial_Grid_Entry,
	visit_marks: [dynamic]u32,
	visit_stamp: u32,
}

// Polymorphic candidate source accepted by all world_* collision queries.
// Existing Linear_Collider_Provider values convert implicitly with zero call-site changes.
Collider_Source :: union {
	Linear_Collider_Provider,
	^Spatial_Grid_Provider,
}

SPATIAL_GRID_MAX_CELLS :: 65536

// Construct an AABB from a center position and half-extents (half_w, half_h).
aabb_from_center :: proc(center: [2]f32, half_extents: [2]f32) -> AABB {
	hx := abs(half_extents[0])
	hy := abs(half_extents[1])
	return {
		min = {center[0] - hx, center[1] - hy},
		max = {center[0] + hx, center[1] + hy},
	}
}

// Construct an AABB from a top-left Rect{x, y, w, h}.
aabb_from_rect :: proc(rect: Rect) -> AABB {
	x0 := min(rect.x, rect.x + rect.w)
	y0 := min(rect.y, rect.y + rect.h)
	x1 := max(rect.x, rect.x + rect.w)
	y1 := max(rect.y, rect.y + rect.h)
	return {min = {x0, y0}, max = {x1, y1}}
}

// Return the center point of box.
aabb_center :: proc(box: AABB) -> [2]f32 {
	return (box.min + box.max) * 0.5
}

// Return the half-extents (half_width, half_height) of box.
aabb_half_extents :: proc(box: AABB) -> [2]f32 {
	return (box.max - box.min) * 0.5
}

// Return box expanded outward on all sides by margin (which may be negative to shrink).
aabb_expand :: proc(box: AABB, margin: [2]f32) -> AABB {
	return {
		min = box.min - margin,
		max = box.max + margin,
	}
}

// Return the smallest AABB containing both a and b.
aabb_union :: proc(a, b: AABB) -> AABB {
	return {
		min = {min(a.min[0], b.min[0]), min(a.min[1], b.min[1])},
		max = {max(a.max[0], b.max[0]), max(a.max[1], b.max[1])},
	}
}

// Return whether two AABBs overlap or touch inclusively (used for conservative broad-phase culling).
aabb_intersects_inclusive :: proc(a, b: AABB) -> bool {
	return a.min[0] <= b.max[0] && a.max[0] >= b.min[0] && a.min[1] <= b.max[1] && a.max[1] >= b.min[1]
}

// Compute the tight world-space AABB enclosing shape.
shape_bounds :: proc(shape: Shape) -> AABB {
	switch s in shape {
	case Circle:
		r := max(s.radius, 0)
		return {
			min = {s.center[0] - r, s.center[1] - r},
			max = {s.center[0] + r, s.center[1] + r},
		}
	case AABB:
		return s
	case Segment:
		return {
			min = {min(s.a[0], s.b[0]), min(s.a[1], s.b[1])},
			max = {max(s.a[0], s.b[0]), max(s.a[1], s.b[1])},
		}
	}
	return {}
}

// Compute a conservative AABB enclosing box as it sweeps by delta, padded by margin.
sweep_bounds :: proc(box: AABB, delta: [2]f32, margin: f32 = SEAM_EPS) -> AABB {
	end_box := AABB{min = box.min + delta, max = box.max + delta}
	return aabb_expand(aabb_union(box, end_box), {margin, margin})
}

// Return whether point lies inside or on the boundary of circle.
point_in_circle :: proc(point: [2]f32, circle: Circle) -> bool {
	if circle.radius < 0 {
		return false
	}
	d := point - circle.center
	return linalg.dot(d, d) <= circle.radius * circle.radius
}

// Return whether point lies inside or on the boundary of box.
point_in_aabb :: proc(point: [2]f32, box: AABB) -> bool {
	return point[0] >= box.min[0] && point[0] <= box.max[0] && point[1] >= box.min[1] && point[1] <= box.max[1]
}

// Test static overlap between circle a and circle b.
// When hit is true, normal points from b toward a and penetration is positive.
overlap_circle_circle :: proc(a, b: Circle) -> Contact {
	if a.radius <= 0 || b.radius <= 0 {
		return {}
	}

	diff := a.center - b.center
	r_sum := a.radius + b.radius
	dist_sq := linalg.dot(diff, diff)
	if dist_sq >= r_sum * r_sum {
		return {}
	}

	dist := math.sqrt(dist_sq)
	normal := [2]f32{0, -1}
	if dist > COLLISION_EPS {
		normal = diff / dist
	}

	return {
		hit         = true,
		normal      = normal,
		penetration = r_sum - dist,
		point       = b.center + normal * b.radius,
	}
}

// Test static overlap between circle and box.
// When hit is true, normal points from box toward circle and penetration is positive.
overlap_circle_aabb :: proc(circle: Circle, box: AABB) -> Contact {
	if circle.radius <= 0 {
		return {}
	}

	closest := [2]f32{
		clamp(circle.center[0], box.min[0], box.max[0]),
		clamp(circle.center[1], box.min[1], box.max[1]),
	}

	diff := circle.center - closest
	dist_sq := linalg.dot(diff, diff)
	r_sq := circle.radius * circle.radius

	// Circle center is strictly outside box.
	if dist_sq > COLLISION_EPS * COLLISION_EPS {
		if dist_sq >= r_sq {
			return {}
		}

		dist := math.sqrt(dist_sq)
		normal := diff / dist
		return {
			hit         = true,
			normal      = normal,
			penetration = circle.radius - dist,
			point       = closest,
		}
	}

	// Circle center lies inside or on the boundary of box; push out along the shallowest face.
	left_d := circle.center[0] - box.min[0]
	right_d := box.max[0] - circle.center[0]
	top_d := circle.center[1] - box.min[1]
	bottom_d := box.max[1] - circle.center[1]

	min_d := left_d
	normal := [2]f32{-1, 0}
	contact_pt := [2]f32{box.min[0], circle.center[1]}

	if right_d < min_d {
		min_d = right_d
		normal = {1, 0}
		contact_pt = {box.max[0], circle.center[1]}
	}
	if top_d < min_d {
		min_d = top_d
		normal = {0, -1}
		contact_pt = {circle.center[0], box.min[1]}
	}
	if bottom_d < min_d {
		min_d = bottom_d
		normal = {0, 1}
		contact_pt = {circle.center[0], box.max[1]}
	}

	return {
		hit         = true,
		normal      = normal,
		penetration = circle.radius + max(min_d, 0),
		point       = contact_pt,
	}
}

// Test static overlap between AABB a and AABB b.
// When hit is true, normal points from b toward a along the minimum-penetration axis.
overlap_aabb_aabb :: proc(a, b: AABB) -> Contact {
	overlap_x := min(a.max[0], b.max[0]) - max(a.min[0], b.min[0])
	if overlap_x <= 0 {
		return {}
	}

	overlap_y := min(a.max[1], b.max[1]) - max(a.min[1], b.min[1])
	if overlap_y <= 0 {
		return {}
	}

	ac := aabb_center(a)
	bc := aabb_center(b)
	mid_x := (max(a.min[0], b.min[0]) + min(a.max[0], b.max[0])) * 0.5
	mid_y := (max(a.min[1], b.min[1]) + min(a.max[1], b.max[1])) * 0.5

	if overlap_x < overlap_y {
		if ac[0] < bc[0] {
			return {hit = true, normal = {-1, 0}, penetration = overlap_x, point = {b.min[0], mid_y}}
		}
		return {hit = true, normal = {1, 0}, penetration = overlap_x, point = {b.max[0], mid_y}}
	}

	if ac[1] < bc[1] {
		return {hit = true, normal = {0, -1}, penetration = overlap_y, point = {mid_x, b.min[1]}}
	}
	return {hit = true, normal = {0, 1}, penetration = overlap_y, point = {mid_x, b.max[1]}}
}

// Test static overlap between circle and a line segment (returns normal pointing from segment toward circle).
overlap_circle_segment :: proc(circle: Circle, seg: Segment) -> Contact {
	if circle.radius <= 0 {
		return {}
	}

	ab := seg.b - seg.a
	ab_len_sq := linalg.dot(ab, ab)
	t: f32 = 0
	if ab_len_sq > COLLISION_EPS * COLLISION_EPS {
		t = clamp(linalg.dot(circle.center - seg.a, ab) / ab_len_sq, 0, 1)
	}

	closest := seg.a + ab * t
	diff := circle.center - closest
	dist_sq := linalg.dot(diff, diff)
	if dist_sq >= circle.radius * circle.radius {
		return {}
	}

	dist := math.sqrt(dist_sq)
	normal := [2]f32{0, -1}
	if dist > COLLISION_EPS {
		normal = diff / dist
	} else if ab_len_sq > COLLISION_EPS * COLLISION_EPS {
		ab_len := math.sqrt(ab_len_sq)
		normal = {-ab[1] / ab_len, ab[0] / ab_len}
	}

	return {
		hit         = true,
		normal      = normal,
		penetration = circle.radius - dist,
		point       = closest,
	}
}

// Convert a bounded Ray into an equivalent Segment; returns false if direction or max_distance is invalid.
ray_to_segment :: proc(ray: Ray) -> (seg: Segment, unit_dir: [2]f32, ok: bool) {
	if ray.max_distance <= 0 {
		return {}, {}, false
	}

	dir_len_sq := linalg.dot(ray.direction, ray.direction)
	if dir_len_sq <= COLLISION_EPS * COLLISION_EPS {
		return {}, {}, false
	}

	unit_dir = ray.direction / math.sqrt(dir_len_sq)
	seg = {
		a = ray.origin,
		b = ray.origin + unit_dir * ray.max_distance,
	}
	return seg, unit_dir, true
}

// Cast a segment from seg.a to seg.b against circle.
// Returns t in [0, 1], world travel distance, impact point, and outward unit normal.
segment_vs_circle :: proc(seg: Segment, circle: Circle) -> Cast_Hit {
	if circle.radius <= 0 {
		return {}
	}

	m := seg.a - circle.center
	r_sq := circle.radius * circle.radius
	c := linalg.dot(m, m) - r_sq

	// Starting inside circle reports an immediate overlap hit at t = 0.
	if c <= 0 {
		dist := math.sqrt(linalg.dot(m, m))
		normal := [2]f32{0, -1}
		if dist > COLLISION_EPS {
			normal = m / dist
		}
		return {
			hit                 = true,
			t                   = 0,
			distance            = 0,
			point               = seg.a,
			normal              = normal,
			started_overlapping = true,
		}
	}

	d := seg.b - seg.a
	a := linalg.dot(d, d)
	if a <= COLLISION_EPS * COLLISION_EPS {
		return {}
	}

	b := linalg.dot(m, d)
	if b > 0 {
		return {}
	}

	disc := b * b - a * c
	if disc < 0 {
		return {}
	}

	t := (-b - math.sqrt(disc)) / a
	if t < 0 {
		t = 0
	}
	if t > 1 {
		return {}
	}

	hit_pt := seg.a + d * t
	n_vec := hit_pt - circle.center
	n_len := math.sqrt(linalg.dot(n_vec, n_vec))
	normal := n_vec / n_len if n_len > COLLISION_EPS else [2]f32{0, -1}

	return {
		hit      = true,
		t        = t,
		distance = t * math.sqrt(a),
		point    = hit_pt,
		normal   = normal,
	}
}

// Cast a bounded ray against circle.
ray_vs_circle :: proc(ray: Ray, circle: Circle) -> Cast_Hit {
	seg, _, ok := ray_to_segment(ray)
	if !ok {
		return {}
	}
	return segment_vs_circle(seg, circle)
}

// Cast a segment from seg.a to seg.b against box using exact slab clipping.
segment_vs_aabb :: proc(seg: Segment, box: AABB) -> Cast_Hit {
	// If the segment starts inside box, report an immediate overlap hit with shallowest outward normal.
	if point_in_aabb(seg.a, box) {
		left_d := seg.a[0] - box.min[0]
		right_d := box.max[0] - seg.a[0]
		top_d := seg.a[1] - box.min[1]
		bottom_d := box.max[1] - seg.a[1]

		min_d := left_d
		normal := [2]f32{-1, 0}
		if right_d < min_d {
			min_d = right_d
			normal = {1, 0}
		}
		if top_d < min_d {
			min_d = top_d
			normal = {0, -1}
		}
		if bottom_d < min_d {
			normal = {0, 1}
		}

		return {
			hit                 = true,
			t                   = 0,
			distance            = 0,
			point               = seg.a,
			normal              = normal,
			started_overlapping = true,
		}
	}

	d := seg.b - seg.a
	d_len := math.sqrt(linalg.dot(d, d))
	if d_len <= COLLISION_EPS {
		return {}
	}

	t_min: f32 = 0
	t_max: f32 = 1
	hit_normal: [2]f32

	// X slab
	if abs(d[0]) <= COLLISION_EPS {
		if seg.a[0] < box.min[0] || seg.a[0] > box.max[0] {
			return {}
		}
	} else {
		inv_dx := 1.0 / d[0]
		t1 := (box.min[0] - seg.a[0]) * inv_dx
		t2 := (box.max[0] - seg.a[0]) * inv_dx
		nx: f32 = -1
		if t1 > t2 {
			t1, t2 = t2, t1
			nx = 1
		}
		if t1 > t_min {
			t_min = t1
			hit_normal = {nx, 0}
		}
		if t2 < t_max {
			t_max = t2
		}
		if t_min > t_max {
			return {}
		}
	}

	// Y slab
	if abs(d[1]) <= COLLISION_EPS {
		if seg.a[1] < box.min[1] || seg.a[1] > box.max[1] {
			return {}
		}
	} else {
		inv_dy := 1.0 / d[1]
		t1 := (box.min[1] - seg.a[1]) * inv_dy
		t2 := (box.max[1] - seg.a[1]) * inv_dy
		ny: f32 = -1
		if t1 > t2 {
			t1, t2 = t2, t1
			ny = 1
		}
		if t1 > t_min {
			t_min = t1
			hit_normal = {0, ny}
		}
		if t2 < t_max {
			t_max = t2
		}
		if t_min > t_max {
			return {}
		}
	}

	if t_min < 0 || t_min > 1 {
		return {}
	}

	return {
		hit      = true,
		t        = t_min,
		distance = t_min * d_len,
		point    = seg.a + d * t_min,
		normal   = hit_normal,
	}
}

// Cast a bounded ray against box.
ray_vs_aabb :: proc(ray: Ray, box: AABB) -> Cast_Hit {
	seg, _, ok := ray_to_segment(ray)
	if !ok {
		return {}
	}
	return segment_vs_aabb(seg, box)
}

// 2D scalar cross product (a.x * b.y - a.y * b.x).
cross2 :: proc(a, b: [2]f32) -> f32 {
	return a[0] * b[1] - a[1] * b[0]
}

// Cast segment a against segment b. Returns hit with normal facing the incoming side of a.
segment_vs_segment :: proc(a, b: Segment) -> Cast_Hit {
	r := a.b - a.a
	s := b.b - b.a
	r_len := math.sqrt(linalg.dot(r, r))
	s_len := math.sqrt(linalg.dot(s, s))
	if r_len <= COLLISION_EPS || s_len <= COLLISION_EPS {
		return {}
	}

	denom := cross2(r, s)
	qp := b.a - a.a

	if abs(denom) <= COLLISION_EPS {
		// Parallel segments: check collinear overlap.
		if abs(cross2(qp, r)) > COLLISION_EPS * r_len {
			return {}
		}

		r_len_sq := r_len * r_len
		t0 := linalg.dot(b.a - a.a, r) / r_len_sq
		t1 := linalg.dot(b.b - a.a, r) / r_len_sq
		if t0 > t1 {
			t0, t1 = t1, t0
		}
		if t1 < 0 || t0 > 1 {
			return {}
		}

		t := max(t0, f32(0))
		normal := -r / r_len
		return {
			hit                 = true,
			t                   = t,
			distance            = t * r_len,
			point               = a.a + r * t,
			normal              = normal,
			started_overlapping = t0 <= 0 && t1 >= 0,
		}
	}

	t := cross2(qp, s) / denom
	u := cross2(qp, r) / denom
	if t < 0 || t > 1 || u < 0 || u > 1 {
		return {}
	}

	// Orient normal to oppose incoming segment direction r.
	normal := [2]f32{-s[1] / s_len, s[0] / s_len}
	if linalg.dot(normal, r) > 0 {
		normal = -normal
	}

	return {
		hit      = true,
		t        = t,
		distance = t * r_len,
		point    = a.a + r * t,
		normal   = normal,
	}
}

// Cast a bounded ray against a line segment.
ray_vs_segment :: proc(ray: Ray, seg: Segment) -> Cast_Hit {
	ray_seg, _, ok := ray_to_segment(ray)
	if !ok {
		return {}
	}
	return segment_vs_segment(ray_seg, seg)
}

// Sweep moving circle along delta against static target circle.
sweep_circle_circle :: proc(circle: Circle, delta: [2]f32, target: Circle) -> Sweep_Hit {
	if circle.radius <= 0 || target.radius <= 0 {
		return {}
	}

	if contact := overlap_circle_circle(circle, target); contact.hit {
		return {
			hit                 = true,
			t                   = 0,
			position            = circle.center,
			point               = contact.point,
			normal              = contact.normal,
			feature             = .Face,
			started_overlapping = true,
		}
	}

	a := linalg.dot(delta, delta)
	if a <= COLLISION_EPS * COLLISION_EPS {
		return {}
	}

	r_sum := circle.radius + target.radius
	m := circle.center - target.center
	b := linalg.dot(m, delta)
	if b >= -COLLISION_EPS {
		return {}
	}

	c := linalg.dot(m, m) - r_sum * r_sum
	disc := b * b - a * c
	if disc < 0 {
		return {}
	}

	t := (-b - math.sqrt(disc)) / a
	if t < -COLLISION_EPS || t > 1 {
		return {}
	}
	t = max(t, f32(0))

	pos := circle.center + delta * t
	diff := pos - target.center
	dist := math.sqrt(linalg.dot(diff, diff))
	normal := diff / dist if dist > COLLISION_EPS else [2]f32{0, -1}
	if linalg.dot(delta, normal) >= -COLLISION_EPS {
		return {}
	}

	return {
		hit      = true,
		t        = t,
		position = pos,
		point    = target.center + normal * target.radius,
		normal   = normal,
		feature  = .Face,
	}
}

// Compare two candidate sweep hits, returning true if candidate should replace best.
// Prefers earlier t; within SWEEP_TIE_EPS, prefers .Face over .Corner and stronger
// head-on approach into the surface normal.
sweep_hit_is_better :: proc(candidate, best: Sweep_Hit, delta: [2]f32) -> bool {
	if !candidate.hit {
		return false
	}
	if !best.hit {
		return true
	}

	dt := candidate.t - best.t
	if dt < -SWEEP_TIE_EPS {
		return true
	}
	if dt > SWEEP_TIE_EPS {
		return false
	}

	if candidate.feature == .Face && best.feature != .Face {
		return true
	}
	if best.feature == .Face && candidate.feature != .Face {
		return false
	}

	// Tie-break equal features by stronger approach against the surface normal.
	cand_approach := linalg.dot(delta, candidate.normal)
	best_approach := linalg.dot(delta, best.normal)
	if abs(cand_approach - best_approach) > COLLISION_EPS {
		return cand_approach < best_approach
	}

	return candidate.t < best.t
}

// Sweep moving circle along delta against a static AABB using the exact rounded-Minkowski
// boundary: 4 flat offset edge segments (feature = .Face) plus 4 exterior corner circles
// of radius circle.radius (feature = .Corner). Avoids the false corner hits of a naive
// rectangularly expanded AABB.
sweep_circle_aabb :: proc(circle: Circle, delta: [2]f32, box: AABB) -> Sweep_Hit {
	if circle.radius <= 0 {
		return {}
	}

	// Check initial overlap at t = 0.
	if contact := overlap_circle_aabb(circle, box); contact.hit {
		feature := Contact_Feature.Face
		on_x_corner := abs(contact.point[0] - box.min[0]) <= COLLISION_EPS || abs(contact.point[0] - box.max[0]) <= COLLISION_EPS
		on_y_corner := abs(contact.point[1] - box.min[1]) <= COLLISION_EPS || abs(contact.point[1] - box.max[1]) <= COLLISION_EPS
		if on_x_corner && on_y_corner && abs(contact.normal[0]) > COLLISION_EPS && abs(contact.normal[1]) > COLLISION_EPS {
			feature = .Corner
		}
		return {
			hit                 = true,
			t                   = 0,
			position            = circle.center,
			point               = contact.point,
			normal              = contact.normal,
			feature             = feature,
			started_overlapping = true,
		}
	}

	delta_len_sq := linalg.dot(delta, delta)
	if delta_len_sq <= COLLISION_EPS * COLLISION_EPS {
		return {}
	}

	r := circle.radius
	p0 := circle.center
	best: Sweep_Hit

	// 1. Test the 4 flat offset edge slabs (each requires approaching velocity dot(delta, N) < 0).
	// Top face (normal = (0, -1)): line y = box.min.y - r, x in [box.min.x, box.max.x].
	if delta[1] > COLLISION_EPS && p0[1] <= box.min[1] - r + COLLISION_EPS {
		t := ((box.min[1] - r) - p0[1]) / delta[1]
		if t >= -COLLISION_EPS && t <= 1 {
			t = max(t, f32(0))
			hx := p0[0] + delta[0] * t
			if hx >= box.min[0] - COLLISION_EPS && hx <= box.max[0] + COLLISION_EPS {
				cand := Sweep_Hit{
					hit      = true,
					t        = t,
					position = p0 + delta * t,
					point    = {clamp(hx, box.min[0], box.max[0]), box.min[1]},
					normal   = {0, -1},
					feature  = .Face,
				}
				if sweep_hit_is_better(cand, best, delta) {
					best = cand
				}
			}
		}
	}

	// Bottom face (normal = (0, 1)): line y = box.max.y + r, x in [box.min.x, box.max.x].
	if delta[1] < -COLLISION_EPS && p0[1] >= box.max[1] + r - COLLISION_EPS {
		t := ((box.max[1] + r) - p0[1]) / delta[1]
		if t >= -COLLISION_EPS && t <= 1 {
			t = max(t, f32(0))
			hx := p0[0] + delta[0] * t
			if hx >= box.min[0] - COLLISION_EPS && hx <= box.max[0] + COLLISION_EPS {
				cand := Sweep_Hit{
					hit      = true,
					t        = t,
					position = p0 + delta * t,
					point    = {clamp(hx, box.min[0], box.max[0]), box.max[1]},
					normal   = {0, 1},
					feature  = .Face,
				}
				if sweep_hit_is_better(cand, best, delta) {
					best = cand
				}
			}
		}
	}

	// Left face (normal = (-1, 0)): line x = box.min.x - r, y in [box.min.y, box.max.y].
	if delta[0] > COLLISION_EPS && p0[0] <= box.min[0] - r + COLLISION_EPS {
		t := ((box.min[0] - r) - p0[0]) / delta[0]
		if t >= -COLLISION_EPS && t <= 1 {
			t = max(t, f32(0))
			hy := p0[1] + delta[1] * t
			if hy >= box.min[1] - COLLISION_EPS && hy <= box.max[1] + COLLISION_EPS {
				cand := Sweep_Hit{
					hit      = true,
					t        = t,
					position = p0 + delta * t,
					point    = {box.min[0], clamp(hy, box.min[1], box.max[1])},
					normal   = {-1, 0},
					feature  = .Face,
				}
				if sweep_hit_is_better(cand, best, delta) {
					best = cand
				}
			}
		}
	}

	// Right face (normal = (1, 0)): line x = box.max.x + r, y in [box.min.y, box.max.y].
	if delta[0] < -COLLISION_EPS && p0[0] >= box.max[0] + r - COLLISION_EPS {
		t := ((box.max[0] + r) - p0[0]) / delta[0]
		if t >= -COLLISION_EPS && t <= 1 {
			t = max(t, f32(0))
			hy := p0[1] + delta[1] * t
			if hy >= box.min[1] - COLLISION_EPS && hy <= box.max[1] + COLLISION_EPS {
				cand := Sweep_Hit{
					hit      = true,
					t        = t,
					position = p0 + delta * t,
					point    = {box.max[0], clamp(hy, box.min[1], box.max[1])},
					normal   = {1, 0},
					feature  = .Face,
				}
				if sweep_hit_is_better(cand, best, delta) {
					best = cand
				}
			}
		}
	}

	// 2. Test the 4 exterior corner arcs of radius r.
	Corner_Def :: struct {
		pos: [2]f32,
		sx:  f32,
		sy:  f32,
	}
	corners := [4]Corner_Def{
		{pos = {box.min[0], box.min[1]}, sx = -1, sy = -1},
		{pos = {box.max[0], box.min[1]}, sx = 1, sy = -1},
		{pos = {box.min[0], box.max[1]}, sx = -1, sy = 1},
		{pos = {box.max[0], box.max[1]}, sx = 1, sy = 1},
	}

	r_sq := r * r
	for corner in corners {
		m := p0 - corner.pos
		b := linalg.dot(m, delta)
		if b >= -COLLISION_EPS {
			continue
		}

		c := linalg.dot(m, m) - r_sq
		disc := b * b - delta_len_sq * c
		if disc < 0 {
			continue
		}

		t := (-b - math.sqrt(disc)) / delta_len_sq
		if t < -COLLISION_EPS || t > 1 {
			continue
		}
		t = max(t, f32(0))

		hit_pos := p0 + delta * t
		// Restrict to the corner's exterior quadrant so interior back-arcs cannot fire.
		if corner.sx * (hit_pos[0] - corner.pos[0]) < -COLLISION_EPS ||
		   corner.sy * (hit_pos[1] - corner.pos[1]) < -COLLISION_EPS {
			continue
		}

		n_vec := hit_pos - corner.pos
		n_len := math.sqrt(linalg.dot(n_vec, n_vec))
		if n_len <= COLLISION_EPS {
			continue
		}
		normal := n_vec / n_len

		// Ignore strictly tangent glides where dot(delta, normal) >= 0.
		if linalg.dot(delta, normal) >= -COLLISION_EPS {
			continue
		}

		cand := Sweep_Hit{
			hit      = true,
			t        = t,
			position = hit_pos,
			point    = corner.pos,
			normal   = normal,
			feature  = .Corner,
		}
		if sweep_hit_is_better(cand, best, delta) {
			best = cand
		}
	}

	return best
}

// Sweep moving circle along delta against a static line segment (capsule boundary:
// 2 parallel offset sides + 2 endpoint circles of radius circle.radius).
sweep_circle_segment :: proc(circle: Circle, delta: [2]f32, seg: Segment) -> Sweep_Hit {
	if circle.radius <= 0 {
		return {}
	}

	if contact := overlap_circle_segment(circle, seg); contact.hit {
		return {
			hit                 = true,
			t                   = 0,
			position            = circle.center,
			point               = contact.point,
			normal              = contact.normal,
			feature             = .Face,
			started_overlapping = true,
		}
	}

	delta_len_sq := linalg.dot(delta, delta)
	if delta_len_sq <= COLLISION_EPS * COLLISION_EPS {
		return {}
	}

	ab := seg.b - seg.a
	ab_len := math.sqrt(linalg.dot(ab, ab))
	best: Sweep_Hit

	// Test the two parallel offset faces when the segment has non-zero length.
	if ab_len > COLLISION_EPS {
		dir := ab / ab_len
		side_normals := [2][2]f32{
			{-dir[1], dir[0]},
			{dir[1], -dir[0]},
		}
		for n in side_normals {
			denom := linalg.dot(delta, n)
			if denom >= -COLLISION_EPS {
				continue
			}

			dist_start := linalg.dot(circle.center - seg.a, n)
			if dist_start < circle.radius - COLLISION_EPS {
				continue
			}

			t := (circle.radius - dist_start) / denom
			if t < -COLLISION_EPS || t > 1 {
				continue
			}
			t = max(t, f32(0))

			pos := circle.center + delta * t
			proj := linalg.dot(pos - seg.a, dir)
			if proj >= -COLLISION_EPS && proj <= ab_len + COLLISION_EPS {
				cand := Sweep_Hit{
					hit      = true,
					t        = t,
					position = pos,
					point    = seg.a + dir * clamp(proj, 0, ab_len),
					normal   = n,
					feature  = .Face,
				}
				if sweep_hit_is_better(cand, best, delta) {
					best = cand
				}
			}
		}
	}

	// Test the two endpoint circles of radius circle.radius.
	endpoints := [2][2]f32{seg.a, seg.b}
	r_sq := circle.radius * circle.radius
	for ep in endpoints {
		m := circle.center - ep
		b := linalg.dot(m, delta)
		if b >= -COLLISION_EPS {
			continue
		}

		c := linalg.dot(m, m) - r_sq
		disc := b * b - delta_len_sq * c
		if disc < 0 {
			continue
		}

		t := (-b - math.sqrt(disc)) / delta_len_sq
		if t < -COLLISION_EPS || t > 1 {
			continue
		}
		t = max(t, f32(0))

		pos := circle.center + delta * t
		n_vec := pos - ep
		n_len := math.sqrt(linalg.dot(n_vec, n_vec))
		if n_len <= COLLISION_EPS {
			continue
		}
		normal := n_vec / n_len
		if linalg.dot(delta, normal) >= -COLLISION_EPS {
			continue
		}

		cand := Sweep_Hit{
			hit      = true,
			t        = t,
			position = pos,
			point    = ep,
			normal   = normal,
			feature  = .Corner,
		}
		if sweep_hit_is_better(cand, best, delta) {
			best = cand
		}
	}

	return best
}

// Sweep moving AABB along delta against static target AABB using Minkowski slab clipping.
sweep_aabb_aabb :: proc(box: AABB, delta: [2]f32, target: AABB) -> Sweep_Hit {
	box_center := aabb_center(box)
	if contact := overlap_aabb_aabb(box, target); contact.hit {
		return {
			hit                 = true,
			t                   = 0,
			position            = box_center,
			point               = contact.point,
			normal              = contact.normal,
			feature             = .Face,
			started_overlapping = true,
		}
	}

	if linalg.dot(delta, delta) <= COLLISION_EPS * COLLISION_EPS {
		return {}
	}

	half := aabb_half_extents(box)
	expanded := aabb_expand(target, half)

	t_enter: f32 = 0
	t_exit: f32 = 1
	hit_normal: [2]f32

	// X slab
	if abs(delta[0]) <= COLLISION_EPS {
		// Strictly inside slab required so sliding flush along an edge does not falsely collide.
		if box_center[0] <= expanded.min[0] + COLLISION_EPS || box_center[0] >= expanded.max[0] - COLLISION_EPS {
			return {}
		}
	} else {
		inv_dx := 1.0 / delta[0]
		t1 := (expanded.min[0] - box_center[0]) * inv_dx
		t2 := (expanded.max[0] - box_center[0]) * inv_dx
		nx: f32 = -1
		if t1 > t2 {
			t1, t2 = t2, t1
			nx = 1
		}
		if t1 > t_enter || (t1 >= 0 && t1 == t_enter && hit_normal == {}) {
			t_enter = t1
			hit_normal = {nx, 0}
		}
		if t2 < t_exit {
			t_exit = t2
		}
		if t_enter > t_exit {
			return {}
		}
	}

	// Y slab
	if abs(delta[1]) <= COLLISION_EPS {
		if box_center[1] <= expanded.min[1] + COLLISION_EPS || box_center[1] >= expanded.max[1] - COLLISION_EPS {
			return {}
		}
	} else {
		inv_dy := 1.0 / delta[1]
		t1 := (expanded.min[1] - box_center[1]) * inv_dy
		t2 := (expanded.max[1] - box_center[1]) * inv_dy
		ny: f32 = -1
		if t1 > t2 {
			t1, t2 = t2, t1
			ny = 1
		}
		if t1 > t_enter || (t1 >= 0 && t1 == t_enter && hit_normal == {}) {
			t_enter = t1
			hit_normal = {0, ny}
		}
		if t2 < t_exit {
			t_exit = t2
		}
		if t_enter > t_exit {
			return {}
		}
	}

	if t_enter < 0 || t_enter > 1 || hit_normal == {} {
		return {}
	}
	if linalg.dot(delta, hit_normal) >= -COLLISION_EPS {
		return {}
	}

	hit_center := box_center + delta * t_enter
	contact_pt := [2]f32{
		clamp(hit_center[0], target.min[0], target.max[0]),
		clamp(hit_center[1], target.min[1], target.max[1]),
	}

	return {
		hit      = true,
		t        = t_enter,
		position = hit_center,
		point    = contact_pt,
		normal   = hit_normal,
		feature  = .Face,
	}
}

// Test whether collider passes active, category mask, and ignore-entity checks.
collider_matches_filter :: proc(collider: Collider, filter: Query_Filter) -> bool {
	if !collider.active {
		return false
	}
	if (collider.category & filter.mask) == 0 {
		return false
	}
	if filter.ignore.generation != 0 && collider.entity == filter.ignore {
		return false
	}
	return true
}

// Initialize a reusable 2D uniform spatial grid broad-phase with cell_size in world units.
spatial_grid_init :: proc(
	grid: ^Spatial_Grid_Provider,
	allocator: mem.Allocator,
	cell_size: f32 = 32.0,
) {
	grid^ = {}
	grid.allocator = allocator
	grid.cell_size = cell_size if cell_size > 1.0 else 32.0
	grid.inv_cell = 1.0 / grid.cell_size
	grid.cell_heads.allocator = allocator
	grid.entries.allocator = allocator
	grid.visit_marks.allocator = allocator
}

// Release all backing arrays owned by grid.
spatial_grid_destroy :: proc(grid: ^Spatial_Grid_Provider) {
	delete(grid.cell_heads)
	delete(grid.entries)
	delete(grid.visit_marks)
	grid^ = {}
}

// Compute the clamped cell index along one axis for world coordinate coord.
spatial_grid_cell_coord :: proc(coord, origin, inv_cell: f32, count: int) -> int {
	c := int(math.floor((coord - origin) * inv_cell))
	return clamp(c, 0, max(count - 1, 0))
}

// Rebuild grid from colliders for the current tick. Reuses allocated array capacity so
// steady-state rebuilds perform zero heap allocations.
spatial_grid_build :: proc(grid: ^Spatial_Grid_Provider, colliders: []Collider) {
	grid.colliders = colliders
	clear(&grid.entries)

	if len(colliders) == 0 {
		grid.cols = 0
		grid.rows = 0
		clear(&grid.cell_heads)
		return
	}

	// Compute tight world bounds across active colliders.
	has_bounds := false
	world_bounds: AABB
	for c in colliders {
		if !c.active {
			continue
		}
		b := shape_bounds(c.shape)
		if !has_bounds {
			world_bounds = b
			has_bounds = true
		} else {
			world_bounds = aabb_union(world_bounds, b)
		}
	}

	if !has_bounds {
		grid.cols = 0
		grid.rows = 0
		clear(&grid.cell_heads)
		return
	}

	// Pad slightly so boundary colliders sit cleanly inside cell ranges.
	world_bounds = aabb_expand(world_bounds, {1, 1})
	span_x := max(world_bounds.max[0] - world_bounds.min[0], grid.cell_size)
	span_y := max(world_bounds.max[1] - world_bounds.min[1], grid.cell_size)

	cell_sz := grid.cell_size
	cols := max(int(math.ceil(span_x / cell_sz)), 1)
	rows := max(int(math.ceil(span_y / cell_sz)), 1)

	// Automatically coarsen cell size if an extreme world span would exceed SPATIAL_GRID_MAX_CELLS.
	for cols * rows > SPATIAL_GRID_MAX_CELLS {
		cell_sz *= 2.0
		cols = max(int(math.ceil(span_x / cell_sz)), 1)
		rows = max(int(math.ceil(span_y / cell_sz)), 1)
	}

	grid.origin = world_bounds.min
	grid.inv_cell = 1.0 / cell_sz
	grid.cols = cols
	grid.rows = rows

	total_cells := cols * rows
	resize(&grid.cell_heads, total_cells)
	for i in 0 ..< total_cells {
		grid.cell_heads[i] = -1
	}

	if len(grid.visit_marks) < len(colliders) {
		old_len := len(grid.visit_marks)
		resize(&grid.visit_marks, len(colliders))
		for i in old_len ..< len(colliders) {
			grid.visit_marks[i] = 0
		}
	}

	// Insert every active collider into all cells overlapped by its AABB.
	for c, idx in colliders {
		if !c.active {
			continue
		}
		b := shape_bounds(c.shape)
		x0 := spatial_grid_cell_coord(b.min[0], grid.origin[0], grid.inv_cell, cols)
		x1 := spatial_grid_cell_coord(b.max[0], grid.origin[0], grid.inv_cell, cols)
		y0 := spatial_grid_cell_coord(b.min[1], grid.origin[1], grid.inv_cell, rows)
		y1 := spatial_grid_cell_coord(b.max[1], grid.origin[1], grid.inv_cell, rows)

		for cy in y0 ..= y1 {
			row_off := cy * cols
			for cx in x0 ..= x1 {
				cell_idx := row_off + cx
				entry_idx := i32(len(grid.entries))
				append(&grid.entries, Spatial_Grid_Entry{collider_index = i32(idx), next = grid.cell_heads[cell_idx]})
				grid.cell_heads[cell_idx] = entry_idx
			}
		}
	}
}

// Collect unique candidate collider indices from a Spatial_Grid_Provider whose cell range,
// active/filter checks, and world AABB overlap query_bounds.
collect_candidates_grid :: proc(
	grid: ^Spatial_Grid_Provider,
	query_bounds: AABB,
	filter: Query_Filter,
	out_indices: ^[dynamic]int,
	counters: ^Collision_Counters = nil,
) -> []int {
	clear(out_indices)
	if grid == nil || grid.cols <= 0 || grid.rows <= 0 || len(grid.colliders) == 0 {
		return out_indices[:]
	}

	// O(1) stamp bump avoids zeroing visit_marks on every query.
	grid.visit_stamp += 1
	if grid.visit_stamp == 0 {
		for i in 0 ..< len(grid.visit_marks) {
			grid.visit_marks[i] = 0
		}
		grid.visit_stamp = 1
	}
	stamp := grid.visit_stamp

	x0 := spatial_grid_cell_coord(query_bounds.min[0], grid.origin[0], grid.inv_cell, grid.cols)
	x1 := spatial_grid_cell_coord(query_bounds.max[0], grid.origin[0], grid.inv_cell, grid.cols)
	y0 := spatial_grid_cell_coord(query_bounds.min[1], grid.origin[1], grid.inv_cell, grid.rows)
	y1 := spatial_grid_cell_coord(query_bounds.max[1], grid.origin[1], grid.inv_cell, grid.rows)

	for cy in y0 ..= y1 {
		row_off := cy * grid.cols
		for cx in x0 ..= x1 {
			entry_idx := grid.cell_heads[row_off + cx]
			for entry_idx >= 0 {
				entry := grid.entries[entry_idx]
				entry_idx = entry.next

				idx := int(entry.collider_index)
				if grid.visit_marks[idx] == stamp {
					continue
				}
				grid.visit_marks[idx] = stamp

				if counters != nil {
					counters.candidates_checked += 1
				}
				collider := grid.colliders[idx]
				if !collider_matches_filter(collider, filter) {
					continue
				}
				if !aabb_intersects_inclusive(shape_bounds(collider.shape), query_bounds) {
					continue
				}
				append(out_indices, idx)
			}
		}
	}

	return out_indices[:]
}

// Extract the underlying collider slice from a Collider_Source.
collider_source_slice :: proc(source: Collider_Source) -> []Collider {
	switch s in source {
	case Linear_Collider_Provider:
		return s.colliders
	case ^Spatial_Grid_Provider:
		return s.colliders if s != nil else nil
	}
	return nil
}

// Dispatch candidate collection to either Linear_Collider_Provider or Spatial_Grid_Provider.
collect_source_candidates :: proc(
	source: Collider_Source,
	query_bounds: AABB,
	filter: Query_Filter,
	out_indices: ^[dynamic]int,
	counters: ^Collision_Counters = nil,
) -> []int {
	switch s in source {
	case Linear_Collider_Provider:
		return collect_candidates(s, query_bounds, filter, out_indices, counters)
	case ^Spatial_Grid_Provider:
		return collect_candidates_grid(s, query_bounds, filter, out_indices, counters)
	}
	clear(out_indices)
	return out_indices[:]
}

// Collect collider indices from provider whose active/filter checks and world AABB
// overlap query_bounds. Clears out_indices and updates counters.candidates_checked.
collect_candidates :: proc(
	provider: Linear_Collider_Provider,
	query_bounds: AABB,
	filter: Query_Filter,
	out_indices: ^[dynamic]int,
	counters: ^Collision_Counters = nil,
) -> []int {
	clear(out_indices)

	for collider, idx in provider.colliders {
		if counters != nil {
			counters.candidates_checked += 1
		}
		if !collider_matches_filter(collider, filter) {
			continue
		}
		if !aabb_intersects_inclusive(shape_bounds(collider.shape), query_bounds) {
			continue
		}
		append(out_indices, idx)
	}

	return out_indices[:]
}

// Clamp internal-seam normal components on a corner hit against an AABB collider when
// an adjacent AABB candidate covers the seam flush along X or Y. Returns false if the
// resulting clamped normal has no remaining approach into the motion (ghost seam hit).
resolve_flush_seam_corner :: proc(
	hit: ^Sweep_Hit,
	hit_collider_index: int,
	delta: [2]f32,
	colliders: []Collider,
	candidate_indices: []int,
) -> bool {
	if hit.feature != .Corner || hit.started_overlapping {
		return true
	}

	corner := hit.point
	n := hit.normal
	clamped := false

	for idx in candidate_indices {
		if idx == hit_collider_index {
			continue
		}
		other_box, is_aabb := colliders[idx].shape.(AABB)
		if !is_aabb {
			continue
		}

		// Leftward normal blocked by a flush neighbor directly to the left of corner.
		if n[0] < -COLLISION_EPS &&
		   abs(other_box.max[0] - corner[0]) <= SEAM_EPS &&
		   corner[1] >= other_box.min[1] - SEAM_EPS &&
		   corner[1] <= other_box.max[1] + SEAM_EPS {
			n[0] = 0
			clamped = true
		}

		// Rightward normal blocked by a flush neighbor directly to the right of corner.
		if n[0] > COLLISION_EPS &&
		   abs(other_box.min[0] - corner[0]) <= SEAM_EPS &&
		   corner[1] >= other_box.min[1] - SEAM_EPS &&
		   corner[1] <= other_box.max[1] + SEAM_EPS {
			n[0] = 0
			clamped = true
		}

		// Upward normal blocked by a flush neighbor directly above corner.
		if n[1] < -COLLISION_EPS &&
		   abs(other_box.max[1] - corner[1]) <= SEAM_EPS &&
		   corner[0] >= other_box.min[0] - SEAM_EPS &&
		   corner[0] <= other_box.max[0] + SEAM_EPS {
			n[1] = 0
			clamped = true
		}

		// Downward normal blocked by a flush neighbor directly below corner.
		if n[1] > COLLISION_EPS &&
		   abs(other_box.min[1] - corner[1]) <= SEAM_EPS &&
		   corner[0] >= other_box.min[0] - SEAM_EPS &&
		   corner[0] <= other_box.max[0] + SEAM_EPS {
			n[1] = 0
			clamped = true
		}
	}

	if !clamped {
		return true
	}

	len_sq := linalg.dot(n, n)
	if len_sq <= COLLISION_EPS * COLLISION_EPS {
		return false
	}

	n = n / math.sqrt(len_sq)
	if linalg.dot(delta, n) >= -COLLISION_EPS {
		return false
	}

	hit.normal = n
	hit.feature = .Face
	return true
}

// Find all colliders overlapping circle and append them into out_hits (cleared first).
world_overlap_circle :: proc(
	provider: Collider_Source,
	circle: Circle,
	out_hits: ^[dynamic]World_Hit,
	filter: Query_Filter = {mask = COLLISION_MASK_ALL},
	counters: ^Collision_Counters = nil,
) -> []World_Hit {
	clear(out_hits)
	if counters != nil {
		counters.queries += 1
	}

	colliders := collider_source_slice(provider)
	candidates := make([dynamic]int, 0, min(len(colliders), 64), context.temp_allocator)
	indices := collect_source_candidates(provider, shape_bounds(circle), filter, &candidates, counters)

	for idx in indices {
		c := colliders[idx]
		if counters != nil {
			counters.narrow_phase_tests += 1
		}

		contact: Contact
		switch s in c.shape {
		case Circle:
			contact = overlap_circle_circle(circle, s)
		case AABB:
			contact = overlap_circle_aabb(circle, s)
		case Segment:
			contact = overlap_circle_segment(circle, s)
		}

		if contact.hit {
			if counters != nil {
				counters.hits += 1
			}
			append(
				out_hits,
				World_Hit{
					entity              = c.entity,
					collider_index      = idx,
					category            = c.category,
					position            = circle.center,
					point               = contact.point,
					normal              = contact.normal,
					penetration         = contact.penetration,
					feature             = .Face,
					started_overlapping = true,
				},
			)
		}
	}

	return out_hits[:]
}

// Find all colliders overlapping box (Circle and AABB shapes) and append into out_hits.
world_overlap_aabb :: proc(
	provider: Collider_Source,
	box: AABB,
	out_hits: ^[dynamic]World_Hit,
	filter: Query_Filter = {mask = COLLISION_MASK_ALL},
	counters: ^Collision_Counters = nil,
) -> []World_Hit {
	clear(out_hits)
	if counters != nil {
		counters.queries += 1
	}

	colliders := collider_source_slice(provider)
	candidates := make([dynamic]int, 0, min(len(colliders), 64), context.temp_allocator)
	indices := collect_source_candidates(provider, box, filter, &candidates, counters)

	for idx in indices {
		c := colliders[idx]
		if counters != nil {
			counters.narrow_phase_tests += 1
		}

		contact: Contact
		switch s in c.shape {
		case AABB:
			contact = overlap_aabb_aabb(box, s)
		case Circle:
			// Flip normal so it points from collider (circle) toward queried box.
			contact = overlap_circle_aabb(s, box)
			if contact.hit {
				contact.normal = -contact.normal
			}
		case Segment:
			// Segment vs AABB overlap via segment cast.
			if ch := segment_vs_aabb(s, box); ch.hit {
				contact = {hit = true, normal = -ch.normal, point = ch.point}
			}
		}

		if contact.hit {
			if counters != nil {
				counters.hits += 1
			}
			append(
				out_hits,
				World_Hit{
					entity              = c.entity,
					collider_index      = idx,
					category            = c.category,
					position            = aabb_center(box),
					point               = contact.point,
					normal              = contact.normal,
					penetration         = contact.penetration,
					feature             = .Face,
					started_overlapping = true,
				},
			)
		}
	}

	return out_hits[:]
}

// Cast a segment against all matching colliders in provider and return the closest hit.
world_segment_cast :: proc(
	provider: Collider_Source,
	seg: Segment,
	filter: Query_Filter = {mask = COLLISION_MASK_ALL},
	counters: ^Collision_Counters = nil,
) -> (
	World_Hit,
	bool,
) {
	if counters != nil {
		counters.queries += 1
	}

	colliders := collider_source_slice(provider)
	candidates := make([dynamic]int, 0, min(len(colliders), 64), context.temp_allocator)
	indices := collect_source_candidates(provider, aabb_expand(shape_bounds(seg), {SEAM_EPS, SEAM_EPS}), filter, &candidates, counters)

	best: World_Hit
	best_t: f32 = 2
	found := false

	for idx in indices {
		c := colliders[idx]
		if counters != nil {
			counters.narrow_phase_tests += 1
		}

		ch: Cast_Hit
		switch s in c.shape {
		case Circle:
			ch = segment_vs_circle(seg, s)
		case AABB:
			ch = segment_vs_aabb(seg, s)
		case Segment:
			ch = segment_vs_segment(seg, s)
		}

		if ch.hit && (!found || ch.t < best_t) {
			found = true
			best_t = ch.t
			best = {
				entity              = c.entity,
				collider_index      = idx,
				category            = c.category,
				t                   = ch.t,
				distance            = ch.distance,
				position            = ch.point,
				point               = ch.point,
				normal              = ch.normal,
				feature             = .Face,
				started_overlapping = ch.started_overlapping,
			}
		}
	}

	if found && counters != nil {
		counters.hits += 1
	}
	return best, found
}

// Cast a bounded ray against all matching colliders in provider and return the closest hit.
world_raycast :: proc(
	provider: Collider_Source,
	ray: Ray,
	filter: Query_Filter = {mask = COLLISION_MASK_ALL},
	counters: ^Collision_Counters = nil,
) -> (
	World_Hit,
	bool,
) {
	seg, _, ok := ray_to_segment(ray)
	if !ok {
		if counters != nil {
			counters.queries += 1
		}
		return {}, false
	}
	return world_segment_cast(provider, seg, filter, counters)
}

// Sweep a moving circle along delta against all matching colliders in provider, returning
// the earliest impact. Applies simultaneous-contact tie-breaking (.Face preferred over
// .Corner within SWEEP_TIE_EPS) and flush-adjacent AABB seam normal clamping so balls
// sliding across or hitting shared brick seams do not snag or deflect off internal edges.
world_sweep_circle :: proc(
	provider: Collider_Source,
	circle: Circle,
	delta: [2]f32,
	filter: Query_Filter = {mask = COLLISION_MASK_ALL},
	counters: ^Collision_Counters = nil,
) -> (
	World_Hit,
	bool,
) {
	if counters != nil {
		counters.queries += 1
	}

	colliders := collider_source_slice(provider)
	query_box := sweep_bounds(shape_bounds(circle), delta, SEAM_EPS)
	candidates := make([dynamic]int, 0, min(len(colliders), 64), context.temp_allocator)
	indices := collect_source_candidates(provider, query_box, filter, &candidates, counters)

	best_sweep: Sweep_Hit
	best_idx := -1
	delta_len := math.sqrt(linalg.dot(delta, delta))

	for idx in indices {
		c := colliders[idx]
		if counters != nil {
			counters.narrow_phase_tests += 1
		}

		sh: Sweep_Hit
		switch s in c.shape {
		case Circle:
			sh = sweep_circle_circle(circle, delta, s)
		case AABB:
			sh = sweep_circle_aabb(circle, delta, s)
			if sh.hit && sh.feature == .Corner {
				if !resolve_flush_seam_corner(&sh, idx, delta, colliders, indices) {
					continue
				}
			}
		case Segment:
			sh = sweep_circle_segment(circle, delta, s)
		}

		if sweep_hit_is_better(sh, best_sweep, delta) {
			best_sweep = sh
			best_idx = idx
		}
	}

	if !best_sweep.hit || best_idx < 0 {
		return {}, false
	}

	if counters != nil {
		counters.hits += 1
	}
	c := colliders[best_idx]
	return {
		entity              = c.entity,
		collider_index      = best_idx,
		category            = c.category,
		t                   = best_sweep.t,
		distance            = best_sweep.t * delta_len,
		position            = best_sweep.position,
		point               = best_sweep.point,
		normal              = best_sweep.normal,
		feature             = best_sweep.feature,
		started_overlapping = best_sweep.started_overlapping,
	}, true
}

// Sweep a moving AABB along delta against all matching AABB colliders in provider and
// return the earliest impact.
world_sweep_aabb :: proc(
	provider: Collider_Source,
	box: AABB,
	delta: [2]f32,
	filter: Query_Filter = {mask = COLLISION_MASK_ALL},
	counters: ^Collision_Counters = nil,
) -> (
	World_Hit,
	bool,
) {
	if counters != nil {
		counters.queries += 1
	}

	colliders := collider_source_slice(provider)
	query_box := sweep_bounds(box, delta, SEAM_EPS)
	candidates := make([dynamic]int, 0, min(len(colliders), 64), context.temp_allocator)
	indices := collect_source_candidates(provider, query_box, filter, &candidates, counters)

	best_sweep: Sweep_Hit
	best_idx := -1
	delta_len := math.sqrt(linalg.dot(delta, delta))

	for idx in indices {
		c := colliders[idx]
		target_box, is_aabb := c.shape.(AABB)
		if !is_aabb {
			continue
		}

		if counters != nil {
			counters.narrow_phase_tests += 1
		}

		sh := sweep_aabb_aabb(box, delta, target_box)
		if sweep_hit_is_better(sh, best_sweep, delta) {
			best_sweep = sh
			best_idx = idx
		}
	}

	if !best_sweep.hit || best_idx < 0 {
		return {}, false
	}

	if counters != nil {
		counters.hits += 1
	}
	c := colliders[best_idx]
	return {
		entity              = c.entity,
		collider_index      = best_idx,
		category            = c.category,
		t                   = best_sweep.t,
		distance            = best_sweep.t * delta_len,
		position            = best_sweep.position,
		point               = best_sweep.point,
		normal              = best_sweep.normal,
		feature             = best_sweep.feature,
		started_overlapping = best_sweep.started_overlapping,
	}, true
}
