package framework

import "core:c"
import "core:fmt"
import "core:mem"
import "core:os"
import "core:slice"
import "core:strings"
import sdl "vendor:sdl3"

MAX_AUDIO_VOICES :: 32

// Generational handle identifying a loaded WAV sound buffer owned by Host.
Sound_Handle :: struct {
	index:      u32,
	generation: u32,
}

// Generational handle identifying an active or paused voice in the bounded voice pool.
Voice_Handle :: struct {
	index:      u32,
	generation: u32,
}

Audio_Group :: enum {
	SFX,
	Music,
	UI,
}

Sound_Load_Desc :: struct {
	scope: Asset_Scope, // Defaults to .Application.
}

Sound_Info :: struct {
	sample_rate:      int,
	channels:         int,
	duration_seconds: f32,
	byte_size:        int,
	scope:            Asset_Scope,
}

Audio_Stats :: struct {
	backend_active: bool,
	sounds_loaded:  int,
	active_voices:  int,
	paused_voices:  int,
	voice_capacity: int,
}

Sound_Slot :: struct {
	pcm:         []u8,
	spec:        sdl.AudioSpec,
	duration_ns: u64,
	scope:       Asset_Scope,
	generation:  u32,
	alive:       bool,
}

Voice_Slot :: struct {
	stream:       ^sdl.AudioStream,
	sound:        Sound_Handle,
	scope:        Asset_Scope,
	group:        Audio_Group,
	volume:       f32,
	pitch:        f32,
	loop:         bool,
	active:       bool,
	paused:       bool,
	start_ns:     u64,
	end_ns:       u64,
	remaining_ns: u64,
	play_order:   u64,
	generation:   u32,
}

Audio_Store :: struct {
	allocator:         mem.Allocator,
	sdl_audio_inited:  bool,
	device_available:  bool,
	device:            sdl.AudioDeviceID,
	device_spec:       sdl.AudioSpec,
	device_name:       string,
	master_volume:     f32,
	group_volumes:     [Audio_Group]f32,
	sounds:            [dynamic]Sound_Slot,
	sound_free:        [dynamic]u32,
	voices:            [MAX_AUDIO_VOICES]Voice_Slot,
	next_play_order:   u64,
}

// Initialize the Host audio store and pre-allocate the bounded SDL_AudioStream voice pool.
// When disable_device is true or no audio playback device is available, degrades cleanly
// to a silent no-op backend with a clear diagnostic message.
audio_store_init :: proc(store: ^Audio_Store, disable_device: bool, allocator: mem.Allocator) {
	store^ = {}
	store.allocator = allocator
	store.sounds.allocator = allocator
	store.sound_free.allocator = allocator
	store.master_volume = 1.0
	for g in Audio_Group {
		store.group_volumes[g] = 1.0
	}

	if disable_device {
		store.device_name = strings.clone("silent (disabled)", allocator)
		fmt.println("MonOdin audio: silent no-op backend active (audio output disabled).")
		return
	}

	if !sdl.InitSubSystem({.AUDIO}) {
		store.device_name = strings.clone("silent (no audio subsystem)", allocator)
		fmt.eprintf("MonOdin audio: audio subsystem unavailable (%s); continuing silently.\n", sdl.GetError())
		return
	}
	store.sdl_audio_inited = true

	desired := sdl.AudioSpec{
		format   = .F32,
		channels = 2,
		freq     = 48000,
	}
	dev := sdl.OpenAudioDevice(sdl.AUDIO_DEVICE_DEFAULT_PLAYBACK, &desired)
	if dev == 0 {
		store.device_name = strings.clone("silent (no output device)", allocator)
		fmt.eprintf("MonOdin audio: no playback device available (%s); continuing silently.\n", sdl.GetError())
		return
	}

	actual := desired
	_ = sdl.GetAudioDeviceFormat(dev, &actual, nil)
	if actual.freq <= 0 || actual.channels <= 0 {
		actual = desired
	}

	store.device = dev
	store.device_spec = actual
	raw_name := sdl.GetAudioDeviceName(dev)
	if raw_name != nil && len(string(raw_name)) > 0 {
		store.device_name = strings.clone(string(raw_name), allocator)
	} else {
		store.device_name = strings.clone("default playback", allocator)
	}

	created := 0
	for i in 0 ..< MAX_AUDIO_VOICES {
		stream := sdl.CreateAudioStream(&store.device_spec, &store.device_spec)
		if stream == nil {
			fmt.eprintf("MonOdin audio: could not create voice stream %d (%s).\n", i, sdl.GetError())
			break
		}
		if !sdl.BindAudioStream(dev, stream) {
			fmt.eprintf("MonOdin audio: could not bind voice stream %d (%s).\n", i, sdl.GetError())
			sdl.DestroyAudioStream(stream)
			break
		}
		store.voices[i].stream = stream
		created += 1
	}

	if created == 0 {
		sdl.CloseAudioDevice(dev)
		store.device = 0
		delete(store.device_name, allocator)
		store.device_name = strings.clone("silent (stream init failed)", allocator)
		fmt.eprintln("MonOdin audio: failed to allocate playback streams; continuing silently.")
		return
	}

	store.device_available = true
}

