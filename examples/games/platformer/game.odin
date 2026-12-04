package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"

VIEW_W :: 384
VIEW_H :: 216

PLAYER_BOX_W :: f32(10)
PLAYER_BOX_H :: f32(14)
PLAYER_SPRITE_OX :: f32(-3)
PLAYER_SPRITE_OY :: f32(0)
ONE_WAY_DROP_DURATION :: f32(0.18)
SKIN_EPS :: f32(0.05)

LAYER_SOLID :: framework.Collision_Mask(1 << 0)
LAYER_ONE_WAY :: framework.Collision_Mask(1 << 1)
LAYER_HAZARD :: framework.Collision_Mask(1 << 2)

Action :: enum {
	Left,
	Right,
	Down,
	Jump,
	Reset,
	Toggle_Render_Mode,
	Toggle_Integer_Scale,
	Reload_All,
	Quit,
}

Player_Physics_Config :: struct {
	run_speed:        f32,
	ground_accel:     f32,
	ground_decel:     f32,
	air_accel:        f32,
	gravity:          f32,
	jump_velocity:    f32,
	jump_cut_mult:    f32,
	max_fall_speed:   f32,
	coyote_time:      f32,
	jump_buffer_time: f32,
}

Camera_Config :: struct {
	follow_speed:    f32,
	look_ahead_x:    f32,
	vertical_offset: f32,
	clamp_to_level:  bool,
	snap_pixel:      bool,
}

Player_State :: struct {
	position:        [2]f32, // Top-left of PLAYER_BOX_W x PLAYER_BOX_H collider.
	prev_position:   [2]f32,
	velocity:        [2]f32,
	facing_right:    bool,
	grounded:        bool,
	on_one_way:      bool,
	coyote_timer:    f32,
	jump_buf_timer:  f32,
	drop_timer:      f32,
	run_anim_time:   f32,
	jumps_made:      int,
	deaths:          int,
}

Coin_Data :: struct {
	points:    int,
	tint:      framework.Color,
	collected: bool,
	bob_phase: f32,
}

Goal_Data :: struct {
	title:   string,
	bonus:   int,
	reached: bool,
}

Entity_Payload :: union {
	Coin_Data,
	Goal_Data,
}

World_Entity :: struct {
	using header: framework.Entity_Header,
	name:         string,
	position:     [2]f32,
	size:         [2]f32,
	payload:      Entity_Payload,
}

World_State :: struct {
	camera:             framework.Camera,
	prev_camera_pos:    [2]f32,
	entities:           framework.Entity_Pool(World_Entity),
	particles:          framework.Particle_System,
	colliders:          [dynamic]framework.Collider,
	spatial_grid:       framework.Spatial_Grid_Provider,
	collision_counters: framework.Collision_Counters,
	solid_count:        int,
	one_way_count:      int,
	hazard_count:       int,
	spawn_pos:          [2]f32,
	level_size:         [2]f32,
	player:             Player_State,
	score:              int,
	coins_collected:    int,
	coins_total:        int,
	won:                bool,
	win_banner:         string,
}

Platformer_State :: struct {
	ldtk_map:         framework.Ldtk_Map,
	tileset_tex:      framework.Texture_Handle,
	player_cfg:       framework.Config_Handle(Player_Physics_Config),
	camera_cfg:       framework.Config_Handle(Camera_Config),
	ui_font:      framework.Font_Handle,
	world:        ^World_State,
	elapsed_time: f32,
}

// Resolve a platformer asset/config path from repo root or beside the built executable.
resolve_platformer_file :: proc(host: ^framework.Host, rel_path: string) -> string {
	if os.is_file(rel_path) {
		return rel_path
	}
	if ex, err := filepath.join({"examples", "games", "platformer", rel_path}, context.temp_allocator); err == nil && os.is_file(ex) {
		return ex
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if pkg, err := filepath.join({base, rel_path}, context.temp_allocator); err == nil && os.is_file(pkg) {
			return pkg
		}
		if dev, err := filepath.join({base, "..", "..", "examples", "games", "platformer", rel_path}, context.temp_allocator); err == nil && os.is_file(dev) {
			return dev
		}
	}
	return rel_path
}

// Build the player's axis-aligned bounding box at pos.
player_aabb :: proc(pos: [2]f32) -> framework.AABB {
	return {min = pos, max = {pos[0] + PLAYER_BOX_W, pos[1] + PLAYER_BOX_H}}
}

