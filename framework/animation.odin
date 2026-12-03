package framework

// Stable handle referencing a loaded sprite atlas owned by Host.
// Zero-valued Atlas_Handle{} is invalid.
Atlas_Handle :: struct {
	index:      u32,
	generation: u32,
}

// Stable handle referencing a named sprite region inside an Atlas_Handle.
// Survives compatible live atlas repacks when the region name remains present.
Region_Handle :: struct {
	atlas: Atlas_Handle,
	slot:  u32,
}

// Stable handle referencing a named animation clip inside an Atlas_Handle.
// Survives compatible live atlas reloads when the clip name remains present.
Clip_Handle :: struct {
	atlas: Atlas_Handle,
	slot:  u32,
}

// Single frame in an animation clip: stable region handle plus duration in seconds.
Animation_Frame :: struct {
	region:   Region_Handle,
	duration: f32, // Strictly positive duration in seconds.
}

// Events produced by one explicit advance_animation or advance_animation_frames step.
Animation_Event :: struct {
	frame_changed: bool, // True if frame_index changed during this step.
	frame_index:   int,  // Active frame index after stepping.
	completed:     bool, // Fires once when a non-looping clip ends, or when a looping clip wraps.
	loop_count:    int,  // Number of full wrap-arounds completed during this step (looping clips).
}

// Game-owned playback cursor for an animation clip. Advance explicitly in game.update.
Animation_Player :: struct {
	clip:        Clip_Handle,
	frame_index: int,
	elapsed:     f32,  // Accumulated seconds within the current frame.
	speed:       f32,  // Playback rate multiplier (<= 0 defaults to 1.0).
	playing:     bool,
	finished:    bool, // True once a non-looping clip completes; prevents duplicate completion events.
}

// Return whether handle carries a non-zero generation.
atlas_handle_valid :: proc(handle: Atlas_Handle) -> bool {
	return handle.generation != 0
}

// Return whether handle references a valid atlas handle.
region_handle_valid :: proc(handle: Region_Handle) -> bool {
	return handle.atlas.generation != 0
}

// Return whether handle references a valid atlas handle.
clip_handle_valid :: proc(handle: Clip_Handle) -> bool {
	return handle.atlas.generation != 0
}

// Create an Animation_Player starting at frame 0 of clip with playback active.
animation_play :: proc(clip: Clip_Handle, speed: f32 = 1) -> Animation_Player {
	return {
		clip        = clip,
		frame_index = 0,
		elapsed     = 0,
		speed       = speed,
		playing     = true,
		finished    = false,
	}
}

// Restart player from frame 0 while preserving its clip and speed.
animation_restart :: proc(player: ^Animation_Player) {
	player.frame_index = 0
	player.elapsed = 0
	player.playing = true
	player.finished = false
}

// Advance player across dt seconds using an explicit frame slice and looping policy.
// Handles multi-frame steps across arbitrary elapsed durations and fires completed
// strictly once for non-looping clips. Pure procedure usable without a window.
advance_animation_frames :: proc(
	player: ^Animation_Player,
	frames: []Animation_Frame,
	looping: bool,
	dt: f32,
) -> Animation_Event {
	if len(frames) == 0 {
		player.frame_index = 0
		return {}
	}

	if player.frame_index < 0 || player.frame_index >= len(frames) {
		player.frame_index = clamp(player.frame_index, 0, len(frames) - 1)
	}

	event := Animation_Event{frame_index = player.frame_index}
	if !player.playing || player.finished || dt <= 0 {
		return event
	}

	speed := player.speed if player.speed > 0 else 1.0
	player.elapsed += dt * speed

	// Guard against pathological tiny/zero durations with a generous step cap.
	MAX_ADVANCE_STEPS :: 1024
	for _ in 0 ..< MAX_ADVANCE_STEPS {
		duration := frames[player.frame_index].duration
		if duration <= 0 || player.elapsed < duration {
			break
		}

		player.elapsed -= duration
		if player.frame_index + 1 < len(frames) {
			player.frame_index += 1
			event.frame_changed = true
		} else if looping {
			player.frame_index = 0
			event.frame_changed = true
			event.loop_count += 1
			event.completed = true
		} else {
			player.frame_index = len(frames) - 1
			player.elapsed = 0
			player.playing = false
			player.finished = true
			event.completed = true
			break
		}
	}

	event.frame_index = player.frame_index
	return event
}