// Stop all active voices, destroy all SDL_AudioStream instances, close the playback device,
// and release all decoded PCM sound buffers owned by store.
audio_store_destroy :: proc(store: ^Audio_Store) {
	when ODIN_DEBUG {
		leaked_sounds := 0
		for s in store.sounds {
			if s.alive {
				leaked_sounds += 1
			}
		}
		if leaked_sounds > 0 {
			fmt.eprintf("Audio_Store shutdown cleaned up %d unreleased sound(s).\n", leaked_sounds)
		}
	}

	for &voice in store.voices {
		if voice.stream != nil {
			sdl.UnbindAudioStream(voice.stream)
			_ = sdl.ClearAudioStream(voice.stream)
			sdl.DestroyAudioStream(voice.stream)
			voice.stream = nil
		}
		voice.active = false
		voice.paused = false
	}

	if store.device != 0 {
		sdl.CloseAudioDevice(store.device)
		store.device = 0
	}

	if store.sdl_audio_inited {
		sdl.QuitSubSystem({.AUDIO})
		store.sdl_audio_inited = false
	}

	for &slot in store.sounds {
		if len(slot.pcm) > 0 {
			delete(slot.pcm, store.allocator)
			slot.pcm = nil
		}
	}

	delete(store.device_name, store.allocator)
	delete(store.sound_free)
	delete(store.sounds)
	store^ = {}
}

// Compute the effective SDL stream gain for voice from master, group, and voice volume.
audio_voice_effective_gain :: proc(store: ^Audio_Store, voice: Voice_Slot) -> f32 {
	gain := store.master_volume * store.group_volumes[voice.group] * voice.volume
	return clamp(gain, 0.0, 4.0)
}

// Stop and clear a single voice slot safely, invalidating its previous Voice_Handle.
audio_stop_voice_slot :: proc(voice: ^Voice_Slot) {
	if voice.stream != nil {
		sdl.UnbindAudioStream(voice.stream)
		_ = sdl.ClearAudioStream(voice.stream)
	}
	voice.active = false
	voice.paused = false
	voice.loop = false
	voice.sound = {}
	voice.remaining_ns = 0
	voice.generation += 1
	if voice.generation == 0 {
		voice.generation = 1
	}
}

// Resolve a Sound_Handle to its live Sound_Slot, or nil if invalid or destroyed.
audio_resolve_sound :: proc(store: ^Audio_Store, handle: Sound_Handle) -> ^Sound_Slot {
	if handle.generation == 0 || int(handle.index) >= len(store.sounds) {
		return nil
	}
	slot := &store.sounds[handle.index]
	if !slot.alive || slot.generation != handle.generation {
		return nil
	}
	return slot
}