// Build or rebuild World_State inside host's world arena from the loaded LDtk level.
reset_world :: proc(state: ^Platformer_State, host: ^framework.Host) -> bool {
	allocs := framework.host_allocators(host)
	state.world = nil
	framework.reset_world_memory(allocs)

	world := new(World_State, allocs.world_allocator)
	world.camera = framework.camera_centered({VIEW_W, VIEW_H}, snap_pixel = false)
	world.colliders.allocator = allocs.world_allocator
	world.spawn_pos = {48, 48}
	world.win_banner = "LEVEL CLEAR!"

	framework.entity_pool_init(&world.entities, allocs.world_allocator, 64)
	framework.particles_init(&world.particles, allocs.world_allocator, 512)

	level, has_level := framework.ldtk_find_level(&state.ldtk_map, "Level_0")
	if !has_level && len(state.ldtk_map.levels) > 0 {
		level = &state.ldtk_map.levels[0]
		has_level = true
	}
	if !has_level {
		fmt.eprintln("Platformer LDtk map contains no levels.")
		return false
	}

	world.level_size = level.size

	// Merge IntGrid cells into minimal solid, one-way, and hazard collision AABBs.
	if col_layer, ok_col := framework.ldtk_find_layer(level, "Collision"); ok_col {
		solid_vals := [?]i32{1}
		one_way_vals := [?]i32{2}
		hazard_vals := [?]i32{3}

		world.solid_count = framework.ldtk_append_colliders(
			&world.colliders,
			col_layer,
			solid_vals[:],
			LAYER_SOLID,
			0xFFFF_0000,
		)

		// One-way planks only occupy the top 6 pixels of their 16px tile for crisp deck landings.
		one_way_boxes := framework.ldtk_build_merged_aabbs(col_layer, one_way_vals[:], context.temp_allocator)
		for box, i in one_way_boxes {
			plank := framework.AABB{min = {box.min[0], max(box.max[1] - 6, box.min[1])}, max = box.max}
			append(&world.colliders, framework.Collider{
				entity   = {index = 0xFFFF_1000 + u32(i), generation = 1},
				shape    = plank,
				category = LAYER_ONE_WAY,
				active   = true,
			})
		}
		world.one_way_count = len(one_way_boxes)

		// Hazard spikes inset slightly so grazing pixels feel fair.
		haz_boxes := framework.ldtk_build_merged_aabbs(col_layer, hazard_vals[:], context.temp_allocator)
		for box, i in haz_boxes {
			spike := framework.AABB{
				min = {box.min[0] + 2, box.min[1]},
				max = {box.max[0] - 2, min(box.min[1] + 10, box.max[1])},
			}
			append(&world.colliders, framework.Collider{
				entity   = {index = 0xFFFF_2000 + u32(i), generation = 1},
				shape    = spike,
				category = LAYER_HAZARD,
				active   = true,
			})
		}
		world.hazard_count = len(haz_boxes)
	}

	// Build uniform spatial grid over all merged level colliders (32px cells).
	framework.spatial_grid_init(&world.spatial_grid, allocs.world_allocator, 32)
	framework.spatial_grid_build(&world.spatial_grid, world.colliders[:])

	// Spawn entities from LDtk's Entities layer.
	if ent_layer, ok_ent := framework.ldtk_find_layer(level, "Entities"); ok_ent {
		for &e, idx in ent_layer.entities {
			switch e.identifier {
			case "PlayerSpawn":
				world.spawn_pos = {
					e.position[0] + (e.size[0] - PLAYER_BOX_W) * 0.5,
					e.position[1],
				}
			case "Coin":
				pts := int(framework.ldtk_field_int(&e, "points", 100))
				tint := framework.ldtk_field_color(&e, "tint", framework.DEEP_SKY_BLUE)
				_ = framework.spawn_entity(
					&world.entities,
					World_Entity{
						name     = fmt.tprintf("Coin_%d", idx),
						position = e.position,
						size     = e.size,
						payload  = Coin_Data{
							points    = pts,
							tint      = tint,
							bob_phase = f32(idx) * 0.9,
						},
					},
				)
				world.coins_total += 1
			case "Goal":
				title := framework.ldtk_field_string(&e, "title", "SUMMIT REACHED!")
				bonus := int(framework.ldtk_field_int(&e, "bonus", 500))
				world.win_banner = title
				_ = framework.spawn_entity(
					&world.entities,
					World_Entity{
						name     = "Goal",
						position = e.position,
						size     = e.size,
						payload  = Goal_Data{
							title = title,
							bonus = bonus,
						},
					},
				)
			}
		}
	}

	respawn_player(world)
	world.camera.position = clamp_camera_to_level(world.player.position, world.level_size)
	world.prev_camera_pos = world.camera.position
	state.world = world
	return true
}

// Reset player position, velocity, and jump timers to the level spawn point.
respawn_player :: proc(world: ^World_State) {
	world.player.position = world.spawn_pos
	world.player.prev_position = world.spawn_pos
	world.player.velocity = {}
	world.player.facing_right = true
	world.player.grounded = false
	world.player.on_one_way = false
	world.player.coyote_timer = 0
	world.player.jump_buf_timer = 0
	world.player.drop_timer = 0
}

// Clamp camera center position so the logical viewport stays inside level bounds.
clamp_camera_to_level :: proc(target: [2]f32, level_size: [2]f32) -> [2]f32 {
	half_w := f32(VIEW_W) * 0.5
	half_h := f32(VIEW_H) * 0.5
	res := target
	if level_size[0] > f32(VIEW_W) {
		res[0] = clamp(res[0], half_w, level_size[0] - half_w)
	} else {
		res[0] = level_size[0] * 0.5
	}
	if level_size[1] > f32(VIEW_H) {
		res[1] = clamp(res[1], half_h, level_size[1] - half_h)
	} else {
		res[1] = level_size[1] * 0.5
	}
	return res
}

// Emit a subtle pixel-art dust puff at the player's feet on jump or landing.
emit_dust_puff :: proc(ps: ^framework.Particle_System, feet_pos: framework.Vec2, count: int) {
	cfg := framework.Particle_Config{
		shape          = .Box,
		shape_size     = {8, 2},
		space          = .World,
		lifetime_min   = 0.18,
		lifetime_max   = 0.34,
		speed_min      = 14,
		speed_max      = 42,
		angle_min_deg  = 15,
		angle_max_deg  = 165,
		gravity        = {0, -25},
		drag           = 3.5,
		size_start_min = 2.5,
		size_start_max = 4.0,
		size_end_min   = 0.5,
		size_end_max   = 1.2,
		size_ease      = .Quadratic_Out,
		aspect         = 1,
		color_start    = framework.color_with_alpha(framework.WHEAT, 190),
		color_end      = framework.color_with_alpha(framework.LIGHT_SLATE_GRAY, 0),
		color_ease     = .Linear,
		visual         = .Circle,
		blend          = .Alpha,
	}
	_ = framework.particles_burst(ps, feet_pos, cfg, count)
}

// Emit an additive sparkle burst tinted to match a collected gem.
emit_coin_burst :: proc(ps: ^framework.Particle_System, center: framework.Vec2, tint: framework.Color) {
	cfg := framework.Particle_Config{
		shape             = .Circle,
		shape_size        = {4, 4},
		space             = .World,
		lifetime_min      = 0.25,
		lifetime_max      = 0.55,
		speed_min         = 28,
		speed_max         = 88,
		angle_min_deg     = 0,
		angle_max_deg     = 360,
		gravity           = {0, -90},
		drag              = 2.2,
		align_to_velocity = true,
		size_start_min    = 4.5,
		size_start_max    = 7.5,
		size_end_min      = 1.0,
		size_end_max      = 2.0,
		size_ease         = .Quadratic_Out,
		aspect            = 1.4,
		color_start       = tint,
		color_end         = framework.color_with_alpha(framework.WHITE, 0),
		color_ease        = .Linear,
		visual            = .Soft_Glow,
		blend             = .Additive,
	}
	_ = framework.particles_burst(ps, center, cfg, 16)
}

