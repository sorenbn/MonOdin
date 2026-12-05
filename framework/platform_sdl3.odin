package framework

import "core:fmt"
import sdl "vendor:sdl3"

MODAL_POLL_STALL_NS :: u64(50_000_000)  // 50 ms inside PollEvent indicates an OS modal loop.
WINDOW_DRAG_STALL_NS :: u64(16_000_000) // 16 ms alongside a window move/resize indicates drag stall.

Platform :: struct {
	initialized:           bool,
	window:                ^sdl.Window,
	device:                ^sdl.GPUDevice,
	renderer:              ^sdl.Renderer,
	canvas:                ^sdl.Texture,
	canvas_scale_mode:     sdl.ScaleMode,
	gamepad:               ^sdl.Gamepad,
	gamepad_id:            sdl.JoystickID,
	window_mode:           Window_Mode,
	render_mode:           Render_Mode,
	logical_size:          [2]i32,
	windowed_size:         [2]i32,
	window_size:           [2]i32,
	window_pixels:         [2]i32,
	backbuffer_size:       [2]i32,
	viewport:              Presentation_Viewport,
	integer_scale:         bool,
	default_filter:        Filter_Mode,
	canvas_filter:         Texture_Filter,
	focused:               bool,
	hidden:                bool,
	in_poll:               bool,
	modal_redraw_occurred: bool,
}

Platform_Events :: struct {
	quit:          bool,
	focus_changed: bool,
	modal_stall:   bool,
}

// Report SDL's last error when ok is false. Return the original result.
sdl_check :: proc(ok: bool, operation: string) -> bool {
	if !ok {
		fmt.eprintf("%s: %s\n", operation, sdl.GetError())
	}

	return ok
}

// Open the SDL window and 2D GPU renderer in platform using config.
// The caller must close platform, including after a failed open.
platform_open :: proc(platform: ^Platform, config: Run_Config) -> bool {
	version := sdl.GetVersion()
	if version != sdl.VERSION {
		fmt.eprintf(
			"SDL runtime mismatch. Rebuild with the pinned toolchain (expected %d, loaded %d).\n",
			sdl.VERSION,
			version,
		)
		return false
	}

	if !sdl_check(sdl.Init({.VIDEO, .GAMEPAD}), "Initialize SDL video and gamepad") {
		return false
	}
	platform.initialized = true

	flags: sdl.WindowFlags = {.RESIZABLE, .HIGH_PIXEL_DENSITY}
	if config.hidden {
		flags += {.HIDDEN}
	} else if config.window_mode == .Borderless_Fullscreen {
		flags += {.FULLSCREEN}
	}

	title := fmt.ctprintf("%s", config.title)
	platform.window = sdl.CreateWindow(title, config.width, config.height, flags)
	if platform.window == nil {
		return sdl_check(false, "Create window")
	}

	if !config.hidden &&
	   config.window_mode == .Fullscreen &&
	   !platform_enter_fullscreen(platform.window, config.width, config.height) {
		return false
	}

	platform.device = sdl.CreateGPUDevice({.DXIL}, ODIN_DEBUG, "direct3d12")
	if platform.device == nil {
		return sdl_check(false, "Create Direct3D 12 GPU device")
	}

	platform.renderer = sdl.CreateGPURenderer(platform.device, platform.window)
	if platform.renderer == nil {
		return sdl_check(false, "Create GPU-backed 2D renderer")
	}

	if !sdl_check(sdl.SetRenderVSync(platform.renderer, 1), "Enable vsync") {
		return false
	}

	platform.window_mode = config.window_mode
	platform.render_mode = config.render_mode
	platform.windowed_size = {config.width, config.height}
	platform.logical_size = {config.width, config.height}
	if config.logical_width > 0 {
		platform.logical_size = {config.logical_width, config.logical_height}
	}
	platform.integer_scale = config.integer_scale
	platform.default_filter = config.default_filter
	platform.canvas_filter = config.canvas_filter
	platform.hidden = config.hidden

	if !platform_refresh_window_metrics(platform) {
		return false
	}
	platform.backbuffer_size = platform.window_pixels

	if config.render_mode == .Canvas && !platform_create_canvas(platform) {
		return false
	}

	platform.focused = config.hidden || (.INPUT_FOCUS in sdl.GetWindowFlags(platform.window))
	platform_find_gamepad(platform)

	fmt.printf(
		"MonOdin: SDL %d, renderer %s, driver %s, simulation %d Hz\n",
		version,
		sdl.GetRendererName(platform.renderer),
		sdl.GetGPUDeviceDriver(platform.device),
		config.tick_hz,
	)
	return true
}

