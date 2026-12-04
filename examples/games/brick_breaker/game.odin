package main

import "../../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"
import "core:strings"

GAME_WIDTH :: 640
GAME_HEIGHT :: 360
ARENA_MARGIN_X :: f32(24)
ARENA_BOTTOM :: f32(16)
ARENA_TOP :: f32(302)
WALL_THICKNESS :: f32(4)

PADDLE_BASE_WIDTH :: f32(48)
PADDLE_HEIGHT :: f32(8)
PADDLE_Y :: f32(32)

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
	Toggle_Fog,
	Toggle_Render_Mode,
	Toggle_Integer_Scale,
	Toggle_Fullscreen,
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

Fog_Params :: struct {
	tint:    [4]f32,
	motion:  [4]f32,
	shaping: [4]f32,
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

Fog_Decoration :: struct {
	available:   bool,
	enabled:     bool,
	surface_tex: framework.Texture_Handle,
	noise_tex:   framework.Texture_Handle,
	shader:      framework.Shader_Handle,
	material:    framework.Material_Handle,
}

Game_State :: struct {
	atlas:            Sprite_Atlas,
	ui_font:          framework.Font_Handle,
	audio:            Game_Audio,
	fog:              Fog_Decoration,
	configs:          Game_Configs,
	applied_pres_rev: u32,
	world:            ^World_State,
	paused:           bool,
	elapsed_time:     f32,
}

World_State :: struct {
	camera:             framework.Camera,
	entities:           framework.Entity_Pool(Entity),
	particles:          framework.Particle_System,
	ball_trail:         framework.Particle_Emitter_Handle,
	colliders:          [dynamic]framework.Collider,
	collision_counters: framework.Collision_Counters,
	paddle_id:          framework.Entity_Id,
	ball_id:            framework.Entity_Id,
	brick_layout:       Brick_Layout_Config, // Captured on world reset (.On_Reset policy).
	applied_ball_rev:   u32,
	play_state:         Play_State,
	bricks_remaining:   int,
	score:              int,
	lives:              int,
	combo:              int,
}

// Resolve an asset or config path across packaged builds (assets/ or config/ beside the
// executable) and repo development runs (examples/games/brick_breaker/<rel_path>).
resolve_repo_file :: proc(host: ^framework.Host, rel_path: string) -> string {
	if os.is_file(rel_path) {
		return rel_path
	}

	if ex_path, err := filepath.join({"examples", "games", "brick_breaker", rel_path}, context.temp_allocator); err == nil && os.is_file(ex_path) {
		return ex_path
	}

	base := framework.host_base_path(host)
	if len(base) > 0 {
		if packaged, err := filepath.join({base, rel_path}, context.temp_allocator); err == nil && os.is_file(packaged) {
			return packaged
		}
		if dev_ex, err := filepath.join({base, "..", "..", "examples", "games", "brick_breaker", rel_path}, context.temp_allocator); err == nil && os.is_file(dev_ex) {
			return dev_ex
		}
		if dev_root, err := filepath.join({base, "..", "..", rel_path}, context.temp_allocator); err == nil && os.is_file(dev_root) {
			return dev_root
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
			defaults    = {minimum_vertical_speed = 60, speed = 240, tint = framework.WHITE},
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
				row_0_tint = framework.CORAL,
				row_1_tint = framework.AMBER,
				row_2_tint = framework.EMERALD,
				row_3_tint = framework.CORNFLOWER_BLUE,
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
				background_color = framework.OBSIDIAN,
				wall_color       = framework.SLATE_DARK,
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

// Create the optional ambient fog decoration material using standalone textures and
// fog.hlsl (with live reload in dev builds or precompiled shaders/fog.dxil in packages).
// Failure degrades gracefully without blocking gameplay.
init_fog_decoration :: proc(host: ^framework.Host) -> Fog_Decoration {
	fog: Fog_Decoration

	// Standalone 64x64 white surface texture (full [0, 1] UVs per M3 shader contract).
	white_pixels: [64 * 64]framework.Color
	for &p in white_pixels {
		p = framework.WHITE
	}
	surface_tex, ok_s := framework.create_texture_rgba(host, 64, 64, white_pixels[:], .Linear, .Alpha, .Application)
	if !ok_s {
		return fog
	}

	// Standalone tileable 64x64 procedural noise texture for t1/s1 sampling.
	noise_pixels: [64 * 64]framework.Color
	TAU :: f32(math.TAU)
	for y in 0 ..< 64 {
		v := f32(y) / 64.0
		for x in 0 ..< 64 {
			u := f32(x) / 64.0
			n1 := 0.5 + 0.25 * math.sin(u * TAU * 2.0 + math.cos(v * TAU * 2.0)) +
				0.25 * math.cos(v * TAU * 3.0 - math.sin(u * TAU * 2.0))
			n2 := 0.5 + 0.25 * math.cos((u + v) * TAU * 2.0) +
				0.25 * math.sin((u - v) * TAU * 3.0)
			r := u8(clamp(n1 * 255.0, 0, 255))
			g := u8(clamp(n2 * 255.0, 0, 255))
			b := u8(clamp((n1 * 0.5 + n2 * 0.5) * 255.0, 0, 255))
			noise_pixels[y * 64 + x] = {r, g, b, 255}
		}
	}
	noise_tex, ok_n := framework.create_texture_rgba(host, 64, 64, noise_pixels[:], .Linear, .None, .Application)
	if !ok_n {
		_ = framework.destroy_texture(host, surface_tex)
		return fog
	}

	hlsl_path := resolve_repo_file(host, "assets/shaders/fog.hlsl")
	dxil_path := resolve_repo_file(host, "shaders/fog.dxil")

	shader: framework.Shader_Handle
	ok_sh := false
	if os.is_file(dxil_path) && !os.is_file(hlsl_path) {
		shader, ok_sh = framework.create_shader(
			host,
			{
				name           = "fog",
				dxil_path      = dxil_path,
				uniform_type   = Fog_Params,
				extra_textures = 1,
			},
		)
	} else if os.is_file(hlsl_path) {
		shader, ok_sh = framework.create_shader(
			host,
			{
				name           = "fog",
				source_path    = hlsl_path,
				uniform_type   = Fog_Params,
				extra_textures = 1,
				watch          = true,
			},
		)
		if !ok_sh && os.is_file(dxil_path) {
			shader, ok_sh = framework.create_shader(
				host,
				{
					name           = "fog",
					dxil_path      = dxil_path,
					uniform_type   = Fog_Params,
					extra_textures = 1,
				},
			)
		}
	}

	if !ok_sh {
		_ = framework.destroy_texture(host, noise_tex)
		_ = framework.destroy_texture(host, surface_tex)
		return fog
	}

	extra := [1]framework.Material_Texture_Binding{
		{texture = noise_tex, filter = .Linear, address = .Repeat},
	}
	mat, ok_m := framework.create_material(
		host,
		{
			shader          = shader,
			primary_texture = surface_tex,
			extra_textures  = extra[:],
		},
	)
	if !ok_m {
		_ = framework.destroy_shader(host, shader)
		_ = framework.destroy_texture(host, noise_tex)
		_ = framework.destroy_texture(host, surface_tex)
		return fog
	}

	fog.available = true
	fog.enabled = true
	fog.surface_tex = surface_tex
	fog.noise_tex = noise_tex
	fog.shader = shader
	fog.material = mat
	return fog
}

// Release all GPU resources owned by the optional fog decoration.
destroy_fog_decoration :: proc(host: ^framework.Host, fog: ^Fog_Decoration) {
	if !fog.available {
		return
	}
	_ = framework.destroy_material(host, fog.material)
	_ = framework.destroy_shader(host, fog.shader)
	_ = framework.destroy_texture(host, fog.noise_tex)
	_ = framework.destroy_texture(host, fog.surface_tex)
	fog^ = {}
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

	if audio.brick_hit, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/brick_hit.wav"), {watch = true}); !ok {
		return audio, false
	}
	if audio.paddle_hit, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/paddle_hit.wav"), {watch = true}); !ok {
		return audio, false
	}
	if audio.wall_hit, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/wall_hit.wav"), {watch = true}); !ok {
		return audio, false
	}
	if audio.launch, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/launch.wav"), {watch = true}); !ok {
		return audio, false
	}
	if audio.lose_life, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/lose_life.wav"), {watch = true}); !ok {
		return audio, false
	}
	if audio.win, ok = framework.load_sound(host, resolve_repo_file(host, "assets/audio/win.wav"), {watch = true}); !ok {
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

// Initialize persistent game configs, atlas assets, bitmap font, audio, optional fog, and initial world.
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

	state.fog = init_fog_decoration(host)
	framework.set_inspector_entity_hooks(host, {
		user_data     = state,
		list_entities = brick_breaker_list_entities,
		inspect_rows  = brick_breaker_inspect_entity,
	})
	return reset_world(state, host)
}