// Emit a crisp red/orange hit burst when touching hazard spikes.
emit_death_burst :: proc(ps: ^framework.Particle_System, center: framework.Vec2) {
	cfg := framework.Particle_Config{
		shape          = .Point,
		space          = .World,
		lifetime_min   = 0.25,
		lifetime_max   = 0.55,
		speed_min      = 40,
		speed_max      = 130,
		angle_min_deg  = 0,
		angle_max_deg  = 360,
		gravity        = {0, -240},
		drag           = 1.5,
		size_start_min = 3,
		size_start_max = 5,
		size_end_min   = 0.5,
		size_end_max   = 1.5,
		size_ease      = .Quadratic_Out,
		aspect         = 1,
		color_start    = framework.CRIMSON,
		color_end      = framework.color_with_alpha(framework.ORANGE, 0),
		color_ease     = .Linear,
		visual         = .Square,
		blend          = .Additive,
	}
	_ = framework.particles_burst(ps, center, cfg, 24)
}

// Emit celebratory bursts and a gentle fountain when reaching the summit goal flag.
emit_goal_confetti :: proc(ps: ^framework.Particle_System, center: framework.Vec2) {
	colors := [4]framework.Color{framework.GOLD, framework.EMERALD, framework.DEEP_SKY_BLUE, framework.HOT_PINK}
	for col in colors {
		cfg := framework.Particle_Config{
			shape               = .Box,
			shape_size          = {12, 6},
			space               = .World,
			lifetime_min        = 0.65,
			lifetime_max        = 1.35,
			speed_min           = 45,
			speed_max           = 125,
			angle_min_deg       = 45,
			angle_max_deg       = 135,
			gravity             = {0, -140},
			drag                = 1.1,
			rotation_min_deg    = 0,
			rotation_max_deg    = 360,
			angular_vel_min_deg = -240,
			angular_vel_max_deg = 240,
			size_start_min      = 3,
			size_start_max      = 5,
			size_end_min        = 1.5,
			size_end_max        = 2.5,
			size_ease           = .Linear,
			aspect              = 1.6,
			color_start         = col,
			color_end           = framework.color_with_alpha(col, 0),
			color_ease          = .Quadratic_In,
			visual              = .Square,
			blend               = .Alpha,
		}
		_ = framework.particles_burst(ps, center, cfg, 14)
	}
}