// Refresh window point size, drawable pixel size, and the Odin presentation viewport.
platform_refresh_window_metrics :: proc(platform: ^Platform) -> bool {
	if !sdl_check(
		   sdl.GetWindowSize(platform.window, &platform.window_size[0], &platform.window_size[1]),
		   "Get window size",
	   ) ||
	   !sdl_check(
			   sdl.GetWindowSizeInPixels(
				   platform.window,
				   &platform.window_pixels[0],
				   &platform.window_pixels[1],
			   ),
			   "Get window pixel size",
		   ) {
		return false
	}

	platform.viewport = compute_presentation_viewport(
		platform.logical_size,
		platform.window_pixels,
		platform.integer_scale,
	)
	return true
}

// Return the presentation viewport sized to SDL's active GPU backbuffer for this frame.
// During a resize transition frame, this keeps all GPU viewports within the live
// backbuffer bounds while still running game.draw without skipping or flashing.
platform_draw_viewport :: proc(platform: ^Platform) -> Presentation_Viewport {
	target_pixels := platform.backbuffer_size
	if target_pixels[0] <= 0 || target_pixels[1] <= 0 {
		target_pixels = platform.window_pixels
	}

	return compute_presentation_viewport(
		platform.logical_size,
		target_pixels,
		platform.integer_scale,
	)
}

// Resolve the SDL scale mode for platform's logical canvas blit.
platform_canvas_scale_mode :: proc(platform: ^Platform) -> sdl.ScaleMode {
	if platform.canvas_filter != .Default {
		return resolve_sdl_scale_mode(platform.canvas_filter, platform.default_filter)
	}

	if platform.integer_scale {
		return .NEAREST
	}

	return resolve_sdl_scale_mode(.Default, platform.default_filter)
}

// Apply the resolved scale mode to platform.canvas when it exists and changed.
platform_apply_canvas_filter :: proc(platform: ^Platform) -> bool {
	if platform.canvas == nil {
		return true
	}

	desired := platform_canvas_scale_mode(platform)
	if platform.canvas_scale_mode == desired {
		return true
	}

	if !sdl_check(sdl.SetTextureScaleMode(platform.canvas, desired), "Set canvas scaling filter") {
		return false
	}

	platform.canvas_scale_mode = desired
	return true
}

// Create platform's logical-resolution canvas render target.
platform_create_canvas :: proc(platform: ^Platform) -> bool {
	if platform.canvas != nil {
		return true
	}

	canvas := sdl.CreateTexture(
		platform.renderer,
		.RGBA32,
		.TARGET,
		platform.logical_size[0],
		platform.logical_size[1],
	)
	if canvas == nil {
		return sdl_check(false, "Create logical canvas texture")
	}

	filter := platform_canvas_scale_mode(platform)
	if !sdl_check(sdl.SetTextureScaleMode(canvas, filter), "Set canvas scaling filter") ||
	   !sdl_check(sdl.SetTextureBlendMode(canvas, sdl.BLENDMODE_NONE), "Set opaque canvas compositing") {
		sdl.DestroyTexture(canvas)
		return false
	}

	platform.canvas = canvas
	platform.canvas_scale_mode = filter
	return true
}

// Switch platform's render mode between .Direct and .Canvas, creating or releasing
// the logical canvas texture as needed.
platform_set_render_mode :: proc(platform: ^Platform, mode: Render_Mode) -> bool {
	if platform.render_mode == mode {
		return true
	}

	if mode == .Canvas {
		if !platform_create_canvas(platform) {
			return false
		}
	} else if platform.canvas != nil {
		sdl.DestroyTexture(platform.canvas)
		platform.canvas = nil
	}

	platform.render_mode = mode
	return true
}

