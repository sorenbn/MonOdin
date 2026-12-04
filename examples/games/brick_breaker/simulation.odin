package main

import "../../../framework"
import "core:math"

ARENA_INNER_LEFT :: ARENA_MARGIN_X + WALL_THICKNESS
ARENA_INNER_RIGHT :: f32(GAME_WIDTH) - ARENA_MARGIN_X - WALL_THICKNESS
ARENA_INNER_TOP :: ARENA_TOP - WALL_THICKNESS
LOSS_BOUNDARY_Y :: ARENA_BOTTOM - BALL_RADIUS - 8

MAX_BALL_SWEEP_ITERS :: 8
MAX_OVERLAP_RESOLVE_ITERS :: 4
MAX_ZERO_TIME_HITS :: 3
SEPARATION_EPS :: f32(0.05)
MIN_REMAINING_FRACTION :: f32(1e-4)
MAX_BOUNCE_ANGLE_RAD :: f32(62.0 * math.RAD_PER_DEG)
PADDLE_MOUSE_SPEED_MULT :: f32(3.2)
PADDLE_MOUSE_MIN_CAP :: f32(900.0)

// Enforce ball_cfg.speed magnitude and ball_cfg.minimum_vertical_speed while preserving
// the ball's travel direction as closely as possible.
enforce_ball_velocity :: proc(vel: [2]f32, cfg: Ball_Config) -> [2]f32 {
	speed := max(cfg.speed, 10.0)
	min_vy := clamp(cfg.minimum_vertical_speed, 1.0, speed * 0.95)

	dir := framework.vec2_normalize(vel)
	if framework.vec2_length_sq(dir) == 0 {
		dir = {0.35, 0.9367}
	}

	out := dir * speed
	if abs(out[1]) < min_vy {
		sign_y: f32 = 1.0 if out[1] >= 0 else -1.0
		sign_x: f32 = 1.0 if out[0] >= 0 else -1.0
		out[1] = sign_y * min_vy
		out[0] = sign_x * math.sqrt(max(speed * speed - min_vy * min_vy, 0.0))
	}

	return out
}

// Compute the classic arcade paddle-angle bounce velocity based on horizontal impact
// offset from the paddle center (always directed upward in +Y at ball_cfg.speed).
compute_paddle_bounce_velocity :: proc(
	hit_x: f32,
	paddle_x: f32,
	paddle_half_w: f32,
	ball_cfg: Ball_Config,
) -> [2]f32 {
	offset := clamp((hit_x - paddle_x) / max(paddle_half_w, 1.0), -1.0, 1.0)
	angle := offset * MAX_BOUNCE_ANGLE_RAD
	dir := [2]f32{math.sin(angle), math.cos(angle)}
	return enforce_ball_velocity(dir * ball_cfg.speed, ball_cfg)
}

// Clamp a ball center inside the inner left, right, and top arena walls so separation
// nudges or paddle sweeps can never wedge the ball past a wall boundary.
clamp_ball_inside_walls :: proc(pos: [2]f32, radius: f32) -> [2]f32 {
	return {
		clamp(pos[0], ARENA_INNER_LEFT + radius + SEPARATION_EPS, ARENA_INNER_RIGHT - radius - SEPARATION_EPS),
		min(pos[1], ARENA_INNER_TOP - radius - SEPARATION_EPS),
	}
}

// Return the resting serve position of the ball centered directly above the paddle.
ball_attached_position :: proc(paddle_x: f32, radius: f32) -> [2]f32 {
	return {paddle_x, PADDLE_Y + PADDLE_HEIGHT * 0.5 + radius + 1.5}
}

// Apply live Ball_Config changes at the pre-update boundary: updates tint and rescales
// an in-flight ball's velocity magnitude while preserving travel direction.
apply_ball_config_revision :: proc(world: ^World_State, ball_cfg: Ball_Config, rev: u32) {
	ball := framework.entity_get(&world.entities, world.ball_id)
	if ball == nil {
		world.applied_ball_rev = rev
		return
	}

	ball.tint = ball_cfg.tint
	if rev != world.applied_ball_rev {
		world.applied_ball_rev = rev
		if world.play_state == .Playing {
			ball.velocity = enforce_ball_velocity(ball.velocity, ball_cfg)
		}
	}
}

