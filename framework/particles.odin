package framework

import "core:fmt"
import "core:math"
import "core:mem"
import sdl "vendor:sdl3"

// Emission volume shape used when spawning particles.
Particle_Shape :: enum {
	Point,  // Spawn at the exact emitter/burst origin.
	Box,    // Uniform random point inside a box of size shape_size ({width, height}).
	Circle, // Uniform random point inside an ellipse/circle of radii shape_size ({rx, ry}, or {r, r} when ry <= 0).
	Ring,   // Uniform random point on a ring between inner radius shape_size[1] and outer radius shape_size[0].
}

// Coordinate space used to simulate emitted particles.
Particle_Space :: enum {
	World, // Particles stay in world space after spawning (ideal for trails, smoke, sparks, dust).
	Local, // Particles move with their parent emitter (ideal for shields, auras, attached flames).
}

// Built-in Host texture shape used when no custom Texture_Handle is bound to an emitter or burst.
Particle_Visual :: enum {
	Square,    // Built-in 1x1 crisp white square (host_white_texture).
	Circle,    // Built-in 32x32 anti-aliased disc (host_particle_circle_texture).
	Soft_Glow, // Built-in 64x64 smooth radial glow (host_particle_glow_texture).
}

// Data-driven particle preset compatible with register_config(), .cfg prefab files, and the F4 inspector.
// Angles are specified in degrees (Y-up counter-clockwise: 0 = right, 90 = up, 180 = left, 270 = down).
// Zero-valued configs fall back to sensible defaults via particle_config_normalize.
Particle_Config :: struct {
	shape:               Particle_Shape,  // Spawn volume (.Point, .Box, .Circle, .Ring).
	shape_size:          Vec2,            // Box {w, h}, Circle {rx, ry}, or Ring {outer_r, inner_r}.
	space:               Particle_Space,  // .World or .Local (follows moving emitter).
	emit_rate:           f32,             // Continuous spawn rate in particles per second.
	burst_count:         int,             // Particles spawned on cycle start (when duration > 0 or emit_rate <= 0) and by particles_burst.
	duration:            f32,             // Emitter cycle length in seconds (<= 0 emits continuously, or auto-uses lifetime_max for looping bursts).
	loop:                bool,            // Restart the emitter cycle automatically when duration elapses.
	lifetime_min:        f32,             // Minimum particle lifetime in seconds.
	lifetime_max:        f32,             // Maximum particle lifetime in seconds.
	speed_min:           f32,             // Minimum initial speed in world units per second.
	speed_max:           f32,             // Maximum initial speed in world units per second.
	angle_min_deg:       f32,             // Minimum launch angle in degrees (Y-up CCW; 0 = +X, 90 = +Y).
	angle_max_deg:       f32,             // Maximum launch angle in degrees.
	gravity:             Vec2,            // Constant acceleration in world units per second^2 (e.g. {0, -240}).
	drag:                f32,             // Exponential velocity damping rate (>= 0; higher slows faster).
	rotation_min_deg:    f32,             // Minimum initial sprite rotation in degrees.
	rotation_max_deg:    f32,             // Maximum initial sprite rotation in degrees.
	angular_vel_min_deg: f32,             // Minimum angular velocity in degrees per second.
	angular_vel_max_deg: f32,             // Maximum angular velocity in degrees per second.
	align_to_velocity:   bool,            // Rotate each particle to face its current velocity vector.
	size_start_min:      f32,             // Minimum starting particle height/diameter in world units.
	size_start_max:      f32,             // Maximum starting particle height/diameter in world units.
	size_end_min:        f32,             // Minimum ending particle height/diameter in world units.
	size_end_max:        f32,             // Maximum ending particle height/diameter in world units.
	size_ease:           Ease,            // Easing curve interpolating size_start -> size_end over lifetime.
	aspect:              f32,             // Width/height ratio (<= 0 defaults to 1.0; > 1 stretches along X/velocity).
	color_start:         Color,           // Starting RGBA tint color.
	color_end:           Color,           // Ending RGBA tint color.
	color_ease:          Ease,            // Easing curve interpolating color_start -> color_end over lifetime.
	visual:              Particle_Visual, // Built-in shape used when no custom Texture_Handle is bound.
	blend:               Blend_Mode,      // Blend mode (.Alpha, .Additive, .Premultiplied_Alpha, .None).
	filter:              Texture_Filter,  // Sampling filter (.Default, .Nearest, .Linear).
	frame_rect:          [4]f32,          // Optional {x, y, w, h} base frame in texture pixels; zero uses full sheet grid.
	frame_count:         int,             // Number of sprite frames in the strip/grid (<= 1 = single frame).
	frame_cols:          int,             // Columns in the sprite grid (<= 0 treats frames as one horizontal row).
	frame_fps:           f32,             // Flipbook playback rate in FPS (<= 0 plays one full cycle across lifetime).
	animate_frames:      bool,            // Advance through sprite frames over lifetime (flipbook animation).
	random_start_frame:  bool,            // Pick a random starting frame index in 0 ..< frame_count per particle.
}

