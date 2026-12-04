// Milestone 8 acceptance check for the completed brick-breaker game (outside framework/).
//
// Invoked only via `game.exe --verify` in a hidden window. Verifies:
// - Full win flow, full loss flow (3 lives -> Lost), and repeated world resets preserving
//   application-owned atlas, font, audio, and fog shader resources.
// - Destroyed bricks award score strictly once, including multiple sweeps in one tick.
// - Wall/brick corners and adjacent bricks do not trap the ball or drop speed / vertical speed.
// - Rapid mouse-drag paddle motion stays continuous, never wedges the ball into a side wall
//   (anti-pinch), and never launches the ball at unbounded velocity.
// - Pre-existing ball/geometry overlap resolves cleanly without endless zero-time collisions.
// - Pausing freezes ball movement while Reset stays responsive and unpauses cleanly.
// - Custom fog material and full gameplay HUD render cleanly in .Direct and .Canvas modes
//   with zero Debug memory leaks or bad frees.
package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:math/linalg"

Verify_M8_State :: struct {
	game:   Game_State,
	step:   int,
	failed: bool,
}

verify_ball_invariants :: proc(world: ^World_State, ball_cfg: Ball_Config, label: string) -> bool {
	ball := framework.entity_get(&world.entities, world.ball_id)
	if ball == nil {
		fmt.eprintf("FAIL [%s]: ball entity missing.\n", label)
		return false
	}

	r := ball.kind.(Ball_Data).radius
	if ball.position[0] < ARENA_INNER_LEFT + r - 0.1 ||
	   ball.position[0] > ARENA_INNER_RIGHT - r + 0.1 ||
	   ball.position[1] < ARENA_INNER_TOP + r - 0.1 {
		fmt.eprintf("FAIL [%s]: ball escaped inner arena walls at %v.\n", label, ball.position)
		return false
	}

	if world.play_state == .Playing {
		spd := math.sqrt(linalg.dot(ball.velocity, ball.velocity))
		if abs(spd - ball_cfg.speed) > 1.0 {
			fmt.eprintf("FAIL [%s]: ball speed %.2f deviated from configured %.2f.\n", label, spd, ball_cfg.speed)
			return false
		}
		min_vy := min(ball_cfg.minimum_vertical_speed, ball_cfg.speed * 0.95)
		if abs(ball.velocity[1]) < min_vy - 0.5 {
			fmt.eprintf("FAIL [%s]: ball vertical speed %.2f fell below min %.2f.\n", label, abs(ball.velocity[1]), min_vy)
			return false
		}
	}

	return true
}