// Spawn short-lived square hit spark entities into the world Entity_Pool (drawn with
// the atlas's 1x1 white region so they batch with sprites).
spawn_hit_sparks :: proc(
	world: ^World_State,
	origin: [2]f32,
	normal: [2]f32,
	tint: framework.Color,
	count: int,
) {
	base_angle := framework.vec2_angle(normal)
	spread := f32(1.7)

	for i in 0 ..< count {
		frac := (f32(i) / f32(max(count - 1, 1))) - 0.5 if count > 1 else 0.0
		angle := base_angle + frac * spread + f32((i % 3) - 1) * 0.14
		spd := f32(75.0 + f32((i * 37) % 65))
		vel := framework.vec2_from_angle(angle) * spd
		sz := f32(3.0 + f32(i % 2))
		life := f32(0.24 + f32(i % 3) * 0.07)

		_ = framework.spawn_entity(
			&world.entities,
			Entity{
				header = {flags = {.Active, .Visible}},
				position = origin,
				previous_position = origin,
				velocity = vel,
				size = {sz, sz},
				tint = tint,
				kind = Effect_Data{lifetime = life, age = 0, start_size = {sz, sz}},
			},
		)
	}
}

// Launch the attached ball from .Ready into .Playing state using ball_cfg speed and
// a slight horizontal bias from recent paddle movement.
launch_ball :: proc(
	world: ^World_State,
	host: ^framework.Host,
	audio: Game_Audio,
	ball_cfg: Ball_Config,
) {
	if world.play_state != .Ready {
		return
	}

	ball := framework.entity_get(&world.entities, world.ball_id)
	paddle := framework.entity_get(&world.entities, world.paddle_id)
	if ball == nil || paddle == nil {
		return
	}

	bdata, ok := &ball.kind.(Ball_Data)
	if !ok {
		return
	}

	// Aim slightly in the paddle's current movement direction, or a gentle default angle.
	bias := clamp(paddle.velocity[0] / 360.0, -0.55, 0.55)
	if abs(bias) < 0.15 {
		bias = 0.28
	}
	dir := [2]f32{bias, 1.0}
	ball.velocity = enforce_ball_velocity(dir * ball_cfg.speed, ball_cfg)
	bdata.launched = true
	world.play_state = .Playing
	world.combo = 0

	if host != nil {
		_ = framework.play_sound(host, audio.launch, .SFX, 0.75)
	}
}

// Move the paddle continuously toward its keyboard/controller/pointer target, bounding
// mouse-drag travel per tick and sweeping against an in-flight ball with anti-pinch
// protection against the left and right arena walls.
step_paddle_with_sweep :: proc(
	world: ^World_State,
	host: ^framework.Host,
	audio: Game_Audio,
	paddle_cfg: Paddle_Config,
	ball_cfg: Ball_Config,
	move_axis: f32,
	has_pointer_target: bool,
	pointer_world_x: f32,
	dt: f32,
) {
	paddle := framework.entity_get(&world.entities, world.paddle_id)
	if paddle == nil {
		return
	}

	framework.entity_pool_begin_iter(&world.entities)
	defer framework.entity_pool_end_iter(&world.entities)

	paddle.previous_position = paddle.position
	old_x := paddle.position[0]
	half_w := paddle_cfg.width * 0.5
	min_x := ARENA_INNER_LEFT + half_w
	max_x := ARENA_INNER_RIGHT - half_w

	desired_x := old_x
	if has_pointer_target {
		// Bound pointer-driven paddle speed so rapid mouse flicks move continuously
		// instead of teleporting across the arena or launching the ball unboundedly.
		max_step := max(paddle_cfg.speed * PADDLE_MOUSE_SPEED_MULT, PADDLE_MOUSE_MIN_CAP) * dt
		desired_x = framework.move_toward(old_x, pointer_world_x, max_step)
	} else {
		desired_x = old_x + move_axis * paddle_cfg.speed * dt
	}

	new_x := clamp(desired_x, min_x, max_x)
	paddle_dx := new_x - old_x

	paddle.position[0] = new_x
	paddle.velocity = {paddle_dx / max(dt, 1e-4), 0}
	paddle.size = {paddle_cfg.width, PADDLE_HEIGHT}
	paddle.tint = paddle_cfg.tint
	if pdata, ok := &paddle.kind.(Paddle_Data); ok {
		pdata.width = paddle_cfg.width
		pdata.height = PADDLE_HEIGHT
	}

	// Keep the ball attached above the paddle while waiting to serve.
	if world.play_state == .Ready {
		if ball := framework.entity_get(&world.entities, world.ball_id); ball != nil {
			radius := ball.kind.(Ball_Data).radius
			ball.previous_position = ball.position
			ball.position = ball_attached_position(new_x, radius)
			ball.velocity = {}
		}
		return
	}

	if world.play_state != .Playing || abs(paddle_dx) <= 1e-4 {
		return
	}

	// Account continuously for the moving paddle sweeping into an active ball.
	// Sweeping paddle by (+paddle_dx, 0) against a stationary ball is geometrically identical
	// to sweeping the ball by (-paddle_dx, 0) against the paddle's starting AABB.
	ball := framework.entity_get(&world.entities, world.ball_id)
	if ball == nil {
		return
	}

	framework.entity_pool_begin_iter(&world.entities)
	defer framework.entity_pool_end_iter(&world.entities)

	radius := ball.kind.(Ball_Data).radius
	old_paddle_box := framework.aabb_from_center({old_x, PADDLE_Y}, {half_w, PADDLE_HEIGHT * 0.5})
	sweep := framework.sweep_circle_aabb({center = ball.position, radius = radius}, {-paddle_dx, 0}, old_paddle_box)
	if !sweep.hit {
		return
	}

	paddle_top := PADDLE_Y + PADDLE_HEIGHT * 0.5
	push_dir: f32 = 1.0 if paddle_dx > 0 else -1.0
	side_clear_x := new_x + push_dir * (half_w + radius + SEPARATION_EPS)
	would_pinch_wall := side_clear_x < ARENA_INNER_LEFT + radius || side_clear_x > ARENA_INNER_RIGHT - radius

	// If hitting near the top of the paddle OR if pushing horizontally would pinch the ball
	// into a side wall, pop the ball cleanly above the paddle with bounded arcade bounce speed.
	if ball.position[1] >= PADDLE_Y || would_pinch_wall {
		ball.position = clamp_ball_inside_walls({ball.position[0], paddle_top + radius + SEPARATION_EPS}, radius)
		ball.velocity = compute_paddle_bounce_velocity(ball.position[0], new_x, half_w, ball_cfg)
	} else {
		ball.position = clamp_ball_inside_walls({side_clear_x, ball.position[1]}, radius)
		ball.velocity = enforce_ball_velocity({push_dir * abs(ball_cfg.speed * 0.75), abs(ball_cfg.minimum_vertical_speed)}, ball_cfg)
	}

	world.combo = 0
	if host != nil {
		_ = framework.play_sound(host, audio.paddle_hit, .SFX, 0.8)
	}
	spawn_hit_sparks(world, {ball.position[0], paddle_top}, {0, 1}, paddle_cfg.tint, 3)
}

