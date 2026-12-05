package framework

import imgui "../third_party/imgui"
import imgui_sdl3 "../third_party/imgui/imgui_impl_sdl3"
import imgui_sdlrenderer3 "../third_party/imgui/imgui_impl_sdlrenderer3"
import sdl "vendor:sdl3"

when !DEV_TOOLS_ENABLED {
	_ :: imgui.Vec2
	_ :: imgui_sdl3.GamepadMode
	_ :: imgui_sdlrenderer3.RenderState
}

// Callback invoked once per frame inside Host's active Dear ImGui frame when DEV_TOOLS_ENABLED is true.
ImGui_Draw_Proc :: #type proc(user_data: rawptr, host: ^Host)

// Host-owned Dear ImGui backend state (active only when DEV_TOOLS_ENABLED is true).
ImGui_State :: struct {
	initialized:      bool,
	wants_mouse:      bool,
	wants_keyboard:   bool,
	wants_text_input: bool,
	draw_user_data:   rawptr,
	draw_cb:          ImGui_Draw_Proc,
}

// Register an optional custom Dear ImGui draw callback invoked each frame inside Host's ImGui pass.
// Pass nil to detach. No-op when DEV_TOOLS_ENABLED is false.
set_imgui_draw_callback :: proc(host: ^Host, user_data: rawptr, cb: ImGui_Draw_Proc) {
	when DEV_TOOLS_ENABLED {
		if host != nil {
			host.imgui.draw_user_data = user_data
			host.imgui.draw_cb = cb
		}
	} else {
		_ = host
		_ = user_data
		_ = cb
	}
}

// Return whether Dear ImGui currently captures pointer input (hovering or dragging a dev window/widget).
// Always returns false when DEV_TOOLS_ENABLED is false.
imgui_wants_mouse :: proc(host: ^Host) -> bool {
	when DEV_TOOLS_ENABLED {
		return host != nil && host.imgui.initialized && host.imgui.wants_mouse
	} else {
		_ = host
		return false
	}
}

// Return whether Dear ImGui currently captures keyboard input (e.g. editing a numeric or text field).
// Always returns false when DEV_TOOLS_ENABLED is false.
imgui_wants_keyboard :: proc(host: ^Host) -> bool {
	when DEV_TOOLS_ENABLED {
		return host != nil && host.imgui.initialized && host.imgui.wants_keyboard
	} else {
		_ = host
		return false
	}
}

// Apply a clean dark Slate/Sky-Blue MonOdin visual style to the active ImGui context.
imgui_apply_monodin_style :: proc(scale: f32) {
	when DEV_TOOLS_ENABLED {
		imgui.StyleColorsDark()
		style := imgui.GetStyle()
		style.WindowRounding = 6
		style.ChildRounding = 4
		style.FrameRounding = 4
		style.PopupRounding = 4
		style.GrabRounding = 3
		style.TabRounding = 4
		style.ScrollbarRounding = 6
		style.WindowBorderSize = 1
		style.FrameBorderSize = 1
		style.WindowPadding = {10, 10}
		style.FramePadding = {6, 4}
		style.ItemSpacing = {8, 5}

		colors := &style.Colors
		colors[imgui.Col.WindowBg] = {0.06, 0.08, 0.12, 0.94}
		colors[imgui.Col.ChildBg] = {0.08, 0.10, 0.15, 0.70}
		colors[imgui.Col.PopupBg] = {0.07, 0.09, 0.14, 0.96}
		colors[imgui.Col.Border] = {0.22, 0.28, 0.38, 0.80}
		colors[imgui.Col.FrameBg] = {0.13, 0.16, 0.22, 1.00}
		colors[imgui.Col.FrameBgHovered] = {0.18, 0.23, 0.32, 1.00}
		colors[imgui.Col.FrameBgActive] = {0.22, 0.30, 0.42, 1.00}
		colors[imgui.Col.TitleBg] = {0.08, 0.11, 0.16, 1.00}
		colors[imgui.Col.TitleBgActive] = {0.11, 0.15, 0.22, 1.00}
		colors[imgui.Col.Header] = {0.16, 0.25, 0.38, 0.85}
		colors[imgui.Col.HeaderHovered] = {0.22, 0.36, 0.54, 0.90}
		colors[imgui.Col.HeaderActive] = {0.26, 0.45, 0.68, 1.00}
		colors[imgui.Col.Button] = {0.16, 0.21, 0.30, 1.00}
		colors[imgui.Col.ButtonHovered] = {0.22, 0.32, 0.46, 1.00}
		colors[imgui.Col.ButtonActive] = {0.26, 0.42, 0.62, 1.00}
		colors[imgui.Col.SliderGrab] = {0.28, 0.68, 0.96, 1.00}
		colors[imgui.Col.SliderGrabActive] = {0.42, 0.78, 1.00, 1.00}
		colors[imgui.Col.CheckMark] = {0.28, 0.78, 0.96, 1.00}
		colors[imgui.Col.Tab] = {0.12, 0.16, 0.24, 1.00}
		colors[imgui.Col.TabHovered] = {0.20, 0.34, 0.52, 1.00}
		colors[imgui.Col.TabSelected] = {0.18, 0.30, 0.46, 1.00}

		s := clamp(scale, f32(1.0), f32(3.0))
		imgui.Style_ScaleAllSizes(style, s)
		style.FontScaleDpi = s
	} else {
		_ = scale
	}
}

