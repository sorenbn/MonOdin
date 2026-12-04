package framework

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:slice"
import "core:strings"
import win32 "core:sys/windows"
import sdl "vendor:sdl3"

DIAGNOSTICS_HISTORY_FRAMES :: 60
DIAGNOSTICS_MEM_POLL_NS :: u64(250_000_000) // Refresh OS process memory every 250 ms.

// Per-frame draw submission and estimated SDL batching counters.
// Note: estimated_batches counts contiguous state-compatible draw runs seen by
// Draw; verify true GPU draw calls with a RenderDoc capture when benchmarking.
Draw_Stats :: struct {
	submissions:       u32,
	estimated_batches: u32,
	sprite_draws:      u32,
	primitive_draws:   u32,
	material_binds:    u32,
	uniform_uploads:   u32,
	pass_switches:     u32,
}

// Memory usage snapshot across OS process RAM, world arena, frame temp scratch,
// and (in Debug builds) persistent heap tracking.
Memory_Stats :: struct {
	process_working_set:   u64,
	process_private_bytes: u64,
	world_arena_used:      u64,
	world_arena_reserved:  u64,
	temp_used:             u64,
	temp_peak:             u64,
	persistent_allocs:     int,
	persistent_bytes:      u64,
	persistent_peak_bytes: u64,
	persistent_tracked:    bool,
}

// Live GPU and reload resource counts owned by Host.
Resource_Stats :: struct {
	textures:             int,
	render_targets:       int,
	atlases:              int,
	fonts:                int,
	configs:              int,
	shaders:              int,
	materials:            int,
	shader_reload_errors: int,
	asset_reload_errors:  int,
	config_reload_errors: int,
	audio_reload_errors:  int,
	asset_reloads:        u64,
	config_reloads:       u64,
	audio_reloads:        u64,
}

// Rolling frame timing summary in milliseconds and FPS.
// cpu_ms isolates CPU frame work (poll + reload + update + draw) from vsync present wait.
Frame_Timings :: struct {
	fps:              f32,
	frame_ms:         f32,
	frame_p95_ms:     f32,
	frame_max_ms:     f32,
	cpu_ms:           f32,
	update_ms:        f32,
	draw_ms:          f32,
	present_ms:       f32,
	reload_poll_ms:   f32,
	ticks_last_frame: int,
	tick_hz:          int,
	dropped_seconds:  f64,
}

// World entity and collision query counters reported by the game each tick/frame.
World_Stats :: struct {
	entity_count: int,
	collision:    Collision_Counters,
}

// Snapshot of runtime performance, draw batching, memory, world stats, audio, and live resources.
Diagnostics :: struct {
	timings:     Frame_Timings,
	draw:        Draw_Stats,
	memory:      Memory_Stats,
	resources:   Resource_Stats,
	world:       World_Stats,
	audio:       Audio_Stats,
	frame_count: u64,
}

// Fixed-size rolling history stored inside Host with zero per-frame heap allocation.
Diagnostics_State :: struct {
	frame_ns:         [DIAGNOSTICS_HISTORY_FRAMES]u64,
	cpu_ns:           [DIAGNOSTICS_HISTORY_FRAMES]u64,
	update_ns:        [DIAGNOSTICS_HISTORY_FRAMES]u64,
	draw_ns:          [DIAGNOSTICS_HISTORY_FRAMES]u64,
	present_ns:       [DIAGNOSTICS_HISTORY_FRAMES]u64,
	reload_poll_ns:   [DIAGNOSTICS_HISTORY_FRAMES]u64,
	sample_cursor:    int,
	sample_count:     int,
	frame_count:      u64,
	ticks_last_frame: int,
	tick_hz:          int,
	last_draw:        Draw_Stats,
	last_memory:      Memory_Stats,
	last_world:       World_Stats,
	last_mem_poll_ns: u64,
	temp_peak:        u64,
}

// Internal batch-compatibility key tracked on Draw to estimate SDL3 batch breaks.
Batch_Pipeline :: enum {
	None,
	Sprite,
	Primitive,
	Debug_Text,
}

Batch_Key :: struct {
	pipeline:     Batch_Pipeline,
	sdl_target:   ^sdl.Texture,
	texture:      Texture_Handle,
	scale_mode:   sdl.ScaleMode,
	blend_mode:   sdl.BlendMode,
	render_state: ^sdl.GPURenderState,
	has_clip:     bool,
	clip_rect:    Rect,
}

