package main

import "../framework"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

GAME_WIDTH :: 640
GAME_HEIGHT :: 360
ARENA_MARGIN_X :: f32(24)
ARENA_TOP :: f32(58)
ARENA_BOTTOM :: f32(344)
WALL_THICKNESS :: f32(4)

PADDLE_BASE_WIDTH :: f32(48)
PADDLE_HEIGHT :: f32(8)
PADDLE_Y :: f32(328)

BALL_RADIUS :: f32(5)

BRICK_WIDTH :: f32(36)
BRICK_HEIGHT :: f32(12)

Action :: enum {
	Left,
	Right,
	Pointer,
	Launch,
	Reset,
	Pause,
	Toggle_Render_Mode,
	Toggle_Integer_Scale,
	Toggle_Fullscreen,
	Toggle_Diagnostics,
	Reload_Assets,
	Quit,
}

Paddle_Config :: struct {
	speed: f32,
	width: f32,
	tint:  framework.Color,
	label: string,
}

Ball_Config :: struct {
	minimum_vertical_speed: f32,
	speed:                  f32,
	tint:                   framework.Color,
}

Brick_Layout_Config :: struct {
	columns:    int,
	rows:       int,
	gap_x:      f32,
	gap_y:      f32,
	row_0_tint: framework.Color,
	row_1_tint: framework.Color,
	row_2_tint: framework.Color,
	row_3_tint: framework.Color,
}

Presentation_Config :: struct {
	render_mode:      framework.Render_Mode,
	integer_scale:    bool,
	background_color: framework.Color,
	wall_color:       framework.Color,
}

Effect_Config :: struct {
	fog_opacity: f32,
	distortion:  f32,
	fog_tint:    [4]f32,
}

Game_Configs :: struct {
	paddle:       framework.Config_Handle(Paddle_Config),
	ball:         framework.Config_Handle(Ball_Config),
	bricks:       framework.Config_Handle(Brick_Layout_Config),
	presentation: framework.Config_Handle(Presentation_Config),
	effects:      framework.Config_Handle(Effect_Config),
}

Sprite_Atlas :: struct {
	handle:     framework.Atlas_Handle,
	white:      framework.Region_Handle,
	paddle:     framework.Region_Handle,
	brick:      framework.Region_Handle,
	ball_pulse: framework.Clip_Handle,
}

Game_Audio :: struct {
	brick_hit:  framework.Sound_Handle,
	paddle_hit: framework.Sound_Handle,
	wall_hit:   framework.Sound_Handle,
	launch:     framework.Sound_Handle,
	lose_life:  framework.Sound_Handle,
	win:        framework.Sound_Handle,
}

Game_State :: struct {
	atlas:            Sprite_Atlas,
	ui_font:          framework.Font_Handle,
	audio:            Game_Audio,
	configs:          Game_Configs,
	applied_pres_rev: u32,
	world:            ^World_State,
	paused:           bool,
	show_diagnostics: bool,
}

World_State :: struct {
	camera:       framework.Camera,
	entities:     framework.Entity_Pool(Entity),
	paddle_id:    framework.Entity_Id,
	ball_id:      framework.Entity_Id,
	brick_layout: Brick_Layout_Config, // Captured on world reset (.On_Reset policy).
	score:        int,
	lives:        int,
}

// Resolve a repo-relative asset or config path from the working directory or relative
// to build/<cfg>/ when launched directly from the output directory.
resolve_repo_file :: proc(host: ^framework.Host, rel_path: string) -> string {
	if os.is_file(rel_path) {
		return rel_path
	}

	base := framework.host_base_path(host)
	if len(base) > 0 {
		if packaged, err := filepath.join({base, rel_path}, context.temp_allocator); err == nil && os.is_file(packaged) {
			return packaged
		}
		if dev_path, err := filepath.join({base, "..", "..", rel_path}, context.temp_allocator); err == nil && os.is_file(dev_path) {
			return dev_path
		}
	}

	return rel_path
}