// Update integer scaling preference and recompute platform's presentation viewport.
platform_set_integer_scale :: proc(platform: ^Platform, enabled: bool) {
	platform.integer_scale = enabled
	platform.viewport = compute_presentation_viewport(
		platform.logical_size,
		platform.window_pixels,
		platform.integer_scale,
	)
	_ = platform_apply_canvas_filter(platform)
}

// Update the logical canvas blit filter override and apply it if the canvas is active.
platform_set_canvas_filter :: proc(platform: ^Platform, filter: Texture_Filter) -> bool {
	platform.canvas_filter = filter
	return platform_apply_canvas_filter(platform)
}

// Switch platform's window mode (.Windowed, .Fullscreen, or .Borderless_Fullscreen).
platform_set_window_mode :: proc(platform: ^Platform, mode: Window_Mode) -> bool {
	if platform.window_mode == mode {
		return true
	}

	switch mode {
	case .Windowed:
		if !sdl_check(sdl.SetWindowFullscreen(platform.window, false), "Exit fullscreen") ||
		   !sdl_check(sdl.SyncWindow(platform.window), "Sync windowed mode") {
			return false
		}
	case .Borderless_Fullscreen:
		set_mode_ptr := (proc "c" (^sdl.Window, ^sdl.DisplayMode) -> bool)(sdl.SetWindowFullscreenMode)
		if !sdl_check(set_mode_ptr(platform.window, nil), "Set borderless fullscreen") ||
		   !sdl_check(sdl.SetWindowFullscreen(platform.window, true), "Enter borderless fullscreen") ||
		   !sdl_check(sdl.SyncWindow(platform.window), "Sync borderless fullscreen") {
			return false
		}
	case .Fullscreen:
		if !platform_enter_fullscreen(
			platform.window,
			platform.windowed_size[0],
			platform.windowed_size[1],
		) {
			return false
		}
	}

	platform.window_mode = mode
	return platform_refresh_window_metrics(platform)
}

// Enter exclusive fullscreen on window's display using the closest supported
// mode to width and height in pixels. Returns false if no mode fits or SDL fails.
platform_enter_fullscreen :: proc(window: ^sdl.Window, width, height: i32) -> bool {
	display := sdl.GetDisplayForWindow(window)
	if display == 0 {
		return sdl_check(false, "Get display for fullscreen window")
	}

	mode: sdl.DisplayMode
	if !sdl.GetClosestFullscreenDisplayMode(display, width, height, 0, true, &mode) {
		return sdl_check(
			false,
			fmt.tprintf("Find exclusive fullscreen mode for %dx%d", width, height),
		)
	}

	return(
		sdl_check(sdl.SetWindowFullscreenMode(window, mode), "Set exclusive fullscreen mode") &&
		sdl_check(sdl.SetWindowFullscreen(window, true), "Enter exclusive fullscreen") &&
		sdl_check(sdl.SyncWindow(window), "Wait for fullscreen window") \
	)
}

// Release platform resources in reverse ownership order, including partial setup.
platform_close :: proc(platform: ^Platform) {
	if platform.gamepad != nil {
		sdl.CloseGamepad(platform.gamepad)
	}
	if platform.canvas != nil {
		sdl.DestroyTexture(platform.canvas)
	}
	if platform.renderer != nil {
		sdl.DestroyRenderer(platform.renderer)
	}
	if platform.device != nil {
		sdl.DestroyGPUDevice(platform.device)
	}
	if platform.window != nil {
		sdl.DestroyWindow(platform.window)
	}
	if platform.initialized {
		sdl.Quit()
	}

	platform^ = {}
}

// Return monotonic platform time in nanoseconds.
platform_time :: proc() -> u64 {
	return sdl.GetTicksNS()
}