// Query OS working set and private commit bytes for the current Windows process.
query_process_memory :: proc() -> (working_set, private_bytes: u64) {
	counters: win32.PROCESS_MEMORY_COUNTERS_EX
	counters.cb = size_of(win32.PROCESS_MEMORY_COUNTERS_EX)
	if win32.GetProcessMemoryInfo(
		win32.GetCurrentProcess(),
		(^win32.PROCESS_MEMORY_COUNTERS)(&counters),
		counters.cb,
	) {
		return u64(counters.WorkingSetSize), u64(counters.PrivateUsage)
	}

	return 0, 0
}

// Read the bytes currently used in Odin's default context.temp_allocator before reset.
query_temp_allocator_used :: proc() -> u64 {
	if context.temp_allocator.procedure == runtime.default_temp_allocator_proc &&
	   context.temp_allocator.data != nil {
		temp := (^runtime.Default_Temp_Allocator)(context.temp_allocator.data)
		return u64(temp.arena.total_used)
	}

	return 0
}

// Count live user-owned textures, render targets, shaders, materials, and shader errors.
collect_resource_stats :: proc(host: ^Host) -> Resource_Stats {
	stats: Resource_Stats

	default_font_tex := Texture_Handle{}
	if fslot := font_resolve(&host.fonts, host.fonts.default_font); fslot != nil {
		default_font_tex = fslot.texture
	}

	for slot, idx in host.textures.slots {
		if !slot.alive ||
		   texture_store_is_builtin(&host.textures, u32(idx)) ||
		   (default_font_tex.generation != 0 && u32(idx) == default_font_tex.index) {
			continue
		}
		if slot.usage == .Render_Target {
			stats.render_targets += 1
		} else {
			stats.textures += 1
		}
	}

	for sh in host.materials.shaders {
		if !sh.alive {
			continue
		}
		stats.shaders += 1
		if len(sh.last_error) > 0 {
			stats.shader_reload_errors += 1
		}
	}

	for mat in host.materials.materials {
		if mat.alive {
			stats.materials += 1
		}
	}

	for a in host.assets.atlases {
		if a.alive {
			stats.atlases += 1
		}
	}
	stats.fonts = font_store_count(&host.fonts)
	stats.configs = config_count(host)
	stats.asset_reload_errors = host_asset_reload_errors(host)
	stats.config_reload_errors = host_config_reload_errors(host)
	stats.audio_reload_errors = host_audio_reload_errors(host)
	stats.asset_reloads = host.assets.reload_count
	stats.config_reloads = host.configs.reload_count
	stats.audio_reloads = host.audio.reload_count

	return stats
}

// Record one completed frame's timing, draw stats, and memory counters into host.
// Called at the end of run_frame right before resetting context.temp_allocator.
diagnostics_record_frame :: proc(
	host: ^Host,
	now_ns: u64,
	frame_elapsed_ns: u64,
	cpu_ns: u64,
	reload_poll_ns: u64,
	update_ns: u64,
	draw_ns: u64,
	present_ns: u64,
	ticks_run: int,
	draw_stats: Draw_Stats,
) {
	d := &host.diagnostics
	idx := d.sample_cursor

	d.frame_ns[idx] = frame_elapsed_ns
	d.cpu_ns[idx] = cpu_ns
	d.reload_poll_ns[idx] = reload_poll_ns
	d.update_ns[idx] = update_ns
	d.draw_ns[idx] = draw_ns
	d.present_ns[idx] = present_ns

	d.sample_cursor = (idx + 1) % DIAGNOSTICS_HISTORY_FRAMES
	if d.sample_count < DIAGNOSTICS_HISTORY_FRAMES {
		d.sample_count += 1
	}

	d.frame_count += 1
	d.ticks_last_frame = ticks_run
	d.last_draw = draw_stats

	temp_used := query_temp_allocator_used()
	if temp_used > d.temp_peak {
		d.temp_peak = temp_used
	}
	d.last_memory.temp_used = temp_used
	d.last_memory.temp_peak = d.temp_peak

	if host.world_arena != nil {
		d.last_memory.world_arena_used = u64(host.world_arena.total_used)
		d.last_memory.world_arena_reserved = u64(host.world_arena.total_reserved)
	}

	if host.tracking != nil {
		d.last_memory.persistent_tracked = true
		d.last_memory.persistent_allocs = len(host.tracking.allocation_map)
		d.last_memory.persistent_bytes = u64(max(host.tracking.current_memory_allocated, 0))
		d.last_memory.persistent_peak_bytes = u64(max(host.tracking.peak_memory_allocated, 0))
	}

	if d.last_mem_poll_ns == 0 || (now_ns - d.last_mem_poll_ns) >= DIAGNOSTICS_MEM_POLL_NS {
		d.last_mem_poll_ns = now_ns
		ws, priv := query_process_memory()
		d.last_memory.process_working_set = ws
		d.last_memory.process_private_bytes = priv
	}
}