// Step the swept AABB platformer controller for one fixed tick.
step_player_controller :: proc(
	world: ^World_State,
	cfg: Player_Physics_Config,
	move_x: f32,
	down_held: bool,
	jump_pressed: bool,
	jump_held: bool,
	jump_released: bool,
	dt: f32,
) {
	p := &world.player
	p.prev_position = p.position
	was_grounded := p.grounded
	pre_land_vy := p.velocity[1]

	if move_x > 0.05 {
		p.facing_right = true
	} else if move_x < -0.05 {
		p.facing_right = false
	}

	// Horizontal acceleration / deceleration.
	target_vx := move_x * cfg.run_speed
	accel := cfg.ground_accel if p.grounded else cfg.air_accel
	if abs(move_x) < 0.05 && p.grounded {
		accel = cfg.ground_decel
	}
	p.velocity[0] = framework.move_toward(p.velocity[0], target_vx, accel * dt)

	// Update coyote, jump-buffer, and drop-through timers.
	if p.grounded {
		p.coyote_timer = cfg.coyote_time
	} else {
		p.coyote_timer = max(p.coyote_timer - dt, 0)
	}
	if p.drop_timer > 0 {
		p.drop_timer = max(p.drop_timer - dt, 0)
	}

	// Down + Jump on a one-way platform drops smoothly through instead of jumping.
	dropped := false
	if jump_pressed && down_held && p.grounded && p.on_one_way {
		p.drop_timer = ONE_WAY_DROP_DURATION
		p.grounded = false
		p.on_one_way = false
		p.coyote_timer = 0
		p.position[1] -= 1.5
		p.velocity[1] = min(p.velocity[1], -36)
		dropped = true
	}

	if jump_pressed && !dropped {
		p.jump_buf_timer = cfg.jump_buffer_time
	} else {
		p.jump_buf_timer = max(p.jump_buf_timer - dt, 0)
	}

	// Execute buffered jump if grounded or inside coyote window (+Y is up).
	if p.jump_buf_timer > 0 && p.coyote_timer > 0 {
		p.velocity[1] = cfg.jump_velocity
		p.grounded = false
		p.on_one_way = false
		p.coyote_timer = 0
		p.jump_buf_timer = 0
		p.jumps_made += 1
		emit_dust_puff(&world.particles, {p.position[0] + PLAYER_BOX_W * 0.5, p.position[1]}, 7)
	}

	// Variable jump height when jump button is released early while ascending.
	if (jump_released || !jump_held) && p.velocity[1] > 20 {
		p.velocity[1] *= cfg.jump_cut_mult
	}

	// Gravity pulls downward (-Y).
	p.velocity[1] = max(p.velocity[1] - cfg.gravity * dt, -cfg.max_fall_speed)

	source := framework.Collider_Source(&world.spatial_grid)
	solid_filter := framework.Query_Filter{mask = LAYER_SOLID}

	// 1. Horizontal swept AABB against solid terrain.
	dx := p.velocity[0] * dt
	if abs(dx) > 1e-5 {
		hit, has_hit := framework.world_sweep_aabb(
			source,
			player_aabb(p.position),
			{dx, 0},
			solid_filter,
			&world.collision_counters,
		)
		if has_hit {
			travel := dx * hit.t
			if dx > 0 {
				p.position[0] += max(travel - SKIN_EPS, 0)
			} else {
				p.position[0] += min(travel + SKIN_EPS, 0)
			}
			p.velocity[0] = 0
		} else {
			p.position[0] += dx
		}
	}

	// 2. Vertical swept AABB against solids (and one-way planks when descending from above).
	dy := p.velocity[1] * dt
	p.grounded = false
	p.on_one_way = false

	if abs(dy) > 1e-5 {
		box := player_aabb(p.position)
		solid_hit, has_solid := framework.world_sweep_aabb(
			source,
			box,
			{0, dy},
			solid_filter,
			&world.collision_counters,
		)

		// Ceiling corner nudge when jumping slightly under an overhang edge.
		if has_solid && dy > 0 && solid_hit.t < 0.99 {
			tmp_hits := make([dynamic]framework.World_Hit, 0, 4, context.temp_allocator)
			for offset in ([?]f32{-3, 3}) {
				clear(&tmp_hits)
				test_box := player_aabb({p.position[0] + offset, p.position[1]})
				if len(framework.world_overlap_aabb(source, test_box, &tmp_hits, solid_filter)) == 0 {
					if _, still_hit := framework.world_sweep_aabb(source, test_box, {0, dy}, solid_filter); !still_hit {
						p.position[0] += offset
						has_solid = false
						break
					}
				}
			}
		}

		best_hit := solid_hit
		has_best := has_solid
		best_is_one_way := false

		// Check one-way platforms strictly when falling from above the plank top surface.
		if dy < 0 && p.drop_timer <= 0 {
			for col in world.colliders {
				if !col.active || (col.category & LAYER_ONE_WAY) == 0 {
					continue
				}
				plank, is_box := col.shape.(framework.AABB)
				if !is_box {
					continue
				}
				// Only collide if feet started at or above the plank top edge.
				if box.min[1] < plank.max[1] - 1.5 {
					continue
				}
				if ow_hit := framework.sweep_aabb_aabb(box, {0, dy}, plank); ow_hit.hit {
					if !has_best || ow_hit.t < best_hit.t {
						best_hit = {
							entity   = col.entity,
							category = col.category,
							t        = ow_hit.t,
							normal   = ow_hit.normal,
						}
						has_best = true
						best_is_one_way = true
					}
				}
			}
		}

		if has_best {
			travel := dy * best_hit.t
			if dy < 0 {
				p.position[1] += min(travel + SKIN_EPS, 0)
				p.grounded = true
				p.on_one_way = best_is_one_way
			} else {
				p.position[1] += max(travel - SKIN_EPS, 0)
			}
			p.velocity[1] = 0
		} else {
			p.position[1] += dy
		}
	}

	// Ground probe when standing still with tiny downward velocity so grounded stays rock-solid.
	if !p.grounded && p.velocity[1] <= 0 {
		probe := player_aabb(p.position)
		if _, hit_s := framework.world_sweep_aabb(source, probe, {0, -0.25}, solid_filter, &world.collision_counters); hit_s {
			p.grounded = true
		} else if p.drop_timer <= 0 {
			for col in world.colliders {
				if !col.active || (col.category & LAYER_ONE_WAY) == 0 {
					continue
				}
				if plank, ok := col.shape.(framework.AABB); ok && probe.min[1] >= plank.max[1] - 1.5 {
					if framework.sweep_aabb_aabb(probe, {0, -0.25}, plank).hit {
						p.grounded = true
						p.on_one_way = true
						break
					}
				}
			}
		}
	}

	if !was_grounded && p.grounded && pre_land_vy < -75 {
		emit_dust_puff(&world.particles, {p.position[0] + PLAYER_BOX_W * 0.5, p.position[1]}, 9)
	}

	if p.grounded && abs(p.velocity[0]) > 12 {
		p.run_anim_time += dt * 10
	} else {
		p.run_anim_time = 0
	}

	// Check hazard spikes overlap.
	p_box := player_aabb(p.position)
	haz_hits := make([dynamic]framework.World_Hit, 0, 4, context.temp_allocator)
	if len(framework.world_overlap_aabb(source, p_box, &haz_hits, {mask = LAYER_HAZARD}, &world.collision_counters)) > 0 {
		emit_death_burst(&world.particles, {p.position[0] + PLAYER_BOX_W * 0.5, p.position[1] + PLAYER_BOX_H * 0.5})
		p.deaths += 1
		respawn_player(world)
		return
	}

	// Check collectible coins and goal entity overlap.
	for &e in framework.entity_dense_slice(&world.entities) {
		e_box := framework.AABB{min = e.position, max = e.position + e.size}
		if !framework.overlap_aabb_aabb(p_box, e_box).hit {
			continue
		}
		switch &k in e.payload {
		case Coin_Data:
			if !k.collected {
				k.collected = true
				world.score += k.points
				world.coins_collected += 1
				emit_coin_burst(&world.particles, e.position + e.size * 0.5, k.tint)
				_ = framework.destroy_entity(&world.entities, e.id)
			}
		case Goal_Data:
			if !k.reached {
				k.reached = true
				world.won = true
				world.score += k.bonus
				emit_goal_confetti(&world.particles, e.position + e.size * 0.5)
			}
		}
	}

	framework.flush_entity_pool(&world.entities)
}

// Initialize platformer LDtk map, configs, font, and world state.
init :: proc(state: ^Platformer_State, host: ^framework.Host) -> bool {
	map_path := resolve_platformer_file(host, "assets/levels/world.ldtk")
	ldtk_map, ok_map := framework.load_ldtk_map(host, map_path, {scope = .Application, filter = .Nearest})
	if !ok_map {
		return false
	}
	state.ldtk_map = ldtk_map
	if len(state.ldtk_map.tilesets) > 0 {
		state.tileset_tex = state.ldtk_map.tilesets[0].texture
	}

	state.ui_font = framework.host_default_font(host)

	player_constraints := [?]framework.Config_Constraint{
		{field = "run_speed", has_min = true, min_val = 40, has_max = true, max_val = 360},
		{field = "gravity", has_min = true, min_val = 100, has_max = true, max_val = 2000},
		{field = "jump_velocity", has_min = true, min_val = 80, has_max = true, max_val = 600},
		{field = "jump_cut_mult", has_min = true, min_val = 0.05, has_max = true, max_val = 1.0},
	}
	p_cfg, ok_p := framework.register_config(
		host,
		framework.Config_Desc(Player_Physics_Config){
			path = resolve_platformer_file(host, "config/player.cfg"),
			defaults = {
				run_speed        = 128,
				ground_accel     = 1100,
				ground_decel     = 1300,
				air_accel        = 760,
				gravity          = 720,
				jump_velocity    = 265,
				jump_cut_mult    = 0.45,
				max_fall_speed   = 320,
				coyote_time      = 0.10,
				jump_buffer_time = 0.12,
			},
			policy      = .Immediate,
			constraints = player_constraints[:],
			watch       = true,
		},
	)
	if !ok_p {
		return false
	}
	state.player_cfg = p_cfg

	c_cfg, ok_c := framework.register_config(
		host,
		framework.Config_Desc(Camera_Config){
			path = resolve_platformer_file(host, "config/camera.cfg"),
			defaults = {
				follow_speed    = 8,
				look_ahead_x    = 26,
				vertical_offset = 12,
				clamp_to_level  = true,
				snap_pixel      = false,
			},
			policy = .Immediate,
			watch  = true,
		},
	)
	if !ok_c {
		return false
	}
	state.camera_cfg = c_cfg

	framework.set_inspector_entity_hooks(host, {
		user_data     = state,
		list_entities = platformer_list_entities,
		inspect_rows  = platformer_inspect_entity,
	})
	return reset_world(state, host)
}

