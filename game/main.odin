package main

import "../framework"
import "core:os"

// Minimal MonOdin starter template entry point.
// Delete the `examples/` directory whenever you are ready to build your own game here.
main :: proc() {
	bindings := [?]framework.Action_Binding {
		{framework.Action_Id(Action.Toggle_Diagnostics), .Key_F3},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(Game_State) {
		init     = init,
		update   = update,
		draw     = draw,
		shutdown = shutdown,
	}
	config := framework.Run_Config {
		title          = "MonOdin App",
		width          = 1280,
		height         = 720,
		tick_hz        = 60,
		logical_width  = LOGICAL_WIDTH,
		logical_height = LOGICAL_HEIGHT,
		window_mode    = .Windowed,
		render_mode    = .Direct,
		integer_scale  = false,
		default_filter = .Nearest,
		action_count   = len(Action),
		bindings       = bindings[:],
	}

	if !framework.run(game, config) {
		os.exit(1)
	}
}
