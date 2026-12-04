// M0 acceptance example for SDL's atlas batching, fragment shaders,
// transparency order, and render-to-texture support.

package main

import "core:fmt"
import "core:os"
import "core:strconv"
import sdl "vendor:sdl3"

EXPECTED_SDL_VERSION :: 3004018
WIDTH :: 640
HEIGHT :: 360

Material_Parameters :: struct {
    tint:   [4]f32,
    effect: [4]f32,
}

#assert(size_of(Material_Parameters) == 32)
#assert(offset_of(Material_Parameters, tint) == 0)
#assert(offset_of(Material_Parameters, effect) == 16)

Options :: struct {
    test:       bool,
    hidden:     bool,
    capture:    bool,
    frames:     int,
    shader:     string,
    screenshot: string,
    driver:     string,
}

// Reports SDL's last error for a failed operation. Returns the original SDL result.
check :: proc(ok: bool, operation: string) -> bool {
    if !ok {
        fmt.eprintf("%s: %s\n", operation, sdl.GetError())
    }
    return ok
}

// Reads the example's command-line options. Returns false after reporting an invalid argument.
parse_options :: proc() -> (options: Options, ok: bool) {
    options.driver = "direct3d12"

    for i := 1; i < len(os.args); i += 1 {
        arg := os.args[i]

        switch arg {
        case "--hidden":
            options.hidden = true
        case "--capture":
            options.capture = true
        case "--test":
            options.test = true
            options.frames = 1
        case "--frames", "--shader", "--screenshot", "--driver":
            if i + 1 == len(os.args) {
                fmt.eprintf("Missing value for %s\n", arg)
                return {}, false
            }
            i += 1
            value := os.args[i]

            switch arg {
            case "--frames":
                n, valid := strconv.parse_int(value)
                if !valid || n < 1 {
                    fmt.eprintln("--frames must be a positive integer")
                    return {}, false
                }
                options.frames = n
            case "--shader":
                options.shader = value
            case "--screenshot":
                options.screenshot = value
            case "--driver":
                options.driver = value
            }
        case:
            fmt.eprintf("Unknown argument: %s\n", arg)
            return {}, false
        }
    }

    return options, true
}

// Uploads the four-color fixture atlas to renderer. The caller owns the texture.
// Returns nil if texture creation or upload fails.
make_atlas :: proc(renderer: ^sdl.Renderer) -> ^sdl.Texture {
    pixels: [64 * 64][4]u8
    colors := [4][4]u8{
        {255, 0, 0, 255},
        {0, 255, 0, 255},
        {0, 0, 255, 255},
        {255, 255, 255, 255},
    }

    for y in 0..<64 {
        for x in 0..<64 {
            pixels[y * 64 + x] = colors[(y / 32) * 2 + x / 32]
        }
    }

    texture := sdl.CreateTexture(renderer, .RGBA32, .STATIC, 64, 64)
    if texture == nil {
        check(false, "Create atlas")
        return nil
    }

    if !check(sdl.UpdateTexture(texture, nil, &pixels[0], 64 * 4), "Upload atlas") ||
       !check(sdl.SetTextureScaleMode(texture, .NEAREST), "Set atlas sampling") ||
       !check(sdl.SetTextureBlendMode(texture, sdl.BLENDMODE_BLEND), "Set atlas blending") {
        sdl.DestroyTexture(texture)
        return nil
    }

    return texture
}

// Draws a zero-based atlas region from texture into destination on renderer.
// Destination coordinates are in target pixels. Returns whether SDL queued the draw.
draw_region :: proc(renderer: ^sdl.Renderer, texture: ^sdl.Texture, region: int, destination: sdl.FRect) -> bool {
    source := sdl.FRect{f32(region % 2 * 32), f32(region / 2 * 32), 32, 32}
    destination_rect := destination

    return check(sdl.RenderTexture(renderer, texture, &source, &destination_rect), "Draw atlas region")
}

