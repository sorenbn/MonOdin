package framework

import "core:mem"
import "core:slice"

Action_Id :: distinct int

// Keyboard controls identify physical key positions. Gamepad face buttons
// are named by position, and both sticks and triggers report analog strength.
Control :: enum {
	Key_A, Key_B, Key_C, Key_D, Key_E, Key_F, Key_G, Key_H, Key_I, Key_J, Key_K, Key_L, Key_M,
	Key_N, Key_O, Key_P, Key_Q, Key_R, Key_S, Key_T, Key_U, Key_V, Key_W, Key_X, Key_Y, Key_Z,

	Key_0, Key_1, Key_2, Key_3, Key_4, Key_5, Key_6, Key_7, Key_8, Key_9,

	Key_F1, Key_F2, Key_F3, Key_F4, Key_F5, Key_F6,
	Key_F7, Key_F8, Key_F9, Key_F10, Key_F11, Key_F12,

	Key_Left, Key_Right, Key_Up, Key_Down, Key_Insert, Key_Delete, Key_Home, Key_End,
	Key_Page_Up, Key_Page_Down,

	Key_Space, Key_Enter, Key_Escape, Key_Tab, Key_Backspace, Key_Menu, Key_Print_Screen,
	Key_Pause, Key_Caps_Lock, Key_Scroll_Lock, Key_Num_Lock,

	Key_Left_Shift, Key_Right_Shift, Key_Left_Ctrl, Key_Right_Ctrl, Key_Left_Alt, Key_Right_Alt,
	Key_Left_Super, Key_Right_Super,

	Key_Minus, Key_Equals, Key_Left_Bracket, Key_Right_Bracket, Key_Backslash, Key_Semicolon,
	Key_Apostrophe, Key_Grave, Key_Comma, Key_Period, Key_Slash, Key_ISO_Backslash,

	Key_Numpad_0, Key_Numpad_1, Key_Numpad_2, Key_Numpad_3, Key_Numpad_4, Key_Numpad_5,
	Key_Numpad_6, Key_Numpad_7, Key_Numpad_8, Key_Numpad_9, Key_Numpad_Divide,
	Key_Numpad_Multiply, Key_Numpad_Minus, Key_Numpad_Plus, Key_Numpad_Enter, Key_Numpad_Period,
	Key_Numpad_Equals,

	Mouse_Left, Mouse_Right, Mouse_Middle,

	Pad_South, Pad_East, Pad_West, Pad_North, Pad_Back, Pad_Guide, Pad_Start,

	Pad_Left, Pad_Right, Pad_Up, Pad_Down,
	Pad_Left_Shoulder, Pad_Right_Shoulder,
	Pad_Left_Stick_Click, Pad_Right_Stick_Click,

	Pad_Left_Paddle_1, Pad_Right_Paddle_1, Pad_Left_Paddle_2, Pad_Right_Paddle_2,
	Pad_Touchpad_Click,

	Pad_Misc_1, Pad_Misc_2, Pad_Misc_3, Pad_Misc_4, Pad_Misc_5, Pad_Misc_6,

	// Stick_* controls are the left stick's directional axes.
	Stick_Left, Stick_Right, Stick_Up, Stick_Down,
	Right_Stick_Left, Right_Stick_Right, Right_Stick_Up, Right_Stick_Down,
	Pad_Left_Trigger, Pad_Right_Trigger,
}

Action_Binding :: struct {
	action:  Action_Id,
	control: Control,
}

Action_Edge :: enum {
	Pressed,
	Released,
}

Action_Event :: struct {
	action: Action_Id,
	edge:   Action_Edge,
}

Pointer :: struct {
	position: [2]f32, // Logical viewport coordinates.
	inside:   bool,
}

// Native drawable-pixel mouse state captured once per outer frame for debug UIs and
// screen-space tooling (independent of game action bindings and logical viewport letterbox).
Native_Mouse :: struct {
	position:       [2]f32, // Drawable window pixels (matches .Native_Window screen pass).
	inside:         bool,   // True when cursor is inside the focused window.
	left_down:      bool,
	left_pressed:   bool,   // Rising edge on this frame.
	left_released:  bool,   // Falling edge on this frame.
	right_down:     bool,
	right_pressed:  bool,
	right_released: bool,
	wheel_y:        f32,    // Vertical scroll delta accumulated this frame.
}

// Borrowed for one update. Read action values through action_value,
// action_pressed, and action_released.
Input :: struct {
	events:  []Action_Event,
	pointer: Pointer,
	values:  []f32,
}

// Return the current strength of action in input, from 0 to 1.
// Returns 0 if action is out of range.
action_value :: proc(input: Input, action: Action_Id) -> f32 {
	index := int(action)
	if index < 0 || index >= len(input.values) {
		return 0
	}

	return input.values[index]
}

