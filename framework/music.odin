package framework

import "core:c"
import "core:encoding/endian"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"
import stb_vorbis "vendor:stb/vorbis"

MUSIC_DECK_COUNT :: 2
MUSIC_CHUNK_FRAMES :: 4096
MUSIC_TARGET_BUFFER_SECONDS :: f32(0.35)
MUSIC_MAX_CHUNKS_PER_UPDATE :: 4

// Audio codec used by a streaming music track.
Music_Codec :: enum {
	None,
	Ogg_Vorbis,
	Wav_Stream,
}

// Playback state of the streaming music player.
Music_State :: enum {
	Stopped,
	Playing,
	Paused,
}

// Snapshot describing the currently active (primary) streaming music track.
Music_Info :: struct {
	state:            Music_State,
	codec:            Music_Codec,
	path:             string,
	sample_rate:      int,
	channels:         int,
	position_seconds: f32,
	duration_seconds: f32,
	volume:           f32,
	fade_gain:        f32,
	duck_multiplier:  f32,
	loop:             bool,
	fading_out:       bool,
	crossfading:      bool,
}

// Internal streaming deck holding either an OGG Vorbis decoder or a chunked WAV file reader
// feeding a dedicated SDL_AudioStream. Two decks enable gapless crossfades.
Music_Deck :: struct {
	active:         bool,
	paused:         bool,
	loop:           bool,
	fading_out:     bool,
	codec:          Music_Codec,
	path:           string,
	stream:         ^sdl.AudioStream,
	spec:           sdl.AudioSpec,
	sample_rate:    int,
	channels:       int,
	total_frames:   u64,
	cursor_frames:  u64,
	eof_reached:    bool,
	volume:         f32, // Track-level volume multiplier.
	fade_gain:      f32, // Current envelope gain in [0..1].
	fade_target:    f32, // Target envelope gain (1 for fade-in, 0 for fade-out).
	fade_rate:      f32, // Envelope ramp speed in gain/sec (0 = instant).

	// OGG Vorbis decoder state.
	vorbis:         ^stb_vorbis.vorbis,

	// Chunked WAV file streaming state.
	wav_file:       ^os.File,
	wav_data_start: i64,
	wav_data_bytes: i64,
	wav_pos_bytes:  i64,
	wav_frame_sz:   int,
	wav_is_24bit:   bool,
}

// Host-owned streaming music subsystem embedded inside Audio_Store.
Music_Store :: struct {
	decks:        [MUSIC_DECK_COUNT]Music_Deck,
	primary:      int, // Index (0 or 1) of the primary active music deck.
	duck_current: f32, // Current music ducking multiplier (default 1.0).
	duck_target:  f32, // Target music ducking multiplier.
	duck_rate:    f32, // Ramp speed in gain/sec (0 = instant).
	last_time_ns: u64,
}

// Initialize music streaming state to neutral defaults (1.0 ducking, no open files).
music_store_init :: proc(music: ^Music_Store) {
	music^ = {
		primary      = 0,
		duck_current = 1.0,
		duck_target  = 1.0,
		duck_rate    = 0.0,
	}
}

// Close one music deck, freeing its decoder/file handle, cloned path, and SDL_AudioStream.
music_deck_close :: proc(store: ^Audio_Store, deck: ^Music_Deck) {
	if deck.stream != nil {
		sdl.UnbindAudioStream(deck.stream)
		_ = sdl.ClearAudioStream(deck.stream)
		sdl.DestroyAudioStream(deck.stream)
		deck.stream = nil
	}
	if deck.vorbis != nil {
		stb_vorbis.close(deck.vorbis)
		deck.vorbis = nil
	}
	if deck.wav_file != nil {
		_ = os.close(deck.wav_file)
		deck.wav_file = nil
	}
	if len(deck.path) > 0 {
		delete(deck.path, store.allocator)
		deck.path = ""
	}
	deck^ = {}
}

// Close all music decks cleanly during Audio_Store shutdown.
music_store_destroy :: proc(store: ^Audio_Store) {
	for &deck in store.music.decks {
		music_deck_close(store, &deck)
	}
	store.music = {}
}

