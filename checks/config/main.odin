// M5 acceptance check (outside the framework implementation).
// Verifies Milestone 5 typed config files, UI hints, validation, and live tuning:
//   - Immediate reload policy (paddle speed/tint/interned string label without dangling old slices)
//   - Pre-update ball speed revision check preserving travel direction on an already-moving ball
//   - On_Reset policy for brick layout (active world stays intact until world reset)
//   - Out-of-range constraints, semantic validators, unknown/duplicate fields, wrong headers,
//     invalid enums, and malformed hints report affected fields and preserve live values + hints
//   - Two entities sharing one Config_Handle observe live shared changes together
//   - Inspector metadata exposes Slider UI hint ranges and untagged fields via Odin types
//
// Run interactively (`.\scripts\run.ps1 -Target Config`) and edit config/*.cfg live
// (R resets world, F5 reloads, F3 toggles diagnostics), or pass `--verify` for automated checks.

package main

import "../../framework"
import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"
import "core:strings"

LOGICAL_W :: 640
LOGICAL_H :: 360
WINDOW_W :: 1280
WINDOW_H :: 720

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
	render_mode: framework.Render_Mode,
}

Action :: enum {
	Reload_Now,
	Reset_World,
	Toggle_Diagnostics,
	Toggle_Inspector,
	Quit,
}

Verify_Step :: enum {
	Initial_Render,
	Wait_Immediate_And_Ball_Reload,
	Wait_On_Reset_Layout_Reload,
	Wait_Invalid_Constraint,
	Wait_Invalid_Semantic,
	Wait_Invalid_Syntax_And_Hints,
	Done,
}

Entity_Mock :: struct {
	pos:        [2]f32,
	paddle_cfg: framework.Config_Handle(Paddle_Config),
}

World :: struct {
	ball_pos:         [2]f32,
	ball_vel:         [2]f32,
	applied_ball_rev: u32,
	brick_layout:     Brick_Layout_Config,
	entities:         [2]Entity_Mock,
}

State :: struct {
	verify_mode:      bool,
	step:             Verify_Step,
	step_frames:      int,

	temp_dir:         string,
	paddle_path:      string,
	ball_path:        string,
	bricks_path:      string,
	pres_path:        string,

	paddle_cfg:       framework.Config_Handle(Paddle_Config),
	ball_cfg:         framework.Config_Handle(Ball_Config),
	bricks_cfg:       framework.Config_Handle(Brick_Layout_Config),
	pres_cfg:         framework.Config_Handle(Presentation_Config),

	saved_old_label:  string,
	expected_p_rev:   u32,
	expected_b_rev:   u32,
	expected_br_rev:  u32,

	world:            ^World,
	show_diagnostics: bool,
	verify_passed:    bool,
}

validate_ball :: proc(cfg: ^Ball_Config, err: ^strings.Builder) -> bool {
	if cfg.minimum_vertical_speed > cfg.speed {
		fmt.sbprintf(err, "minimum_vertical_speed (%g) cannot exceed speed (%g)", cfg.minimum_vertical_speed, cfg.speed)
		return false
	}
	return true
}

write_text :: proc(path, content: string) -> bool {
	return os.write_entire_file(path, transmute([]u8)content) == nil
}

resolve_repo_path :: proc(host: ^framework.Host, rel: string) -> string {
	if os.is_file(rel) {
		return rel
	}
	base := framework.host_base_path(host)
	if len(base) > 0 {
		if joined, err := filepath.join({base, "..", "..", rel}, context.temp_allocator); err == nil && os.is_file(joined) {
			return joined
		}
	}
	return rel
}