// Replace the current world in state, releasing any world-scoped GPU/audio assets before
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
	ball_cfg, ball_rev, _ := framework.config_get(host, state.configs.ball)
	bricks_cfg, _, _ := framework.config_get(host, state.configs.bricks)

	world.camera = framework.camera_bottom_left({GAME_WIDTH, GAME_HEIGHT})
	world.brick_layout = bricks_cfg
	world.applied_ball_rev = ball_rev
	world.play_state = .Ready
	world.score = 0
	world.lives = 3
	world.combo = 0

	initial_cap := bricks_cfg.rows * bricks_cfg.columns + 48
	framework.entity_pool_init(&world.entities, allocators.world_allocator, initial_cap)
	world.colliders = make([dynamic]framework.Collider, 0, initial_cap, allocators.world_allocator)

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

	ball_pos := ball_attached_position(paddle_pos[0], BALL_RADIUS)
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
	brick_start_y := ARENA_INNER_TOP - 24

	world.bricks_remaining = 0
	framework.particles_init(&world.particles, allocators.world_allocator, 512)
	trail_cfg := framework.Particle_Config{
		shape          = .Circle,
		shape_size     = {2, 2},
		space          = .World,
		emit_rate      = 75,
		lifetime_min   = 0.14,
		lifetime_max   = 0.24,
		speed_min      = 0,
		speed_max      = 12,
		angle_min_deg  = 0,
		angle_max_deg  = 360,
		drag           = 3.0,
		size_start_min = 7,
		size_start_max = 9,
		size_end_min   = 1,
		size_end_max   = 2,
		size_ease      = .Quadratic_Out,
		aspect         = 1,
		color_start    = framework.color_with_alpha(framework.DEEP_SKY_BLUE, 175),
		color_end      = framework.color_with_alpha(framework.CYAN, 0),
		color_ease     = .Linear,
		visual         = .Soft_Glow,
		blend          = .Additive,
	}
	world.ball_trail = framework.particles_add_emitter(&world.particles, ball_pos, trail_cfg, active = false)
	for row in 0 ..< bricks_cfg.rows {
		row_tint := row_colors[row % len(row_colors)]
		points := (bricks_cfg.rows - row) * 100
		for col in 0 ..< bricks_cfg.columns {
			bx := brick_start_x + f32(col) * (BRICK_WIDTH + bricks_cfg.gap_x)
			by := brick_start_y - f32(row) * (BRICK_HEIGHT + bricks_cfg.gap_y)
			_ = framework.spawn_entity(
				&world.entities,
				Entity{
					header = {flags = framework.ENTITY_FLAGS_DEFAULT},
					position = {bx, by},
					previous_position = {bx, by},
					size = {BRICK_WIDTH, BRICK_HEIGHT},
					tint = row_tint,
					collision_layer = LAYER_BRICK,
					kind = Brick_Data{row = row, col = col, hp = 1, max_hp = 1, points = points},
				},
			)
			world.bricks_remaining += 1
		}
	}

	framework.host_set_world_diagnostics(host, framework.entity_count(&world.entities))
	state.world = world
	return true
}

