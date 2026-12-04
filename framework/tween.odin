package framework

import "core:math"
import "core:math/ease"
import "core:mem"

// Re-export Odin's 31 standard easing curves (.Linear, .Cubic_Out, .Elastic_Out, .Bounce_Out, etc.).
Ease :: ease.Ease

// Repeat behavior for a tween once its duration finishes.
Tween_Loop :: enum {
	Once,      // Run once (or repeat_count times if > 1) and stay at `to`.
	Loop,      // Jump back to `from` and replay each cycle.
	Ping_Pong, // Alternate forward (`from` -> `to`) and backward (`to` -> `from`).
}

// Maximum number of sequential steps stored inline inside one managed Tween_Group slot.
TWEEN_MAX_CHAIN_STEPS :: 8

// Evaluate easing curve kind at normalized progress t (clamped to [0..1]).
// Note: overshoot curves such as .Back_Out and .Elastic_Out may return values outside [0..1].
tween_eval_ease :: proc(kind: Ease, t: f32) -> f32 {
	u := clamp(t, f32(0), f32(1))
	return ease.ease(kind, u)
}

// Interpolate between from and to by eased factor t for f32, Vec2 ([2]f32), Color, or Rect.
tween_interpolate :: proc(from, to: $T, t: f32) -> T {
	when T == f32 {
		return math.lerp(from, to, t)
	} else when T == Vec2 {
		return vec2_lerp(from, to, t)
	} else when T == Color {
		return color_lerp(from, to, t)
	} else when T == Rect {
		return rect_lerp(from, to, t)
	} else {
		#panic("tween_interpolate supports f32, Vec2 ([2]f32), Color, and Rect.")
	}
}

// Zero-allocation value-type tween that can be embedded directly in any entity or UI struct.
// Supports f32, Vec2 ([2]f32), Color, and Rect with delay, easing, looping, and ping-pong.
Tween :: struct($T: typeid) {
	from:         T,
	to:           T,
	duration:     f32,        // Duration of one cycle in seconds (<= 0 finishes immediately).
	delay:        f32,        // Optional startup delay in seconds before interpolation starts.
	elapsed:      f32,        // Active elapsed time in seconds (negative while counting down delay).
	ease_kind:    Ease,       // Easing curve applied to each cycle's normalized progress.
	loop_mode:    Tween_Loop, // .Once, .Loop, or .Ping_Pong.
	repeat_count: int,        // For .Loop/.Ping_Pong: 0 = infinite, > 0 = total cycles to play.
	cycles_done:  int,        // Number of completed cycles so far.
	paused:       bool,
	finished:     bool,
	ping_back:    bool,       // Internal direction flag for .Ping_Pong cycles.
}

// Construct a value-type Tween(T) from `from` to `to` over `duration` seconds.
// Supported value types: f32, Vec2 ([2]f32), Color, and Rect.
tween_make :: proc(
	from, to: $T,
	duration: f32,
	ease_kind: Ease = .Cubic_Out,
	delay: f32 = 0,
	loop_mode: Tween_Loop = .Once,
	repeat_count: int = 0,
) -> Tween(T) {
	d := max(delay, f32(0))
	return {
		from         = from,
		to           = to,
		duration     = max(duration, f32(0)),
		delay        = d,
		elapsed      = -d,
		ease_kind    = ease_kind,
		loop_mode    = loop_mode,
		repeat_count = max(repeat_count, 0),
	}
}

// Return the normalized linear progress in [0..1] for tw's active cycle (0 while in delay).
tween_progress :: proc(tw: Tween($T)) -> f32 {
	if tw.elapsed <= 0 {
		return 0
	}
	if tw.finished {
		return 0 if tw.ping_back else 1
	}
	if tw.duration <= 0 {
		return 1
	}
	u := clamp(tw.elapsed / tw.duration, f32(0), f32(1))
	return (1.0 - u) if tw.ping_back else u
}

// Evaluate tw's current eased value without advancing its timer.
tween_value :: proc(tw: Tween($T)) -> T {
	if tw.elapsed <= 0 && !tw.finished {
		return tw.from
	}
	if tw.finished {
		return tw.from if tw.ping_back else tw.to
	}
	u := clamp(tw.elapsed / max(tw.duration, f32(1e-6)), f32(0), f32(1))
	if tw.ping_back {
		u = 1.0 - u
	}
	return tween_interpolate(tw.from, tw.to, tween_eval_ease(tw.ease_kind, u))
}