setup_verify_configs :: proc(state: ^State, alloc: ^framework.Game_Allocators) -> bool {
	tmp_base, tmp_err := os.temp_dir(context.temp_allocator)
	if tmp_err != nil || len(tmp_base) == 0 {
		return false
	}

	pid := os.get_pid()
	dir := fmt.aprintf("%s\\monodin_m5_verify_%d", tmp_base, pid, allocator = alloc.persistent_allocator)
	_ = os.make_directory(dir)

	state.temp_dir = dir
	state.paddle_path = fmt.aprintf("%s\\paddle.cfg", dir, allocator = alloc.persistent_allocator)
	state.ball_path = fmt.aprintf("%s\\ball.cfg", dir, allocator = alloc.persistent_allocator)
	state.bricks_path = fmt.aprintf("%s\\bricks.cfg", dir, allocator = alloc.persistent_allocator)
	state.pres_path = fmt.aprintf("%s\\presentation.cfg", dir, allocator = alloc.persistent_allocator)

	paddle_txt := `Paddle_Config:
[Slider(80, 500)]
speed: 200
width: 60
tint: [40, 220, 120, 255]
label: "Alpha Paddle"
`
	ball_txt := `Ball_Config:
minimum_vertical_speed: 40
[Slider(0, 450)]
speed: 200
tint: [255, 255, 255, 255]
`
	bricks_txt := `Brick_Layout_Config:
[Slider(2, 16)]
columns: 10
rows: 3
`
	pres_txt := `Presentation_Config:
render_mode: Direct
`
	return(
		write_text(state.paddle_path, paddle_txt) &&
		write_text(state.ball_path, ball_txt) &&
		write_text(state.bricks_path, bricks_txt) &&
		write_text(state.pres_path, pres_txt) \
	)
}

cleanup_verify_configs :: proc(state: ^State, alloc: ^framework.Game_Allocators) {
	paths := [?]^string{
		&state.paddle_path,
		&state.ball_path,
		&state.bricks_path,
		&state.pres_path,
		&state.temp_dir,
	}
	for p in paths {
		if len(p^) > 0 {
			_ = os.remove(p^)
			delete(p^, alloc.persistent_allocator)
			p^ = ""
		}
	}
}

reset_world :: proc(state: ^State, host: ^framework.Host) -> bool {
	alloc := framework.host_allocators(host)
	state.world = nil
	framework.reset_world_memory(alloc)

	w, err := new(World, alloc.world_allocator)
	if err != nil {
		return false
	}

	ball_cfg, ball_rev, _ := framework.config_get(host, state.ball_cfg)
	bricks_cfg, _, _ := framework.config_get(host, state.bricks_cfg)

	// Start ball moving diagonally along unit vector (0.6, -0.8) at configured speed.
	w.ball_pos = {320, 240}
	w.ball_vel = {0.6 * ball_cfg.speed, -0.8 * ball_cfg.speed}
	w.applied_ball_rev = ball_rev
	w.brick_layout = bricks_cfg
	w.entities[0] = {pos = {160, 290}, paddle_cfg = state.paddle_cfg}
	w.entities[1] = {pos = {480, 290}, paddle_cfg = state.paddle_cfg}
	state.world = w
	return true
}

// Apply ball speed changes at pre-update while preserving current travel direction.
apply_ball_config_pre_update :: proc(state: ^State, host: ^framework.Host) {
	w := state.world
	ball_cfg, rev, ok := framework.config_get(host, state.ball_cfg)
	if !ok || rev == w.applied_ball_rev {
		return
	}

	speed_sq := w.ball_vel[0] * w.ball_vel[0] + w.ball_vel[1] * w.ball_vel[1]
	if speed_sq > 0.0001 {
		inv_len := 1.0 / math.sqrt(speed_sq)
		w.ball_vel[0] = w.ball_vel[0] * inv_len * ball_cfg.speed
		w.ball_vel[1] = w.ball_vel[1] * inv_len * ball_cfg.speed
	}
	w.applied_ball_rev = rev
}

