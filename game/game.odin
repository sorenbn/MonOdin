package main

import "../framework"

LOGICAL_WIDTH :: 640
LOGICAL_HEIGHT :: 360

Action :: enum {
	Toggle_Diagnostics,
	Quit,
}

Game_State :: struct {
	camera:           framework.Camera,
	show_diagnostics: bool,
}

// Initialize application state and resources owned across world resets.
init :: proc(state: ^Game_State, host: ^framework.Host) -> bool {
	_ = host
	state.camera = framework.Camera{}
	return true
}

// Advance fixed-step simulation by tick.dt seconds.
update :: proc(state: ^Game_State, host: ^framework.Host, tick: framework.Tick) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit(host)
		return true
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Toggle_Diagnostics)) {
		state.show_diagnostics = !state.show_diagnostics
	}

	return true
}

// Render the world pass and native-resolution UI pass for the current frame.
draw :: proc(
	state: ^Game_State,
	host: ^framework.Host,
	target: ^framework.Draw,
	frame: framework.Frame,
) -> bool {
	_ = frame

	if !framework.begin_world_pass(target, state.camera, {17, 24, 39, 255}) {
		return false
	}

	// Draw sprites, shapes, or world-space text here.

	if !framework.end_world_pass(target) {
		return false
	}

	if !framework.begin_screen_pass(target, .Logical_Viewport) {
		return false
	}

	font := framework.host_default_font(host)
	accent := framework.Color{97, 218, 199, 255}
	ink := framework.Color{216, 228, 244, 255}
	muted := framework.Color{148, 163, 184, 255}
	shadow := framework.Color{8, 12, 20, 220}

	if !framework.draw_text(target, font, {LOGICAL_WIDTH * 0.5, 140}, "MONODIN", {scale = 3.0, color = accent, align = .Center, shadow_color = shadow}) ||
	   !framework.draw_text(target, font, {LOGICAL_WIDTH * 0.5, 182}, "Starter template ready. Edit game/game.odin to begin.", {scale = 1.25, color = ink, align = .Center}) ||
	   !framework.draw_text(target, font, {LOGICAL_WIDTH * 0.5, 204}, "F3: Toggle Diagnostics   |   Esc: Quit", {scale = 1.0, color = muted, align = .Center}) {
		return false
	}

	if !framework.end_screen_pass(target) {
		return false
	}

	if !framework.draw_reload_error_banner(target, host) {
		return false
	}

	if state.show_diagnostics {
		return framework.draw_diagnostics_overlay(target, host)
	}

	return true
}

// Release application-owned resources before Host shuts down.
shutdown :: proc(state: ^Game_State, host: ^framework.Host) {
	_ = state
	framework.release_world_assets(host)
	framework.reset_world_memory(framework.host_allocators(host))
}
