// Milestone 6 acceptance check and interactive collision sandbox (outside framework/).
//
// Verifies:
// - Generational Entity_Pool handles, slot reuse invalidation, swap-removal compaction,
//   and deferred spawn/destroy lifecycle.
// - Immediate mid-tick exclusion from collision sweeps upon destroy_entity (before flush).
// - Exact rounded-Minkowski circle/AABB sweeps (corner arcs vs naive expanded box near-miss).
// - Flush-adjacent box seam safety (grazing slide and diagonal seam impact -> pure face normal).
// - Fast ball vs thin brick anti-tunnelling, zero movement, start-overlap, grazing hits,
//   supported-query matrix (point, overlap, ray, segment, circle/box sweeps), masks/ignore-self,
//   and game-owned bounce/slide responses.
// - 1,000-entity fixture recording entity and collision candidate/narrow-phase costs.
//
// Usage:
//   .\build\debug\collision.exe            -> Interactive visual sandbox (WASD/mouse, Space ball, F3 stats)
//   .\build\debug\collision.exe --verify   -> Headless automated M6 acceptance checks + 1,000-entity fixture
package main

import "../../framework"
import "core:fmt"
import "core:math"
import "core:math/linalg"
import "core:mem"
import "core:os"
import "core:time"

WORLD_WIDTH :: 640
WORLD_HEIGHT :: 360

MASK_WALL :: framework.Collision_Mask(1 << 0)
MASK_BRICK :: framework.Collision_Mask(1 << 1)
MASK_BUMPER :: framework.Collision_Mask(1 << 2)
MASK_BALL :: framework.Collision_Mask(1 << 3)
MASK_SOLID :: MASK_WALL | MASK_BRICK | MASK_BUMPER

Action :: enum {
	Left,
	Right,
	Up,
	Down,
	Launch_Ball,
	Toggle_Response,
	Reset,
	Quit,
}

Response_Mode :: enum {
	Bounce,
	Slide,
}

Sandbox_Kind :: union {
	Brick_Payload,
	Bumper_Payload,
	Segment_Payload,
	Ball_Payload,
}

Brick_Payload :: struct {
	destructible: bool,
}

Bumper_Payload :: struct {
	radius: f32,
}

Segment_Payload :: struct {
	a: [2]f32,
	b: [2]f32,
}

Ball_Payload :: struct {
	radius: f32,
}

Sandbox_Entity :: struct {
	using header:      framework.Entity_Header,
	position:          [2]f32,
	previous_position: [2]f32,
	velocity:          [2]f32,
	size:              [2]f32,
	color:             framework.Color,
	category:          framework.Collision_Mask,
	kind:              Sandbox_Kind,
}

Sandbox_State :: struct {
	camera:           framework.Camera,
	pool:             framework.Entity_Pool(Sandbox_Entity),
	colliders:        [dynamic]framework.Collider,
	probe_origin:     [2]f32,
	probe_target:     [2]f32,
	probe_radius:     f32,
	probe_hit:        framework.World_Hit,
	probe_has_hit:    bool,
	response_mode:    Response_Mode,
	ball_id:       framework.Entity_Id,
	last_counters: framework.Collision_Counters,
}

approx_eq :: proc(a, b: f32, eps: f32 = 1e-3) -> bool {
	return abs(a - b) <= eps
}

approx_vec2 :: proc(a, b: [2]f32, eps: f32 = 1e-3) -> bool {
	return abs(a[0] - b[0]) <= eps && abs(a[1] - b[1]) <= eps
}

sandbox_entity_collider :: proc(e: Sandbox_Entity) -> (framework.Collider, bool) {
	if .Active not_in e.flags || .Collidable not_in e.flags {
		return {}, false
	}

	shape: framework.Shape
	switch k in e.kind {
	case Brick_Payload:
		shape = framework.aabb_from_center(e.position, e.size * 0.5)
	case Bumper_Payload:
		shape = framework.Circle{center = e.position, radius = k.radius}
	case Segment_Payload:
		shape = framework.Segment{a = k.a, b = k.b}
	case Ball_Payload:
		shape = framework.Circle{center = e.position, radius = k.radius}
	}

	return {
		entity   = e.id,
		shape    = shape,
		category = e.category,
		active   = true,
	}, true
}

build_sandbox_provider :: proc(
	pool: ^framework.Entity_Pool(Sandbox_Entity),
	out: ^[dynamic]framework.Collider,
) -> framework.Linear_Collider_Provider {
	clear(out)
	dense := framework.entity_dense_slice(pool)
	for e, idx in dense {
		if !framework.entity_dense_alive(pool, idx) {
			continue
		}
		if col, ok := sandbox_entity_collider(e); ok {
			append(out, col)
		}
	}
	return {colliders = out[:]}
}

// Compute a game-owned reflection vector given velocity and unit surface normal.
reflect_velocity :: proc(v, normal: [2]f32) -> [2]f32 {
	return v - normal * (2.0 * linalg.dot(v, normal))
}

// Compute a game-owned slide remainder given remaining displacement and unit surface normal.
slide_displacement :: proc(remaining, normal: [2]f32) -> [2]f32 {
	into := linalg.dot(remaining, normal)
	if into < 0 {
		return remaining - normal * into
	}
	return remaining
}

// --- Headless M6 acceptance verification suite ---