// Advance value-type tween tw by dt seconds and return its current value and finished state.
tween_step :: proc(tw: ^Tween($T), dt: f32) -> (value: T, finished: bool) {
	if tw == nil {
		return {}, true
	}
	if tw.paused || tw.finished || dt <= 0 {
		return tween_value(tw^), tw.finished
	}

	tw.elapsed += dt
	if tw.elapsed < 0 {
		return tw.from, false
	}

	if tw.duration <= 0 {
		tw.finished = true
		tw.cycles_done += 1
		return tw.to, true
	}

	for tw.elapsed >= tw.duration {
		tw.cycles_done += 1
		switch tw.loop_mode {
		case .Once:
			tw.elapsed = tw.duration
			tw.finished = true
			return tw.to, true
		case .Loop:
			if tw.repeat_count > 0 && tw.cycles_done >= tw.repeat_count {
				tw.elapsed = tw.duration
				tw.finished = true
				return tw.to, true
			}
			tw.elapsed -= tw.duration
		case .Ping_Pong:
			if tw.repeat_count > 0 && tw.cycles_done >= tw.repeat_count {
				tw.elapsed = tw.duration
				tw.finished = true
				return tween_value(tw^), true
			}
			tw.elapsed -= tw.duration
			tw.ping_back = !tw.ping_back
		}
	}

	return tween_value(tw^), false
}

// Reset tw back to its starting state (re-arming any configured delay and clearing finished).
tween_reset :: proc(tw: ^Tween($T)) {
	if tw == nil {
		return
	}
	tw.elapsed = -max(tw.delay, f32(0))
	tw.cycles_done = 0
	tw.finished = false
	tw.ping_back = false
}

// Smoothly reverse tw in place from its current progress so it animates back toward `from`.
tween_reverse :: proc(tw: ^Tween($T)) {
	if tw == nil {
		return
	}
	tw.from, tw.to = tw.to, tw.from
	if tw.elapsed < 0 {
		tw.elapsed = 0
	} else if tw.duration > 0 {
		tw.elapsed = clamp(tw.duration - tw.elapsed, f32(0), tw.duration)
	}
	tw.finished = false
	tw.ping_back = false
}

// -----------------------------------------------------------------------------
// Managed Tween_Group (generational handles, owner cancellation, and sequences)
// -----------------------------------------------------------------------------

// Generational handle identifying one managed tween or sequence inside a Tween_Group.
Tween_Handle :: struct {
	index:      u32,
	generation: u32,
}

// Return whether handle refers to a non-zero tween handle.
tween_handle_valid :: proc(handle: Tween_Handle) -> bool {
	return handle.generation != 0
}

// Supported value kinds inside a managed Tween_Group slot.
Tween_Kind :: enum {
	F32,
	Vec2,
	Color,
	Rect,
}

// Tagged value stored in a managed Tween_Group step or live sample.
Tween_Value :: union {
	f32,
	Vec2,
	Color,
	Rect,
}

// One step inside a managed Tween_Group slot (either an interpolation or a pure wait).
Tween_Step_Spec :: struct {
	is_wait:      bool,
	from:         Tween_Value,
	to:           Tween_Value,
	use_current:  bool, // When true, step starts from the slot's current value when entered.
	duration:     f32,
	delay:        f32,
	ease_kind:    Ease,
	loop_mode:    Tween_Loop,
	repeat_count: int,
}

// Pooled slot inside a Tween_Group holding up to TWEEN_MAX_CHAIN_STEPS sequential steps.
Tween_Slot :: struct {
	alive:       bool,
	generation:  u32,
	owner:       Entity_Id,
	kind:        Tween_Kind,
	current:     Tween_Value,
	steps:       [TWEEN_MAX_CHAIN_STEPS]Tween_Step_Spec,
	step_count:  int,
	active_step: int,
	elapsed:     f32,
	cycles_done: int,
	ping_back:   bool,
	paused:      bool,
	finished:    bool,
	auto_remove: bool,
}