// Compute effective SDL gain for a music deck from master, Music group, track volume, fade, and ducking.
music_deck_effective_gain :: proc(store: ^Audio_Store, deck: Music_Deck) -> f32 {
	gain := store.master_volume * store.group_volumes[.Music] * deck.volume * deck.fade_gain * store.music.duck_current
	return clamp(gain, 0.0, 4.0)
}

// Apply current effective gain to every active music deck's SDL_AudioStream.
music_refresh_gains :: proc(store: ^Audio_Store) {
	if !store.device_available {
		return
	}
	for &deck in store.music.decks {
		if deck.active && deck.stream != nil {
			_ = sdl.SetAudioStreamGain(deck.stream, music_deck_effective_gain(store, deck))
		}
	}
}

// Detect whether path contains an OGG Vorbis ("OggS") or WAV ("RIFF"..."WAVE") header.
music_detect_codec :: proc(path: string) -> Music_Codec {
	f, err := os.open(path)
	if err != nil {
		return .None
	}
	defer _ = os.close(f)

	hdr: [12]u8
	n, r_err := os.read(f, hdr[:])
	if r_err != nil || n < 4 {
		return .None
	}
	if hdr[0] == 'O' && hdr[1] == 'g' && hdr[2] == 'g' && hdr[3] == 'S' {
		return .Ogg_Vorbis
	}
	if n >= 12 &&
	   hdr[0] == 'R' && hdr[1] == 'I' && hdr[2] == 'F' && hdr[3] == 'F' &&
	   hdr[8] == 'W' && hdr[9] == 'A' && hdr[10] == 'V' && hdr[11] == 'E' {
		return .Wav_Stream
	}
	return .None
}

// Open a WAV file for chunked disk streaming by parsing RIFF/WAVE fmt and data chunks.
music_open_wav_stream :: proc(path: string, deck: ^Music_Deck) -> bool {
	f, err := os.open(path)
	if err != nil {
		fmt.eprintf("Could not open WAV music file '%s': %v\n", path, err)
		return false
	}

	riff: [12]u8
	n, r_err := os.read(f, riff[:])
	if r_err != nil || n < 12 ||
	   riff[0] != 'R' || riff[1] != 'I' || riff[2] != 'F' || riff[3] != 'F' ||
	   riff[8] != 'W' || riff[9] != 'A' || riff[10] != 'V' || riff[11] != 'E' {
		_ = os.close(f)
		fmt.eprintf("Invalid RIFF/WAVE header in '%s'.\n", path)
		return false
	}

	has_fmt := false
	has_data := false
	audio_fmt: u16
	channels: u16
	sample_rate: u32
	block_align: u16
	bits_per_sample: u16
	data_start: i64
	data_bytes: i64

	pos := i64(12)
	for {
		ch_hdr: [8]u8
		cn, c_err := os.read(f, ch_hdr[:])
		if c_err != nil || cn < 8 {
			break
		}
		pos += 8
		chunk_sz := i64(endian.unchecked_get_u32le(ch_hdr[4:8]))
		tag := string(ch_hdr[0:4])

		if tag == "fmt " {
			if chunk_sz < 16 {
				_ = os.close(f)
				fmt.eprintf("Truncated WAV fmt chunk in '%s'.\n", path)
				return false
			}
			fmt_buf: [16]u8
			fn, f_err := os.read(f, fmt_buf[:])
			if f_err != nil || fn < 16 {
				_ = os.close(f)
				return false
			}
			audio_fmt = endian.unchecked_get_u16le(fmt_buf[0:2])
			channels = endian.unchecked_get_u16le(fmt_buf[2:4])
			sample_rate = endian.unchecked_get_u32le(fmt_buf[4:8])
			block_align = endian.unchecked_get_u16le(fmt_buf[12:14])
			bits_per_sample = endian.unchecked_get_u16le(fmt_buf[14:16])
			has_fmt = true
			if chunk_sz > 16 {
				_, _ = os.seek(f, pos + chunk_sz, .Start)
			}
		} else if tag == "data" {
			data_start = pos
			data_bytes = chunk_sz
			has_data = true
			break
		} else {
			_, _ = os.seek(f, pos + chunk_sz, .Start)
		}

		pos += chunk_sz
		if (chunk_sz & 1) != 0 {
			pos += 1
			_, _ = os.seek(f, pos, .Start)
		}
	}

	if !has_fmt || !has_data || channels == 0 || sample_rate == 0 || block_align == 0 || data_bytes <= 0 {
		_ = os.close(f)
		fmt.eprintf("WAV music '%s' missing valid fmt/data chunks.\n", path)
		return false
	}

	sdl_fmt: sdl.AudioFormat
	is_24bit := false
	if audio_fmt == 1 {
		switch bits_per_sample {
		case 8:
			sdl_fmt = .U8
		case 16:
			sdl_fmt = .S16
		case 24:
			sdl_fmt = .S32
			is_24bit = true
		case 32:
			sdl_fmt = .S32
		case:
			_ = os.close(f)
			fmt.eprintf("Unsupported WAV PCM bit depth %d in '%s'.\n", bits_per_sample, path)
			return false
		}
	} else if audio_fmt == 3 && bits_per_sample == 32 {
		sdl_fmt = .F32
	} else {
		_ = os.close(f)
		fmt.eprintf("Unsupported WAV format tag %d (%d-bit) in '%s'.\n", audio_fmt, bits_per_sample, path)
		return false
	}

	_, _ = os.seek(f, data_start, .Start)
	deck.codec = .Wav_Stream
	deck.wav_file = f
	deck.wav_data_start = data_start
	deck.wav_data_bytes = data_bytes
	deck.wav_pos_bytes = 0
	deck.wav_frame_sz = int(block_align)
	deck.wav_is_24bit = is_24bit
	deck.sample_rate = int(sample_rate)
	deck.channels = int(channels)
	deck.total_frames = u64(data_bytes / i64(block_align))
	deck.spec = {
		format   = sdl_fmt,
		channels = c.int(channels),
		freq     = c.int(sample_rate),
	}
	return true
}