// Compute the mean in milliseconds of the first count entries in a nanosecond buffer.
avg_ns_to_ms :: proc(samples: []u64, count: int) -> f32 {
	if count <= 0 {
		return 0
	}

	sum: u64
	for i in 0 ..< count {
		sum += samples[i]
	}

	return f32(f64(sum) / f64(count) / 1_000_000.0)
}

// Report the current live entity count and collision query counters for host's
// diagnostics snapshot and F3 overlay.
host_set_world_diagnostics :: proc(host: ^Host, entity_count: int, collision: Collision_Counters = {}) {
	host.diagnostics.last_world = {
		entity_count = entity_count,
		collision    = collision,
	}
}

// Return a complete Diagnostics snapshot for host covering rolling FPS/timings,
// draw submissions and estimated batches, memory usage, world stats, and live resources.
host_diagnostics :: proc(host: ^Host) -> Diagnostics {
	d := &host.diagnostics
	n := d.sample_count

	timings := Frame_Timings {
		ticks_last_frame = d.ticks_last_frame,
		tick_hz          = d.tick_hz,
		dropped_seconds  = host.clock.dropped_seconds,
	}

	if n > 0 {
		timings.frame_ms = avg_ns_to_ms(d.frame_ns[:], n)
		if timings.frame_ms > 0 {
			timings.fps = 1000.0 / timings.frame_ms
		}

		timings.cpu_ms = avg_ns_to_ms(d.cpu_ns[:], n)
		timings.update_ms = avg_ns_to_ms(d.update_ns[:], n)
		timings.draw_ms = avg_ns_to_ms(d.draw_ns[:], n)
		timings.present_ms = avg_ns_to_ms(d.present_ns[:], n)
		timings.reload_poll_ms = avg_ns_to_ms(d.reload_poll_ns[:], n)

		sorted: [DIAGNOSTICS_HISTORY_FRAMES]u64
		for i in 0 ..< n {
			sorted[i] = d.frame_ns[i]
		}
		slice.sort(sorted[:n])
		p95_idx := min((n * 95) / 100, n - 1)
		timings.frame_p95_ms = f32(f64(sorted[p95_idx]) / 1_000_000.0)
		timings.frame_max_ms = f32(f64(sorted[n - 1]) / 1_000_000.0)
	}

	mem_stats := d.last_memory
	if host.world_arena != nil {
		mem_stats.world_arena_used = u64(host.world_arena.total_used)
		mem_stats.world_arena_reserved = u64(host.world_arena.total_reserved)
	}

	return {
		timings     = timings,
		draw        = d.last_draw,
		memory      = mem_stats,
		resources   = collect_resource_stats(host),
		world       = d.last_world,
		audio       = audio_store_stats(&host.audio),
		frame_count = d.frame_count,
	}
}

// Format a byte count into a compact human-readable string (B, KB, or MB) in temp memory.
format_bytes_temp :: proc(bytes: u64) -> string {
	if bytes >= 1024 * 1024 {
		return fmt.tprintf("%.1f MB", f64(bytes) / (1024.0 * 1024.0))
	}
	if bytes >= 1024 {
		return fmt.tprintf("%.1f KB", f64(bytes) / 1024.0)
	}
	return fmt.tprintf("%d B", bytes)
}