// Return the directory containing the running executable.
platform_base_path :: proc() -> string {
	base := sdl.GetBasePath()
	return string(base) if base != nil else ""
}

// Return whether platform's window is available for drawing.
platform_drawable :: proc(platform: ^Platform) -> bool {
	return .MINIMIZED not_in sdl.GetWindowFlags(platform.window)
}

// Yield briefly while the render loop has no drawable window.
platform_idle :: proc() {
	sdl.Delay(16)
}

// Prepare platform for a frame draw. ready is false only when the window is
// minimized or has zero drawable pixels; live resizes keep drawing every frame
// without presenting un-cleared swapchain buffers.
platform_prepare_draw :: proc(platform: ^Platform) -> (ready, ok: bool) {
	if !platform_drawable(platform) ||
	   platform.window_pixels[0] <= 0 ||
	   platform.window_pixels[1] <= 0 {
		platform_idle()
		return false, true
	}

	if platform.backbuffer_size[0] <= 0 || platform.backbuffer_size[1] <= 0 {
		platform.backbuffer_size = platform.window_pixels
	}

	return true, true
}

// Present platform's renderer and record the newly sized GPU backbuffer dimensions.
// Returns false on an SDL presentation error.
platform_finish_draw :: proc(platform: ^Platform) -> bool {
	if !sdl_check(sdl.RenderPresent(platform.renderer), "Present window") {
		return false
	}

	// SDL 3.4.18 recreates the GPU renderer's internal backbuffer during RenderPresent
	// to match the current window pixel dimensions for subsequent frames.
	if platform.window_pixels[0] > 0 && platform.window_pixels[1] > 0 {
		platform.backbuffer_size = platform.window_pixels
	}

	return true
}