// Open an OGG Vorbis file for chunked disk streaming via vendor:stb/vorbis.
music_open_ogg_stream :: proc(path: string, deck: ^Music_Deck) -> bool {
	cpath := strings.clone_to_cstring(path, context.temp_allocator)
	v_err: stb_vorbis.Error
	v := stb_vorbis.open_filename(cpath, &v_err, nil)
	if v == nil {
		fmt.eprintf("Could not open OGG Vorbis music '%s' (stb_vorbis error %v).\n", path, v_err)
		return false
	}

	info := stb_vorbis.get_info(v)
	if info.channels <= 0 || info.sample_rate == 0 {
		stb_vorbis.close(v)
		fmt.eprintf("Invalid OGG Vorbis stream parameters in '%s'.\n", path)
		return false
	}

	total := stb_vorbis.stream_length_in_samples(v)
	deck.codec = .Ogg_Vorbis
	deck.vorbis = v
	deck.sample_rate = int(info.sample_rate)
	deck.channels = int(info.channels)
	deck.total_frames = u64(total)
	deck.spec = {
		format   = .S16,
		channels = info.channels,
		freq     = c.int(info.sample_rate),
	}
	return true
}

// Seek a deck's underlying OGG or WAV decoder to target_frame and clear any stale queued PCM.
music_deck_seek_frame :: proc(deck: ^Music_Deck, target_frame: u64) -> bool {
	clamped := target_frame
	if deck.total_frames > 0 && clamped >= deck.total_frames {
		clamped = deck.total_frames - 1
	}

	switch deck.codec {
	case .Ogg_Vorbis:
		if deck.vorbis == nil {
			return false
		}
		if clamped == 0 {
			_ = stb_vorbis.seek_start(deck.vorbis)
		} else if stb_vorbis.seek(deck.vorbis, c.uint(clamped)) == 0 {
			_ = stb_vorbis.seek_start(deck.vorbis)
			clamped = 0
		}
	case .Wav_Stream:
		if deck.wav_file == nil {
			return false
		}
		byte_off := i64(clamped) * i64(deck.wav_frame_sz)
		if byte_off > deck.wav_data_bytes {
			byte_off = deck.wav_data_bytes
		}
		if _, err := os.seek(deck.wav_file, deck.wav_data_start + byte_off, .Start); err != nil {
			return false
		}
		deck.wav_pos_bytes = byte_off
	case .None:
		return false
	}

	deck.cursor_frames = clamped
	deck.eof_reached = false
	if deck.stream != nil {
		_ = sdl.ClearAudioStream(deck.stream)
	}
	return true
}

