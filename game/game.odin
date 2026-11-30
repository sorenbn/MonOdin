package main

import "../framework"
import "core:fmt"

GAME_WIDTH :: 640
GAME_HEIGHT :: 360
PADDLE_WIDTH :: f32(46)
PADDLE_HEIGHT :: f32(6)
PADDLE_SPEED :: f32(160)

Action :: enum {
	Left,
	Right,
	Pointer,
	Reset,
	Pause,
	Quit,
}

Game_State :: struct {
	world:  ^World_State,
	paused: bool,
}

World_State :: struct {
	paddle_x:          f32,
	previous_paddle_x: f32,
}

// Initialize the brick-breaker world using allocators.world_allocator.
// state points to the game's zeroed storage.
// Returns false if the world could not be allocated.
init :: proc(state: ^Game_State, allocators: ^framework.Game_Allocators) -> bool {
	return reset_world(state, allocators)
}

// Replace the current world in game using allocators.world_allocator. Returns false
// if the new world could not be allocated.
reset_world :: proc(game: ^Game_State, allocators: ^framework.Game_Allocators) -> bool {
	game.world = nil
	framework.reset_world_memory(allocators)

	world, err := new(World_State, allocators.world_allocator)
	if err != nil {
		fmt.eprintf("Could not allocate the brick-breaker world: %v\n", err)
		return false
	}

	world.paddle_x = GAME_WIDTH / 2
	world.previous_paddle_x = world.paddle_x
	game.world = world
	return true
}

// Handle game input, then advance the paddle by tick.dt while play is active.
// state points to the current game. Returns false if a world reset fails.
update :: proc(
	state: ^Game_State,
	allocators: ^framework.Game_Allocators,
	tick: framework.Tick,
) -> bool {
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Quit)) {
		framework.request_quit()
		return true
	}

	world := state.world
	if framework.action_pressed(tick.input, framework.Action_Id(Action.Pause)) {
		state.paused = !state.paused
		world.previous_paddle_x = world.paddle_x
		return true
	}
	if state.paused {
		return true
	}

	if framework.action_pressed(tick.input, framework.Action_Id(Action.Reset)) {
		return reset_world(state, allocators)
	}

	world.previous_paddle_x = world.paddle_x

	mouse_drag := framework.action_value(tick.input, framework.Action_Id(Action.Pointer)) > 0
	if mouse_drag && tick.input.pointer.inside {
		world.paddle_x = tick.input.pointer.position[0]
	} else {
		right := framework.action_value(tick.input, framework.Action_Id(Action.Right))
		left := framework.action_value(tick.input, framework.Action_Id(Action.Left))
		world.paddle_x += (right - left) * PADDLE_SPEED * tick.dt
	}

	world.paddle_x = clamp(world.paddle_x, PADDLE_WIDTH / 2, GAME_WIDTH - PADDLE_WIDTH / 2)
	return true
}

// Draw the paddle from state on target, interpolating with frame.alpha.
// Returns false if a draw operation fails.
draw :: proc(state: ^Game_State, target: framework.Draw, frame: framework.Frame) -> bool {
	world := state.world
	x := world.previous_paddle_x + (world.paddle_x - world.previous_paddle_x) * frame.alpha
	paddle := framework.Rect{x - PADDLE_WIDTH / 2, GAME_HEIGHT - 21, PADDLE_WIDTH, PADDLE_HEIGHT}

	if !framework.clear_screen(target, {17, 24, 39, 255}) ||
	   !framework.draw_rect(target, paddle, {97, 218, 199, 255}) {
		return false
	}

	ink := framework.Color{206, 218, 234, 255}
	if !framework.draw_debug_text(target, {12, 12}, "BRICK BREAKER", ink) ||
	   !framework.draw_debug_text(target, {12, 24}, "Arrows / A D / gamepad / mouse drag", ink) ||
	   !framework.draw_debug_text(target, {12, 36}, "P or Start: Pause   R or South: Reset", ink) {
		return false
	}

	if state.paused || frame.paused {
		return framework.draw_debug_text(target, {296, 167}, "PAUSED", ink)
	}

	return true
}

// Release game-owned world state before the framework destroys the world arena.
// state points to game storage and may be only partially initialized.
shutdown :: proc(state: ^Game_State, allocators: ^framework.Game_Allocators) {
	state.world = nil
	framework.reset_world_memory(allocators)
}