// Handle game controls, apply Immediate config reloads at the pre-update boundary,
// and advance paddle, ball sweeps, animation, and effects by tick.dt while active.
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

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Fog)) {
		if state.fog.available {
			state.fog.enabled = !state.fog.enabled
		}
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reload_Assets)) {
		framework.reload_assets_now(host)
		framework.reload_configs_now(host)
		framework.reload_audio_now(host)
		if state.fog.available {
			_ = framework.reload_shader_now(host, state.fog.shader)
		}
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset)) {
		if !reset_world(state, host) {
			return false
		}
		_ = framework.play_sound(host, state.audio.launch, .UI, 0.55)
		return true
	}

	world := state.world
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Pause)) {
		if world.play_state == .Ready || world.play_state == .Playing {
			state.paused = !state.paused
			if state.paused {
				framework.pause_all_sounds(host)
			} else {
				framework.resume_all_sounds(host)
			}
			for &e in framework.entity_dense_slice(&world.entities) {
				e.previous_position = e.position
			}
		}
		return true
	}
	if state.paused {
		return true
	}

	state.elapsed_time += tick.dt
	world.collision_counters = {}

	// Allow Space / Gamepad South to restart immediately from Won or Lost screens.
	if world.play_state == .Won || world.play_state == .Lost {
		step_effects(world, tick.dt)
		framework.particles_set_emitter_active(&world.particles, world.ball_trail, false)
		framework.particles_update(&world.particles, tick.dt)
		framework.flush_entity_pool(&world.entities)
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Launch)) {
			if !reset_world(state, host) {
				return false
			}
			_ = framework.play_sound(host, state.audio.launch, .UI, 0.55)
		}
		framework.host_set_world_diagnostics(host, framework.entity_count(&world.entities), world.collision_counters)
		return true
	}

	paddle_cfg, _, _ := framework.config_get(host, state.configs.paddle)
	ball_cfg, ball_rev, _ := framework.config_get(host, state.configs.ball)
	apply_ball_config_revision(world, ball_cfg, ball_rev)

	// Read unified keyboard/controller/pointer movement inputs.
	right := framework.action_value(tick.input, framework.Action_Id(Action.Right))
	left := framework.action_value(tick.input, framework.Action_Id(Action.Left))
	move_axis := right - left

	inspector_busy := framework.inspector_wants_mouse(host)
	mouse_drag := framework.action_value(tick.input, framework.Action_Id(Action.Pointer)) > 0 && !inspector_busy
	pointer_world, pointer_inside := framework.pointer_world_position(tick.input, world.camera)
	has_pointer_target := mouse_drag && pointer_inside

	step_paddle_with_sweep(
		world,
		host,
		state.audio,
		paddle_cfg,
		ball_cfg,
		move_axis,
		has_pointer_target,
		pointer_world[0],
		tick.dt,
	)

	// Serve ball on Space, Gamepad South, or fresh left-click inside the arena while in .Ready.
	click_launch := framework.action_pressed(tick.input, framework.Action_Id(Action.Pointer)) && pointer_inside && !inspector_busy
	if world.play_state == .Ready && (framework.action_pressed(tick.input, framework.Action_Id(Action.Launch)) || click_launch) {
		launch_ball(world, host, state.audio, ball_cfg)
	}

	step_ball_sweeps(world, host, state.audio, ball_cfg, tick.dt)

	if ball := framework.entity_get(&world.entities, world.ball_id); ball != nil {
		if bdata, ok := &ball.kind.(Ball_Data); ok {
			_ = framework.advance_animation(host, &bdata.anim, tick.dt)
		}
		framework.particles_set_emitter_pos(&world.particles, world.ball_trail, ball.position, world.play_state != .Playing)
		framework.particles_set_emitter_active(&world.particles, world.ball_trail, world.play_state == .Playing)
	}

	step_effects(world, tick.dt)
	framework.particles_update(&world.particles, tick.dt)
	framework.flush_entity_pool(&world.entities)
	framework.host_set_world_diagnostics(host, framework.entity_count(&world.entities), world.collision_counters)
	return true
}

