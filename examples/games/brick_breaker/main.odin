package main

import "../../../framework"
import "core:os"

// Register the brick-breaker lifecycle and run it through the framework.
// Passing `--verify` executes the standalone M8 gameplay acceptance suite in a hidden window.
main :: proc() {
	for arg in os.args[1:] {
		if arg == "--verify" {
			os.exit(run_m8_verify())
		}
	}

	bindings := [?]framework.Action_Binding {
		{framework.Action_Id(Action.Left), .Key_Left},
		{framework.Action_Id(Action.Left), .Key_A},
		{framework.Action_Id(Action.Left), .Pad_Left},
		{framework.Action_Id(Action.Left), .Stick_Left},
		{framework.Action_Id(Action.Right), .Key_Right},
		{framework.Action_Id(Action.Right), .Key_D},
		{framework.Action_Id(Action.Right), .Pad_Right},
		{framework.Action_Id(Action.Right), .Stick_Right},
		{framework.Action_Id(Action.Pointer), .Mouse_Left},
		{framework.Action_Id(Action.Launch), .Key_Space},
		{framework.Action_Id(Action.Launch), .Pad_South},
		{framework.Action_Id(Action.Reset), .Key_R},
		{framework.Action_Id(Action.Reset), .Pad_Back},
		{framework.Action_Id(Action.Pause), .Key_P},
		{framework.Action_Id(Action.Pause), .Pad_Start},
		{framework.Action_Id(Action.Toggle_Fog), .Key_F},
		{framework.Action_Id(Action.Toggle_Render_Mode), .Key_M},
		{framework.Action_Id(Action.Toggle_Integer_Scale), .Key_I},
		{framework.Action_Id(Action.Toggle_Fullscreen), .Key_F11},
		{framework.Action_Id(Action.Toggle_Diagnostics), .Key_F3},
		{framework.Action_Id(Action.Toggle_Inspector), .Key_F4},
		{framework.Action_Id(Action.Reload_Assets), .Key_F5},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(Game_State) {
		init     = init,
		update   = update,
		draw     = draw,
		shutdown = shutdown,
	}
	config := framework.Run_Config {
		title          = "MonOdin Brick Breaker",
		width          = 1280,
		height         = 720,
		tick_hz        = 60,
		logical_width  = GAME_WIDTH,
		logical_height = GAME_HEIGHT,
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