verify_entity_pool_lifecycle :: proc() -> bool {
	pool: framework.Entity_Pool(Sandbox_Entity)
	framework.entity_pool_init(&pool, context.allocator, 8)
	defer framework.entity_pool_destroy(&pool)

	a := framework.spawn_entity(&pool, Sandbox_Entity{header = {flags = framework.ENTITY_FLAGS_DEFAULT}, position = {10, 10}})
	b := framework.spawn_entity(&pool, Sandbox_Entity{header = {flags = framework.ENTITY_FLAGS_DEFAULT}, position = {20, 20}})
	c := framework.spawn_entity(&pool, Sandbox_Entity{header = {flags = framework.ENTITY_FLAGS_DEFAULT}, position = {30, 30}})

	if framework.entity_count(&pool) != 3 || !framework.entity_valid(&pool, b) {
		fmt.eprintln("FAIL: initial entity spawn count/validity mismatch.")
		return false
	}

	// Destroy B mid-tick: immediately invalid and flags cleared before flush.
	if !framework.destroy_entity(&pool, b) {
		fmt.eprintln("FAIL: destroy_entity returned false for live entity.")
		return false
	}
	if framework.entity_valid(&pool, b) || framework.entity_get(&pool, b) != nil {
		fmt.eprintln("FAIL: destroyed entity remained valid/accessible before flush.")
		return false
	}
	if framework.entity_count(&pool) != 2 {
		fmt.eprintln("FAIL: live entity_count did not decrement immediately on destroy.")
		return false
	}
	if .Active in pool.dense[1].flags || .Collidable in pool.dense[1].flags {
		fmt.eprintln("FAIL: destroy_entity did not immediately clear .Active/.Collidable flags.")
		return false
	}

	// Deferred spawn while iterating.
	framework.entity_pool_begin_iter(&pool)
	deferred_id := framework.spawn_entity(&pool, Sandbox_Entity{header = {flags = framework.ENTITY_FLAGS_DEFAULT}, position = {40, 40}})
	if !framework.entity_valid(&pool, deferred_id) || len(framework.entity_dense_slice(&pool)) != 3 {
		fmt.eprintln("FAIL: deferred spawn mutated dense storage during active iteration.")
		return false
	}
	framework.entity_pool_end_iter(&pool)

	// Flush compacts B via swap-removal and commits deferred_id.
	framework.flush_entity_pool(&pool)
	if len(framework.entity_dense_slice(&pool)) != 3 || framework.entity_count(&pool) != 3 {
		fmt.eprintln("FAIL: flush_entity_pool did not compact destroyed slot and commit deferred spawn.")
		return false
	}

	ea := framework.entity_get(&pool, a)
	ec := framework.entity_get(&pool, c)
	ed := framework.entity_get(&pool, deferred_id)
	if ea == nil || ec == nil || ed == nil ||
	   !approx_vec2(ea.position, {10, 10}) ||
	   !approx_vec2(ec.position, {30, 30}) ||
	   !approx_vec2(ed.position, {40, 40}) {
		fmt.eprintln("FAIL: swap-removal compaction corrupted surviving entity handles.")
		return false
	}

	// Spawn E: reuses B's freed slot index with an incremented generation.
	e := framework.spawn_entity(&pool, Sandbox_Entity{header = {flags = framework.ENTITY_FLAGS_DEFAULT}, position = {50, 50}})
	if e.index != b.index || e.generation == b.generation {
		fmt.eprintf("FAIL: expected slot reuse with bumped generation (b=%v, e=%v).\n", b, e)
		return false
	}
	if framework.entity_valid(&pool, b) || framework.entity_get(&pool, b) != nil {
		fmt.eprintln("FAIL: stale handle resolved after slot reuse.")
		return false
	}
	ee := framework.entity_get(&pool, e)
	if ee == nil || !approx_vec2(ee.position, {50, 50}) || ee.id != e {
		fmt.eprintln("FAIL: new handle on reused slot did not resolve cleanly.")
		return false
	}

	return true
}

verify_mid_tick_destroy_exclusion :: proc() -> bool {
	pool: framework.Entity_Pool(Sandbox_Entity)
	framework.entity_pool_init(&pool, context.allocator, 8)
	defer framework.entity_pool_destroy(&pool)

	colliders := make([dynamic]framework.Collider, 0, 8)
	defer delete(colliders)

	brick1 := framework.spawn_entity(
		&pool,
		Sandbox_Entity{
			header = {flags = framework.ENTITY_FLAGS_DEFAULT},
			position = {110, 100},
			size = {20, 20},
			category = MASK_BRICK,
			kind = Brick_Payload{destructible = true},
		},
	)
	brick2 := framework.spawn_entity(
		&pool,
		Sandbox_Entity{
			header = {flags = framework.ENTITY_FLAGS_DEFAULT},
			position = {140, 100},
			size = {20, 20},
			category = MASK_BRICK,
			kind = Brick_Payload{destructible = true},
		},
	)

	ball := framework.Circle{center = {80, 100}, radius = 5}
	delta := [2]f32{80, 0}

	prov1 := build_sandbox_provider(&pool, &colliders)
	hit1, ok1 := framework.world_sweep_circle(prov1, ball, delta, {mask = MASK_BRICK})
	if !ok1 || hit1.entity != brick1 {
		fmt.eprintln("FAIL: first sweep did not hit brick1.")
		return false
	}

	// Destroy brick1 mid-tick WITHOUT calling flush_entity_pool.
	_ = framework.destroy_entity(&pool, brick1)

	prov2 := build_sandbox_provider(&pool, &colliders)
	hit2, ok2 := framework.world_sweep_circle(prov2, ball, delta, {mask = MASK_BRICK})
	if !ok2 || hit2.entity != brick2 {
		fmt.eprintf("FAIL: post-destroy same-tick sweep hit %v instead of brick2 (%v).\n", hit2.entity, brick2)
		return false
	}

	framework.flush_entity_pool(&pool)
	if !framework.entity_valid(&pool, brick2) || framework.entity_valid(&pool, brick1) {
		fmt.eprintln("FAIL: post-flush validity mismatch after mid-tick brick destroy.")
		return false
	}

	return true
}

verify_rounded_minkowski_and_seams :: proc() -> bool {
	// 1. Exact 45-degree corner sweep against a single brick [100, 136] x [80, 92].
	box := framework.AABB{min = {100, 80}, max = {136, 92}}
	ball := framework.Circle{center = {80, 60}, radius = 5}
	hit := framework.sweep_circle_aabb(ball, {40, 40}, box)
	inv_sqrt2 := f32(1.0 / math.SQRT_TWO)
	expected_pos := [2]f32{100 - 5 * inv_sqrt2, 80 - 5 * inv_sqrt2}
	expected_norm := [2]f32{-inv_sqrt2, -inv_sqrt2}

	if !hit.hit || hit.feature != .Corner ||
	   !approx_vec2(hit.point, {100, 80}) ||
	   !approx_vec2(hit.position, expected_pos) ||
	   !approx_vec2(hit.normal, expected_norm) {
		fmt.eprintf("FAIL: rounded-Minkowski corner hit mismatch: %v\n", hit)
		return false
	}

	// 2. Near-miss inside the naive expanded AABB [95, 141] x [75, 97]:
	// Path from (94, 77) to (97, 74) passes through (95.5, 75.5) which lies strictly inside
	// [95, 141] x [75, 97], yet its closest distance to corner (100, 80) is 4.5*sqrt(2) = 6.36 > 5.
	near_miss := framework.sweep_circle_aabb({center = {94, 77}, radius = 5}, {3, -3}, box)
	if near_miss.hit {
		fmt.eprintf("FAIL: sweep reported false corner hit inside naive expanded AABB: %v\n", near_miss)
		return false
	}

	// 3. Flush-adjacent brick seams: 3 bricks sharing vertical seams at x = 136 and x = 172.
	flush_colliders := [3]framework.Collider{
		{entity = {0, 1}, shape = framework.AABB{min = {100, 80}, max = {136, 92}}, category = MASK_BRICK, active = true},
		{entity = {1, 1}, shape = framework.AABB{min = {136, 80}, max = {172, 92}}, category = MASK_BRICK, active = true},
		{entity = {2, 1}, shape = framework.AABB{min = {172, 80}, max = {208, 92}}, category = MASK_BRICK, active = true},
	}
	prov := framework.Linear_Collider_Provider{colliders = flush_colliders[:]}

	// 3a. Horizontal grazing slide flush along y = 75 (= 80 - 5) across both internal seams.
	slide_hit, slide_ok := framework.world_sweep_circle(prov, {center = {105, 75}, radius = 5}, {95, 0})
	if slide_ok {
		fmt.eprintf("FAIL: horizontal flush slide snagged on internal seam: %v\n", slide_hit)
		return false
	}

	// 3b. Diagonal impact directly on the internal seam (136, 80).
	seam_hit, seam_ok := framework.world_sweep_circle(prov, {center = {126, 65}, radius = 5}, {20, 20})
	if !seam_ok || !approx_vec2(seam_hit.normal, {0, -1}) || seam_hit.feature != .Face {
		fmt.eprintf("FAIL: diagonal impact on flush seam did not yield pure (0, -1) face normal: %v\n", seam_hit)
		return false
	}

	// 3c. Micro-jittered seam (0.002 px step): neighbor seam clamping still produces pure (0, -1).
	jitter_colliders := [2]framework.Collider{
		{entity = {0, 1}, shape = framework.AABB{min = {100, 80}, max = {136, 92}}, category = MASK_BRICK, active = true},
		{entity = {1, 1}, shape = framework.AABB{min = {136.002, 80}, max = {172.002, 92}}, category = MASK_BRICK, active = true},
	}
	jitter_prov := framework.Linear_Collider_Provider{colliders = jitter_colliders[:]}
	jitter_hit, jitter_ok := framework.world_sweep_circle(jitter_prov, {center = {126, 65}, radius = 5}, {20, 20})
	if !jitter_ok || !approx_vec2(jitter_hit.normal, {0, -1}) {
		fmt.eprintf("FAIL: jittered seam did not clamp to pure (0, -1) normal: %v\n", jitter_hit)
		return false
	}

	return true
}