// Decode and push one fixed chunk of PCM frames into deck.stream. Returns frames pushed (0 on EOF).
music_deck_pump_chunk :: proc(deck: ^Music_Deck) -> int {
	if deck.stream == nil || deck.eof_reached {
		return 0
	}

	switch deck.codec {
	case .Ogg_Vorbis:
		if deck.vorbis == nil {
			deck.eof_reached = true
			return 0
		}
		ch := max(deck.channels, 1)
		max_shorts := MUSIC_CHUNK_FRAMES * ch
		buf := make([]i16, max_shorts, context.temp_allocator)
		frames := int(stb_vorbis.get_samples_short_interleaved(
			deck.vorbis,
			c.int(ch),
			raw_data(buf),
			c.int(max_shorts),
		))
		if frames <= 0 {
			if deck.loop {
				_ = stb_vorbis.seek_start(deck.vorbis)
				deck.cursor_frames = 0
				frames = int(stb_vorbis.get_samples_short_interleaved(
					deck.vorbis,
					c.int(ch),
					raw_data(buf),
					c.int(max_shorts),
				))
			}
			if frames <= 0 {
				deck.eof_reached = true
				return 0
			}
		}

		byte_len := frames * ch * size_of(i16)
		_ = sdl.PutAudioStreamData(deck.stream, raw_data(buf), c.int(byte_len))
		deck.cursor_frames += u64(frames)
		if deck.total_frames > 0 && deck.cursor_frames > deck.total_frames {
			deck.cursor_frames %= deck.total_frames
		}
		return frames

	case .Wav_Stream:
		if deck.wav_file == nil {
			deck.eof_reached = true
			return 0
		}
		remaining := deck.wav_data_bytes - deck.wav_pos_bytes
		if remaining <= 0 {
			if deck.loop {
				_, _ = os.seek(deck.wav_file, deck.wav_data_start, .Start)
				deck.wav_pos_bytes = 0
				deck.cursor_frames = 0
				remaining = deck.wav_data_bytes
			} else {
				deck.eof_reached = true
				return 0
			}
		}

		want_bytes := min(remaining, i64(MUSIC_CHUNK_FRAMES * deck.wav_frame_sz))
		want_bytes -= want_bytes % i64(deck.wav_frame_sz)
		if want_bytes <= 0 {
			deck.eof_reached = true
			return 0
		}

		raw := make([]u8, int(want_bytes), context.temp_allocator)
		got, r_err := os.read(deck.wav_file, raw)
		if r_err != nil || got <= 0 {
			deck.eof_reached = true
			return 0
		}
		got -= got % deck.wav_frame_sz
		if got <= 0 {
			deck.eof_reached = true
			return 0
		}

		deck.wav_pos_bytes += i64(got)
		frames := got / deck.wav_frame_sz

		if deck.wav_is_24bit {
			sample_count := frames * deck.channels
			out32 := make([]i32, sample_count, context.temp_allocator)
			for i in 0 ..< sample_count {
				b0 := u32(raw[i * 3 + 0])
				b1 := u32(raw[i * 3 + 1])
				b2 := u32(raw[i * 3 + 2])
				v := i32((b0 << 8) | (b1 << 16) | (b2 << 24))
				out32[i] = v
			}
			_ = sdl.PutAudioStreamData(deck.stream, raw_data(out32), c.int(sample_count * size_of(i32)))
		} else {
			_ = sdl.PutAudioStreamData(deck.stream, raw_data(raw), c.int(got))
		}

		deck.cursor_frames += u64(frames)
		return frames

	case .None:
		deck.eof_reached = true
		return 0
	}
	return 0
}

// Compute approximate byte size of one second of decoded PCM in deck's SDL stream format.
music_deck_bytes_per_second :: proc(deck: Music_Deck) -> int {
	sample_bytes := 2
	#partial switch deck.spec.format {
	case .U8, .S8:
		sample_bytes = 1
	case .S16:
		sample_bytes = 2
	case .S32, .F32:
		sample_bytes = 4
	}
	return max(deck.sample_rate * deck.channels * sample_bytes, 1)
}