// Resolve any pre-existing overlap on the ball (for example after paddle width changes or
// tight corner geometry) in a bounded loop so sweeps never stall in endless zero-time hits.
resolve_ball_initial_overlaps :: proc(
	world: ^World_State,
	ball: ^Entity,
	radius: f32,
	ball_cfg: Ball_Config,
) {
	overlaps := make([dynamic]framework.World_Hit, 0, 8, context.temp_allocator)
	filter := framework.Query_Filter{mask = LAYER_BALL_TARGETS, ignore = world.ball_id}

	for _ in 0 ..< MAX_OVERLAP_RESOLVE_ITERS {
		prov := collect_arena_colliders(&world.entities, &world.colliders)
		hits := framework.world_overlap_circle(
			prov,
			{center = ball.position, radius = radius},
			&overlaps,
			filter,
			&world.collision_counters,
		)
		if len(hits) == 0 {
			break
		}

		for h in hits {
			push_n := h.normal
			push_dist := h.penetration + SEPARATION_EPS

			// If embedded inside the paddle, resolve upward above the top surface to prevent pinching.
			if h.category == LAYER_PADDLE {
				paddle_top := PADDLE_Y + PADDLE_HEIGHT * 0.5
				if ball.position[1] >= PADDLE_Y - PADDLE_HEIGHT * 0.25 {
					ball.position[1] = max(ball.position[1], paddle_top + radius + SEPARATION_EPS)
					if ball.velocity[1] < 0 {
						ball.velocity = enforce_ball_velocity({ball.velocity[0], abs(ball.velocity[1])}, ball_cfg)
					}
					continue
				}
			}

			ball.position += push_n * push_dist
			ball.position = clamp_ball_inside_walls(ball.position, radius)
			if framework.vec2_dot(ball.velocity, push_n) < 0 {
				ball.velocity = enforce_ball_velocity(framework.vec2_reflect(ball.velocity, push_n), ball_cfg)
			}
		}
	}
}