// Draw the world pass (optional custom-material fog decoration + batched arena walls,
// bricks, paddle, animated ball, and sparks) followed by the native-resolution UI pass.
draw :: proc(
	state: ^Game_State,
	host: ^framework.Host,
	target: ^framework.Draw,
	frame: framework.Frame,
) -> bool {
	world := state.world
	pres_cfg, _, _ := framework.config_get(host, state.configs.presentation)
	eff_cfg, _, _ := framework.config_get(host, state.configs.effects)

	white_region, ok_w := framework.atlas_region_sprite(host, state.atlas.white)
	brick_region, ok_b := framework.atlas_region_sprite(host, state.atlas.brick)
	paddle_region, ok_p := framework.atlas_region_sprite(host, state.atlas.paddle)
	if !ok_w || !ok_b || !ok_p {
		return false
	}

	if !framework.begin_world_pass(target, world.camera, pres_cfg.background_color) {
		return false
	}

	// Optional ambient fog decoration drawn behind arena entities via custom HLSL material.
	if state.fog.available && state.fog.enabled && eff_cfg.fog_opacity > 0.001 {
		fog_params := Fog_Params{
			tint    = {eff_cfg.fog_tint[0], eff_cfg.fog_tint[1], eff_cfg.fog_tint[2], eff_cfg.fog_opacity * eff_cfg.fog_tint[3]},
			motion  = {0.06, -0.025, state.elapsed_time, eff_cfg.distortion},
			shaping = {2.4, 1.35, 1.4, 0},
		}
		if framework.set_material_params(host, state.fog.material, &fog_params) {
			arena_inner_w := ARENA_INNER_RIGHT - ARENA_INNER_LEFT
			fog_h := f32(140)
			_ = framework.draw_sprite(
				target,
				{
					region = framework.sprite_region(state.fog.surface_tex, {0, 0, 64, 64}, {0, 0}),
					transform = {
						position = {ARENA_INNER_LEFT, ARENA_BOTTOM},
						scale    = {arena_inner_w / 64.0, fog_h / 64.0},
					},
					tint     = framework.WHITE,
					material = state.fog.material,
				},
			)
		}
	}

	// Arena walls drawn via the atlas's 1x1 white region so they batch with all sprites.
	arena_w := f32(GAME_WIDTH) - ARENA_MARGIN_X * 2
	arena_h := ARENA_TOP - ARENA_BOTTOM
	if !framework.draw_solid_rect(target, {ARENA_MARGIN_X, ARENA_TOP - WALL_THICKNESS, arena_w, WALL_THICKNESS}, pres_cfg.wall_color, white_region) ||
	   !framework.draw_solid_rect(target, {ARENA_MARGIN_X, ARENA_BOTTOM, WALL_THICKNESS, arena_h}, pres_cfg.wall_color, white_region) ||
	   !framework.draw_solid_rect(target, {f32(GAME_WIDTH) - ARENA_MARGIN_X - WALL_THICKNESS, ARENA_BOTTOM, WALL_THICKNESS, arena_h}, pres_cfg.wall_color, white_region) {
		return false
	}

	// Draw all live, visible entities from the contiguous dense pool (single atlas batch!).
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
			if !framework.draw_solid_rect(target, framework.rect_from_center(pos, e.size), e.tint, white_region) {
				return false
			}
		}
	}

	if !framework.particles_draw(target, &world.particles, frame.alpha) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	// Native-resolution screen/UI pass aligned to the playable presentation viewport.
	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	ink := framework.ALICE_BLUE
	muted := framework.LIGHT_SLATE_GRAY
	accent := framework.TURQUOISE
	shadow := framework.color_with_alpha(framework.BLACK, 220)

	mode_label := "Canvas" if framework.host_render_mode(host) == .Canvas else "Direct"
	scale_label := "Integer" if framework.host_integer_scale(host) else "Fit"
	fog_label := "Fog:On" if (state.fog.available && state.fog.enabled) else "Fog:Off"
	score_str := fmt.tprintf("SCORE %05d", world.score)
	lives_str := fmt.tprintf("LIVES %d", world.lives)
	status_str := fmt.tprintf("%s (%s) | %s | F:Fog M:Mode I:Scale F3:Stats F4:Inspect F5:Reload F11:FS", mode_label, scale_label, fog_label)
	controls_str := "Move: Arrows/AD/Pad/Mouse | Space/Click: Launch | P: Pause | R: Reset | Esc: Quit"

	if !framework.draw_line(target, {ARENA_MARGIN_X, 50}, {f32(GAME_WIDTH) - ARENA_MARGIN_X, 50}, accent) ||
	   !framework.draw_text(target, state.ui_font, {ARENA_MARGIN_X, 8}, "BRICK BREAKER", {scale = 1.5, color = accent, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, 10}, score_str, {scale = 1.25, color = ink, align = .Center, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {f32(GAME_WIDTH) - ARENA_MARGIN_X, 10}, lives_str, {scale = 1.25, color = framework.AMBER, align = .Right, shadow_color = shadow}) ||
	   !framework.draw_text(target, state.ui_font, {ARENA_MARGIN_X, 26}, controls_str, {scale = 1.0, color = muted}) ||
	   !framework.draw_text(target, state.ui_font, {ARENA_MARGIN_X, 37}, status_str, {scale = 1.0, color = muted}) {
		return false
	}

	// State-specific HUD overlays (Ready, Paused/Suspended, Won, Lost).
	if state.paused || frame.suspended {
		card := framework.rect_from_center({GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 + 2}, {240, 56})
		label := "PAUSED" if state.paused else "SUSPENDED"
		if !framework.draw_solid_rect(target, card, framework.color_with_alpha(framework.OBSIDIAN, 224)) ||
		   !framework.draw_rect_outline(target, card, accent) ||
		   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 - 14}, label, {scale = 2.0, color = ink, align = .Center, shadow_color = shadow}) ||
		   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 + 12}, "P: RESUME   R: RESTART   ESC: QUIT", {scale = 1.0, color = muted, align = .Center}) {
			return false
		}
	} else {
		switch world.play_state {
		case .Ready:
			if !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, 244}, "PRESS SPACE OR CLICK TO LAUNCH", {scale = 1.25, color = accent, align = .Center, shadow_color = shadow}) {
				return false
			}
		case .Playing:
		case .Won:
			card := framework.rect_from_center({GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 + 1}, {280, 78})
			final_str := fmt.tprintf("FINAL SCORE: %05d", world.score)
			if !framework.draw_solid_rect(target, card, framework.color_with_alpha(framework.color_darken(framework.DARK_GREEN, 0.7), 232)) ||
			   !framework.draw_rect_outline(target, card, framework.EMERALD) ||
			   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 - 26}, "VICTORY!", {scale = 2.0, color = framework.EMERALD, align = .Center, shadow_color = shadow}) ||
			   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 + 2}, final_str, {scale = 1.25, color = ink, align = .Center, shadow_color = shadow}) ||
			   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 + 22}, "PRESS SPACE OR R TO PLAY AGAIN", {scale = 1.0, color = muted, align = .Center}) {
				return false
			}
		case .Lost:
			card := framework.rect_from_center({GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 + 1}, {280, 78})
			final_str := fmt.tprintf("FINAL SCORE: %05d", world.score)
			if !framework.draw_solid_rect(target, card, framework.color_with_alpha(framework.color_darken(framework.DARK_RED, 0.72), 232)) ||
			   !framework.draw_rect_outline(target, card, framework.CORAL) ||
			   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 - 26}, "GAME OVER", {scale = 2.0, color = framework.CORAL, align = .Center, shadow_color = shadow}) ||
			   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 + 2}, final_str, {scale = 1.25, color = ink, align = .Center, shadow_color = shadow}) ||
			   !framework.draw_text(target, state.ui_font, {GAME_WIDTH * 0.5, GAME_HEIGHT * 0.5 + 22}, "PRESS SPACE OR R TO RETRY", {scale = 1.0, color = muted, align = .Center}) {
				return false
			}
		}
	}

	return framework.end_screen_pass(target)
}

