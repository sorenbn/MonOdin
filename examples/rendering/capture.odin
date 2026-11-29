// Optional M0 acceptance tooling for inspecting SDL's GPU draw calls.

package main

import "core:fmt"
import sdl "vendor:sdl3"

// Prefix of RenderDoc's versioned 1.0 API, through TriggerCapture.
// Field order is fixed by renderdoc_app.h; later versions append fields.
Capture_API :: struct {
    get_api_version: rawptr,
    set_capture_option_u32: rawptr,
    set_capture_option_f32: rawptr,
    get_capture_option_u32: rawptr,
    get_capture_option_f32: rawptr,
    set_focus_toggle_keys: rawptr,
    set_capture_keys: rawptr,
    get_overlay_bits: rawptr,
    mask_overlay_bits: proc "c" (and_mask, or_mask: u32),
    remove_hooks: rawptr,
    unload_crash_handler: rawptr,
    set_capture_file_path: rawptr,
    get_capture_file_path: rawptr,
    get_num_captures: rawptr,
    get_capture: rawptr,
    trigger_capture: proc "c" (),
}

// Returns the RenderDoc module and capture API, or two nil values on failure.
// The caller releases the module after the capture work is finished.
capture_setup :: proc() -> (object: ^sdl.SharedObject, api: ^Capture_API) {
    object = sdl.LoadObject("renderdoc.dll")
    if object == nil {
        fmt.eprintln("Capture requires RenderDoc injection. Launch the example under RenderDoc with --capture.")
        return nil, nil
    }

    symbol := sdl.LoadFunction(object, "RENDERDOC_GetAPI")
    if symbol == nil {
        sdl.UnloadObject(object)
        fmt.eprintln("RenderDoc_GetAPI is unavailable.")
        return nil, nil
    }

    get_api := cast(proc "c" (version: i32, result: ^^Capture_API) -> i32)symbol
    if get_api(10000, &api) != 1 {
        sdl.UnloadObject(object)
        fmt.eprintln("RenderDoc API 1.0 is unavailable.")
        return nil, nil
    }

    api.mask_overlay_bits(0, 0)
    return
}
