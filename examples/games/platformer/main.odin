package main

import "../../../framework"
import "core:os"

// Run the playable MonOdin Platformer showcase (LDtk map + swept AABB controller + live inspector).
// Pass `--verify` to run the standalone LDtk importer and platformer acceptance suite headlessly.
main :: proc() {
	for arg in os.args[1:] {
		if arg == "--verify" {
			os.exit(run_platformer_verify())
		}
	}

	bindings := [?]framework.Action_Binding{
		{framework.Action_Id(Action.Left), .Key_Left},
		{framework.Action_Id(Action.Left), .Key_A},
		{framework.Action_Id(Action.Left), .Pad_Left},
		{framework.Action_Id(Action.Left), .Stick_Left},
		{framework.Action_Id(Action.Right), .Key_Right},
		{framework.Action_Id(Action.Right), .Key_D},
		{framework.Action_Id(Action.Right), .Pad_Right},
		{framework.Action_Id(Action.Right), .Stick_Right},
		{framework.Action_Id(Action.Down), .Key_Down},
		{framework.Action_Id(Action.Down), .Key_S},
		{framework.Action_Id(Action.Down), .Pad_Down},
		{framework.Action_Id(Action.Down), .Stick_Down},
		{framework.Action_Id(Action.Jump), .Key_Space},
		{framework.Action_Id(Action.Jump), .Key_Z},
		{framework.Action_Id(Action.Jump), .Key_W},
		{framework.Action_Id(Action.Jump), .Key_Up},
		{framework.Action_Id(Action.Jump), .Pad_South},
		{framework.Action_Id(Action.Reset), .Key_R},
		{framework.Action_Id(Action.Reset), .Pad_Back},
		{framework.Action_Id(Action.Toggle_Render_Mode), .Key_M},
		{framework.Action_Id(Action.Toggle_Integer_Scale), .Key_I},
		{framework.Action_Id(Action.Toggle_Diagnostics), .Key_F3},
		{framework.Action_Id(Action.Toggle_Inspector), .Key_F4},
		{framework.Action_Id(Action.Reload_All), .Key_F5},
		{framework.Action_Id(Action.Quit), .Key_Escape},
	}

	game := framework.Game(Platformer_State){
		init     = init,
		update   = update,
		draw     = draw,
		shutdown = shutdown,
	}

	cfg := framework.Run_Config{
		title          = "MonOdin Platformer (LDtk + Swept AABB + Inspector)",
		width          = 1152,
		height         = 648,
		logical_width  = VIEW_W,
		logical_height = VIEW_H,
		window_mode    = .Windowed,
		render_mode    = .Direct,
		integer_scale  = true,
		default_filter = .Nearest,
		tick_hz        = 60,
		action_count   = len(Action),
		bindings       = bindings[:],
	}

	if !framework.run(game, cfg) {
		os.exit(1)
	}
}