// User-owned runner for handle-based tweens and sequences.
// Keep separate groups for gameplay vs UI so pausing/resetting a level only affects gameplay tweens.
Tween_Group :: struct {
	slots:     [dynamic]Tween_Slot,
	allocator: mem.Allocator,
}

// Initialize a Tween_Group using allocator (defaults to context.allocator).
// Release with tween_group_destroy when backed by a persistent allocator.
tween_group_init :: proc(group: ^Tween_Group, allocator := context.allocator, initial_capacity := 32) {
	if group == nil {
		return
	}
	group.allocator = allocator
	group.slots = make([dynamic]Tween_Slot, 0, max(initial_capacity, 1), allocator)
}

// Destroy a Tween_Group and free its slot array.
tween_group_destroy :: proc(group: ^Tween_Group) {
	if group == nil {
		return
	}
	delete(group.slots)
	group^ = {}
}

// Cancel every tween in group while preserving allocated slot capacity.
tween_group_clear :: proc(group: ^Tween_Group) {
	if group == nil {
		return
	}
	for &slot in group.slots {
		if slot.alive {
			slot.alive = false
			slot.generation += 1
			if slot.generation == 0 {
				slot.generation = 1
			}
		}
	}
}

// Remove all finished slots from group, invalidating their handles.
tween_group_prune_finished :: proc(group: ^Tween_Group) {
	if group == nil {
		return
	}
	for &slot in group.slots {
		if slot.alive && slot.finished {
			slot.alive = false
			slot.generation += 1
			if slot.generation == 0 {
				slot.generation = 1
			}
		}
	}
}

// Return the number of live (not cancelled) tweens currently stored in group.
tween_group_active_count :: proc(group: ^Tween_Group) -> int {
	if group == nil {
		return 0
	}
	count := 0
	for slot in group.slots {
		if slot.alive && !slot.finished {
			count += 1
		}
	}
	return count
}

// Resolve handle to its live slot pointer in group, or nil if stale or out of range.
tween_resolve_slot :: proc(group: ^Tween_Group, handle: Tween_Handle) -> ^Tween_Slot {
	if group == nil || handle.generation == 0 || int(handle.index) >= len(group.slots) {
		return nil
	}
	slot := &group.slots[handle.index]
	if !slot.alive || slot.generation != handle.generation {
		return nil
	}
	return slot
}

// Interpolate two Tween_Value payloads of matching type by eased factor t.
tween_interpolate_value :: proc(from, to: Tween_Value, t: f32) -> Tween_Value {
	switch a in from {
	case f32:
		b, _ := to.(f32)
		return math.lerp(a, b, t)
	case Vec2:
		b, _ := to.(Vec2)
		return vec2_lerp(a, b, t)
	case Color:
		b, _ := to.(Color)
		return color_lerp(a, b, t)
	case Rect:
		b, _ := to.(Rect)
		return rect_lerp(a, b, t)
	}
	return from
}

// Allocate or reuse a slot in group and initialize its first step.
tween_group_alloc_slot :: proc(
	group: ^Tween_Group,
	kind: Tween_Kind,
	from, to: Tween_Value,
	duration: f32,
	ease_kind: Ease,
	delay: f32,
	loop_mode: Tween_Loop,
	repeat_count: int,
	owner: Entity_Id,
	auto_remove: bool,
) -> Tween_Handle {
	if group == nil {
		return {}
	}
	if group.slots.allocator.procedure == nil {
		tween_group_init(group, context.allocator, 16)
	}

	idx := -1
	for slot, i in group.slots {
		if !slot.alive {
			idx = i
			break
		}
	}
	if idx < 0 {
		idx = len(group.slots)
		append(&group.slots, Tween_Slot{generation = 1})
	}

	slot := &group.slots[idx]
	gen := slot.generation
	if gen == 0 {
		gen = 1
	}

	d := max(delay, f32(0))
	slot^ = {
		alive       = true,
		generation  = gen,
		owner       = owner,
		kind        = kind,
		current     = from,
		step_count  = 1,
		active_step = 0,
		elapsed     = -d,
		auto_remove = auto_remove,
	}
	slot.steps[0] = {
		from         = from,
		to           = to,
		duration     = max(duration, f32(0)),
		delay        = d,
		ease_kind    = ease_kind,
		loop_mode    = loop_mode,
		repeat_count = max(repeat_count, 0),
	}

	return {index = u32(idx), generation = gen}
}