// Generational handle referencing a continuous emitter managed inside a Particle_System.
// A zero-valued Particle_Emitter_Handle{} is always invalid.
Particle_Emitter_Handle :: struct {
	index:      u32,
	generation: u32,
}

// One live simulated particle stored densely inside Particle_System.
Particle :: struct {
	position:          Vec2,
	prev_position:     Vec2,
	velocity:          Vec2,
	gravity:           Vec2,
	drag:              f32,
	age:               f32,
	lifetime:          f32,
	size_start:        f32,
	size_end:          f32,
	aspect:            f32,
	size_ease:         Ease,
	rotation:          f32,
	prev_rotation:     f32,
	angular_vel:       f32,
	align_to_velocity: bool,
	color_start:       Color,
	color_end:         Color,
	color_ease:        Ease,
	texture:           Texture_Handle,
	visual:            Particle_Visual,
	blend:             Blend_Mode,
	filter:            Texture_Filter,
	frame_rect:        [4]f32,
	frame_count:       i16,
	frame_cols:        i16,
	start_frame:       i16,
	frame_fps:         f32,
	animate_frames:    bool,
	local_emitter_id:  u32, // 0 = World space; non-zero = tracks matching Particle_Emitter.local_id.
}

// One managed continuous emitter stored inside Particle_System.
Particle_Emitter :: struct {
	config:        Particle_Config,
	texture:       Texture_Handle,
	position:      Vec2,
	prev_position: Vec2,
	emit_accum:    f32,
	elapsed:       f32,
	local_id:      u32,
	generation:    u32,
	cycle_started: bool,
	active:        bool,
	alive:         bool,
}

// Fixed-capacity, zero-hot-path-allocation 2D particle simulation and batching pool.
// Create with particles_init (e.g. on host_allocators(host).world_allocator) and release with particles_destroy.
Particle_System :: struct {
	allocator:         mem.Allocator,
	particles:         []Particle,
	count:             int,
	emitters:          [dynamic]Particle_Emitter,
	emitter_free_list: [dynamic]u32,
	next_local_id:     u32,
	rng_state:         u64,
}

// Return a ready-to-use default Particle_Config (upward soft-glow burst fading to transparent).
particle_config_default :: proc() -> Particle_Config {
	return {
		shape               = .Point,
		shape_size          = {8, 8},
		space               = .World,
		emit_rate           = 40,
		burst_count         = 24,
		duration            = 0,
		loop                = true,
		lifetime_min        = 0.45,
		lifetime_max        = 0.85,
		speed_min           = 35,
		speed_max           = 90,
		angle_min_deg       = 60,
		angle_max_deg       = 120,
		gravity             = {0, -120},
		drag                = 0.5,
		rotation_min_deg    = 0,
		rotation_max_deg    = 0,
		angular_vel_min_deg = 0,
		angular_vel_max_deg = 0,
		align_to_velocity   = false,
		size_start_min      = 10,
		size_start_max      = 16,
		size_end_min        = 2,
		size_end_max        = 4,
		size_ease           = .Quadratic_Out,
		aspect              = 1,
		color_start         = GOLD,
		color_end           = color_with_alpha(ORANGE_RED, 0),
		color_ease          = .Linear,
		visual              = .Soft_Glow,
		blend               = .Additive,
		filter              = .Default,
		frame_rect          = {},
		frame_count         = 1,
		frame_cols          = 0,
		frame_fps           = 0,
		animate_frames      = false,
		random_start_frame  = false,
	}
}

