package imgui_impl_sdlrenderer3

import imgui "../"
import sdl "vendor:sdl3"

when      ODIN_OS == .Windows { foreign import lib "../imgui_windows_x64.lib" }
else when ODIN_OS == .Linux   { foreign import lib "../imgui_linux_x64.a" }
else when ODIN_OS == .Darwin  {
	when ODIN_ARCH == .amd64 { foreign import lib "../imgui_darwin_x64.a" } else { foreign import lib "../imgui_darwin_arm64.a" }
}

// imgui_impl_sdlrenderer3.h
// Last checked `v1.93.0-docking` (420f179)
@(link_prefix="ImGui_ImplSDLRenderer3_")
foreign lib {
	Init           :: proc(renderer: ^sdl.Renderer) -> bool ---
	Shutdown       :: proc() ---
	NewFrame       :: proc() ---
	RenderDrawData :: proc(draw_data: ^imgui.DrawData, renderer: ^sdl.Renderer) ---

	// Called by Init/NewFrame/Shutdown
	CreateDeviceObjects  :: proc() ---
	DestroyDeviceObjects :: proc() ---

	// (Advanced) Use e.g. if you need to precisely control the timing of texture updates (e.g. for staged rendering), by setting ImDrawData::Textures = nullptr to handle this manually.
	UpdateTexture :: proc(tex: ^imgui.TextureData) ---
}

// [BETA] Selected render state data shared with callbacks.
// This is temporarily stored in GetPlatformIO().Renderer_RenderState during the ImGui_ImplSDLRenderer3_RenderDrawData() call.
// (Please open an issue if you feel you need access to more data)
RenderState :: struct {
	Renderer:         ^sdl.Renderer,
	CurrentScaleMode: sdl.ScaleMode, // Current scale mode during render. Set to SDL_SCALEMODE_INVALID to use "SetSamplerFromTex" mode.
}

@(link_prefix="ImGui_ImplSDLRenderer3_")
foreign lib {
	GetRenderState :: proc "contextless" () -> ^RenderState ---
}