// Resolve a Voice_Handle to its live Voice_Slot, or nil if invalid or finished.
audio_resolve_voice :: proc(store: ^Audio_Store, handle: Voice_Handle) -> ^Voice_Slot {
	if handle.generation == 0 || int(handle.index) >= MAX_AUDIO_VOICES {
		return nil
	}
	voice := &store.voices[handle.index]
	if !voice.active || voice.generation != handle.generation {
		return nil
	}
	return voice
}

// Advance looping voices and reap finished one-shot voices. Called once per outer frame
// and before allocating a new voice so finished slots are reclaimed promptly.
audio_store_update :: proc(store: ^Audio_Store, now_ns: u64) {
	for &voice in store.voices {
		if !voice.active || voice.paused {
			continue
		}

		if voice.loop {
			slot := audio_resolve_sound(store, voice.sound)
			if slot == nil || len(slot.pcm) == 0 {
				audio_stop_voice_slot(&voice)
				continue
			}

			if store.device_available && voice.stream != nil {
				queued := int(sdl.GetAudioStreamQueued(voice.stream))
				if queued < len(slot.pcm) / 2 {
					_ = sdl.PutAudioStreamData(voice.stream, raw_data(slot.pcm), c.int(len(slot.pcm)))
				}
			} else if now_ns >= voice.end_ns {
				dur := max(slot.duration_ns, u64(1_000_000))
				voice.end_ns = now_ns + dur
			}
			continue
		}

		finished := false
		if store.device_available && voice.stream != nil {
			queued := sdl.GetAudioStreamQueued(voice.stream)
			avail := sdl.GetAudioStreamAvailable(voice.stream)
			finished = queued <= 0 && avail <= 0
		} else {
			finished = now_ns >= voice.end_ns
		}

		if finished {
			audio_stop_voice_slot(&voice)
		}
	}
}

// Stop all voices playing .World-scoped sounds and release all .World-scoped sound buffers.
// Called automatically by release_world_assets(host) before world memory resets.
audio_release_world_sounds :: proc(store: ^Audio_Store) {
	for &voice in store.voices {
		if voice.active && voice.scope == .World {
			audio_stop_voice_slot(&voice)
		}
	}

	for &slot, idx in store.sounds {
		if !slot.alive || slot.scope != .World {
			continue
		}
		if len(slot.pcm) > 0 {
			delete(slot.pcm, store.allocator)
			slot.pcm = nil
		}
		slot.alive = false
		slot.generation += 1
		if slot.generation == 0 {
			slot.generation = 1
		}
		append(&store.sound_free, u32(idx))
	}
}

// Collect live audio backend and voice-pool counts for diagnostics.
audio_store_stats :: proc(store: ^Audio_Store) -> Audio_Stats {
	stats := Audio_Stats{
		backend_active = store.device_available,
		voice_capacity = MAX_AUDIO_VOICES,
	}

	for s in store.sounds {
		if s.alive {
			stats.sounds_loaded += 1
		}
	}
	for v in store.voices {
		if v.active {
			stats.active_voices += 1
			if v.paused {
				stats.paused_voices += 1
			}
		}
	}

	return stats
}

// Return whether host currently has a live audio playback device open (false in silent mode).
audio_device_available :: proc(host: ^Host) -> bool {
	return host.audio.device_available
}

// Return the active audio output device name (or a diagnostic label when in silent mode).
audio_device_name :: proc(host: ^Host) -> string {
	return host.audio.device_name
}