// Semantic validator ensuring minimum_vertical_speed never exceeds total ball speed.
validate_ball_config :: proc(cfg: ^Ball_Config, err: ^strings.Builder) -> bool {
	if cfg.minimum_vertical_speed > cfg.speed {
		fmt.sbprintf(
			err,
			"minimum_vertical_speed (%g) cannot exceed speed (%g)",
			cfg.minimum_vertical_speed,
			cfg.speed,
		)
		return false
	}
	return true
}

// Semantic validator ensuring the configured brick formation fits inside the arena width.
validate_brick_layout :: proc(cfg: ^Brick_Layout_Config, err: ^strings.Builder) -> bool {
	available_w := f32(GAME_WIDTH) - (ARENA_MARGIN_X + WALL_THICKNESS) * 2
	needed_w := f32(cfg.columns) * BRICK_WIDTH + f32(max(cfg.columns - 1, 0)) * cfg.gap_x
	if needed_w > available_w {
		fmt.sbprintf(
			err,
			"brick layout width (%.0f px for %d cols) exceeds arena width (%.0f px)",
			needed_w,
			cfg.columns,
			available_w,
		)
		return false
	}
	return true
}

// Register all five brick-breaker tuning config records with defaults, constraints,
// semantic validators, and live reload watching.
register_showcase_configs :: proc(host: ^framework.Host) -> (Game_Configs, bool) {
	paddle_constraints := [?]framework.Config_Constraint{
		{field = "speed", has_min = true, min_val = 20, has_max = true, max_val = 1000},
		{field = "width", has_min = true, min_val = 16, has_max = true, max_val = 240},
	}
	paddle, ok_p := framework.register_config(
		host,
		framework.Config_Desc(Paddle_Config){
			path        = resolve_repo_file(host, "config/paddle.cfg"),
			defaults    = {speed = 240, width = 48, tint = framework.WHITE, label = "Paddle"},
			policy      = .Immediate,
			constraints = paddle_constraints[:],
			watch       = true,
		},
	)
	if !ok_p {
		return {}, false
	}

	ball_constraints := [?]framework.Config_Constraint{
		{field = "minimum_vertical_speed", has_min = true, min_val = 1, has_max = true, max_val = 800},
		{field = "speed", has_min = true, min_val = 10, has_max = true, max_val = 1000},
	}
	ball, ok_b := framework.register_config(
		host,
		framework.Config_Desc(Ball_Config){
			path        = resolve_repo_file(host, "config/ball.cfg"),
			defaults    = {minimum_vertical_speed = 60, speed = 220, tint = framework.WHITE},
			policy      = .Immediate,
			constraints = ball_constraints[:],
			validator   = validate_ball_config,
			watch       = true,
		},
	)
	if !ok_b {
		return {}, false
	}

	brick_constraints := [?]framework.Config_Constraint{
		{field = "columns", has_min = true, min_val = 1, has_max = true, max_val = 16},
		{field = "rows", has_min = true, min_val = 1, has_max = true, max_val = 8},
		{field = "gap_x", has_min = true, min_val = 0, has_max = true, max_val = 32},
		{field = "gap_y", has_min = true, min_val = 0, has_max = true, max_val = 32},
	}
	bricks, ok_br := framework.register_config(
		host,
		framework.Config_Desc(Brick_Layout_Config){
			path = resolve_repo_file(host, "config/bricks.cfg"),
			defaults = {
				columns    = 14,
				rows       = 4,
				gap_x      = 4,
				gap_y      = 4,
				row_0_tint = {248, 113, 113, 255},
				row_1_tint = {251, 191, 36, 255},
				row_2_tint = {52, 211, 153, 255},
				row_3_tint = {96, 165, 250, 255},
			},
			policy      = .On_Reset,
			constraints = brick_constraints[:],
			validator   = validate_brick_layout,
			watch       = true,
		},
	)
	if !ok_br {
		return {}, false
	}

	presentation, ok_pr := framework.register_config(
		host,
		framework.Config_Desc(Presentation_Config){
			path = resolve_repo_file(host, "config/presentation.cfg"),
			defaults = {
				render_mode      = .Direct,
				integer_scale    = false,
				background_color = {17, 24, 39, 255},
				wall_color       = {51, 65, 85, 255},
			},
			policy = .Immediate,
			watch  = true,
		},
	)
	if !ok_pr {
		return {}, false
	}

	effect_constraints := [?]framework.Config_Constraint{
		{field = "fog_opacity", has_min = true, min_val = 0, has_max = true, max_val = 1},
		{field = "distortion", has_min = true, min_val = 0, has_max = true, max_val = 0.5},
	}
	effects, ok_e := framework.register_config(
		host,
		framework.Config_Desc(Effect_Config){
			path = resolve_repo_file(host, "config/effects.cfg"),
			defaults = {
				fog_opacity = 0.35,
				distortion  = 0.04,
				fog_tint    = {0.15, 0.85, 0.95, 1.0},
			},
			policy      = .Immediate,
			constraints = effect_constraints[:],
			watch       = true,
		},
	)
	if !ok_e {
		return {}, false
	}

	return {
		paddle       = paddle,
		ball         = ball,
		bricks       = bricks,
		presentation = presentation,
		effects      = effects,
	}, true
}