verify_m8_init :: proc(v: ^Verify_M8_State, host: ^framework.Host) -> bool {
	if !init(&v.game, host) {
		v.failed = true
		return false
	}

	state := &v.game
	dt := f32(1.0 / 60.0)
	paddle_cfg, _, _ := framework.config_get(host, state.configs.paddle)
	ball_cfg, _, _ := framework.config_get(host, state.configs.ball)

	// 1. Verify rapid mouse-drag paddle sweep + anti-pinch near right inner wall.
	{
		world := state.world
		launch_ball(world, host, state.audio, ball_cfg)
		paddle := framework.entity_get(&world.entities, world.paddle_id)
		ball := framework.entity_get(&world.entities, world.ball_id)
		paddle.position[0] = ARENA_INNER_RIGHT - paddle_cfg.width * 0.5 - 12
		ball.position = {ARENA_INNER_RIGHT - BALL_RADIUS - 2, PADDLE_Y}
		ball.velocity = {0, 120}

		for _ in 0 ..< 4 {
			step_paddle_with_sweep(world, host, state.audio, paddle_cfg, ball_cfg, 0, true, ARENA_INNER_RIGHT + 200, dt)
			step_ball_sweeps(world, host, state.audio, ball_cfg, dt)
			framework.flush_entity_pool(&world.entities)
		}
		if !verify_ball_invariants(world, ball_cfg, "anti-pinch") {
			v.failed = true
			return true
		}
	}

	// 2. Verify pre-existing ball overlap resolves cleanly without endless zero-time hits.
	{
		if !reset_world(state, host) {
			v.failed = true
			return true
		}
		world := state.world
		launch_ball(world, host, state.audio, ball_cfg)

		// Embed ball directly inside paddle center and step 10 ticks.
		ball := framework.entity_get(&world.entities, world.ball_id)
		ball.position = {GAME_WIDTH * 0.5, PADDLE_Y}
		ball.velocity = {120, 180}
		for _ in 0 ..< 10 {
			step_ball_sweeps(world, host, state.audio, ball_cfg, dt)
			framework.flush_entity_pool(&world.entities)
		}
		if !verify_ball_invariants(world, ball_cfg, "start-overlap") {
			v.failed = true
			return true
		}

		// Confirm ball is no longer overlapping the paddle.
		paddle := framework.entity_get(&world.entities, world.paddle_id)
		p_box := framework.aabb_from_center(paddle.position, paddle.size * 0.5)
		if framework.overlap_circle_aabb({center = ball.position, radius = BALL_RADIUS}, p_box).hit {
			fmt.eprintln("FAIL [start-overlap]: ball remained embedded in paddle after 10 ticks.")
			v.failed = true
			return true
		}
	}

	// 3. Verify single-score guarantee on destroyed brick + corner / wall bounce stability.
	{
		if !reset_world(state, host) {
			v.failed = true
			return true
		}
		world := state.world
		launch_ball(world, host, state.audio, ball_cfg)

		// Find bottom-left brick and aim ball squarely into it from directly below.
		target_pos: [2]f32
		target_pts := 0
		for e in framework.entity_dense_slice(&world.entities) {
			if br, is_br := e.kind.(Brick_Data); is_br && br.row == world.brick_layout.rows - 1 && br.col == 0 {
				target_pos = e.position
				target_pts = br.points
				break
			}
		}

		initial_bricks := world.bricks_remaining
		ball := framework.entity_get(&world.entities, world.ball_id)
		ball.position = {target_pos[0], target_pos[1] + BRICK_HEIGHT * 0.5 + BALL_RADIUS + 2}
		ball.velocity = enforce_ball_velocity({0, -ball_cfg.speed}, ball_cfg)

		// Step enough ticks to hit that single brick and bounce back down cleanly.
		for _ in 0 ..< 5 {
			step_ball_sweeps(world, host, state.audio, ball_cfg, dt)
			framework.flush_entity_pool(&world.entities)
		}

		if world.bricks_remaining != initial_bricks - 1 || world.score != target_pts {
			fmt.eprintf(
				"FAIL [single-score]: expected bricks=%d score=%d, got bricks=%d score=%d.\n",
				initial_bricks - 1,
				target_pts,
				world.bricks_remaining,
				world.score,
			)
			v.failed = true
			return true
		}

		// Aim ball directly into top-left inner wall corner and step 60 ticks.
		ball = framework.entity_get(&world.entities, world.ball_id)
		ball.position = {ARENA_INNER_LEFT + 20, ARENA_INNER_TOP + 20}
		ball.velocity = enforce_ball_velocity({-ball_cfg.speed, -ball_cfg.speed}, ball_cfg)
		for _ in 0 ..< 60 {
			step_ball_sweeps(world, host, state.audio, ball_cfg, dt)
			framework.flush_entity_pool(&world.entities)
			if world.play_state != .Playing {
				break
			}
			if !verify_ball_invariants(world, ball_cfg, "corner-bounce") {
				v.failed = true
				return true
			}
		}
	}

	// 4. Verify full WIN state flow + reset preserving application assets.
	{
		if !reset_world(state, host) {
			v.failed = true
			return true
		}
		world := state.world

		// Leave only 1 final brick alive, then break it with the ball to verify natural Win transition.
		last_brick_pos: [2]f32
		last_brick_pts := 0
		kept := false
		for e in framework.entity_dense_slice(&world.entities) {
			if br, is_br := e.kind.(Brick_Data); is_br {
				if !kept {
					kept = true
					last_brick_pos = e.position
					last_brick_pts = br.points
				} else {
					_ = framework.destroy_entity(&world.entities, e.id)
					world.bricks_remaining -= 1
				}
			}
		}
		framework.flush_entity_pool(&world.entities)

		launch_ball(world, host, state.audio, ball_cfg)
		ball := framework.entity_get(&world.entities, world.ball_id)
		ball.position = {last_brick_pos[0], last_brick_pos[1] + BRICK_HEIGHT * 0.5 + BALL_RADIUS + 4}
		ball.velocity = enforce_ball_velocity({0, -ball_cfg.speed}, ball_cfg)

		for _ in 0 ..< 15 {
			step_ball_sweeps(world, host, state.audio, ball_cfg, dt)
			framework.flush_entity_pool(&world.entities)
			if world.play_state == .Won {
				break
			}
		}

		if world.play_state != .Won || world.bricks_remaining != 0 || world.score != last_brick_pts {
			fmt.eprintf("FAIL [win-flow]: play_state=%v bricks=%d score=%d.\n", world.play_state, world.bricks_remaining, world.score)
			v.failed = true
			return true
		}
	}

	// 5. Verify full LOSS flow (3 lives -> Lost) + repeated reset preserving app resources.
	{
		if !reset_world(state, host) {
			v.failed = true
			return true
		}
		world := state.world
		for expected_lives_after := 2; expected_lives_after >= 0; expected_lives_after -= 1 {
			launch_ball(world, host, state.audio, ball_cfg)
			ball := framework.entity_get(&world.entities, world.ball_id)
			// Place ball below paddle moving downward across the loss boundary.
			ball.position = {ARENA_INNER_LEFT + 20, ARENA_BOTTOM - 2}
			ball.velocity = enforce_ball_velocity({0, ball_cfg.speed}, ball_cfg)

			for _ in 0 ..< 20 {
				step_ball_sweeps(world, host, state.audio, ball_cfg, dt)
				framework.flush_entity_pool(&world.entities)
				if world.play_state != .Playing {
					break
				}
			}

			if world.lives != expected_lives_after {
				fmt.eprintf("FAIL [loss-flow]: expected %d lives left, got %d.\n", expected_lives_after, world.lives)
				v.failed = true
				return true
			}
			expected_state := Play_State.Lost if expected_lives_after == 0 else .Ready
			if world.play_state != expected_state {
				fmt.eprintf("FAIL [loss-flow]: expected state %v, got %v.\n", expected_state, world.play_state)
				v.failed = true
				return true
			}
		}

		// Reset after loss and confirm full state restoration + application assets intact.
		if !reset_world(state, host) {
			v.failed = true
			return true
		}
		if state.world.play_state != .Ready ||
		   state.world.lives != 3 ||
		   state.world.score != 0 ||
		   state.world.bricks_remaining != state.world.brick_layout.rows * state.world.brick_layout.columns ||
		   !framework.atlas_handle_valid(state.atlas.handle) ||
		   !framework.font_valid(host, state.ui_font) ||
		   !framework.sound_valid(host, state.audio.brick_hit) {
			fmt.eprintln("FAIL [reset-after-loss]: world state or application resources not intact.")
			v.failed = true
			return true
		}
	}

	// 6. Verify Pause freezes simulation while Reset unpauses cleanly.
	{
		world := state.world
		launch_ball(world, host, state.audio, ball_cfg)
		ball := framework.entity_get(&world.entities, world.ball_id)
		frozen_pos := ball.position
		state.paused = true
		empty_tick := framework.Tick{dt = dt}
		_ = update(state, host, empty_tick)
		if ball.position != frozen_pos {
			fmt.eprintln("FAIL [pause]: ball moved while paused.")
			v.failed = true
			return true
		}
		if !reset_world(state, host) || state.paused {
			fmt.eprintln("FAIL [pause-reset]: reset_world did not unpause cleanly.")
			v.failed = true
			return true
		}
	}

	// 7. Verify live Ball_Config speed revision preserves direction and custom fog material loaded.
	{
		if !state.fog.available {
			fmt.eprintln("FAIL [fog-material]: optional fog shader failed to initialize in dev tree.")
			v.failed = true
			return true
		}
		world := state.world
		launch_ball(world, host, state.audio, ball_cfg)
		ball := framework.entity_get(&world.entities, world.ball_id)
		dir_before := linalg.normalize(ball.velocity)
		faster_cfg := ball_cfg
		faster_cfg.speed = 360
		apply_ball_config_revision(world, faster_cfg, world.applied_ball_rev + 1)
		dir_after := linalg.normalize(ball.velocity)
		spd_after := math.sqrt(linalg.dot(ball.velocity, ball.velocity))
		if abs(spd_after - 360) > 1.0 || linalg.dot(dir_before, dir_after) < 0.999 {
			fmt.eprintf("FAIL [ball-speed-rev]: speed=%.2f dir_dot=%.5f.\n", spd_after, linalg.dot(dir_before, dir_after))
			v.failed = true
			return true
		}
		if !reset_world(state, host) {
			v.failed = true
			return true
		}
	}

	// 8. Repeated world resets verify stable live resource counts and zero world-arena growth.
	{
		baseline_res := framework.host_diagnostics(host).resources
		baseline_arena := framework.host_diagnostics(host).memory.world_arena_used
		for _ in 0 ..< 10 {
			if !reset_world(state, host) {
				v.failed = true
				return true
			}
		}
		after_res := framework.host_diagnostics(host).resources
		after_arena := framework.host_diagnostics(host).memory.world_arena_used
		if after_res.textures != baseline_res.textures ||
		   after_res.atlases != baseline_res.atlases ||
		   after_res.fonts != baseline_res.fonts ||
		   after_res.shaders != baseline_res.shaders ||
		   after_res.materials != baseline_res.materials ||
		   after_arena > baseline_arena {
			fmt.eprintf("FAIL [reset-stability]: res %v -> %v, arena %d -> %d.\n", baseline_res, after_res, baseline_arena, after_arena)
			v.failed = true
			return true
		}
	}

	// Leave world in active playing state with sparks for render-pass verification (.Direct + .Canvas).
	launch_ball(state.world, host, state.audio, ball_cfg)
	spawn_hit_sparks(state.world, {320, 180}, {0, -1}, {248, 113, 113, 255}, 6)
	framework.flush_entity_pool(&state.world.entities)
	return true
}