// Register a hot-reloadable Particle_Config prefab stored in a .cfg file on host,
// attaching standard numeric bounds so the F4 inspector and manual edits stay valid.
// Returns the typed Config_Handle(Particle_Config) and whether registration succeeded.
register_particle_config :: proc(
	host: ^Host,
	path: string,
	defaults: Particle_Config = {},
	record_name: string = "",
	watch: bool = true,
) -> (
	Config_Handle(Particle_Config),
	bool,
) {
	resolved_defaults := defaults
	if resolved_defaults.lifetime_min <= 0 &&
	   resolved_defaults.lifetime_max <= 0 &&
	   resolved_defaults.size_start_min <= 0 &&
	   resolved_defaults.size_start_max <= 0 &&
	   resolved_defaults.color_start == (Color{}) {
		resolved_defaults = particle_config_default()
	}

	constraints := [?]Config_Constraint{
		{field = "emit_rate", has_min = true, min_val = 0, has_max = true, max_val = 2000},
		{field = "burst_count", has_min = true, min_val = 0, has_max = true, max_val = 1000},
		{field = "duration", has_min = true, min_val = 0, has_max = true, max_val = 600},
		{field = "lifetime_min", has_min = true, min_val = 0.01, has_max = true, max_val = 60},
		{field = "lifetime_max", has_min = true, min_val = 0.01, has_max = true, max_val = 60},
		{field = "speed_min", has_min = true, min_val = 0, has_max = true, max_val = 5000},
		{field = "speed_max", has_min = true, min_val = 0, has_max = true, max_val = 5000},
		{field = "drag", has_min = true, min_val = 0, has_max = true, max_val = 50},
		{field = "size_start_min", has_min = true, min_val = 0, has_max = true, max_val = 512},
		{field = "size_start_max", has_min = true, min_val = 0, has_max = true, max_val = 512},
		{field = "size_end_min", has_min = true, min_val = 0, has_max = true, max_val = 512},
		{field = "size_end_max", has_min = true, min_val = 0, has_max = true, max_val = 512},
		{field = "aspect", has_min = true, min_val = 0.05, has_max = true, max_val = 20},
		{field = "frame_count", has_min = true, min_val = 0, has_max = true, max_val = 1024},
		{field = "frame_cols", has_min = true, min_val = 0, has_max = true, max_val = 1024},
		{field = "frame_fps", has_min = true, min_val = 0, has_max = true, max_val = 240},
	}

	return register_config(
		host,
		Config_Desc(Particle_Config){
			record_name = record_name,
			path        = path,
			defaults    = resolved_defaults,
			policy      = .Immediate,
			constraints = constraints[:],
			watch       = watch,
		},
	)
}

// Initialize a Particle_System with capacity max_particles using allocator and optional PRNG seed.
// Pre-allocates particle storage once so update, burst, and draw never allocate on the heap.
particles_init :: proc(
	ps: ^Particle_System,
	allocator: mem.Allocator,
	max_particles: int = 1024,
	seed: u64 = 0x9E37_79B9_7F4A_7C15,
) {
	cap_n := max(max_particles, 1)
	ps^ = {
		allocator     = allocator,
		particles     = make([]Particle, cap_n, allocator),
		next_local_id = 1,
		rng_state     = seed if seed != 0 else 0x9E37_79B9_7F4A_7C15,
	}
	ps.emitters.allocator = allocator
	ps.emitter_free_list.allocator = allocator
}

// Release all memory owned by ps. Safe to call on a zeroed or arena-backed Particle_System.
particles_destroy :: proc(ps: ^Particle_System) {
	if ps == nil {
		return
	}
	if ps.allocator.procedure != nil {
		delete(ps.particles, ps.allocator)
	}
	delete(ps.emitters)
	delete(ps.emitter_free_list)
	ps^ = {}
}

// Clear all active particles in ps without destroying registered continuous emitters.
particles_clear :: proc(ps: ^Particle_System) {
	if ps != nil {
		ps.count = 0
	}
}

// Return the number of currently active particles in ps.
particles_count :: proc(ps: ^Particle_System) -> int {
	return ps.count if ps != nil else 0
}

// Return the maximum particle capacity of ps.
particles_capacity :: proc(ps: ^Particle_System) -> int {
	return len(ps.particles) if ps != nil else 0
}

// Internal fast xorshift64* PRNG returning a uniform u64.
particles_next_u64 :: #force_inline proc "contextless" (ps: ^Particle_System) -> u64 {
	x := ps.rng_state
	if x == 0 {
		x = 0x9E37_79B9_7F4A_7C15
	}
	x ~= x >> 12
	x ~= x << 25
	x ~= x >> 27
	ps.rng_state = x
	return x * 0x2545_F491_4F6C_DD1D
}

// Internal PRNG helper returning a uniform f32 in [0, 1).
particles_rand01 :: #force_inline proc "contextless" (ps: ^Particle_System) -> f32 {
	bits := particles_next_u64(ps) >> 40 // 24 bits of precision
	return f32(bits) * (1.0 / 16777216.0)
}

// Internal PRNG helper returning a uniform f32 in [lo, hi] (handles inverted lo > hi cleanly).
particles_rand_range :: #force_inline proc "contextless" (ps: ^Particle_System, a, b: f32) -> f32 {
	lo := min(a, b)
	hi := max(a, b)
	if hi <= lo {
		return lo
	}
	return lo + (hi - lo) * particles_rand01(ps)
}