// Poll platform events in order and apply them to input. Detects Win32 modal
// move/resize/menu stalls inside PollEvent and keeps viewport and pointer state
// synchronized with the current window size and DPI.
platform_poll :: proc(platform: ^Platform, input: ^Input_State, im: ^ImGui_State = nil) -> (Platform_Events, bool) {
	result: Platform_Events
	window_id := sdl.GetWindowID(platform.window)
	metrics_dirty := false
	window_moved_or_resized := false

	poll_start := platform_time()
	platform.in_poll = true
	platform.modal_redraw_occurred = false
	defer platform.in_poll = false

	// Reset per-frame raw control edges, mouse edges, and wheel delta before draining SDL events.
	input.control_pressed = {}
	input.native_mouse.left_pressed = false
	input.native_mouse.left_released = false
	input.native_mouse.right_pressed = false
	input.native_mouse.right_released = false
	input.native_mouse.wheel_y = 0

	event: sdl.Event
	for sdl.PollEvent(&event) {
		imgui_backend_process_event(im, &event)

		#partial switch event.type {
		case .QUIT:
			result.quit = true
		case .WINDOW_CLOSE_REQUESTED:
			result.quit = result.quit || event.window.windowID == window_id

		case .WINDOW_MOVED:
			if event.window.windowID == window_id {
				window_moved_or_resized = true
			}
		case .WINDOW_RESIZED,
		     .WINDOW_PIXEL_SIZE_CHANGED,
		     .WINDOW_DISPLAY_SCALE_CHANGED,
		     .WINDOW_MAXIMIZED,
		     .WINDOW_RESTORED,
		     .WINDOW_ENTER_FULLSCREEN,
		     .WINDOW_LEAVE_FULLSCREEN:
			if event.window.windowID == window_id {
				metrics_dirty = true
				window_moved_or_resized = true
			}

		case .WINDOW_FOCUS_LOST, .WINDOW_FOCUS_GAINED, .WINDOW_MINIMIZED:
			if event.window.windowID == window_id && !platform.hidden {
				platform_set_focus(platform, input, event.type == .WINDOW_FOCUS_GAINED)
				result.focus_changed = true
			}

		case .KEY_DOWN, .KEY_UP:
			if platform.focused && event.key.windowID == window_id && !event.key.repeat {
				blocked := false
				if im != nil && event.key.down && im.wants_keyboard {
					is_overlay_key := event.key.scancode == .F3 || event.key.scancode == .F4
					if im.wants_text_input || !is_overlay_key {
						blocked = true
					}
				}
				if !blocked {
					if control, known := key_control(event.key.scancode); known {
						input_set_control(input, control, 1 if event.key.down else 0)
					}
				}
			}
		case .MOUSE_BUTTON_DOWN, .MOUSE_BUTTON_UP:
			if platform.focused && event.button.windowID == window_id {
				blocked := im != nil && event.button.down && im.wants_mouse
				if !blocked {
					if control, known := mouse_control(event.button.button); known {
						input_set_control(input, control, 1 if event.button.down else 0)
						if control == .Mouse_Left {
							if event.button.down {
								if !input.native_mouse.left_down {
									input.native_mouse.left_pressed = true
								}
								input.native_mouse.left_down = true
							} else {
								if input.native_mouse.left_down {
									input.native_mouse.left_released = true
								}
								input.native_mouse.left_down = false
							}
						} else if control == .Mouse_Right {
							if event.button.down {
								if !input.native_mouse.right_down {
									input.native_mouse.right_pressed = true
								}
								input.native_mouse.right_down = true
							} else {
								if input.native_mouse.right_down {
									input.native_mouse.right_released = true
								}
								input.native_mouse.right_down = false
							}
						}
					}
				}
			}
		case .MOUSE_WHEEL:
			if platform.focused && event.wheel.windowID == window_id && (im == nil || !im.wants_mouse) {
				delta_y := event.wheel.y
				if event.wheel.direction == .FLIPPED {
					delta_y = -delta_y
				}
				input.native_mouse.wheel_y += delta_y
			}

		case .GAMEPAD_ADDED:
			platform_open_gamepad(platform, event.gdevice.which)
		case .GAMEPAD_REMOVED:
			if platform.gamepad != nil && event.gdevice.which == platform.gamepad_id {
				sdl.CloseGamepad(platform.gamepad)
				platform.gamepad = nil
				platform.gamepad_id = 0
				clear_gamepad_input(input)
				platform_find_gamepad(platform)
			}
		case .GAMEPAD_BUTTON_DOWN, .GAMEPAD_BUTTON_UP:
			if platform.focused &&
			   platform.gamepad != nil &&
			   event.gbutton.which == platform.gamepad_id {
				if control, known := pad_control(sdl.GamepadButton(event.gbutton.button)); known {
					input_set_control(input, control, 1 if event.gbutton.down else 0)
				}
			}
		case .GAMEPAD_AXIS_MOTION:
			if platform.focused &&
			   platform.gamepad != nil &&
			   event.gaxis.which == platform.gamepad_id {
				apply_gamepad_axis_sample(input, sdl.GamepadAxis(event.gaxis.axis), event.gaxis.value)
			}
		}
	}
	poll_elapsed := platform_time() - poll_start

	if platform.modal_redraw_occurred ||
	   poll_elapsed >= MODAL_POLL_STALL_NS ||
	   (window_moved_or_resized && poll_elapsed >= WINDOW_DRAG_STALL_NS) {
		result.modal_stall = true
	}

	if metrics_dirty && !platform_refresh_window_metrics(platform) {
		return result, false
	}

	platform_update_pointer(platform, input)
	return result, true
}

// Set platform's focus state. Clear the held controls and queued edges in input
// when the window loses focus.
platform_set_focus :: proc(platform: ^Platform, input: ^Input_State, focused: bool) {
	platform.focused = focused
	if !focused {
		input_clear(input)
	}
}

