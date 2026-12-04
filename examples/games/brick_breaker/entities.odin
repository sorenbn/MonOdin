package main

import "../../../framework"

LAYER_WALL :: framework.Collision_Mask(1 << 0)
LAYER_PADDLE :: framework.Collision_Mask(1 << 1)
LAYER_BRICK :: framework.Collision_Mask(1 << 2)
LAYER_BALL :: framework.Collision_Mask(1 << 3)
LAYER_BALL_TARGETS :: LAYER_WALL | LAYER_PADDLE | LAYER_BRICK

// Sentinel IDs for the three static arena walls so collision hits identify them cleanly.
WALL_ID_TOP :: framework.Entity_Id{index = 0xFFFF_FF01, generation = 1}
WALL_ID_LEFT :: framework.Entity_Id{index = 0xFFFF_FF02, generation = 1}
WALL_ID_RIGHT :: framework.Entity_Id{index = 0xFFFF_FF03, generation = 1}

Play_State :: enum {
	Ready,
	Playing,
	Won,
	Lost,
}

Paddle_Data :: struct {
	width:  f32,
	height: f32,
}

Ball_Data :: struct {
	radius:   f32,
	anim:     framework.Animation_Player,
	launched: bool,
}

Brick_Data :: struct {
	row:    int,
	col:    int,
	hp:     int,
	max_hp: int,
	points: int,
}

Effect_Data :: struct {
	lifetime:   f32,
	age:        f32,
	start_size: [2]f32,
}

// Single-level tagged union holding kind-specific payload data for showcase entities.
Entity_Kind :: union {
	Paddle_Data,
	Ball_Data,
	Brick_Data,
	Effect_Data,
}

// Concrete brick-breaker entity stored contiguously inside framework.Entity_Pool(Entity).
// Embeds Entity_Header so spawn_entity populates `id` and destroy_entity clears
// .Active and .Collidable immediately before deferred compaction.
Entity :: struct {
	using header:      framework.Entity_Header,
	position:          [2]f32,
	previous_position: [2]f32,
	velocity:          [2]f32,
	size:              [2]f32,
	tint:              framework.Color,
	collision_layer:   framework.Collision_Mask,
	kind:              Entity_Kind,
}

// Interpolate entity's render position between previous_position and position by alpha.
entity_interpolated_position :: proc(e: Entity, alpha: f32) -> [2]f32 {
	return e.previous_position + (e.position - e.previous_position) * alpha
}

// Build a framework.Collider from a live entity's current position and shape payload.
// Returns false when the entity is inactive, non-collidable, or an effect.
entity_collider :: proc(e: Entity) -> (framework.Collider, bool) {
	if .Active not_in e.flags || .Collidable not_in e.flags {
		return {}, false
	}

	shape: framework.Shape
	switch k in e.kind {
	case Paddle_Data:
		shape = framework.aabb_from_center(e.position, {k.width * 0.5, k.height * 0.5})
	case Ball_Data:
		shape = framework.Circle{center = e.position, radius = k.radius}
	case Brick_Data:
		shape = framework.aabb_from_center(e.position, e.size * 0.5)
	case Effect_Data:
		return {}, false
	}

	return {
		entity   = e.id,
		shape    = shape,
		category = e.collision_layer,
		active   = true,
	}, true
}

// Gather static arena wall colliders and all live collidable entities from pool into out
// (cleared first) and return a Linear_Collider_Provider for world collision queries.
collect_arena_colliders :: proc(
	pool: ^framework.Entity_Pool(Entity),
	out: ^[dynamic]framework.Collider,
) -> framework.Linear_Collider_Provider {
	clear(out)

	// Extended wall thickness prevents fast sweeps or start-overlaps from ever popping outside.
	WALL_BACKING :: f32(32)
	inner_left := ARENA_MARGIN_X + WALL_THICKNESS
	inner_right := f32(GAME_WIDTH) - ARENA_MARGIN_X - WALL_THICKNESS
	inner_top := ARENA_TOP + WALL_THICKNESS
	wall_bottom := ARENA_BOTTOM + 32

	append(
		out,
		framework.Collider{
			entity   = WALL_ID_TOP,
			shape    = framework.AABB{min = {inner_left - WALL_BACKING, inner_top - WALL_BACKING}, max = {inner_right + WALL_BACKING, inner_top}},
			category = LAYER_WALL,
			active   = true,
		},
	)
	append(
		out,
		framework.Collider{
			entity   = WALL_ID_LEFT,
			shape    = framework.AABB{min = {inner_left - WALL_BACKING, inner_top - WALL_BACKING}, max = {inner_left, wall_bottom}},
			category = LAYER_WALL,
			active   = true,
		},
	)
	append(
		out,
		framework.Collider{
			entity   = WALL_ID_RIGHT,
			shape    = framework.AABB{min = {inner_right, inner_top - WALL_BACKING}, max = {inner_right + WALL_BACKING, wall_bottom}},
			category = LAYER_WALL,
			active   = true,
		},
	)

	dense := framework.entity_dense_slice(pool)
	for e, idx in dense {
		if !framework.entity_dense_alive(pool, idx) {
			continue
		}
		if col, ok := entity_collider(e); ok {
			append(out, col)
		}
	}

	return {colliders = out[:]}
}