// Advance music fades, ducking ramp, chunked streaming refill, and silent virtual clocks.
// Called automatically once per outer frame from audio_store_update.
music_store_update :: proc(store: ^Audio_Store, now_ns: u64) {
	m := &store.music
	dt: f32 = 0
	if m.last_time_ns != 0 && now_ns > m.last_time_ns {
		dt = min(f32(f64(now_ns - m.last_time_ns) / 1e9), f32(0.1))
	}
	m.last_time_ns = now_ns

	// Ramp music ducking smoothly toward duck_target.
	duck_changed := false
	if m.duck_current != m.duck_target {
		if m.duck_rate <= 0 || dt <= 0 {
			m.duck_current = m.duck_target
		} else {
			step := m.duck_rate * dt
			if m.duck_current < m.duck_target {
				m.duck_current = min(m.duck_current + step, m.duck_target)
			} else {
				m.duck_current = max(m.duck_current - step, m.duck_target)
			}
		}
		duck_changed = true
	}

	for &deck in m.decks {
		if !deck.active {
			continue
		}

		// Update per-deck fade-in / fade-out envelope (even while paused? No, freeze while paused).
		gain_dirty := duck_changed
		if !deck.paused && deck.fade_gain != deck.fade_target {
			if deck.fade_rate <= 0 {
				deck.fade_gain = deck.fade_target
			} else if dt > 0 {
				step := deck.fade_rate * dt
				if deck.fade_gain < deck.fade_target {
					deck.fade_gain = min(deck.fade_gain + step, deck.fade_target)
				} else {
					deck.fade_gain = max(deck.fade_gain - step, deck.fade_target)
				}
			}
			gain_dirty = true
		}

		if deck.fading_out && deck.fade_gain <= 0.0001 {
			music_deck_close(store, &deck)
			continue
		}

		if gain_dirty && store.device_available && deck.stream != nil {
			_ = sdl.SetAudioStreamGain(deck.stream, music_deck_effective_gain(store, deck))
		}

		if deck.paused {
			continue
		}

		if store.device_available && deck.stream != nil {
			target_bytes := int(f32(music_deck_bytes_per_second(deck)) * MUSIC_TARGET_BUFFER_SECONDS)
			pumps := 0
			for !deck.eof_reached && pumps < MUSIC_MAX_CHUNKS_PER_UPDATE {
				queued := int(sdl.GetAudioStreamQueued(deck.stream))
				if queued >= target_bytes {
					break
				}
				if music_deck_pump_chunk(&deck) <= 0 {
					break
				}
				pumps += 1
			}

			if deck.eof_reached {
				queued := sdl.GetAudioStreamQueued(deck.stream)
				avail := sdl.GetAudioStreamAvailable(deck.stream)
				if queued <= 0 && avail <= 0 {
					music_deck_close(store, &deck)
				}
			}
		} else if dt > 0 && deck.sample_rate > 0 {
			// Headless / silent backend: advance virtual frame cursor accurately.
			deck.cursor_frames += u64(math.round(f64(dt) * f64(deck.sample_rate)))
			if deck.total_frames > 0 && deck.cursor_frames >= deck.total_frames {
				if deck.loop {
					deck.cursor_frames %= deck.total_frames
				} else {
					music_deck_close(store, &deck)
				}
			}
		}
	}
}