// Internal helper: sample a local spawn offset according to shape and shape_size.
particles_sample_shape :: proc(ps: ^Particle_System, shape: Particle_Shape, shape_size: Vec2) -> Vec2 {
	switch shape {
	case .Point:
		return {}
	case .Box:
		hx := abs(shape_size[0]) * 0.5
		hy := abs(shape_size[1]) * 0.5
		return {particles_rand_range(ps, -hx, hx), particles_rand_range(ps, -hy, hy)}
	case .Circle:
		rx := abs(shape_size[0])
		ry := abs(shape_size[1]) if abs(shape_size[1]) > 0 else rx
		theta := particles_rand01(ps) * f32(math.TAU)
		r := math.sqrt(particles_rand01(ps))
		return {math.cos(theta) * rx * r, math.sin(theta) * ry * r}
	case .Ring:
		outer_r := abs(shape_size[0])
		inner_r := clamp(abs(shape_size[1]), f32(0), outer_r)
		theta := particles_rand01(ps) * f32(math.TAU)
		r2 := math.lerp(inner_r * inner_r, outer_r * outer_r, particles_rand01(ps))
		r := math.sqrt(max(r2, f32(0)))
		return {math.cos(theta) * r, math.sin(theta) * r}
	}
	return {}
}

// Internal helper: spawn one particle into ps at origin using cfg, optional texture, and optional local_id.
// When ps is full, returns false without allocating.
particles_spawn_one :: proc(
	ps: ^Particle_System,
	origin: Vec2,
	cfg: Particle_Config,
	texture: Texture_Handle,
	local_emitter_id: u32,
) -> bool {
	if ps == nil || ps.count >= len(ps.particles) {
		return false
	}

	life_min := cfg.lifetime_min if cfg.lifetime_min > 0 else f32(0.5)
	life_max := cfg.lifetime_max if cfg.lifetime_max > 0 else life_min
	lifetime := max(particles_rand_range(ps, life_min, life_max), f32(0.01))

	angle_deg := particles_rand_range(ps, cfg.angle_min_deg, cfg.angle_max_deg)
	angle_rad := angle_deg * f32(math.RAD_PER_DEG)
	speed := particles_rand_range(ps, cfg.speed_min, cfg.speed_max)
	vel := Vec2{math.cos(angle_rad) * speed, math.sin(angle_rad) * speed}

	spawn_pos := origin + particles_sample_shape(ps, cfg.shape, cfg.shape_size)

	rot_rad := particles_rand_range(ps, cfg.rotation_min_deg, cfg.rotation_max_deg) * f32(math.RAD_PER_DEG)
	if cfg.align_to_velocity && vec2_length_sq(vel) > 1e-6 {
		rot_rad = math.atan2(vel[1], vel[0])
	}
	ang_vel := particles_rand_range(ps, cfg.angular_vel_min_deg, cfg.angular_vel_max_deg) * f32(math.RAD_PER_DEG)

	s0_min := cfg.size_start_min
	s0_max := cfg.size_start_max if cfg.size_start_max > 0 else s0_min
	if s0_min <= 0 && s0_max <= 0 {
		s0_min = 6
		s0_max = 6
	}
	size_start := max(particles_rand_range(ps, s0_min, s0_max), f32(0))
	size_end := max(particles_rand_range(ps, cfg.size_end_min, cfg.size_end_max), f32(0))
	aspect := cfg.aspect if cfg.aspect > 0 else f32(1)

	col_start := cfg.color_start
	col_end := cfg.color_end
	if col_start == (Color{}) && col_end == (Color{}) {
		col_start = WHITE
		col_end = color_with_alpha(WHITE, 0)
	}

	frame_count := max(cfg.frame_count, 1)
	start_frame: i16 = 0
	if cfg.random_start_frame && frame_count > 1 {
		start_frame = i16(particles_next_u64(ps) % u64(frame_count))
	}

	ps.particles[ps.count] = {
		position          = spawn_pos,
		prev_position     = spawn_pos,
		velocity          = vel,
		gravity           = cfg.gravity,
		drag              = max(cfg.drag, f32(0)),
		age               = 0,
		lifetime          = lifetime,
		size_start        = size_start,
		size_end          = size_end,
		aspect            = aspect,
		size_ease         = cfg.size_ease,
		rotation          = rot_rad,
		prev_rotation     = rot_rad,
		angular_vel       = ang_vel,
		align_to_velocity = cfg.align_to_velocity,
		color_start       = col_start,
		color_end         = col_end,
		color_ease        = cfg.color_ease,
		texture           = texture,
		visual            = cfg.visual,
		blend             = cfg.blend,
		filter            = cfg.filter,
		frame_rect        = cfg.frame_rect,
		frame_count       = i16(min(frame_count, int(max(i16)))),
		frame_cols        = i16(clamp(cfg.frame_cols, 0, int(max(i16)))),
		start_frame       = start_frame,
		frame_fps         = max(cfg.frame_fps, f32(0)),
		animate_frames    = cfg.animate_frames,
		local_emitter_id  = local_emitter_id,
	}
	ps.count += 1
	return true
}