verify_fast_movement_and_query_matrix :: proc() -> bool {
	// Fast ball vs 2px thin brick (300 px travel in one tick -> 150x brick thickness).
	thin_brick := framework.AABB{min = {200, 50}, max = {202, 150}}
	fast_hit := framework.sweep_circle_aabb({center = {100, 100}, radius = 4}, {300, 0}, thin_brick)
	if !fast_hit.hit || !approx_eq(fast_hit.position[0], 196) || !approx_vec2(fast_hit.normal, {-1, 0}) {
		fmt.eprintf("FAIL: fast ball tunnelled or missed thin brick: %v\n", fast_hit)
		return false
	}

	// Zero movement (separated vs overlapping).
	if framework.sweep_circle_aabb({center = {100, 100}, radius = 4}, {0, 0}, thin_brick).hit {
		fmt.eprintln("FAIL: separated zero-movement sweep reported a hit.")
		return false
	}
	start_ov := framework.sweep_circle_aabb({center = {199, 100}, radius = 4}, {0, 0}, thin_brick)
	if !start_ov.hit || !start_ov.started_overlapping || start_ov.t != 0 {
		fmt.eprintf("FAIL: start-overlap zero-movement sweep mismatch: %v\n", start_ov)
		return false
	}

	// Grazing approach (very shallow descent onto top face).
	top_box := framework.AABB{min = {100, 80}, max = {200, 92}}
	graze := framework.sweep_circle_aabb({center = {110, 74.8}, radius = 5}, {80, 0.5}, top_box)
	if !graze.hit || !approx_vec2(graze.normal, {0, -1}) || !approx_eq(graze.t, 0.4, 1e-2) {
		fmt.eprintf("FAIL: shallow grazing hit mismatch: %v\n", graze)
		return false
	}

	// Point tests.
	if !framework.point_in_circle({10, 13}, {center = {10, 10}, radius = 5}) ||
	   framework.point_in_circle({16, 10}, {center = {10, 10}, radius = 5}) ||
	   !framework.point_in_aabb({150, 85}, top_box) ||
	   framework.point_in_aabb({99, 85}, top_box) {
		fmt.eprintln("FAIL: point containment test failed.")
		return false
	}

	// Static overlaps.
	cc := framework.overlap_circle_circle({center = {0, 0}, radius = 5}, {center = {8, 0}, radius = 5})
	if !cc.hit || !approx_eq(cc.penetration, 2) || !approx_vec2(cc.normal, {-1, 0}) {
		fmt.eprintf("FAIL: overlap_circle_circle mismatch: %v\n", cc)
		return false
	}
	cb := framework.overlap_circle_aabb({center = {98, 86}, radius = 5}, top_box)
	if !cb.hit || !approx_eq(cb.penetration, 3) || !approx_vec2(cb.normal, {-1, 0}) {
		fmt.eprintf("FAIL: overlap_circle_aabb mismatch: %v\n", cb)
		return false
	}
	bb := framework.overlap_aabb_aabb({min = {95, 82}, max = {105, 90}}, top_box)
	if !bb.hit || !approx_eq(bb.penetration, 5) || !approx_vec2(bb.normal, {-1, 0}) {
		fmt.eprintf("FAIL: overlap_aabb_aabb mismatch: %v\n", bb)
		return false
	}

	// Ray & segment casts vs circle, AABB, segment.
	rc := framework.ray_vs_circle({origin = {0, 0}, direction = {1, 0}, max_distance = 50}, {center = {20, 0}, radius = 5})
	if !rc.hit || !approx_eq(rc.distance, 15) || !approx_vec2(rc.normal, {-1, 0}) {
		fmt.eprintf("FAIL: ray_vs_circle mismatch: %v\n", rc)
		return false
	}
	rb := framework.ray_vs_aabb({origin = {80, 86}, direction = {1, 0}, max_distance = 100}, top_box)
	if !rb.hit || !approx_eq(rb.distance, 20) || !approx_vec2(rb.normal, {-1, 0}) {
		fmt.eprintf("FAIL: ray_vs_aabb mismatch: %v\n", rb)
		return false
	}
	rs := framework.ray_vs_segment({origin = {0, 5}, direction = {1, 0}, max_distance = 30}, {a = {10, 0}, b = {10, 10}})
	if !rs.hit || !approx_eq(rs.distance, 10) || !approx_vec2(rs.normal, {-1, 0}) {
		fmt.eprintf("FAIL: ray_vs_segment mismatch: %v\n", rs)
		return false
	}
	ss := framework.segment_vs_segment({a = {0, 0}, b = {10, 10}}, {a = {0, 10}, b = {10, 0}})
	if !ss.hit || !approx_vec2(ss.point, {5, 5}) {
		fmt.eprintf("FAIL: segment_vs_segment mismatch: %v\n", ss)
		return false
	}

	// Swept AABB vs AABB (direct hit + flush slide non-snag).
	moving_box := framework.AABB{min = {50, 80}, max = {60, 90}}
	box_hit := framework.sweep_aabb_aabb(moving_box, {100, 0}, top_box)
	if !box_hit.hit || !approx_eq(box_hit.t, 0.4) || !approx_vec2(box_hit.normal, {-1, 0}) {
		fmt.eprintf("FAIL: sweep_aabb_aabb direct hit mismatch: %v\n", box_hit)
		return false
	}
	flush_box := framework.AABB{min = {100, 70}, max = {110, 80}}
	if framework.sweep_aabb_aabb(flush_box, {50, 0}, top_box).hit {
		fmt.eprintln("FAIL: sweep_aabb_aabb snagged while sliding flush along top face.")
		return false
	}

	// Collision masks & ignore-self filtering + bounce/slide derivation.
	self_id := framework.Entity_Id{index = 1, generation = 1}
	other_id := framework.Entity_Id{index = 2, generation = 1}
	world_cols := [2]framework.Collider{
		{entity = self_id, shape = framework.AABB{min = {100, 80}, max = {120, 100}}, category = MASK_BRICK, active = true},
		{entity = other_id, shape = framework.AABB{min = {130, 80}, max = {150, 100}}, category = MASK_WALL, active = true},
	}
	prov := framework.Linear_Collider_Provider{colliders = world_cols[:]}

	// Ignoring self_id skips MASK_BRICK collider and hits other_id (MASK_WALL).
	mh, mok := framework.world_sweep_circle(prov, {center = {80, 90}, radius = 5}, {80, 0}, {mask = MASK_SOLID, ignore = self_id})
	if !mok || mh.entity != other_id {
		fmt.eprintf("FAIL: ignore-self filter failed (hit=%v, ok=%v).\n", mh.entity, mok)
		return false
	}

	// Mask restricted to MASK_BRICK with self_id ignored hits nothing.
	if _, hit_any := framework.world_sweep_circle(prov, {center = {80, 90}, radius = 5}, {80, 0}, {mask = MASK_BRICK, ignore = self_id}); hit_any {
		fmt.eprintln("FAIL: mask + ignore filter failed to exclude all colliders.")
		return false
	}

	// Bounce & slide calculation from hit normal.
	reflected := reflect_velocity({100, 50}, mh.normal)
	slid := slide_displacement({100, 50}, mh.normal)
	if !approx_vec2(reflected, {-100, 50}) || !approx_vec2(slid, {0, 50}) {
		fmt.eprintf("FAIL: bounce/slide response mismatch: reflected=%v slid=%v\n", reflected, slid)
		return false
	}

	return true
}