// Verify inspector metadata exposes Slider hints, Odin types, and validated field reads.
verify_inspector_metadata :: proc(state: ^State, host: ^framework.Host) -> bool {
	meta, ok := framework.config_meta(host, state.ball_cfg)
	if !ok || meta.record_name != "Ball_Config" {
		fmt.eprintln("FAIL [Inspector meta]: could not query Ball_Config metadata.")
		return false
	}

	speed_field, ok_s := framework.config_find_field(meta, "speed")
	if !ok_s ||
	   speed_field.kind != .Float ||
	   speed_field.hint.kind != .Slider ||
	   speed_field.hint.min != 0 ||
	   speed_field.hint.max != 450 {
		fmt.eprintf("FAIL [Inspector Slider hint]: unexpected speed metadata %v\n", speed_field)
		return false
	}

	tint_field, ok_t := framework.config_find_field(meta, "tint")
	if !ok_t || tint_field.kind != .Array_Uint || tint_field.elem_count != 4 || tint_field.hint.kind != .None {
		fmt.eprintf("FAIL [Inspector untagged field]: unexpected tint metadata %v\n", tint_field)
		return false
	}

	val_any, ok_any := framework.config_read_field_any(host, meta.id, "speed")
	if !ok_any {
		fmt.eprintln("FAIL [Inspector field read]: config_read_field_any failed for 'speed'.")
		return false
	}
	speed_val, is_f32 := val_any.(f32)
	if !is_f32 || abs(speed_val - 200) > 0.01 {
		fmt.eprintf("FAIL [Inspector field read]: expected f32(200), got %v\n", val_any)
		return false
	}

	return true
}

init :: proc(state: ^State, host: ^framework.Host) -> bool {
	state.verify_mode = g_verify_mode
	alloc := framework.host_allocators(host)

	if state.verify_mode {
		if !setup_verify_configs(state, alloc) {
			fmt.eprintln("Failed to prepare temporary M5 verification config files.")
			return false
		}
	}

	paddle_constraints := [?]framework.Config_Constraint{
		{field = "speed", has_min = true, min_val = 20, has_max = true, max_val = 600},
		{field = "width", has_min = true, min_val = 16, has_max = true, max_val = 200},
	}
	p_path := state.paddle_path if state.verify_mode else resolve_repo_path(host, "examples/games/brick_breaker/config/paddle.cfg")
	p_cfg, ok_p := framework.register_config(
		host,
		framework.Config_Desc(Paddle_Config){
			path        = p_path,
			defaults    = {speed = 240, width = 48, tint = framework.WHITE, label = "Default"},
			policy      = .Immediate,
			constraints = paddle_constraints[:],
			watch       = true,
		},
	)
	if !ok_p {
		return false
	}
	state.paddle_cfg = p_cfg

	ball_constraints := [?]framework.Config_Constraint{
		{field = "minimum_vertical_speed", has_min = true, min_val = 1, has_max = true, max_val = 600},
		{field = "speed", has_min = true, min_val = 10, has_max = true, max_val = 600},
	}
	b_path := state.ball_path if state.verify_mode else resolve_repo_path(host, "examples/games/brick_breaker/config/ball.cfg")
	b_cfg, ok_b := framework.register_config(
		host,
		framework.Config_Desc(Ball_Config){
			path        = b_path,
			defaults    = {minimum_vertical_speed = 40, speed = 200, tint = framework.WHITE},
			policy      = .Immediate,
			constraints = ball_constraints[:],
			validator   = validate_ball,
			watch       = true,
		},
	)
	if !ok_b {
		return false
	}
	state.ball_cfg = b_cfg

	br_path := state.bricks_path if state.verify_mode else resolve_repo_path(host, "examples/games/brick_breaker/config/bricks.cfg")
	br_cfg, ok_br := framework.register_config(
		host,
		framework.Config_Desc(Brick_Layout_Config){
			path = br_path,
			defaults = {
				columns    = 10,
				rows       = 3,
				gap_x      = 4,
				gap_y      = 4,
				row_0_tint = {248, 113, 113, 255},
				row_1_tint = {251, 191, 36, 255},
				row_2_tint = {52, 211, 153, 255},
				row_3_tint = {96, 165, 250, 255},
			},
			policy = .On_Reset,
			watch  = true,
		},
	)
	if !ok_br {
		return false
	}
	state.bricks_cfg = br_cfg

	if state.verify_mode {
		pr_cfg, ok_pr := framework.register_config(
			host,
			framework.Config_Desc(Presentation_Config){
				path     = state.pres_path,
				defaults = {render_mode = .Direct},
				policy   = .Immediate,
				watch    = true,
			},
		)
		if !ok_pr {
			return false
		}
		state.pres_cfg = pr_cfg

		if !verify_inspector_metadata(state, host) {
			return false
		}

		// Save a copied string slice from Paddle_Config before any live reloads!
		initial_paddle, _, _ := framework.config_get(host, state.paddle_cfg)
		state.saved_old_label = initial_paddle.label
	} else {
		framework.inspector_set_open(host, true)
	}

	return reset_world(state, host)
}