// Load the application-scoped brick-breaker PNG sprite atlas and resolve stable
// region/clip handles that survive live atlas repacks.
load_showcase_atlas :: proc(host: ^framework.Host) -> (Sprite_Atlas, bool) {
	atlas_path := resolve_repo_file(host, "assets/sprites/brick_breaker.atlas")
	handle, ok := framework.load_atlas(host, atlas_path, {scope = .Application, watch = true})
	if !ok {
		return {}, false
	}

	white, ok_w := framework.atlas_find_region(host, handle, "white")
	paddle, ok_p := framework.atlas_find_region(host, handle, "paddle")
	brick, ok_b := framework.atlas_find_region(host, handle, "brick")
	ball_pulse, ok_c := framework.atlas_find_clip(host, handle, "ball_pulse")
	if !ok_w || !ok_p || !ok_b || !ok_c {
		fmt.eprintln("Brick-breaker atlas is missing required regions (white, paddle, brick) or clip (ball_pulse).")
		_ = framework.destroy_atlas(host, handle)
		return {}, false
	}

	return {
		handle     = handle,
		white      = white,
		paddle     = paddle,
		brick      = brick,
		ball_pulse = ball_pulse,
	}, true
}

// Apply presentation config changes whenever Presentation_Config's revision advances.
apply_presentation_config :: proc(state: ^Game_State, host: ^framework.Host) -> bool {
	pres, rev, ok := framework.config_get(host, state.configs.presentation)
	if !ok || rev == state.applied_pres_rev {
		return true
	}

	if !framework.set_render_mode(host, pres.render_mode) {
		return false
	}
	framework.set_integer_scale(host, pres.integer_scale)
	state.applied_pres_rev = rev
	return true
}

// Load application-scoped WAV sound effects for brick-breaker gameplay.
load_showcase_audio :: proc(host: ^framework.Host) -> (Game_Audio, bool) {
	audio: Game_Audio
	ok: bool

	if audio.brick_hit, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/brick_hit.wav")); !ok {
		return audio, false
	}
	if audio.paddle_hit, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/paddle_hit.wav")); !ok {
		return audio, false
	}
	if audio.wall_hit, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/wall_hit.wav")); !ok {
		return audio, false
	}
	if audio.launch, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/launch.wav")); !ok {
		return audio, false
	}
	if audio.lose_life, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/lose_life.wav")); !ok {
		return audio, false
	}
	if audio.win, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/win.wav")); !ok {
		return audio, false
	}

	return audio, true
}