verify_1000_entity_fixture :: proc() -> bool {
	ENTITY_TOTAL :: 1000
	COLS :: 40
	ROWS :: 25
	SIM_TICKS :: 60
	QUERIES_PER_TICK :: 16

	pool: framework.Entity_Pool(Sandbox_Entity)
	framework.entity_pool_init(&pool, context.allocator, ENTITY_TOTAL)
	defer framework.entity_pool_destroy(&pool)

	for row in 0 ..< ROWS {
		for col in 0 ..< COLS {
			_ = framework.spawn_entity(
				&pool,
				Sandbox_Entity{
					header = {flags = framework.ENTITY_FLAGS_DEFAULT},
					position = {40 + f32(col) * 14, 40 + f32(row) * 12},
					size = {12, 10},
					category = MASK_BRICK,
					kind = Brick_Payload{destructible = true},
				},
			)
		}
	}

	if framework.entity_count(&pool) != ENTITY_TOTAL {
		fmt.eprintf("FAIL: 1,000-entity fixture spawned %d entities.\n", framework.entity_count(&pool))
		return false
	}

	colliders := make([dynamic]framework.Collider, 0, ENTITY_TOTAL)
	defer delete(colliders)

	counters: framework.Collision_Counters
	start := time.tick_now()

	for tick_idx in 0 ..< SIM_TICKS {
		prov := build_sandbox_provider(&pool, &colliders)
		for q in 0 ..< QUERIES_PER_TICK {
			y := 38 + f32((tick_idx * 7 + q * 19) % (ROWS * 12))
			ball := framework.Circle{center = {20, y}, radius = 4}
			_, _ = framework.world_sweep_circle(prov, ball, {120, 12}, {mask = MASK_BRICK}, &counters)
		}
		free_all(context.temp_allocator)
	}

	elapsed_ms := time.duration_milliseconds(time.tick_since(start))
	expected_queries := u32(SIM_TICKS * QUERIES_PER_TICK)
	expected_candidates := expected_queries * u32(ENTITY_TOTAL)

	if counters.queries != expected_queries ||
	   counters.candidates_checked != expected_candidates ||
	   counters.narrow_phase_tests == 0 ||
	   counters.hits == 0 {
		fmt.eprintf("FAIL: 1,000-entity fixture counters unexpected: %v\n", counters)
		return false
	}

	fmt.printf(
		"1,000-entity fixture (linear): %d entities, %d ticks x %d sweeps = %d queries | candidates=%d, narrow=%d, hits=%d | total=%.2f ms (%.3f ms/tick)\n",
		ENTITY_TOTAL,
		SIM_TICKS,
		QUERIES_PER_TICK,
		counters.queries,
		counters.candidates_checked,
		counters.narrow_phase_tests,
		counters.hits,
		elapsed_ms,
		elapsed_ms / f64(SIM_TICKS),
	)

	// Head-to-head comparison with Spatial_Grid_Provider (must produce identical hits with far fewer candidates).
	grid: framework.Spatial_Grid_Provider
	framework.spatial_grid_init(&grid, context.allocator, 32.0)
	defer framework.spatial_grid_destroy(&grid)

	grid_counters: framework.Collision_Counters
	grid_start := time.tick_now()

	for tick_idx in 0 ..< SIM_TICKS {
		lin_prov := build_sandbox_provider(&pool, &colliders)
		framework.spatial_grid_build(&grid, lin_prov.colliders)
		for q in 0 ..< QUERIES_PER_TICK {
			y := 38 + f32((tick_idx * 7 + q * 19) % (ROWS * 12))
			ball := framework.Circle{center = {20, y}, radius = 4}
			ghit, gok := framework.world_sweep_circle(&grid, ball, {120, 12}, {mask = MASK_BRICK}, &grid_counters)
			if tick_idx == 0 {
				// Spot-check exact parity against linear scan on tick 0.
				lhit, lok := framework.world_sweep_circle(lin_prov, ball, {120, 12}, {mask = MASK_BRICK})
				if lok != gok || (lok && (lhit.entity != ghit.entity || abs(lhit.t - ghit.t) > 1e-4)) {
					fmt.eprintf("FAIL: Spatial_Grid_Provider diverged from linear scan: lin=%v(%v) grid=%v(%v)\n", lhit.entity, lok, ghit.entity, gok)
					return false
				}
			}
		}
		free_all(context.temp_allocator)
	}

	grid_ms := time.duration_milliseconds(time.tick_since(grid_start))
	if grid_counters.queries != expected_queries ||
	   grid_counters.hits != counters.hits ||
	   grid_counters.candidates_checked >= counters.candidates_checked / 5 {
		fmt.eprintf("FAIL: Spatial_Grid_Provider unexpected stats: grid=%v vs linear=%v\n", grid_counters, counters)
		return false
	}

	fmt.printf(
		"1,000-entity fixture (grid32): %d entities, %d ticks x %d sweeps = %d queries | candidates=%d, narrow=%d, hits=%d | total=%.2f ms (%.3f ms/tick)\n",
		ENTITY_TOTAL,
		SIM_TICKS,
		QUERIES_PER_TICK,
		grid_counters.queries,
		grid_counters.candidates_checked,
		grid_counters.narrow_phase_tests,
		grid_counters.hits,
		grid_ms,
		grid_ms / f64(SIM_TICKS),
	)
	return true
}