// Draws the M0 scene to renderer's active target using the fixture atlas and material.
// Returns false if an SDL call fails.
draw_scene :: proc(renderer: ^sdl.Renderer, atlas: ^sdl.Texture, material: ^sdl.GPURenderState) -> bool {
    if !check(sdl.SetGPURenderState(renderer, nil), "Reset material") ||
       !check(sdl.SetRenderDrawColor(renderer, 16, 20, 28, 255), "Set background") ||
       !check(sdl.RenderClear(renderer), "Clear target") {
        return false
    }

    // These adjacent calls differ only in source UVs and destination vertices.
    for i in 0..<8 {
        if !draw_region(renderer, atlas, i % 4, {24 + f32(i) * 72, 48, 56, 56}) {
            return false
        }
    }

    if !check(sdl.SetGPURenderState(renderer, material), "Bind material") {
        return false
    }

    parameters := Material_Parameters{tint = {1, 0, 0, 1}}
    if !check(sdl.SetGPURenderStateFragmentUniforms(material, 0, &parameters, size_of(parameters)), "Set red material") ||
       !draw_region(renderer, atlas, 3, {24, 152, 56, 56}) {
        return false
    }

    // SDL must finish queued use of the old uniforms before this mutation.
    parameters.tint = {0, 1, 0, 1}
    if !check(sdl.SetGPURenderStateFragmentUniforms(material, 0, &parameters, size_of(parameters)), "Set green material") ||
       !draw_region(renderer, atlas, 3, {104, 152, 56, 56}) ||
       !check(sdl.SetGPURenderState(renderer, nil), "Reset material") {
        return false
    }

    if !draw_region(renderer, atlas, 0, {24, 248, 56, 56}) ||
       !check(sdl.SetTextureAlphaMod(atlas, 128), "Set transparency") ||
       !draw_region(renderer, atlas, 2, {52, 276, 56, 56}) ||
       !check(sdl.SetTextureAlphaMod(atlas, 255), "Reset transparency") {
        return false
    }

    if !check(sdl.SetRenderDrawColor(renderer, 220, 228, 240, 255), "Set text color") {
        return false
    }

    return check(sdl.RenderDebugText(renderer, 24, 24, "ATLAS: EIGHT REGIONS, ONE TEXTURE"), "Draw label") &&
           check(sdl.RenderDebugText(renderer, 24, 128, "MATERIAL: INDEPENDENT UNIFORMS"), "Draw label") &&
           check(sdl.RenderDebugText(renderer, 24, 224, "TRANSPARENCY: SUBMISSION ORDER"), "Draw label") &&
           check(sdl.RenderDebugText(renderer, 200, 280, "SDL GPU / DIRECT3D 12"), "Draw label") &&
           check(sdl.RenderDebugText(renderer, 200, 300, "SCENE RENDERED THROUGH A TEXTURE"), "Draw label") &&
           check(sdl.RenderDebugText(renderer, 200, 320, "ESC: CLOSE"), "Draw label")
}

