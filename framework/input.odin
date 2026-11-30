package framework

import "core:mem"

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

Action_Edge :: enum { Pressed, Released }

Action_Event :: struct {
    action: Action_Id,
    edge:   Action_Edge,
}

Pointer :: struct {
    position: [2]f32, // Logical canvas coordinates.
    inside:   bool,
}

// Borrowed for one update. Read action values through action_value.
Input :: struct {
    events:  []Action_Event,
    pointer: Pointer,
    values:  []f32,
}

// Return the current strength of action in input, from 0 to 1.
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

Input_State :: struct {
    controls: [Control]f32,
    bindings: []Action_Binding,
    values:   []f32,
    pending:  [dynamic]Action_Event,
    pointer:  Pointer,
}

// Allocate action_count values with allocator and borrow bindings for this state.
input_init :: proc(state: ^Input_State, action_count: int, bindings: []Action_Binding, allocator: mem.Allocator) -> bool {
    values, err := make([]f32, action_count, allocator)
    if err != nil {
        return false
    }

    state.values = values
    state.bindings = bindings
    state.pending.allocator = allocator
    return true
}

// Release the action values and event buffer owned by state.
input_destroy :: proc(state: ^Input_State, allocator: mem.Allocator) {
    delete(state.pending)
    delete(state.values, allocator)
    state^ = {}
}

// Record control strength and queue action edges. Alternate bindings for the
// same action combine by taking the strongest active control.
input_set_control :: proc(state: ^Input_State, control: Control, strength: f32) {
    if state.controls[control] == strength {
        return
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

// Clear action edges after a tick or while gameplay input is suspended.
input_discard_events :: proc(state: ^Input_State) {
    clear(&state.pending)
}

// Forget held controls, queued edges, and pointer focus when the window loses focus.
input_clear :: proc(state: ^Input_State) {
    state.controls = {}
    for &value in state.values {
        value = 0
    }

    input_discard_events(state)
    state.pointer = {}
}

// Remove framework-owned action events from state. Return true for an odd
// number of presses so two pause toggles in one frame cancel each other.
input_take_toggle :: proc(state: ^Input_State, action: Action_Id) -> bool {
    toggle := false
    count := 0

    for event in state.pending {
        if event.action == action {
            if event.edge == .Pressed {
                toggle = !toggle
            }
        } else {
            state.pending[count] = event
            count += 1
        }
    }

    resize(&state.pending, count)
    return toggle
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