verify_math2d_and_tweens :: proc() -> bool {
	// 1. 2D vector, shortest-arc angle, damp, spring, rect, and color helpers.
	rot := framework.vec2_rotate({1, 0}, math.PI * 0.5)
	if abs(rot[0]) > 1e-4 || abs(rot[1] - 1) > 1e-4 {
		fmt.eprintf("FAIL: vec2_rotate({1,0}, PI/2) = %v\n", rot)
		return false
	}
	delta := framework.angle_delta(math.PI * 0.9, -math.PI * 0.9)
	if abs(delta - math.PI * 0.2) > 1e-3 {
		fmt.eprintf("FAIL: angle_delta across +/-PI seam = %f\n", delta)
		return false
	}
	damped := framework.damp(framework.Vec2{0, 0}, {100, 0}, 10.0, 0.1)
	if damped[0] <= 50 || damped[0] >= 75 {
		fmt.eprintf("FAIL: damp returned unexpected value %v\n", damped)
		return false
	}
	sv := framework.Vec2{0, 0}
	svel := framework.Vec2{0, 0}
	for _ in 0 ..< 120 {
		framework.spring_step(&sv, &svel, {100, 50}, 200, 28, 1.0 / 60.0)
	}
	if framework.vec2_distance(sv, {100, 50}) > 0.5 {
		fmt.eprintf("FAIL: spring_step did not settle near target: %v\n", sv)
		return false
	}
	inter, hit := framework.rect_intersection({0, 0, 20, 20}, {10, 10, 30, 30})
	if !hit || inter != {10, 10, 10, 10} {
		fmt.eprintf("FAIL: rect_intersection = %v (hit=%v)\n", inter, hit)
		return false
	}
	hsv_red := framework.color_from_hsv(0, 1, 1)
	if hsv_red != {255, 0, 0, 255} {
		fmt.eprintf("FAIL: color_from_hsv(0,1,1) = %v\n", hsv_red)
		return false
	}

	// 2. Value-type Tween(f32) + Reverse.
	tw := framework.tween_make(f32(0), f32(100), duration = 0.5, ease_kind = .Linear, delay = 0.1)
	v0, done0 := framework.tween_step(&tw, 0.05)
	if done0 || v0 != 0 {
		fmt.eprintf("FAIL: delayed tween moved early: v=%f done=%v\n", v0, done0)
		return false
	}
	v1, done1 := framework.tween_step(&tw, 0.30)
	if done1 || abs(v1 - 50) > 1e-2 {
		fmt.eprintf("FAIL: delayed tween midpoint mismatch: v=%f done=%v\n", v1, done1)
		return false
	}
	v2, done2 := framework.tween_step(&tw, 0.30)
	if !done2 || abs(v2 - 100) > 1e-3 {
		fmt.eprintf("FAIL: tween did not finish at target: v=%f done=%v\n", v2, done2)
		return false
	}
	framework.tween_reverse(&tw)
	v3, done3 := framework.tween_step(&tw, 0.5)
	if !done3 || abs(v3 - 0) > 1e-3 {
		fmt.eprintf("FAIL: reversed tween did not return to start: v=%f done=%v\n", v3, done3)
		return false
	}

	// 3. Managed Tween_Group sequences (Vec2 + wait + Vec2) and owner cancellation.
	group: framework.Tween_Group
	framework.tween_group_init(&group, context.allocator, 8)
	defer framework.tween_group_destroy(&group)

	owner := framework.Entity_Id{index = 12, generation = 1}
	h := framework.tween_start_vec2(&group, {0, 0}, {100, 0}, 0.2, .Linear, owner = owner)
	if !framework.tween_then_wait(&group, h, 0.1) || !framework.tween_then_vec2(&group, h, {100, 50}, 0.2, .Linear) {
		fmt.eprintln("FAIL: tween_then_* chain failed.")
		return false
	}
	framework.tween_group_update(&group, 0.25)
	mid_pos, mid_ok := framework.tween_get_vec2(&group, h)
	if !mid_ok || framework.vec2_distance(mid_pos, {100, 0}) > 1e-2 {
		fmt.eprintf("FAIL: sequence wait hold position = %v (ok=%v)\n", mid_pos, mid_ok)
		return false
	}
	framework.tween_group_update(&group, 0.30)
	end_pos, end_ok := framework.tween_get_vec2(&group, h)
	if !end_ok || !framework.tween_is_finished(&group, h) || framework.vec2_distance(end_pos, {100, 50}) > 1e-2 {
		fmt.eprintf("FAIL: sequence final position = %v (ok=%v finished=%v)\n", end_pos, end_ok, framework.tween_is_finished(&group, h))
		return false
	}
	framework.tween_cancel_owner(&group, owner)
	if _, still_ok := framework.tween_get_vec2(&group, h); still_ok {
		fmt.eprintln("FAIL: tween_cancel_owner did not invalidate handle.")
		return false
	}

	return true
}

