// M0 acceptance checks for atlas sampling, independent material uniforms,
// transparency order, and render target compositing.

package main

import "core:c"
import "core:fmt"
import sdl "vendor:sdl3"

// Reads renderer's first composited frame. When test is true, checks the fixture
// pixels. A non-empty screenshot path receives a PNG. Returns false on any failure.
inspect_first_frame :: proc(renderer: ^sdl.Renderer, test: bool, screenshot: string) -> bool {
    surface := sdl.RenderReadPixels(renderer, nil)
    if surface == nil {
        check(false, "Read rendered frame")
        return false
    }
    defer sdl.DestroySurface(surface)

    valid := true
    if test {
        if surface.w != WIDTH || surface.h != HEIGHT {
            fmt.eprintln("Unexpected test drawable size. Pixel checks require 640x360.")
            valid = false
        } else {
            valid = verify_pixels(surface)
        }
    }

    if screenshot != "" {
        saved := sdl.SavePNG(surface, fmt.ctprintf("%s", screenshot))
        valid = check(saved, "Save screenshot") && valid
    }

    return valid
}

Pixel_Check :: struct {
    name:     string,
    x, y:     c.int,
    expected: [4]u8,
}

// Compares samples from surface with the expected fixture colors.
// Returns false if a pixel differs beyond the tolerance or cannot be read.
verify_pixels :: proc(surface: ^sdl.Surface) -> bool {
    checks := [?]Pixel_Check{
        {"atlas red", 40, 64, {255, 0, 0, 255}},
        {"atlas green", 112, 64, {0, 255, 0, 255}},
        {"atlas blue", 184, 64, {0, 0, 255, 255}},
        {"atlas white", 256, 64, {255, 255, 255, 255}},
        {"red uniform retained", 40, 168, {255, 0, 0, 255}},
        {"green uniform applied", 120, 168, {0, 255, 0, 255}},
        {"alpha ordering", 64, 288, {127, 0, 128, 255}},
        {"background", 620, 340, {16, 20, 28, 255}},
    }

    passed := true
    for test in checks {
        actual: [4]u8
        read_ok := sdl.ReadSurfacePixel(surface, test.x, test.y, &actual[0], &actual[1], &actual[2], &actual[3])
        if !check(read_ok, "Read test pixel") {
            return false
        }

        matches := true
        for channel in 0..<4 {
            if abs(int(actual[channel]) - int(test.expected[channel])) > 2 {
                matches = false
            }
        }

        if matches {
            fmt.printf("PASS %s\n", test.name)
        } else {
            fmt.eprintf("FAIL %s: expected %v, got %v\n", test.name, test.expected, actual)
            passed = false
        }
    }

    return passed
}