// Return the first line of the first active shader or asset reload error on host, or "".
first_reload_error :: proc(host: ^Host) -> string {
	for sh in host.materials.shaders {
		if sh.alive && len(sh.last_error) > 0 {
			err := sh.last_error
			if nl := strings.index_byte(err, '\n'); nl >= 0 {
				return err[:nl]
			}
			return err
		}
	}
	for a in host.assets.atlases {
		if a.alive && len(a.last_error) > 0 {
			err := a.last_error
			if nl := strings.index_byte(err, '\n'); nl >= 0 {
				return err[:nl]
			}
			return err
		}
	}
	for wt in host.assets.watched_textures {
		if len(wt.last_error) > 0 {
			err := wt.last_error
			if nl := strings.index_byte(err, '\n'); nl >= 0 {
				return err[:nl]
			}
			return err
		}
	}
	for cfg in host.configs.slots {
		if cfg.alive && len(cfg.last_error) > 0 {
			err := cfg.last_error
			if nl := strings.index_byte(err, '\n'); nl >= 0 {
				return err[:nl]
			}
			return err
		}
	}
	for snd in host.audio.sounds {
		if snd.alive && len(snd.last_error) > 0 {
			err := snd.last_error
			if nl := strings.index_byte(err, '\n'); nl >= 0 {
				return err[:nl]
			}
			return err
		}
	}
	return ""
}