// Return whether action has a press event in this update's input.
action_pressed :: proc(input: Input, action: Action_Id) -> bool {
	for event in input.events {
		if event.action == action && event.edge == .Pressed {
			return true
		}
	}

	return false
}

// Return whether action has a release event in this update's input.
action_released :: proc(input: Input, action: Action_Id) -> bool {
	for event in input.events {
		if event.action == action && event.edge == .Released {
			return true
		}
	}

	return false
}

Input_State :: struct {
	controls:         [Control]f32,
	control_pressed:  bit_set[Control; [3]u64],
	bindings:         []Action_Binding,
	values:           []f32,
	pending:          [dynamic]Action_Event,
	pointer:          Pointer,
	consumed_pointer: Pointer,
	native_mouse:     Native_Mouse,
}

// Allocate action_count values and clone bindings into state using allocator.
// Returns false if allocation fails. The caller must release state with input_destroy.
input_init :: proc(
	state: ^Input_State,
	action_count: int,
	bindings: []Action_Binding,
	allocator: mem.Allocator,
) -> bool {
	values, values_err := make([]f32, action_count, allocator)
	if values_err != nil {
		return false
	}

	cloned_bindings, bindings_err := slice.clone(bindings, allocator)
	if bindings_err != nil {
		delete(values, allocator)
		return false
	}

	state.values = values
	state.bindings = cloned_bindings
	state.pending.allocator = allocator
	return true
}

// Release the action values, copied bindings, and event buffer owned by state.
input_destroy :: proc(state: ^Input_State, allocator: mem.Allocator) {
	delete(state.pending)
	delete(state.bindings, allocator)
	delete(state.values, allocator)
	state^ = {}
}

// Record control strength and queue action edges. Alternate bindings for the
// same action combine by taking the strongest active control.
input_set_control :: proc(state: ^Input_State, control: Control, strength: f32) {
	prev := state.controls[control]
	if prev == strength {
		return
	}

	if prev <= 0 && strength > 0 {
		state.control_pressed += {control}
	}
	state.controls[control] = strength

	for binding in state.bindings {
		if binding.control != control {
			continue
		}

		value: f32
		for candidate in state.bindings {
			if candidate.action == binding.action {
				value = max(value, state.controls[candidate.control])
			}
		}

		index := int(binding.action)
		was_held := state.values[index] > 0
		is_held := value > 0
		state.values[index] = value

		if was_held != is_held {
			edge := Action_Edge.Pressed if is_held else .Released
			append(&state.pending, Action_Event{binding.action, edge})
		}
	}
}

// Borrow the current values and ordered transitions from state for one update.
input_snapshot :: proc(state: ^Input_State) -> Input {
	return {events = state.pending[:], pointer = state.pointer, values = state.values}
}

// Borrow the current values and ordered transitions from state with an explicit
// per-tick pointer sample (used to subdivide pointer motion across catch-up ticks).
input_snapshot_for_tick :: proc(state: ^Input_State, pointer: Pointer) -> Input {
	return {events = state.pending[:], pointer = pointer, values = state.values}
}

// Compute the pointer sample for tick_index (0-based) within a batch of tick_count
// catch-up updates so continuous pointer motion does not collapse onto one tick.
input_pointer_for_tick :: proc(state: ^Input_State, tick_index, tick_count: int) -> Pointer {
	if tick_count <= 1 || !state.pointer.inside || !state.consumed_pointer.inside {
		return state.pointer
	}

	t := f32(tick_index + 1) / f32(tick_count)
	start := state.consumed_pointer.position
	end := state.pointer.position
	return {position = start + (end - start) * t, inside = true}
}

// Clear action edges after a tick or while gameplay input is suspended.
input_discard_events :: proc(state: ^Input_State) {
	clear(&state.pending)
}

// Forget held controls, queued edges, and pointer focus when the window loses focus.
input_clear :: proc(state: ^Input_State) {
	state.controls = {}
	state.control_pressed = {}
	for &value in state.values {
		value = 0
	}

	input_discard_events(state)
	state.pointer = {}
	state.consumed_pointer = {}
	state.native_mouse = {}
}

// Convert a signed stick sample to [-1, 1], with a center dead zone and
// proportional travel outside it.
stick_strength :: proc(sample: i16) -> f32 {
	DEAD_ZONE :: f32(0.2)

	scale := f32(32768) if sample < 0 else f32(32767)
	normalized := f32(sample) / scale
	magnitude := max(abs(normalized) - DEAD_ZONE, 0) / (1 - DEAD_ZONE)

	return -magnitude if normalized < 0 else magnitude
}