// Advance platformer controls, swept physics, camera follow, and optional LDtk live reload.
update :: proc(state: ^Platformer_State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Render_Mode)) {
		next := framework.Render_Mode.Canvas if framework.host_render_mode(host) == .Direct else .Direct
		if !framework.set_render_mode(host, next) {
			return false
		}
	}
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Integer_Scale)) {
		framework.set_integer_scale(host, !framework.host_integer_scale(host))
	}

	// Optional LDtk file reload in Debug when user saves the .ldtk file or presses F5.
	force_reload := framework.action_pressed(tick.input, framework.Action_Id(Action.Reload_All))
	if force_reload {
		framework.reload_configs_now(host)
		framework.reload_assets_now(host)
	}
	if force_reload || framework.ldtk_map_has_changed(&state.ldtk_map) {
		map_path := resolve_platformer_file(host, "assets/levels/world.ldtk")
		if reloaded, ok := framework.load_ldtk_map(host, map_path, {scope = .Application, filter = .Nearest}); ok {
			framework.destroy_ldtk_map(host, &state.ldtk_map)
			state.ldtk_map = reloaded
			if len(state.ldtk_map.tilesets) > 0 {
				state.tileset_tex = state.ldtk_map.tilesets[0].texture
			}
			_ = reset_world(state, host)
			return true
		}
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset)) {
		return reset_world(state, host)
	}

	world := state.world
	state.elapsed_time += tick.dt
	world.collision_counters = {}

	p_cfg, _, _ := framework.config_get(host, state.player_cfg)
	c_cfg, _, _ := framework.config_get(host, state.camera_cfg)

	if !world.won {
		move_x := framework.action_value(tick.input, framework.Action_Id(Action.Right)) -
			framework.action_value(tick.input, framework.Action_Id(Action.Left))
		down_held := framework.action_value(tick.input, framework.Action_Id(Action.Down)) > 0.5
		jump_pressed := framework.action_pressed(tick.input, framework.Action_Id(Action.Jump))
		jump_held := framework.action_value(tick.input, framework.Action_Id(Action.Jump)) > 0.5
		jump_released := framework.action_released(tick.input, framework.Action_Id(Action.Jump))

		step_player_controller(world, p_cfg, move_x, down_held, jump_pressed, jump_held, jump_released, tick.dt)
	} else {
		world.player.prev_position = world.player.position
	}

	framework.particles_update(&world.particles, tick.dt)

	// Smooth damped camera follow with look-ahead, level-bounds clamping, and
	// previous-tick capture so draw() interpolates camera and player with the same frame.alpha.
	world.prev_camera_pos = world.camera.position
	world.camera.snap_pixel = c_cfg.snap_pixel
	look := c_cfg.look_ahead_x if world.player.facing_right else -c_cfg.look_ahead_x
	desired := [2]f32{
		world.player.position[0] + PLAYER_BOX_W * 0.5 + look,
		world.player.position[1] + PLAYER_BOX_H * 0.5 + c_cfg.vertical_offset,
	}
	if c_cfg.clamp_to_level {
		desired = clamp_camera_to_level(desired, world.level_size)
	}
	world.camera.position = framework.damp(world.camera.position, desired, max(c_cfg.follow_speed, f32(0.5)), tick.dt)
	if c_cfg.clamp_to_level {
		world.camera.position = clamp_camera_to_level(world.camera.position, world.level_size)
	}

	framework.host_set_world_diagnostics(host, framework.entity_count(&world.entities) + 1, world.collision_counters)
	return true
}