// Render a compact performance, batching, memory, and resource diagnostics overlay
// onto draw without affecting the game's own draw submission or batch counters.
// May be called at top level (pass_depth == 0, opening a native-pixel screen pass)
// or inside an already-open screen pass. anchor is in native pixels (top-left).
draw_diagnostics_overlay :: proc(draw: ^Draw, host: ^Host, anchor: [2]f32 = {10, 10}) -> bool {
	if draw.pass_depth != 0 {
		current := draw_current_pass(draw)
		if current == nil || current.kind != .Screen {
			fmt.eprintln("draw_diagnostics_overlay must be called at top level or inside a screen pass.")
			return false
		}
	}

	prev_suppress := draw.suppress_stats
	draw.suppress_stats = true
	defer draw.suppress_stats = prev_suppress

	opened_pass := false
	if draw.pass_depth == 0 {
		if !begin_screen_pass(draw, .Native_Pixels) {
			return false
		}
		opened_pass = true
	}
	defer if opened_pass {
		_ = end_screen_pass(draw)
	}

	diag := host_diagnostics(host)
	t := diag.timings
	ds := diag.draw
	m := diag.memory
	r := diag.resources
	w := diag.world
	au := diag.audio

	// If no completed frame has been recorded yet, display current-frame draw stats.
	if diag.frame_count == 0 {
		ds = draw.stats
	}

	build_tag := "Debug" if ODIN_DEBUG else "Release"
	lines: [10]string
	line_count := 0

	lines[line_count] = fmt.tprintf(
		"FPS: %5.1f | Frame: %5.2f ms (p95 %5.2f | max %5.2f) [%s]",
		t.fps,
		t.frame_ms,
		t.frame_p95_ms,
		t.frame_max_ms,
		build_tag,
	)
	line_count += 1

	lines[line_count] = fmt.tprintf(
		"CPU: %5.2f ms (upd %4.2f | draw %4.2f | reload %4.2f) | Pres: %5.2f ms",
		t.cpu_ms,
		t.update_ms,
		t.draw_ms,
		t.reload_poll_ms,
		t.present_ms,
	)
	line_count += 1

	lines[line_count] = fmt.tprintf(
		"Sim: %d Hz (%d tick/f) | Dropped: %.3f s | Passes: %d",
		t.tick_hz,
		t.ticks_last_frame,
		t.dropped_seconds,
		ds.pass_switches,
	)
	line_count += 1

	lines[line_count] = fmt.tprintf(
		"Draw: %d subs | ~%d est. batches (%d spr, %d prim) | Mat: %d bind, %d ubo",
		ds.submissions,
		ds.estimated_batches,
		ds.sprite_draws,
		ds.primitive_draws,
		ds.material_binds,
		ds.uniform_uploads,
	)
	line_count += 1

	lines[line_count] = fmt.tprintf(
		"RAM: %s WS / %s priv | World: %s | Temp: %s (pk %s)",
		format_bytes_temp(m.process_working_set),
		format_bytes_temp(m.process_private_bytes),
		format_bytes_temp(m.world_arena_used),
		format_bytes_temp(m.temp_used),
		format_bytes_temp(m.temp_peak),
	)
	line_count += 1

	if m.persistent_tracked {
		lines[line_count] = fmt.tprintf(
			"Heap(dbg): %d allocs (%s) | Res: %d tex, %d atl, %d fnt, %d cfg, %d sh, %d mat",
			m.persistent_allocs,
			format_bytes_temp(m.persistent_bytes),
			r.textures,
			r.atlases,
			r.fonts,
			r.configs,
			r.shaders,
			r.materials,
		)
	} else {
		lines[line_count] = fmt.tprintf(
			"Res: %d tex, %d atl, %d fnt, %d cfg, %d sh, %d mat | Errors: %d",
			r.textures,
			r.atlases,
			r.fonts,
			r.configs,
			r.shaders,
			r.materials,
			r.shader_reload_errors + r.asset_reload_errors + r.config_reload_errors,
		)
	}
	line_count += 1

	if au.backend_active {
		lines[line_count] = fmt.tprintf(
			"Audio: %d/%d voices (%d paused) | %d sfx",
			au.active_voices,
			au.voice_capacity,
			au.paused_voices,
			au.sounds_loaded,
		)
	} else {
		lines[line_count] = fmt.tprintf(
			"Audio: silent | %d/%d virt voices (%d paused) | %d sfx",
			au.active_voices,
			au.voice_capacity,
			au.paused_voices,
			au.sounds_loaded,
		)
	}
	line_count += 1

	if w.entity_count > 0 || w.collision.queries > 0 {
		lines[line_count] = fmt.tprintf(
			"World: %d ent | Coll: %d q, %d cand, %d narrow, %d hits",
			w.entity_count,
			w.collision.queries,
			w.collision.candidates_checked,
			w.collision.narrow_phase_tests,
			w.collision.hits,
		)
		line_count += 1
	}

	reload_err := first_reload_error(host)
	total_errors := r.shader_reload_errors + r.asset_reload_errors + r.config_reload_errors + r.audio_reload_errors
	has_err := len(reload_err) > 0
	if has_err {
		max_chars := 74
		snippet := reload_err[:min(len(reload_err), max_chars)]
		lines[line_count] = fmt.tprintf("ERR (%d): %s", total_errors, snippet)
		line_count += 1
	}

	font := host_default_font(host)
	max_base_w: f32 = 0
	for i in 0 ..< line_count {
		sz := measure_text(host, font, lines[i], 1.0)
		if sz[0] > max_base_w {
			max_base_w = sz[0]
		}
	}

	// Scale the bitmap font up to a crisp integer/half-step size (~2x at 100% DPI, larger
	// on HiDPI), stepping down smoothly if the window is too narrow for the full panel.
	pass := draw_current_pass(draw)
	ui_scale: f32 = 1
	if pass.view_scale == 1 && host.platform.window_size[0] > 0 {
		dpi := f32(host.platform.window_pixels[0]) / f32(host.platform.window_size[0])
		desired := max(f32(2), math.round(dpi * 2))
		available_w := f32(pass.target_size[0]) - anchor[0] * 2
		ui_scale = desired
		for ui_scale > 1 && (max_base_w + 16) * ui_scale > available_w {
			ui_scale -= 0.5
		}
		ui_scale = max(ui_scale, 1)
	}

	line_h := f32(12) * ui_scale
	pad := f32(8) * ui_scale
	panel_w := max_base_w * ui_scale + pad * 2
	panel_h := f32(line_count) * line_h + pad * 2 - f32(2) * ui_scale

	panel := Rect{anchor[0], anchor[1], panel_w, panel_h}
	if !draw_solid_rect(draw, panel, {10, 14, 22, 220}) ||
	   !draw_rect_outline(draw, panel, {82, 118, 152, 235}) {
		return false
	}

	for i in 0 ..< line_count {
		color := Color{224, 234, 246, 255}
		if has_err && i == line_count - 1 {
			color = {255, 118, 118, 255}
		} else if i == 0 {
			color = {110, 231, 183, 255}
		}

		tx := anchor[0] + pad
		ty := anchor[1] + pad + f32(i) * line_h
		if !draw_text(draw, font, {tx, ty}, lines[i], {scale = ui_scale, color = color}) {
			return false
		}
	}

	return true
}

// Show or hide the built-in Host-owned F3 diagnostics overlay.
set_diagnostics_visible :: proc(host: ^Host, visible: bool) {
	if host != nil {
		host.diagnostics_visible = visible
	}
}

