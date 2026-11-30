package main

import "../framework"
import "core:os"

// Register the brick-breaker lifecycle and run it through the framework.
main :: proc() {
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
		{framework.Action_Id(Action.Reset), .Key_R},
		{framework.Action_Id(Action.Reset), .Pad_South},
		{framework.Action_Id(Action.Pause), .Key_P},
		{framework.Action_Id(Action.Pause), .Pad_Start},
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
		width          = 1920,
		height         = 1080,
		tick_hz        = 144,
		logical_width  = GAME_WIDTH,
		logical_height = GAME_HEIGHT,
		window_mode    = .Windowed,
		render_mode    = .Direct,
		integer_scale  = false,
		action_count   = len(Action),
		bindings       = bindings[:],
	}

	if !framework.run(game, config) {
		os.exit(1)
	}
}