// Start a managed f32 tween inside group and return its generational handle.
tween_start_f32 :: proc(
	group: ^Tween_Group,
	from, to: f32,
	duration: f32,
	ease_kind: Ease = .Cubic_Out,
	delay: f32 = 0,
	loop_mode: Tween_Loop = .Once,
	repeat_count: int = 0,
	owner: Entity_Id = {},
	auto_remove: bool = false,
) -> Tween_Handle {
	return tween_group_alloc_slot(group, .F32, from, to, duration, ease_kind, delay, loop_mode, repeat_count, owner, auto_remove)
}

// Start a managed Vec2 ([2]f32) tween inside group and return its generational handle.
tween_start_vec2 :: proc(
	group: ^Tween_Group,
	from, to: Vec2,
	duration: f32,
	ease_kind: Ease = .Cubic_Out,
	delay: f32 = 0,
	loop_mode: Tween_Loop = .Once,
	repeat_count: int = 0,
	owner: Entity_Id = {},
	auto_remove: bool = false,
) -> Tween_Handle {
	return tween_group_alloc_slot(group, .Vec2, from, to, duration, ease_kind, delay, loop_mode, repeat_count, owner, auto_remove)
}

// Start a managed Color tween inside group and return its generational handle.
tween_start_color :: proc(
	group: ^Tween_Group,
	from, to: Color,
	duration: f32,
	ease_kind: Ease = .Cubic_Out,
	delay: f32 = 0,
	loop_mode: Tween_Loop = .Once,
	repeat_count: int = 0,
	owner: Entity_Id = {},
	auto_remove: bool = false,
) -> Tween_Handle {
	return tween_group_alloc_slot(group, .Color, from, to, duration, ease_kind, delay, loop_mode, repeat_count, owner, auto_remove)
}

// Start a managed Rect tween inside group and return its generational handle.
tween_start_rect :: proc(
	group: ^Tween_Group,
	from, to: Rect,
	duration: f32,
	ease_kind: Ease = .Cubic_Out,
	delay: f32 = 0,
	loop_mode: Tween_Loop = .Once,
	repeat_count: int = 0,
	owner: Entity_Id = {},
	auto_remove: bool = false,
) -> Tween_Handle {
	return tween_group_alloc_slot(group, .Rect, from, to, duration, ease_kind, delay, loop_mode, repeat_count, owner, auto_remove)
}

// Append a hold/wait step of duration seconds onto an existing tween sequence.
// Returns false if handle is invalid or the sequence already holds TWEEN_MAX_CHAIN_STEPS steps.
tween_then_wait :: proc(group: ^Tween_Group, handle: Tween_Handle, duration: f32) -> bool {
	slot := tween_resolve_slot(group, handle)
	if slot == nil || slot.step_count >= TWEEN_MAX_CHAIN_STEPS {
		return false
	}
	slot.steps[slot.step_count] = {
		is_wait  = true,
		duration = max(duration, f32(0)),
	}
	slot.step_count += 1
	slot.finished = false
	return true
}

// Append a sequential f32 target step onto an existing .F32 tween handle.
tween_then_f32 :: proc(
	group: ^Tween_Group,
	handle: Tween_Handle,
	to: f32,
	duration: f32,
	ease_kind: Ease = .Cubic_Out,
	delay: f32 = 0,
) -> bool {
	slot := tween_resolve_slot(group, handle)
	if slot == nil || slot.kind != .F32 || slot.step_count >= TWEEN_MAX_CHAIN_STEPS {
		return false
	}
	slot.steps[slot.step_count] = {
		to          = to,
		use_current = true,
		duration    = max(duration, f32(0)),
		delay       = max(delay, f32(0)),
		ease_kind   = ease_kind,
		loop_mode   = .Once,
	}
	slot.step_count += 1
	slot.finished = false
	return true
}