// Advance the active ball through its tick displacement using earliest-hit sweeps and
// remaining tick fractions, capped at MAX_BALL_SWEEP_ITERS with a safe no-tunnelling fallback.
step_ball_sweeps :: proc(
	world: ^World_State,
	host: ^framework.Host,
	audio: Game_Audio,
	ball_cfg: Ball_Config,
	dt: f32,
) {
	if world.play_state != .Playing {
		return
	}

	ball := framework.entity_get(&world.entities, world.ball_id)
	if ball == nil {
		return
	}

	framework.entity_pool_begin_iter(&world.entities)
	defer framework.entity_pool_end_iter(&world.entities)

	bdata, ok := &ball.kind.(Ball_Data)
	if !ok {
		return
	}

	ball.previous_position = ball.position
	radius := bdata.radius

	// Resolve any initial touching/overlapping geometry before sweeping.
	resolve_ball_initial_overlaps(world, ball, radius, ball_cfg)

	remaining_t: f32 = 1.0
	zero_time_hits := 0
	filter := framework.Query_Filter{mask = LAYER_BALL_TARGETS, ignore = world.ball_id}

	for iter in 0 ..< MAX_BALL_SWEEP_ITERS {
		if remaining_t <= MIN_REMAINING_FRACTION || world.play_state != .Playing {
			break
		}

		prov := collect_arena_colliders(&world.entities, &world.colliders)
		step := ball.velocity * (dt * remaining_t)
		hit, hit_ok := framework.world_sweep_circle(
			prov,
			{center = ball.position, radius = radius},
			step,
			filter,
			&world.collision_counters,
		)
		if !hit_ok {
			ball.position += step
			remaining_t = 0
			break
		}

		if hit.started_overlapping || hit.t <= 1e-4 {
			zero_time_hits += 1
			ball.position = clamp_ball_inside_walls(ball.position + hit.normal * SEPARATION_EPS, radius)
		} else {
			ball.position = clamp_ball_inside_walls(hit.position + hit.normal * SEPARATION_EPS, radius)
			remaining_t *= max(1.0 - hit.t, 0.0)
		}

		// Apply game-owned collision response by collider category.
		switch hit.category {
		case LAYER_PADDLE:
			paddle := framework.entity_get(&world.entities, world.paddle_id)
			paddle_x := paddle.position[0] if paddle != nil else GAME_WIDTH * 0.5
			paddle_half_w := (paddle.size[0] * 0.5) if paddle != nil else PADDLE_BASE_WIDTH * 0.5
			paddle_tint := paddle.tint if paddle != nil else framework.WHITE

			if hit.normal[1] > 0.45 {
				ball.velocity = compute_paddle_bounce_velocity(hit.position[0], paddle_x, paddle_half_w, ball_cfg)
			} else if framework.vec2_dot(ball.velocity, hit.normal) < 0 {
				ball.velocity = enforce_ball_velocity(framework.vec2_reflect(ball.velocity, hit.normal), ball_cfg)
			}

			world.combo = 0
			if host != nil && (iter == 0 || hit.t > 1e-3) {
				_ = framework.play_sound(host, audio.paddle_hit, .SFX, 0.85)
			}
			spawn_hit_sparks(world, hit.point, hit.normal, paddle_tint, 3)
			emit_arena_burst(world, hit.point, paddle_tint, 10, 120, soft_glow = true)

		case LAYER_BRICK:
			// Re-verify brick is still alive before awarding score so simultaneous contacts
			// in one tick can never double-score or double-destroy the same brick.
			brick := framework.entity_get(&world.entities, hit.entity)
			if brick != nil {
				if framework.vec2_dot(ball.velocity, hit.normal) < 0 {
					ball.velocity = enforce_ball_velocity(framework.vec2_reflect(ball.velocity, hit.normal), ball_cfg)
				}

				if br_data, is_brick := &brick.kind.(Brick_Data); is_brick {
					br_data.hp -= 1
					if br_data.hp <= 0 {
						brick_pos := brick.position
						brick_tint := brick.tint
						brick_pts := br_data.points

						// Immediately deactivate & mark non-collidable before later sub-steps run.
						if framework.destroy_entity(&world.entities, hit.entity) {
							world.combo += 1
							world.score += brick_pts
							world.bricks_remaining = max(world.bricks_remaining - 1, 0)

							if host != nil {
								pitch := 0.94 + f32(min(world.combo, 8)) * 0.05
								_ = framework.play_sound(host, audio.brick_hit, .SFX, 0.82, pitch)
							}
							spawn_hit_sparks(world, brick_pos, hit.normal, brick_tint, 6)
							emit_arena_burst(world, brick_pos, brick_tint, 18, 170, soft_glow = false)
							emit_arena_burst(world, brick_pos, framework.WHITE, 6, 90, soft_glow = true)

							if world.bricks_remaining == 0 {
								world.play_state = .Won
								ball.velocity = {}
								emit_arena_burst(world, {GAME_WIDTH * 0.5, GAME_HEIGHT * 0.55}, framework.GOLD, 32, 200, soft_glow = true)
								if host != nil {
									_ = framework.play_sound(host, audio.win, .UI, 0.9)
								}
								break
							}
						}
					}
				}
			}

		case LAYER_WALL:
			if framework.vec2_dot(ball.velocity, hit.normal) < 0 {
				ball.velocity = enforce_ball_velocity(framework.vec2_reflect(ball.velocity, hit.normal), ball_cfg)
			}
			if host != nil && (iter == 0 || hit.t > 1e-3) {
				_ = framework.play_sound(host, audio.wall_hit, .SFX, 0.55)
			}
			spawn_hit_sparks(world, hit.point, hit.normal, framework.LIGHT_SLATE_GRAY, 2)
		}

		// Safe fallback: stop iterating if repeated zero-time hits occur; never move unchecked.
		if zero_time_hits >= MAX_ZERO_TIME_HITS {
			break
		}
	}

	// Check bottom loss boundary.
	if world.play_state == .Playing && ball.position[1] < LOSS_BOUNDARY_Y {
		world.lives = max(world.lives - 1, 0)
		world.combo = 0
		if host != nil {
			_ = framework.play_sound(host, audio.lose_life, .SFX, 0.85)
		}

		if world.lives <= 0 {
			world.play_state = .Lost
			ball.velocity = {}
			ball.flags -= {.Visible, .Collidable}
		} else {
			world.play_state = .Ready
			bdata.launched = false
			paddle := framework.entity_get(&world.entities, world.paddle_id)
			px := paddle.position[0] if paddle != nil else GAME_WIDTH * 0.5
			pos := ball_attached_position(px, radius)
			ball.position = pos
			ball.previous_position = pos
			ball.velocity = {}
		}
	}
}