// Destroy all application-scoped sound handles owned by audio.
destroy_showcase_audio :: proc(host: ^framework.Host, audio: ^Game_Audio) {
	_ = framework.destroy_sound(host, audio.brick_hit)
	_ = framework.destroy_sound(host, audio.paddle_hit)
	_ = framework.destroy_sound(host, audio.wall_hit)
	_ = framework.destroy_sound(host, audio.launch)
	_ = framework.destroy_sound(host, audio.lose_life)
	_ = framework.destroy_sound(host, audio.win)
	audio^ = {}
}

// Initialize persistent game configs, atlas assets, bitmap font, audio, and initial world.
init :: proc(state: ^Game_State, host: ^framework.Host) -> bool {
	configs, cfg_ok := register_showcase_configs(host)
	if !cfg_ok {
		return false
	}
	state.configs = configs

	if !apply_presentation_config(state, host) {
		return false
	}

	atlas, ok := load_showcase_atlas(host)
	if !ok {
		return false
	}
	state.atlas = atlas

	font, font_ok := framework.load_bitmap_font(host, resolve_repo_file(host, "assets/fonts/ui_font.font"), {scope = .Application, filter = .Nearest})
	if !font_ok {
		return false
	}
	state.ui_font = font

	audio, audio_ok := load_showcase_audio(host)
	if !audio_ok {
		return false
	}
	state.audio = audio

	return reset_world(state, host)
}

// Replace the current world in state, releasing any world-scoped GPU assets before
// resetting the world arena and snapshotting On_Reset configs (such as brick layout).
reset_world :: proc(state: ^Game_State, host: ^framework.Host) -> bool {
	allocators := framework.host_allocators(host)
	state.world = nil
	state.paused = false
	framework.stop_all_sounds(host)
	framework.release_world_assets(host)
	framework.reset_world_memory(allocators)

	world, err := new(World_State, allocators.world_allocator)
	if err != nil {
		fmt.eprintf("Could not allocate the brick-breaker world: %v\n", err)
		return false
	}

	paddle_cfg, _, _ := framework.config_get(host, state.configs.paddle)
	ball_cfg, _, _ := framework.config_get(host, state.configs.ball)
	bricks_cfg, _, _ := framework.config_get(host, state.configs.bricks)

	world.camera = framework.Camera{}
	world.brick_layout = bricks_cfg
	world.score = 0
	world.lives = 3

	initial_cap := bricks_cfg.rows * bricks_cfg.columns + 16
	framework.entity_pool_init(&world.entities, allocators.world_allocator, initial_cap)

	paddle_pos := [2]f32{GAME_WIDTH * 0.5, PADDLE_Y}
	world.paddle_id = framework.spawn_entity(
		&world.entities,
		Entity{
			header = {flags = framework.ENTITY_FLAGS_DEFAULT},
			position = paddle_pos,
			previous_position = paddle_pos,
			size = {paddle_cfg.width, PADDLE_HEIGHT},
			tint = paddle_cfg.tint,
			collision_layer = LAYER_PADDLE,
			kind = Paddle_Data{width = paddle_cfg.width, height = PADDLE_HEIGHT},
		},
	)

	ball_pos := [2]f32{paddle_pos[0], PADDLE_Y - PADDLE_HEIGHT * 0.5 - BALL_RADIUS - 2}
	world.ball_id = framework.spawn_entity(
		&world.entities,
		Entity{
			header = {flags = framework.ENTITY_FLAGS_DEFAULT},
			position = ball_pos,
			previous_position = ball_pos,
			size = {BALL_RADIUS * 2, BALL_RADIUS * 2},
			tint = ball_cfg.tint,
			collision_layer = LAYER_BALL,
			kind = Ball_Data{
				radius   = BALL_RADIUS,
				anim     = framework.animation_play(state.atlas.ball_pulse),
				launched = false,
			},
		},
	)

	row_colors := [4]framework.Color{
		bricks_cfg.row_0_tint,
		bricks_cfg.row_1_tint,
		bricks_cfg.row_2_tint,
		bricks_cfg.row_3_tint,
	}
	total_bricks_w := f32(bricks_cfg.columns) * BRICK_WIDTH + f32(max(bricks_cfg.columns - 1, 0)) * bricks_cfg.gap_x
	brick_start_x := (f32(GAME_WIDTH) - total_bricks_w) * 0.5 + BRICK_WIDTH * 0.5
	brick_start_y := ARENA_TOP + WALL_THICKNESS + 24

	for row in 0 ..< bricks_cfg.rows {
		row_tint := row_colors[row % len(row_colors)]
		for col in 0 ..< bricks_cfg.columns {
			bx := brick_start_x + f32(col) * (BRICK_WIDTH + bricks_cfg.gap_x)
			by := brick_start_y + f32(row) * (BRICK_HEIGHT + bricks_cfg.gap_y)
			_ = framework.spawn_entity(
				&world.entities,
				Entity{
					header = {flags = framework.ENTITY_FLAGS_DEFAULT},
					position = {bx, by},
					previous_position = {bx, by},
					size = {BRICK_WIDTH, BRICK_HEIGHT},
					tint = row_tint,
					collision_layer = LAYER_BRICK,
					kind = Brick_Data{row = row, col = col, hp = 1, max_hp = 1},
				},
			)
		}
	}

	framework.host_set_world_diagnostics(host, framework.entity_count(&world.entities))
	state.world = world
	return true
}