// Spawn a one-shot burst of particles at position using cfg and optional custom texture.
// If count <= 0, uses cfg.burst_count (defaulting to 16 if both are <= 0).
// Returns the number of particles actually spawned (capped by remaining pool capacity).
particles_burst :: proc(
	ps: ^Particle_System,
	position: Vec2,
	cfg: Particle_Config,
	count: int = 0,
	texture: Texture_Handle = {},
) -> int {
	if ps == nil {
		return 0
	}
	n := count
	if n <= 0 {
		n = cfg.burst_count if cfg.burst_count > 0 else 16
	}
	spawned := 0
	for _ in 0 ..< n {
		if !particles_spawn_one(ps, position, cfg, texture, 0) {
			break
		}
		spawned += 1
	}
	return spawned
}

// Resolve handle to a live Particle_Emitter inside ps, or nil if invalid or removed.
particles_resolve_emitter :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle) -> ^Particle_Emitter {
	if ps == nil || handle.generation == 0 || int(handle.index) >= len(ps.emitters) {
		return nil
	}
	em := &ps.emitters[handle.index]
	if !em.alive || em.generation != handle.generation {
		return nil
	}
	return em
}

// Return whether handle refers to a live emitter in ps.
particles_emitter_valid :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle) -> bool {
	return particles_resolve_emitter(ps, handle) != nil
}

// Add a continuous particle emitter to ps at position using cfg and optional custom texture.
// When cfg.space == .Local, particles spawned by this emitter automatically move with it whenever
// particles_set_emitter_pos is called. Returns a generational Particle_Emitter_Handle.
particles_add_emitter :: proc(
	ps: ^Particle_System,
	position: Vec2,
	cfg: Particle_Config,
	texture: Texture_Handle = {},
	active: bool = true,
) -> Particle_Emitter_Handle {
	if ps == nil {
		return {}
	}

	local_id := ps.next_local_id
	ps.next_local_id += 1
	if ps.next_local_id == 0 {
		ps.next_local_id = 1
	}

	if len(ps.emitter_free_list) > 0 {
		idx := pop(&ps.emitter_free_list)
		em := &ps.emitters[idx]
		gen := em.generation
		if gen == 0 {
			gen = 1
		}
		em^ = {
			config        = cfg,
			texture       = texture,
			position      = position,
			prev_position = position,
			local_id      = local_id,
			generation    = gen,
			active        = active,
			alive         = true,
		}
		return {index = idx, generation = gen}
	}

	idx := u32(len(ps.emitters))
	append(&ps.emitters, Particle_Emitter{
		config        = cfg,
		texture       = texture,
		position      = position,
		prev_position = position,
		local_id      = local_id,
		generation    = 1,
		active        = active,
		alive         = true,
	})
	return {index = idx, generation = 1}
}

// Remove an emitter from ps. Particles already spawned by it finish out their remaining lifetime.
particles_remove_emitter :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle) -> bool {
	em := particles_resolve_emitter(ps, handle)
	if em == nil {
		return false
	}
	em.alive = false
	em.active = false
	em.generation += 1
	if em.generation == 0 {
		em.generation = 1
	}
	append(&ps.emitter_free_list, handle.index)
	return true
}

// Update a continuous emitter's position. If teleport is true, resets prev_position so
// local-space particles and fast-motion trail sub-stepping do not bridge the jump.
particles_set_emitter_pos :: proc(
	ps: ^Particle_System,
	handle: Particle_Emitter_Handle,
	position: Vec2,
	teleport: bool = false,
) {
	em := particles_resolve_emitter(ps, handle)
	if em == nil {
		return
	}
	em.position = position
	if teleport {
		em.prev_position = position
	}
}

// Replace a continuous emitter's Particle_Config (ideal for live-reloading .cfg presets).
// If loop is enabled on a finished emitter, resumes it automatically.
particles_set_emitter_config :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle, cfg: Particle_Config) {
	em := particles_resolve_emitter(ps, handle)
	if em == nil {
		return
	}
	was_loop := em.config.loop
	em.config = cfg
	if !em.active && cfg.loop && !was_loop {
		em.elapsed = 0
		em.emit_accum = 0
		em.cycle_started = false
		em.active = true
	}
}

// Restart an emitter from t = 0 (firing its opening cycle burst if configured) and mark it active.
particles_restart_emitter :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle) {
	em := particles_resolve_emitter(ps, handle)
	if em == nil {
		return
	}
	em.elapsed = 0
	em.emit_accum = 0
	em.cycle_started = false
	em.active = true
}