// Expose live Brick Breaker entities to the framework's in-game Entity inspector tab.
brick_breaker_list_entities :: proc(user_data: rawptr, out: ^[dynamic]framework.Inspector_Entity_Entry) {
	state := (^Game_State)(user_data)
	if state == nil || state.world == nil {
		return
	}
	world := state.world
	for e in framework.entity_dense_slice(&world.entities) {
		name := "Entity"
		tag := "other"
		sz := [2]f32{16, 16}
		switch k in e.kind {
		case Paddle_Data:
			name = "Paddle"
			tag = "player"
			sz = {k.width, k.height}
		case Ball_Data:
			name = "Ball"
			tag = "ball"
			sz = {k.radius * 2, k.radius * 2}
		case Brick_Data:
			name = fmt.tprintf("Brick[%d,%d]", k.row, k.col)
			tag = "brick"
			sz = {BRICK_WIDTH, BRICK_HEIGHT}
		case Effect_Data:
			name = "Spark"
			tag = "fx"
			sz = k.start_size
		}
		append(out, framework.Inspector_Entity_Entry{
			id       = e.id,
			name     = name,
			tag      = tag,
			position = e.position,
			size     = sz,
			active   = .Active in e.flags,
		})
	}
}

// Supply detailed per-entity rows for the selected entity in the in-game Entity inspector tab.
brick_breaker_inspect_entity :: proc(user_data: rawptr, id: framework.Entity_Id, out: ^[dynamic]framework.Inspector_Row) {
	state := (^Game_State)(user_data)
	if state == nil || state.world == nil {
		return
	}
	world := state.world
	e := framework.entity_get(&world.entities, id)
	if e == nil {
		return
	}
	append(out, framework.Inspector_Row{
		label = "vel",
		value = fmt.tprintf("(%.1f, %.1f)", e.velocity[0], e.velocity[1]),
	})
	switch k in e.kind {
	case Paddle_Data:
		append(out, framework.Inspector_Row{label = "size", value = fmt.tprintf("%.0f x %.0f", k.width, k.height)})
	case Ball_Data:
		append(out, framework.Inspector_Row{label = "radius", value = fmt.tprintf("%.1f", k.radius)})
		append(out, framework.Inspector_Row{label = "launched", value = fmt.tprintf("%v", k.launched)})
	case Brick_Data:
		append(out, framework.Inspector_Row{label = "hp", value = fmt.tprintf("%d / %d", k.hp, k.max_hp)})
		append(out, framework.Inspector_Row{label = "points", value = fmt.tprintf("%d", k.points)})
	case Effect_Data:
		append(out, framework.Inspector_Row{label = "life", value = fmt.tprintf("%.2f / %.2f s", k.age, k.lifetime)})
	}
}

// Release game-owned GPU atlases, fog resources, fonts, audio, and world state before shutdown.
shutdown :: proc(state: ^Game_State, host: ^framework.Host) {
	framework.stop_all_sounds(host)
	destroy_showcase_audio(host, &state.audio)
	destroy_fog_decoration(host, &state.fog)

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