// Handle game controls, apply Immediate config reloads at the pre-update boundary,
// and advance the paddle and ball animation by tick.dt while play is active.
update :: proc(state: ^Game_State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if !apply_presentation_config(state, host) {
		return false
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Render_Mode)) {
		next_mode := framework.Render_Mode.Canvas if framework.host_render_mode(host) == .Direct else .Direct
		if !framework.set_render_mode(host, next_mode) {
			return false
		}
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Integer_Scale)) {
		framework.set_integer_scale(host, !framework.host_integer_scale(host))
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Fullscreen)) {
		next_window := framework.Window_Mode.Windowed if framework.host_window_mode(host) != .Windowed else .Borderless_Fullscreen
		if !framework.set_window_mode(host, next_window) {
			return false
		}
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Diagnostics)) {
		state.show_diagnostics = !state.show_diagnostics
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reload_Assets)) {
		framework.reload_assets_now(host)
		framework.reload_configs_now(host)
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset)) {
		if !reset_world(state, host) {
			return false
		}
		_ = framework.play_sound(host, state.audio.launch, .UI, 0.7)
		return true
	}

	world := state.world
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Pause)) {
		state.paused = !state.paused
		if state.paused {
			framework.pause_all_sounds(host)
		} else {
			framework.resume_all_sounds(host)
		}
		for &e in framework.entity_dense_slice(&world.entities) {
			e.previous_position = e.position
		}
		return true
	}
	if state.paused {
		return true
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Launch)) {
		_ = framework.play_sound(host, state.audio.brick_hit, .SFX, 0.85)
	}

	paddle_cfg, _, _ := framework.config_get(host, state.configs.paddle)
	ball_cfg, _, _ := framework.config_get(host, state.configs.ball)

	paddle_x: f32 = GAME_WIDTH * 0.5
	if paddle := framework.entity_get(&world.entities, world.paddle_id); paddle != nil {
		paddle.previous_position = paddle.position

		mouse_drag := framework.action_value(tick.input, framework.Action_Id(Action.Pointer)) > 0
		if pointer_world, inside := framework.pointer_world_position(tick.input, world.camera); mouse_drag && inside {
			paddle.position[0] = pointer_world[0]
		} else {
			right := framework.action_value(tick.input, framework.Action_Id(Action.Right))
			left := framework.action_value(tick.input, framework.Action_Id(Action.Left))
			paddle.position[0] += (right - left) * paddle_cfg.speed * tick.dt
		}

		half_w := paddle_cfg.width * 0.5
		min_x := ARENA_MARGIN_X + WALL_THICKNESS + half_w
		max_x := f32(GAME_WIDTH) - ARENA_MARGIN_X - WALL_THICKNESS - half_w
		paddle.position[0] = clamp(paddle.position[0], min_x, max_x)
		paddle.size[0] = paddle_cfg.width
		paddle.tint = paddle_cfg.tint
		if pdata, ok := &paddle.kind.(Paddle_Data); ok {
			pdata.width = paddle_cfg.width
		}
		paddle_x = paddle.position[0]
	}

	if ball := framework.entity_get(&world.entities, world.ball_id); ball != nil {
		ball.previous_position = ball.position
		ball.position = {paddle_x, PADDLE_Y - PADDLE_HEIGHT * 0.5 - BALL_RADIUS - 2}
		ball.tint = ball_cfg.tint
		if bdata, ok := &ball.kind.(Ball_Data); ok {
			_ = framework.advance_animation(host, &bdata.anim, tick.dt)
		}
	}

	framework.flush_entity_pool(&world.entities)
	framework.host_set_world_diagnostics(host, framework.entity_count(&world.entities))
	return true
}