// Append a sequential Vec2 target step onto an existing .Vec2 tween handle.
tween_then_vec2 :: proc(
	group: ^Tween_Group,
	handle: Tween_Handle,
	to: Vec2,
	duration: f32,
	ease_kind: Ease = .Cubic_Out,
	delay: f32 = 0,
) -> bool {
	slot := tween_resolve_slot(group, handle)
	if slot == nil || slot.kind != .Vec2 || slot.step_count >= TWEEN_MAX_CHAIN_STEPS {
		return false
	}
	slot.steps[slot.step_count] = {
		to          = to,
		use_current = true,
		duration    = max(duration, f32(0)),
		delay       = max(delay, f32(0)),
		ease_kind   = ease_kind,
		loop_mode   = .Once,
	}
	slot.step_count += 1
	slot.finished = false
	return true
}

// Append a sequential Color target step onto an existing .Color tween handle.
tween_then_color :: proc(
	group: ^Tween_Group,
	handle: Tween_Handle,
	to: Color,
	duration: f32,
	ease_kind: Ease = .Cubic_Out,
	delay: f32 = 0,
) -> bool {
	slot := tween_resolve_slot(group, handle)
	if slot == nil || slot.kind != .Color || slot.step_count >= TWEEN_MAX_CHAIN_STEPS {
		return false
	}
	slot.steps[slot.step_count] = {
		to          = to,
		use_current = true,
		duration    = max(duration, f32(0)),
		delay       = max(delay, f32(0)),
		ease_kind   = ease_kind,
		loop_mode   = .Once,
	}
	slot.step_count += 1
	slot.finished = false
	return true
}

// Append a sequential Rect target step onto an existing .Rect tween handle.
tween_then_rect :: proc(
	group: ^Tween_Group,
	handle: Tween_Handle,
	to: Rect,
	duration: f32,
	ease_kind: Ease = .Cubic_Out,
	delay: f32 = 0,
) -> bool {
	slot := tween_resolve_slot(group, handle)
	if slot == nil || slot.kind != .Rect || slot.step_count >= TWEEN_MAX_CHAIN_STEPS {
		return false
	}
	slot.steps[slot.step_count] = {
		to          = to,
		use_current = true,
		duration    = max(duration, f32(0)),
		delay       = max(delay, f32(0)),
		ease_kind   = ease_kind,
		loop_mode   = .Once,
	}
	slot.step_count += 1
	slot.finished = false
	return true
}

// Advance all active, unpaused tweens and sequences in group by dt seconds.
tween_group_update :: proc(group: ^Tween_Group, dt: f32) {
	if group == nil || dt <= 0 {
		return
	}

	for &slot in group.slots {
		if !slot.alive || slot.paused || slot.finished || slot.active_step >= slot.step_count {
			continue
		}

		remaining := dt
		for remaining > 0 && !slot.finished {
			step := &slot.steps[slot.active_step]
			slot.elapsed += remaining
			remaining = 0

			if slot.elapsed < 0 {
				break
			}

			if step.is_wait {
				if slot.elapsed >= step.duration {
					remaining = slot.elapsed - step.duration
					slot.active_step += 1
					if slot.active_step >= slot.step_count {
						slot.finished = true
					} else {
						next := &slot.steps[slot.active_step]
						if next.use_current {
							next.from = slot.current
						}
						slot.elapsed = -next.delay
						slot.cycles_done = 0
						slot.ping_back = false
					}
				}
				continue
			}

			if step.duration <= 0 {
				slot.current = step.to
				remaining = slot.elapsed
				slot.active_step += 1
				if slot.active_step >= slot.step_count {
					slot.finished = true
				} else {
					next := &slot.steps[slot.active_step]
					if next.use_current {
						next.from = slot.current
					}
					slot.elapsed = -next.delay
					slot.cycles_done = 0
					slot.ping_back = false
				}
				continue
			}

			step_done := false
			for slot.elapsed >= step.duration {
				slot.cycles_done += 1
				switch step.loop_mode {
				case .Once:
					remaining = slot.elapsed - step.duration
					slot.current = step.to
					step_done = true
				case .Loop:
					if step.repeat_count > 0 && slot.cycles_done >= step.repeat_count {
						remaining = slot.elapsed - step.duration
						slot.current = step.to
						step_done = true
					} else {
						slot.elapsed -= step.duration
					}
				case .Ping_Pong:
					if step.repeat_count > 0 && slot.cycles_done >= step.repeat_count {
						remaining = slot.elapsed - step.duration
						slot.current = step.from if slot.ping_back else step.to
						step_done = true
					} else {
						slot.elapsed -= step.duration
						slot.ping_back = !slot.ping_back
					}
				}
				if step_done {
					break
				}
			}

			if step_done {
				slot.active_step += 1
				if slot.active_step >= slot.step_count {
					slot.finished = true
				} else {
					next := &slot.steps[slot.active_step]
					if next.use_current {
						next.from = slot.current
					}
					slot.elapsed = -next.delay
					slot.cycles_done = 0
					slot.ping_back = false
				}
			} else {
				u := clamp(slot.elapsed / step.duration, f32(0), f32(1))
				if slot.ping_back {
					u = 1.0 - u
				}
				slot.current = tween_interpolate_value(step.from, step.to, tween_eval_ease(step.ease_kind, u))
			}
		}

		if slot.finished && slot.auto_remove {
			slot.alive = false
			slot.generation += 1
			if slot.generation == 0 {
				slot.generation = 1
			}
		}
	}
}