verify_particles :: proc() -> bool {
	ps: framework.Particle_System
	framework.particles_init(&ps, context.allocator, 64, seed = 42)
	defer framework.particles_destroy(&ps)

	// 1. Burst respects capacity cap and random_start_frame produces multiple distinct start frames.
	flip_cfg := framework.Particle_Config{
		shape              = .Point,
		space              = .World,
		lifetime_min       = 0.5,
		lifetime_max       = 0.5,
		speed_min          = 10,
		speed_max          = 20,
		angle_min_deg      = 0,
		angle_max_deg      = 360,
		size_start_min     = 8,
		size_start_max     = 8,
		frame_count        = 4,
		frame_cols         = 4,
		animate_frames     = true,
		random_start_frame = true,
	}
	spawned := framework.particles_burst(&ps, {10, 20}, flip_cfg, 100)
	if spawned != 64 || framework.particles_count(&ps) != 64 {
		fmt.eprintf("FAIL: particles_burst expected 64 capped particles, got %d / %d\n", spawned, framework.particles_count(&ps))
		return false
	}
	seen_frames: [4]bool
	for i in 0 ..< ps.count {
		sf := ps.particles[i].start_frame
		if sf >= 0 && sf < 4 {
			seen_frames[sf] = true
		}
	}
	distinct_count := 0
	for s in seen_frames {
		if s {
			distinct_count += 1
		}
	}
	if distinct_count < 3 {
		fmt.eprintf("FAIL: random_start_frame expected varied frames across 64 particles, got %d distinct\n", distinct_count)
		return false
	}

	// Expire all burst particles.
	framework.particles_update(&ps, 0.6)
	if framework.particles_count(&ps) != 0 {
		fmt.eprintf("FAIL: expired particles did not swap-remove cleanly (remaining=%d)\n", framework.particles_count(&ps))
		return false
	}

	// 2. Local-space emitter tracks emitter motion cleanly across ticks.
	local_cfg := framework.Particle_Config{
		shape          = .Point,
		space          = .Local,
		emit_rate      = 0,
		lifetime_min   = 2.0,
		lifetime_max   = 2.0,
		speed_min      = 0,
		speed_max      = 0,
		size_start_min = 6,
		size_start_max = 6,
	}
	em := framework.particles_add_emitter(&ps, {100, 100}, local_cfg)
	if !framework.particles_emitter_valid(&ps, em) {
		fmt.eprintln("FAIL: newly added particle emitter handle was invalid.")
		return false
	}
	_ = framework.particles_emitter_burst(&ps, em, 1)
	framework.particles_set_emitter_pos(&ps, em, {140, 125})
	framework.particles_update(&ps, 0.016)
	if ps.count != 1 || abs(ps.particles[0].position[0] - 140) > 1e-3 || abs(ps.particles[0].position[1] - 125) > 1e-3 {
		fmt.eprintf("FAIL: local-space particle did not track emitter shift (pos=%v)\n", ps.particles[0].position)
		return false
	}
	if abs(ps.particles[0].prev_position[0] - 100) > 1e-3 || abs(ps.particles[0].prev_position[1] - 100) > 1e-3 {
		fmt.eprintf("FAIL: local-space particle prev_position not preserved for interpolation (%v)\n", ps.particles[0].prev_position)
		return false
	}

	// 3. Continuous world-space emitter spawns expected rate and removes cleanly.
	_ = framework.particles_remove_emitter(&ps, em)
	if framework.particles_emitter_valid(&ps, em) {
		fmt.eprintln("FAIL: removed particle emitter handle stayed valid.")
		return false
	}
	framework.particles_clear(&ps)
	world_cfg := framework.particle_config_default()
	world_cfg.emit_rate = 60
	world_cfg.lifetime_min = 1.0
	world_cfg.lifetime_max = 1.0
	em2 := framework.particles_add_emitter(&ps, {0, 0}, world_cfg)
	framework.particles_update(&ps, 0.25)
	if framework.particles_count(&ps) < 12 || framework.particles_count(&ps) > 18 {
		fmt.eprintf("FAIL: continuous emitter at 60/s for 0.25s expected ~15 particles, got %d\n", framework.particles_count(&ps))
		return false
	}
	_ = framework.particles_remove_emitter(&ps, em2)

	// 3b. Looping burst emitter fires at cycle start, waits duration, and loops automatically.
	framework.particles_clear(&ps)
	loop_burst := framework.Particle_Config{
		shape          = .Point,
		space          = .World,
		emit_rate      = 0,
		burst_count    = 10,
		duration       = 0.5,
		loop           = true,
		lifetime_min   = 0.2,
		lifetime_max   = 0.2,
		size_start_min = 4,
		size_start_max = 4,
	}
	em_loop := framework.particles_add_emitter(&ps, {0, 0}, loop_burst)
	framework.particles_update(&ps, 0.05) // t=0.05 -> opening burst of 10
	if framework.particles_count(&ps) != 10 {
		fmt.eprintf("FAIL: looping burst expected 10 particles after opening tick, got %d\n", framework.particles_count(&ps))
		return false
	}
	framework.particles_update(&ps, 0.30) // t=0.35 -> particles expired (age 0.30 > 0.20), before cycle wrap (0.5)
	if framework.particles_count(&ps) != 0 {
		fmt.eprintf("FAIL: looping burst expected 0 particles between cycles, got %d\n", framework.particles_count(&ps))
		return false
	}
	framework.particles_update(&ps, 0.20) // t=0.55 -> wrapped past 0.5, fired 2nd cycle burst of 10!
	if framework.particles_count(&ps) != 10 {
		fmt.eprintf("FAIL: looping burst did not fire second cycle burst on wrap (got %d)\n", framework.particles_count(&ps))
		return false
	}
	_ = framework.particles_remove_emitter(&ps, em_loop)

	// 4. Verify .cfg prefab text parses cleanly into Particle_Config via parse_config_text + apply_parsed_config.
	preset_bytes, read_err := os.read_entire_file("examples/tools/particle_creator/presets/fire.cfg", context.temp_allocator)
	if read_err == nil && len(preset_bytes) > 0 {
		parsed, p_err, p_ok := framework.parse_config_text("fire.cfg", string(preset_bytes), context.temp_allocator)
		defer framework.parsed_config_destroy(&parsed)
		if !p_ok {
			fmt.eprintf("FAIL: fire.cfg preset failed to parse: %s\n", p_err)
			return false
		}
		cfg_val := framework.particle_config_default()
		fields, f_err, f_ok := framework.build_config_field_schema(framework.Particle_Config, context.temp_allocator)
		if !f_ok {
			fmt.eprintf("FAIL: Particle_Config reflection failed: %s\n", f_err)
			return false
		}
		a_err, a_ok := framework.apply_parsed_config("fire.cfg", "Particle_Config", &parsed, &cfg_val, fields[:], nil, context.temp_allocator, context.temp_allocator)
		if !a_ok {
			fmt.eprintf("FAIL: fire.cfg apply failed: %s\n", a_err)
			return false
		}
		if cfg_val.visual != .Soft_Glow || cfg_val.blend != .Additive || cfg_val.space != .World || abs(cfg_val.emit_rate - 95) > 1e-3 {
			fmt.eprintf("FAIL: fire.cfg values unexpected: %v\n", cfg_val)
			return false
		}
	}

	return true
}

run_verify :: proc() -> int {
	tracking: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracking, context.allocator)
	context.allocator = mem.tracking_allocator(&tracking)
	defer {
		leaks := len(tracking.allocation_map)
		bad_frees := len(tracking.bad_free_array)
		mem.tracking_allocator_destroy(&tracking)
		if leaks > 0 || bad_frees > 0 {
			fmt.eprintf("FAIL: memory check found %d leaks, %d bad frees.\n", leaks, bad_frees)
			os.exit(1)
		}
	}

	ok := true
	ok = verify_entity_pool_lifecycle() && ok
	ok = verify_mid_tick_destroy_exclusion() && ok
	ok = verify_rounded_minkowski_and_seams() && ok
	ok = verify_fast_movement_and_query_matrix() && ok
	ok = verify_1000_entity_fixture() && ok
	ok = verify_math2d_and_tweens() && ok
	ok = verify_particles() && ok

	free_all(context.temp_allocator)

	if !ok {
		fmt.eprintln("M6 collision verification FAILED.")
		return 1
	}

	fmt.println("M6 collision verification PASSED.")
	return 0
}