// Draw the world pass (batched arena walls, bricks, paddle, and animated ball)
// followed by a native-resolution screen/UI pass. Returns false on a draw error.
draw :: proc(
	state: ^Game_State,
	host: ^framework.Host,
	target: ^framework.Draw,
	frame: framework.Frame,
) -> bool {
	world := state.world
	pres_cfg, _, _ := framework.config_get(host, state.configs.presentation)

	white_region, ok_w := framework.atlas_region_sprite(host, state.atlas.white)
	brick_region, ok_b := framework.atlas_region_sprite(host, state.atlas.brick)
	paddle_region, ok_p := framework.atlas_region_sprite(host, state.atlas.paddle)
	if !ok_w || !ok_b || !ok_p {
		return false
	}

	if !framework.begin_world_pass(target, world.camera, pres_cfg.background_color) {
		return false
	}

	// Arena walls drawn via the atlas's 1x1 white region so they batch with all sprites.
	arena_w := f32(GAME_WIDTH) - ARENA_MARGIN_X * 2
	arena_h := ARENA_BOTTOM - ARENA_TOP
	if !framework.draw_solid_rect(target, {ARENA_MARGIN_X, ARENA_TOP, arena_w, WALL_THICKNESS}, pres_cfg.wall_color, white_region) ||
	   !framework.draw_solid_rect(target, {ARENA_MARGIN_X, ARENA_TOP, WALL_THICKNESS, arena_h}, pres_cfg.wall_color, white_region) ||
	   !framework.draw_solid_rect(target, {f32(GAME_WIDTH) - ARENA_MARGIN_X - WALL_THICKNESS, ARENA_TOP, WALL_THICKNESS, arena_h}, pres_cfg.wall_color, white_region) {
		return false
	}

	// Draw all live, visible entities from the contiguous dense pool.
	dense := framework.entity_dense_slice(&world.entities)
	for e, idx in dense {
		if !framework.entity_dense_alive(&world.entities, idx) || .Visible not_in e.flags {
			continue
		}

		pos := entity_interpolated_position(e, frame.alpha)
		switch k in e.kind {
		case Brick_Data:
			if !framework.draw_sprite(
				target,
				{
					region    = brick_region,
					transform = {position = pos, scale = {1, 1}},
					tint      = e.tint,
				},
			) {
				return false
			}
		case Paddle_Data:
			paddle_scale_x := k.width / PADDLE_BASE_WIDTH
			if !framework.draw_sprite(
				target,
				{
					region    = paddle_region,
					transform = {position = pos, scale = {paddle_scale_x, 1}},
					tint      = e.tint,
				},
			) {
				return false
			}
		case Ball_Data:
			ball_region, ok_ball := framework.animation_current_region(host, k.anim)
			if !ok_ball {
				return false
			}
			if !framework.draw_sprite(
				target,
				{
					region    = ball_region,
					transform = {position = pos, scale = {1, 1}},
					tint      = e.tint,
				},
			) {
				return false
			}
		case Effect_Data:
			if !framework.draw_solid_rect(
				target,
				{pos[0] - e.size[0] * 0.5, pos[1] - e.size[1] * 0.5, e.size[0], e.size[1]},
				e.tint,
				white_region,
			) {
				return false
			}
		}
	}

	if !framework.end_world_pass(target) {
		return false
	}

	// Native-resolution screen/UI pass aligned to the playable presentation viewport.
	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	ink := framework.Color{216, 228, 244, 255}
	muted := framework.Color{148, 163, 184, 255}
	accent := framework.Color{97, 218, 199, 255}
	shadow := framework.Color{8, 12, 20, 220}

	mode_label := "Canvas" if framework.host_render_mode(host) == .Canvas else "Direct"
	scale_label := "Integer" if framework.host_integer_scale(host) else "Fit"
	audio_label := "Audio" if framework.audio_device_available(host) else "Silent"
	score_str := fmt.tprintf("SCORE %05d", world.score)
	lives_str := fmt.tprintf("LIVES %d", world.lives)
	status_str := fmt.tprintf("%s (%s) | %s | M:Mode I:Scale F3:Stats F5:Reload F11:FS", mode_label, scale_label, audio_label)
	controls_str := "Move: Arrows/AD/Pad/Mouse | Space: SFX | P: Pause | R: Reset | Esc: Quit"

	if !framework.draw_line(target, {ARENA_MARGIN_X, 50}, {f32(GAME_WIDTH) - ARENA_MARGIN_X, 50}, accent) ||
	   !framework.draw_text(target, state.ui_font, {ARENA_MARGIN_X, 8}, "BRICK BREAKER", {scale = 1.5, color = accent, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, 10}, score_str, {scale = 1.25, color = ink, align = .Center, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {f32(GAME_WIDTH) - ARENA_MARGIN_X, 10}, lives_str, {scale = 1.25, color = {251, 191, 36, 255}, align = .Right, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {ARENA_MARGIN_X, 26}, controls_str, {scale = 1.0, color = muted}) ||
	   !framework.draw_text(target, state.ui_font, {ARENA_MARGIN_X, 37}, status_str, {scale = 1.0, color = muted}) {
		return false
	}

	if state.paused || frame.suspended {
		label := "PAUSED" if state.paused else "SUSPENDED"
		if !framework.draw_text(
			target,
			state.ui_font,
			{GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 - 10},
			label,
			{scale = 2.0, color = ink, align = .Center, shadow_color = shadow},
		) {
			return false
		}
	}

	if !framework.end_screen_pass(target) {
		return false
	}

	if !framework.draw_reload_error_banner(target, host) {
		return false
	}

	if state.show_diagnostics {
		return framework.draw_diagnostics_overlay(target, host)
	}

	return true
}

// Release game-owned GPU atlases, fonts, audio, and world state before host shutdown.
shutdown :: proc(state: ^Game_State, host: ^framework.Host) {
	framework.stop_all_sounds(host)
	destroy_showcase_audio(host, &state.audio)

	if framework.font_valid(host, state.ui_font) {
		_ = framework.destroy_font(host, state.ui_font)
		state.ui_font = {}
	}

	if framework.atlas_handle_valid(state.atlas.handle) {
		_ = framework.destroy_atlas(host, state.atlas.handle)
		state.atlas = {}
	}

	state.world = nil
	framework.release_world_assets(host)
	framework.reset_world_memory(framework.host_allocators(host))
}