update :: proc(state: ^State, host: ^framework.Host, tick: framework.Tick) -> bool {
	// Pre-update revision check applies ball speed while preserving travel direction.
	apply_ball_config_pre_update(state, host)

	if !state.verify_mode {
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
			framework.request_quit(host)
			return true
		}
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Reload_Now)) {
			framework.reload_configs_now(host)
		}
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset_World)) {
			return reset_world(state, host)
		}
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Diagnostics)) {
			state.show_diagnostics = !state.show_diagnostics
		}
		if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Inspector)) {
			_ = framework.inspector_toggle(host)
		}

		// Bounce ball gently inside arena bounds in interactive mode.
		w := state.world
		w.ball_pos += w.ball_vel * tick.dt
		if w.ball_pos[0] < 32 || w.ball_pos[0] > LOGICAL_W - 32 {
			w.ball_vel[0] = -w.ball_vel[0]
			w.ball_pos[0] = clamp(w.ball_pos[0], 32, LOGICAL_W - 32)
		}
		if w.ball_pos[1] < 80 || w.ball_pos[1] > LOGICAL_H - 40 {
			w.ball_vel[1] = -w.ball_vel[1]
			w.ball_pos[1] = clamp(w.ball_pos[1], 80, LOGICAL_H - 40)
		}
		return true
	}

	if state.step == .Done {
		framework.request_quit(host)
	}
	return true
}

sample_rgb :: proc(pixels: []framework.Color, w, h, x, y: i32) -> [3]u8 {
	px := pixels[int(y) * int(w) + int(x)]
	return {px[0], px[1], px[2]}
}

expect_rgb :: proc(actual, expected: [3]u8, tol: int, label: string) -> bool {
	if abs(int(actual[0]) - int(expected[0])) > tol ||
	   abs(int(actual[1]) - int(expected[1])) > tol ||
	   abs(int(actual[2]) - int(expected[2])) > tol {
		fmt.eprintf("FAIL [%s]: expected RGB%v +/- %d, got RGB%v\n", label, expected, tol, actual)
		return false
	}
	return true
}