// Load a WAV file from disk into a Host-owned sound buffer and return its Sound_Handle.
// Works in both live playback and silent fallback modes. Returns false on I/O or decode failure.
load_sound :: proc(
	host: ^Host,
	path: string,
	desc: Sound_Load_Desc = {},
) -> (
	Sound_Handle,
	bool,
) {
	data, err := os.read_entire_file(path, context.temp_allocator)
	if err != nil {
		fmt.eprintf("Could not read WAV file '%s': %v\n", path, err)
		return {}, false
	}
	if len(data) == 0 {
		fmt.eprintf("WAV file '%s' is empty.\n", path)
		return {}, false
	}

	io := sdl.IOFromConstMem(raw_data(data), len(data))
	if io == nil {
		_ = sdl_check(false, "Open WAV memory stream")
		return {}, false
	}

	spec: sdl.AudioSpec
	wav_buf: [^]sdl.Uint8
	wav_len: sdl.Uint32
	if !sdl.LoadWAV_IO(io, true, &spec, &wav_buf, &wav_len) {
		fmt.eprintf("Could not decode WAV '%s': %s\n", path, sdl.GetError())
		return {}, false
	}
	defer sdl.free(wav_buf)

	if wav_len == 0 || spec.freq <= 0 || spec.channels <= 0 {
		fmt.eprintf("WAV '%s' has invalid audio format (%d Hz, %d ch, %d bytes).\n", path, spec.freq, spec.channels, wav_len)
		return {}, false
	}

	pcm, clone_err := slice.clone(wav_buf[:wav_len], host.audio.allocator)
	if clone_err != nil {
		fmt.eprintf("Could not allocate PCM buffer for '%s': %v\n", path, clone_err)
		return {}, false
	}

	frame_bytes := max(int(sdl.AUDIO_FRAMESIZE(spec)), 1)
	sample_frames := u64(wav_len) / u64(frame_bytes)
	duration_ns := (sample_frames * 1_000_000_000) / u64(spec.freq)

	store := &host.audio
	slot_idx: u32
	gen: u32 = 1
	if len(store.sound_free) > 0 {
		slot_idx = pop(&store.sound_free)
		gen = store.sounds[slot_idx].generation
		if gen == 0 {
			gen = 1
		}
	} else {
		slot_idx = u32(len(store.sounds))
		append(&store.sounds, Sound_Slot{generation = 1})
	}

	store.sounds[slot_idx] = Sound_Slot{
		pcm         = pcm,
		spec        = spec,
		duration_ns = duration_ns,
		scope       = desc.scope,
		generation  = gen,
		alive       = true,
	}

	return {index = slot_idx, generation = gen}, true
}

// Destroy a loaded WAV sound buffer, stopping any voices currently playing it.
// Returns false if handle is invalid or already destroyed.
destroy_sound :: proc(host: ^Host, handle: Sound_Handle) -> bool {
	store := &host.audio
	slot := audio_resolve_sound(store, handle)
	if slot == nil {
		return false
	}

	for &voice in store.voices {
		if voice.active && voice.sound == handle {
			audio_stop_voice_slot(&voice)
		}
	}

	if len(slot.pcm) > 0 {
		delete(slot.pcm, store.allocator)
		slot.pcm = nil
	}
	slot.alive = false
	slot.generation += 1
	if slot.generation == 0 {
		slot.generation = 1
	}
	append(&store.sound_free, handle.index)
	return true
}

// Return whether handle refers to a currently live sound buffer on host.
sound_valid :: proc(host: ^Host, handle: Sound_Handle) -> bool {
	return audio_resolve_sound(&host.audio, handle) != nil
}

// Query format, duration, and ownership metadata for a live sound handle.
sound_info :: proc(host: ^Host, handle: Sound_Handle) -> (Sound_Info, bool) {
	slot := audio_resolve_sound(&host.audio, handle)
	if slot == nil {
		return {}, false
	}

	return {
		sample_rate      = int(slot.spec.freq),
		channels         = int(slot.spec.channels),
		duration_seconds = f32(f64(slot.duration_ns) / 1_000_000_000.0),
		byte_size        = len(slot.pcm),
		scope            = slot.scope,
	}, true
}