// Bind or clear a custom Texture_Handle on a continuous emitter (zero handle uses cfg.visual).
particles_set_emitter_texture :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle, texture: Texture_Handle) {
	em := particles_resolve_emitter(ps, handle)
	if em != nil {
		em.texture = texture
	}
}

// Enable or pause emission on a continuous emitter (resetting elapsed time when reactivated after expiry).
particles_set_emitter_active :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle, active: bool) {
	em := particles_resolve_emitter(ps, handle)
	if em == nil {
		return
	}
	if active && !em.active {
		em.elapsed = 0
		em.emit_accum = 0
		em.cycle_started = false
	}
	em.active = active
}

// Fire an immediate burst from an existing emitter using its current position, config, and texture.
// When em.config.space == .Local, burst particles also track the emitter as it moves.
particles_emitter_burst :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle, count: int = 0) -> int {
	em := particles_resolve_emitter(ps, handle)
	if em == nil {
		return 0
	}
	n := count
	if n <= 0 {
		n = em.config.burst_count if em.config.burst_count > 0 else 16
	}
	local_id := em.local_id if em.config.space == .Local else u32(0)
	spawned := 0
	for _ in 0 ..< n {
		if !particles_spawn_one(ps, em.position, em.config, em.texture, local_id) {
			break
		}
		spawned += 1
	}
	return spawned
}

// Advance all active particles and continuous emitters in ps by dt seconds.
// Handles prev_position capture for draw interpolation, gravity/drag integration, local-space
// emitter motion tracking, sub-stepped emission along fast-moving emitter paths, and swap-remove cleanup.
particles_update :: proc(ps: ^Particle_System, dt: f32) {
	if ps == nil || dt <= 0 {
		return
	}

	// Collect non-zero per-emitter movement deltas for local-space particles.
	Local_Shift :: struct {
		local_id: u32,
		delta:    Vec2,
	}
	shifts := make([dynamic]Local_Shift, 0, len(ps.emitters), context.temp_allocator)
	for &em in ps.emitters {
		if !em.alive {
			continue
		}
		delta := em.position - em.prev_position
		if vec2_length_sq(delta) > 0 {
			append(&shifts, Local_Shift{local_id = em.local_id, delta = delta})
		}
	}

	// Step all currently active particles and swap-remove expired ones.
	i := 0
	for i < ps.count {
		p := &ps.particles[i]
		p.age += dt
		if p.age >= p.lifetime {
			ps.count -= 1
			if i < ps.count {
				ps.particles[i] = ps.particles[ps.count]
			}
			continue
		}

		p.prev_position = p.position
		p.prev_rotation = p.rotation

		p.velocity += p.gravity * dt
		if p.drag > 0 {
			p.velocity *= math.exp(-p.drag * dt)
		}
		p.position += p.velocity * dt

		if p.local_emitter_id != 0 {
			for sh in shifts {
				if sh.local_id == p.local_emitter_id {
					p.position += sh.delta
					break
				}
			}
		}

		if p.align_to_velocity {
			if vec2_length_sq(p.velocity) > 1e-6 {
				p.rotation = math.atan2(p.velocity[1], p.velocity[0])
			}
		} else {
			p.rotation += p.angular_vel * dt
		}

		i += 1
	}

	// Step continuous/burst emitters, handling cycle bursts, duration, looping, and fast-motion sub-stepping.
	for &em in ps.emitters {
		if !em.alive {
			continue
		}

		if em.active {
			cycle_dur := em.config.duration
			if cycle_dur <= 0 && em.config.emit_rate <= 0 && em.config.burst_count > 0 {
				// Auto-derive cycle duration from max particle lifetime for burst-only emitters.
				cycle_dur = max(em.config.lifetime_max, em.config.lifetime_min, f32(0.25))
			}

			local_id := em.local_id if em.config.space == .Local else u32(0)

			// Fire cycle-start burst for burst-only or timed-cycle emitters.
			if !em.cycle_started {
				em.cycle_started = true
				if em.config.burst_count > 0 && (cycle_dur > 0 || em.config.emit_rate <= 0) {
					for _ in 0 ..< em.config.burst_count {
						if !particles_spawn_one(ps, em.position, em.config, em.texture, local_id) {
							break
						}
					}
				}
			}

			if em.config.emit_rate > 0 {
				em.emit_accum += em.config.emit_rate * dt
				to_spawn := int(math.floor(em.emit_accum))
				if to_spawn > 0 {
					em.emit_accum -= f32(to_spawn)
					for s in 0 ..< to_spawn {
						frac := f32(s + 1) / f32(to_spawn)
						spawn_origin := vec2_lerp(em.prev_position, em.position, frac)
						if !particles_spawn_one(ps, spawn_origin, em.config, em.texture, local_id) {
							break
						}
					}
				}
			}

			if cycle_dur > 0 {
				em.elapsed += dt
				if em.elapsed >= cycle_dur {
					if em.config.loop {
						em.elapsed = math.mod(em.elapsed, cycle_dur)
						em.cycle_started = false
						if em.config.burst_count > 0 {
							em.cycle_started = true
							for _ in 0 ..< em.config.burst_count {
								if !particles_spawn_one(ps, em.position, em.config, em.texture, local_id) {
									break
								}
							}
						}
					} else {
						em.elapsed = cycle_dur
						em.active = false
					}
				}
			}
		}

		em.prev_position = em.position
	}
}