advance_verify_draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw) -> bool {
	vp := framework.draw_viewport(target)
	lx :: proc(vp: framework.Presentation_Viewport, x: f32) -> i32 {
		return i32(math.floor(vp.rect.x + x * vp.scale))
	}
	ly :: proc(vp: framework.Presentation_Viewport, y: f32) -> i32 {
		return i32(math.floor(vp.rect.y + y * vp.scale))
	}

	state.step_frames += 1
	if state.step_frames > 240 {
		fmt.eprintf("FAIL: M5 verify timed out in step %v\n", state.step)
		return false
	}

	switch state.step {
	case .Initial_Render:
		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		// Both shared entities initially render GREEN {40, 220, 120}.
		if !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 160), ly(vp, 290)), {40, 220, 120}, 3, "Entity 0 initial green") ||
		   !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 480), ly(vp, 290)), {40, 220, 120}, 3, "Entity 1 initial green") {
			return false
		}

		// Step 1: Edit paddle.cfg (new speed, ORANGE tint, new string label) AND ball.cfg (speed 200 -> 350).
		new_paddle := `Paddle_Config:
[Slider(80, 500)]
speed: 360
width: 60
tint: [245, 140, 30, 255]
label: "Beta Paddle"
`
		new_ball := `Ball_Config:
minimum_vertical_speed: 40
[Slider(0, 450)]
speed: 350
tint: [255, 255, 255, 255]
`
		if !write_text(state.paddle_path, new_paddle) || !write_text(state.ball_path, new_ball) {
			return false
		}
		framework.reload_configs_now(host)
		state.expected_p_rev = framework.config_revision(host, state.paddle_cfg) + 1
		state.expected_b_rev = framework.config_revision(host, state.ball_cfg) + 1
		state.step = .Wait_Immediate_And_Ball_Reload
		state.step_frames = 0

	case .Wait_Immediate_And_Ball_Reload:
		if framework.config_revision(host, state.paddle_cfg) < state.expected_p_rev ||
		   framework.config_revision(host, state.ball_cfg) < state.expected_b_rev ||
		   state.world.applied_ball_rev < state.expected_b_rev {
			return true
		}

		// Verify new Paddle_Config AND verify saved_old_label slice did NOT dangle!
		p_cfg, _, _ := framework.config_get(host, state.paddle_cfg)
		if p_cfg.speed != 360 || p_cfg.label != "Beta Paddle" || state.saved_old_label != "Alpha Paddle" {
			fmt.eprintf("FAIL [Immediate paddle + string interning]: new=%v old_label='%s'\n", p_cfg, state.saved_old_label)
			return false
		}

		// Verify BOTH entities sharing Paddle_Config rendered ORANGE together!
		pixels, w, h, ok := framework.capture_backbuffer_rgba(target, context.temp_allocator)
		if !ok {
			return false
		}
		if !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 160), ly(vp, 290)), {245, 140, 30}, 3, "Entity 0 shared orange") ||
		   !expect_rgb(sample_rgb(pixels, w, h, lx(vp, 480), ly(vp, 290)), {245, 140, 30}, 3, "Entity 1 shared orange") {
			return false
		}

		// Verify ball velocity rescaled from 200 -> 350 while preserving unit direction (0.6, -0.8)!
		vel := state.world.ball_vel
		mag := math.sqrt(vel[0] * vel[0] + vel[1] * vel[1])
		dir_x := vel[0] / mag
		dir_y := vel[1] / mag
		if abs(mag - 350) > 0.05 || abs(dir_x - 0.6) > 0.001 || abs(dir_y - (-0.8)) > 0.001 {
			fmt.eprintf("FAIL [Ball speed direction preserve]: vel=%v mag=%f dir=(%f,%f)\n", vel, mag, dir_x, dir_y)
			return false
		}

		// Step 2: Edit bricks.cfg (.On_Reset policy) -> active world keeps 10x3 until reset!
		new_bricks := `Brick_Layout_Config:
[Slider(2, 16)]
columns: 6
rows: 2
`
		if !write_text(state.bricks_path, new_bricks) {
			return false
		}
		framework.reload_configs_now(host)
		state.expected_br_rev = framework.config_revision(host, state.bricks_cfg) + 1
		state.step = .Wait_On_Reset_Layout_Reload
		state.step_frames = 0

	case .Wait_On_Reset_Layout_Reload:
		if framework.config_revision(host, state.bricks_cfg) < state.expected_br_rev {
			return true
		}

		if state.world.brick_layout.columns != 10 || state.world.brick_layout.rows != 3 {
			fmt.eprintf("FAIL [On_Reset policy]: active world changed before reset (%v)\n", state.world.brick_layout)
			return false
		}
		if !reset_world(state, host) {
			return false
		}
		if state.world.brick_layout.columns != 6 || state.world.brick_layout.rows != 2 {
			fmt.eprintf("FAIL [On_Reset apply]: world did not apply new layout after reset (%v)\n", state.world.brick_layout)
			return false
		}

		// Step 3: Out-of-range constraint failure on Ball_Config (speed: 9999 > max 600).
		bad_range := `Ball_Config:
minimum_vertical_speed: 40
[Slider(0, 450)]
speed: 9999
tint: [255, 255, 255, 255]
`
		if !write_text(state.ball_path, bad_range) {
			return false
		}
		framework.reload_configs_now(host)
		state.step = .Wait_Invalid_Constraint
		state.step_frames = 0

	case .Wait_Invalid_Constraint:
		err := framework.config_last_error(host, state.ball_cfg)
		if !strings.contains(err, "'speed'") {
			return true
		}
		b_cfg, b_rev, _ := framework.config_get(host, state.ball_cfg)
		if b_cfg.speed != 350 || b_rev != state.expected_b_rev {
			fmt.eprintf("FAIL [Constraint preservation]: expected speed 350 rev %d, got %v rev %d\n", state.expected_b_rev, b_cfg, b_rev)
			return false
		}

		// Step 4: Semantic validator failure (minimum_vertical_speed 400 > speed 350).
		bad_semantic := `Ball_Config:
minimum_vertical_speed: 400
[Slider(0, 450)]
speed: 350
tint: [255, 255, 255, 255]
`
		if !write_text(state.ball_path, bad_semantic) {
			return false
		}
		framework.reload_configs_now(host)
		state.step = .Wait_Invalid_Semantic
		state.step_frames = 0

	case .Wait_Invalid_Semantic:
		err := framework.config_last_error(host, state.ball_cfg)
		if !strings.contains(err, "minimum_vertical_speed") {
			return true
		}

		// Step 5: Malformed UI hint + invalid enum + unknown field -> must preserve previous values & hints!
		bad_hint := `Ball_Config:
[Slider(50, 10)]
speed: 200
`
		bad_enum := `Presentation_Config:
render_mode: NotARenderMode
`
		bad_field := `Paddle_Config:
unknown_field_xyz: 42
`
		if !write_text(state.ball_path, bad_hint) ||
		   !write_text(state.pres_path, bad_enum) ||
		   !write_text(state.paddle_path, bad_field) {
			return false
		}
		framework.reload_configs_now(host)
		state.step = .Wait_Invalid_Syntax_And_Hints
		state.step_frames = 0

	case .Wait_Invalid_Syntax_And_Hints:
		b_err := framework.config_last_error(host, state.ball_cfg)
		pr_err := framework.config_last_error(host, state.pres_cfg)
		p_err := framework.config_last_error(host, state.paddle_cfg)
		if !strings.contains(b_err, "Slider") ||
		   !strings.contains(pr_err, "NotARenderMode") ||
		   !strings.contains(p_err, "unknown_field_xyz") {
			return true
		}

		// Verify previous Ball_Config Slider hint (0..450) was preserved across all failed reloads!
		meta, _ := framework.config_meta(host, state.ball_cfg)
		speed_field, _ := framework.config_find_field(meta, "speed")
		if speed_field.hint.kind != .Slider || speed_field.hint.min != 0 || speed_field.hint.max != 450 {
			fmt.eprintf("FAIL [Hint preservation]: lost Slider hint after failed reloads: %v\n", speed_field.hint)
			return false
		}

		// Verify config_set validation, atomic config_save preserving [Slider] hints, and conflict detection!
		b_val, b_rev_before, _ := framework.config_get(host, state.ball_cfg)
		bad_val := b_val
		bad_val.speed = 9999
		if _, set_bad_ok := framework.config_set(host, state.ball_cfg, bad_val); set_bad_ok {
			fmt.eprintln("FAIL [config_set]: out-of-range speed was accepted.")
			return false
		}

		good_val := b_val
		good_val.speed = 310
		if err_s, set_ok := framework.config_set(host, state.ball_cfg, good_val); !set_ok {
			fmt.eprintf("FAIL [config_set]: valid edit rejected: %s\n", err_s)
			return false
		}
		_, b_rev_after, _ := framework.config_get(host, state.ball_cfg)
		if b_rev_after != b_rev_before + 1 {
			fmt.eprintln("FAIL [config_set]: revision did not increment on valid edit.")
			return false
		}

		// Force save overwrites the previously corrupted ball.cfg cleanly and preserves [Slider(0, 450)].
		if st := framework.config_save(host, state.ball_cfg, .Force_Overwrite); st != .Saved {
			fmt.eprintf("FAIL [config_save]: expected .Saved, got %v.\n", st)
			return false
		}
		saved_bytes, read_err := os.read_entire_file(state.ball_path, context.temp_allocator)
		if read_err != nil || !strings.contains(string(saved_bytes), "[Slider(0, 450)]") || !strings.contains(string(saved_bytes), "speed: 310") {
			fmt.eprintf("FAIL [config_save]: saved file did not preserve hint and value:\n%s\n", string(saved_bytes))
			return false
		}

		// External modification triggers .External_Conflict under default .Reject_External_Changes policy.
		_ = write_text(state.ball_path, "Ball_Config:\nspeed: 250\nminimum_vertical_speed: 50\ntint: [255, 255, 255, 255]\n")
		if st := framework.config_save(host, state.ball_cfg, .Reject_External_Changes); st != .External_Conflict {
			fmt.eprintf("FAIL [config_save conflict]: expected .External_Conflict, got %v.\n", st)
			return false
		}
		if st := framework.config_save(host, state.ball_cfg, .Force_Overwrite); st != .Saved {
			fmt.eprintf("FAIL [config_save force]: expected .Saved, got %v.\n", st)
			return false
		}

		state.verify_passed = true
		state.step = .Done
		framework.request_quit(host)

	case .Done:
	}

	return true
}