// Emit a brick-shatter or bounce spark burst into world.particles.
emit_arena_burst :: proc(
	world: ^World_State,
	pos: [2]f32,
	tint: framework.Color,
	count: int,
	speed_max: f32 = 155,
	soft_glow: bool = false,
) {
	cfg := framework.Particle_Config{
		shape             = .Box,
		shape_size        = {12, 5} if !soft_glow else {4, 4},
		space             = .World,
		lifetime_min      = 0.22,
		lifetime_max      = 0.52,
		speed_min         = 35,
		speed_max         = speed_max,
		angle_min_deg     = 0,
		angle_max_deg     = 360,
		gravity           = {0, -200},
		drag              = 1.8,
		align_to_velocity = !soft_glow,
		size_start_min    = 3.0 if !soft_glow else 6.0,
		size_start_max    = 5.0 if !soft_glow else 10.0,
		size_end_min      = 0.8,
		size_end_max      = 1.8,
		size_ease         = .Quadratic_Out,
		aspect            = 2.2 if !soft_glow else 1.0,
		color_start       = tint,
		color_end         = framework.color_with_alpha(tint, 0),
		color_ease        = .Linear,
		visual            = .Soft_Glow if soft_glow else .Square,
		blend             = .Additive,
	}
	_ = framework.particles_burst(&world.particles, pos, cfg, count)
}

// Advance transient hit-spark Effect_Data entities and destroy expired particles.
step_effects :: proc(world: ^World_State, dt: f32) {
	framework.entity_pool_begin_iter(&world.entities)
	defer framework.entity_pool_end_iter(&world.entities)

	dense := framework.entity_dense_slice(&world.entities)
	for &e, idx in dense {
		if !framework.entity_dense_alive(&world.entities, idx) {
			continue
		}
		eff, is_eff := &e.kind.(Effect_Data)
		if !is_eff {
			continue
		}

		eff.age += dt
		if eff.age >= eff.lifetime {
			_ = framework.destroy_entity(&world.entities, e.id)
			continue
		}

		e.previous_position = e.position
		e.velocity[1] -= 180.0 * dt
		e.velocity = framework.damp(e.velocity, framework.Vec2{}, 2.2, dt)
		e.position += e.velocity * dt

		life_left := clamp(1.0 - eff.age / max(eff.lifetime, 1e-4), 0.0, 1.0)
		e.size = eff.start_size * (0.35 + 0.65 * life_left)
		e.tint = framework.color_with_alpha(e.tint, u8(clamp(life_left * 255.0, 0.0, 255.0)))
	}
}