// --- Interactive visual sandbox ---

populate_sandbox_world :: proc(state: ^Sandbox_State, host: ^framework.Host) {
	allocators := framework.host_allocators(host)
	framework.reset_world_memory(allocators)
	framework.entity_pool_init(&state.pool, allocators.world_allocator, 64)
	state.colliders = make([dynamic]framework.Collider, 0, 64, allocators.world_allocator)
	state.ball_id = {}

	// Arena walls.
	wall_color := framework.Color{64, 82, 108, 255}
	wall_rects := [4][4]f32{
		{320, 56, 600, 8},  // Top
		{320, 344, 600, 8}, // Bottom
		{24, 200, 8, 296},  // Left
		{616, 200, 8, 296}, // Right
	}
	for w in wall_rects {
		_ = framework.spawn_entity(
			&state.pool,
			Sandbox_Entity{
				header = {flags = framework.ENTITY_FLAGS_DEFAULT},
				position = {w[0], w[1]},
				previous_position = {w[0], w[1]},
				size = {w[2], w[3]},
				color = wall_color,
				category = MASK_WALL,
				kind = Brick_Payload{destructible = false},
			},
		)
	}

	// Row of 5 flush-adjacent bricks (zero gap -> tests seamless sliding & diagonal seam hits).
	flush_colors := [5]framework.Color{
		{239, 68, 68, 255},
		{245, 158, 11, 255},
		{16, 185, 129, 255},
		{59, 130, 246, 255},
		{168, 85, 247, 255},
	}
	for i in 0 ..< 5 {
		pos := [2]f32{180 + f32(i) * 44, 150}
		_ = framework.spawn_entity(
			&state.pool,
			Sandbox_Entity{
				header = {flags = framework.ENTITY_FLAGS_DEFAULT},
				position = pos,
				previous_position = pos,
				size = {44, 18},
				color = flush_colors[i],
				category = MASK_BRICK,
				kind = Brick_Payload{destructible = true},
			},
		)
	}

	// Isolated corner-test brick + thin 2px anti-tunnelling barrier.
	_ = framework.spawn_entity(
		&state.pool,
		Sandbox_Entity{
			header = {flags = framework.ENTITY_FLAGS_DEFAULT},
			position = {455, 220},
			previous_position = {455, 220},
			size = {46, 28},
			color = {251, 191, 36, 255},
			category = MASK_BRICK,
			kind = Brick_Payload{destructible = true},
		},
	)
	_ = framework.spawn_entity(
		&state.pool,
		Sandbox_Entity{
			header = {flags = framework.ENTITY_FLAGS_DEFAULT},
			position = {330, 260},
			previous_position = {330, 260},
			size = {2, 64},
			color = {244, 114, 182, 255},
			category = MASK_WALL,
			kind = Brick_Payload{destructible = false},
		},
	)

	// Circle bumper + diagonal segment wall.
	_ = framework.spawn_entity(
		&state.pool,
		Sandbox_Entity{
			header = {flags = framework.ENTITY_FLAGS_DEFAULT},
			position = {170, 265},
			previous_position = {170, 265},
			color = {56, 189, 248, 255},
			category = MASK_BUMPER,
			kind = Bumper_Payload{radius = 20},
		},
	)
	_ = framework.spawn_entity(
		&state.pool,
		Sandbox_Entity{
			header = {flags = framework.ENTITY_FLAGS_DEFAULT},
			position = {530, 255},
			previous_position = {530, 255},
			color = {52, 211, 153, 255},
			category = MASK_WALL,
			kind = Segment_Payload{a = {500, 290}, b = {565, 235}},
		},
	)

	state.probe_origin = {120, 110}
	state.probe_target = {360, 180}
	state.probe_radius = 8
	framework.host_set_world_diagnostics(host, framework.entity_count(&state.pool))
}

sandbox_init :: proc(state: ^Sandbox_State, host: ^framework.Host) -> bool {
	state.camera = framework.camera_bottom_left({WORLD_WIDTH, WORLD_HEIGHT})
	state.response_mode = .Bounce
	populate_sandbox_world(state, host)
	return true
}

sandbox_update :: proc(state: ^Sandbox_State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Response)) {
		state.response_mode = .Slide if state.response_mode == .Bounce else .Bounce
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset)) {
		populate_sandbox_world(state, host)
		return true
	}

	move_x := framework.action_value(tick.input, framework.Action_Id(Action.Right)) - framework.action_value(tick.input, framework.Action_Id(Action.Left))
	move_y := framework.action_value(tick.input, framework.Action_Id(Action.Down)) - framework.action_value(tick.input, framework.Action_Id(Action.Up))
	state.probe_origin[0] = clamp(state.probe_origin[0] + move_x * 160 * tick.dt, 40, 600)
	state.probe_origin[1] = clamp(state.probe_origin[1] + move_y * 160 * tick.dt, 72, 328)

	if ptr, inside := framework.pointer_world_position(tick.input, state.camera); inside {
		state.probe_target = ptr
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Launch_Ball)) {
		if framework.entity_valid(&state.pool, state.ball_id) {
			_ = framework.destroy_entity(&state.pool, state.ball_id)
		}
		dir := state.probe_target - state.probe_origin
		d_len := math.sqrt(linalg.dot(dir, dir))
		vel := (dir / d_len) * 420 if d_len > 1 else [2]f32{320, 220}
		state.ball_id = framework.spawn_entity(
			&state.pool,
			Sandbox_Entity{
				header = {flags = framework.ENTITY_FLAGS_DEFAULT},
				position = state.probe_origin,
				previous_position = state.probe_origin,
				velocity = vel,
				color = {250, 250, 250, 255},
				category = MASK_BALL,
				kind = Ball_Payload{radius = 5},
			},
		)
	}

	counters: framework.Collision_Counters

	// Advance launched test ball using continuous swept circle queries (up to 4 bounces per tick).
	if ball := framework.entity_get(&state.pool, state.ball_id); ball != nil {
		ball.previous_position = ball.position
		b_radius := ball.kind.(Ball_Payload).radius
		remaining_t: f32 = 1.0

		for _ in 0 ..< 4 {
			if remaining_t <= 1e-4 {
				break
			}

			prov := build_sandbox_provider(&state.pool, &state.colliders)
			step := ball.velocity * (tick.dt * remaining_t)
			hit, ok := framework.world_sweep_circle(
				prov,
				{center = ball.position, radius = b_radius},
				step,
				{mask = MASK_SOLID, ignore = state.ball_id},
				&counters,
			)
			if !ok {
				ball.position += step
				break
			}

			ball.position = hit.position + hit.normal * 0.05
			ball.velocity = reflect_velocity(ball.velocity, hit.normal)
			remaining_t *= (1.0 - hit.t)

			// Destroy hit destructible bricks immediately mid-tick so later sub-steps cannot re-hit them.
			if target := framework.entity_get(&state.pool, hit.entity); target != nil {
				if brick, is_brick := target.kind.(Brick_Payload); is_brick && brick.destructible {
					_ = framework.destroy_entity(&state.pool, hit.entity)
				}
			}
		}
	}

	// Evaluate the interactive swept circle probe from probe_origin -> probe_target.
	prov := build_sandbox_provider(&state.pool, &state.colliders)
	probe_delta := state.probe_target - state.probe_origin
	state.probe_hit, state.probe_has_hit = framework.world_sweep_circle(
		prov,
		{center = state.probe_origin, radius = state.probe_radius},
		probe_delta,
		{mask = MASK_SOLID},
		&counters,
	)

	framework.flush_entity_pool(&state.pool)
	state.last_counters = counters
	framework.host_set_world_diagnostics(host, framework.entity_count(&state.pool), counters)
	return true
}