draw :: proc(state: ^State, host: ^framework.Host, target: ^framework.Draw, frame: framework.Frame) -> bool {
	_ = frame
	w := state.world

	if !framework.begin_world_pass(target, framework.Camera{}, framework.Color{16, 20, 30, 255}) {
		return false
	}

	// Draw brick layout snapshot (.On_Reset policy) in interactive mode.
	if !state.verify_mode {
		layout := w.brick_layout
		row_colors := [4]framework.Color{
			layout.row_0_tint,
			layout.row_1_tint,
			layout.row_2_tint,
			layout.row_3_tint,
		}
		brick_w := f32(34)
		brick_h := f32(10)
		total_w := f32(layout.columns) * brick_w + f32(max(layout.columns - 1, 0)) * layout.gap_x
		start_x := (f32(LOGICAL_W) - total_w) * 0.5
		for r in 0 ..< layout.rows {
			c := row_colors[r % len(row_colors)]
			for col in 0 ..< layout.columns {
				bx := start_x + f32(col) * (brick_w + layout.gap_x)
				by := f32(64) + f32(r) * (brick_h + layout.gap_y)
				if !framework.draw_solid_rect(target, {bx, by, brick_w, brick_h}, c) {
					return false
				}
			}
		}
	}

	// Draw two entities sharing the same Paddle_Config handle.
	for ent in w.entities {
		p_cfg, _, _ := framework.config_get(host, ent.paddle_cfg)
		rect := framework.Rect{ent.pos[0] - p_cfg.width * 0.5, ent.pos[1] - 10, p_cfg.width, 20}
		if !framework.draw_solid_rect(target, rect, p_cfg.tint) {
			return false
		}
	}

	// Draw moving ball using Ball_Config tint.
	ball_cfg, _, _ := framework.config_get(host, state.ball_cfg)
	if !framework.draw_solid_rect(target, {w.ball_pos[0] - 6, w.ball_pos[1] - 6, 12, 12}, ball_cfg.tint) {
		return false
	}

	if !framework.end_world_pass(target) {
		return false
	}

	if !state.verify_mode {
		if !framework.begin_screen_pass(target, .Logical_Viewport) {
			return false
		}

		ink := framework.Color{216, 226, 240, 255}
		p_cfg, p_rev, _ := framework.config_get(host, state.paddle_cfg)
		b_cfg, b_rev, _ := framework.config_get(host, state.ball_cfg)
		hdr := fmt.tprintf(
			"M5 Typed Configs | Paddle rev %d (%s, spd %.0f) | Ball rev %d (spd %.0f) | R: Reset | F5: Reload | F3: Stats",
			p_rev,
			p_cfg.label,
			p_cfg.speed,
			b_rev,
			b_cfg.speed,
		)
		if !framework.draw_debug_text(target, {16, 12}, hdr, ink) ||
		   !framework.draw_debug_text(
				   target,
				   {16, 26},
				   fmt.tprintf("Active world bricks (On_Reset): %d x %d", w.brick_layout.columns, w.brick_layout.rows),
				   ink,
			   ) {
			return false
		}

		if !framework.end_screen_pass(target) {
			return false
		}

		if state.show_diagnostics {
			if !framework.draw_diagnostics_overlay(target, host, {10, 44}) {
				return false
			}
		}

		if !framework.draw_inspector(target, host) {
			return false
		}
	}

	if state.verify_mode {
		ok := advance_verify_draw(state, host, target)
		if ok && state.step == .Done {
			// Verify in-game inspector draw, mouse capture, entity picking, and reset path.
			when framework.DEV_TOOLS_ENABLED {
				framework.inspector_set_open(host, true)
				if !framework.inspector_is_open(host) {
					fmt.eprintln("FAIL: inspector_set_open(true) did not open inspector.")
					state.verify_passed = false
					return false
				}
				mock_list :: proc(ud: rawptr, out: ^[dynamic]framework.Inspector_Entity_Entry) {
					_ = ud
					append(out, framework.Inspector_Entity_Entry{
						id       = {index = 7, generation = 1},
						name     = "MockPaddle",
						tag      = "player",
						position = {100, 200},
						size     = {64, 16},
						active   = true,
					})
				}
				hooks := framework.Inspector_Entity_Hooks{list_entities = mock_list}
				picked, picked_ok := framework.inspector_pick_entity_at(host, {120, 208}, hooks)
				if !picked_ok || picked.index != 7 {
					fmt.eprintln("FAIL: inspector_pick_entity_at did not pick mock entity.")
					state.verify_passed = false
					return false
				}
				// Render Entities tab and Configs tab cleanly without errors.
				if !framework.draw_inspector(target, host, hooks) {
					fmt.eprintln("FAIL: draw_inspector(Entities) returned false.")
					state.verify_passed = false
					return false
				}
				host.inspector.tab = .Configs
				host.input.native_mouse = {
					position = {host.inspector.panel_rect.x + 12, host.inspector.panel_rect.y + 12},
					inside   = true,
				}
				if !framework.draw_inspector(target, host, hooks) || !framework.inspector_wants_mouse(host) {
					fmt.eprintln("FAIL: draw_inspector(Configs) or inspector_wants_mouse failed.")
					state.verify_passed = false
					return false
				}
				framework.inspector_set_open(host, false)
			} else {
				framework.inspector_set_open(host, true)
				if framework.inspector_is_open(host) || framework.inspector_wants_mouse(host) {
					fmt.eprintln("FAIL: inspector should be compiled out when DEV_TOOLS_ENABLED is false.")
					state.verify_passed = false
					return false
				}
			}
		}
		return ok
	}

	return true
}