// Runs the M0 renderer example using options. Returns false if setup, drawing, or a check fails.
run :: proc(options: Options) -> bool {
    // M0 acceptance capture starts before GPU device creation.
    if options.capture {
        object, api := capture_setup()
        if object == nil {
            return false
        }
        defer sdl.UnloadObject(object)

        // TriggerCapture records between the next two presentation calls.
        api.trigger_capture()
    }

    version := sdl.GetVersion()
    if version != EXPECTED_SDL_VERSION {
        fmt.eprintf("SDL runtime mismatch: expected %d, loaded %d. Rebuild with the pinned toolchain.\n", EXPECTED_SDL_VERSION, version)
        return false
    }

    if !check(sdl.Init({.VIDEO}), "Initialize SDL video") {
        return false
    }
    defer sdl.Quit()

    driver := fmt.ctprintf("%s", options.driver)
    device := sdl.CreateGPUDevice({.DXIL}, ODIN_DEBUG, driver)
    if device == nil {
        fmt.eprintf("Cannot create GPU driver '%s' with DXIL support: %s. Check your GPU/driver supports Direct3D 12.\n", options.driver, sdl.GetError())
        return false
    }
    defer sdl.DestroyGPUDevice(device)

    if string(sdl.GetGPUDeviceDriver(device)) != options.driver {
        fmt.eprintln("SDL selected an unexpected GPU driver.")
        return false
    }

    flags: sdl.WindowFlags = {.RESIZABLE}
    if options.test || options.hidden {
        flags = {.HIDDEN}
    }

    window := sdl.CreateWindow("MonOdin - Renderer", WIDTH, HEIGHT, flags)
    if window == nil {
        check(false, "Create window")
        return false
    }
    defer sdl.DestroyWindow(window)

    renderer := sdl.CreateGPURenderer(device, window)
    if renderer == nil {
        check(false, "Create GPU-backed 2D renderer")
        return false
    }
    defer sdl.DestroyRenderer(renderer)

    if string(sdl.GetRendererName(renderer)) != "gpu" {
        fmt.eprintln("The selected renderer is not SDL's GPU-backed 2D renderer.")
        return false
    }

    fmt.printf("Odin: %s\nSDL runtime: %d\nRenderer: %s\nGPU driver: %s\n",
               ODIN_VERSION, version, sdl.GetRendererName(renderer), sdl.GetGPUDeviceDriver(device))
    properties := sdl.GetGPUDeviceProperties(device)
    fmt.printf("GPU: %s\n", sdl.GetStringProperty(properties, sdl.PROP_GPU_DEVICE_NAME_STRING, "unknown"))

    if !check(sdl.SetRenderVSync(renderer, 1), "Enable vsync") {
        return false
    }

    atlas := make_atlas(renderer)
    if atlas == nil {
        return false
    }
    defer sdl.DestroyTexture(atlas)

    target := sdl.CreateTexture(renderer, .RGBA32, .TARGET, WIDTH, HEIGHT)
    if target == nil {
        check(false, "Create render texture")
        return false
    }
    defer sdl.DestroyTexture(target)

    if !check(sdl.SetTextureBlendMode(target, sdl.BLENDMODE_NONE), "Set target blending") ||
       !check(sdl.SetTextureScaleMode(target, .NEAREST), "Set target sampling") {
        return false
    }

    shader_path := options.shader
    if shader_path == "" {
        shader_path = fmt.tprintf("%sshaders/material.dxil", sdl.GetBasePath())
    }
    code, read_error := os.read_entire_file(shader_path, context.allocator)
    if read_error != nil {
        fmt.eprintf("Cannot read shader %s: %v. Run scripts/shader-build.ps1.\n", shader_path, read_error)
        return false
    }
    defer delete(code)

    shader := sdl.CreateGPUShader(device, {
        code_size = uint(len(code)),
        code = raw_data(code),
        entrypoint = "main",
        format = {.DXIL},
        stage = .FRAGMENT,
        num_samplers = 1,
        num_uniform_buffers = 1,
    })
    if shader == nil {
        check(false, "Create fragment shader")
        return false
    }
    defer sdl.ReleaseGPUShader(device, shader)

    material := sdl.CreateGPURenderState(renderer, {fragment_shader = shader})
    if material == nil {
        check(false, "Create material state")
        return false
    }
    defer sdl.DestroyGPURenderState(material)

    frame := 0
    running := true
    for running {
        event: sdl.Event
        for sdl.PollEvent(&event) {
            if event.type == .QUIT || (event.type == .KEY_DOWN && event.key.key == sdl.K_ESCAPE) {
                running = false
            }
        }

        if !running {
            break
        }

        if !check(sdl.SetRenderTarget(renderer, target), "Begin scene target") ||
           !draw_scene(renderer, atlas, material) ||
           !check(sdl.SetRenderTarget(renderer, nil), "End scene target") {
            return false
        }

        if !check(sdl.SetRenderLogicalPresentation(renderer, WIDTH, HEIGHT, .LETTERBOX), "Set presentation") ||
           !check(sdl.SetRenderDrawColor(renderer, 0, 0, 0, 255), "Set window clear") ||
           !check(sdl.RenderClear(renderer), "Clear window") ||
           !check(sdl.RenderTexture(renderer, target, nil, nil), "Present scene texture") {
            return false
        }

        // Read back the first frame only for the M0 pixel checks or a requested screenshot.
        if frame == 0 && (options.test || options.screenshot != "") {
            if !inspect_first_frame(renderer, options.test, options.screenshot) {
                return false
            }
        }

        if !check(sdl.RenderPresent(renderer), "Present window") {
            return false
        }

        frame += 1
        if options.frames > 0 && frame >= options.frames {
            break
        }
    }

    fmt.printf("Rendered %d frame(s).\n", frame)
    return true
}

main :: proc() {
    options, valid := parse_options()
    if !valid || !run(options) {
        os.exit(1)
    }
}