draw_circle_outline :: proc(draw: ^framework.Draw, center: [2]f32, radius: f32, color: framework.Color) -> bool {
	SEGMENTS :: 24
	prev := center + [2]f32{radius, 0}
	for i in 1 ..= SEGMENTS {
		angle := (f32(i) / f32(SEGMENTS)) * math.TAU
		next := center + [2]f32{math.cos(angle) * radius, math.sin(angle) * radius}
		if !framework.draw_line(draw, prev, next, color) {
			return false
		}
		prev = next
	}
	return true
}

sandbox_draw :: proc(state: ^Sandbox_State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	if !framework.begin_world_pass(target, state.camera, {15, 23, 42, 255}) {
		return false
	}

	// Draw live entities from Entity_Pool.
	dense := framework.entity_dense_slice(&state.pool)
	for e, idx in dense {
		if !framework.entity_dense_alive(&state.pool, idx) {
			continue
		}
		pos := e.previous_position + (e.position - e.previous_position) * frame.alpha
		switch k in e.kind {
		case Brick_Payload:
			r := framework.Rect{pos[0] - e.size[0] * 0.5, pos[1] - e.size[1] * 0.5, e.size[0], e.size[1]}
			if !framework.draw_solid_rect(target, r, e.color) ||
			   !framework.draw_rect_outline(target, r, {226, 232, 240, 140}) {
				return false
			}
		case Bumper_Payload:
			if !draw_circle_outline(target, pos, k.radius, e.color) {
				return false
			}
		case Segment_Payload:
			if !framework.draw_line(target, k.a, k.b, e.color) {
				return false
			}
		case Ball_Payload:
			if !draw_circle_outline(target, pos, k.radius, e.color) {
				return false
			}
		}
	}

	// Draw interactive swept circle probe, impact position, normal, and bounce/slide response.
	if !draw_circle_outline(target, state.probe_origin, state.probe_radius, {125, 211, 252, 255}) {
		return false
	}
	if state.probe_has_hit {
		hit := state.probe_hit
		if !framework.draw_line(target, state.probe_origin, hit.position, {253, 224, 71, 255}) ||
		   !draw_circle_outline(target, hit.position, state.probe_radius, {253, 224, 71, 255}) ||
		   !framework.draw_line(target, hit.point, hit.point + hit.normal * 22, {248, 113, 113, 255}) {
			return false
		}

		rem := (state.probe_target - state.probe_origin) * (1.0 - hit.t)
		resp := reflect_velocity(rem, hit.normal) if state.response_mode == .Bounce else slide_displacement(rem, hit.normal)
		if !framework.draw_line(target, hit.position, hit.position + resp, {74, 222, 128, 255}) {
			return false
		}
	} else {
		if !framework.draw_line(target, state.probe_origin, state.probe_target, {148, 163, 184, 180}) ||
		   !draw_circle_outline(target, state.probe_target, state.probe_radius, {148, 163, 184, 180}) {
			return false
		}
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	ink := framework.Color{216, 228, 242, 255}
	mode_str := "Bounce" if state.response_mode == .Bounce else "Slide"
	hit_str := "No hit"
	if state.probe_has_hit {
		feat := "Face" if state.probe_hit.feature == .Face else "Corner"
		hit_str = fmt.tprintf("Hit (%s) t=%.2f N=(%.2f, %.2f)", feat, state.probe_hit.t, state.probe_hit.normal[0], state.probe_hit.normal[1])
	}

	if !framework.draw_debug_text(target, {20, 8}, "M6 COLLISION & ENTITY POOL SANDBOX", ink) ||
	   !framework.draw_debug_text(target, {20, 20}, "Mouse: Aim sweep | WASD/Arrows: Move origin | Space: Launch ball | M: Mode | R: Reset | F3: Stats", ink) ||
	   !framework.draw_debug_text(target, {20, 32}, fmt.tprintf("Response: %s | %s", mode_str, hit_str), {110, 231, 183, 255}) {
		return false
	}

	return framework.end_screen_pass(target)
}

sandbox_shutdown :: proc(state: ^Sandbox_State, host: ^framework.Host) {
	state.pool = {}
	state.colliders = {}
	framework.reset_world_memory(framework.host_allocators(host))
}

main :: proc() {
	for arg in os.args[1:] {
		if arg == "--verify" {
			os.exit(run_verify())
		}
	}

	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Left), .Key_A},
		{framework.Action_Id(Action.Left), .Key_Left},
		{framework.Action_Id(Action.Right), .Key_D},
		{framework.Action_Id(Action.Right), .Key_Right},
		{framework.Action_Id(Action.Up), .Key_W},
		{framework.Action_Id(Action.Up), .Key_Up},
		{framework.Action_Id(Action.Down), .Key_S},
		{framework.Action_Id(Action.Down), .Key_Down},
		{framework.Action_Id(Action.Launch_Ball), .Key_Space},
		{framework.Action_Id(Action.Toggle_Response), .Key_M},
		{framework.Action_Id(Action.Reset), .Key_R},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	config := framework.Run_Config{
		title          = "MonOdin — Collision & Entity Pool Sandbox",
		width          = WORLD_WIDTH * 2,
		height         = WORLD_HEIGHT * 2,
		tick_hz        = 60,
		logical_width  = WORLD_WIDTH,
		logical_height = WORLD_HEIGHT,
		window_mode    = .Windowed,
		render_mode    = .Direct,
		action_count   = len(Action),
		bindings       = bindings[:],
	}

	game := framework.Game(Sandbox_State){
		init     = sandbox_init,
		update   = sandbox_update,
		draw     = sandbox_draw,
		shutdown = sandbox_shutdown,
	}

	if !framework.run(game, config) {
		os.exit(1)
	}
}