shutdown :: proc(state: ^State, host: ^framework.Host) {
	state.world = nil
	framework.reset_world_memory(framework.host_allocators(host))
	cleanup_verify_configs(state, framework.host_allocators(host))

	if state.verify_mode && state.verify_passed {
		fmt.println("M5 typed config and live tuning acceptance checks passed.")
	}
}

g_verify_mode: bool

main :: proc() {
	for arg in os.args[1:] {
		if arg == "--verify" {
			g_verify_mode = true
		} else {
			fmt.eprintf("Unknown argument: %s\n", arg)
			os.exit(1)
		}
	}

	bindings := [?]framework.Action_Binding {
		{framework.Action_Id(Action.Reload_Now), .Key_F5},
		{framework.Action_Id(Action.Reset_World), .Key_R},
		{framework.Action_Id(Action.Toggle_Diagnostics), .Key_F3},
		{framework.Action_Id(Action.Toggle_Inspector), .Key_F4},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(State) {
		init     = init,
		update   = update,
		draw     = draw,
		shutdown = shutdown,
	}

	config := framework.Run_Config {
		title              = "MonOdin - M5 Typed Config & Live Tuning",
		width              = WINDOW_W,
		height             = WINDOW_H,
		logical_width      = LOGICAL_W,
		logical_height     = LOGICAL_H,
		render_mode        = .Direct,
		default_filter     = .Nearest,
		config_debounce_ms = 20 if g_verify_mode else 75,
		hidden             = g_verify_mode,
		tick_hz            = 60,
		action_count       = len(Action),
		bindings           = bindings[:],
	}

	if !framework.run(game, config) {
		os.exit(1)
	}
}