// Draw LDtk tile layers, animated entities, player sprite, HUD, diagnostics, and inspector.
draw :: proc(
	state: ^Platformer_State,
	host: ^framework.Host,
	target: ^framework.Draw,
	frame: framework.Frame,
) -> bool {
	world := state.world
	bg := state.ldtk_map.bg_color

	render_cam := world.camera
	render_cam.position = framework.vec2_lerp(world.prev_camera_pos, world.camera.position, frame.alpha)

	if !framework.begin_world_pass(target, render_cam, bg) {
		return false
	}

	if len(state.ldtk_map.levels) > 0 {
		if !framework.draw_ldtk_level(target, &state.ldtk_map.levels[0]) {
			return false
		}
	}

	// Draw collectible gems and goal beacon from the same tileset texture (zero batch break!).
	if framework.texture_handle_valid(state.tileset_tex) {
		for e in framework.entity_dense_slice(&world.entities) {
			switch k in e.payload {
			case Coin_Data:
				bob := math.sin(state.elapsed_time * 4.5 + k.bob_phase) * 2.5
				if !framework.draw_sprite(
					target,
					{
						region = {texture = state.tileset_tex, source = {0, 16, 16, 16}},
						transform = {position = {e.position[0], e.position[1] + bob}, scale = {1, 1}},
						tint = k.tint,
					},
				) {
					return false
				}
			case Goal_Data:
				if !framework.draw_sprite(
					target,
					{
						region = {texture = state.tileset_tex, source = {16, 16, 16, 16}},
						transform = {position = e.position, scale = {1, 1}},
						tint = framework.WHITE,
					},
				) {
					return false
				}
			}
		}

		// Interpolated player sprite.
		p := world.player
		interp := framework.vec2_lerp(p.prev_position, p.position, frame.alpha)
		sprite_src := framework.Rect{32, 16, 16, 16}
		if !p.grounded || int(p.run_anim_time) % 2 == 1 {
			sprite_src = {48, 16, 16, 16}
		}
		flip: framework.Flip
		if !p.facing_right {
			flip += {.Horizontal}
		}
		if !framework.draw_sprite(
			target,
			{
				region = {texture = state.tileset_tex, source = sprite_src},
				transform = {position = {interp[0] + PLAYER_SPRITE_OX, interp[1] + PLAYER_SPRITE_OY}, scale = {1, 1}},
				tint = framework.WHITE,
				flip = flip,
			},
		) {
			return false
		}
	}

	if !framework.particles_draw(target, &world.particles, frame.alpha) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	// Crisp screen-space HUD.
	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	shadow := framework.color_with_alpha(framework.BLACK, 220)
	hud_bg := framework.color_with_alpha(framework.BLACK, 180)
	hud_left := fmt.tprintf("SCORE %04d  GEMS %d/%d", world.score, world.coins_collected, world.coins_total)
	hud_right := fmt.tprintf("AABB:%d+%d  F3:Stats  F4:Inspect", world.solid_count, world.one_way_count)
	controls := "AD/Arrows:Move  Space:Jump  Down+Space:Drop  R:Reset"

	if !framework.draw_solid_rect(target, {0, 0, VIEW_W, 18}, hud_bg) ||
	   !framework.draw_solid_rect(target, {0, VIEW_H - 15, VIEW_W, 15}, hud_bg) ||
	   !framework.draw_text(target, state.ui_font, {8, 5}, hud_left, {scale = 1, color = framework.EMERALD, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {VIEW_W - 8, 5}, hud_right, {scale = 1, color = framework.LIGHT_SLATE_GRAY, align = .Right, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {8, VIEW_H - 11}, controls, {scale = 1, color = framework.LIGHT_STEEL_BLUE, shadow_color = shadow}) {
		return false
	}

	if world.won {
		card := framework.rect_from_center({VIEW_W * 0.5, VIEW_H * 0.5}, {184, 48})
		if !framework.draw_solid_rect(target, card, framework.color_with_alpha(framework.color_darken(framework.DARK_GREEN, 0.72), 232)) ||
		   !framework.draw_rect_outline(target, card, framework.EMERALD) ||
		   !framework.draw_text(target, state.ui_font, {VIEW_W * 0.5, VIEW_H * 0.5 - 12}, world.win_banner, {scale = 1.25, color = framework.EMERALD, align = .Center, shadow_color = shadow}) ||
		   !framework.draw_text(target, state.ui_font, {VIEW_W * 0.5, VIEW_H * 0.5 + 8}, "PRESS R TO PLAY AGAIN", {scale = 1, color = framework.ALICE_BLUE, align = .Center}) {
			return false
		}
	}

	return framework.end_screen_pass(target)
}

PLAYER_INSPECT_ID :: framework.Entity_Id{index = 9999, generation = 1}

// Supply Player + LDtk world entities to the in-game Entity inspector tab.
platformer_list_entities :: proc(user_data: rawptr, out: ^[dynamic]framework.Inspector_Entity_Entry) {
	state := (^Platformer_State)(user_data)
	if state == nil || state.world == nil {
		return
	}
	world := state.world
	append(out, framework.Inspector_Entity_Entry{
		id       = PLAYER_INSPECT_ID,
		name     = "Player",
		tag      = "hero",
		position = world.player.position,
		size     = {PLAYER_BOX_W, PLAYER_BOX_H},
		active   = true,
	})
	for e in framework.entity_dense_slice(&world.entities) {
		tag := "coin"
		if _, is_goal := e.payload.(Goal_Data); is_goal {
			tag = "goal"
		}
		append(out, framework.Inspector_Entity_Entry{
			id       = e.id,
			name     = e.name,
			tag      = tag,
			position = e.position,
			size     = e.size,
			active   = .Active in e.flags,
		})
	}
}

// Supply detailed physics / entity rows for the selected entity in the inspector.
platformer_inspect_entity :: proc(user_data: rawptr, id: framework.Entity_Id, out: ^[dynamic]framework.Inspector_Row) {
	state := (^Platformer_State)(user_data)
	if state == nil || state.world == nil {
		return
	}
	world := state.world
	if id == PLAYER_INSPECT_ID {
		p := world.player
		append(out, framework.Inspector_Row{label = "velocity", value = fmt.tprintf("(%.1f, %.1f)", p.velocity[0], p.velocity[1])})
		append(out, framework.Inspector_Row{label = "grounded", value = fmt.tprintf("%v (1-way:%v)", p.grounded, p.on_one_way)})
		append(out, framework.Inspector_Row{label = "coyote", value = fmt.tprintf("%.3f s", p.coyote_timer)})
		append(out, framework.Inspector_Row{label = "jumps", value = fmt.tprintf("%d", p.jumps_made)})
		append(out, framework.Inspector_Row{label = "deaths", value = fmt.tprintf("%d", p.deaths)})
		return
	}

	e := framework.entity_get(&world.entities, id)
	if e == nil {
		return
	}
	switch k in e.payload {
	case Coin_Data:
		append(out, framework.Inspector_Row{label = "points", value = fmt.tprintf("%d", k.points)})
		append(out, framework.Inspector_Row{label = "collected", value = fmt.tprintf("%v", k.collected)})
	case Goal_Data:
		append(out, framework.Inspector_Row{label = "title", value = k.title})
		append(out, framework.Inspector_Row{label = "bonus", value = fmt.tprintf("%d", k.bonus)})
		append(out, framework.Inspector_Row{label = "reached", value = fmt.tprintf("%v", k.reached)})
	}
}

// Release LDtk map resources and reset world arena on shutdown.
shutdown :: proc(state: ^Platformer_State, host: ^framework.Host) {
	framework.destroy_ldtk_map(host, &state.ldtk_map)
	state.world = nil
	framework.release_world_assets(host)
	framework.reset_world_memory(framework.host_allocators(host))
}

// Acceptance check (Tier 2 — outside framework implementation):
// Verifies LDtk 1.5.x parsing (embedded + external .ldtkl, bottom-to-top layers, flip flags,
// typed entity fields, greedy AABB merging) AND Platformer swept AABB physics (grounding,
// coyote time, jump buffer, one-way pass-through + landing + drop-through, gem collection,
// hazard respawn, goal reach, and zero Debug leaks).
Verify_State :: struct {
	inner:  Platformer_State,
	frames: int,
	failed: bool,
}

run_platformer_verify :: proc() -> int {
	// Part 1: Verify externalLevels (.ldtkl) loading in a temp directory (headless).
	temp_root, _ := os.temp_dir(context.temp_allocator)
	temp_dir := filepath.join({temp_root, fmt.tprintf("monodin_ldtk_verify_%d", os.get_pid())}, context.temp_allocator) or_else ""
	if len(temp_dir) == 0 || os.make_directory(temp_dir) != nil {
		fmt.eprintln("FAIL: could not create temp dir for external LDtk check.")
		return 1
	}
	defer {
		_ = os.remove(filepath.join({temp_dir, "Level_Ext.ldtkl"}, context.temp_allocator) or_else "")
		_ = os.remove(filepath.join({temp_dir, "ext_proj.ldtk"}, context.temp_allocator) or_else "")
		_ = os.remove(temp_dir)
	}

	ext_lvl_json := `{
		"uid": 10, "identifier": "Level_Ext", "iid": "ext-lvl-1",
		"worldX": 0, "worldY": 0, "pxWid": 64, "pxHei": 32, "__bgColor": "#112233",
		"layerInstances": [
			{
				"__identifier": "Solid", "__type": "IntGrid",
				"__cWid": 4, "__cHei": 2, "__gridSize": 16, "__opacity": 1, "visible": true,
				"intGridCsv": [1, 1, 1, 1, 1, 1, 1, 1]
			}
		]
	}`
	ext_proj_json := `{
		"jsonVersion": "1.5.3", "bgColor": "#112233", "externalLevels": true,
		"defs": { "tilesets": [] },
		"levels": [ { "uid": 10, "identifier": "Level_Ext", "iid": "ext-lvl-1", "externalRelPath": "Level_Ext.ldtkl" } ]
	}`

	ext_lvl_path, _ := filepath.join({temp_dir, "Level_Ext.ldtkl"}, context.temp_allocator)
	ext_proj_path, _ := filepath.join({temp_dir, "ext_proj.ldtk"}, context.temp_allocator)
	_ = os.write_entire_file(ext_lvl_path, transmute([]u8)ext_lvl_json)
	_ = os.write_entire_file(ext_proj_path, transmute([]u8)ext_proj_json)

	ext_map, ext_ok := framework.load_ldtk_map(nil, ext_proj_path, {skip_textures = true})
	if !ext_ok || len(ext_map.levels) != 1 || len(ext_map.levels[0].layers) != 1 {
		fmt.eprintln("FAIL: external .ldtkl project did not load cleanly.")
		return 1
	}
	merged_ext := framework.ldtk_build_merged_aabbs(&ext_map.levels[0].layers[0], nil, context.temp_allocator)
	if len(merged_ext) != 1 || merged_ext[0].max != {64, 32} {
		fmt.eprintf("FAIL: expected 4x2 solid grid to merge into 1 AABB (0,0)-(64,32), got %v.\n", merged_ext)
		framework.destroy_ldtk_map(nil, &ext_map)
		return 1
	}
	framework.destroy_ldtk_map(nil, &ext_map)

	// Part 2: Run full hidden-window platformer + LDtk GPU & physics verification.
	v_init :: proc(vs: ^Verify_State, host: ^framework.Host) -> bool {
		if !init(&vs.inner, host) {
			vs.failed = true
			return false
		}

		// Verify LDtk map structure, bottom-to-top layer order (Backdrop < Collision < Entities),
		// greedy AABB compression, and typed entity custom fields.
		m := &vs.inner.ldtk_map
		lvl, has_lvl := framework.ldtk_find_level(m, "Level_0")
		if !has_lvl || len(lvl.layers) < 3 {
			fmt.eprintln("FAIL: Level_0 missing or wrong layer count.")
			vs.failed = true
			return false
		}
		backdrop_idx, collision_idx, entities_idx := -1, -1, -1
		for l, idx in lvl.layers {
			switch l.identifier {
			case "Backdrop":
				backdrop_idx = idx
			case "Collision":
				collision_idx = idx
			case "Entities":
				entities_idx = idx
			}
		}
		if backdrop_idx < 0 || collision_idx < 0 || entities_idx < 0 || !(backdrop_idx < collision_idx && collision_idx < entities_idx) {
			fmt.eprintf("FAIL: expected bottom-to-top layers Backdrop < Collision < Entities (got %d/%d/%d).\n", backdrop_idx, collision_idx, entities_idx)
			vs.failed = true
			return false
		}
		// Check flipped grass tile was decoded properly.
		saw_flip := false
		for t in lvl.layers[backdrop_idx].tiles {
			if .Horizontal in t.flip {
				saw_flip = true
				break
			}
		}
		if !saw_flip {
			fmt.eprintln("FAIL: expected at least one horizontally flipped decor tile.")
			vs.failed = true
			return false
		}
		// Check Goal entity's custom fields (String, Int, Point, Bool, Float).
		goal_ok := false
		for &e in lvl.layers[entities_idx].entities {
			if e.identifier == "Goal" {
				pt, has_pt := framework.ldtk_field_point(&e, "checkpoint")
				if framework.ldtk_field_string(&e, "title") == "SUMMIT REACHED!" &&
				   framework.ldtk_field_int(&e, "bonus") == 500 &&
				   has_pt && pt == {40, 6} &&
				   framework.ldtk_field_bool(&e, "active") &&
				   abs(framework.ldtk_field_float(&e, "scale") - 1.0) < 1e-4 {
					goal_ok = true
				}
			}
		}
		if !goal_ok {
			fmt.eprintln("FAIL: Goal entity custom fields did not parse accurately.")
			vs.failed = true
			return false
		}

		w := vs.inner.world
		// Count raw solid IntGrid cells vs merged solid AABBs (expect huge reduction!).
		raw_solid := 0
		for v in lvl.layers[collision_idx].int_grid {
			if v == 1 {
				raw_solid += 1
			}
		}
		if w.solid_count <= 0 || w.solid_count >= raw_solid / 4 {
			fmt.eprintf("FAIL: greedy AABB merge did not compress solids well (%d AABBs vs %d tiles).\n", w.solid_count, raw_solid)
			vs.failed = true
			return false
		}

		// Verify swept physics: gravity landing, jump + coyote time + one-way platform pass-through & landing & drop-through!
		cfg, _, _ := framework.config_get(host, vs.inner.player_cfg)
		dt := f32(1.0 / 60.0)

		// 1. Settle onto ground from spawn, verify player is visible on screen, and verify horizontal running.
		for _ in 0 ..< 20 {
			step_player_controller(w, cfg, 0, false, false, false, false, dt)
		}
		if !w.player.grounded {
			fmt.eprintln("FAIL: player did not settle on ground.")
			vs.failed = true
			return false
		}
		screen_pos := framework.world_to_screen(w.camera, w.player.position)
		if screen_pos[0] < 0 || screen_pos[0] > VIEW_W - PLAYER_BOX_W || screen_pos[1] < PLAYER_BOX_H || screen_pos[1] > VIEW_H {
			fmt.eprintf("FAIL: spawned player is off-screen at screen_pos=%v (camera=%v).\n", screen_pos, w.camera)
			vs.failed = true
			return false
		}
		start_x := w.player.position[0]
		for _ in 0 ..< 15 {
			step_player_controller(w, cfg, 1, false, false, false, false, dt)
		}
		if w.player.position[0] - start_x < 12 {
			fmt.eprintf("FAIL: grounded player did not run right (dx=%.2f).\n", w.player.position[0] - start_x)
			vs.failed = true
			return false
		}

		// 2. Coyote-time jump: simulate stepping off ledge (grounded=false with active coyote_timer).
		w.player.grounded = false
		w.player.coyote_timer = 0.05
		before_jumps := w.player.jumps_made
		step_player_controller(w, cfg, 0, false, true, true, false, dt)
		if w.player.jumps_made != before_jumps + 1 || w.player.velocity[1] <= 0 {
			fmt.eprintln("FAIL: coyote-time jump failed.")
			vs.failed = true
			return false
		}

		// 3. One-way platform pass-through from below, land on top, then drop through with Down+Jump!
		// One-way plank at LDtk col 11..15, row 10 => Y-up top surface = level_h - 10 * 16.
		plank_top_y := w.level_size[1] - 10 * 16
		w.player.position = {200, plank_top_y - 26}
		w.player.velocity = {0, 240}
		w.player.grounded = false
		w.player.drop_timer = 0
		for _ in 0 ..< 15 {
			step_player_controller(w, cfg, 0, false, false, true, false, dt)
		}
		if w.player.position[1] < plank_top_y {
			fmt.eprintf("FAIL: player could not jump upward through one-way plank (feet y=%.1f, plank=%.1f).\n", w.player.position[1], plank_top_y)
			vs.failed = true
			return false
		}
		// Let player fall back onto the one-way plank top surface.
		for _ in 0 ..< 60 {
			step_player_controller(w, cfg, 0, false, false, false, false, dt)
			if w.player.grounded && w.player.on_one_way {
				break
			}
		}
		if !w.player.grounded || !w.player.on_one_way || abs(w.player.position[1] - plank_top_y) > 1.0 {
			fmt.eprintf("FAIL: player did not land on one-way plank (grounded=%v ow=%v feet=%.1f).\n", w.player.grounded, w.player.on_one_way, w.player.position[1])
			vs.failed = true
			return false
		}
		// Drop through via Down + Jump.
		step_player_controller(w, cfg, 0, true, true, true, false, dt)
		for _ in 0 ..< 15 {
			step_player_controller(w, cfg, 0, false, false, false, false, dt)
		}
		if w.player.position[1] >= plank_top_y - 2 {
			fmt.eprintf("FAIL: Down+Jump did not drop through one-way plank (y=%.1f).\n", w.player.position[1])
			vs.failed = true
			return false
		}

		// 4. Hazard spike respawn check (spike pit at LDtk col 12..14, row 16).
		deaths_before := w.player.deaths
		w.player.position = {208, w.level_size[1] - 17 * 16 + 2}
		step_player_controller(w, cfg, 0, false, false, false, false, dt)
		if w.player.deaths != deaths_before + 1 || w.player.position != w.spawn_pos {
			fmt.eprintln("FAIL: spike hazard did not respawn player cleanly.")
			vs.failed = true
			return false
		}

		// 5. Coin collection + Goal reach check.
		w.player.position = {8 * 16, w.level_size[1] - 12 * 16}
		step_player_controller(w, cfg, 0, false, false, false, false, dt)
		if w.coins_collected < 1 || w.score < 100 {
			fmt.eprintln("FAIL: coin pickup did not increment score.")
			vs.failed = true
			return false
		}
		w.player.position = {40 * 16, w.level_size[1] - 7 * 16}
		step_player_controller(w, cfg, 0, false, false, false, false, dt)
		if !w.won {
			fmt.eprintln("FAIL: reaching Goal did not trigger victory.")
			vs.failed = true
			return false
		}

		fmt.printf(
			"LDtk merged %d solid tiles -> %d AABBs (+%d one-way, +%d hazards); all swept controller checks passed.\n",
			raw_solid,
			w.solid_count,
			w.one_way_count,
			w.hazard_count,
		)
		return reset_world(&vs.inner, host)
	}

	v_update :: proc(vs: ^Verify_State, host: ^framework.Host, tick: framework.Tick) -> bool {
		if !update(&vs.inner, host, tick) {
			vs.failed = true
			return false
		}
		if vs.frames >= 4 {
			framework.request_quit(host)
		}
		return true
	}

	v_draw :: proc(vs: ^Verify_State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
		vs.frames += 1
		return draw(&vs.inner, host, target, frame)
	}

	v_shutdown :: proc(vs: ^Verify_State, host: ^framework.Host) {
		shutdown(&vs.inner, host)
		if vs.failed {
			os.exit(1)
		}
	}

	game := framework.Game(Verify_State){
		init     = v_init,
		update   = v_update,
		draw     = v_draw,
		shutdown = v_shutdown,
	}

	cfg := framework.Run_Config{
		title                = "MonOdin Platformer Verify",
		width                = 768,
		height               = 432,
		logical_width        = VIEW_W,
		logical_height       = VIEW_H,
		window_mode          = .Windowed,
		render_mode          = .Direct,
		integer_scale        = true,
		default_filter       = .Nearest,
		hidden               = true,
		disable_audio_device = true,
		tick_hz              = 60,
		action_count         = len(Action),
	}

	if !framework.run(game, cfg) {
		return 1
	}

	fmt.println("LDtk importer and Platformer showcase acceptance checks PASSED.")
	return 0
}