// Map the current mouse position to platform's logical viewport coordinates using
// explicit Odin viewport math (independent of SDL's transient render-pass state).
platform_update_pointer :: proc(platform: ^Platform, input: ^Input_State) {
	input.pointer = {}
	input.native_mouse.inside = false
	if !platform.focused ||
	   sdl.GetMouseFocus() != platform.window ||
	   platform.window_pixels[0] <= 0 ||
	   platform.window_pixels[1] <= 0 ||
	   platform.window_size[0] <= 0 ||
	   platform.window_size[1] <= 0 {
		return
	}

	x, y: f32
	_ = sdl.GetMouseState(&x, &y)

	dpi_x := f32(platform.window_pixels[0]) / f32(platform.window_size[0])
	dpi_y := f32(platform.window_pixels[1]) / f32(platform.window_size[1])
	input.native_mouse.position = {x * dpi_x, y * dpi_y}
	input.native_mouse.inside =
		input.native_mouse.position[0] >= 0 &&
		input.native_mouse.position[1] >= 0 &&
		input.native_mouse.position[0] < f32(platform.window_pixels[0]) &&
		input.native_mouse.position[1] < f32(platform.window_pixels[1])

	position, inside := window_to_logical({x, y}, platform.window_size, platform.viewport)
	input.pointer = {position, inside}
}

// Open instance on platform if it has no active gamepad.
platform_open_gamepad :: proc(platform: ^Platform, instance: sdl.JoystickID) {
	if platform.gamepad != nil {
		return
	}

	platform.gamepad = sdl.OpenGamepad(instance)
	if platform.gamepad == nil {
		fmt.eprintf("Could not open gamepad: %s\n", sdl.GetError())
		return
	}

	platform.gamepad_id = instance
}

// Select the first available gamepad when platform has an empty slot.
platform_find_gamepad :: proc(platform: ^Platform) {
	count: i32
	instances := sdl.GetGamepads(&count)
	if instances == nil {
		return
	}
	defer sdl.free(instances)

	for index in 0 ..< int(count) {
		platform_open_gamepad(platform, instances[index])
		if platform.gamepad != nil {
			break
		}
	}
}

sdl_gamepad_buttons := [sdl.GamepadButton]Maybe(Control) {
	.INVALID         = nil,

	.SOUTH           = Control.Pad_South,
	.EAST            = Control.Pad_East,
	.WEST            = Control.Pad_West,
	.NORTH           = Control.Pad_North,
	.BACK            = Control.Pad_Back,
	.GUIDE           = Control.Pad_Guide,
	.START           = Control.Pad_Start,

	.LEFT_STICK      = Control.Pad_Left_Stick_Click,
	.RIGHT_STICK     = Control.Pad_Right_Stick_Click,
	.LEFT_SHOULDER   = Control.Pad_Left_Shoulder,
	.RIGHT_SHOULDER  = Control.Pad_Right_Shoulder,
	.DPAD_UP         = Control.Pad_Up,
	.DPAD_DOWN       = Control.Pad_Down,
	.DPAD_LEFT       = Control.Pad_Left,
	.DPAD_RIGHT      = Control.Pad_Right,

	.RIGHT_PADDLE1   = Control.Pad_Right_Paddle_1,
	.LEFT_PADDLE1    = Control.Pad_Left_Paddle_1,
	.RIGHT_PADDLE2   = Control.Pad_Right_Paddle_2,
	.LEFT_PADDLE2    = Control.Pad_Left_Paddle_2,
	.TOUCHPAD        = Control.Pad_Touchpad_Click,

	.MISC1           = Control.Pad_Misc_1,
	.MISC2           = Control.Pad_Misc_2,
	.MISC3           = Control.Pad_Misc_3,
	.MISC4           = Control.Pad_Misc_4,
	.MISC5           = Control.Pad_Misc_5,
	.MISC6           = Control.Pad_Misc_6,
}

Gamepad_Axis_Controls :: struct {
	positive: Control,
	negative: Maybe(Control), // Signed sticks have a negative direction. Triggers have one direction.
}

sdl_gamepad_axes := [sdl.GamepadAxis]Maybe(Gamepad_Axis_Controls) {
	.INVALID       = nil,

	.LEFTX         = Gamepad_Axis_Controls{.Stick_Right, Control.Stick_Left},
	.LEFTY         = Gamepad_Axis_Controls{.Stick_Down, Control.Stick_Up},
	.RIGHTX        = Gamepad_Axis_Controls{.Right_Stick_Right, Control.Right_Stick_Left},
	.RIGHTY        = Gamepad_Axis_Controls{.Right_Stick_Down, Control.Right_Stick_Up},

	.LEFT_TRIGGER  = Gamepad_Axis_Controls{positive = .Pad_Left_Trigger},
	.RIGHT_TRIGGER = Gamepad_Axis_Controls{positive = .Pad_Right_Trigger},
}