// Initialize Dear ImGui with SDL3 + SDL_Renderer3 on host when DEV_TOOLS_ENABLED is true.
// Skips initialization for hidden headless verification windows to avoid unnecessary overhead.
imgui_backend_init :: proc(host: ^Host, hidden: bool) -> bool {
	when DEV_TOOLS_ENABLED {
		if host == nil || hidden || host.platform.window == nil || host.platform.renderer == nil {
			return true
		}

		imgui.CHECKVERSION()
		if imgui.CreateContext() == nil {
			return false
		}

		io := imgui.GetIO()
		io.ConfigFlags += {.NavEnableKeyboard}
		io.IniFilename = nil
		io.ConfigDragClickToInputText = true

		scale := sdl.GetWindowDisplayScale(host.platform.window)
		if scale <= 0 {
			scale = 1
		}
		imgui_apply_monodin_style(scale)

		if !imgui_sdl3.InitForSDLRenderer(host.platform.window, host.platform.renderer) {
			imgui.DestroyContext()
			return false
		}
		if !imgui_sdlrenderer3.Init(host.platform.renderer) {
			imgui_sdl3.Shutdown()
			imgui.DestroyContext()
			return false
		}

		host.imgui.initialized = true
		return true
	} else {
		_ = host
		_ = hidden
		return true
	}
}

// Shut down Dear ImGui and release its SDL3 / SDL_Renderer3 backend resources cleanly.
imgui_backend_shutdown :: proc(host: ^Host) {
	when DEV_TOOLS_ENABLED {
		if host == nil || !host.imgui.initialized {
			return
		}
		imgui_sdlrenderer3.Shutdown()
		imgui_sdl3.Shutdown()
		imgui.DestroyContext()
		host.imgui = {}
	} else {
		_ = host
	}
}

// Forward one polled SDL3 event into Dear ImGui and refresh input capture flags.
imgui_backend_process_event :: proc(im: ^ImGui_State, event: ^sdl.Event) {
	when DEV_TOOLS_ENABLED {
		if im == nil || !im.initialized || event == nil {
			return
		}
		_ = imgui_sdl3.ProcessEvent(event)
		io := imgui.GetIO()
		im.wants_mouse = io.WantCaptureMouse
		im.wants_keyboard = io.WantCaptureKeyboard
		im.wants_text_input = io.WantTextInput
	} else {
		_ = im
		_ = event
	}
}

// Run one Dear ImGui frame (drawing the F4 Inspector and any registered custom dev UI)
// and render directly onto Host's SDL_Renderer backbuffer.
imgui_backend_render_frame :: proc(host: ^Host) {
	when DEV_TOOLS_ENABLED {
		if host == nil || !host.imgui.initialized || host.modal_redraw_active {
			return
		}

		any_ui := (host.overlays_enabled && host.inspector.open) || host.imgui.draw_cb != nil
		if !any_ui {
			host.imgui.wants_mouse = false
			host.imgui.wants_keyboard = false
			host.imgui.wants_text_input = false
			return
		}

		imgui_sdlrenderer3.NewFrame()
		imgui_sdl3.NewFrame()
		imgui.NewFrame()

		if host.overlays_enabled && host.inspector.open {
			inspector_draw_imgui(host)
		}
		if host.imgui.draw_cb != nil {
			host.imgui.draw_cb(host.imgui.draw_user_data, host)
		}

		io := imgui.GetIO()
		host.imgui.wants_mouse = io.WantCaptureMouse
		host.imgui.wants_keyboard = io.WantCaptureKeyboard
		host.imgui.wants_text_input = io.WantTextInput

		imgui.Render()

		renderer := host.platform.renderer
		_ = sdl.SetGPURenderState(renderer, nil)
		_ = sdl.SetRenderTarget(renderer, nil)
		_ = sdl.SetRenderViewport(renderer, nil)
		_ = sdl.SetRenderClipRect(renderer, nil)
		_ = sdl.SetRenderScale(renderer, io.DisplayFramebufferScale.x, io.DisplayFramebufferScale.y)
		imgui_sdlrenderer3.RenderDrawData(imgui.GetDrawData(), renderer)
		_ = sdl.SetRenderScale(renderer, 1, 1)
	} else {
		_ = host
	}
}