// Return whether the built-in Host-owned F3 diagnostics overlay is currently visible.
diagnostics_visible :: proc(host: ^Host) -> bool {
	return host != nil && host.diagnostics_visible
}

// Toggle the built-in Host-owned F3 diagnostics overlay and return the new visible state.
toggle_diagnostics :: proc(host: ^Host) -> bool {
	if host == nil {
		return false
	}
	host.diagnostics_visible = !host.diagnostics_visible
	return host.diagnostics_visible
}

// Set the top-left native-pixel anchor used by the built-in Host-owned F3 diagnostics overlay.
set_diagnostics_anchor :: proc(host: ^Host, anchor: [2]f32) {
	if host != nil {
		host.diagnostics_anchor = anchor
	}
}

// Draw all enabled Host-owned debug overlays (reload error banner, F3 diagnostics panel,
// and F4 config/entity inspector) on top of the game's frame without altering Draw_Stats.
host_draw_builtin_overlays :: proc(host: ^Host, draw: ^Draw) -> bool {
	if host == nil || draw == nil || draw.pass_depth != 0 {
		return true
	}

	when LIVE_RELOAD_ENABLED {
		if !draw_reload_error_banner(draw, host) {
			return false
		}
	}

	if host.diagnostics_visible {
		anchor := host.diagnostics_anchor
		if anchor[0] == 0 && anchor[1] == 0 {
			anchor = {10, 10}
		}
		if !draw_diagnostics_overlay(draw, host, anchor) {
			return false
		}
	}

	when DEV_TOOLS_ENABLED {
		if host.inspector.open {
			if !draw_inspector(draw, host, host.inspector_hooks) {
				return false
			}
		}
	}

	return true
}

// Render a compact bottom-of-screen reload-error banner whenever any shader, asset, or
// config reload has failed so errors are visible without opening F3 or a debugger.
// Does nothing when there are no active reload errors and does not alter game draw stats.
draw_reload_error_banner :: proc(draw: ^Draw, host: ^Host) -> bool {
	reload_err := first_reload_error(host)
	if len(reload_err) == 0 {
		return true
	}

	prev_suppress := draw.suppress_stats
	draw.suppress_stats = true
	defer draw.suppress_stats = prev_suppress

	opened_pass := false
	if draw.pass_depth == 0 {
		if !begin_screen_pass(draw, .Native_Pixels) {
			return false
		}
		opened_pass = true
	}
	defer if opened_pass {
		_ = end_screen_pass(draw)
	}

	r := collect_resource_stats(host)
	total_errors := r.shader_reload_errors + r.asset_reload_errors + r.config_reload_errors + r.audio_reload_errors
	max_chars := 92
	snippet := reload_err[:min(len(reload_err), max_chars)]
	msg := fmt.tprintf("RELOAD ERROR (%d): %s", total_errors, snippet)

	pass := draw_current_pass(draw)
	font := host_default_font(host)
	text_base := measure_text(host, font, msg, 1.0)

	ui_scale: f32 = 1
	if pass.view_scale == 1 && host.platform.window_size[0] > 0 {
		dpi := f32(host.platform.window_pixels[0]) / f32(host.platform.window_size[0])
		desired := max(f32(2), math.round(dpi * 2))
		available_w := f32(pass.target_size[0]) - 24
		ui_scale = desired
		for ui_scale > 1 && (text_base[0] + 16) * ui_scale > available_w {
			ui_scale -= 0.5
		}
		ui_scale = max(ui_scale, 1)
	}

	pad := f32(6) * ui_scale
	banner_h := text_base[1] * ui_scale + pad * 2
	banner_w := min(text_base[0] * ui_scale + pad * 2, f32(pass.target_size[0]) - 16)
	banner_x := f32(8)
	banner_y := f32(pass.target_size[1]) - banner_h - 8

	banner := Rect{banner_x, banner_y, banner_w, banner_h}
	if !draw_solid_rect(draw, banner, {64, 14, 18, 232}) ||
	   !draw_rect_outline(draw, banner, {248, 113, 113, 255}) {
		return false
	}

	return draw_text(
		draw,
		font,
		{banner_x + pad, banner_y + pad},
		msg,
		{scale = ui_scale, color = {254, 215, 215, 255}},
	)
}