verify_m8_update :: proc(v: ^Verify_M8_State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if v.failed {
		return false
	}

	if !update(&v.game, host, tick) {
		v.failed = true
		return false
	}

	if v.step == 5 {
		if !framework.set_render_mode(host, .Canvas) {
			v.failed = true
			return false
		}
	} else if v.step >= 10 {
		diag := framework.host_diagnostics(host)
		fmt.printf(
			"Showcase profile (%s): frame=%.2f ms (cpu=%.2f ms, upd=%.2f ms, draw=%.2f ms, pres=%.2f ms) | subs=%d, ~%d est. batches (%d spr, %d prim) | ent=%d | world=%d B\n",
			"Debug" if ODIN_DEBUG else "Release",
			diag.timings.frame_ms,
			diag.timings.cpu_ms,
			diag.timings.update_ms,
			diag.timings.draw_ms,
			diag.timings.present_ms,
			diag.draw.submissions,
			diag.draw.estimated_batches,
			diag.draw.sprite_draws,
			diag.draw.primitive_draws,
			diag.world.entity_count,
			diag.memory.world_arena_used,
		)
		framework.request_quit(host)
	}
	return true
}

verify_m8_draw :: proc(v: ^Verify_M8_State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	if !draw(&v.game, host, target, frame) {
		v.failed = true
		framework.request_quit(host)
		return false
	}

	v.step += 1
	return true
}

verify_m8_shutdown :: proc(v: ^Verify_M8_State, host: ^framework.Host) {
	shutdown(&v.game, host)
}

run_m8_verify :: proc() -> int {
	game := framework.Game(Verify_M8_State){
		init     = verify_m8_init,
		update   = verify_m8_update,
		draw     = verify_m8_draw,
		shutdown = verify_m8_shutdown,
	}
	cfg := framework.Run_Config{
		title                = "MonOdin Brick Breaker M8 Verify",
		width                = 1280,
		height               = 720,
		tick_hz              = 60,
		logical_width        = GAME_WIDTH,
		logical_height       = GAME_HEIGHT,
		window_mode          = .Windowed,
		render_mode          = .Direct,
		default_filter       = .Nearest,
		hidden               = true,
		disable_audio_device = true,
		action_count         = len(Action),
	}

	if !framework.run(game, cfg) {
		fmt.eprintln("M8 brick-breaker verification FAILED.")
		return 1
	}

	fmt.println("M8 brick-breaker gameplay acceptance checks PASSED.")
	return 0
}