// Stream an OGG Vorbis (.ogg) or WAV (.wav) music track from disk in fixed chunks without
// decoding the full file into memory. When another music track is already playing and
// fade_seconds > 0, smoothly crossfades from the old track to the new track; otherwise
// replaces immediately. Respects Audio_Group.Music volume, master volume, and ducking.
play_music :: proc(
	host: ^Host,
	path: string,
	loop: bool = true,
	volume: f32 = 1.0,
	fade_seconds: f32 = 0.0,
	start_seconds: f32 = 0.0,
) -> bool {
	if host == nil || len(path) == 0 {
		return false
	}

	store := &host.audio
	codec := music_detect_codec(path)
	if codec == .None {
		fmt.eprintf("Unsupported or unreadable music file '%s' (expected .ogg Vorbis or .wav RIFF/WAVE).\n", path)
		return false
	}

	// Choose the target deck: if crossfading from an active primary deck, open on the alternate deck.
	old_idx := store.music.primary
	old_active := store.music.decks[old_idx].active
	crossfade := old_active && fade_seconds > 0
	new_idx := (1 - old_idx) if crossfade else old_idx

	// Close any previous occupant of new_idx cleanly before opening the new decoder.
	music_deck_close(store, &store.music.decks[new_idx])
	if !crossfade {
		music_deck_close(store, &store.music.decks[1 - new_idx])
	}

	deck := &store.music.decks[new_idx]
	opened := false
	switch codec {
	case .Ogg_Vorbis:
		opened = music_open_ogg_stream(path, deck)
	case .Wav_Stream:
		opened = music_open_wav_stream(path, deck)
	case .None:
	}
	if !opened {
		music_deck_close(store, deck)
		return false
	}

	deck.path = strings.clone(path, store.allocator)
	deck.loop = loop
	deck.volume = clamp(volume, 0.0, 4.0)
	deck.fading_out = false
	deck.paused = false
	deck.active = true

	if fade_seconds > 0 {
		deck.fade_gain = 0.0
		deck.fade_target = 1.0
		deck.fade_rate = 1.0 / fade_seconds
	} else {
		deck.fade_gain = 1.0
		deck.fade_target = 1.0
		deck.fade_rate = 0.0
	}

	if start_seconds > 0 && deck.sample_rate > 0 {
		_ = music_deck_seek_frame(deck, u64(f64(start_seconds) * f64(deck.sample_rate)))
	}

	if store.device_available {
		stream := sdl.CreateAudioStream(&deck.spec, &store.device_spec)
		if stream == nil {
			fmt.eprintf("MonOdin music: could not create SDL_AudioStream (%s).\n", sdl.GetError())
			music_deck_close(store, deck)
			return false
		}
		deck.stream = stream
		_ = sdl.SetAudioStreamGain(stream, music_deck_effective_gain(store, deck^))
		// Pre-buffer initial chunks so playback starts immediately with zero stutter.
		for _ in 0 ..< 2 {
			if music_deck_pump_chunk(deck) <= 0 {
				break
			}
		}
		if !sdl.BindAudioStream(store.device, stream) {
			fmt.eprintf("MonOdin music: could not bind SDL_AudioStream (%s).\n", sdl.GetError())
			music_deck_close(store, deck)
			return false
		}
	}

	// Start fading out the previous deck if crossfading.
	if crossfade {
		old_deck := &store.music.decks[old_idx]
		old_deck.fading_out = true
		old_deck.fade_target = 0.0
		old_deck.fade_rate = max(old_deck.fade_gain, f32(0.01)) / fade_seconds
	}

	store.music.primary = new_idx
	store.music.last_time_ns = platform_time()
	return true
}

// Stop streaming music immediately, or smoothly fade out over fade_out_seconds.
stop_music :: proc(host: ^Host, fade_out_seconds: f32 = 0.0) {
	if host == nil {
		return
	}
	store := &host.audio
	if fade_out_seconds <= 0 {
		for &deck in store.music.decks {
			music_deck_close(store, &deck)
		}
		return
	}

	for &deck in store.music.decks {
		if !deck.active {
			continue
		}
		deck.fading_out = true
		deck.paused = false
		deck.fade_target = 0.0
		deck.fade_rate = max(deck.fade_gain, f32(0.01)) / fade_out_seconds
		if store.device_available && deck.stream != nil {
			_ = sdl.BindAudioStream(store.device, deck.stream)
		}
	}
}

// Pause streaming music playback while preserving the current stream position.
pause_music :: proc(host: ^Host) {
	if host == nil {
		return
	}
	store := &host.audio
	for &deck in store.music.decks {
		if deck.active && !deck.paused {
			deck.paused = true
			if store.device_available && deck.stream != nil {
				sdl.UnbindAudioStream(deck.stream)
			}
		}
	}
}

// Resume paused streaming music from its saved stream position.
// If the active primary deck is currently fading out via stop_music, cancels the fade-out
// and smoothly fades it back up to full volume.
resume_music :: proc(host: ^Host) {
	if host == nil {
		return
	}
	store := &host.audio
	primary := store.music.primary
	for &deck, idx in store.music.decks {
		if !deck.active {
			continue
		}
		if idx == primary && deck.fading_out {
			deck.fading_out = false
			deck.fade_target = 1.0
			deck.fade_rate = max(deck.fade_rate, f32(1.0))
		}
		if deck.paused {
			deck.paused = false
			if store.device_available && deck.stream != nil {
				_ = sdl.BindAudioStream(store.device, deck.stream)
			}
		}
	}
	store.music.last_time_ns = platform_time()
}