// Play a loaded sound on a pooled voice and return its generational Voice_Handle.
// Copies PCM into SDL's audio stream queue (zero shared buffer ownership). When all
// MAX_AUDIO_VOICES slots are busy, steals the oldest voice cleanly without allocating.
play_sound :: proc(
	host: ^Host,
	sound: Sound_Handle,
	group: Audio_Group = .SFX,
	volume: f32 = 1.0,
	pitch: f32 = 1.0,
	loop: bool = false,
) -> Voice_Handle {
	store := &host.audio
	slot := audio_resolve_sound(store, sound)
	if slot == nil {
		return {}
	}

	now_ns := platform_time()
	audio_store_update(store, now_ns)

	// Find a free voice slot, preferring slots with a valid stream when device_available.
	chosen := -1
	for i in 0 ..< MAX_AUDIO_VOICES {
		if store.device_available && store.voices[i].stream == nil {
			continue
		}
		if !store.voices[i].active {
			chosen = i
			break
		}
	}

	// Pool full: steal the oldest non-paused voice (or oldest overall if all are paused).
	if chosen < 0 {
		oldest_order := max(u64)
		for i in 0 ..< MAX_AUDIO_VOICES {
			if store.device_available && store.voices[i].stream == nil {
				continue
			}
			if !store.voices[i].paused && store.voices[i].play_order < oldest_order {
				oldest_order = store.voices[i].play_order
				chosen = i
			}
		}
		if chosen < 0 {
			oldest_order = max(u64)
			for i in 0 ..< MAX_AUDIO_VOICES {
				if store.device_available && store.voices[i].stream == nil {
					continue
				}
				if store.voices[i].play_order < oldest_order {
					oldest_order = store.voices[i].play_order
					chosen = i
				}
			}
		}
	}

	if chosen < 0 {
		return {}
	}

	voice := &store.voices[chosen]
	if voice.active {
		audio_stop_voice_slot(voice)
	}

	clamped_vol := clamp(volume, 0.0, 4.0)
	clamped_pitch := clamp(pitch, 0.25, 4.0)
	scaled_dur := u64(f64(slot.duration_ns) / f64(clamped_pitch))

	store.next_play_order += 1
	voice.generation += 1
	if voice.generation == 0 {
		voice.generation = 1
	}

	voice.sound = sound
	voice.scope = slot.scope
	voice.group = group
	voice.volume = clamped_vol
	voice.pitch = clamped_pitch
	voice.loop = loop
	voice.active = true
	voice.paused = false
	voice.start_ns = now_ns
	voice.end_ns = now_ns + max(scaled_dur, u64(1_000_000))
	voice.remaining_ns = 0
	voice.play_order = store.next_play_order

	if store.device_available && voice.stream != nil {
		_ = sdl.ClearAudioStream(voice.stream)
		_ = sdl.SetAudioStreamFormat(voice.stream, &slot.spec, &store.device_spec)
		_ = sdl.SetAudioStreamGain(voice.stream, audio_voice_effective_gain(store, voice^))
		_ = sdl.SetAudioStreamFrequencyRatio(voice.stream, clamped_pitch)
		_ = sdl.BindAudioStream(store.device, voice.stream)
		if !sdl.PutAudioStreamData(voice.stream, raw_data(slot.pcm), c.int(len(slot.pcm))) {
			fmt.eprintf("MonOdin audio: PutAudioStreamData failed: %s\n", sdl.GetError())
			audio_stop_voice_slot(voice)
			return {}
		}
		if !loop {
			_ = sdl.FlushAudioStream(voice.stream)
		}
	}

	return {index = u32(chosen), generation = voice.generation}
}

// Return whether handle refers to a currently active (playing or paused) voice.
voice_active :: proc(host: ^Host, handle: Voice_Handle) -> bool {
	audio_store_update(&host.audio, platform_time())
	return audio_resolve_voice(&host.audio, handle) != nil
}

// Return whether handle refers to a currently active voice that is paused.
voice_paused :: proc(host: ^Host, handle: Voice_Handle) -> bool {
	voice := audio_resolve_voice(&host.audio, handle)
	return voice != nil && voice.paused
}

// Stop and clear the voice identified by handle. Safe to call with stale handles.
stop_voice :: proc(host: ^Host, handle: Voice_Handle) -> bool {
	voice := audio_resolve_voice(&host.audio, handle)
	if voice == nil {
		return false
	}
	audio_stop_voice_slot(voice)
	return true
}