// Release every mapped gamepad control in input while keeping keyboard and mouse state.
clear_gamepad_input :: proc(input: ^Input_State) {
	for button in sdl_gamepad_buttons {
		if control, known := button.?; known {
			input_set_control(input, control, 0)
		}
	}

	for mapping in sdl_gamepad_axes {
		if controls, known := mapping.?; known {
			if negative, signed := controls.negative.?; signed {
				input_set_control(input, negative, 0)
			}
			input_set_control(input, controls.positive, 0)
		}
	}
}

// Apply an SDL axis sample to input. Sticks use a dead zone and release the
// opposite direction first. Triggers map their unsigned travel to [0, 1].
apply_gamepad_axis_sample :: proc(input: ^Input_State, axis: sdl.GamepadAxis, sample: i16) {
	if axis < min(sdl.GamepadAxis) || axis > max(sdl.GamepadAxis) {
		return
	}

	controls, known := sdl_gamepad_axes[axis].?
	if !known {
		return
	}

	negative, signed := controls.negative.?
	if !signed {
		strength := f32(max(sample, 0)) / f32(sdl.JOYSTICK_AXIS_MAX)
		input_set_control(input, controls.positive, strength)
		return
	}

	strength := stick_strength(sample)
	if strength < 0 {
		input_set_control(input, controls.positive, 0)
		input_set_control(input, negative, -strength)
	} else {
		input_set_control(input, negative, 0)
		input_set_control(input, controls.positive, strength)
	}
}

// Map an SDL gamepad button to its framework control. The second result reports a match.
pad_control :: proc(button: sdl.GamepadButton) -> (Control, bool) {
	if button < min(sdl.GamepadButton) || button > max(sdl.GamepadButton) {
		return {}, false
	}

	control, known := sdl_gamepad_buttons[button].?
	return control, known
}