// Read the current f32 value of handle in group. Returns (0, false) if invalid or wrong type.
tween_get_f32 :: proc(group: ^Tween_Group, handle: Tween_Handle) -> (f32, bool) {
	slot := tween_resolve_slot(group, handle)
	if slot == nil || slot.kind != .F32 {
		return 0, false
	}
	v, ok := slot.current.(f32)
	return v, ok
}

// Read the current Vec2 value of handle in group. Returns ({0, 0}, false) if invalid or wrong type.
tween_get_vec2 :: proc(group: ^Tween_Group, handle: Tween_Handle) -> (Vec2, bool) {
	slot := tween_resolve_slot(group, handle)
	if slot == nil || slot.kind != .Vec2 {
		return {}, false
	}
	v, ok := slot.current.(Vec2)
	return v, ok
}

// Read the current Color value of handle in group. Returns ({}, false) if invalid or wrong type.
tween_get_color :: proc(group: ^Tween_Group, handle: Tween_Handle) -> (Color, bool) {
	slot := tween_resolve_slot(group, handle)
	if slot == nil || slot.kind != .Color {
		return {}, false
	}
	v, ok := slot.current.(Color)
	return v, ok
}

// Read the current Rect value of handle in group. Returns ({}, false) if invalid or wrong type.
tween_get_rect :: proc(group: ^Tween_Group, handle: Tween_Handle) -> (Rect, bool) {
	slot := tween_resolve_slot(group, handle)
	if slot == nil || slot.kind != .Rect {
		return {}, false
	}
	v, ok := slot.current.(Rect)
	return v, ok
}

// Return whether handle is alive and still animating (not finished) inside group.
tween_is_active :: proc(group: ^Tween_Group, handle: Tween_Handle) -> bool {
	slot := tween_resolve_slot(group, handle)
	return slot != nil && !slot.finished
}

// Return whether handle has finished (or been removed/invalidated).
tween_is_finished :: proc(group: ^Tween_Group, handle: Tween_Handle) -> bool {
	slot := tween_resolve_slot(group, handle)
	return slot == nil || slot.finished
}

// Pause or resume a single managed tween or sequence in group.
tween_set_paused :: proc(group: ^Tween_Group, handle: Tween_Handle, paused: bool) {
	if slot := tween_resolve_slot(group, handle); slot != nil {
		slot.paused = paused
	}
}

// Cancel and free handle inside group, invalidating the handle immediately.
tween_cancel :: proc(group: ^Tween_Group, handle: Tween_Handle) {
	if slot := tween_resolve_slot(group, handle); slot != nil {
		slot.alive = false
		slot.generation += 1
		if slot.generation == 0 {
			slot.generation = 1
		}
	}
}

// Cancel all tweens in group associated with owner Entity_Id (safe to call on entity despawn).
tween_cancel_owner :: proc(group: ^Tween_Group, owner: Entity_Id) {
	if group == nil || !entity_id_valid(owner) {
		return
	}
	for &slot in group.slots {
		if slot.alive && slot.owner == owner {
			slot.alive = false
			slot.generation += 1
			if slot.generation == 0 {
				slot.generation = 1
			}
		}
	}
}