// Pause a single active voice without discarding its queued audio data.
pause_voice :: proc(host: ^Host, handle: Voice_Handle) -> bool {
	voice := audio_resolve_voice(&host.audio, handle)
	if voice == nil || voice.paused {
		return false
	}

	now_ns := platform_time()
	voice.remaining_ns = voice.end_ns - now_ns if voice.end_ns > now_ns else 0
	voice.paused = true
	if host.audio.device_available && voice.stream != nil {
		sdl.UnbindAudioStream(voice.stream)
	}
	return true
}

// Resume a paused voice from where it paused.
resume_voice :: proc(host: ^Host, handle: Voice_Handle) -> bool {
	voice := audio_resolve_voice(&host.audio, handle)
	if voice == nil || !voice.paused {
		return false
	}

	voice.paused = false
	voice.end_ns = platform_time() + voice.remaining_ns
	if host.audio.device_available && voice.stream != nil {
		_ = sdl.BindAudioStream(host.audio.device, voice.stream)
	}
	return true
}

// Refresh SDL stream gains on all active voices after master or group volume changes.
audio_refresh_gains :: proc(store: ^Audio_Store) {
	if !store.device_available {
		return
	}
	for &voice in store.voices {
		if voice.active && voice.stream != nil {
			_ = sdl.SetAudioStreamGain(voice.stream, audio_voice_effective_gain(store, voice))
		}
	}
}

// Set the master output volume multiplier (clamped to [0, 2]) across all audio groups.
set_master_volume :: proc(host: ^Host, volume: f32) {
	host.audio.master_volume = clamp(volume, 0.0, 2.0)
	audio_refresh_gains(&host.audio)
}

// Return the current master volume multiplier.
master_volume :: proc(host: ^Host) -> f32 {
	return host.audio.master_volume
}

// Set the volume multiplier (clamped to [0, 2]) for a specific Audio_Group (.SFX, .Music, .UI).
set_audio_group_volume :: proc(host: ^Host, group: Audio_Group, volume: f32) {
	host.audio.group_volumes[group] = clamp(volume, 0.0, 2.0)
	audio_refresh_gains(&host.audio)
}

// Return the current volume multiplier for group.
audio_group_volume :: proc(host: ^Host, group: Audio_Group) -> f32 {
	return host.audio.group_volumes[group]
}

// Stop all active voices belonging to group.
stop_audio_group :: proc(host: ^Host, group: Audio_Group) {
	for &voice in host.audio.voices {
		if voice.active && voice.group == group {
			audio_stop_voice_slot(&voice)
		}
	}
}

// Pause all active unpaused voices belonging to group.
pause_audio_group :: proc(host: ^Host, group: Audio_Group) {
	now_ns := platform_time()
	for &voice in host.audio.voices {
		if !voice.active || voice.paused || voice.group != group {
			continue
		}
		voice.remaining_ns = voice.end_ns - now_ns if voice.end_ns > now_ns else 0
		voice.paused = true
		if host.audio.device_available && voice.stream != nil {
			sdl.UnbindAudioStream(voice.stream)
		}
	}
}

// Resume all paused voices belonging to group.
resume_audio_group :: proc(host: ^Host, group: Audio_Group) {
	now_ns := platform_time()
	for &voice in host.audio.voices {
		if !voice.active || !voice.paused || voice.group != group {
			continue
		}
		voice.paused = false
		voice.end_ns = now_ns + voice.remaining_ns
		if host.audio.device_available && voice.stream != nil {
			_ = sdl.BindAudioStream(host.audio.device, voice.stream)
		}
	}
}

// Stop and clear every active voice across all audio groups.
stop_all_sounds :: proc(host: ^Host) {
	for &voice in host.audio.voices {
		if voice.active {
			audio_stop_voice_slot(&voice)
		}
	}
}

// Pause every active voice across all audio groups (useful when gameplay pauses).
pause_all_sounds :: proc(host: ^Host) {
	for g in Audio_Group {
		pause_audio_group(host, g)
	}
}

// Resume every paused voice across all audio groups.
resume_all_sounds :: proc(host: ^Host) {
	for g in Audio_Group {
		resume_audio_group(host, g)
	}
}