// Seek the active primary music track to seconds from the beginning of the file.
// Returns false if no music track is active or seeking fails.
seek_music :: proc(host: ^Host, seconds: f32) -> bool {
	if host == nil {
		return false
	}
	store := &host.audio
	deck := &store.music.decks[store.music.primary]
	if !deck.active || deck.sample_rate <= 0 {
		return false
	}

	clamped_sec := max(seconds, f32(0))
	target_frame := u64(f64(clamped_sec) * f64(deck.sample_rate))
	if !music_deck_seek_frame(deck, target_frame) {
		return false
	}

	if store.device_available && deck.stream != nil {
		for _ in 0 ..< 2 {
			if music_deck_pump_chunk(deck) <= 0 {
				break
			}
		}
	}
	return true
}

// Set the track-level volume multiplier (clamped to [0, 4]) on the active primary music track.
set_music_volume :: proc(host: ^Host, volume: f32) {
	if host == nil {
		return
	}
	store := &host.audio
	deck := &store.music.decks[store.music.primary]
	if deck.active {
		deck.volume = clamp(volume, 0.0, 4.0)
		music_refresh_gains(store)
	}
}

// Return the active primary music track's volume multiplier (or 1.0 if stopped).
music_volume :: proc(host: ^Host) -> f32 {
	if host == nil {
		return 1.0
	}
	deck := host.audio.music.decks[host.audio.music.primary]
	return deck.volume if deck.active else 1.0
}

// Smoothly duck or restore streaming music gain (e.g., 0.35 during dialogue or pause menu,
// 1.0 for normal playback) over ramp_seconds without altering Audio_Group.Music volume.
set_music_ducking :: proc(host: ^Host, target_multiplier: f32, ramp_seconds: f32 = 0.25) {
	if host == nil {
		return
	}
	store := &host.audio
	m := &store.music
	m.duck_target = clamp(target_multiplier, 0.0, 2.0)
	if ramp_seconds <= 0 {
		m.duck_current = m.duck_target
		m.duck_rate = 0.0
		music_refresh_gains(store)
	} else {
		m.duck_rate = abs(m.duck_target - m.duck_current) / ramp_seconds
	}
}

// Return a snapshot of the primary streaming music track's state, codec, timing, and gain.
music_info :: proc(host: ^Host) -> Music_Info {
	if host == nil {
		return {}
	}
	store := &host.audio
	m := &store.music
	deck := m.decks[m.primary]
	other := m.decks[1 - m.primary]

	if !deck.active {
		return {state = .Stopped, duck_multiplier = m.duck_current}
	}

	pos_frames := deck.cursor_frames
	if store.device_available && deck.stream != nil && deck.sample_rate > 0 {
		bps := music_deck_bytes_per_second(deck)
		queued_bytes := int(sdl.GetAudioStreamQueued(deck.stream))
		queued_frames := u64(f64(queued_bytes) / f64(bps) * f64(deck.sample_rate))
		if pos_frames > queued_frames {
			pos_frames -= queued_frames
		} else {
			pos_frames = 0
		}
	}

	pos_sec := f32(f64(pos_frames) / f64(max(deck.sample_rate, 1)))
	dur_sec := f32(f64(deck.total_frames) / f64(max(deck.sample_rate, 1)))

	return {
		state            = .Paused if deck.paused else .Playing,
		codec            = deck.codec,
		path             = deck.path,
		sample_rate      = deck.sample_rate,
		channels         = deck.channels,
		position_seconds = pos_sec,
		duration_seconds = dur_sec,
		volume           = deck.volume,
		fade_gain        = deck.fade_gain,
		duck_multiplier  = m.duck_current,
		loop             = deck.loop,
		fading_out       = deck.fading_out,
		crossfading      = other.active && other.fading_out,
	}
}

// Return whether a streaming music track is currently active and not paused.
music_is_playing :: proc(host: ^Host) -> bool {
	if host == nil {
		return false
	}
	deck := host.audio.music.decks[host.audio.music.primary]
	return deck.active && !deck.paused
}