sdl_key_controls := #partial #sparse [sdl.Scancode]Maybe(Control) {
	.A               = Control.Key_A,
	.B               = Control.Key_B,
	.C               = Control.Key_C,
	.D               = Control.Key_D,
	.E               = Control.Key_E,
	.F               = Control.Key_F,
	.G               = Control.Key_G,
	.H               = Control.Key_H,
	.I               = Control.Key_I,
	.J               = Control.Key_J,
	.K               = Control.Key_K,
	.L               = Control.Key_L,
	.M               = Control.Key_M,
	.N               = Control.Key_N,
	.O               = Control.Key_O,
	.P               = Control.Key_P,
	.Q               = Control.Key_Q,
	.R               = Control.Key_R,
	.S               = Control.Key_S,
	.T               = Control.Key_T,
	.U               = Control.Key_U,
	.V               = Control.Key_V,
	.W               = Control.Key_W,
	.X               = Control.Key_X,
	.Y               = Control.Key_Y,
	.Z               = Control.Key_Z,

	._0              = Control.Key_0,
	._1              = Control.Key_1,
	._2              = Control.Key_2,
	._3              = Control.Key_3,
	._4              = Control.Key_4,
	._5              = Control.Key_5,
	._6              = Control.Key_6,
	._7              = Control.Key_7,
	._8              = Control.Key_8,
	._9              = Control.Key_9,

	.F1              = Control.Key_F1,
	.F2              = Control.Key_F2,
	.F3              = Control.Key_F3,
	.F4              = Control.Key_F4,
	.F5              = Control.Key_F5,
	.F6              = Control.Key_F6,
	.F7              = Control.Key_F7,
	.F8              = Control.Key_F8,
	.F9              = Control.Key_F9,
	.F10             = Control.Key_F10,
	.F11             = Control.Key_F11,
	.F12             = Control.Key_F12,

	.LEFT            = Control.Key_Left,
	.RIGHT           = Control.Key_Right,
	.UP              = Control.Key_Up,
	.DOWN            = Control.Key_Down,
	.INSERT          = Control.Key_Insert,
	.DELETE          = Control.Key_Delete,
	.HOME            = Control.Key_Home,
	.END             = Control.Key_End,
	.PAGEUP          = Control.Key_Page_Up,
	.PAGEDOWN        = Control.Key_Page_Down,

	.SPACE           = Control.Key_Space,
	.RETURN          = Control.Key_Enter,
	.ESCAPE          = Control.Key_Escape,
	.TAB             = Control.Key_Tab,
	.BACKSPACE       = Control.Key_Backspace,
	.APPLICATION     = Control.Key_Menu,
	.PRINTSCREEN     = Control.Key_Print_Screen,
	.PAUSE           = Control.Key_Pause,
	.CAPSLOCK        = Control.Key_Caps_Lock,
	.SCROLLLOCK      = Control.Key_Scroll_Lock,
	.NUMLOCKCLEAR    = Control.Key_Num_Lock,

	.LSHIFT          = Control.Key_Left_Shift,
	.RSHIFT          = Control.Key_Right_Shift,
	.LCTRL           = Control.Key_Left_Ctrl,
	.RCTRL           = Control.Key_Right_Ctrl,
	.LALT            = Control.Key_Left_Alt,
	.RALT            = Control.Key_Right_Alt,
	.LGUI            = Control.Key_Left_Super,
	.RGUI            = Control.Key_Right_Super,

	.MINUS           = Control.Key_Minus,
	.EQUALS          = Control.Key_Equals,
	.LEFTBRACKET     = Control.Key_Left_Bracket,
	.RIGHTBRACKET    = Control.Key_Right_Bracket,
	.BACKSLASH       = Control.Key_Backslash,
	.SEMICOLON       = Control.Key_Semicolon,
	.APOSTROPHE      = Control.Key_Apostrophe,
	.GRAVE           = Control.Key_Grave,
	.COMMA           = Control.Key_Comma,
	.PERIOD          = Control.Key_Period,
	.SLASH           = Control.Key_Slash,
	.NONUSBACKSLASH  = Control.Key_ISO_Backslash,

	.KP_0            = Control.Key_Numpad_0,
	.KP_1            = Control.Key_Numpad_1,
	.KP_2            = Control.Key_Numpad_2,
	.KP_3            = Control.Key_Numpad_3,
	.KP_4            = Control.Key_Numpad_4,
	.KP_5            = Control.Key_Numpad_5,
	.KP_6            = Control.Key_Numpad_6,
	.KP_7            = Control.Key_Numpad_7,
	.KP_8            = Control.Key_Numpad_8,
	.KP_9            = Control.Key_Numpad_9,
	.KP_DIVIDE       = Control.Key_Numpad_Divide,
	.KP_MULTIPLY     = Control.Key_Numpad_Multiply,
	.KP_MINUS        = Control.Key_Numpad_Minus,
	.KP_PLUS         = Control.Key_Numpad_Plus,
	.KP_ENTER        = Control.Key_Numpad_Enter,
	.KP_PERIOD       = Control.Key_Numpad_Period,
	.KP_EQUALS       = Control.Key_Numpad_Equals,
}

// Map an SDL physical key position to its framework control. The second result reports a match.
key_control :: proc(key: sdl.Scancode) -> (Control, bool) {
	if key < min(sdl.Scancode) || key > max(sdl.Scancode) {
		return {}, false
	}

	control, known := sdl_key_controls[key].?
	return control, known
}

// Return the framework control for a supported SDL mouse button.
mouse_control :: proc(button: u8) -> (Control, bool) {
	switch button {
	case sdl.BUTTON_LEFT:
		return .Mouse_Left, true
	case sdl.BUTTON_RIGHT:
		return .Mouse_Right, true
	case sdl.BUTTON_MIDDLE:
		return .Mouse_Middle, true
	}
	return {}, false
}
