package framework

import "core:fmt"
import sdl "vendor:sdl3"

Platform :: struct {
	initialized:     bool,
	window:          ^sdl.Window,
	device:          ^sdl.GPUDevice,
	renderer:        ^sdl.Renderer,
	canvas:          ^sdl.Texture,
	gamepad:         ^sdl.Gamepad,
	gamepad_id:      sdl.JoystickID,
	logical_size:    [2]i32,
	integer_scale:   bool,
	focused:         bool,
	window_pixels:   [2]i32,
	backbuffer_size: [2]i32,
}

Platform_Events :: struct {
	quit:          bool,
	focus_changed: bool,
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
	if config.window_mode == .Borderless_Fullscreen {
		flags += {.FULLSCREEN}
	}

	title := fmt.ctprintf("%s", config.title)
	platform.window = sdl.CreateWindow(title, config.width, config.height, flags)
	if platform.window == nil {
		return sdl_check(false, "Create window")
	}

	if config.window_mode == .Fullscreen &&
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

	if !sdl_check(
		sdl.GetWindowSizeInPixels(
			platform.window,
			&platform.window_pixels[0],
			&platform.window_pixels[1],
		),
		"Get window pixel size",
	) {
		return false
	}

	platform.backbuffer_size = platform.window_pixels
	platform.logical_size = {config.width, config.height}
	if config.logical_width > 0 {
		platform.logical_size = {config.logical_width, config.logical_height}
	}
	platform.integer_scale = config.integer_scale

	if !platform_set_presentation(platform) {
		return false
	}

	if config.render_mode == .Canvas {
		platform.canvas = sdl.CreateTexture(
			platform.renderer,
			.RGBA32,
			.TARGET,
			platform.logical_size[0],
			platform.logical_size[1],
		)
		if platform.canvas == nil {
			return sdl_check(false, "Create logical canvas texture")
		}

		filter: sdl.ScaleMode = .NEAREST if config.integer_scale else .LINEAR
		if !sdl_check(
			   sdl.SetTextureScaleMode(platform.canvas, filter),
			   "Set canvas scaling filter",
		   ) ||
		   !sdl_check(
				   sdl.SetTextureBlendMode(platform.canvas, {}),
				   "Set opaque canvas compositing",
			   ) {
			return false
		}
	}

	platform.focused = .INPUT_FOCUS in sdl.GetWindowFlags(platform.window)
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

// Apply platform's aspect-preserving scale to the window target. Returns false
// on an SDL error. A window smaller than the logical size uses fractional fit.
platform_set_presentation :: proc(platform: ^Platform) -> bool {
	mode: sdl.RendererLogicalPresentation = .LETTERBOX
	if platform.integer_scale &&
	   platform.window_pixels[0] >= platform.logical_size[0] &&
	   platform.window_pixels[1] >= platform.logical_size[1] {
		mode = .INTEGER_SCALE
	}

	return sdl_check(
		sdl.SetRenderLogicalPresentation(
			platform.renderer,
			platform.logical_size[0],
			platform.logical_size[1],
			mode,
		),
		"Set canvas presentation",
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

// Return a drawing context that borrows platform's renderer for one frame.
platform_draw_context :: proc(platform: ^Platform) -> Draw {
	return Draw(platform.renderer)
}

// Return whether platform's window is available for drawing.
platform_drawable :: proc(platform: ^Platform) -> bool {
	return .MINIMIZED not_in sdl.GetWindowFlags(platform.window)
}

// Yield briefly while the render loop has no drawable window.
platform_idle :: proc() {
	sdl.Delay(16)
}

// Prepare platform for a draw. ready is false when the window cannot be drawn
// or a resize needs a presentation first. ok is false on a presentation error.
platform_prepare_draw :: proc(platform: ^Platform) -> (ready, ok: bool) {
	if !platform_drawable(platform) ||
	   platform.window_pixels[0] <= 0 ||
	   platform.window_pixels[1] <= 0 {
		platform_idle()
		return false, true
	}

	if platform.window_pixels != platform.backbuffer_size {
		// SDL 3.4.18 resizes the GPU backbuffer during present. Present the previous
		// frame before queuing draws that use the new viewport.
		if !platform_present(platform) {
			return false, false
		}

		platform.backbuffer_size = platform.window_pixels
		return false, true
	}

	if platform.canvas != nil &&
	   !sdl_check(
			   sdl.SetRenderTarget(platform.renderer, platform.canvas),
			   "Begin logical canvas",
		   ) {
		return false, false
	}

	return true, true
}

// Present platform's renderer. Returns false on an SDL error.
platform_present :: proc(platform: ^Platform) -> bool {
	return sdl_check(sdl.RenderPresent(platform.renderer), "Present window")
}

// Composite platform's logical canvas when it is active, then present the window.
// Returns false when updating the window target, drawing, or presenting fails.
platform_finish_draw :: proc(platform: ^Platform) -> bool {
	if platform.canvas != nil {
		if !sdl_check(sdl.SetRenderTarget(platform.renderer, nil), "End logical canvas") ||
		   !clear_screen(platform_draw_context(platform), {0, 0, 0, 255}) ||
		   !sdl_check(
				   sdl.RenderTexture(platform.renderer, platform.canvas, nil, nil),
				   "Draw logical canvas",
			   ) {
			return false
		}
	}

	return platform_present(platform)
}

// Poll platform events in order and apply them to input. Returns close and
// focus changes, plus whether the window presentation could be updated.
platform_poll :: proc(platform: ^Platform, input: ^Input_State) -> (Platform_Events, bool) {
	result: Platform_Events
	window_id := sdl.GetWindowID(platform.window)
	previous_pixels := platform.window_pixels

	event: sdl.Event
	for sdl.PollEvent(&event) {
		#partial switch event.type {
		case .QUIT:
			result.quit = true
		case .WINDOW_CLOSE_REQUESTED:
			result.quit = result.quit || event.window.windowID == window_id
		case .WINDOW_PIXEL_SIZE_CHANGED:
			if event.window.windowID == window_id {
				platform.window_pixels = {event.window.data1, event.window.data2}
			}

		case .WINDOW_FOCUS_LOST, .WINDOW_FOCUS_GAINED, .WINDOW_MINIMIZED:
			if event.window.windowID == window_id {
				platform_set_focus(platform, input, event.type == .WINDOW_FOCUS_GAINED)
				result.focus_changed = true
			}

		case .KEY_DOWN, .KEY_UP:
			if platform.focused && event.key.windowID == window_id && !event.key.repeat {
				if control, known := key_control(event.key.scancode); known {
					input_set_control(input, control, 1 if event.key.down else 0)
				}
			}
		case .MOUSE_BUTTON_DOWN, .MOUSE_BUTTON_UP:
			if platform.focused && event.button.windowID == window_id {
				if control, known := mouse_control(event.button.button); known {
					input_set_control(input, control, 1 if event.button.down else 0)
				}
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

	if platform.window_pixels != previous_pixels &&
	   platform.window_pixels[0] > 0 &&
	   platform.window_pixels[1] > 0 &&
	   !platform_set_presentation(platform) {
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

// Map the current mouse position to platform's logical coordinates in input.
// SDL accounts for the drawable size and the window's display scaling.
platform_update_pointer :: proc(platform: ^Platform, input: ^Input_State) {
	input.pointer = {}
	if !platform.focused ||
	   sdl.GetMouseFocus() != platform.window ||
	   platform.window_pixels[0] <= 0 ||
	   platform.window_pixels[1] <= 0 {
		return
	}

	x, y: f32
	_ = sdl.GetMouseState(&x, &y)
	position: [2]f32

	if sdl.RenderCoordinatesFromWindow(platform.renderer, x, y, &position[0], &position[1]) {
		inside :=
			position[0] >= 0 &&
			position[0] < f32(platform.logical_size[0]) &&
			position[1] >= 0 &&
			position[1] < f32(platform.logical_size[1])
		input.pointer = {position, inside}
	}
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