// Internal helper: resolve a particle's active Texture_Handle (custom or built-in shape).
particle_resolve_texture :: proc(store: ^Texture_Store, p: ^Particle) -> Texture_Handle {
	if texture_handle_valid(p.texture) {
		return p.texture
	}
	switch p.visual {
	case .Square:
		return store.white_texture
	case .Circle:
		return store.particle_circle_texture
	case .Soft_Glow:
		return store.particle_glow_texture
	}
	return store.white_texture
}

// Internal helper: compute UV rect for particle p on texture slot at normalized lifetime progress t.
particle_compute_uvs :: proc(
	p: ^Particle,
	slot: ^Texture_Slot,
	t: f32,
) -> (
	u0, v0, u1, v1: f32,
) {
	tex_w := f32(slot.width)
	tex_h := f32(slot.height)
	fc := max(int(p.frame_count), 1)
	cols := int(p.frame_cols)
	if cols <= 0 {
		cols = fc
	}

	frame_idx := int(p.start_frame) % fc
	if p.animate_frames && fc > 1 {
		advance := 0
		if p.frame_fps > 0 {
			advance = int(math.floor(p.age * p.frame_fps))
		} else {
			advance = min(int(math.floor(t * f32(fc))), fc - 1)
		}
		frame_idx = (frame_idx + advance) % fc
	}

	col := frame_idx % cols
	row := frame_idx / cols

	src_x0: f32
	src_y0: f32
	src_w: f32
	src_h: f32

	if p.frame_rect[2] > 0 && p.frame_rect[3] > 0 {
		src_w = p.frame_rect[2]
		src_h = p.frame_rect[3]
		src_x0 = p.frame_rect[0] + f32(col) * src_w
		src_y0 = p.frame_rect[1] + f32(row) * src_h
	} else if fc > 1 {
		rows := (fc + cols - 1) / cols
		src_w = tex_w / f32(max(cols, 1))
		src_h = tex_h / f32(max(rows, 1))
		src_x0 = f32(col) * src_w
		src_y0 = f32(row) * src_h
	} else {
		src_x0 = 0
		src_y0 = 0
		src_w = tex_w
		src_h = tex_h
	}

	src_x1 := src_x0 + src_w
	src_y1 := src_y0 + src_h

	if slot.active_scale_mode == .NEAREST {
		eps_x := min(f32(0.005), src_w * 0.25)
		eps_y := min(f32(0.005), src_h * 0.25)
		if src_x0 > 0 {
			src_x0 += eps_x
		}
		if src_x1 < tex_w {
			src_x1 -= eps_x
		}
		if src_y0 > 0 {
			src_y0 += eps_y
		}
		if src_y1 < tex_h {
			src_y1 -= eps_y
		}
	}

	inv_w := 1.0 / tex_w
	inv_h := 1.0 / tex_h
	return src_x0 * inv_w, src_y0 * inv_h, src_x1 * inv_w, src_y1 * inv_h
}

