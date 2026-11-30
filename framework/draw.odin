package framework

import "core:fmt"
import sdl "vendor:sdl3"

// Borrowed drawing context passed to the game for one draw call.
Draw :: distinct rawptr

Color :: [4]u8

Rect :: struct {
    x, y: f32,
    w, h: f32,
}

// Clear draw's current target to color. Returns whether the operation succeeded.
clear_screen :: proc(draw: Draw, color: Color) -> bool {
    renderer := (^sdl.Renderer)(rawptr(draw))

    return sdl_check(sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]), "Set clear color") &&
           sdl_check(sdl.RenderClear(renderer), "Clear window")
}

// Fill rect in logical canvas coordinates with color on draw's current target.
// Returns whether the operation succeeded.
draw_rect :: proc(draw: Draw, rect: Rect, color: Color) -> bool {
    renderer := (^sdl.Renderer)(rawptr(draw))
    bounds := sdl.FRect{rect.x, rect.y, rect.w, rect.h}

    return sdl_check(sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]), "Set rectangle color") &&
           sdl_check(sdl.RenderFillRect(renderer, &bounds), "Draw rectangle")
}

// Draw small diagnostic text at position in logical canvas pixels on draw.
// Returns whether the operation succeeded.
draw_debug_text :: proc(draw: Draw, position: [2]f32, text: string, color: Color) -> bool {
    renderer := (^sdl.Renderer)(rawptr(draw))
    label := fmt.ctprintf("%s", text)

    return sdl_check(sdl.SetRenderDrawColor(renderer, color[0], color[1], color[2], color[3]), "Set text color") &&
           sdl_check(sdl.RenderDebugText(renderer, position[0], position[1], label), "Draw debug text")
}