// Draw all active particles in ps inside the active render pass (World, Screen, or Target).
// Groups particles by (texture, blend, filter) into temp vertex buffers and submits one batched
// GPU draw call per unique material state. Pass frame.alpha (0..1) for smooth sub-tick interpolation.
particles_draw :: proc(draw: ^Draw, ps: ^Particle_System, alpha: f32 = 1) -> bool {
	if draw == nil || ps == nil || ps.count == 0 {
		return true
	}

	pass := draw_current_pass(draw)
	if pass == nil {
		fmt.eprintln("particles_draw requires an active render pass.")
		return false
	}

	if !draw_clear_material(draw) {
		return false
	}

	store := &draw.host.textures
	a := clamp(alpha, f32(0), f32(1))

	Particle_Batch_Key :: struct {
		texture: Texture_Handle,
		blend:   Blend_Mode,
		filter:  Texture_Filter,
	}
	Particle_Batch :: struct {
		key:     Particle_Batch_Key,
		indices: [dynamic]int,
	}

	batches := make([dynamic]Particle_Batch, 0, 4, context.temp_allocator)

	for i in 0 ..< ps.count {
		p := &ps.particles[i]
		tex := particle_resolve_texture(store, p)
		key := Particle_Batch_Key{
			texture = tex,
			blend   = p.blend,
			filter  = p.filter,
		}

		found := -1
		for b, bi in batches {
			if b.key == key {
				found = bi
				break
			}
		}
		if found < 0 {
			idx_list := make([dynamic]int, 0, min(ps.count, 256), context.temp_allocator)
			append(&idx_list, i)
			append(&batches, Particle_Batch{key = key, indices = idx_list})
		} else {
			append(&batches[found].indices, i)
		}
	}

	renderer := draw.host.platform.renderer
	clip, has_clip := pass.clip_rect.?

	for &batch in batches {
		slot := texture_store_resolve(store, batch.key.texture)
		if slot == nil || slot.bound_depth > 0 {
			continue
		}

		effective_blend, state_ok := prepare_texture_state(store, slot, batch.key.filter, batch.key.blend)
		if !state_ok {
			return false
		}

		n := len(batch.indices)
		vertices := make([]sdl.Vertex, n * 4, context.temp_allocator)
		indices := make([]i32, n * 6, context.temp_allocator)

		for p_idx, qi in batch.indices {
			p := &ps.particles[p_idx]
			t := clamp(p.age / max(p.lifetime, f32(1e-5)), f32(0), f32(1))

			size_t := tween_eval_ease(p.size_ease, t)
			size := max(math.lerp(p.size_start, p.size_end, size_t), f32(0))
			half_h := size * 0.5
			half_w := half_h * p.aspect

			col_t := tween_eval_ease(p.color_ease, t)
			col := color_lerp(p.color_start, p.color_end, col_t)
			fcolor := color_to_sdl_fcolor(col, effective_blend)

			pos := vec2_lerp(p.prev_position, p.position, a)
			rot := p.rotation if p.align_to_velocity else math.lerp(p.prev_rotation, p.rotation, a)
			cos_r := f32(1)
			sin_r := f32(0)
			if rot != 0 {
				cos_r = math.cos(rot)
				sin_r = math.sin(rot)
			}

			snap_delta: [2]f32
			if pass.snap_pixel {
				logical_anchor := pass_to_logical(pass, pos)
				snap_delta = {
					math.round(logical_anchor[0]) - logical_anchor[0],
					math.round(logical_anchor[1]) - logical_anchor[1],
				}
			}

			local_corners: [4][2]f32
			if pass.use_camera {
				// World (Y-up): top vertices (+half_h) receive v0, bottom vertices (-half_h) receive v1.
				local_corners = {
					{-half_w, half_h},
					{half_w, half_h},
					{half_w, -half_h},
					{-half_w, -half_h},
				}
			} else {
				// Screen / unprojected Target (Y-down): top vertices (-half_h) receive v0, bottom (+half_h) receive v1.
				local_corners = {
					{-half_w, -half_h},
					{half_w, -half_h},
					{half_w, half_h},
					{-half_w, half_h},
				}
			}

			u0, v0, u1, v1 := particle_compute_uvs(p, slot, t)
			uvs := [4]sdl.FPoint{
				{u0, v0},
				{u1, v0},
				{u1, v1},
				{u0, v1},
			}

			v_base := qi * 4
			for ci in 0 ..< 4 {
				lc := local_corners[ci]
				world_corner := [2]f32{
					pos[0] + lc[0] * cos_r - lc[1] * sin_r,
					pos[1] + lc[0] * sin_r + lc[1] * cos_r,
				}
				logical_corner := pass_to_logical(pass, world_corner) + snap_delta
				pixel_corner := logical_to_target_pixel(pass, logical_corner)
				vertices[v_base + ci] = {
					position  = {pixel_corner[0], pixel_corner[1]},
					color     = fcolor,
					tex_coord = uvs[ci],
				}
			}

			i_base := qi * 6
			vb := i32(v_base)
			indices[i_base + 0] = vb + 0
			indices[i_base + 1] = vb + 1
			indices[i_base + 2] = vb + 2
			indices[i_base + 3] = vb + 0
			indices[i_base + 4] = vb + 2
			indices[i_base + 5] = vb + 3
		}

		if !sdl_check(
			sdl.RenderGeometry(
				renderer,
				slot.sdl_texture,
				&vertices[0],
				i32(len(vertices)),
				&indices[0],
				i32(len(indices)),
			),
			"Draw particles batch",
		) {
			return false
		}

		draw_record_submission(
			draw,
			{
				pipeline     = .Sprite,
				sdl_target   = pass.sdl_target,
				texture      = batch.key.texture,
				scale_mode   = slot.active_scale_mode,
				blend_mode   = slot.active_blend_mode,
				render_state = draw.active_render_state,
				has_clip     = has_clip,
				clip_rect    = clip,
			},
			true,
		)
	}

	return true
}
