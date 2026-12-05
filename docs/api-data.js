window.MONODIN_API = {
    "modules":  [
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "LIVE_RELOAD_ENABLED",
                                            "signature":  "LIVE_RELOAD_ENABLED :: #config(MONODIN_LIVE_RELOAD, ODIN_DEBUG)",
                                            "doc":  "Compile-time switch controlling file watching and live hot-reload polling across\nshaders, textures/atlases, configs, and WAV audio.\nEnabled by default in Debug builds (ODIN_DEBUG) and compiled out in Release builds.\nOpt in for a Release build with `-define:MONODIN_LIVE_RELOAD=true` (or `build.ps1 -LiveReload`).",
                                            "line":  13,
                                            "kind":  "const",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DEV_TOOLS_ENABLED",
                                            "signature":  "DEV_TOOLS_ENABLED :: #config(MONODIN_DEV_TOOLS, ODIN_DEBUG)",
                                            "doc":  "Compile-time switch controlling in-game developer tooling such as the config/entity inspector.\nEnabled by default in Debug builds (ODIN_DEBUG) and compiled out in Release builds.\nOpt in for a Release build with `-define:MONODIN_DEV_TOOLS=true` (or `build.ps1 -DevTools`).",
                                            "line":  18,
                                            "kind":  "const",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Game :: struct($State: typeid) {\n\tinit:     proc(state: ^State, host: ^Host) -\u003e bool,\n\tupdate:   proc(state: ^State, host: ^Host, tick: Tick) -\u003e bool,\n\tdraw:     proc(state: ^State, host: ^Host, draw: ^Draw, frame: Frame) -\u003e bool,\n\tshutdown: proc(state: ^State, host: ^Host),\n}",
                                            "name":  "Game",
                                            "signature":  "Game :: struct($State: typeid) {",
                                            "doc":  "Lifecycle callbacks for a game that defines State.\nEach callback receives a borrowed ^Host handle for engine services.",
                                            "line":  22,
                                            "kind":  "struct",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Window_Mode :: enum {\n\tWindowed,\n\tFullscreen, // Exclusive fullscreen using a display mode.\n\tBorderless_Fullscreen, // Fullscreen at the desktop resolution.\n}",
                                            "name":  "Window_Mode",
                                            "signature":  "Window_Mode :: enum {",
                                            "doc":  "",
                                            "line":  29,
                                            "kind":  "enum",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Render_Mode :: enum {\n\t// Draw directly into the window\u0027s drawable backbuffer for smooth motion and sharp UI.\n\t// Nearest-neighbor sprite filtering can keep pixel art crisp in this mode.\n\tDirect,\n\n\t// Draw the world pass into a texture at the logical resolution, then scale it to the window.\n\t// Screen/UI passes still render directly to the native window backbuffer.\n\tCanvas,\n}",
                                            "name":  "Render_Mode",
                                            "signature":  "Render_Mode :: enum {",
                                            "doc":  "",
                                            "line":  35,
                                            "kind":  "enum",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Run_Config :: struct {\n\ttitle:                         string,\n\twidth, height:                 i32, // Initial window size or requested exclusive resolution.\n\tlogical_width, logical_height: i32, // Game coordinate space. Both zero use width and height.\n\twindow_mode:                   Window_Mode, // Defaults to Windowed.\n\trender_mode:                   Render_Mode, // Defaults to Direct.\n\tinteger_scale:                 bool, // Use whole-number presentation scaling when it fits.\n\tdefault_filter:                Filter_Mode, // Application default texture filter (defaults to Linear).\n\tcanvas_filter:                 Texture_Filter, // Canvas blit filter override (.Default uses Nearest when integer_scale else default_filter).\n\tshader_debounce_ms:            int, // Debounce window for live shader reload in ms (0 selects 75 ms).\n\tasset_debounce_ms:             int, // Debounce window for live texture/atlas reload in ms (0 selects 75 ms).\n\tconfig_debounce_ms:            int, // Debounce window for live config reload in ms (0 selects 75 ms).\n\thidden:                        bool, // Open the window hidden (useful for automated verification).\n\tdisable_audio_device:          bool, // Force the silent no-op audio backend (useful for headless/fallback verification).\n\tdisable_builtin_overlays:      bool, // Set true to opt out of Host-owned F3 diagnostics, reload banner, and F4 inspector overlays.\n\tdiagnostics_hotkey:            Maybe(Control), // Built-in diagnostics overlay hotkey (nil defaults to .Key_F3).\n\tinspector_hotkey:              Maybe(Control), // Built-in inspector hotkey when DEV_TOOLS_ENABLED (nil defaults to .Key_F4).\n\tdiagnostics_anchor:            [2]f32, // Top-left anchor for the built-in diagnostics panel in native pixels ({0, 0} defaults to {10, 10}).\n\ttick_hz:                       int, // Zero selects 60.\n\taction_count:                  int,\n\tbindings:                      []Action_Binding,\n}",
                                            "name":  "Run_Config",
                                            "signature":  "Run_Config :: struct {",
                                            "doc":  "",
                                            "line":  45,
                                            "kind":  "struct",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Tick :: struct {\n\tdt:    f32, // Seconds per fixed update.\n\tinput: Input,\n}",
                                            "name":  "Tick",
                                            "signature":  "Tick :: struct {",
                                            "doc":  "",
                                            "line":  68,
                                            "kind":  "struct",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Frame :: struct {\n\talpha:           f32,\n\tsuspended:       bool, // True when host simulation is suspended (e.g. window unfocused or minimized).\n\tdropped_seconds: f64,\n}",
                                            "name":  "Frame",
                                            "signature":  "Frame :: struct {",
                                            "doc":  "",
                                            "line":  73,
                                            "kind":  "struct",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Host :: struct {\n\tallocators:     Game_Allocators,\n\tworld_arena:    ^mem_virtual.Arena,\n\ttracking:       ^mem.Tracking_Allocator,\n\tplatform:       Platform,\n\ttextures:       Texture_Store,\n\tfonts:          Font_Store,\n\taudio:          Audio_Store,\n\tassets:         Asset_Store,\n\tconfigs:        Config_Store,\n\tmaterials:      Material_Store,\n\tclock:          Tick_Clock,\n\tinput:          Input_State,\n\tdiagnostics:         Diagnostics_State,\n\tinspector:           Inspector_State,\n\tinspector_hooks:     Inspector_Entity_Hooks,\n\timgui:               ImGui_State,\n\toverlays_enabled:    bool,\n\tdiagnostics_visible: bool,\n\tdiagnostics_anchor:  [2]f32,\n\tdiagnostics_hotkey:  Control,\n\tinspector_hotkey:    Control,\n\tlast_frame_ns:       u64,\n\tshow_current:        bool,\n\tquit_requested:      bool,\n\tdraw_active:         bool,\n\tmodal_redraw_active: bool,\n}",
                                            "name":  "Host",
                                            "signature":  "Host :: struct {",
                                            "doc":  "Host owns the platform window, renderer, input, clocks, allocators, and GPU resources.\nBorrowed by game callbacks; do not store pointers to Host past shutdown.",
                                            "line":  81,
                                            "kind":  "struct",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "Modal_Draw_Thunk",
                                            "signature":  "Modal_Draw_Thunk :: #type proc(fn: rawptr, state: rawptr, host: ^Host, draw: ^Draw, frame: Frame) -\u003e bool",
                                            "doc":  "",
                                            "line":  110,
                                            "kind":  "const",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Modal_Redraw_Context :: struct {\n\thost:       ^Host,\n\tstate_ptr:  rawptr,\n\tdraw_fn:    rawptr,\n\tdraw_thunk: Modal_Draw_Thunk,\n\todin_ctx:   runtime.Context,\n}",
                                            "name":  "Modal_Redraw_Context",
                                            "signature":  "Modal_Redraw_Context :: struct {",
                                            "doc":  "",
                                            "line":  112,
                                            "kind":  "struct",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "modal_resize_event_watch",
                                            "signature":  "modal_resize_event_watch :: proc \"c\" (userdata: rawptr, event: ^sdl.Event) -\u003e bool",
                                            "doc":  "SDL event watcher that redraws the current frame (without advancing simulation) on\nWINDOW_EXPOSED events delivered during Win32\u0027s modal drag/resize loop.",
                                            "line":  122,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "request_quit",
                                            "signature":  "request_quit :: proc(host: ^Host)",
                                            "doc":  "Request a clean exit from host\u0027s active run loop.\nThe current game callback continues until it returns.",
                                            "line":  177,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_allocators",
                                            "signature":  "host_allocators :: proc(host: ^Host) -\u003e ^Game_Allocators",
                                            "doc":  "Return the persistent and world allocators owned by host.",
                                            "line":  184,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_viewport",
                                            "signature":  "host_viewport :: proc(host: ^Host) -\u003e Presentation_Viewport",
                                            "doc":  "Return the current presentation viewport in drawable window pixels.",
                                            "line":  189,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_logical_size",
                                            "signature":  "host_logical_size :: proc(host: ^Host) -\u003e [2]i32",
                                            "doc":  "Return the active logical coordinate dimensions {width, height}.",
                                            "line":  194,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_window_pixels",
                                            "signature":  "host_window_pixels :: proc(host: ^Host) -\u003e [2]i32",
                                            "doc":  "Return the current window drawable size in physical pixels.",
                                            "line":  199,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_native_mouse",
                                            "signature":  "host_native_mouse :: proc(host: ^Host) -\u003e Native_Mouse",
                                            "doc":  "Return the current frame\u0027s native drawable-pixel mouse state (position, left/right\nbutton edges, and vertical wheel delta) matching .Native_Pixels screen passes.",
                                            "line":  205,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_render_mode",
                                            "signature":  "host_render_mode :: proc(host: ^Host) -\u003e Render_Mode",
                                            "doc":  "Return the currently configured render mode (.Direct or .Canvas).",
                                            "line":  210,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_integer_scale",
                                            "signature":  "host_integer_scale :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Return whether integer scaling is currently enabled on host.",
                                            "line":  215,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_base_path",
                                            "signature":  "host_base_path :: proc(host: ^Host) -\u003e string",
                                            "doc":  "Return the directory containing the running executable (with a trailing separator),\nuseful for locating packaged shaders or assets regardless of the working directory.",
                                            "line":  221,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_window_mode",
                                            "signature":  "host_window_mode :: proc(host: ^Host) -\u003e Window_Mode",
                                            "doc":  "Return the currently configured window mode.",
                                            "line":  227,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_render_mode",
                                            "signature":  "set_render_mode :: proc(host: ^Host, mode: Render_Mode) -\u003e bool",
                                            "doc":  "Switch host\u0027s render mode (.Direct or .Canvas) outside an active draw callback.\nReturns false if called during draw or if the canvas texture cannot be created.",
                                            "line":  233,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_integer_scale",
                                            "signature":  "set_integer_scale :: proc(host: ^Host, enabled: bool)",
                                            "doc":  "Enable or disable integer-scale presentation on host and refresh the viewport.",
                                            "line":  243,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_canvas_filter",
                                            "signature":  "set_canvas_filter :: proc(host: ^Host, filter: Texture_Filter) -\u003e bool",
                                            "doc":  "Set the canvas blit filter override on host (.Default, .Nearest, or .Linear).\nReturns false if updating the active canvas texture fails.",
                                            "line":  249,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_window_mode",
                                            "signature":  "set_window_mode :: proc(host: ^Host, mode: Window_Mode) -\u003e bool",
                                            "doc":  "Switch host\u0027s window mode (.Windowed, .Fullscreen, or .Borderless_Fullscreen).\nReturns false if SDL rejects the display mode transition.",
                                            "line":  255,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Frame_Result :: enum {\n\tContinue,\n\tQuit,\n\tFailed,\n}",
                                            "name":  "Frame_Result",
                                            "signature":  "Frame_Result :: enum {",
                                            "doc":  "",
                                            "line":  259,
                                            "kind":  "enum",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "run",
                                            "signature":  "run :: proc(game: Game($State), config: Run_Config) -\u003e bool",
                                            "doc":  "Run game on the main thread with config until the window closes or the game requests quit.\nThe framework allocates a zeroed State and passes it to each callback alongside ^Host.\nOnce init is called, shutdown runs even if init fails. Returns success on a clean exit.\nIn debug builds, returns false if any persistent allocation is leaked or freed invalidly.",
                                            "line":  269,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "validate_run",
                                            "signature":  "validate_run :: proc(game: Game($State), config: Run_Config) -\u003e bool",
                                            "doc":  "Check game callbacks plus config dimensions, timing,\nand action indices. Returns false and reports the first invalid setting.",
                                            "line":  316,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "run_game",
                                            "signature":  "run_game :: proc(\n\tgame: Game($State),\n\tconfig: Run_Config,\n\tallocator: mem.Allocator,\n\ttracking: ^mem.Tracking_Allocator,\n) -\u003e bool",
                                            "doc":  "Run the validated game with allocator as the default for persistent storage.\nHost owns the platform, texture store, input state, and active world arena.\nReturns false if startup or any frame fails.",
                                            "line":  350,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "run_frame",
                                            "signature":  "run_frame :: proc(\n\thost: ^Host,\n\tgame: Game($State),\n\tconfig: Run_Config,\n\tstate: ^State,\n) -\u003e Frame_Result",
                                            "doc":  "Poll host input, advance the game\u0027s fixed updates, and present one frame.\nFrame scratch in context.temp_allocator is reset on return, including when\ndrawing is skipped. Returns whether the main loop should continue, quit, or fail.",
                                            "line":  482,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "advance_game",
                                            "signature":  "advance_game :: proc(\n\thost: ^Host,\n\tgame: Game($State),\n\tconfig: Run_Config,\n\tstate: ^State,\n\telapsed: u64,\n\tfocus_changed: bool,\n\tmodal_stall: bool,\n) -\u003e (\n\tFrame,\n\tint,\n\tbool,\n)",
                                            "doc":  "Advance game using the measured elapsed time and host interruption flags.\nResets accumulated wall time on host suspension, focus transitions, or modal\nOS stalls without firing catch-up bursts or recording false dropped time.\nReturns draw interpolation data, executed tick count, and whether updates succeeded.",
                                            "line":  605,
                                            "kind":  "proc",
                                            "file":  "runtime.odin"
                                        },
                                        {
                                            "body":  "Game_Allocators :: struct {\n    // Use for data that survives world resets, such as settings and shared caches.\n    // Free or delete each allocation with this allocator when its owner is done.\n    persistent_allocator: mem.Allocator,\n\n    // Use for entities and other data owned by the active world.\n    // Reclaim these allocations together with reset_world_memory.\n    world_allocator: mem.Allocator,\n}",
                                            "name":  "Game_Allocators",
                                            "signature":  "Game_Allocators :: struct {",
                                            "doc":  "Allocator handles borrowed by the game\u0027s lifecycle callbacks.",
                                            "line":  6,
                                            "kind":  "struct",
                                            "file":  "memory.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "reset_world_memory",
                                            "signature":  "reset_world_memory :: proc(allocators: ^Game_Allocators)",
                                            "doc":  "Reset allocators.world_allocator after releasing resources owned by the world.\nDiscard all pointers, slices, and strings backed by the arena after this call.",
                                            "line":  18,
                                            "kind":  "proc",
                                            "file":  "memory.odin"
                                        }
                                    ],
                        "title":  "Core Runtime, Memory \u0026 Time",
                        "files":  [
                                      "runtime.odin",
                                      "memory.odin",
                                      "time.odin"
                                  ],
                        "id":  "core",
                        "desc":  "Host lifecycle loop, Game callbacks, persistent/world/temp allocators, and fixed-step tick scheduling."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "Action_Id",
                                            "signature":  "Action_Id :: distinct int",
                                            "doc":  "",
                                            "line":  6,
                                            "kind":  "type",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "Control :: enum {\n\tKey_A, Key_B, Key_C, Key_D, Key_E, Key_F, Key_G, Key_H, Key_I, Key_J, Key_K, Key_L, Key_M,\n\tKey_N, Key_O, Key_P, Key_Q, Key_R, Key_S, Key_T, Key_U, Key_V, Key_W, Key_X, Key_Y, Key_Z,\n\n\tKey_0, Key_1, Key_2, Key_3, Key_4, Key_5, Key_6, Key_7, Key_8, Key_9,\n\n\tKey_F1, Key_F2, Key_F3, Key_F4, Key_F5, Key_F6,\n\tKey_F7, Key_F8, Key_F9, Key_F10, Key_F11, Key_F12,\n\n\tKey_Left, Key_Right, Key_Up, Key_Down, Key_Insert, Key_Delete, Key_Home, Key_End,\n\tKey_Page_Up, Key_Page_Down,\n\n\tKey_Space, Key_Enter, Key_Escape, Key_Tab, Key_Backspace, Key_Menu, Key_Print_Screen,\n\tKey_Pause, Key_Caps_Lock, Key_Scroll_Lock, Key_Num_Lock,\n\n\tKey_Left_Shift, Key_Right_Shift, Key_Left_Ctrl, Key_Right_Ctrl, Key_Left_Alt, Key_Right_Alt,\n\tKey_Left_Super, Key_Right_Super,\n\n\tKey_Minus, Key_Equals, Key_Left_Bracket, Key_Right_Bracket, Key_Backslash, Key_Semicolon,\n\tKey_Apostrophe, Key_Grave, Key_Comma, Key_Period, Key_Slash, Key_ISO_Backslash,\n\n\tKey_Numpad_0, Key_Numpad_1, Key_Numpad_2, Key_Numpad_3, Key_Numpad_4, Key_Numpad_5,\n\tKey_Numpad_6, Key_Numpad_7, Key_Numpad_8, Key_Numpad_9, Key_Numpad_Divide,\n\tKey_Numpad_Multiply, Key_Numpad_Minus, Key_Numpad_Plus, Key_Numpad_Enter, Key_Numpad_Period,\n\tKey_Numpad_Equals,\n\n\tMouse_Left, Mouse_Right, Mouse_Middle,\n\n\tPad_South, Pad_East, Pad_West, Pad_North, Pad_Back, Pad_Guide, Pad_Start,\n\n\tPad_Left, Pad_Right, Pad_Up, Pad_Down,\n\tPad_Left_Shoulder, Pad_Right_Shoulder,\n\tPad_Left_Stick_Click, Pad_Right_Stick_Click,\n\n\tPad_Left_Paddle_1, Pad_Right_Paddle_1, Pad_Left_Paddle_2, Pad_Right_Paddle_2,\n\tPad_Touchpad_Click,\n\n\tPad_Misc_1, Pad_Misc_2, Pad_Misc_3, Pad_Misc_4, Pad_Misc_5, Pad_Misc_6,\n\n\t// Stick_* controls are the left stick\u0027s directional axes.\n\tStick_Left, Stick_Right, Stick_Up, Stick_Down,\n\tRight_Stick_Left, Right_Stick_Right, Right_Stick_Up, Right_Stick_Down,\n\tPad_Left_Trigger, Pad_Right_Trigger,\n}",
                                            "name":  "Control",
                                            "signature":  "Control :: enum {",
                                            "doc":  "Keyboard controls identify physical key positions. Gamepad face buttons\nare named by position, and both sticks and triggers report analog strength.",
                                            "line":  10,
                                            "kind":  "enum",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "Action_Binding :: struct {\n\taction:  Action_Id,\n\tcontrol: Control,\n}",
                                            "name":  "Action_Binding",
                                            "signature":  "Action_Binding :: struct {",
                                            "doc":  "",
                                            "line":  55,
                                            "kind":  "struct",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "Action_Edge :: enum {\n\tPressed,\n\tReleased,\n}",
                                            "name":  "Action_Edge",
                                            "signature":  "Action_Edge :: enum {",
                                            "doc":  "",
                                            "line":  60,
                                            "kind":  "enum",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "Action_Event :: struct {\n\taction: Action_Id,\n\tedge:   Action_Edge,\n}",
                                            "name":  "Action_Event",
                                            "signature":  "Action_Event :: struct {",
                                            "doc":  "",
                                            "line":  65,
                                            "kind":  "struct",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "Pointer :: struct {\n\tposition: [2]f32, // Logical viewport coordinates.\n\tinside:   bool,\n}",
                                            "name":  "Pointer",
                                            "signature":  "Pointer :: struct {",
                                            "doc":  "",
                                            "line":  70,
                                            "kind":  "struct",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "Native_Mouse :: struct {\n\tposition:       [2]f32, // Drawable window pixels (matches .Native_Window screen pass).\n\tinside:         bool,   // True when cursor is inside the focused window.\n\tleft_down:      bool,\n\tleft_pressed:   bool,   // Rising edge on this frame.\n\tleft_released:  bool,   // Falling edge on this frame.\n\tright_down:     bool,\n\tright_pressed:  bool,\n\tright_released: bool,\n\twheel_y:        f32,    // Vertical scroll delta accumulated this frame.\n}",
                                            "name":  "Native_Mouse",
                                            "signature":  "Native_Mouse :: struct {",
                                            "doc":  "Native drawable-pixel mouse state captured once per outer frame for debug UIs and\nscreen-space tooling (independent of game action bindings and logical viewport letterbox).",
                                            "line":  77,
                                            "kind":  "struct",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "Input :: struct {\n\tevents:  []Action_Event,\n\tpointer: Pointer,\n\tvalues:  []f32,\n}",
                                            "name":  "Input",
                                            "signature":  "Input :: struct {",
                                            "doc":  "Borrowed for one update. Read action values through action_value,\naction_pressed, and action_released.",
                                            "line":  91,
                                            "kind":  "struct",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "action_value",
                                            "signature":  "action_value :: proc(input: Input, action: Action_Id) -\u003e f32",
                                            "doc":  "Return the current strength of action in input, from 0 to 1.\nReturns 0 if action is out of range.",
                                            "line":  99,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "action_pressed",
                                            "signature":  "action_pressed :: proc(input: Input, action: Action_Id) -\u003e bool",
                                            "doc":  "Return whether action has a press event in this update\u0027s input.",
                                            "line":  109,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "action_released",
                                            "signature":  "action_released :: proc(input: Input, action: Action_Id) -\u003e bool",
                                            "doc":  "Return whether action has a release event in this update\u0027s input.",
                                            "line":  120,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "Input_State :: struct {\n\tcontrols:         [Control]f32,\n\tcontrol_pressed:  bit_set[Control; [3]u64],\n\tbindings:         []Action_Binding,\n\tvalues:           []f32,\n\tpending:          [dynamic]Action_Event,\n\tpointer:          Pointer,\n\tconsumed_pointer: Pointer,\n\tnative_mouse:     Native_Mouse,\n}",
                                            "name":  "Input_State",
                                            "signature":  "Input_State :: struct {",
                                            "doc":  "",
                                            "line":  130,
                                            "kind":  "struct",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "input_init",
                                            "signature":  "input_init :: proc(\n\tstate: ^Input_State,\n\taction_count: int,\n\tbindings: []Action_Binding,\n\tallocator: mem.Allocator,\n) -\u003e bool",
                                            "doc":  "Allocate action_count values and clone bindings into state using allocator.\nReturns false if allocation fails. The caller must release state with input_destroy.",
                                            "line":  143,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "input_destroy",
                                            "signature":  "input_destroy :: proc(state: ^Input_State, allocator: mem.Allocator)",
                                            "doc":  "Release the action values, copied bindings, and event buffer owned by state.",
                                            "line":  167,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "input_set_control",
                                            "signature":  "input_set_control :: proc(state: ^Input_State, control: Control, strength: f32)",
                                            "doc":  "Record control strength and queue action edges. Alternate bindings for the\nsame action combine by taking the strongest active control.",
                                            "line":  176,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "input_snapshot",
                                            "signature":  "input_snapshot :: proc(state: ^Input_State) -\u003e Input",
                                            "doc":  "Borrow the current values and ordered transitions from state for one update.",
                                            "line":  212,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "input_snapshot_for_tick",
                                            "signature":  "input_snapshot_for_tick :: proc(state: ^Input_State, pointer: Pointer) -\u003e Input",
                                            "doc":  "Borrow the current values and ordered transitions from state with an explicit\nper-tick pointer sample (used to subdivide pointer motion across catch-up ticks).",
                                            "line":  218,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "input_pointer_for_tick",
                                            "signature":  "input_pointer_for_tick :: proc(state: ^Input_State, tick_index, tick_count: int) -\u003e Pointer",
                                            "doc":  "Compute the pointer sample for tick_index (0-based) within a batch of tick_count\ncatch-up updates so continuous pointer motion does not collapse onto one tick.",
                                            "line":  224,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "input_discard_events",
                                            "signature":  "input_discard_events :: proc(state: ^Input_State)",
                                            "doc":  "Clear action edges after a tick or while gameplay input is suspended.",
                                            "line":  236,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "input_clear",
                                            "signature":  "input_clear :: proc(state: ^Input_State)",
                                            "doc":  "Forget held controls, queued edges, and pointer focus when the window loses focus.",
                                            "line":  241,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "stick_strength",
                                            "signature":  "stick_strength :: proc(sample: i16) -\u003e f32",
                                            "doc":  "Convert a signed stick sample to [-1, 1], with a center dead zone and\nproportional travel outside it.",
                                            "line":  256,
                                            "kind":  "proc",
                                            "file":  "input.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MODAL_POLL_STALL_NS",
                                            "signature":  "MODAL_POLL_STALL_NS :: u64(50_000_000)  // 50 ms inside PollEvent indicates an OS modal loop.",
                                            "doc":  "",
                                            "line":  6,
                                            "kind":  "const",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "WINDOW_DRAG_STALL_NS",
                                            "signature":  "WINDOW_DRAG_STALL_NS :: u64(16_000_000) // 16 ms alongside a window move/resize indicates drag stall.",
                                            "doc":  "",
                                            "line":  7,
                                            "kind":  "const",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "Platform :: struct {\n\tinitialized:           bool,\n\twindow:                ^sdl.Window,\n\tdevice:                ^sdl.GPUDevice,\n\trenderer:              ^sdl.Renderer,\n\tcanvas:                ^sdl.Texture,\n\tcanvas_scale_mode:     sdl.ScaleMode,\n\tgamepad:               ^sdl.Gamepad,\n\tgamepad_id:            sdl.JoystickID,\n\twindow_mode:           Window_Mode,\n\trender_mode:           Render_Mode,\n\tlogical_size:          [2]i32,\n\twindowed_size:         [2]i32,\n\twindow_size:           [2]i32,\n\twindow_pixels:         [2]i32,\n\tbackbuffer_size:       [2]i32,\n\tviewport:              Presentation_Viewport,\n\tinteger_scale:         bool,\n\tdefault_filter:        Filter_Mode,\n\tcanvas_filter:         Texture_Filter,\n\tfocused:               bool,\n\thidden:                bool,\n\tin_poll:               bool,\n\tmodal_redraw_occurred: bool,\n}",
                                            "name":  "Platform",
                                            "signature":  "Platform :: struct {",
                                            "doc":  "",
                                            "line":  9,
                                            "kind":  "struct",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "Platform_Events :: struct {\n\tquit:          bool,\n\tfocus_changed: bool,\n\tmodal_stall:   bool,\n}",
                                            "name":  "Platform_Events",
                                            "signature":  "Platform_Events :: struct {",
                                            "doc":  "",
                                            "line":  35,
                                            "kind":  "struct",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sdl_check",
                                            "signature":  "sdl_check :: proc(ok: bool, operation: string) -\u003e bool",
                                            "doc":  "Report SDL\u0027s last error when ok is false. Return the original result.",
                                            "line":  42,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_open",
                                            "signature":  "platform_open :: proc(platform: ^Platform, config: Run_Config) -\u003e bool",
                                            "doc":  "Open the SDL window and 2D GPU renderer in platform using config.\nThe caller must close platform, including after a failed open.",
                                            "line":  52,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_refresh_window_metrics",
                                            "signature":  "platform_refresh_window_metrics :: proc(platform: ^Platform) -\u003e bool",
                                            "doc":  "Refresh window point size, drawable pixel size, and the Odin presentation viewport.",
                                            "line":  136,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_draw_viewport",
                                            "signature":  "platform_draw_viewport :: proc(platform: ^Platform) -\u003e Presentation_Viewport",
                                            "doc":  "Return the presentation viewport sized to SDL\u0027s active GPU backbuffer for this frame.\nDuring a resize transition frame, this keeps all GPU viewports within the live\nbackbuffer bounds while still running game.draw without skipping or flashing.",
                                            "line":  163,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_canvas_scale_mode",
                                            "signature":  "platform_canvas_scale_mode :: proc(platform: ^Platform) -\u003e sdl.ScaleMode",
                                            "doc":  "Resolve the SDL scale mode for platform\u0027s logical canvas blit.",
                                            "line":  177,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_apply_canvas_filter",
                                            "signature":  "platform_apply_canvas_filter :: proc(platform: ^Platform) -\u003e bool",
                                            "doc":  "Apply the resolved scale mode to platform.canvas when it exists and changed.",
                                            "line":  190,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_create_canvas",
                                            "signature":  "platform_create_canvas :: proc(platform: ^Platform) -\u003e bool",
                                            "doc":  "Create platform\u0027s logical-resolution canvas render target.",
                                            "line":  209,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_set_render_mode",
                                            "signature":  "platform_set_render_mode :: proc(platform: ^Platform, mode: Render_Mode) -\u003e bool",
                                            "doc":  "Switch platform\u0027s render mode between .Direct and .Canvas, creating or releasing\nthe logical canvas texture as needed.",
                                            "line":  239,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_set_integer_scale",
                                            "signature":  "platform_set_integer_scale :: proc(platform: ^Platform, enabled: bool)",
                                            "doc":  "Update integer scaling preference and recompute platform\u0027s presentation viewport.",
                                            "line":  258,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_set_canvas_filter",
                                            "signature":  "platform_set_canvas_filter :: proc(platform: ^Platform, filter: Texture_Filter) -\u003e bool",
                                            "doc":  "Update the logical canvas blit filter override and apply it if the canvas is active.",
                                            "line":  269,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_set_window_mode",
                                            "signature":  "platform_set_window_mode :: proc(platform: ^Platform, mode: Window_Mode) -\u003e bool",
                                            "doc":  "Switch platform\u0027s window mode (.Windowed, .Fullscreen, or .Borderless_Fullscreen).",
                                            "line":  275,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_enter_fullscreen",
                                            "signature":  "platform_enter_fullscreen :: proc(window: ^sdl.Window, width, height: i32) -\u003e bool",
                                            "doc":  "Enter exclusive fullscreen on window\u0027s display using the closest supported\nmode to width and height in pixels. Returns false if no mode fits or SDL fails.",
                                            "line":  309,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_close",
                                            "signature":  "platform_close :: proc(platform: ^Platform)",
                                            "doc":  "Release platform resources in reverse ownership order, including partial setup.",
                                            "line":  331,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_time",
                                            "signature":  "platform_time :: proc() -\u003e u64",
                                            "doc":  "Return monotonic platform time in nanoseconds.",
                                            "line":  355,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_base_path",
                                            "signature":  "platform_base_path :: proc() -\u003e string",
                                            "doc":  "Return the directory containing the running executable.",
                                            "line":  360,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_drawable",
                                            "signature":  "platform_drawable :: proc(platform: ^Platform) -\u003e bool",
                                            "doc":  "Return whether platform\u0027s window is available for drawing.",
                                            "line":  366,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_idle",
                                            "signature":  "platform_idle :: proc()",
                                            "doc":  "Yield briefly while the render loop has no drawable window.",
                                            "line":  371,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_prepare_draw",
                                            "signature":  "platform_prepare_draw :: proc(platform: ^Platform) -\u003e (ready, ok: bool)",
                                            "doc":  "Prepare platform for a frame draw. ready is false only when the window is\nminimized or has zero drawable pixels; live resizes keep drawing every frame\nwithout presenting un-cleared swapchain buffers.",
                                            "line":  378,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_finish_draw",
                                            "signature":  "platform_finish_draw :: proc(platform: ^Platform) -\u003e bool",
                                            "doc":  "Present platform\u0027s renderer and record the newly sized GPU backbuffer dimensions.\nReturns false on an SDL presentation error.",
                                            "line":  395,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_poll",
                                            "signature":  "platform_poll :: proc(platform: ^Platform, input: ^Input_State, im: ^ImGui_State = nil) -\u003e (Platform_Events, bool)",
                                            "doc":  "Poll platform events in order and apply them to input. Detects Win32 modal\nmove/resize/menu stalls inside PollEvent and keeps viewport and pointer state\nsynchronized with the current window size and DPI.",
                                            "line":  412,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_set_focus",
                                            "signature":  "platform_set_focus :: proc(platform: ^Platform, input: ^Input_State, focused: bool)",
                                            "doc":  "Set platform\u0027s focus state. Clear the held controls and queued edges in input\nwhen the window loses focus.",
                                            "line":  565,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_update_pointer",
                                            "signature":  "platform_update_pointer :: proc(platform: ^Platform, input: ^Input_State)",
                                            "doc":  "Map the current mouse position to platform\u0027s logical viewport coordinates using\nexplicit Odin viewport math (independent of SDL\u0027s transient render-pass state).",
                                            "line":  574,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_open_gamepad",
                                            "signature":  "platform_open_gamepad :: proc(platform: ^Platform, instance: sdl.JoystickID)",
                                            "doc":  "Open instance on platform if it has no active gamepad.",
                                            "line":  603,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "platform_find_gamepad",
                                            "signature":  "platform_find_gamepad :: proc(platform: ^Platform)",
                                            "doc":  "Select the first available gamepad when platform has an empty slot.",
                                            "line":  618,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "Gamepad_Axis_Controls :: struct {\n\tpositive: Control,\n\tnegative: Maybe(Control), // Signed sticks have a negative direction. Triggers have one direction.\n}",
                                            "name":  "Gamepad_Axis_Controls",
                                            "signature":  "Gamepad_Axis_Controls :: struct {",
                                            "doc":  "",
                                            "line":  668,
                                            "kind":  "struct",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "clear_gamepad_input",
                                            "signature":  "clear_gamepad_input :: proc(input: ^Input_State)",
                                            "doc":  "Release every mapped gamepad control in input while keeping keyboard and mouse state.",
                                            "line":  686,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "apply_gamepad_axis_sample",
                                            "signature":  "apply_gamepad_axis_sample :: proc(input: ^Input_State, axis: sdl.GamepadAxis, sample: i16)",
                                            "doc":  "Apply an SDL axis sample to input. Sticks use a dead zone and release the\nopposite direction first. Triggers map their unsigned travel to [0, 1].",
                                            "line":  705,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "pad_control",
                                            "signature":  "pad_control :: proc(button: sdl.GamepadButton) -\u003e (Control, bool)",
                                            "doc":  "Map an SDL gamepad button to its framework control. The second result reports a match.",
                                            "line":  733,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "key_control",
                                            "signature":  "key_control :: proc(key: sdl.Scancode) -\u003e (Control, bool)",
                                            "doc":  "Map an SDL physical key position to its framework control. The second result reports a match.",
                                            "line":  859,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "mouse_control",
                                            "signature":  "mouse_control :: proc(button: u8) -\u003e (Control, bool)",
                                            "doc":  "Return the framework control for a supported SDL mouse button.",
                                            "line":  869,
                                            "kind":  "proc",
                                            "file":  "platform_sdl3.odin"
                                        }
                                    ],
                        "title":  "Platform \u0026 Input",
                        "files":  [
                                      "input.odin",
                                      "platform_sdl3.odin"
                                  ],
                        "id":  "input",
                        "desc":  "SDL3 Direct3D 12 windowing, fullscreen/DPI handling, and unified keyboard, mouse, and gamepad action bindings."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "Flip_Axis :: enum {\n\tHorizontal,\n\tVertical,\n}",
                                            "name":  "Flip_Axis",
                                            "signature":  "Flip_Axis :: enum {",
                                            "doc":  "",
                                            "line":  8,
                                            "kind":  "enum",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "Flip",
                                            "signature":  "Flip :: distinct bit_set[Flip_Axis]",
                                            "doc":  "",
                                            "line":  13,
                                            "kind":  "type",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "Transform :: struct {\n\tposition: [2]f32, // World (Y-up) or screen (Y-down) coordinates where the sprite pivot is placed.\n\tscale:    [2]f32, // Scale multiplier; {0, 0} defaults to {1, 1}.\n\trotation: f32,    // Counter-clockwise radians in World (Y-up) passes; clockwise in Screen (Y-down) passes.\n}",
                                            "name":  "Transform",
                                            "signature":  "Transform :: struct {",
                                            "doc":  "2D placement for a sprite.",
                                            "line":  16,
                                            "kind":  "struct",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "Sprite_Region :: struct {\n\ttexture: Texture_Handle,\n\tsource:  Rect,   // Source rectangle in texture pixels; zero width and height use the full texture.\n\tpivot:   [2]f32, // Pivot offset in source pixels ({w*0.5, h*0.5} is center in both spaces).\n}",
                                            "name":  "Sprite_Region",
                                            "signature":  "Sprite_Region :: struct {",
                                            "doc":  "Reference to a sub-rectangle of a texture atlas.\nsource is in texture pixels (top-left origin). pivot is in source pixels relative to\nthe region\u0027s bottom-left in World (Y-up) passes and top-left in Screen (Y-down) passes.",
                                            "line":  25,
                                            "kind":  "struct",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "Sprite_Draw :: struct {\n\tregion:    Sprite_Region,\n\ttransform: Transform,\n\ttint:      Color,             // RGBA tint multiplier; use WHITE for untinted drawing.\n\tflip:      Flip,              // Optional horizontal and/or vertical UV flip.\n\tfilter:    Texture_Filter,    // .Default uses the texture\u0027s configured filter.\n\tblend:     Maybe(Blend_Mode), // nil uses the texture\u0027s configured blend mode.\n\tmaterial:  Material_Handle,   // Zero value uses SDL\u0027s default batched sprite shader.\n}",
                                            "name":  "Sprite_Draw",
                                            "signature":  "Sprite_Draw :: struct {",
                                            "doc":  "Description of a single sprite draw submission.",
                                            "line":  32,
                                            "kind":  "struct",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "Pass_Kind :: enum {\n\tWorld,\n\tScreen,\n\tTarget,\n}",
                                            "name":  "Pass_Kind",
                                            "signature":  "Pass_Kind :: enum {",
                                            "doc":  "",
                                            "line":  42,
                                            "kind":  "enum",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "Screen_Space :: enum {\n\tLogical_Viewport, // Logical coordinates (0..logical_size) mapped to the playable viewport at native resolution.\n\tNative_Pixels,    // Physical drawable pixels (0..output_size) of the window backbuffer.\n}",
                                            "name":  "Screen_Space",
                                            "signature":  "Screen_Space :: enum {",
                                            "doc":  "Coordinate space used by a native-resolution screen/UI pass.",
                                            "line":  49,
                                            "kind":  "enum",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MAX_PASS_DEPTH",
                                            "signature":  "MAX_PASS_DEPTH :: 8",
                                            "doc":  "",
                                            "line":  54,
                                            "kind":  "const",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "Render_Pass :: struct {\n\tkind:        Pass_Kind,\n\ttarget:      Texture_Handle, // Valid for .Target passes; zero for window backbuffer and internal canvas.\n\tsdl_target:  ^sdl.Texture,   // nil for window backbuffer, platform.canvas for .Canvas world, or user target.\n\ttarget_size: [2]i32,\n\tcamera:      Camera,\n\tuse_camera:  bool,\n\tview_offset: [2]f32,\n\tview_scale:  f32,\n\tclip_rect:   Maybe(Rect),\n\tsnap_pixel:  bool,\n}",
                                            "name":  "Render_Pass",
                                            "signature":  "Render_Pass :: struct {",
                                            "doc":  "",
                                            "line":  56,
                                            "kind":  "struct",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "Draw :: struct {\n\thost:                ^Host,\n\tviewport:            Presentation_Viewport,\n\tpass_stack:          [MAX_PASS_DEPTH]Render_Pass,\n\tpass_depth:          int,\n\tworld_letterbox:     Color,\n\tactive_render_state: ^sdl.GPURenderState,\n\tbackbuffer_touched:  bool,\n\tstats:               Draw_Stats,\n\tlast_batch:          Batch_Key,\n\tsuppress_stats:      bool,\n}",
                                            "name":  "Draw",
                                            "signature":  "Draw :: struct {",
                                            "doc":  "Borrowed per-frame drawing context passed to game.draw.\nUse explicit begin_world_pass / end_world_pass, begin_screen_pass / end_screen_pass,\nand begin_target_pass / end_target_pass calls to structure rendering.",
                                            "line":  72,
                                            "kind":  "struct",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_record_submission",
                                            "signature":  "draw_record_submission :: proc(draw: ^Draw, key: Batch_Key, is_sprite: bool)",
                                            "doc":  "Record one submitted draw operation and increment estimated_batches whenever\npipeline, target, texture, filter, blend, material, or clip state changes.",
                                            "line":  87,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_break_batch",
                                            "signature":  "draw_break_batch :: proc(draw: ^Draw)",
                                            "doc":  "Force the next submission to open a new estimated batch (e.g. after a pass\nswitch or an in-use uniform update that flushes SDL\u0027s render queue).",
                                            "line":  107,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sprite_region",
                                            "signature":  "sprite_region :: proc(\n\ttexture: Texture_Handle,\n\tsource: Rect =",
                                            "doc":  "Construct a Sprite_Region from texture, source rectangle (in texture pixels),\nand pivot (in source pixels relative to source top-left).",
                                            "line":  115,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sprite_region_centered",
                                            "signature":  "sprite_region_centered :: proc(texture: Texture_Handle, source: Rect) -\u003e Sprite_Region",
                                            "doc":  "Construct a Sprite_Region whose pivot is centered at {source.w * 0.5, source.h * 0.5}.",
                                            "line":  124,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_context_begin",
                                            "signature":  "draw_context_begin :: proc(host: ^Host, viewport: Presentation_Viewport) -\u003e Draw",
                                            "doc":  "Initialize a frame Draw context targeting viewport on host.",
                                            "line":  133,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_context_abort",
                                            "signature":  "draw_context_abort :: proc(draw: ^Draw)",
                                            "doc":  "Clean up any open render passes after a failed game.draw so SDL and texture\nbound counts return to a valid state.",
                                            "line":  139,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_clear_material",
                                            "signature":  "draw_clear_material :: proc(draw: ^Draw) -\u003e bool",
                                            "doc":  "Clear any active custom GPU render state on draw so subsequent untextured draws,\ndefault sprites, or canvas composites use SDL\u0027s standard 2D pipeline.",
                                            "line":  163,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_apply_material",
                                            "signature":  "draw_apply_material :: proc(\n\tdraw: ^Draw,\n\tmaterial_handle: Material_Handle,\n\tprimary_texture: Texture_Handle,\n) -\u003e bool",
                                            "doc":  "Bind the GPU render state for sprite_material (or reset to nil for ordinary sprites),\nvalidating primary/extra texture compatibility and uploading uniforms only when dirty.",
                                            "line":  178,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_context_end",
                                            "signature":  "draw_context_end :: proc(draw: ^Draw) -\u003e bool",
                                            "doc":  "Finalize a frame Draw context after game.draw succeeds.\nFails if any render pass was left open. Clears untouched backbuffers to black.",
                                            "line":  247,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_viewport",
                                            "signature":  "draw_viewport :: proc(draw: ^Draw) -\u003e Presentation_Viewport",
                                            "doc":  "Return the active presentation viewport for this frame\u0027s drawing target.",
                                            "line":  274,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_current_pass",
                                            "signature":  "draw_current_pass :: proc(draw: ^Draw) -\u003e ^Render_Pass",
                                            "doc":  "Return the currently active Render_Pass on draw, or nil if no pass is open.",
                                            "line":  279,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_to_sdl_rect",
                                            "signature":  "rect_to_sdl_rect :: proc(r: Rect) -\u003e sdl.Rect",
                                            "doc":  "Convert a float Rect to an integer SDL_Rect rounded to pixel edges.",
                                            "line":  288,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "apply_render_pass",
                                            "signature":  "apply_render_pass :: proc(renderer: ^sdl.Renderer, pass: ^Render_Pass) -\u003e bool",
                                            "doc":  "Bind pass\u0027s SDL render target, viewport, and optional clip rect.",
                                            "line":  297,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "begin_world_pass",
                                            "signature":  "begin_world_pass :: proc(\n\tdraw: ^Draw,\n\tcamera: Camera =",
                                            "doc":  "Begin the top-level world pass using camera.\nIn .Canvas mode, draws target the logical-resolution canvas texture and composite\nonto the window backbuffer during end_world_pass. In .Direct mode, draws target\nthe native window backbuffer clipped to the aspect-preserving viewport.\nMust be closed with end_world_pass. Returns false on misuse or SDL error.",
                                            "line":  326,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "end_world_pass",
                                            "signature":  "end_world_pass :: proc(draw: ^Draw) -\u003e bool",
                                            "doc":  "End the active world pass. In .Canvas mode, composites the logical canvas onto\nthe window backbuffer inside the aspect-preserving presentation viewport.\nReturns false if no world pass is active on top of the stack or SDL fails.",
                                            "line":  439,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "begin_screen_pass",
                                            "signature":  "begin_screen_pass :: proc(\n\tdraw: ^Draw,\n\tspace: Screen_Space = .Logical_Viewport,\n\tclear_color: Maybe(Color) = nil,\n\tclip_to_viewport: bool = false,\n) -\u003e bool",
                                            "doc":  "Begin a top-level native-resolution screen/UI pass directly on the window backbuffer.\nspace selects whether draw coordinates are in logical viewport units (.Logical_Viewport)\naligned to the playable bounds, or raw physical drawable pixels (.Native_Pixels).\nMust be closed with end_screen_pass. Returns false on misuse or SDL error.",
                                            "line":  489,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "end_screen_pass",
                                            "signature":  "end_screen_pass :: proc(draw: ^Draw) -\u003e bool",
                                            "doc":  "End the active screen/UI pass and clear any clip rectangle.\nReturns false if no screen pass is active on top of the stack or SDL fails.",
                                            "line":  544,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_draw_clip_rect",
                                            "signature":  "set_draw_clip_rect :: proc(draw: ^Draw, clip: Maybe(Rect)) -\u003e bool",
                                            "doc":  "Update the clip rectangle on the currently active render pass (in target pixel\ncoordinates), or clear clipping when clip is nil.",
                                            "line":  561,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "begin_target_pass",
                                            "signature":  "begin_target_pass :: proc(\n\tdraw: ^Draw,\n\ttarget: Texture_Handle,\n\tclear_color: Maybe(Color) = nil,\n\tcamera: Camera =",
                                            "doc":  "Begin rendering into an offscreen render-target texture handle.\nMay be called either at top level or nested inside an active world, screen, or\nouter target pass; end_target_pass restores the previously active backing target.\nFails if target is invalid, not a render target, already active on the pass stack,\nor if MAX_PASS_DEPTH would be exceeded.",
                                            "line":  592,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "end_target_pass",
                                            "signature":  "end_target_pass :: proc(draw: ^Draw) -\u003e bool",
                                            "doc":  "End the active offscreen target pass and restore the previously active backing\ntarget (such as the logical canvas in .Canvas mode, the window backbuffer, or an\nenclosing offscreen target) along with its viewport and clip rectangle.",
                                            "line":  659,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "clear_pass",
                                            "signature":  "clear_pass :: proc(draw: ^Draw, color: Color) -\u003e bool",
                                            "doc":  "Clear the currently active render pass to color. Respects playable viewport\nbounds in a .Direct world pass so letterbox bars stay intact.",
                                            "line":  693,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "pass_to_logical",
                                            "signature":  "pass_to_logical :: proc(pass: ^Render_Pass, pos: [2]f32) -\u003e [2]f32",
                                            "doc":  "Map a point from pass/world space into logical pass coordinates (before viewport offset/scale).",
                                            "line":  726,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "logical_to_target_pixel",
                                            "signature":  "logical_to_target_pixel :: proc(pass: ^Render_Pass, logical_pos: [2]f32) -\u003e [2]f32",
                                            "doc":  "Map a logical pass coordinate into target pixel coordinates.",
                                            "line":  735,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_to_sdl_fcolor",
                                            "signature":  "color_to_sdl_fcolor :: proc(color: Color, blend: Blend_Mode) -\u003e sdl.FColor",
                                            "doc":  "Convert RGBA u8 color to normalized SDL FColor, premultiplying RGB by alpha when\ncompositing with .Premultiplied_Alpha so tinted render targets stay halo-free.",
                                            "line":  741,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "prepare_texture_state",
                                            "signature":  "prepare_texture_state :: proc(\n\tstore: ^Texture_Store,\n\tslot: ^Texture_Slot,\n\tfilter_override: Texture_Filter,\n\tblend_override: Maybe(Blend_Mode),\n) -\u003e (\n\teffective_blend: Blend_Mode,\n\tok: bool,\n)",
                                            "doc":  "Apply cached texture scale and blend modes to slot only when they actually change.",
                                            "line":  757,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_sprite",
                                            "signature":  "draw_sprite :: proc(draw: ^Draw, sprite: Sprite_Draw) -\u003e bool",
                                            "doc":  "Draw a textured sprite quad inside the active render pass using SDL\u0027s batched\ngeometry path. Adjacent sprites sharing a texture, filter, and blend mode merge\ninto one GPU draw call even when their source regions, transforms, or tints differ.\nFails if no pass is active, the texture handle is invalid, or the texture is\ncurrently bound as an active render target.",
                                            "line":  792,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_solid_rect",
                                            "signature":  "draw_solid_rect :: proc(\n\tdraw: ^Draw,\n\trect: Rect,\n\tcolor: Color,\n\twhite_region: Sprite_Region =",
                                            "doc":  "Draw a solid colored quad using the textured sprite pipeline so it can batch\nalongside surrounding sprites. Pass a 1x1 white Sprite_Region inside your sprite\natlas to merge directly into that atlas\u0027s batch, or omit white_region to use the\nhost\u0027s built-in 1x1 white texture. pivot is in rect-local units relative to top-left.",
                                            "line":  978,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_rect",
                                            "signature":  "draw_rect :: proc(draw: ^Draw, rect: Rect, color: Color) -\u003e bool",
                                            "doc":  "Fill rect in the active pass\u0027s coordinate space using SDL\u0027s untextured solid path.\nNote: untextured rectangles bind SDL\u0027s solid pipeline and split adjacent sprite\nbatches; use draw_solid_rect with an atlas white region when batching with sprites.",
                                            "line":  1033,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_rect_outline",
                                            "signature":  "draw_rect_outline :: proc(draw: ^Draw, rect: Rect, color: Color) -\u003e bool",
                                            "doc":  "Draw a 1-pixel wireframe outline around rect in the active pass\u0027s coordinate space.\nUntextured line draws split adjacent sprite batches.",
                                            "line":  1134,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_line",
                                            "signature":  "draw_line :: proc(draw: ^Draw, start, end: [2]f32, color: Color) -\u003e bool",
                                            "doc":  "Draw a line segment from start to end in the active pass\u0027s coordinate space.\nNote: untextured lines bind SDL\u0027s solid pipeline and split adjacent sprite batches.",
                                            "line":  1150,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_debug_text",
                                            "signature":  "draw_debug_text :: proc(draw: ^Draw, position: [2]f32, text: string, color: Color) -\u003e bool",
                                            "doc":  "Draw small diagnostic bitmap text at position in the active pass\u0027s coordinate space.\nScales crisp 8px debug characters by the active pass scale when larger than 1x.",
                                            "line":  1195,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "capture_backbuffer_rgba",
                                            "signature":  "capture_backbuffer_rgba :: proc(\n\tdraw: ^Draw,\n\tallocator: mem.Allocator,\n) -\u003e (\n\tpixels: []Color,\n\twidth, height: i32,\n\tok: bool,\n)",
                                            "doc":  "Read back the window backbuffer\u0027s rendered pixels as RGBA32 into a newly allocated\nslice (owned by caller, freed with allocator). Must be called inside game.draw\nafter closing all passes (pass_depth == 0) and before presentation.",
                                            "line":  1289,
                                            "kind":  "proc",
                                            "file":  "draw.odin"
                                        },
                                        {
                                            "body":  "Rect :: struct {\n\tx, y: f32,\n\tw, h: f32,\n}",
                                            "name":  "Rect",
                                            "signature":  "Rect :: struct {",
                                            "doc":  "",
                                            "line":  5,
                                            "kind":  "struct",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "Presentation_Viewport :: struct {\n\tlogical_size:  [2]i32, // Requested logical game coordinates (e.g. 640x360).\n\toutput_size:   [2]i32, // Drawable target dimensions in physical pixels.\n\trect:          Rect,   // Playable letterboxed/pillarboxed destination rect in output pixels.\n\tscale:         f32,    // Uniform scale factor from logical units to output pixels.\n\tinteger_scale: bool,   // True when whole-number scaling \u003e= 1 fit inside output_size.\n}",
                                            "name":  "Presentation_Viewport",
                                            "signature":  "Presentation_Viewport :: struct {",
                                            "doc":  "Aspect-preserving playable viewport computed in Odin without relying on SDL\npresentation state. All output coordinates are in drawable physical pixels.",
                                            "line":  12,
                                            "kind":  "struct",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "compute_presentation_viewport",
                                            "signature":  "compute_presentation_viewport :: proc(\n\tlogical_size: [2]i32,\n\toutput_size: [2]i32,\n\tprefer_integer_scale: bool,\n) -\u003e Presentation_Viewport",
                                            "doc":  "Compute the aspect-preserving presentation viewport mapping logical_size into\noutput_size. When prefer_integer_scale is true and output_size is at least as\nlarge as logical_size, selects the largest whole-number scale \u003e= 1; otherwise\nfalls back to a fractional aspect-preserving fit. Returns a zeroed viewport if\neither size has a non-positive dimension.",
                                            "line":  25,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "window_to_logical",
                                            "signature":  "window_to_logical :: proc(\n\twindow_pos: [2]f32,\n\twindow_size: [2]i32,\n\tviewport: Presentation_Viewport,\n) -\u003e (\n\tlogical_pos: [2]f32,\n\tinside: bool,\n)",
                                            "doc":  "Convert window_pos (in OS window points) into logical viewport coordinates\nusing window_size (in OS window points) and viewport (in drawable pixels).\nReturns the logical coordinates and whether the point lies inside the playable area.",
                                            "line":  62,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "logical_to_window",
                                            "signature":  "logical_to_window :: proc(\n\tlogical_pos: [2]f32,\n\twindow_size: [2]i32,\n\tviewport: Presentation_Viewport,\n) -\u003e [2]f32",
                                            "doc":  "Convert logical_pos (in logical viewport coordinates) back into OS window\npoints using window_size and viewport. Returns {0, 0} if sizes are invalid.",
                                            "line":  97,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "Camera :: struct {\n\tposition:   [2]f32, // World point anchored at origin (Y-up).\n\torigin:     [2]f32, // Anchor in logical viewport coordinates (Y-down screen space).\n\tzoom:       f32,    // Scale factor (\u003e 0). Zero or negative is treated as 1.\n\trotation:   f32,    // Counter-clockwise camera rotation in radians (X right, Y up).\n\tsnap_pixel: bool,   // Snap draw placement to whole logical pixels during rendering.\n}",
                                            "name":  "Camera",
                                            "signature":  "Camera :: struct {",
                                            "doc":  "2D camera mapping Y-up world coordinates (X right, Y up, counter-clockwise rotation)\ninto Y-down logical screen space ({0, 0} top-left, {logical_w, logical_h} bottom-right).\nUse camera_centered or camera_bottom_left for standard 2D views.",
                                            "line":  123,
                                            "kind":  "struct",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "camera_centered",
                                            "signature":  "camera_centered :: proc(\n\tlogical_size: [2]i32,\n\tposition: [2]f32 =",
                                            "doc":  "Return a camera whose anchor sits at the center of logical_size.\nWith default position = {0, 0}, world origin sits at screen center; pass\nposition = {logical_w * 0.5, logical_h * 0.5} to place {0, 0} at bottom-left.",
                                            "line":  134,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "camera_bottom_left",
                                            "signature":  "camera_bottom_left :: proc(\n\tlogical_size: [2]i32,\n\tposition: [2]f32 =",
                                            "doc":  "Return a Y-up camera anchored at the bottom-left corner of logical_size so world\n{0, 0} maps to bottom-left and {logical_w, logical_h} maps to top-right.",
                                            "line":  152,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "camera_zoom",
                                            "signature":  "camera_zoom :: proc(camera: Camera) -\u003e f32",
                                            "doc":  "Return camera\u0027s effective positive zoom factor, defaulting non-positive values to 1.",
                                            "line":  169,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "world_to_screen",
                                            "signature":  "world_to_screen :: proc(camera: Camera, world_pos: [2]f32) -\u003e [2]f32",
                                            "doc":  "Convert world_pos (Y-up world units) to logical screen coordinates (Y-down) using camera.\nPure transform usable without a window or active renderer pass.",
                                            "line":  175,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "screen_to_world",
                                            "signature":  "screen_to_world :: proc(camera: Camera, screen_pos: [2]f32) -\u003e [2]f32",
                                            "doc":  "Convert screen_pos (Y-down logical screen coordinates) to Y-up world coordinates using camera.\nExact inverse of world_to_screen; usable without a window or active renderer pass.",
                                            "line":  194,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "window_to_world",
                                            "signature":  "window_to_world :: proc(\n\twindow_pos: [2]f32,\n\twindow_size: [2]i32,\n\tviewport: Presentation_Viewport,\n\tcamera: Camera,\n) -\u003e (\n\tworld_pos: [2]f32,\n\tinside: bool,\n)",
                                            "doc":  "Convert window_pos (in OS window points) directly to world coordinates through\nviewport and camera. Returns the world point and whether it lies inside the\nplayable presentation viewport.",
                                            "line":  217,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "world_to_window",
                                            "signature":  "world_to_window :: proc(\n\tworld_pos: [2]f32,\n\twindow_size: [2]i32,\n\tviewport: Presentation_Viewport,\n\tcamera: Camera,\n) -\u003e [2]f32",
                                            "doc":  "Convert world_pos directly into OS window points through camera and viewport.",
                                            "line":  231,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "pointer_world_position",
                                            "signature":  "pointer_world_position :: proc(input: Input, camera: Camera) -\u003e (world_pos: [2]f32, inside: bool)",
                                            "doc":  "Convert input\u0027s logical pointer position into world coordinates using camera.\nReturns the world position and whether the pointer is inside the playable viewport.",
                                            "line":  243,
                                            "kind":  "proc",
                                            "file":  "camera.odin"
                                        },
                                        {
                                            "body":  "Texture_Handle :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Texture_Handle",
                                            "signature":  "Texture_Handle :: struct {",
                                            "doc":  "Stable generational handle referencing a texture or render target owned by Host.\nA zero-valued Texture_Handle{} is always invalid.",
                                            "line":  10,
                                            "kind":  "struct",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "Filter_Mode :: enum {\n\tLinear,\n\tNearest,\n}",
                                            "name":  "Filter_Mode",
                                            "signature":  "Filter_Mode :: enum {",
                                            "doc":  "Application-level default sampling filter.",
                                            "line":  16,
                                            "kind":  "enum",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "Texture_Filter :: enum {\n\tDefault,\n\tNearest,\n\tLinear,\n}",
                                            "name":  "Texture_Filter",
                                            "signature":  "Texture_Filter :: enum {",
                                            "doc":  "Per-texture or per-draw sampling filter. Default inherits the host\u0027s Filter_Mode.",
                                            "line":  22,
                                            "kind":  "enum",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "Blend_Mode :: enum {\n\tAlpha,               // Standard straight-alpha blending (srcRGB * srcA + dstRGB * (1 - srcA)).\n\tPremultiplied_Alpha, // Premultiplied blending (srcRGBA + dstRGBA * (1 - srcA)) for transparent targets.\n\tAdditive,            // Additive blending (srcRGB * srcA + dstRGB).\n\tNone,                // Overwrite destination pixels without blending.\n}",
                                            "name":  "Blend_Mode",
                                            "signature":  "Blend_Mode :: enum {",
                                            "doc":  "Blending policy for textures and sprites.",
                                            "line":  29,
                                            "kind":  "enum",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "Texture_Usage :: enum {\n\tStatic,\n\tRender_Target,\n}",
                                            "name":  "Texture_Usage",
                                            "signature":  "Texture_Usage :: enum {",
                                            "doc":  "",
                                            "line":  36,
                                            "kind":  "enum",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "Asset_Scope :: enum {\n\tApplication,\n\tWorld,\n}",
                                            "name":  "Asset_Scope",
                                            "signature":  "Asset_Scope :: enum {",
                                            "doc":  "Ownership lifetime scope for GPU and file-backed assets.\nApplication assets survive world resets; World assets are freed by release_world_assets.",
                                            "line":  43,
                                            "kind":  "enum",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "Texture_Info :: struct {\n\twidth, height: i32,\n\tfilter:        Texture_Filter,\n\tblend:         Blend_Mode,\n\tusage:         Texture_Usage,\n\tscope:         Asset_Scope,\n\trevision:      u32,\n}",
                                            "name":  "Texture_Info",
                                            "signature":  "Texture_Info :: struct {",
                                            "doc":  "",
                                            "line":  48,
                                            "kind":  "struct",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "Texture_Slot :: struct {\n\tsdl_texture:       ^sdl.Texture,\n\twidth, height:     i32,\n\tfilter:            Texture_Filter,\n\tblend:             Blend_Mode,\n\tactive_scale_mode: sdl.ScaleMode,\n\tactive_blend_mode: sdl.BlendMode,\n\tusage:             Texture_Usage,\n\tscope:             Asset_Scope,\n\tgeneration:        u32,\n\trevision:          u32,\n\tbound_depth:       int,\n\talive:             bool,\n}",
                                            "name":  "Texture_Slot",
                                            "signature":  "Texture_Slot :: struct {",
                                            "doc":  "",
                                            "line":  57,
                                            "kind":  "struct",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "Texture_Store :: struct {\n\trenderer:                ^sdl.Renderer,\n\tslots:                   [dynamic]Texture_Slot,\n\tfree_list:               [dynamic]u32,\n\tdefault_filter:          Filter_Mode,\n\twhite_texture:           Texture_Handle,\n\tparticle_circle_texture: Texture_Handle,\n\tparticle_glow_texture:   Texture_Handle,\n}",
                                            "name":  "Texture_Store",
                                            "signature":  "Texture_Store :: struct {",
                                            "doc":  "",
                                            "line":  72,
                                            "kind":  "struct",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_store_is_builtin",
                                            "signature":  "texture_store_is_builtin :: proc(store: ^Texture_Store, idx: u32) -\u003e bool",
                                            "doc":  "Return whether slot index idx belongs to one of Host\u0027s built-in internal textures.",
                                            "line":  83,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_handle_valid",
                                            "signature":  "texture_handle_valid :: proc(handle: Texture_Handle) -\u003e bool",
                                            "doc":  "Return whether handle carries a non-zero generation (does not check live store membership).",
                                            "line":  92,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resolve_sdl_scale_mode",
                                            "signature":  "resolve_sdl_scale_mode :: proc(filter: Texture_Filter, default_filter: Filter_Mode) -\u003e sdl.ScaleMode",
                                            "doc":  "Map filter (resolved against default_filter when .Default) to SDL\u0027s ScaleMode.",
                                            "line":  97,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resolve_sdl_blend_mode",
                                            "signature":  "resolve_sdl_blend_mode :: proc(blend: Blend_Mode) -\u003e sdl.BlendMode",
                                            "doc":  "Map a framework Blend_Mode to SDL\u0027s BlendMode bitset.",
                                            "line":  111,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_store_init",
                                            "signature":  "texture_store_init :: proc(\n\tstore: ^Texture_Store,\n\trenderer: ^sdl.Renderer,\n\tdefault_filter: Filter_Mode,\n\tallocator: mem.Allocator,\n) -\u003e bool",
                                            "doc":  "Initialize store using renderer and default_filter, allocating slot tables with\nallocator and creating the built-in 1x1 white texture. Returns false on failure.",
                                            "line":  128,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_store_destroy",
                                            "signature":  "texture_store_destroy :: proc(store: ^Texture_Store)",
                                            "doc":  "Release all SDL textures and backing arrays owned by store.\nIn debug builds, logs a diagnostic if user-created textures were left undestroyed.",
                                            "line":  210,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_store_resolve",
                                            "signature":  "texture_store_resolve :: proc(store: ^Texture_Store, handle: Texture_Handle) -\u003e ^Texture_Slot",
                                            "doc":  "Resolve handle to a live Texture_Slot in store, returning nil if stale or invalid.",
                                            "line":  237,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_store_insert",
                                            "signature":  "texture_store_insert :: proc(\n\tstore: ^Texture_Store,\n\tsdl_texture: ^sdl.Texture,\n\twidth, height: i32,\n\tfilter: Texture_Filter,\n\tblend: Blend_Mode,\n\tscale_mode: sdl.ScaleMode,\n\tblend_mode: sdl.BlendMode,\n\tusage: Texture_Usage,\n\tscope: Asset_Scope,\n) -\u003e (\n\tTexture_Handle,\n\tbool,\n)",
                                            "doc":  "Allocate or reuse a slot in store and populate it with an SDL texture.",
                                            "line":  251,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_store_create_rgba",
                                            "signature":  "texture_store_create_rgba :: proc(\n\tstore: ^Texture_Store,\n\twidth, height: i32,\n\tpixels: []Color,\n\tfilter: Texture_Filter,\n\tblend: Blend_Mode,\n\tscope: Asset_Scope,\n) -\u003e (\n\tTexture_Handle,\n\tbool,\n)",
                                            "doc":  "Create a static RGBA32 texture in store from pixels (length \u003e= width * height).",
                                            "line":  314,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "create_texture_rgba",
                                            "signature":  "create_texture_rgba :: proc(\n\thost: ^Host,\n\twidth, height: i32,\n\tpixels: []Color,\n\tfilter: Texture_Filter = .Default,\n\tblend: Blend_Mode = .Alpha,\n\tscope: Asset_Scope = .Application,\n) -\u003e (\n\tTexture_Handle,\n\tbool,\n)",
                                            "doc":  "Create a static RGBA32 GPU texture on host from pixels (row-major, 4 bytes per pixel).\nfilter defaults to the host\u0027s default_filter; blend defaults to standard alpha blending.\nThe caller owns the returned handle and should release it with destroy_texture (or\nrelease_world_assets when scope == .World).",
                                            "line":  382,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "create_render_target",
                                            "signature":  "create_render_target :: proc(\n\thost: ^Host,\n\twidth, height: i32,\n\tfilter: Texture_Filter = .Default,\n\tblend: Blend_Mode = .Premultiplied_Alpha,\n\tscope: Asset_Scope = .Application,\n) -\u003e (\n\tTexture_Handle,\n\tbool,\n)",
                                            "doc":  "Create an offscreen render-target texture on host with dimensions width x height.\nblend defaults to .Premultiplied_Alpha so transparent offscreen targets composite\nover the scene without double-alpha darkening halos. Release with destroy_texture\n(or release_world_assets when scope == .World).",
                                            "line":  400,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resize_render_target",
                                            "signature":  "resize_render_target :: proc(host: ^Host, handle: Texture_Handle, width, height: i32) -\u003e bool",
                                            "doc":  "Resize an existing render target while preserving its Texture_Handle and incrementing\nits revision. Fails if handle is invalid, not a render target, currently bound in a\ndraw pass, or if dimensions are non-positive.",
                                            "line":  454,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_texture",
                                            "signature":  "destroy_texture :: proc(host: ^Host, handle: Texture_Handle) -\u003e bool",
                                            "doc":  "Destroy a user-owned texture or render target and invalidate its handle.\nFails if handle is stale, refers to the host\u0027s built-in white texture, or is\ncurrently bound as an active render target.",
                                            "line":  501,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_store_replace_live",
                                            "signature":  "texture_store_replace_live :: proc(\n\thost: ^Host,\n\thandle: Texture_Handle,\n\treplacement_tex: ^sdl.Texture,\n\twidth, height: i32,\n\tfilter: Texture_Filter,\n\tblend: Blend_Mode,\n) -\u003e bool",
                                            "doc":  "Atomically replace a live texture slot\u0027s SDL_Texture in place (preserving its\nTexture_Handle and incrementing revision) and refresh any dependent materials.\nCaller transfers ownership of replacement_tex on success; on failure, replacement_tex\nis NOT destroyed so the caller can clean it up cleanly.",
                                            "line":  548,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_info",
                                            "signature":  "texture_info :: proc(host: ^Host, handle: Texture_Handle) -\u003e (Texture_Info, bool)",
                                            "doc":  "Return metadata (dimensions, filter, blend, usage, scope, revision) for a live texture handle.\nThe second return value is false if handle is invalid or destroyed.",
                                            "line":  607,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_texture_filter",
                                            "signature":  "set_texture_filter :: proc(host: ^Host, handle: Texture_Handle, filter: Texture_Filter) -\u003e bool",
                                            "doc":  "Update the default sampling filter stored on handle (.Default, .Nearest, or .Linear).\nReturns false if handle is invalid or SDL fails to apply the mode.",
                                            "line":  626,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_texture_blend",
                                            "signature":  "set_texture_blend :: proc(host: ^Host, handle: Texture_Handle, blend: Blend_Mode) -\u003e bool",
                                            "doc":  "Update the default blending policy stored on handle.\nReturns false if handle is invalid or SDL fails to apply the mode.",
                                            "line":  647,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_default_texture_filter",
                                            "signature":  "set_default_texture_filter :: proc(host: ^Host, filter: Filter_Mode) -\u003e bool",
                                            "doc":  "Update host\u0027s application-wide default texture filter and reapply it to every\nlive texture configured with .Default, as well as the logical canvas if applicable.\nReturns false if SDL fails to update a texture\u0027s scale mode.",
                                            "line":  668,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_white_texture",
                                            "signature":  "host_white_texture :: proc(host: ^Host) -\u003e Texture_Handle",
                                            "doc":  "Return the handle of the host\u0027s built-in 1x1 opaque white texture.",
                                            "line":  692,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_particle_circle_texture",
                                            "signature":  "host_particle_circle_texture :: proc(host: ^Host) -\u003e Texture_Handle",
                                            "doc":  "Return the handle of the host\u0027s built-in 32x32 anti-aliased white circle particle texture.",
                                            "line":  697,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_particle_glow_texture",
                                            "signature":  "host_particle_glow_texture :: proc(host: ^Host) -\u003e Texture_Handle",
                                            "doc":  "Return the handle of the host\u0027s built-in 64x64 radial soft-glow particle texture.",
                                            "line":  702,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_white_region",
                                            "signature":  "host_white_region :: proc(host: ^Host) -\u003e Sprite_Region",
                                            "doc":  "Return a 1x1 white Sprite_Region backed by the host\u0027s built-in white texture.\nPass a 1x1 white region inside your own sprite atlas to draw_solid_rect instead\nwhen solid quads should merge into the same GPU batch as adjacent atlas sprites.",
                                            "line":  709,
                                            "kind":  "proc",
                                            "file":  "texture.odin"
                                        }
                                    ],
                        "title":  "Drawing, Cameras \u0026 Textures",
                        "files":  [
                                      "draw.odin",
                                      "camera.odin",
                                      "texture.odin"
                                  ],
                        "id":  "rendering",
                        "desc":  "Explicit World, Screen, and offscreen Target render passes, batched sprites, cameras, and aspect-preserving viewports."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "DEFAULT_SHADER_POLL_NS",
                                            "signature":  "DEFAULT_SHADER_POLL_NS :: u64(50_000_000)      // 50 ms filesystem poll interval.",
                                            "doc":  "",
                                            "line":  9,
                                            "kind":  "const",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DEFAULT_SHADER_DEBOUNCE_NS",
                                            "signature":  "DEFAULT_SHADER_DEBOUNCE_NS :: u64(75_000_000)  // 75 ms save debounce window.",
                                            "doc":  "",
                                            "line":  10,
                                            "kind":  "const",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MAX_SHARING_LOCK_RETRIES",
                                            "signature":  "MAX_SHARING_LOCK_RETRIES :: 12",
                                            "doc":  "",
                                            "line":  11,
                                            "kind":  "const",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Shader_Handle :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Shader_Handle",
                                            "signature":  "Shader_Handle :: struct {",
                                            "doc":  "Generational handle referencing a compiled fragment shader owned by Host.\nZero-valued Shader_Handle{} is invalid.",
                                            "line":  15,
                                            "kind":  "struct",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Material_Handle :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Material_Handle",
                                            "signature":  "Material_Handle :: struct {",
                                            "doc":  "Generational handle referencing a Material instance owned by Host.\nZero-valued Material_Handle{} selects SDL\u0027s default sprite rendering path.",
                                            "line":  22,
                                            "kind":  "struct",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Address_Mode :: enum {\n\tClamp,\n\tRepeat,\n}",
                                            "name":  "Address_Mode",
                                            "signature":  "Address_Mode :: enum {",
                                            "doc":  "Texture coordinate wrapping mode for additional material textures (t1+ / s1+).",
                                            "line":  28,
                                            "kind":  "enum",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Material_Texture_Binding :: struct {\n\ttexture: Texture_Handle,\n\tfilter:  Texture_Filter, // .Default inherits the host\u0027s default texture filter.\n\taddress: Address_Mode,   // Defaults to .Clamp.\n}",
                                            "name":  "Material_Texture_Binding",
                                            "signature":  "Material_Texture_Binding :: struct {",
                                            "doc":  "Binding specification for an additional material texture (t1+ / s1+ in space2).",
                                            "line":  34,
                                            "kind":  "struct",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Shader_Desc :: struct {\n\tname:           string,  // Human-readable name for diagnostics.\n\tsource_path:    string,  // Optional HLSL source path for DXC compile and hot reload.\n\tdxil_path:      string,  // Optional precompiled .dxil file path.\n\tdxil_bytes:     []u8,    // Optional precompiled DXIL binary bytes in memory.\n\tentrypoint:     string,  // Defaults to \"main\".\n\tuniform_type:   typeid,  // Optional Odin struct matching cbuffer b0,space3 (nil = no uniforms).\n\textra_textures: int,     // Number of additional textures bound at t1..tN,space2 (0..4).\n\twatch:          bool,    // Enable live file watching when source_path is set.\n}",
                                            "name":  "Shader_Desc",
                                            "signature":  "Shader_Desc :: struct {",
                                            "doc":  "Creation descriptor for a fragment shader.\nSupply precompiled dxil_bytes or dxil_path for release builds, and/or source_path\nfor HLSL compilation and live development reload.",
                                            "line":  43,
                                            "kind":  "struct",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Shader_Info :: struct {\n\trevision:            u32,\n\tnum_samplers:        u32,\n\tnum_uniform_buffers: u32,\n\textra_textures:      int,\n\tuniform_size:        u32,\n\twatching:            bool,\n\tcompiling:           bool,\n}",
                                            "name":  "Shader_Info",
                                            "signature":  "Shader_Info :: struct {",
                                            "doc":  "",
                                            "line":  54,
                                            "kind":  "struct",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Material_Desc :: struct {\n\tshader:          Shader_Handle,\n\tprimary_texture: Texture_Handle,             // Optional fixed atlas; validated against Sprite_Region.texture.\n\textra_textures:  []Material_Texture_Binding, // Bound to t1..tN / s1..sN in space2.\n}",
                                            "name":  "Material_Desc",
                                            "signature":  "Material_Desc :: struct {",
                                            "doc":  "Creation descriptor for a Material instance backed by a compiled Shader_Handle.",
                                            "line":  65,
                                            "kind":  "struct",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Shader_Slot :: struct {\n\tsdl_shader:           ^sdl.GPUShader,\n\tname:                 string,\n\tsource_path:          string,\n\tentrypoint:           string,\n\tlayout:               Uniform_Layout,\n\textra_textures:       int,\n\tnum_samplers:         u32,\n\tnum_uniform_buffers:  u32,\n\twatch:                bool,\n\tdependencies:         [dynamic]Tracked_File,\n\tdirty:                bool,\n\tdirty_since_ns:       u64,\n\tretry_count:          int,\n\tcompiling:            bool,\n\tlatest_requested_seq: u64,\n\tinstalled_seq:        u64,\n\tlast_error:           string,\n\tgeneration:           u32,\n\trevision:             u32,\n\talive:                bool,\n}",
                                            "name":  "Shader_Slot",
                                            "signature":  "Shader_Slot :: struct {",
                                            "doc":  "",
                                            "line":  71,
                                            "kind":  "struct",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Material_Slot :: struct {\n\tshader:              Shader_Handle,\n\tprimary_texture:     Texture_Handle,\n\textra_count:         int,\n\textra_textures:      [MAX_MATERIAL_EXTRA_TEXTURES]Material_Texture_Binding,\n\textra_revisions:     [MAX_MATERIAL_EXTRA_TEXTURES]u32,\n\tuniform_bytes:       [MAX_UNIFORM_BYTES]u8,\n\tuniform_size:        u32,\n\tuniform_dirty:       bool,\n\tsdl_render_state:    ^sdl.GPURenderState,\n\tgeneration:          u32,\n\trevision:            u32,\n\talive:               bool,\n}",
                                            "name":  "Material_Slot",
                                            "signature":  "Material_Slot :: struct {",
                                            "doc":  "",
                                            "line":  94,
                                            "kind":  "struct",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "Material_Store :: struct {\n\tallocator:       mem.Allocator,\n\tdevice:          ^sdl.GPUDevice,\n\trenderer:        ^sdl.Renderer,\n\tsamplers:        [Filter_Mode][Address_Mode]^sdl.GPUSampler,\n\tshaders:         [dynamic]Shader_Slot,\n\tshader_free:     [dynamic]u32,\n\tmaterials:       [dynamic]Material_Slot,\n\tmaterial_free:   [dynamic]u32,\n\tretired_shaders: [dynamic]^sdl.GPUShader, // Keeps reloaded shader pointers unique until shutdown to avoid SDL3 GPU renderer PSO-cache pointer aliasing.\n\tworker:          Shader_Worker,\n\tdxc_override:    string,\n\tdebounce_ns:     u64,\n\tpoll_interval:   u64,\n\tlast_poll_ns:    u64,\n\tsync_compile_id: u64,\n}",
                                            "name":  "Material_Store",
                                            "signature":  "Material_Store :: struct {",
                                            "doc":  "",
                                            "line":  109,
                                            "kind":  "struct",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_handle_valid",
                                            "signature":  "shader_handle_valid :: proc(handle: Shader_Handle) -\u003e bool",
                                            "doc":  "Return whether handle carries a non-zero generation.",
                                            "line":  128,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_handle_valid",
                                            "signature":  "material_handle_valid :: proc(handle: Material_Handle) -\u003e bool",
                                            "doc":  "Return whether handle carries a non-zero generation.",
                                            "line":  133,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_store_init",
                                            "signature":  "material_store_init :: proc(\n\tstore: ^Material_Store,\n\tdevice: ^sdl.GPUDevice,\n\trenderer: ^sdl.Renderer,\n\tdebounce_ms: int,\n\tallocator: mem.Allocator,\n)",
                                            "doc":  "Initialize store using device, renderer, and allocator. Call material_store_destroy\non shutdown before destroying textures or closing the platform.",
                                            "line":  139,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_store_destroy",
                                            "signature":  "material_store_destroy :: proc(store: ^Material_Store)",
                                            "doc":  "Stop and join async compiler jobs, then release all materials, shaders, and GPU\nsamplers owned by store. In debug builds, reports any unreleased user resources.",
                                            "line":  163,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_slot_release_resources",
                                            "signature":  "shader_slot_release_resources :: proc(\n\tslot: ^Shader_Slot,\n\tdevice: ^sdl.GPUDevice,\n\tallocator: mem.Allocator,\n)",
                                            "doc":  "Release all CPU and GPU resources owned by one Shader_Slot.",
                                            "line":  228,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_store_resolve",
                                            "signature":  "shader_store_resolve :: proc(store: ^Material_Store, handle: Shader_Handle) -\u003e ^Shader_Slot",
                                            "doc":  "Resolve handle to a live Shader_Slot, or nil if invalid or destroyed.",
                                            "line":  251,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_store_resolve",
                                            "signature":  "material_store_resolve :: proc(store: ^Material_Store, handle: Material_Handle) -\u003e ^Material_Slot",
                                            "doc":  "Resolve handle to a live Material_Slot, or nil if invalid or destroyed.",
                                            "line":  265,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_store_sampler",
                                            "signature":  "material_store_sampler :: proc(\n\tstore: ^Material_Store,\n\tfilter: Filter_Mode,\n\taddress: Address_Mode,\n) -\u003e ^sdl.GPUSampler",
                                            "doc":  "Return or lazily create a cached SDL GPU sampler for filter and address mode.",
                                            "line":  279,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_handle_gpu_texture",
                                            "signature":  "texture_handle_gpu_texture :: proc(\n\ttextures: ^Texture_Store,\n\thandle: Texture_Handle,\n) -\u003e (\n\tgpu_tex: ^sdl.GPUTexture,\n\trevision: u32,\n\tok: bool,\n)",
                                            "doc":  "Resolve the underlying SDL_GPUTexture pointer from a live Texture_Handle.",
                                            "line":  310,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_build_sdl_state",
                                            "signature":  "material_build_sdl_state :: proc(\n\tstore: ^Material_Store,\n\ttextures: ^Texture_Store,\n\tgpu_shader: ^sdl.GPUShader,\n\tshader_slot: ^Shader_Slot,\n\textra_bindings: []Material_Texture_Binding,\n\tuniform_bytes: []u8,\n) -\u003e (\n\tstate: ^sdl.GPURenderState,\n\trevisions: [MAX_MATERIAL_EXTRA_TEXTURES]u32,\n\tok: bool,\n)",
                                            "doc":  "Build a candidate SDL_GPURenderState for mat bound to gpu_shader and upload mat\u0027s\ncached uniform buffer. Does not mutate mat on failure.",
                                            "line":  334,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_set_error",
                                            "signature":  "shader_set_error :: proc(store: ^Material_Store, slot: ^Shader_Slot, msg: string)",
                                            "doc":  "Replace slot.last_error cleanly on store.allocator.",
                                            "line":  417,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_update_dependencies",
                                            "signature":  "shader_update_dependencies :: proc(\n\tstore: ^Material_Store,\n\tslot: ^Shader_Slot,\n\tworker_deps: []Tracked_File,\n)",
                                            "doc":  "Replace slot.dependencies from a worker-owned dependency list.",
                                            "line":  423,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_shader_compiler_path",
                                            "signature":  "set_shader_compiler_path :: proc(host: ^Host, dxc_path: string)",
                                            "doc":  "Set an optional explicit dxc.exe path override on host (pass \"\" to restore default\nMONODIN_DXC / Windows SDK discovery). Useful for diagnostics and testing.",
                                            "line":  443,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "create_shader",
                                            "signature":  "create_shader :: proc(host: ^Host, desc: Shader_Desc) -\u003e (Shader_Handle, bool)",
                                            "doc":  "Create a fragment shader on host from precompiled DXIL and/or an HLSL source file.\nValidates desc.uniform_type against HLSL 16-byte cbuffer packing rules immediately\nand validates compiled HLSL reflection against SDL\u0027s binding contract.\nRelease the returned handle with destroy_shader.",
                                            "line":  452,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_shader",
                                            "signature":  "destroy_shader :: proc(host: ^Host, handle: Shader_Handle) -\u003e bool",
                                            "doc":  "Destroy a compiled shader and invalidate its handle.\nFails if any live Material still references this shader or if draw is active.",
                                            "line":  627,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_info",
                                            "signature":  "shader_info :: proc(host: ^Host, handle: Shader_Handle) -\u003e (Shader_Info, bool)",
                                            "doc":  "Query live metadata for a shader handle. Second result is false if stale/invalid.",
                                            "line":  656,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_last_error",
                                            "signature":  "shader_last_error :: proc(host: ^Host, handle: Shader_Handle) -\u003e string",
                                            "doc":  "Return the most recent reload or compilation diagnostic recorded for handle,\nor an empty string when the shader is healthy. Borrowed from Host until next reload.",
                                            "line":  675,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_shader_reload_errors",
                                            "signature":  "host_shader_reload_errors :: proc(host: ^Host) -\u003e int",
                                            "doc":  "Return the number of live shaders that currently have a recorded reload error.",
                                            "line":  685,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "reload_shader_now",
                                            "signature":  "reload_shader_now :: proc(host: ^Host, handle: Shader_Handle) -\u003e bool",
                                            "doc":  "Queue an immediate asynchronous recompile of a source-backed shader without waiting\nfor the file watcher debounce window. Returns false if handle has no source_path\nor DXC/dxil.dll validation fails.",
                                            "line":  698,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "dispatch_shader_compile",
                                            "signature":  "dispatch_shader_compile :: proc(\n\tstore: ^Material_Store,\n\thandle: Shader_Handle,\n\tslot: ^Shader_Slot,\n) -\u003e bool",
                                            "doc":  "Dispatch one async compile job for slot, updating latest_requested_seq so older\nin-flight compiles are automatically superseded.",
                                            "line":  716,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "create_material",
                                            "signature":  "create_material :: proc(host: ^Host, desc: Material_Desc) -\u003e (Material_Handle, bool)",
                                            "doc":  "Create a cached Material instance on host referencing desc.shader and optional\nadditional textures (t1+ / s1+ in space2). Release with destroy_material.",
                                            "line":  754,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_material",
                                            "signature":  "destroy_material :: proc(host: ^Host, handle: Material_Handle) -\u003e bool",
                                            "doc":  "Destroy a material instance and release its cached SDL_GPURenderState.\nMust be called outside an active draw callback.",
                                            "line":  818,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_material_params",
                                            "signature":  "set_material_params :: proc(host: ^Host, handle: Material_Handle, params: ^$T) -\u003e bool",
                                            "doc":  "Update a material\u0027s uniform parameters from a typed Odin struct matching the\nshader\u0027s registered uniform_type. Skips GPU uniform re-upload when bytes are unchanged.",
                                            "line":  846,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_material_textures",
                                            "signature":  "set_material_textures :: proc(\n\thost: ^Host,\n\thandle: Material_Handle,\n\textra_textures: []Material_Texture_Binding,\n) -\u003e bool",
                                            "doc":  "Replace a material\u0027s additional texture bindings (t1+ / s1+ in space2) and\natomically rebuild its cached GPU render state, preserving the old state on failure.\nMust be called outside an active draw callback.",
                                            "line":  895,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_revision",
                                            "signature":  "material_revision :: proc(host: ^Host, handle: Material_Handle) -\u003e (u32, bool)",
                                            "doc":  "Return the current monotonic revision of a live Material_Handle.",
                                            "line":  946,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_store_refresh_texture",
                                            "signature":  "material_store_refresh_texture :: proc(\n\tstore: ^Material_Store,\n\ttextures: ^Texture_Store,\n\tresized_handle: Texture_Handle,\n) -\u003e bool",
                                            "doc":  "Rebuild any live material whose additional textures reference resized_handle so\nits SDL_GPURenderState points to the updated SDL_GPUTexture.",
                                            "line":  957,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_store_references_texture",
                                            "signature":  "material_store_references_texture :: proc(store: ^Material_Store, handle: Texture_Handle) -\u003e bool",
                                            "doc":  "Return whether any live material currently references texture_handle as a primary\nor additional texture.",
                                            "line":  1010,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "install_shader_candidate",
                                            "signature":  "install_shader_candidate :: proc(\n\tstore: ^Material_Store,\n\ttextures: ^Texture_Store,\n\thandle: Shader_Handle,\n\tslot: ^Shader_Slot,\n\tres: ^Shader_Compile_Result,\n)",
                                            "doc":  "Atomically install a validated compiled DXIL candidate into shader_slot and rebuild\nevery dependent live Material. On any failure, rolls back all candidates and keeps\nthe previous working shader and materials intact.",
                                            "line":  1031,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "material_store_poll_reloads",
                                            "signature":  "material_store_poll_reloads :: proc(\n\tstore: ^Material_Store,\n\ttextures: ^Texture_Store,\n\tnow_ns: u64,\n)",
                                            "doc":  "Top-of-frame main-thread service: poll watched shader files/includes with debounce,\ndispatch async hidden DXC jobs, and atomically install completed candidates before\nany SDL_Renderer draw commands are queued for the frame.",
                                            "line":  1132,
                                            "kind":  "proc",
                                            "file":  "material.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MAX_UNIFORM_BYTES",
                                            "signature":  "MAX_UNIFORM_BYTES :: 1024",
                                            "doc":  "",
                                            "line":  9,
                                            "kind":  "const",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MAX_MATERIAL_EXTRA_TEXTURES",
                                            "signature":  "MAX_MATERIAL_EXTRA_TEXTURES :: 4",
                                            "doc":  "",
                                            "line":  10,
                                            "kind":  "const",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "Uniform_Scalar_Kind :: enum {\n\tFloat,\n\tInt,\n\tUint,\n}",
                                            "name":  "Uniform_Scalar_Kind",
                                            "signature":  "Uniform_Scalar_Kind :: enum {",
                                            "doc":  "",
                                            "line":  12,
                                            "kind":  "enum",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "Uniform_Field :: struct {\n\tname:        string,\n\tscalar:      Uniform_Scalar_Kind,\n\trows:        int,\n\tcols:        int,\n\todin_offset: int,\n\thlsl_offset: int,\n\tsize:        int,\n}",
                                            "name":  "Uniform_Field",
                                            "signature":  "Uniform_Field :: struct {",
                                            "doc":  "",
                                            "line":  18,
                                            "kind":  "struct",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "Uniform_Layout :: struct {\n\ttype_id:     typeid,\n\tstruct_size: int,\n\tpadded_size: int,\n\tfields:      [dynamic]Uniform_Field,\n}",
                                            "name":  "Uniform_Layout",
                                            "signature":  "Uniform_Layout :: struct {",
                                            "doc":  "",
                                            "line":  28,
                                            "kind":  "struct",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "Binding_Kind :: enum {\n\tCBuffer,\n\tTexture,\n\tSampler,\n\tOther,\n}",
                                            "name":  "Binding_Kind",
                                            "signature":  "Binding_Kind :: enum {",
                                            "doc":  "",
                                            "line":  35,
                                            "kind":  "enum",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "Reflected_Binding :: struct {\n\tname:  string,\n\tkind:  Binding_Kind,\n\tslot:  int,\n\tspace: int,\n\tcount: int,\n}",
                                            "name":  "Reflected_Binding",
                                            "signature":  "Reflected_Binding :: struct {",
                                            "doc":  "",
                                            "line":  42,
                                            "kind":  "struct",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "Reflected_CBuffer_Field :: struct {\n\tname:      string,\n\thlsl_type: string,\n\tscalar:    Uniform_Scalar_Kind,\n\trows:      int,\n\tcols:      int,\n\toffset:    int,\n}",
                                            "name":  "Reflected_CBuffer_Field",
                                            "signature":  "Reflected_CBuffer_Field :: struct {",
                                            "doc":  "",
                                            "line":  50,
                                            "kind":  "struct",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "Shader_Reflection :: struct {\n\tallocator:           mem.Allocator,\n\thas_color_input:     bool,\n\thas_uv_input:        bool,\n\tinvalid_input:       string,\n\thas_sv_target0:      bool,\n\thas_cbuffer:         bool,\n\tcbuffer_size:        int,\n\tcbuffer_fields:      [dynamic]Reflected_CBuffer_Field,\n\tbindings:            [dynamic]Reflected_Binding,\n\tmax_texture_slot:    int,\n\tmax_sampler_slot:    int,\n\tnum_samplers:        u32,\n\tnum_uniform_buffers: u32,\n}",
                                            "name":  "Shader_Reflection",
                                            "signature":  "Shader_Reflection :: struct {",
                                            "doc":  "",
                                            "line":  59,
                                            "kind":  "struct",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "uniform_layout_destroy",
                                            "signature":  "uniform_layout_destroy :: proc(layout: ^Uniform_Layout)",
                                            "doc":  "Release all memory owned by layout.",
                                            "line":  76,
                                            "kind":  "proc",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_reflection_destroy",
                                            "signature":  "shader_reflection_destroy :: proc(refl: ^Shader_Reflection)",
                                            "doc":  "Release all memory owned by refl.",
                                            "line":  82,
                                            "kind":  "proc",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "classify_odin_uniform_type",
                                            "signature":  "classify_odin_uniform_type :: proc(\n\tti: ^runtime.Type_Info,\n) -\u003e (\n\tscalar: Uniform_Scalar_Kind,\n\trows: int,\n\tcols: int,\n\telem_size: int,\n\tok: bool,\n)",
                                            "doc":  "Classify an Odin scalar or fixed vector/matrix type into its HLSL cbuffer element\ndescription. Returns false for types unsupported in HLSL constant buffers.",
                                            "line":  93,
                                            "kind":  "proc",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "hlsl_cbuffer_align",
                                            "signature":  "hlsl_cbuffer_align :: proc(offset: int, elem_size: int, force_register: bool) -\u003e int",
                                            "doc":  "Advance offset past a 16-byte HLSL cbuffer register boundary whenever placing\na vector of size elem_size would straddle a 16-byte register.",
                                            "line":  134,
                                            "kind":  "proc",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "validate_uniform_struct",
                                            "signature":  "validate_uniform_struct :: proc(\n\tT: typeid,\n\tallocator: mem.Allocator,\n) -\u003e (\n\tlayout: Uniform_Layout,\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Validate that Odin struct type T matches HLSL cbuffer 16-byte register-packing\nrules at every field offset (catching straddling mismatches such as f32 followed\ndirectly by [4]f32). Passing T == nil produces an empty layout for shaders without\nuniforms. Returns the computed layout, an error string allocated with allocator on\nfailure, and success.",
                                            "line":  147,
                                            "kind":  "proc",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parse_hlsl_type_token",
                                            "signature":  "parse_hlsl_type_token :: proc(\n\ttoken: string,\n) -\u003e (\n\tscalar: Uniform_Scalar_Kind,\n\trows: int,\n\tcols: int,\n\tok: bool,\n)",
                                            "doc":  "Parse an HLSL scalar/vector/matrix type token from DXC disassembly (e.g. \"float4\",\n\"int2\", \"uint\", \"float4x4\"). Returns false if the type token is unrecognized.",
                                            "line":  239,
                                            "kind":  "proc",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parse_hlsl_bind",
                                            "signature":  "parse_hlsl_bind :: proc(token: string) -\u003e (prefix: string, slot: int, space: int, ok: bool)",
                                            "doc":  "Parse an HLSL bind token such as \"cb0,space3\", \"t1,space2\", or \"s0,space2\".",
                                            "line":  282,
                                            "kind":  "proc",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parse_dxil_disassembly",
                                            "signature":  "parse_dxil_disassembly :: proc(\n\tasm_text: string,\n\tallocator: mem.Allocator,\n) -\u003e (\n\trefl: Shader_Reflection,\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Parse DXC disassembly header comments (-Fc output) into a Shader_Reflection\ndescribing input/output signatures, cbuffer fields and offsets, and resource bindings.",
                                            "line":  317,
                                            "kind":  "proc",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "validate_shader_reflection",
                                            "signature":  "validate_shader_reflection :: proc(\n\trefl: ^Shader_Reflection,\n\tlayout: ^Uniform_Layout,\n\tmax_extra_textures: int,\n\tallocator: mem.Allocator,\n) -\u003e (\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Validate a shader\u0027s parsed reflection against SDL\u0027s 2D renderer binding contract,\nexpected extra texture count, and the registered Odin Uniform_Layout.\nTolerates DXC -O3 shrinking or omitting unused trailing uniform fields as long as\nevery active reflected field matches an Odin field at the exact same offset and type.",
                                            "line":  559,
                                            "kind":  "proc",
                                            "file":  "shader_layout.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DEFAULT_SHADER_PROFILE",
                                            "signature":  "DEFAULT_SHADER_PROFILE :: \"ps_6_0\"",
                                            "doc":  "",
                                            "line":  13,
                                            "kind":  "const",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PINNED_WINDOWS_SDK_VERSION",
                                            "signature":  "PINNED_WINDOWS_SDK_VERSION :: \"10.0.26100.0\"",
                                            "doc":  "",
                                            "line":  14,
                                            "kind":  "const",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "File_Stamp :: struct {\n\twrite_time: u64,\n\tsize:       u64,\n}",
                                            "name":  "File_Stamp",
                                            "signature":  "File_Stamp :: struct {",
                                            "doc":  "",
                                            "line":  16,
                                            "kind":  "struct",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "Tracked_File :: struct {\n\tpath:  string,\n\tstamp: File_Stamp,\n}",
                                            "name":  "Tracked_File",
                                            "signature":  "Tracked_File :: struct {",
                                            "doc":  "",
                                            "line":  21,
                                            "kind":  "struct",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "Compile_Output :: struct {\n\tok:             bool,\n\tsharing_locked: bool,\n\tdxil:           []u8,\n\tasm_text:       string,\n\tdiagnostic:     string,\n}",
                                            "name":  "Compile_Output",
                                            "signature":  "Compile_Output :: struct {",
                                            "doc":  "",
                                            "line":  26,
                                            "kind":  "struct",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "Shader_Compile_Job :: struct {\n\tshader:         Shader_Handle,\n\tseq:            u64,\n\tdxc_path:       string,\n\tsource_path:    string,\n\tentrypoint:     string,\n\textra_textures: int,\n\tlayout:         Uniform_Layout,\n}",
                                            "name":  "Shader_Compile_Job",
                                            "signature":  "Shader_Compile_Job :: struct {",
                                            "doc":  "",
                                            "line":  34,
                                            "kind":  "struct",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "Shader_Compile_Result :: struct {\n\tshader:              Shader_Handle,\n\tseq:                 u64,\n\tok:                  bool,\n\tsharing_locked:      bool,\n\tdxil:                []u8,\n\tnum_samplers:        u32,\n\tnum_uniform_buffers: u32,\n\tdiagnostic:          string,\n\tdependencies:        [dynamic]Tracked_File,\n}",
                                            "name":  "Shader_Compile_Result",
                                            "signature":  "Shader_Compile_Result :: struct {",
                                            "doc":  "",
                                            "line":  44,
                                            "kind":  "struct",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "Shader_Worker :: struct {\n\tallocator: mem.Allocator, // Thread-safe heap allocator independent of main-thread tracking allocator.\n\tmutex:     sync.Mutex,\n\tcond:      sync.Cond,\n\tpending:   [dynamic]Shader_Compile_Job,\n\tcompleted: [dynamic]Shader_Compile_Result,\n\tthread:    ^thread.Thread,\n\tstop:      bool,\n\tstarted:   bool,\n\ttemp_seq:  u64,\n}",
                                            "name":  "Shader_Worker",
                                            "signature":  "Shader_Worker :: struct {",
                                            "doc":  "",
                                            "line":  56,
                                            "kind":  "struct",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "validate_dxc_path",
                                            "signature":  "validate_dxc_path :: proc(dxc_path: string, allocator: mem.Allocator) -\u003e (err_msg: string, ok: bool)",
                                            "doc":  "Validate that dxc_path points to an existing dxc.exe AND that its companion\ndxil.dll exists in the same directory so compiled DXIL is signed for Direct3D 12.\nAllocates err_msg with allocator on failure.",
                                            "line":  71,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resolve_dxc_path",
                                            "signature":  "resolve_dxc_path :: proc(\n\toverride_path: string = \"\",\n\tallocator := context.temp_allocator,\n) -\u003e (\n\tdxc_path: string,\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Resolve the active dxc.exe path (checking override_path, then MONODIN_DXC, then\nthe pinned Windows SDK x64 directory) and verify companion dxil.dll is present.\nReturned path or error string is allocated with allocator.",
                                            "line":  105,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "query_file_stamp",
                                            "signature":  "query_file_stamp :: proc(path: string) -\u003e (stamp: File_Stamp, sharing_locked: bool, exists: bool)",
                                            "doc":  "Query a file\u0027s last-write timestamp and byte size without opening a conflicting handle.\nReturns sharing_locked = true on transient Win32 sharing/lock errors.",
                                            "line":  138,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "read_file_tolerant",
                                            "signature":  "read_file_tolerant :: proc(\n\tpath: string,\n\tallocator: mem.Allocator,\n) -\u003e (\n\tbytes: []u8,\n\tsharing_locked: bool,\n\tok: bool,\n)",
                                            "doc":  "Read a UTF-8 file while permitting concurrent editor writers/renames.\nReturns sharing_locked = true when Win32 reports ERROR_SHARING_VIOLATION or ERROR_LOCK_VIOLATION.",
                                            "line":  156,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tracked_files_destroy",
                                            "signature":  "tracked_files_destroy :: proc(files: ^[dynamic]Tracked_File, allocator: mem.Allocator)",
                                            "doc":  "Release all path strings and slice storage owned by a Tracked_File list.",
                                            "line":  217,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "scan_hlsl_dependencies",
                                            "signature":  "scan_hlsl_dependencies :: proc(\n\tsource_path: string,\n\tallocator: mem.Allocator,\n) -\u003e (\n\tdeps: [dynamic]Tracked_File,\n\tsharing_locked: bool,\n\tok: bool,\n)",
                                            "doc":  "Recursively scan source_path and any local #include \"...\" dependencies, recording\neach file\u0027s normalized path and Win32 write stamp. Tolerates sharing locks so the\nwatcher can retry cleanly on the next poll.",
                                            "line":  228,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "compile_hlsl_hidden",
                                            "signature":  "compile_hlsl_hidden :: proc(\n\tdxc_path: string,\n\tsource_path: string,\n\tentrypoint: string,\n\ttemp_id: u64,\n\tallocator: mem.Allocator,\n) -\u003e Compile_Output",
                                            "doc":  "Run DXC as a hidden Windows child process (CREATE_NO_WINDOW) with redirected\nstdout/stderr pipes, returning the compiled DXIL binary, disassembly text, and\nany compiler diagnostics. Output buffers are allocated with allocator.",
                                            "line":  343,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "compile_output_destroy",
                                            "signature":  "compile_output_destroy :: proc(output: ^Compile_Output, allocator: mem.Allocator)",
                                            "doc":  "Release all buffers owned by a Compile_Output.",
                                            "line":  497,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_compile_job_destroy",
                                            "signature":  "shader_compile_job_destroy :: proc(job: ^Shader_Compile_Job, allocator: mem.Allocator)",
                                            "doc":  "Release all memory owned by a Shader_Compile_Job.",
                                            "line":  505,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_compile_result_destroy",
                                            "signature":  "shader_compile_result_destroy :: proc(res: ^Shader_Compile_Result, allocator: mem.Allocator)",
                                            "doc":  "Release all memory owned by a Shader_Compile_Result.",
                                            "line":  514,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "clone_uniform_layout",
                                            "signature":  "clone_uniform_layout :: proc(src: ^Uniform_Layout, allocator: mem.Allocator) -\u003e Uniform_Layout",
                                            "doc":  "Clone a Uniform_Layout onto allocator so a background thread can validate\nreflection without touching main-thread memory.",
                                            "line":  523,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_worker_init",
                                            "signature":  "shader_worker_init :: proc(worker: ^Shader_Worker)",
                                            "doc":  "Initialize the async shader compiler worker using a thread-safe heap allocator.",
                                            "line":  537,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_worker_ensure_started",
                                            "signature":  "shader_worker_ensure_started :: proc(worker: ^Shader_Worker) -\u003e bool",
                                            "doc":  "Start the background compiler thread lazily when the first async compile is queued.",
                                            "line":  544,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_worker_enqueue",
                                            "signature":  "shader_worker_enqueue :: proc(\n\tworker: ^Shader_Worker,\n\tshader: Shader_Handle,\n\tseq: u64,\n\tdxc_path: string,\n\tsource_path: string,\n\tentrypoint: string,\n\textra_textures: int,\n\tlayout: ^Uniform_Layout,\n) -\u003e bool",
                                            "doc":  "Enqueue an asynchronous compile job, replacing any older queued job for the same\nshader handle so superseded edits do not waste compiler work.",
                                            "line":  562,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_worker_take_results",
                                            "signature":  "shader_worker_take_results :: proc(\n\tworker: ^Shader_Worker,\n\tout: ^[dynamic]Shader_Compile_Result,\n)",
                                            "doc":  "Drain all finished compile results produced by the background thread into out.\nCaller owns each result and must release it with shader_compile_result_destroy.",
                                            "line":  602,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_worker_destroy",
                                            "signature":  "shader_worker_destroy :: proc(worker: ^Shader_Worker)",
                                            "doc":  "Signal the background compiler thread to stop, join it, and release all queued\njobs and unconsumed results. Must be called before destroying GPU resources.",
                                            "line":  618,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shader_worker_proc",
                                            "signature":  "shader_worker_proc :: proc(t: ^thread.Thread)",
                                            "doc":  "Background worker thread entry point: compiles HLSL via hidden DXC, parses and\nvalidates reflection off the main thread, and posts results for top-of-frame install.",
                                            "line":  646,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "execute_compile_job",
                                            "signature":  "execute_compile_job :: proc(\n\tjob: ^Shader_Compile_Job,\n\ttemp_id: u64,\n\tallocator: mem.Allocator,\n) -\u003e Shader_Compile_Result",
                                            "doc":  "Run include scan, hidden DXC compile, and reflection interface validation for one job.",
                                            "line":  684,
                                            "kind":  "proc",
                                            "file":  "shader_compiler_windows.odin"
                                        }
                                    ],
                        "title":  "Shaders \u0026 Materials",
                        "files":  [
                                      "material.odin",
                                      "shader_layout.odin",
                                      "shader_compiler_windows.odin"
                                  ],
                        "id":  "materials",
                        "desc":  "Custom HLSL fragment shaders, 16-byte cbuffer layout validation, DXIL reflection, and hidden async DXC live reload."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "DEFAULT_ASSET_POLL_NS",
                                            "signature":  "DEFAULT_ASSET_POLL_NS :: u64(50_000_000)      // 50 ms file poll interval.",
                                            "doc":  "",
                                            "line":  10,
                                            "kind":  "const",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DEFAULT_ASSET_DEBOUNCE_NS",
                                            "signature":  "DEFAULT_ASSET_DEBOUNCE_NS :: u64(75_000_000)  // 75 ms save debounce window.",
                                            "doc":  "",
                                            "line":  11,
                                            "kind":  "const",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MAX_ASSET_LOCK_RETRIES",
                                            "signature":  "MAX_ASSET_LOCK_RETRIES :: 12",
                                            "doc":  "",
                                            "line":  12,
                                            "kind":  "const",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "Texture_Load_Desc :: struct {\n\tscope:  Asset_Scope,    // Defaults to .Application.\n\tfilter: Texture_Filter, // Defaults to .Default (host default).\n\tblend:  Blend_Mode,     // Defaults to .Alpha.\n\twatch:  bool,           // Enable live reload polling when true.\n}",
                                            "name":  "Texture_Load_Desc",
                                            "signature":  "Texture_Load_Desc :: struct {",
                                            "doc":  "Options for loading a standalone PNG texture from disk.",
                                            "line":  15,
                                            "kind":  "struct",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "Atlas_Load_Desc :: struct {\n\tscope: Asset_Scope, // Defaults to .Application.\n\twatch: bool,        // Enable live transactional reload polling when true.\n}",
                                            "name":  "Atlas_Load_Desc",
                                            "signature":  "Atlas_Load_Desc :: struct {",
                                            "doc":  "Options for loading a transactional sprite atlas (.atlas + PNG).",
                                            "line":  23,
                                            "kind":  "struct",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "Atlas_Info :: struct {\n\ttexture:      Texture_Handle,\n\twidth:        i32,\n\theight:       i32,\n\tregion_count: int,\n\tclip_count:   int,\n\tscope:        Asset_Scope,\n\trevision:     u32,\n\twatching:     bool,\n}",
                                            "name":  "Atlas_Info",
                                            "signature":  "Atlas_Info :: struct {",
                                            "doc":  "",
                                            "line":  28,
                                            "kind":  "struct",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "Watched_Texture :: struct {\n\thandle:         Texture_Handle,\n\tpath:           string,\n\tscope:          Asset_Scope,\n\tstamp:          File_Stamp,\n\tdirty:          bool,\n\tdirty_since_ns: u64,\n\tretry_count:    int,\n\tlast_error:     string,\n\twatch:          bool,\n}",
                                            "name":  "Watched_Texture",
                                            "signature":  "Watched_Texture :: struct {",
                                            "doc":  "",
                                            "line":  39,
                                            "kind":  "struct",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "Atlas_Region_Entry :: struct {\n\tname:  string,\n\trect:  Rect,\n\tpivot: [2]f32,\n}",
                                            "name":  "Atlas_Region_Entry",
                                            "signature":  "Atlas_Region_Entry :: struct {",
                                            "doc":  "",
                                            "line":  51,
                                            "kind":  "struct",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "Atlas_Clip_Entry :: struct {\n\tname:    string,\n\tlooping: bool,\n\tframes:  [dynamic]Animation_Frame,\n}",
                                            "name":  "Atlas_Clip_Entry",
                                            "signature":  "Atlas_Clip_Entry :: struct {",
                                            "doc":  "",
                                            "line":  57,
                                            "kind":  "struct",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "Atlas_Slot :: struct {\n\ttexture:        Texture_Handle,\n\tatlas_path:     string,\n\ttexture_path:   string,\n\tscope:          Asset_Scope,\n\tatlas_stamp:    File_Stamp,\n\ttexture_stamp:  File_Stamp,\n\tregions:        [dynamic]Atlas_Region_Entry,\n\tclips:          [dynamic]Atlas_Clip_Entry,\n\tdirty:          bool,\n\tdirty_since_ns: u64,\n\tretry_count:    int,\n\tlast_error:     string,\n\twatch:          bool,\n\tgeneration:     u32,\n\trevision:       u32,\n\talive:          bool,\n}",
                                            "name":  "Atlas_Slot",
                                            "signature":  "Atlas_Slot :: struct {",
                                            "doc":  "",
                                            "line":  63,
                                            "kind":  "struct",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "Asset_Store :: struct {\n\tallocator:        mem.Allocator,\n\twatched_textures: [dynamic]Watched_Texture,\n\tatlases:          [dynamic]Atlas_Slot,\n\tatlas_free:       [dynamic]u32,\n\tdebounce_ns:      u64,\n\tpoll_interval:    u64,\n\tlast_poll_ns:     u64,\n\treload_count:     u64,\n}",
                                            "name":  "Asset_Store",
                                            "signature":  "Asset_Store :: struct {",
                                            "doc":  "",
                                            "line":  82,
                                            "kind":  "struct",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "asset_store_init",
                                            "signature":  "asset_store_init :: proc(store: ^Asset_Store, debounce_ms: int, allocator: mem.Allocator)",
                                            "doc":  "Initialize store using allocator and optional debounce_ms (0 selects 75 ms).",
                                            "line":  94,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "asset_store_destroy",
                                            "signature":  "asset_store_destroy :: proc(store: ^Asset_Store, host: ^Host)",
                                            "doc":  "Release all metadata strings and arrays owned by store.\nMust run before texture_store_destroy on shutdown.",
                                            "line":  105,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "decode_png_to_sdl_texture",
                                            "signature":  "decode_png_to_sdl_texture :: proc(\n\trenderer: ^sdl.Renderer,\n\tpath: string,\n\tallocator: mem.Allocator,\n) -\u003e (\n\ttex: ^sdl.Texture,\n\twidth, height: i32,\n\tsharing_locked: bool,\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Decode a PNG file from disk into a new static RGBA32 SDL_Texture without extra\nC libraries (using Win32 sharing-tolerant read + SDL 3.4\u0027s built-in SDL_LoadPNG_IO).\nReturns sharing_locked = true when the file is transiently locked or empty mid-save.",
                                            "line":  138,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "save_png_rgba",
                                            "signature":  "save_png_rgba :: proc(path: string, width, height: i32, pixels: []Color) -\u003e bool",
                                            "doc":  "Save an RGBA32 pixel buffer to disk as a PNG file using SDL 3.4\u0027s built-in SavePNG.\nUseful for generating fixture textures or screenshots without extra libraries.",
                                            "line":  204,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "load_texture_png",
                                            "signature":  "load_texture_png :: proc(\n\thost: ^Host,\n\tpath: string,\n\tdesc: Texture_Load_Desc =",
                                            "doc":  "Load a standalone PNG image from disk into a GPU texture owned by host.\nUses SDL 3.4\u0027s built-in PNG decoder converted to RGBA32. When desc.watch is true,\nedits to path automatically replace the live GPU texture at top-of-frame while\npreserving the returned Texture_Handle and incrementing its revision.",
                                            "line":  224,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "texture_last_error",
                                            "signature":  "texture_last_error :: proc(host: ^Host, handle: Texture_Handle) -\u003e string",
                                            "doc":  "Return the most recent reload diagnostic for a file-backed texture, or \"\" if healthy.",
                                            "line":  307,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "asset_store_unwatch_texture",
                                            "signature":  "asset_store_unwatch_texture :: proc(store: ^Asset_Store, handle: Texture_Handle)",
                                            "doc":  "Remove any watched-texture record associated with handle when handle is destroyed.",
                                            "line":  318,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "asset_store_owns_atlas_texture",
                                            "signature":  "asset_store_owns_atlas_texture :: proc(store: ^Asset_Store, handle: Texture_Handle) -\u003e bool",
                                            "doc":  "Return whether handle is the texture owned by a live Atlas_Slot.",
                                            "line":  329,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_store_resolve",
                                            "signature":  "atlas_store_resolve :: proc(store: ^Asset_Store, handle: Atlas_Handle) -\u003e ^Atlas_Slot",
                                            "doc":  "Resolve handle to a live Atlas_Slot, or nil if invalid or destroyed.",
                                            "line":  340,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resolve_atlas_texture_path",
                                            "signature":  "resolve_atlas_texture_path :: proc(\n\tatlas_path: string,\n\ttex_rel: string,\n\tallocator: mem.Allocator,\n) -\u003e (\n\tstring,\n\tbool,\n)",
                                            "doc":  "Resolve an atlas\u0027s relative texture path against the .atlas file\u0027s directory.",
                                            "line":  354,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_slot_populate",
                                            "signature":  "atlas_slot_populate :: proc(\n\tslot: ^Atlas_Slot,\n\thandle: Atlas_Handle,\n\tparsed: ^Parsed_Atlas,\n\tallocator: mem.Allocator,\n)",
                                            "doc":  "Populate an Atlas_Slot\u0027s region and clip tables from parsed metadata.",
                                            "line":  378,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_slot_release_metadata",
                                            "signature":  "atlas_slot_release_metadata :: proc(slot: ^Atlas_Slot, allocator: mem.Allocator)",
                                            "doc":  "Release all heap strings/slices owned by an Atlas_Slot (without touching its texture).",
                                            "line":  425,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "load_atlas",
                                            "signature":  "load_atlas :: proc(\n\thost: ^Host,\n\tpath: string,\n\tdesc: Atlas_Load_Desc =",
                                            "doc":  "Load a sprite atlas (.atlas metadata + referenced PNG texture) as one validated\nresource group owned by host. Release with destroy_atlas (or release_world_assets\nwhen desc.scope == .World).",
                                            "line":  449,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_atlas_internal",
                                            "signature":  "destroy_atlas_internal :: proc(host: ^Host, handle: Atlas_Handle, slot: ^Atlas_Slot) -\u003e bool",
                                            "doc":  "Internal helper destroying an atlas slot and its owned texture.",
                                            "line":  576,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_atlas",
                                            "signature":  "destroy_atlas :: proc(host: ^Host, handle: Atlas_Handle) -\u003e bool",
                                            "doc":  "Destroy an atlas and its owned PNG texture, invalidating its Atlas_Handle and\nany Region_Handle or Clip_Handle derived from it. Call outside an active draw.",
                                            "line":  601,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_info",
                                            "signature":  "atlas_info :: proc(host: ^Host, handle: Atlas_Handle) -\u003e (Atlas_Info, bool)",
                                            "doc":  "Return metadata (texture handle, dimensions, region/clip counts, scope, revision)\nfor a live Atlas_Handle. Second result is false if stale or invalid.",
                                            "line":  617,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_last_error",
                                            "signature":  "atlas_last_error :: proc(host: ^Host, handle: Atlas_Handle) -\u003e string",
                                            "doc":  "Return the most recent reload diagnostic for an atlas, or \"\" when healthy.",
                                            "line":  641,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_find_region",
                                            "signature":  "atlas_find_region :: proc(\n\thost: ^Host,\n\tatlas: Atlas_Handle,\n\tname: string,\n) -\u003e (\n\tRegion_Handle,\n\tbool,\n)",
                                            "doc":  "Look up a named sprite region inside atlas and return a stable Region_Handle\nthat survives compatible live atlas repacks. Second result is false if not found.",
                                            "line":  652,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_region_sprite",
                                            "signature":  "atlas_region_sprite :: proc(host: ^Host, region: Region_Handle) -\u003e (Sprite_Region, bool)",
                                            "doc":  "Resolve a stable Region_Handle to its current live Sprite_Region in O(1) time.\nReturns false if the owning atlas was destroyed or the handle is invalid.",
                                            "line":  676,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_find_clip",
                                            "signature":  "atlas_find_clip :: proc(\n\thost: ^Host,\n\tatlas: Atlas_Handle,\n\tname: string,\n) -\u003e (\n\tClip_Handle,\n\tbool,\n)",
                                            "doc":  "Look up a named animation clip inside atlas and return a stable Clip_Handle\nthat survives compatible live atlas reloads. Second result is false if not found.",
                                            "line":  692,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "advance_animation",
                                            "signature":  "advance_animation :: proc(\n\thost: ^Host,\n\tplayer: ^Animation_Player,\n\tdt: f32,\n) -\u003e Animation_Event",
                                            "doc":  "Advance player explicitly by dt seconds using the live clip frames stored in host.\nSafe across live atlas reloads (including clip length edits).",
                                            "line":  716,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "animation_current_region",
                                            "signature":  "animation_current_region :: proc(host: ^Host, player: Animation_Player) -\u003e (Sprite_Region, bool)",
                                            "doc":  "Resolve the Sprite_Region for player\u0027s current animation frame in O(1) time.",
                                            "line":  731,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "release_world_assets",
                                            "signature":  "release_world_assets :: proc(host: ^Host)",
                                            "doc":  "Destroy all .World-scoped audio, fonts, atlases, and textures owned by host while keeping all\n.Application-scoped assets intact. Call before reset_world_memory during a world reset.",
                                            "line":  748,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "reload_assets_now",
                                            "signature":  "reload_assets_now :: proc(host: ^Host)",
                                            "doc":  "Mark all watched standalone textures and atlases dirty so they reload on the next\ntop-of-frame reload pass without waiting for file modification polling.\nNo-op when LIVE_RELOAD_ENABLED is false (default in Release builds).",
                                            "line":  779,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "watched_texture_set_error",
                                            "signature":  "watched_texture_set_error :: proc(store: ^Asset_Store, wt: ^Watched_Texture, msg: string)",
                                            "doc":  "Replace a watched standalone texture\u0027s last_error string cleanly.",
                                            "line":  801,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_set_error",
                                            "signature":  "atlas_set_error :: proc(store: ^Asset_Store, slot: ^Atlas_Slot, msg: string)",
                                            "doc":  "Replace an Atlas_Slot\u0027s last_error string cleanly.",
                                            "line":  807,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "reload_watched_texture",
                                            "signature":  "reload_watched_texture :: proc(host: ^Host, wt: ^Watched_Texture, now_ns: u64)",
                                            "doc":  "Execute a single-texture live reload candidate -\u003e validate -\u003e replace transaction.",
                                            "line":  813,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "reload_atlas_transaction",
                                            "signature":  "reload_atlas_transaction :: proc(\n\thost: ^Host,\n\thandle: Atlas_Handle,\n\tslot: ^Atlas_Slot,\n\tnow_ns: u64,\n)",
                                            "doc":  "Execute an atomic transactional reload for one atlas (.atlas metadata + PNG texture).\nValidates syntax, PNG decoding, bounds, and live region/clip name preservation before\ncommitting both texture and metadata together; any failure leaves live assets untouched.",
                                            "line":  887,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "asset_store_poll_reloads",
                                            "signature":  "asset_store_poll_reloads :: proc(host: ^Host, now_ns: u64)",
                                            "doc":  "Top-of-frame main-thread service: poll watched textures and atlases with debouncing\nand apply validated transactional reloads strictly before platform_prepare_draw.",
                                            "line":  1142,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_asset_reload_errors",
                                            "signature":  "host_asset_reload_errors :: proc(host: ^Host) -\u003e int",
                                            "doc":  "Count active asset reload errors across watched textures and atlases.",
                                            "line":  1213,
                                            "kind":  "proc",
                                            "file":  "asset.odin"
                                        },
                                        {
                                            "body":  "Parsed_Atlas_Region :: struct {\n\tname:      string,\n\trect:      Rect,\n\tpivot:     [2]f32,\n\thas_rect:  bool,\n\tline:      int,\n}",
                                            "name":  "Parsed_Atlas_Region",
                                            "signature":  "Parsed_Atlas_Region :: struct {",
                                            "doc":  "",
                                            "line":  8,
                                            "kind":  "struct",
                                            "file":  "atlas_parser.odin"
                                        },
                                        {
                                            "body":  "Parsed_Clip_Frame :: struct {\n\tregion_name: string,\n\tduration:    f32,\n\tline:        int,\n}",
                                            "name":  "Parsed_Clip_Frame",
                                            "signature":  "Parsed_Clip_Frame :: struct {",
                                            "doc":  "",
                                            "line":  16,
                                            "kind":  "struct",
                                            "file":  "atlas_parser.odin"
                                        },
                                        {
                                            "body":  "Parsed_Atlas_Clip :: struct {\n\tname:    string,\n\tlooping: bool,\n\tframes:  [dynamic]Parsed_Clip_Frame,\n\tline:    int,\n}",
                                            "name":  "Parsed_Atlas_Clip",
                                            "signature":  "Parsed_Atlas_Clip :: struct {",
                                            "doc":  "",
                                            "line":  22,
                                            "kind":  "struct",
                                            "file":  "atlas_parser.odin"
                                        },
                                        {
                                            "body":  "Parsed_Atlas :: struct {\n\tallocator:    mem.Allocator,\n\ttexture_path: string,\n\tfilter:       Texture_Filter,\n\tblend:        Blend_Mode,\n\tregions:      [dynamic]Parsed_Atlas_Region,\n\tclips:        [dynamic]Parsed_Atlas_Clip,\n}",
                                            "name":  "Parsed_Atlas",
                                            "signature":  "Parsed_Atlas :: struct {",
                                            "doc":  "",
                                            "line":  29,
                                            "kind":  "struct",
                                            "file":  "atlas_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parsed_atlas_destroy",
                                            "signature":  "parsed_atlas_destroy :: proc(parsed: ^Parsed_Atlas)",
                                            "doc":  "Release all strings and arrays owned by parsed.",
                                            "line":  39,
                                            "kind":  "proc",
                                            "file":  "atlas_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "strip_atlas_comment",
                                            "signature":  "strip_atlas_comment :: proc(line: string) -\u003e string",
                                            "doc":  "Strip a trailing # comment from one metadata line and trim surrounding whitespace.",
                                            "line":  59,
                                            "kind":  "proc",
                                            "file":  "atlas_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parse_csv_floats",
                                            "signature":  "parse_csv_floats :: proc(text: string, out: []f32) -\u003e bool",
                                            "doc":  "Parse a comma-separated list of floats into out. Returns false if count or syntax mismatches.",
                                            "line":  68,
                                            "kind":  "proc",
                                            "file":  "atlas_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parse_atlas_text",
                                            "signature":  "parse_atlas_text :: proc(\n\tsource_name: string,\n\ttext: string,\n\tallocator: mem.Allocator,\n) -\u003e (\n\tparsed: Parsed_Atlas,\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Parse a MonOdin line-based .atlas metadata document into Parsed_Atlas.\nValidates syntax, unique region/clip names, positive rect/duration values, and\nclip frame references. On failure, returns a diagnostic with path and line number.",
                                            "line":  96,
                                            "kind":  "proc",
                                            "file":  "atlas_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "validate_atlas_bounds",
                                            "signature":  "validate_atlas_bounds :: proc(\n\tsource_name: string,\n\tparsed: ^Parsed_Atlas,\n\ttex_w, tex_h: i32,\n\tallocator: mem.Allocator,\n) -\u003e (\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Validate that every parsed region rectangle lies within [0, tex_w] x [0, tex_h].",
                                            "line":  364,
                                            "kind":  "proc",
                                            "file":  "atlas_parser.odin"
                                        },
                                        {
                                            "body":  "Atlas_Handle :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Atlas_Handle",
                                            "signature":  "Atlas_Handle :: struct {",
                                            "doc":  "Stable handle referencing a loaded sprite atlas owned by Host.\nZero-valued Atlas_Handle{} is invalid.",
                                            "line":  5,
                                            "kind":  "struct",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "Region_Handle :: struct {\n\tatlas: Atlas_Handle,\n\tslot:  u32,\n}",
                                            "name":  "Region_Handle",
                                            "signature":  "Region_Handle :: struct {",
                                            "doc":  "Stable handle referencing a named sprite region inside an Atlas_Handle.\nSurvives compatible live atlas repacks when the region name remains present.",
                                            "line":  12,
                                            "kind":  "struct",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "Clip_Handle :: struct {\n\tatlas: Atlas_Handle,\n\tslot:  u32,\n}",
                                            "name":  "Clip_Handle",
                                            "signature":  "Clip_Handle :: struct {",
                                            "doc":  "Stable handle referencing a named animation clip inside an Atlas_Handle.\nSurvives compatible live atlas reloads when the clip name remains present.",
                                            "line":  19,
                                            "kind":  "struct",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "Animation_Frame :: struct {\n\tregion:   Region_Handle,\n\tduration: f32, // Strictly positive duration in seconds.\n}",
                                            "name":  "Animation_Frame",
                                            "signature":  "Animation_Frame :: struct {",
                                            "doc":  "Single frame in an animation clip: stable region handle plus duration in seconds.",
                                            "line":  25,
                                            "kind":  "struct",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "Animation_Event :: struct {\n\tframe_changed: bool, // True if frame_index changed during this step.\n\tframe_index:   int,  // Active frame index after stepping.\n\tcompleted:     bool, // Fires once when a non-looping clip ends, or when a looping clip wraps.\n\tloop_count:    int,  // Number of full wrap-arounds completed during this step (looping clips).\n}",
                                            "name":  "Animation_Event",
                                            "signature":  "Animation_Event :: struct {",
                                            "doc":  "Events produced by one explicit advance_animation or advance_animation_frames step.",
                                            "line":  31,
                                            "kind":  "struct",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "Animation_Player :: struct {\n\tclip:        Clip_Handle,\n\tframe_index: int,\n\telapsed:     f32,  // Accumulated seconds within the current frame.\n\tspeed:       f32,  // Playback rate multiplier (\u003c= 0 defaults to 1.0).\n\tplaying:     bool,\n\tfinished:    bool, // True once a non-looping clip completes; prevents duplicate completion events.\n}",
                                            "name":  "Animation_Player",
                                            "signature":  "Animation_Player :: struct {",
                                            "doc":  "Game-owned playback cursor for an animation clip. Advance explicitly in game.update.",
                                            "line":  39,
                                            "kind":  "struct",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "atlas_handle_valid",
                                            "signature":  "atlas_handle_valid :: proc(handle: Atlas_Handle) -\u003e bool",
                                            "doc":  "Return whether handle carries a non-zero generation.",
                                            "line":  49,
                                            "kind":  "proc",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "region_handle_valid",
                                            "signature":  "region_handle_valid :: proc(handle: Region_Handle) -\u003e bool",
                                            "doc":  "Return whether handle references a valid atlas handle.",
                                            "line":  54,
                                            "kind":  "proc",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "clip_handle_valid",
                                            "signature":  "clip_handle_valid :: proc(handle: Clip_Handle) -\u003e bool",
                                            "doc":  "Return whether handle references a valid atlas handle.",
                                            "line":  59,
                                            "kind":  "proc",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "animation_play",
                                            "signature":  "animation_play :: proc(clip: Clip_Handle, speed: f32 = 1) -\u003e Animation_Player",
                                            "doc":  "Create an Animation_Player starting at frame 0 of clip with playback active.",
                                            "line":  64,
                                            "kind":  "proc",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "animation_restart",
                                            "signature":  "animation_restart :: proc(player: ^Animation_Player)",
                                            "doc":  "Restart player from frame 0 while preserving its clip and speed.",
                                            "line":  76,
                                            "kind":  "proc",
                                            "file":  "animation.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "advance_animation_frames",
                                            "signature":  "advance_animation_frames :: proc(\n\tplayer: ^Animation_Player,\n\tframes: []Animation_Frame,\n\tlooping: bool,\n\tdt: f32,\n) -\u003e Animation_Event",
                                            "doc":  "Advance player across dt seconds using an explicit frame slice and looping policy.\nHandles multi-frame steps across arbitrary elapsed durations and fires completed\nstrictly once for non-looping clips. Pure procedure usable without a window.",
                                            "line":  86,
                                            "kind":  "proc",
                                            "file":  "animation.odin"
                                        }
                                    ],
                        "title":  "Assets, Atlases \u0026 Animation",
                        "files":  [
                                      "asset.odin",
                                      "atlas_parser.odin",
                                      "animation.odin"
                                  ],
                        "id":  "assets",
                        "desc":  "Scoped Application/World PNG and .atlas ownership, transactional live reload, and explicit frame-animation playback."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "DEFAULT_CONFIG_POLL_NS",
                                            "signature":  "DEFAULT_CONFIG_POLL_NS :: u64(50_000_000)      // 50 ms file poll interval.",
                                            "doc":  "",
                                            "line":  12,
                                            "kind":  "const",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DEFAULT_CONFIG_DEBOUNCE_NS",
                                            "signature":  "DEFAULT_CONFIG_DEBOUNCE_NS :: u64(75_000_000)  // 75 ms save debounce window.",
                                            "doc":  "",
                                            "line":  13,
                                            "kind":  "const",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MAX_CONFIG_LOCK_RETRIES",
                                            "signature":  "MAX_CONFIG_LOCK_RETRIES :: 12",
                                            "doc":  "",
                                            "line":  14,
                                            "kind":  "const",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "Config_Save_Conflict :: enum {\n\tReject_External_Changes, // Refuse to overwrite if disk File_Stamp changed externally.\n\tForce_Overwrite,         // Overwrite the file on disk regardless of external edits.\n}",
                                            "name":  "Config_Save_Conflict",
                                            "signature":  "Config_Save_Conflict :: enum {",
                                            "doc":  "Policy controlling how config_save handles a file modified externally since last load/save.",
                                            "line":  17,
                                            "kind":  "enum",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "Config_Save_Status :: enum {\n\tSaved,\n\tInvalid_Handle,\n\tExternal_Conflict,\n\tWrite_Failed,\n}",
                                            "name":  "Config_Save_Status",
                                            "signature":  "Config_Save_Status :: enum {",
                                            "doc":  "Outcome returned by config_save and config_save_by_id.",
                                            "line":  23,
                                            "kind":  "enum",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "Config_Reload_Policy :: enum {\n\tImmediate, // Apply on revision change at the pre-update boundary.\n\tOn_Spawn,  // Apply when spawning new entities.\n\tOn_Reset,  // Apply on world reset (for values requiring world reconstruction).\n}",
                                            "name":  "Config_Reload_Policy",
                                            "signature":  "Config_Reload_Policy :: enum {",
                                            "doc":  "Documents when game code should apply a validated config reload.",
                                            "line":  31,
                                            "kind":  "enum",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "Config_Id :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Config_Id",
                                            "signature":  "Config_Id :: struct {",
                                            "doc":  "Untyped generational identifier used by inspection tools to query any registered config.",
                                            "line":  38,
                                            "kind":  "struct",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "Config_Handle :: struct($T: typeid) {\n\tid: Config_Id,\n}",
                                            "name":  "Config_Handle",
                                            "signature":  "Config_Handle :: struct($T: typeid) {",
                                            "doc":  "Compile-time typed handle referencing a registered config struct T owned by Host.",
                                            "line":  44,
                                            "kind":  "struct",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "Config_Desc :: struct($T: typeid) {\n\trecord_name: string,                                          // Expected header name in file (defaults to Odin type name).\n\tpath:        string,                                          // Path to the line-based config file.\n\tdefaults:    T,                                               // Default values applied before reading file fields.\n\tpolicy:      Config_Reload_Policy,                            // Reload application policy metadata.\n\tconstraints: []Config_Constraint,                             // Optional per-field numeric min/max bounds.\n\tvalidator:   proc(value: ^T, err: ^strings.Builder) -\u003e bool,  // Optional semantic validator run before publish.\n\twatch:       bool,                                            // Enable live file watching.\n}",
                                            "name":  "Config_Desc",
                                            "signature":  "Config_Desc :: struct($T: typeid) {",
                                            "doc":  "Descriptor passed to register_config for a typed Odin config struct T.",
                                            "line":  49,
                                            "kind":  "struct",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "Config_Meta :: struct {\n\tid:          Config_Id,\n\trecord_name: string,\n\tpath:        string,\n\tpolicy:      Config_Reload_Policy,\n\trevision:    u32,\n\ttype_id:     typeid,\n\tfields:      []Config_Field_Meta,\n\tlast_error:  string,\n}",
                                            "name":  "Config_Meta",
                                            "signature":  "Config_Meta :: struct {",
                                            "doc":  "Read-only inspector metadata for one registered config record.",
                                            "line":  60,
                                            "kind":  "struct",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "Config_Validator_Thunk",
                                            "signature":  "Config_Validator_Thunk :: #type proc(fn: rawptr, value: rawptr, err: ^strings.Builder) -\u003e bool",
                                            "doc":  "",
                                            "line":  71,
                                            "kind":  "const",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "Config_Slot :: struct {\n\trecord_name:     string,\n\tpath:            string,\n\ttype_id:         typeid,\n\tstruct_size:     int,\n\tstruct_align:    int,\n\tpolicy:          Config_Reload_Policy,\n\tdefaults_buf:    []u8,\n\tlive_buf:        []u8,\n\tfields:          [dynamic]Config_Field_Meta,\n\tconstraints:     [dynamic]Config_Constraint,\n\tvalidator_fn:    rawptr,\n\tvalidator_thunk: Config_Validator_Thunk,\n\tstamp:           File_Stamp,\n\tdirty:           bool,\n\tdirty_since_ns:  u64,\n\tretry_count:     int,\n\tlast_error:      string,\n\twatch:           bool,\n\tgeneration:      u32,\n\trevision:        u32,\n\talive:           bool,\n}",
                                            "name":  "Config_Slot",
                                            "signature":  "Config_Slot :: struct {",
                                            "doc":  "",
                                            "line":  73,
                                            "kind":  "struct",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "Config_Store :: struct {\n\tallocator:      mem.Allocator,\n\tstring_arena:   mem_virtual.Arena,\n\tstring_pool:    mem.Allocator,\n\tinterned:       [dynamic]string,\n\tslots:          [dynamic]Config_Slot,\n\tdebounce_ns:    u64,\n\tpoll_interval:  u64,\n\tlast_poll_ns:   u64,\n\treload_count:   u64,\n\tarena_ready:    bool,\n}",
                                            "name":  "Config_Store",
                                            "signature":  "Config_Store :: struct {",
                                            "doc":  "",
                                            "line":  97,
                                            "kind":  "struct",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_id_valid",
                                            "signature":  "config_id_valid :: proc(id: Config_Id) -\u003e bool",
                                            "doc":  "Return whether id carries a non-zero generation.",
                                            "line":  111,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_handle_valid",
                                            "signature":  "config_handle_valid :: proc(handle: Config_Handle($T)) -\u003e bool",
                                            "doc":  "Return whether handle carries a non-zero generation.",
                                            "line":  116,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_store_init",
                                            "signature":  "config_store_init :: proc(store: ^Config_Store, debounce_ms: int, allocator: mem.Allocator) -\u003e bool",
                                            "doc":  "Initialize store with allocator, an append-only persistent string interning arena,\nand optional debounce_ms (0 selects 75 ms). Returns false if arena init fails.",
                                            "line":  122,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_store_destroy",
                                            "signature":  "config_store_destroy :: proc(store: ^Config_Store)",
                                            "doc":  "Release all registered configs and destroy the append-only string interning arena.",
                                            "line":  139,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_intern_string",
                                            "signature":  "config_intern_string :: proc(store: ^Config_Store, value: string) -\u003e string",
                                            "doc":  "Intern a string into store\u0027s append-only pool (deduplicating identical values)\nso slices copied by game code stay valid across all subsequent live reloads.",
                                            "line":  163,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "intern_struct_strings",
                                            "signature":  "intern_struct_strings :: proc(store: ^Config_Store, buf: rawptr, fields: []Config_Field_Meta)",
                                            "doc":  "Intern all string fields inside a struct buffer through store\u0027s persistent pool\nso default and parsed string fields share identical lifetime guarantees.",
                                            "line":  180,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_store_resolve",
                                            "signature":  "config_store_resolve :: proc(store: ^Config_Store, id: Config_Id) -\u003e ^Config_Slot",
                                            "doc":  "Resolve id to a live Config_Slot, or nil if invalid.",
                                            "line":  190,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_slot_set_error",
                                            "signature":  "config_slot_set_error :: proc(store: ^Config_Store, slot: ^Config_Slot, msg: string)",
                                            "doc":  "Replace slot.last_error cleanly on store.allocator.",
                                            "line":  204,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "default_record_name",
                                            "signature":  "default_record_name :: proc(T: typeid) -\u003e string",
                                            "doc":  "Extract the short Odin struct name (without package qualifier) for default record_name.",
                                            "line":  210,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "evaluate_config_candidate",
                                            "signature":  "evaluate_config_candidate :: proc(\n\tstore: ^Config_Store,\n\tslot: ^Config_Slot,\n\ttext: string,\n\tcand_buf: []u8,\n\tcand_fields: []Config_Field_Meta,\n) -\u003e (\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Validate and apply candidate file text into temporary struct/metadata buffers.\nOnly mutates candidate outputs; caller swaps into slot on success.",
                                            "line":  220,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "clean_config_path",
                                            "signature":  "clean_config_path :: proc(path: string, allocator: mem.Allocator) -\u003e (string, bool)",
                                            "doc":  "Clean and normalize a config file path into allocator.",
                                            "line":  273,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "register_config",
                                            "signature":  "register_config :: proc(host: ^Host, desc: Config_Desc($T)) -\u003e (Config_Handle(T), bool)",
                                            "doc":  "Register a typed Odin config struct T with host, load its initial values from\ndesc.path on top of desc.defaults, run constraints and optional semantic validator,\nand publish revision 1. Returns false with a diagnostic if schema, parse, or validation fails.",
                                            "line":  281,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_get",
                                            "signature":  "config_get :: proc(host: ^Host, handle: Config_Handle($T)) -\u003e (value: T, revision: u32, ok: bool)",
                                            "doc":  "Read the currently published typed value and monotonic revision for handle.\nReturned strings point into the host\u0027s append-only intern pool and stay valid\nacross all subsequent live reloads.",
                                            "line":  402,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_revision",
                                            "signature":  "config_revision :: proc(host: ^Host, handle: Config_Handle($T)) -\u003e u32",
                                            "doc":  "Return the current monotonic revision number for handle (0 if invalid).",
                                            "line":  413,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_last_error",
                                            "signature":  "config_last_error :: proc(host: ^Host, handle: Config_Handle($T)) -\u003e string",
                                            "doc":  "Return the most recent reload error diagnostic for handle, or \"\" when healthy.",
                                            "line":  423,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_count",
                                            "signature":  "config_count :: proc(host: ^Host) -\u003e int",
                                            "doc":  "Return the total number of registered config records on host.",
                                            "line":  433,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_meta_at",
                                            "signature":  "config_meta_at :: proc(host: ^Host, index: int) -\u003e (Config_Meta, bool)",
                                            "doc":  "Return read-only inspector metadata (fields, Odin types, UI hints, revision,\nreload policy, and any error) for the registered config at index.",
                                            "line":  439,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_meta",
                                            "signature":  "config_meta :: proc(host: ^Host, handle: Config_Handle($T)) -\u003e (Config_Meta, bool)",
                                            "doc":  "Return read-only inspector metadata for a typed Config_Handle.",
                                            "line":  462,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_find_field",
                                            "signature":  "config_find_field :: proc(meta: Config_Meta, name: string) -\u003e (Config_Field_Meta, bool)",
                                            "doc":  "Look up one field\u0027s reflection and UI hint metadata inside meta by name.",
                                            "line":  472,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_read_field_any",
                                            "signature":  "config_read_field_any :: proc(host: ^Host, id: Config_Id, field_name: string) -\u003e (any, bool)",
                                            "doc":  "Return a validated Odin `any` referencing the live published value of field_name\non config id (intended for debug inspectors). Valid until the next pre-update reload.",
                                            "line":  484,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_read_scalar_f64",
                                            "signature":  "config_read_scalar_f64 :: proc(ptr: rawptr, kind: Config_Field_Kind, size: int) -\u003e (f64, bool)",
                                            "doc":  "Read a scalar numeric field value as f64 for constraint checking and serialization.",
                                            "line":  501,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_apply_bytes",
                                            "signature":  "config_apply_bytes :: proc(host: ^Host, id: Config_Id, cand_bytes: []u8) -\u003e (err_msg: string, ok: bool)",
                                            "doc":  "Validate an untyped candidate byte buffer for config id against all registered\nconstraints and semantic validators, intern any string fields, publish into live\nstorage, and increment revision. Keeps existing live values untouched on failure.",
                                            "line":  540,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_set",
                                            "signature":  "config_set :: proc(host: ^Host, handle: Config_Handle($T), value: T) -\u003e (err_msg: string, ok: bool)",
                                            "doc":  "Validate an in-memory config value against all registered constraints and semantic\nvalidators, intern any string fields, publish into live storage, and increment revision.\nKeeps existing live values untouched on validation failure.",
                                            "line":  596,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_reset_defaults",
                                            "signature":  "config_reset_defaults :: proc(host: ^Host, id: Config_Id) -\u003e bool",
                                            "doc":  "Reset the live values of config id back to its registered defaults and increment revision.",
                                            "line":  607,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_field_constraint",
                                            "signature":  "config_field_constraint :: proc(host: ^Host, id: Config_Id, field_name: string) -\u003e (Config_Constraint, bool)",
                                            "doc":  "Return optional min/max constraint bounds registered for field_name on config id.",
                                            "line":  623,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "write_config_field_value",
                                            "signature":  "write_config_field_value :: proc(b: ^strings.Builder, ptr: rawptr, f: Config_Field_Meta)",
                                            "doc":  "Format a single typed scalar/array/enum/string config field value into builder b.",
                                            "line":  637,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "format_config_to_string",
                                            "signature":  "format_config_to_string :: proc(host: ^Host, id: Config_Id, allocator: mem.Allocator) -\u003e (string, bool)",
                                            "doc":  "Serialize a registered config record (including its [Slider(min, max)] UI hints) into\nMonOdin\u0027s line-based .cfg text format allocated with allocator.",
                                            "line":  772,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "write_file_atomic",
                                            "signature":  "write_file_atomic :: proc(path: string, data: []u8) -\u003e bool",
                                            "doc":  "Atomically write data to path by writing a sibling temp file and replacing path via\nWin32 MoveFileExW(MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH).",
                                            "line":  800,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_save_by_id",
                                            "signature":  "config_save_by_id :: proc(\n\thost: ^Host,\n\tid: Config_Id,\n\tconflict: Config_Save_Conflict = .Reject_External_Changes,\n) -\u003e Config_Save_Status",
                                            "doc":  "Save the live values and UI hints of config id back to its source .cfg file atomically.\nChecks for external on-disk modifications when conflict == .Reject_External_Changes, and\nupdates the tracked File_Stamp on success so saving does not trigger a spurious reload.",
                                            "line":  822,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_save",
                                            "signature":  "config_save :: proc(\n\thost: ^Host,\n\thandle: Config_Handle($T),\n\tconflict: Config_Save_Conflict = .Reject_External_Changes,\n) -\u003e Config_Save_Status",
                                            "doc":  "Save the live values and UI hints of typed config handle back to its source .cfg file\natomically. See config_save_by_id for conflict-handling semantics.",
                                            "line":  858,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "reload_configs_now",
                                            "signature":  "reload_configs_now :: proc(host: ^Host)",
                                            "doc":  "Mark all watched configs dirty so they reload on the next pre-update boundary\nwithout waiting for the debounce window.\nNo-op when LIVE_RELOAD_ENABLED is false (default in Release builds).",
                                            "line":  869,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_config_reload_errors",
                                            "signature":  "host_config_reload_errors :: proc(host: ^Host) -\u003e int",
                                            "doc":  "Count registered configs currently holding a reload diagnostic error.",
                                            "line":  884,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "reload_config_slot",
                                            "signature":  "reload_config_slot :: proc(store: ^Config_Store, slot: ^Config_Slot, now_ns: u64)",
                                            "doc":  "Attempt to reload one config slot atomically, keeping previous live values AND\nprevious UI hints untouched if reading, parsing, constraints, or semantic validation fail.",
                                            "line":  896,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "config_store_poll_reloads",
                                            "signature":  "config_store_poll_reloads :: proc(host: ^Host, now_ns: u64)",
                                            "doc":  "Pre-update boundary service: poll watched config files with debouncing and\npublish validated updates before any simulation ticks run for the frame.",
                                            "line":  974,
                                            "kind":  "proc",
                                            "file":  "config.odin"
                                        },
                                        {
                                            "body":  "UI_Hint_Kind :: enum {\n\tNone,\n\tSlider,\n}",
                                            "name":  "UI_Hint_Kind",
                                            "signature":  "UI_Hint_Kind :: enum {",
                                            "doc":  "",
                                            "line":  10,
                                            "kind":  "enum",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "UI_Hint :: struct {\n\tkind: UI_Hint_Kind,\n\tmin:  f64,\n\tmax:  f64,\n}",
                                            "name":  "UI_Hint",
                                            "signature":  "UI_Hint :: struct {",
                                            "doc":  "Inline UI hint parsed from a line such as \"[Slider(0, 45)]\" above a config field.",
                                            "line":  16,
                                            "kind":  "struct",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "Config_Field_Kind :: enum {\n\tFloat,\n\tInt,\n\tUint,\n\tBool,\n\tString,\n\tEnum,\n\tArray_Float,\n\tArray_Int,\n\tArray_Uint,\n}",
                                            "name":  "Config_Field_Kind",
                                            "signature":  "Config_Field_Kind :: enum {",
                                            "doc":  "",
                                            "line":  22,
                                            "kind":  "enum",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "Config_Field_Meta :: struct {\n\tname:        string,\n\tkind:        Config_Field_Kind,\n\ttype_id:     typeid,\n\toffset:      uintptr,\n\tsize:        int,\n\telem_count:  int,\n\thint:        UI_Hint,\n\tsource_line: int,\n\tfrom_file:   bool,\n}",
                                            "name":  "Config_Field_Meta",
                                            "signature":  "Config_Field_Meta :: struct {",
                                            "doc":  "Per-field reflection and UI hint metadata exposed for a debug inspector.",
                                            "line":  35,
                                            "kind":  "struct",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "Config_Constraint :: struct {\n\tfield:   string,\n\thas_min: bool,\n\tmin_val: f64,\n\thas_max: bool,\n\tmax_val: f64,\n}",
                                            "name":  "Config_Constraint",
                                            "signature":  "Config_Constraint :: struct {",
                                            "doc":  "Optional numeric min/max constraint enforced on a config field during load/reload.",
                                            "line":  48,
                                            "kind":  "struct",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "Parsed_Config_Field :: struct {\n\tname:  string,\n\tvalue: string,\n\thint:  UI_Hint,\n\tline:  int,\n}",
                                            "name":  "Parsed_Config_Field",
                                            "signature":  "Parsed_Config_Field :: struct {",
                                            "doc":  "",
                                            "line":  56,
                                            "kind":  "struct",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "Parsed_Config :: struct {\n\tallocator:   mem.Allocator,\n\trecord_name: string,\n\theader_line: int,\n\tfields:      [dynamic]Parsed_Config_Field,\n}",
                                            "name":  "Parsed_Config",
                                            "signature":  "Parsed_Config :: struct {",
                                            "doc":  "",
                                            "line":  63,
                                            "kind":  "struct",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parsed_config_destroy",
                                            "signature":  "parsed_config_destroy :: proc(parsed: ^Parsed_Config)",
                                            "doc":  "Release all memory owned by parsed.",
                                            "line":  71,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "strip_config_comment",
                                            "signature":  "strip_config_comment :: proc(raw_line: string) -\u003e string",
                                            "doc":  "Strip a # comment that sits outside double-quoted string literals and trim spaces.",
                                            "line":  83,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parse_ui_hint",
                                            "signature":  "parse_ui_hint :: proc(\n\tsource_name: string,\n\tline_num: int,\n\tline: string,\n\tallocator: mem.Allocator,\n) -\u003e (\n\thint: UI_Hint,\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Parse an inline UI hint line such as \"[Slider(0, 45)]\".",
                                            "line":  112,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parse_config_text",
                                            "signature":  "parse_config_text :: proc(\n\tsource_name: string,\n\ttext: string,\n\tallocator: mem.Allocator,\n) -\u003e (\n\tparsed: Parsed_Config,\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Parse one line-based config file into a Parsed_Config record with UI hints and\nline numbers. Rejects missing headers, duplicate fields, and malformed or orphan hints.",
                                            "line":  153,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "classify_config_field_type",
                                            "signature":  "classify_config_field_type :: proc(\n\tti: ^runtime.Type_Info,\n) -\u003e (\n\tkind: Config_Field_Kind,\n\telem_count: int,\n\tok: bool,\n)",
                                            "doc":  "Classify one Odin struct field type for config parsing and reflection metadata.",
                                            "line":  271,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "build_config_field_schema",
                                            "signature":  "build_config_field_schema :: proc(\n\tT: typeid,\n\tallocator: mem.Allocator,\n) -\u003e (\n\tfields: [dynamic]Config_Field_Meta,\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Inspect Odin struct type T and construct its Config_Field_Meta descriptor list.\nRejects non-structs or fields containing pointers, slices, dynamic arrays, or maps.",
                                            "line":  320,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "write_float_value",
                                            "signature":  "write_float_value :: proc(dst: rawptr, size: int, val: f64) -\u003e bool",
                                            "doc":  "Write a parsed floating-point number into a f32 or f64 destination pointer.",
                                            "line":  367,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "write_int_value",
                                            "signature":  "write_int_value :: proc(dst: rawptr, size: int, val: i64) -\u003e bool",
                                            "doc":  "Write a parsed signed integer into a 1/2/4/8-byte signed integer destination.",
                                            "line":  383,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "write_uint_value",
                                            "signature":  "write_uint_value :: proc(dst: rawptr, size: int, val: u64) -\u003e bool",
                                            "doc":  "Write a parsed unsigned integer into a 1/2/4/8-byte unsigned integer destination.",
                                            "line":  405,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parse_quoted_string",
                                            "signature":  "parse_quoted_string :: proc(\n\traw: string,\n\tstring_pool: mem.Allocator,\n) -\u003e (\n\tresult: string,\n\tok: bool,\n)",
                                            "doc":  "Unescape a double-quoted config string literal into an interned copy allocated\nfrom string_pool (so copied string slices survive all subsequent live reloads).",
                                            "line":  428,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "parse_bracket_list",
                                            "signature":  "parse_bracket_list :: proc(raw: string, allocator: mem.Allocator) -\u003e (items: [dynamic]string, ok: bool)",
                                            "doc":  "Split a bracketed list \"[a, b, c]\" into trimmed element tokens.",
                                            "line":  473,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "read_scalar_as_f64",
                                            "signature":  "read_scalar_as_f64 :: proc(ptr: rawptr, meta: Config_Field_Meta) -\u003e (val: f64, is_numeric: bool)",
                                            "doc":  "Read a numeric scalar field\u0027s value as f64 for constraint checking.",
                                            "line":  507,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "apply_parsed_config",
                                            "signature":  "apply_parsed_config :: proc(\n\tsource_name: string,\n\texpected_record: string,\n\tparsed: ^Parsed_Config,\n\tdst_struct: rawptr,\n\tfields_meta: []Config_Field_Meta,\n\tconstraints: []Config_Constraint,\n\tstring_pool: mem.Allocator,\n\terr_allocator: mem.Allocator,\n) -\u003e (\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Apply a Parsed_Config onto a candidate struct buffer (pre-initialized with defaults),\npopulate candidate field metadata (hints and source lines), and enforce numeric\nconstraints. Interns any string values in string_pool. Returns exact file:line errors.",
                                            "line":  534,
                                            "kind":  "proc",
                                            "file":  "config_parser.odin"
                                        }
                                    ],
                        "title":  "Typed Config \u0026 Live Tuning",
                        "files":  [
                                      "config.odin",
                                      "config_parser.odin"
                                  ],
                        "id":  "config",
                        "desc":  "Line-based .cfg parser, Odin struct reflection, [Slider(min, max)] UI hints, interned strings, and pre-update revisions."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "Entity_Id :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Entity_Id",
                                            "signature":  "Entity_Id :: struct {",
                                            "doc":  "Generational handle identifying an entity in an Entity_Pool.\nA zero-valued Entity_Id{} (generation == 0) is always invalid.",
                                            "line":  8,
                                            "kind":  "struct",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "Entity_Flag :: enum u32 {\n\tActive,\n\tVisible,\n\tCollidable,\n}",
                                            "name":  "Entity_Flag",
                                            "signature":  "Entity_Flag :: enum u32 {",
                                            "doc":  "",
                                            "line":  13,
                                            "kind":  "enum",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "Entity_Flags",
                                            "signature":  "Entity_Flags :: distinct bit_set[Entity_Flag; u32]",
                                            "doc":  "",
                                            "line":  19,
                                            "kind":  "type",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ENTITY_FLAGS_DEFAULT",
                                            "signature":  "ENTITY_FLAGS_DEFAULT :: Entity_Flags{.Active, .Visible, .Collidable}",
                                            "doc":  "",
                                            "line":  21,
                                            "kind":  "const",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "Entity_Header :: struct {\n\tid:    Entity_Id,\n\tflags: Entity_Flags,\n}",
                                            "name":  "Entity_Header",
                                            "signature":  "Entity_Header :: struct {",
                                            "doc":  "Common entity header that game entity structs may embed (`using header: Entity_Header`).\nWhen an entity type has a `flags: Entity_Flags` field, destroy_entity immediately\nclears .Active and .Collidable before deferred dense compaction runs.",
                                            "line":  26,
                                            "kind":  "struct",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "Entity_Slot :: struct {\n\tdense_index:     u32,\n\tgeneration:      u32,\n\talive:           bool, // False immediately on destroy_entity, before dense compaction.\n\tin_dense:        bool, // True while an element occupies dense[dense_index].\n\tpending_destroy: bool,\n\tpending_spawn:   bool,\n}",
                                            "name":  "Entity_Slot",
                                            "signature":  "Entity_Slot :: struct {",
                                            "doc":  "",
                                            "line":  31,
                                            "kind":  "struct",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "Pending_Entity_Spawn :: struct($Entity: typeid) {\n\tid:    Entity_Id,\n\tvalue: Entity,\n}",
                                            "name":  "Pending_Entity_Spawn",
                                            "signature":  "Pending_Entity_Spawn :: struct($Entity: typeid) {",
                                            "doc":  "",
                                            "line":  40,
                                            "kind":  "struct",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "Entity_Pool :: struct($Entity: typeid) {\n\tallocator:       mem.Allocator,\n\tdense:           [dynamic]Entity,\n\tdense_ids:       [dynamic]Entity_Id,\n\tslots:           [dynamic]Entity_Slot,\n\tfree_slots:      [dynamic]u32,\n\tpending_spawns:  [dynamic]Pending_Entity_Spawn(Entity),\n\tpending_destroy: [dynamic]Entity_Id,\n\tlive_count:      int,\n\titer_depth:      int,\n}",
                                            "name":  "Entity_Pool",
                                            "signature":  "Entity_Pool :: struct($Entity: typeid) {",
                                            "doc":  "Contiguous dense entity storage with generational handles, handle-to-dense-index\nmapping, immediate-deactivation destroy, and deferred swap-removal compaction.\nUsable headlessly without a window or Host.",
                                            "line":  48,
                                            "kind":  "struct",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_id_valid",
                                            "signature":  "entity_id_valid :: proc(id: Entity_Id) -\u003e bool",
                                            "doc":  "Return whether id carries a non-zero generation (does not test pool membership).",
                                            "line":  61,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_pool_init",
                                            "signature":  "entity_pool_init :: proc(pool: ^Entity_Pool($Entity), allocator: mem.Allocator, capacity: int = 0)",
                                            "doc":  "Initialize pool with allocator (typically host_allocators(host).world_allocator)\nand optional initial capacity to avoid early resizes.",
                                            "line":  67,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_pool_destroy",
                                            "signature":  "entity_pool_destroy :: proc(pool: ^Entity_Pool($Entity))",
                                            "doc":  "Release all backing arrays owned by pool (unnecessary if backed by a reset arena).",
                                            "line":  85,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_pool_clear",
                                            "signature":  "entity_pool_clear :: proc(pool: ^Entity_Pool($Entity))",
                                            "doc":  "Clear all entities from pool while preserving allocated capacity and bumping all\noccupied slot generations so existing handles stay permanently invalidated.",
                                            "line":  97,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_pool_begin_iter",
                                            "signature":  "entity_pool_begin_iter :: proc(pool: ^Entity_Pool($Entity))",
                                            "doc":  "Mark the beginning of an iteration scope over pool\u0027s dense storage. Spawns\nrequested while iter_depth \u003e 0 are queued until flush_entity_pool.",
                                            "line":  125,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_pool_end_iter",
                                            "signature":  "entity_pool_end_iter :: proc(pool: ^Entity_Pool($Entity))",
                                            "doc":  "End an iteration scope opened by entity_pool_begin_iter.",
                                            "line":  130,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "spawn_entity",
                                            "signature":  "spawn_entity :: proc(pool: ^Entity_Pool($Entity), value: Entity) -\u003e Entity_Id",
                                            "doc":  "Spawn a new entity initialized to value and return its generational Entity_Id.\nIf Entity has an `id: Entity_Id` field, populates it automatically. When called\nwhile iterating (iter_depth \u003e 0), defers dense insertion until flush_entity_pool\nwhile still returning the entity\u0027s final Entity_Id immediately.",
                                            "line":  140,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_entity",
                                            "signature":  "destroy_entity :: proc(pool: ^Entity_Pool($Entity), id: Entity_Id) -\u003e bool",
                                            "doc":  "Request destruction of id. Immediately marks the entity dead (so entity_get and\nentity_valid fail right away) and clears its .Active and .Collidable flags (when\nEntity has a `flags: Entity_Flags` field) so subsequent collision sweeps in the\nsame tick cannot hit it. Dense swap-removal is deferred until flush_entity_pool.\nReturns false if id is already invalid or destroyed.",
                                            "line":  188,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "flush_entity_pool",
                                            "signature":  "flush_entity_pool :: proc(pool: ^Entity_Pool($Entity))",
                                            "doc":  "Commit deferred destroys (via O(1) swap-removal while updating dense-index maps\nand incrementing freed slot generations) and append any deferred spawns.\nMust be called outside entity iteration (iter_depth == 0).",
                                            "line":  217,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_valid",
                                            "signature":  "entity_valid :: proc(pool: ^Entity_Pool($Entity), id: Entity_Id) -\u003e bool",
                                            "doc":  "Return whether id resolves to a currently live (non-destroyed) entity in pool.",
                                            "line":  273,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_get",
                                            "signature":  "entity_get :: proc(pool: ^Entity_Pool($Entity), id: Entity_Id) -\u003e ^Entity",
                                            "doc":  "Borrow a temporary pointer to the live entity identified by id, or nil if stale,\ndestroyed, or not yet committed from a deferred spawn. Do not retain across pool\nmutations (spawn_entity or flush_entity_pool).",
                                            "line":  285,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_dense_alive",
                                            "signature":  "entity_dense_alive :: proc(pool: ^Entity_Pool($Entity), dense_index: int) -\u003e bool",
                                            "doc":  "Return whether the entity currently at dense_index is still live (not destroyed\nmid-tick awaiting flush_entity_pool).",
                                            "line":  300,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_count",
                                            "signature":  "entity_count :: proc(pool: ^Entity_Pool($Entity)) -\u003e int",
                                            "doc":  "Return the number of currently live entities in pool (excluding destroyed entities\nawaiting flush_entity_pool).",
                                            "line":  312,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "entity_dense_slice",
                                            "signature":  "entity_dense_slice :: proc(pool: ^Entity_Pool($Entity)) -\u003e []Entity",
                                            "doc":  "Borrow the contiguous dense backing slice for fast iteration. When iterating\nmid-tick before flush_entity_pool, skip entries where entity_dense_alive is false\n(or .Active not_in entity.flags).",
                                            "line":  319,
                                            "kind":  "proc",
                                            "file":  "world.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "COLLISION_EPS",
                                            "signature":  "COLLISION_EPS :: f32(1e-5)",
                                            "doc":  "",
                                            "line":  29,
                                            "kind":  "const",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SWEEP_TIE_EPS",
                                            "signature":  "SWEEP_TIE_EPS :: f32(1e-4)",
                                            "doc":  "",
                                            "line":  30,
                                            "kind":  "const",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SEAM_EPS",
                                            "signature":  "SEAM_EPS :: f32(1e-2)",
                                            "doc":  "",
                                            "line":  31,
                                            "kind":  "const",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Circle :: struct {\n\tcenter: [2]f32,\n\tradius: f32,\n}",
                                            "name":  "Circle",
                                            "signature":  "Circle :: struct {",
                                            "doc":  "",
                                            "line":  33,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "AABB :: struct {\n\tmin: [2]f32,\n\tmax: [2]f32,\n}",
                                            "name":  "AABB",
                                            "signature":  "AABB :: struct {",
                                            "doc":  "",
                                            "line":  38,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Segment :: struct {\n\ta: [2]f32,\n\tb: [2]f32,\n}",
                                            "name":  "Segment",
                                            "signature":  "Segment :: struct {",
                                            "doc":  "",
                                            "line":  43,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Ray :: struct {\n\torigin:       [2]f32,\n\tdirection:    [2]f32,\n\tmax_distance: f32,\n}",
                                            "name":  "Ray",
                                            "signature":  "Ray :: struct {",
                                            "doc":  "Bounded ray starting at origin along direction up to max_distance world units.",
                                            "line":  49,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Shape :: union {\n\tCircle,\n\tAABB,\n\tSegment,\n}",
                                            "name":  "Shape",
                                            "signature":  "Shape :: union {",
                                            "doc":  "",
                                            "line":  55,
                                            "kind":  "union",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Contact_Feature :: enum {\n\tNone,\n\tFace,\n\tCorner,\n}",
                                            "name":  "Contact_Feature",
                                            "signature":  "Contact_Feature :: enum {",
                                            "doc":  "",
                                            "line":  61,
                                            "kind":  "enum",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Contact :: struct {\n\thit:         bool,\n\tnormal:      [2]f32,\n\tpenetration: f32,\n\tpoint:       [2]f32,\n}",
                                            "name":  "Contact",
                                            "signature":  "Contact :: struct {",
                                            "doc":  "Result of a static overlap test between shape A and shape B.\nnormal is a unit vector pointing from B toward A (minimum push-out direction for A).",
                                            "line":  69,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Cast_Hit :: struct {\n\thit:                 bool,\n\tt:                   f32,\n\tdistance:            f32,\n\tpoint:               [2]f32,\n\tnormal:              [2]f32,\n\tstarted_overlapping: bool,\n}",
                                            "name":  "Cast_Hit",
                                            "signature":  "Cast_Hit :: struct {",
                                            "doc":  "Result of a bounded ray or segment cast.\nt is the normalized travel fraction in [0, 1]; distance is in world units.",
                                            "line":  78,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Sweep_Hit :: struct {\n\thit:                 bool,\n\tt:                   f32,\n\tposition:            [2]f32,\n\tpoint:               [2]f32,\n\tnormal:              [2]f32,\n\tfeature:             Contact_Feature,\n\tstarted_overlapping: bool,\n}",
                                            "name":  "Sweep_Hit",
                                            "signature":  "Sweep_Hit :: struct {",
                                            "doc":  "Result of a continuous shape sweep along displacement delta.\nposition is the swept shape\u0027s center at time of impact t in [0, 1].",
                                            "line":  89,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "Collision_Mask",
                                            "signature":  "Collision_Mask :: distinct u32",
                                            "doc":  "",
                                            "line":  99,
                                            "kind":  "type",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "COLLISION_MASK_ALL",
                                            "signature":  "COLLISION_MASK_ALL :: Collision_Mask(0xFFFF_FFFF)",
                                            "doc":  "",
                                            "line":  101,
                                            "kind":  "const",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Collider :: struct {\n\tentity:   Entity_Id,\n\tshape:    Shape,\n\tcategory: Collision_Mask,\n\tactive:   bool,\n}",
                                            "name":  "Collider",
                                            "signature":  "Collider :: struct {",
                                            "doc":  "Static or moving collider entry supplied to world collision queries.",
                                            "line":  104,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Query_Filter :: struct {\n\tmask:   Collision_Mask,\n\tignore: Entity_Id,\n}",
                                            "name":  "Query_Filter",
                                            "signature":  "Query_Filter :: struct {",
                                            "doc":  "Filter controlling which colliders participate in a collision query.",
                                            "line":  112,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Collision_Counters :: struct {\n\tqueries:            u32,\n\tcandidates_checked: u32,\n\tnarrow_phase_tests: u32,\n\thits:               u32,\n}",
                                            "name":  "Collision_Counters",
                                            "signature":  "Collision_Counters :: struct {",
                                            "doc":  "Candidate and narrow-phase work counters collected across collision queries.",
                                            "line":  118,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "World_Hit :: struct {\n\tentity:              Entity_Id,\n\tcollider_index:      int,\n\tcategory:            Collision_Mask,\n\tt:                   f32,\n\tdistance:            f32,\n\tposition:            [2]f32,\n\tpoint:               [2]f32,\n\tnormal:              [2]f32,\n\tpenetration:         f32,\n\tfeature:             Contact_Feature,\n\tstarted_overlapping: bool,\n}",
                                            "name":  "World_Hit",
                                            "signature":  "World_Hit :: struct {",
                                            "doc":  "World query result combining geometric hit data with the hit collider\u0027s entity metadata.",
                                            "line":  126,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Linear_Collider_Provider :: struct {\n\tcolliders: []Collider,\n}",
                                            "name":  "Linear_Collider_Provider",
                                            "signature":  "Linear_Collider_Provider :: struct {",
                                            "doc":  "Linear collider candidate provider. Kept separate from narrow-phase geometry so a\nspatial grid can be swapped in without changing narrow-phase code.",
                                            "line":  142,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Spatial_Grid_Entry :: struct {\n\tcollider_index: i32,\n\tnext:           i32,\n}",
                                            "name":  "Spatial_Grid_Entry",
                                            "signature":  "Spatial_Grid_Entry :: struct {",
                                            "doc":  "",
                                            "line":  146,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Spatial_Grid_Provider :: struct {\n\tallocator:   mem.Allocator,\n\tcolliders:   []Collider,\n\tcell_size:   f32,\n\tinv_cell:    f32,\n\torigin:      [2]f32,\n\tcols:        int,\n\trows:        int,\n\tcell_heads:  [dynamic]i32,\n\tentries:     [dynamic]Spatial_Grid_Entry,\n\tvisit_marks: [dynamic]u32,\n\tvisit_stamp: u32,\n}",
                                            "name":  "Spatial_Grid_Provider",
                                            "signature":  "Spatial_Grid_Provider :: struct {",
                                            "doc":  "Uniform 2D grid broad-phase candidate provider. Reuses backing arrays across rebuilds\nso steady-state ticks perform zero heap allocations and O(1) stamp-based deduplication.",
                                            "line":  153,
                                            "kind":  "struct",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "Collider_Source :: union {\n\tLinear_Collider_Provider,\n\t^Spatial_Grid_Provider,\n}",
                                            "name":  "Collider_Source",
                                            "signature":  "Collider_Source :: union {",
                                            "doc":  "Polymorphic candidate source accepted by all world_* collision queries.\nExisting Linear_Collider_Provider values convert implicitly with zero call-site changes.",
                                            "line":  169,
                                            "kind":  "union",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SPATIAL_GRID_MAX_CELLS",
                                            "signature":  "SPATIAL_GRID_MAX_CELLS :: 65536",
                                            "doc":  "",
                                            "line":  174,
                                            "kind":  "const",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "aabb_from_center",
                                            "signature":  "aabb_from_center :: proc(center: [2]f32, half_extents: [2]f32) -\u003e AABB",
                                            "doc":  "Construct an AABB from a center position and half-extents (half_w, half_h).",
                                            "line":  177,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "aabb_from_rect",
                                            "signature":  "aabb_from_rect :: proc(rect: Rect) -\u003e AABB",
                                            "doc":  "Construct an AABB from a top-left Rect{x, y, w, h}.",
                                            "line":  187,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "aabb_center",
                                            "signature":  "aabb_center :: proc(box: AABB) -\u003e [2]f32",
                                            "doc":  "Return the center point of box.",
                                            "line":  196,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "aabb_half_extents",
                                            "signature":  "aabb_half_extents :: proc(box: AABB) -\u003e [2]f32",
                                            "doc":  "Return the half-extents (half_width, half_height) of box.",
                                            "line":  201,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "aabb_expand",
                                            "signature":  "aabb_expand :: proc(box: AABB, margin: [2]f32) -\u003e AABB",
                                            "doc":  "Return box expanded outward on all sides by margin (which may be negative to shrink).",
                                            "line":  206,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "aabb_union",
                                            "signature":  "aabb_union :: proc(a, b: AABB) -\u003e AABB",
                                            "doc":  "Return the smallest AABB containing both a and b.",
                                            "line":  214,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "aabb_intersects_inclusive",
                                            "signature":  "aabb_intersects_inclusive :: proc(a, b: AABB) -\u003e bool",
                                            "doc":  "Return whether two AABBs overlap or touch inclusively (used for conservative broad-phase culling).",
                                            "line":  222,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "shape_bounds",
                                            "signature":  "shape_bounds :: proc(shape: Shape) -\u003e AABB",
                                            "doc":  "Compute the tight world-space AABB enclosing shape.",
                                            "line":  227,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sweep_bounds",
                                            "signature":  "sweep_bounds :: proc(box: AABB, delta: [2]f32, margin: f32 = SEAM_EPS) -\u003e AABB",
                                            "doc":  "Compute a conservative AABB enclosing box as it sweeps by delta, padded by margin.",
                                            "line":  247,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "point_in_circle",
                                            "signature":  "point_in_circle :: proc(point: [2]f32, circle: Circle) -\u003e bool",
                                            "doc":  "Return whether point lies inside or on the boundary of circle.",
                                            "line":  253,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "point_in_aabb",
                                            "signature":  "point_in_aabb :: proc(point: [2]f32, box: AABB) -\u003e bool",
                                            "doc":  "Return whether point lies inside or on the boundary of box.",
                                            "line":  262,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "overlap_circle_circle",
                                            "signature":  "overlap_circle_circle :: proc(a, b: Circle) -\u003e Contact",
                                            "doc":  "Test static overlap between circle a and circle b.\nWhen hit is true, normal points from b toward a and penetration is positive.",
                                            "line":  268,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "overlap_circle_aabb",
                                            "signature":  "overlap_circle_aabb :: proc(circle: Circle, box: AABB) -\u003e Contact",
                                            "doc":  "Test static overlap between circle and box.\nWhen hit is true, normal points from box toward circle and penetration is positive.",
                                            "line":  296,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "overlap_aabb_aabb",
                                            "signature":  "overlap_aabb_aabb :: proc(a, b: AABB) -\u003e Contact",
                                            "doc":  "Test static overlap between AABB a and AABB b.\nWhen hit is true, normal points from b toward a along the minimum-penetration axis.",
                                            "line":  362,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "overlap_circle_segment",
                                            "signature":  "overlap_circle_segment :: proc(circle: Circle, seg: Segment) -\u003e Contact",
                                            "doc":  "Test static overlap between circle and a line segment (returns normal pointing from segment toward circle).",
                                            "line":  392,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ray_to_segment",
                                            "signature":  "ray_to_segment :: proc(ray: Ray) -\u003e (seg: Segment, unit_dir: [2]f32, ok: bool)",
                                            "doc":  "Convert a bounded Ray into an equivalent Segment; returns false if direction or max_distance is invalid.",
                                            "line":  429,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "segment_vs_circle",
                                            "signature":  "segment_vs_circle :: proc(seg: Segment, circle: Circle) -\u003e Cast_Hit",
                                            "doc":  "Cast a segment from seg.a to seg.b against circle.\nReturns t in [0, 1], world travel distance, impact point, and outward unit normal.",
                                            "line":  449,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ray_vs_circle",
                                            "signature":  "ray_vs_circle :: proc(ray: Ray, circle: Circle) -\u003e Cast_Hit",
                                            "doc":  "Cast a bounded ray against circle.",
                                            "line":  514,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "segment_vs_aabb",
                                            "signature":  "segment_vs_aabb :: proc(seg: Segment, box: AABB) -\u003e Cast_Hit",
                                            "doc":  "Cast a segment from seg.a to seg.b against box using exact slab clipping.",
                                            "line":  523,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ray_vs_aabb",
                                            "signature":  "ray_vs_aabb :: proc(ray: Ray, box: AABB) -\u003e Cast_Hit",
                                            "doc":  "Cast a bounded ray against box.",
                                            "line":  631,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "cross2",
                                            "signature":  "cross2 :: proc(a, b: [2]f32) -\u003e f32",
                                            "doc":  "2D scalar cross product (a.x * b.y - a.y * b.x).",
                                            "line":  640,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "segment_vs_segment",
                                            "signature":  "segment_vs_segment :: proc(a, b: Segment) -\u003e Cast_Hit",
                                            "doc":  "Cast segment a against segment b. Returns hit with normal facing the incoming side of a.",
                                            "line":  645,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ray_vs_segment",
                                            "signature":  "ray_vs_segment :: proc(ray: Ray, seg: Segment) -\u003e Cast_Hit",
                                            "doc":  "Cast a bounded ray against a line segment.",
                                            "line":  707,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sweep_circle_circle",
                                            "signature":  "sweep_circle_circle :: proc(circle: Circle, delta: [2]f32, target: Circle) -\u003e Sweep_Hit",
                                            "doc":  "Sweep moving circle along delta against static target circle.",
                                            "line":  716,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sweep_hit_is_better",
                                            "signature":  "sweep_hit_is_better :: proc(candidate, best: Sweep_Hit, delta: [2]f32) -\u003e bool",
                                            "doc":  "Compare two candidate sweep hits, returning true if candidate should replace best.\nPrefers earlier t; within SWEEP_TIE_EPS, prefers .Face over .Corner and stronger\nhead-on approach into the surface normal.",
                                            "line":  778,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sweep_circle_aabb",
                                            "signature":  "sweep_circle_aabb :: proc(circle: Circle, delta: [2]f32, box: AABB) -\u003e Sweep_Hit",
                                            "doc":  "Sweep moving circle along delta against a static AABB using the exact rounded-Minkowski\nboundary: 4 flat offset edge segments (feature = .Face) plus 4 exterior corner circles\nof radius circle.radius (feature = .Corner). Avoids the false corner hits of a naive\nrectangularly expanded AABB.",
                                            "line":  815,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sweep_circle_segment",
                                            "signature":  "sweep_circle_segment :: proc(circle: Circle, delta: [2]f32, seg: Segment) -\u003e Sweep_Hit",
                                            "doc":  "Sweep moving circle along delta against a static line segment (capsule boundary:\n2 parallel offset sides + 2 endpoint circles of radius circle.radius).",
                                            "line":  1007,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sweep_aabb_aabb",
                                            "signature":  "sweep_aabb_aabb :: proc(box: AABB, delta: [2]f32, target: AABB) -\u003e Sweep_Hit",
                                            "doc":  "Sweep moving AABB along delta against static target AABB using Minkowski slab clipping.",
                                            "line":  1125,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "collider_matches_filter",
                                            "signature":  "collider_matches_filter :: proc(collider: Collider, filter: Query_Filter) -\u003e bool",
                                            "doc":  "Test whether collider passes active, category mask, and ignore-entity checks.",
                                            "line":  1227,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "spatial_grid_init",
                                            "signature":  "spatial_grid_init :: proc(\n\tgrid: ^Spatial_Grid_Provider,\n\tallocator: mem.Allocator,\n\tcell_size: f32 = 32.0,\n)",
                                            "doc":  "Initialize a reusable 2D uniform spatial grid broad-phase with cell_size in world units.",
                                            "line":  1241,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "spatial_grid_destroy",
                                            "signature":  "spatial_grid_destroy :: proc(grid: ^Spatial_Grid_Provider)",
                                            "doc":  "Release all backing arrays owned by grid.",
                                            "line":  1256,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "spatial_grid_cell_coord",
                                            "signature":  "spatial_grid_cell_coord :: proc(coord, origin, inv_cell: f32, count: int) -\u003e int",
                                            "doc":  "Compute the clamped cell index along one axis for world coordinate coord.",
                                            "line":  1264,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "spatial_grid_build",
                                            "signature":  "spatial_grid_build :: proc(grid: ^Spatial_Grid_Provider, colliders: []Collider)",
                                            "doc":  "Rebuild grid from colliders for the current tick. Reuses allocated array capacity so\nsteady-state rebuilds perform zero heap allocations.",
                                            "line":  1271,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "collect_candidates_grid",
                                            "signature":  "collect_candidates_grid :: proc(\n\tgrid: ^Spatial_Grid_Provider,\n\tquery_bounds: AABB,\n\tfilter: Query_Filter,\n\tout_indices: ^[dynamic]int,\n\tcounters: ^Collision_Counters = nil,\n) -\u003e []int",
                                            "doc":  "Collect unique candidate collider indices from a Spatial_Grid_Provider whose cell range,\nactive/filter checks, and world AABB overlap query_bounds.",
                                            "line":  1365,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "collider_source_slice",
                                            "signature":  "collider_source_slice :: proc(source: Collider_Source) -\u003e []Collider",
                                            "doc":  "Extract the underlying collider slice from a Collider_Source.",
                                            "line":  1425,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "collect_source_candidates",
                                            "signature":  "collect_source_candidates :: proc(\n\tsource: Collider_Source,\n\tquery_bounds: AABB,\n\tfilter: Query_Filter,\n\tout_indices: ^[dynamic]int,\n\tcounters: ^Collision_Counters = nil,\n) -\u003e []int",
                                            "doc":  "Dispatch candidate collection to either Linear_Collider_Provider or Spatial_Grid_Provider.",
                                            "line":  1436,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "collect_candidates",
                                            "signature":  "collect_candidates :: proc(\n\tprovider: Linear_Collider_Provider,\n\tquery_bounds: AABB,\n\tfilter: Query_Filter,\n\tout_indices: ^[dynamic]int,\n\tcounters: ^Collision_Counters = nil,\n) -\u003e []int",
                                            "doc":  "Collect collider indices from provider whose active/filter checks and world AABB\noverlap query_bounds. Clears out_indices and updates counters.candidates_checked.",
                                            "line":  1455,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resolve_flush_seam_corner",
                                            "signature":  "resolve_flush_seam_corner :: proc(\n\thit: ^Sweep_Hit,\n\thit_collider_index: int,\n\tdelta: [2]f32,\n\tcolliders: []Collider,\n\tcandidate_indices: []int,\n) -\u003e bool",
                                            "doc":  "Clamp internal-seam normal components on a corner hit against an AABB collider when\nan adjacent AABB candidate covers the seam flush along X or Y. Returns false if the\nresulting clamped normal has no remaining approach into the motion (ghost seam hit).",
                                            "line":  1483,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "world_overlap_circle",
                                            "signature":  "world_overlap_circle :: proc(\n\tprovider: Collider_Source,\n\tcircle: Circle,\n\tout_hits: ^[dynamic]World_Hit,\n\tfilter: Query_Filter =",
                                            "doc":  "Find all colliders overlapping circle and append them into out_hits (cleared first).",
                                            "line":  1564,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "world_overlap_aabb",
                                            "signature":  "world_overlap_aabb :: proc(\n\tprovider: Collider_Source,\n\tbox: AABB,\n\tout_hits: ^[dynamic]World_Hit,\n\tfilter: Query_Filter =",
                                            "doc":  "Find all colliders overlapping box (Circle and AABB shapes) and append into out_hits.",
                                            "line":  1621,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "world_segment_cast",
                                            "signature":  "world_segment_cast :: proc(\n\tprovider: Collider_Source,\n\tseg: Segment,\n\tfilter: Query_Filter =",
                                            "doc":  "Cast a segment against all matching colliders in provider and return the closest hit.",
                                            "line":  1685,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "world_raycast",
                                            "signature":  "world_raycast :: proc(\n\tprovider: Collider_Source,\n\tray: Ray,\n\tfilter: Query_Filter =",
                                            "doc":  "Cast a bounded ray against all matching colliders in provider and return the closest hit.",
                                            "line":  1747,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "world_sweep_circle",
                                            "signature":  "world_sweep_circle :: proc(\n\tprovider: Collider_Source,\n\tcircle: Circle,\n\tdelta: [2]f32,\n\tfilter: Query_Filter =",
                                            "doc":  "Sweep a moving circle along delta against all matching colliders in provider, returning\nthe earliest impact. Applies simultaneous-contact tie-breaking (.Face preferred over\n.Corner within SWEEP_TIE_EPS) and flush-adjacent AABB seam normal clamping so balls\nsliding across or hitting shared brick seams do not snag or deflect off internal edges.",
                                            "line":  1770,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "world_sweep_aabb",
                                            "signature":  "world_sweep_aabb :: proc(\n\tprovider: Collider_Source,\n\tbox: AABB,\n\tdelta: [2]f32,\n\tfilter: Query_Filter =",
                                            "doc":  "Sweep a moving AABB along delta against all matching AABB colliders in provider and\nreturn the earliest impact.",
                                            "line":  1844,
                                            "kind":  "proc",
                                            "file":  "collision.odin"
                                        }
                                    ],
                        "title":  "Entity Pool \u0026 2D Collision",
                        "files":  [
                                      "world.odin",
                                      "collision.odin"
                                  ],
                        "id":  "world",
                        "desc":  "Headless generational Entity_Pool with immediate-deactivation destroy, 2D shapes, rounded-Minkowski sweeps, and flush-seam clamping."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "MAX_AUDIO_VOICES",
                                            "signature":  "MAX_AUDIO_VOICES :: 32",
                                            "doc":  "",
                                            "line":  11,
                                            "kind":  "const",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DEFAULT_AUDIO_POLL_NS",
                                            "signature":  "DEFAULT_AUDIO_POLL_NS :: u64(50_000_000)      // 50 ms file poll interval.",
                                            "doc":  "",
                                            "line":  12,
                                            "kind":  "const",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DEFAULT_AUDIO_DEBOUNCE_NS",
                                            "signature":  "DEFAULT_AUDIO_DEBOUNCE_NS :: u64(75_000_000)  // 75 ms save debounce window.",
                                            "doc":  "",
                                            "line":  13,
                                            "kind":  "const",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MAX_AUDIO_LOCK_RETRIES",
                                            "signature":  "MAX_AUDIO_LOCK_RETRIES :: 12",
                                            "doc":  "",
                                            "line":  14,
                                            "kind":  "const",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Sound_Handle :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Sound_Handle",
                                            "signature":  "Sound_Handle :: struct {",
                                            "doc":  "Generational handle identifying a loaded WAV sound buffer owned by Host.",
                                            "line":  17,
                                            "kind":  "struct",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Voice_Handle :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Voice_Handle",
                                            "signature":  "Voice_Handle :: struct {",
                                            "doc":  "Generational handle identifying an active or paused voice in the bounded voice pool.",
                                            "line":  23,
                                            "kind":  "struct",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Audio_Group :: enum {\n\tSFX,\n\tMusic,\n\tUI,\n}",
                                            "name":  "Audio_Group",
                                            "signature":  "Audio_Group :: enum {",
                                            "doc":  "",
                                            "line":  28,
                                            "kind":  "enum",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Audio_Reload_Policy :: enum {\n\tFinish_Active,   // Let one-shot voices finish queued PCM smoothly; new plays \u0026 loop refills use new WAV.\n\tRestart_Looping, // Immediately flush and restart active looping voices with the new WAV; one-shots finish cleanly.\n\tStop_Active,     // Immediately stop all active voices referencing the reloaded sound.\n}",
                                            "name":  "Audio_Reload_Policy",
                                            "signature":  "Audio_Reload_Policy :: enum {",
                                            "doc":  "Policy controlling how currently playing voices react when their WAV file reloads live.",
                                            "line":  35,
                                            "kind":  "enum",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Sound_Load_Desc :: struct {\n\tscope: Asset_Scope, // Defaults to .Application.\n\twatch: bool,        // Enable live WAV file watching and hot reload when true.\n}",
                                            "name":  "Sound_Load_Desc",
                                            "signature":  "Sound_Load_Desc :: struct {",
                                            "doc":  "",
                                            "line":  41,
                                            "kind":  "struct",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Sound_Info :: struct {\n\tsample_rate:      int,\n\tchannels:         int,\n\tduration_seconds: f32,\n\tbyte_size:        int,\n\tscope:            Asset_Scope,\n\trevision:         u32,\n\twatching:         bool,\n}",
                                            "name":  "Sound_Info",
                                            "signature":  "Sound_Info :: struct {",
                                            "doc":  "",
                                            "line":  46,
                                            "kind":  "struct",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Audio_Stats :: struct {\n\tbackend_active: bool,\n\tsounds_loaded:  int,\n\tactive_voices:  int,\n\tpaused_voices:  int,\n\tvoice_capacity: int,\n\treloads:        u64,\n\treload_errors:  int,\n}",
                                            "name":  "Audio_Stats",
                                            "signature":  "Audio_Stats :: struct {",
                                            "doc":  "",
                                            "line":  56,
                                            "kind":  "struct",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Sound_Slot :: struct {\n\tpcm:            []u8,\n\tspec:           sdl.AudioSpec,\n\tduration_ns:    u64,\n\tscope:          Asset_Scope,\n\tpath:           string,\n\tstamp:          File_Stamp,\n\tdirty:          bool,\n\tdirty_since_ns: u64,\n\tretry_count:    int,\n\tlast_error:     string,\n\twatch:          bool,\n\tgeneration:     u32,\n\trevision:       u32,\n\talive:          bool,\n}",
                                            "name":  "Sound_Slot",
                                            "signature":  "Sound_Slot :: struct {",
                                            "doc":  "",
                                            "line":  66,
                                            "kind":  "struct",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Voice_Slot :: struct {\n\tstream:       ^sdl.AudioStream,\n\tsound:        Sound_Handle,\n\tscope:        Asset_Scope,\n\tgroup:        Audio_Group,\n\tvolume:       f32,\n\tpitch:        f32,\n\tloop:         bool,\n\tactive:       bool,\n\tpaused:       bool,\n\tstart_ns:     u64,\n\tend_ns:       u64,\n\tremaining_ns: u64,\n\tplay_order:   u64,\n\tgeneration:   u32,\n}",
                                            "name":  "Voice_Slot",
                                            "signature":  "Voice_Slot :: struct {",
                                            "doc":  "",
                                            "line":  83,
                                            "kind":  "struct",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "Audio_Store :: struct {\n\tallocator:        mem.Allocator,\n\tsdl_audio_inited: bool,\n\tdevice_available: bool,\n\tdevice:           sdl.AudioDeviceID,\n\tdevice_spec:      sdl.AudioSpec,\n\tdevice_name:      string,\n\tmaster_volume:    f32,\n\tgroup_volumes:    [Audio_Group]f32,\n\tsounds:           [dynamic]Sound_Slot,\n\tsound_free:       [dynamic]u32,\n\tvoices:           [MAX_AUDIO_VOICES]Voice_Slot,\n\tmusic:            Music_Store,\n\tnext_play_order:  u64,\n\tdebounce_ns:      u64,\n\tpoll_interval:    u64,\n\tlast_poll_ns:     u64,\n\treload_count:     u64,\n\treload_policy:    Audio_Reload_Policy,\n}",
                                            "name":  "Audio_Store",
                                            "signature":  "Audio_Store :: struct {",
                                            "doc":  "",
                                            "line":  100,
                                            "kind":  "struct",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_store_init",
                                            "signature":  "audio_store_init :: proc(store: ^Audio_Store, disable_device: bool, debounce_ms: int, allocator: mem.Allocator)",
                                            "doc":  "Initialize the Host audio store and pre-allocate the bounded SDL_AudioStream voice pool.\nWhen disable_device is true or no audio playback device is available, degrades cleanly\nto a silent no-op backend with a clear diagnostic message.",
                                            "line":  124,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_store_destroy",
                                            "signature":  "audio_store_destroy :: proc(store: ^Audio_Store)",
                                            "doc":  "Stop all active voices, destroy all SDL_AudioStream instances, close the playback device,\nand release all decoded PCM sound buffers owned by store.",
                                            "line":  207,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_voice_effective_gain",
                                            "signature":  "audio_voice_effective_gain :: proc(store: ^Audio_Store, voice: Voice_Slot) -\u003e f32",
                                            "doc":  "Compute the effective SDL stream gain for voice from master, group, and voice volume.",
                                            "line":  259,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_stop_voice_slot",
                                            "signature":  "audio_stop_voice_slot :: proc(voice: ^Voice_Slot)",
                                            "doc":  "Stop and clear a single voice slot safely, invalidating its previous Voice_Handle.",
                                            "line":  265,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_resolve_sound",
                                            "signature":  "audio_resolve_sound :: proc(store: ^Audio_Store, handle: Sound_Handle) -\u003e ^Sound_Slot",
                                            "doc":  "Resolve a Sound_Handle to its live Sound_Slot, or nil if invalid or destroyed.",
                                            "line":  282,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_resolve_voice",
                                            "signature":  "audio_resolve_voice :: proc(store: ^Audio_Store, handle: Voice_Handle) -\u003e ^Voice_Slot",
                                            "doc":  "Resolve a Voice_Handle to its live Voice_Slot, or nil if invalid or finished.",
                                            "line":  294,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_store_update",
                                            "signature":  "audio_store_update :: proc(store: ^Audio_Store, now_ns: u64)",
                                            "doc":  "Advance looping voices and reap finished one-shot voices. Called once per outer frame\nand before allocating a new voice so finished slots are reclaimed promptly.",
                                            "line":  307,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_release_world_sounds",
                                            "signature":  "audio_release_world_sounds :: proc(store: ^Audio_Store)",
                                            "doc":  "Stop all voices playing .World-scoped sounds and release all .World-scoped sound buffers.\nCalled automatically by release_world_assets(host) before world memory resets.",
                                            "line":  351,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_store_stats",
                                            "signature":  "audio_store_stats :: proc(store: ^Audio_Store) -\u003e Audio_Stats",
                                            "doc":  "Collect live audio backend, voice-pool, and reload counts for diagnostics.",
                                            "line":  382,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "decode_wav_file_tolerant",
                                            "signature":  "decode_wav_file_tolerant :: proc(\n\tpath: string,\n\tpcm_allocator: mem.Allocator,\n\terr_allocator: mem.Allocator,\n) -\u003e (\n\tpcm: []u8,\n\tspec: sdl.AudioSpec,\n\tduration_ns: u64,\n\tsharing_locked: bool,\n\terr_msg: string,\n\tok: bool,\n)",
                                            "doc":  "Decode a WAV file from disk using Win32 sharing-tolerant reads and SDL_LoadWAV_IO.\nReturns sharing_locked = true when the file is transiently locked or 0 bytes mid-save.",
                                            "line":  411,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_set_slot_error",
                                            "signature":  "audio_set_slot_error :: proc(store: ^Audio_Store, slot: ^Sound_Slot, msg: string)",
                                            "doc":  "Replace slot.last_error cleanly on store.allocator.",
                                            "line":  462,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "reload_sound_slot",
                                            "signature":  "reload_sound_slot :: proc(store: ^Audio_Store, handle: Sound_Handle, slot: ^Sound_Slot, now_ns: u64)",
                                            "doc":  "Attempt transactional hot reload of one watched Sound_Slot, keeping the previous PCM\nbuffer intact on any read/decode failure and applying store.reload_policy to active voices.",
                                            "line":  469,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_store_poll_reloads",
                                            "signature":  "audio_store_poll_reloads :: proc(store: ^Audio_Store, now_ns: u64)",
                                            "doc":  "Poll watched WAV sound files and install validated reloads at the top-of-frame boundary.",
                                            "line":  540,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_audio_reload_policy",
                                            "signature":  "set_audio_reload_policy :: proc(host: ^Host, policy: Audio_Reload_Policy)",
                                            "doc":  "Configure how currently active voices behave when a watched WAV file reloads live.",
                                            "line":  573,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "reload_audio_now",
                                            "signature":  "reload_audio_now :: proc(host: ^Host)",
                                            "doc":  "Mark all watched WAV sounds dirty so they reload on the next top-of-frame reload pass.\nNo-op when LIVE_RELOAD_ENABLED is false (default in Release builds).",
                                            "line":  579,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sound_revision",
                                            "signature":  "sound_revision :: proc(host: ^Host, handle: Sound_Handle) -\u003e u32",
                                            "doc":  "Return the monotonic reload revision of handle (starts at 1, increments on each live reload),\nor 0 if handle is invalid.",
                                            "line":  595,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sound_last_error",
                                            "signature":  "sound_last_error :: proc(host: ^Host, handle: Sound_Handle) -\u003e string",
                                            "doc":  "Return the last reload error string for handle, or \"\" if no error is active.",
                                            "line":  601,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_audio_reload_errors",
                                            "signature":  "host_audio_reload_errors :: proc(host: ^Host) -\u003e int",
                                            "doc":  "Count currently active WAV reload errors across all watched sounds on host.",
                                            "line":  607,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_device_available",
                                            "signature":  "audio_device_available :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Return whether host currently has a live audio playback device open (false in silent mode).",
                                            "line":  618,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_device_name",
                                            "signature":  "audio_device_name :: proc(host: ^Host) -\u003e string",
                                            "doc":  "Return the active audio output device name (or a diagnostic label when in silent mode).",
                                            "line":  623,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "load_sound",
                                            "signature":  "load_sound :: proc(\n\thost: ^Host,\n\tpath: string,\n\tdesc: Sound_Load_Desc =",
                                            "doc":  "Load a WAV file from disk into a Host-owned sound buffer and return its Sound_Handle.\nWorks in both live playback and silent fallback modes. When desc.watch is true, edits\nto path reload cleanly at top-of-frame while keeping handle valid and bumping revision.",
                                            "line":  630,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_sound",
                                            "signature":  "destroy_sound :: proc(host: ^Host, handle: Sound_Handle) -\u003e bool",
                                            "doc":  "Destroy a loaded WAV sound buffer, stopping any voices currently playing it.\nReturns false if handle is invalid or already destroyed.",
                                            "line":  696,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sound_valid",
                                            "signature":  "sound_valid :: proc(host: ^Host, handle: Sound_Handle) -\u003e bool",
                                            "doc":  "Return whether handle refers to a currently live sound buffer on host.",
                                            "line":  729,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "sound_info",
                                            "signature":  "sound_info :: proc(host: ^Host, handle: Sound_Handle) -\u003e (Sound_Info, bool)",
                                            "doc":  "Query format, duration, ownership, and reload metadata for a live sound handle.",
                                            "line":  734,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "play_sound",
                                            "signature":  "play_sound :: proc(\n\thost: ^Host,\n\tsound: Sound_Handle,\n\tgroup: Audio_Group = .SFX,\n\tvolume: f32 = 1.0,\n\tpitch: f32 = 1.0,\n\tloop: bool = false,\n) -\u003e Voice_Handle",
                                            "doc":  "Play a loaded sound on a pooled voice and return its generational Voice_Handle.\nCopies PCM into SDL\u0027s audio stream queue (zero shared buffer ownership). When all\nMAX_AUDIO_VOICES slots are busy, steals the oldest voice cleanly without allocating.",
                                            "line":  754,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "voice_active",
                                            "signature":  "voice_active :: proc(host: ^Host, handle: Voice_Handle) -\u003e bool",
                                            "doc":  "Return whether handle refers to a currently active (playing or paused) voice.",
                                            "line":  861,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "voice_paused",
                                            "signature":  "voice_paused :: proc(host: ^Host, handle: Voice_Handle) -\u003e bool",
                                            "doc":  "Return whether handle refers to a currently active voice that is paused.",
                                            "line":  867,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "stop_voice",
                                            "signature":  "stop_voice :: proc(host: ^Host, handle: Voice_Handle) -\u003e bool",
                                            "doc":  "Stop and clear the voice identified by handle. Safe to call with stale handles.",
                                            "line":  873,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "pause_voice",
                                            "signature":  "pause_voice :: proc(host: ^Host, handle: Voice_Handle) -\u003e bool",
                                            "doc":  "Pause a single active voice without discarding its queued audio data.",
                                            "line":  883,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resume_voice",
                                            "signature":  "resume_voice :: proc(host: ^Host, handle: Voice_Handle) -\u003e bool",
                                            "doc":  "Resume a paused voice from where it paused.",
                                            "line":  899,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_refresh_gains",
                                            "signature":  "audio_refresh_gains :: proc(store: ^Audio_Store)",
                                            "doc":  "Refresh SDL stream gains on all active voices after master or group volume changes.",
                                            "line":  914,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_master_volume",
                                            "signature":  "set_master_volume :: proc(host: ^Host, volume: f32)",
                                            "doc":  "Set the master output volume multiplier (clamped to [0, 2]) across all audio groups.",
                                            "line":  927,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "master_volume",
                                            "signature":  "master_volume :: proc(host: ^Host) -\u003e f32",
                                            "doc":  "Return the current master volume multiplier.",
                                            "line":  933,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_audio_group_volume",
                                            "signature":  "set_audio_group_volume :: proc(host: ^Host, group: Audio_Group, volume: f32)",
                                            "doc":  "Set the volume multiplier (clamped to [0, 2]) for a specific Audio_Group (.SFX, .Music, .UI).",
                                            "line":  938,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "audio_group_volume",
                                            "signature":  "audio_group_volume :: proc(host: ^Host, group: Audio_Group) -\u003e f32",
                                            "doc":  "Return the current volume multiplier for group.",
                                            "line":  944,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "stop_audio_group",
                                            "signature":  "stop_audio_group :: proc(host: ^Host, group: Audio_Group)",
                                            "doc":  "Stop all active voices belonging to group.",
                                            "line":  949,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "pause_audio_group",
                                            "signature":  "pause_audio_group :: proc(host: ^Host, group: Audio_Group)",
                                            "doc":  "Pause all active unpaused voices belonging to group.",
                                            "line":  961,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resume_audio_group",
                                            "signature":  "resume_audio_group :: proc(host: ^Host, group: Audio_Group)",
                                            "doc":  "Resume all paused voices belonging to group.",
                                            "line":  979,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "stop_all_sounds",
                                            "signature":  "stop_all_sounds :: proc(host: ^Host)",
                                            "doc":  "Stop and clear every active voice across all audio groups.",
                                            "line":  997,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "pause_all_sounds",
                                            "signature":  "pause_all_sounds :: proc(host: ^Host)",
                                            "doc":  "Pause every active voice across all audio groups (useful when gameplay pauses).",
                                            "line":  1007,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resume_all_sounds",
                                            "signature":  "resume_all_sounds :: proc(host: ^Host)",
                                            "doc":  "Resume every paused voice across all audio groups.",
                                            "line":  1014,
                                            "kind":  "proc",
                                            "file":  "audio.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MUSIC_DECK_COUNT",
                                            "signature":  "MUSIC_DECK_COUNT :: 2",
                                            "doc":  "",
                                            "line":  12,
                                            "kind":  "const",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MUSIC_CHUNK_FRAMES",
                                            "signature":  "MUSIC_CHUNK_FRAMES :: 4096",
                                            "doc":  "",
                                            "line":  13,
                                            "kind":  "const",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MUSIC_TARGET_BUFFER_SECONDS",
                                            "signature":  "MUSIC_TARGET_BUFFER_SECONDS :: f32(0.35)",
                                            "doc":  "",
                                            "line":  14,
                                            "kind":  "const",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MUSIC_MAX_CHUNKS_PER_UPDATE",
                                            "signature":  "MUSIC_MAX_CHUNKS_PER_UPDATE :: 4",
                                            "doc":  "",
                                            "line":  15,
                                            "kind":  "const",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "Music_Codec :: enum {\n\tNone,\n\tOgg_Vorbis,\n\tWav_Stream,\n}",
                                            "name":  "Music_Codec",
                                            "signature":  "Music_Codec :: enum {",
                                            "doc":  "Audio codec used by a streaming music track.",
                                            "line":  18,
                                            "kind":  "enum",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "Music_State :: enum {\n\tStopped,\n\tPlaying,\n\tPaused,\n}",
                                            "name":  "Music_State",
                                            "signature":  "Music_State :: enum {",
                                            "doc":  "Playback state of the streaming music player.",
                                            "line":  25,
                                            "kind":  "enum",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "Music_Info :: struct {\n\tstate:            Music_State,\n\tcodec:            Music_Codec,\n\tpath:             string,\n\tsample_rate:      int,\n\tchannels:         int,\n\tposition_seconds: f32,\n\tduration_seconds: f32,\n\tvolume:           f32,\n\tfade_gain:        f32,\n\tduck_multiplier:  f32,\n\tloop:             bool,\n\tfading_out:       bool,\n\tcrossfading:      bool,\n}",
                                            "name":  "Music_Info",
                                            "signature":  "Music_Info :: struct {",
                                            "doc":  "Snapshot describing the currently active (primary) streaming music track.",
                                            "line":  32,
                                            "kind":  "struct",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "Music_Deck :: struct {\n\tactive:         bool,\n\tpaused:         bool,\n\tloop:           bool,\n\tfading_out:     bool,\n\tcodec:          Music_Codec,\n\tpath:           string,\n\tstream:         ^sdl.AudioStream,\n\tspec:           sdl.AudioSpec,\n\tsample_rate:    int,\n\tchannels:       int,\n\ttotal_frames:   u64,\n\tcursor_frames:  u64,\n\teof_reached:    bool,\n\tvolume:         f32, // Track-level volume multiplier.\n\tfade_gain:      f32, // Current envelope gain in [0..1].\n\tfade_target:    f32, // Target envelope gain (1 for fade-in, 0 for fade-out).\n\tfade_rate:      f32, // Envelope ramp speed in gain/sec (0 = instant).\n\n\t// OGG Vorbis decoder state.\n\tvorbis:         ^stb_vorbis.vorbis,\n\n\t// Chunked WAV file streaming state.\n\twav_file:       ^os.File,\n\twav_data_start: i64,\n\twav_data_bytes: i64,\n\twav_pos_bytes:  i64,\n\twav_frame_sz:   int,\n\twav_is_24bit:   bool,\n}",
                                            "name":  "Music_Deck",
                                            "signature":  "Music_Deck :: struct {",
                                            "doc":  "Internal streaming deck holding either an OGG Vorbis decoder or a chunked WAV file reader\nfeeding a dedicated SDL_AudioStream. Two decks enable gapless crossfades.",
                                            "line":  50,
                                            "kind":  "struct",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "Music_Store :: struct {\n\tdecks:        [MUSIC_DECK_COUNT]Music_Deck,\n\tprimary:      int, // Index (0 or 1) of the primary active music deck.\n\tduck_current: f32, // Current music ducking multiplier (default 1.0).\n\tduck_target:  f32, // Target music ducking multiplier.\n\tduck_rate:    f32, // Ramp speed in gain/sec (0 = instant).\n\tlast_time_ns: u64,\n}",
                                            "name":  "Music_Store",
                                            "signature":  "Music_Store :: struct {",
                                            "doc":  "Host-owned streaming music subsystem embedded inside Audio_Store.",
                                            "line":  82,
                                            "kind":  "struct",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_store_init",
                                            "signature":  "music_store_init :: proc(music: ^Music_Store)",
                                            "doc":  "Initialize music streaming state to neutral defaults (1.0 ducking, no open files).",
                                            "line":  92,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_deck_close",
                                            "signature":  "music_deck_close :: proc(store: ^Audio_Store, deck: ^Music_Deck)",
                                            "doc":  "Close one music deck, freeing its decoder/file handle, cloned path, and SDL_AudioStream.",
                                            "line":  102,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_store_destroy",
                                            "signature":  "music_store_destroy :: proc(store: ^Audio_Store)",
                                            "doc":  "Close all music decks cleanly during Audio_Store shutdown.",
                                            "line":  125,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_deck_effective_gain",
                                            "signature":  "music_deck_effective_gain :: proc(store: ^Audio_Store, deck: Music_Deck) -\u003e f32",
                                            "doc":  "Compute effective SDL gain for a music deck from master, Music group, track volume, fade, and ducking.",
                                            "line":  133,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_refresh_gains",
                                            "signature":  "music_refresh_gains :: proc(store: ^Audio_Store)",
                                            "doc":  "Apply current effective gain to every active music deck\u0027s SDL_AudioStream.",
                                            "line":  139,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_detect_codec",
                                            "signature":  "music_detect_codec :: proc(path: string) -\u003e Music_Codec",
                                            "doc":  "Detect whether path contains an OGG Vorbis (\"OggS\") or WAV (\"RIFF\"...\"WAVE\") header.",
                                            "line":  151,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_open_wav_stream",
                                            "signature":  "music_open_wav_stream :: proc(path: string, deck: ^Music_Deck) -\u003e bool",
                                            "doc":  "Open a WAV file for chunked disk streaming by parsing RIFF/WAVE fmt and data chunks.",
                                            "line":  175,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_open_ogg_stream",
                                            "signature":  "music_open_ogg_stream :: proc(path: string, deck: ^Music_Deck) -\u003e bool",
                                            "doc":  "Open an OGG Vorbis file for chunked disk streaming via vendor:stb/vorbis.",
                                            "line":  302,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_deck_seek_frame",
                                            "signature":  "music_deck_seek_frame :: proc(deck: ^Music_Deck, target_frame: u64) -\u003e bool",
                                            "doc":  "Seek a deck\u0027s underlying OGG or WAV decoder to target_frame and clear any stale queued PCM.",
                                            "line":  333,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_deck_pump_chunk",
                                            "signature":  "music_deck_pump_chunk :: proc(deck: ^Music_Deck) -\u003e int",
                                            "doc":  "Decode and push one fixed chunk of PCM frames into deck.stream. Returns frames pushed (0 on EOF).",
                                            "line":  375,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_deck_bytes_per_second",
                                            "signature":  "music_deck_bytes_per_second :: proc(deck: Music_Deck) -\u003e int",
                                            "doc":  "Compute approximate byte size of one second of decoded PCM in deck\u0027s SDL stream format.",
                                            "line":  486,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_store_update",
                                            "signature":  "music_store_update :: proc(store: ^Audio_Store, now_ns: u64)",
                                            "doc":  "Advance music fades, ducking ramp, chunked streaming refill, and silent virtual clocks.\nCalled automatically once per outer frame from audio_store_update.",
                                            "line":  501,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "play_music",
                                            "signature":  "play_music :: proc(\n\thost: ^Host,\n\tpath: string,\n\tloop: bool = true,\n\tvolume: f32 = 1.0,\n\tfade_seconds: f32 = 0.0,\n\tstart_seconds: f32 = 0.0,\n) -\u003e bool",
                                            "doc":  "Stream an OGG Vorbis (.ogg) or WAV (.wav) music track from disk in fixed chunks without\ndecoding the full file into memory. When another music track is already playing and\nfade_seconds \u003e 0, smoothly crossfades from the old track to the new track; otherwise\nreplaces immediately. Respects Audio_Group.Music volume, master volume, and ducking.",
                                            "line":  598,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "stop_music",
                                            "signature":  "stop_music :: proc(host: ^Host, fade_out_seconds: f32 = 0.0)",
                                            "doc":  "Stop streaming music immediately, or smoothly fade out over fade_out_seconds.",
                                            "line":  700,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "pause_music",
                                            "signature":  "pause_music :: proc(host: ^Host)",
                                            "doc":  "Pause streaming music playback while preserving the current stream position.",
                                            "line":  727,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "resume_music",
                                            "signature":  "resume_music :: proc(host: ^Host)",
                                            "doc":  "Resume paused streaming music from its saved stream position.\nIf the active primary deck is currently fading out via stop_music, cancels the fade-out\nand smoothly fades it back up to full volume.",
                                            "line":  745,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "seek_music",
                                            "signature":  "seek_music :: proc(host: ^Host, seconds: f32) -\u003e bool",
                                            "doc":  "Seek the active primary music track to seconds from the beginning of the file.\nReturns false if no music track is active or seeking fails.",
                                            "line":  772,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_music_volume",
                                            "signature":  "set_music_volume :: proc(host: ^Host, volume: f32)",
                                            "doc":  "Set the track-level volume multiplier (clamped to [0, 4]) on the active primary music track.",
                                            "line":  799,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_volume",
                                            "signature":  "music_volume :: proc(host: ^Host) -\u003e f32",
                                            "doc":  "Return the active primary music track\u0027s volume multiplier (or 1.0 if stopped).",
                                            "line":  812,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_music_ducking",
                                            "signature":  "set_music_ducking :: proc(host: ^Host, target_multiplier: f32, ramp_seconds: f32 = 0.25)",
                                            "doc":  "Smoothly duck or restore streaming music gain (e.g., 0.35 during dialogue or pause menu,\n1.0 for normal playback) over ramp_seconds without altering Audio_Group.Music volume.",
                                            "line":  822,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_info",
                                            "signature":  "music_info :: proc(host: ^Host) -\u003e Music_Info",
                                            "doc":  "Return a snapshot of the primary streaming music track\u0027s state, codec, timing, and gain.",
                                            "line":  839,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "music_is_playing",
                                            "signature":  "music_is_playing :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Return whether a streaming music track is currently active and not paused.",
                                            "line":  885,
                                            "kind":  "proc",
                                            "file":  "music.odin"
                                        }
                                    ],
                        "title":  "Audio, Voice Pool \u0026 Streaming Music",
                        "files":  [
                                      "audio.odin",
                                      "music.odin"
                                  ],
                        "id":  "audio",
                        "desc":  "WAV sound effects, bounded 32-voice SDL_AudioStream pooling, dual-deck chunked OGG Vorbis \u0026 WAV music streaming (crossfade, seek, ducking), volume groups, and silent no-op fallback."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "FONT_ASCII_FIRST",
                                            "signature":  "FONT_ASCII_FIRST :: 32",
                                            "doc":  "",
                                            "line":  13,
                                            "kind":  "const",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "FONT_ASCII_LAST",
                                            "signature":  "FONT_ASCII_LAST :: 126",
                                            "doc":  "",
                                            "line":  14,
                                            "kind":  "const",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "FONT_ASCII_COUNT",
                                            "signature":  "FONT_ASCII_COUNT :: FONT_ASCII_LAST - FONT_ASCII_FIRST + 1",
                                            "doc":  "",
                                            "line":  15,
                                            "kind":  "const",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Font_Handle :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Font_Handle",
                                            "signature":  "Font_Handle :: struct {",
                                            "doc":  "Generational handle identifying a loaded bitmap font owned by Host.",
                                            "line":  18,
                                            "kind":  "struct",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Font_Load_Desc :: struct {\n\tscope:  Asset_Scope,    // Defaults to .Application.\n\tfilter: Texture_Filter, // Defaults to .Nearest when left .Default for crisp bitmap glyphs.\n}",
                                            "name":  "Font_Load_Desc",
                                            "signature":  "Font_Load_Desc :: struct {",
                                            "doc":  "",
                                            "line":  23,
                                            "kind":  "struct",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Unicode_Range :: struct {\n\tfirst: rune,\n\tlast:  rune,\n}",
                                            "name":  "Unicode_Range",
                                            "signature":  "Unicode_Range :: struct {",
                                            "doc":  "Inclusive Unicode codepoint range [first ..= last] to bake into a TrueType font atlas.",
                                            "line":  29,
                                            "kind":  "struct",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "FONT_RANGE_LATIN_1",
                                            "signature":  "FONT_RANGE_LATIN_1 :: Unicode_Range{0x00A0, 0x00FF}",
                                            "doc":  "Convenience Unicode range covering Latin-1 Supplement (U+00A0..U+00FF: accented letters, symbols).",
                                            "line":  35,
                                            "kind":  "const",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Truetype_Font_Desc :: struct {\n\tpixel_height: f32,             // Target pixel height from ascender to descender (defaults to 24 when \u003c= 0).\n\tscope:        Asset_Scope,     // Lifetime scope (.Application by default).\n\tfilter:       Texture_Filter,  // Sampling filter (.Linear by default for smooth anti-aliased glyphs).\n\toversample:   int,             // Oversampling factor (1 or 2; 0 selects 2 for crisp subpixel rendering).\n\textra_ranges: []Unicode_Range, // Optional extra codepoint ranges baked in addition to printable ASCII 32..126.\n}",
                                            "name":  "Truetype_Font_Desc",
                                            "signature":  "Truetype_Font_Desc :: struct {",
                                            "doc":  "Options passed to load_truetype_font and load_truetype_font_bytes.",
                                            "line":  38,
                                            "kind":  "struct",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Font_Info :: struct {\n\ttexture:     Texture_Handle,\n\tline_height: f32,\n\tbaseline:    f32,\n\tglyph_count: int,\n\tscope:       Asset_Scope,\n}",
                                            "name":  "Font_Info",
                                            "signature":  "Font_Info :: struct {",
                                            "doc":  "",
                                            "line":  46,
                                            "kind":  "struct",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Glyph_Metrics :: struct {\n\tsource:   Rect,\n\tx_offset: f32,\n\ty_offset: f32,\n\tadvance:  f32,\n\tvalid:    bool,\n}",
                                            "name":  "Glyph_Metrics",
                                            "signature":  "Glyph_Metrics :: struct {",
                                            "doc":  "",
                                            "line":  54,
                                            "kind":  "struct",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Text_Align :: enum {\n\tLeft,\n\tCenter,\n\tRight,\n}",
                                            "name":  "Text_Align",
                                            "signature":  "Text_Align :: enum {",
                                            "doc":  "",
                                            "line":  62,
                                            "kind":  "enum",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Text_Draw_Desc :: struct {\n\tscale:         f32,\n\tcolor:         Color,\n\talign:         Text_Align,\n\tline_spacing:  f32,\n\tshadow_color:  Maybe(Color),\n\tshadow_offset: [2]f32, // Defaults to {1, 1} when shadow_color is set and offset is zero.\n}",
                                            "name":  "Text_Draw_Desc",
                                            "signature":  "Text_Draw_Desc :: struct {",
                                            "doc":  "Styling options for draw_text. Zero-valued scale defaults to 1.0 and zero-valued color\ndefaults to WHITE so callers can pass only the fields they want to customize.",
                                            "line":  70,
                                            "kind":  "struct",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Font_Slot :: struct {\n\ttexture:         Texture_Handle,\n\tfilter:          Texture_Filter,\n\tscope:           Asset_Scope,\n\tline_height:     f32,\n\tbaseline:        f32,\n\tletter_spacing:  f32,\n\tdefault_advance: f32,\n\tglyph_scale:     f32, // Sprite draw scale multiplier (1.0 for bitmap fonts, 1/oversample for oversampled TrueType).\n\tglyph_count:     int,\n\tascii_glyphs:    [128]Glyph_Metrics,\n\textra_glyphs:    map[rune]Glyph_Metrics,\n\tkerning:         map[u64]f32, // Scaled kerning advances keyed by (u64(r1) \u003c\u003c 32) | u64(r2).\n\tgeneration:      u32,\n\talive:           bool,\n\tinternal:        bool,\n}",
                                            "name":  "Font_Slot",
                                            "signature":  "Font_Slot :: struct {",
                                            "doc":  "",
                                            "line":  79,
                                            "kind":  "struct",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "Font_Store :: struct {\n\tallocator:    mem.Allocator,\n\tslots:        [dynamic]Font_Slot,\n\tfree_slots:   [dynamic]u32,\n\tdefault_font: Font_Handle,\n}",
                                            "name":  "Font_Store",
                                            "signature":  "Font_Store :: struct {",
                                            "doc":  "",
                                            "line":  97,
                                            "kind":  "struct",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_store_alloc_slot",
                                            "signature":  "font_store_alloc_slot :: proc(store: ^Font_Store) -\u003e (u32, u32)",
                                            "doc":  "Allocate a new Font_Slot in store and return its index and generation.",
                                            "line":  205,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_store_init",
                                            "signature":  "font_store_init :: proc(store: ^Font_Store, host: ^Host, allocator: mem.Allocator) -\u003e bool",
                                            "doc":  "Initialize Host\u0027s Font_Store and upload the built-in crisp bitmap font texture.\nMust run after texture_store_init.",
                                            "line":  222,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_font_slot",
                                            "signature":  "destroy_font_slot :: proc(store: ^Font_Store, host: ^Host, idx: u32)",
                                            "doc":  "Destroy a single Font_Slot, releasing its owned texture and extra glyph map.",
                                            "line":  299,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_store_destroy",
                                            "signature":  "font_store_destroy :: proc(store: ^Font_Store, host: ^Host)",
                                            "doc":  "Release all fonts owned by store (must run before texture_store_destroy on shutdown).",
                                            "line":  323,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_release_world_fonts",
                                            "signature":  "font_release_world_fonts :: proc(store: ^Font_Store, host: ^Host)",
                                            "doc":  "Release all .World-scoped bitmap fonts and their textures before world memory resets.",
                                            "line":  348,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_store_count",
                                            "signature":  "font_store_count :: proc(store: ^Font_Store) -\u003e int",
                                            "doc":  "Return the count of live user-loaded bitmap fonts on host (excluding the built-in default font).",
                                            "line":  357,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_resolve",
                                            "signature":  "font_resolve :: proc(store: ^Font_Store, handle: Font_Handle) -\u003e ^Font_Slot",
                                            "doc":  "Resolve a Font_Handle to its live Font_Slot, or nil if invalid or destroyed.",
                                            "line":  368,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_default_font",
                                            "signature":  "host_default_font :: proc(host: ^Host) -\u003e Font_Handle",
                                            "doc":  "Return the handle to Host\u0027s built-in crisp bitmap font (always valid while Host is open).",
                                            "line":  380,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "load_bitmap_font",
                                            "signature":  "load_bitmap_font :: proc(\n\thost: ^Host,\n\tpath: string,\n\tdesc: Font_Load_Desc =",
                                            "doc":  "Load a bitmap font from a MonOdin .font metadata file and its companion PNG texture.\nSupports both explicit per-glyph lines (`glyph \u003ccp\u003e: x y w h xoff yoff advance`) and\nuniform sheets (`grid: cell_w cell_h cols first_char count`). Returns false on error.",
                                            "line":  387,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "load_truetype_font_bytes",
                                            "signature":  "load_truetype_font_bytes :: proc(\n\thost: ^Host,\n\tttf_bytes: []u8,\n\tdesc: Truetype_Font_Desc =",
                                            "doc":  "Bake a TrueType/OpenType (.ttf / .otf) font from raw in-memory bytes into a GPU glyph\natlas with optional 2x oversampling and pair kerning. Returns a standard Font_Handle\nusable with draw_text, measure_text, font_info, and destroy_font.",
                                            "line":  673,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "load_truetype_font",
                                            "signature":  "load_truetype_font :: proc(\n\thost: ^Host,\n\tpath: string,\n\tdesc: Truetype_Font_Desc =",
                                            "doc":  "Load a TrueType/OpenType (.ttf / .otf) font file from disk, bake its glyphs into a GPU\natlas at desc.pixel_height with kerning, and return a Font_Handle owned by host.\nRelease with destroy_font (or release_world_assets for .World-scoped fonts).",
                                            "line":  859,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_font",
                                            "signature":  "destroy_font :: proc(host: ^Host, handle: Font_Handle) -\u003e bool",
                                            "doc":  "Destroy a user-loaded bitmap font and release its texture. Cannot destroy the built-in default font.",
                                            "line":  876,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_valid",
                                            "signature":  "font_valid :: proc(host: ^Host, handle: Font_Handle) -\u003e bool",
                                            "doc":  "Return whether handle refers to a currently live bitmap font on host.",
                                            "line":  886,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_info",
                                            "signature":  "font_info :: proc(host: ^Host, handle: Font_Handle) -\u003e (Font_Info, bool)",
                                            "doc":  "Query texture, line metrics, glyph count, and scope of a live bitmap font.",
                                            "line":  891,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_lookup_glyph",
                                            "signature":  "font_lookup_glyph :: proc(slot: ^Font_Slot, r: rune) -\u003e Glyph_Metrics",
                                            "doc":  "Look up glyph metrics for r in slot, falling back to \u0027?\u0027 or a blank default advance.",
                                            "line":  907,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_kern_advance",
                                            "signature":  "font_kern_advance :: proc(slot: ^Font_Slot, prev_r, cur_r: rune) -\u003e f32",
                                            "doc":  "Return the unscaled kerning adjustment between consecutive runes prev_r and cur_r.",
                                            "line":  925,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "font_measure_line_unscaled",
                                            "signature":  "font_measure_line_unscaled :: proc(slot: ^Font_Slot, line: string) -\u003e f32",
                                            "doc":  "Measure the unscaled width of a single line (no newline characters) in slot.",
                                            "line":  934,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "measure_text",
                                            "signature":  "measure_text :: proc(\n\thost: ^Host,\n\tfont: Font_Handle,\n\ttext: string,\n\tscale: f32 = 1.0,\n\tline_spacing: f32 = 0.0,\n) -\u003e [2]f32",
                                            "doc":  "Measure the bounding box {width, height} of text rendered with font at scale and line_spacing.\nHandles multi-line \u0027\\n\u0027 strings accurately; returns {0, 0} if font is invalid or text is empty.",
                                            "line":  955,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_text_pass",
                                            "signature":  "draw_text_pass :: proc(\n\tdraw: ^Draw,\n\tslot: ^Font_Slot,\n\tposition: [2]f32,\n\ttext: string,\n\tscale: f32,\n\tcolor: Color,\n\talign: Text_Align,\n\tline_spacing: f32,\n) -\u003e bool",
                                            "doc":  "Internal helper to submit all glyphs of text in a single color pass through draw_sprite.",
                                            "line":  997,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_text",
                                            "signature":  "draw_text :: proc(\n\tdraw: ^Draw,\n\tfont: Font_Handle,\n\tposition: [2]f32,\n\ttext: string,\n\tdesc: Text_Draw_Desc =",
                                            "doc":  "Draw bitmap text inside any active World, Screen, or Target render pass using font.\nAll glyphs submit as batched sprites sharing font\u0027s texture. Supports alignment,\nmulti-line \u0027\\n\u0027 text, scaling, and optional crisp drop shadows.",
                                            "line":  1094,
                                            "kind":  "proc",
                                            "file":  "font.odin"
                                        }
                                    ],
                        "title":  "Bitmap \u0026 TrueType Fonts",
                        "files":  [
                                      "font.odin"
                                  ],
                        "id":  "font",
                        "desc":  "MonOdin .font + PNG loader, TrueType .ttf/.otf dynamic glyph-atlas baking (2x oversampling, Unicode ranges, kerning), built-in default font, multi-line text measurement, and batched sprite text drawing."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "DIAGNOSTICS_HISTORY_FRAMES",
                                            "signature":  "DIAGNOSTICS_HISTORY_FRAMES :: 60",
                                            "doc":  "",
                                            "line":  11,
                                            "kind":  "const",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DIAGNOSTICS_MEM_POLL_NS",
                                            "signature":  "DIAGNOSTICS_MEM_POLL_NS :: u64(250_000_000) // Refresh OS process memory every 250 ms.",
                                            "doc":  "",
                                            "line":  12,
                                            "kind":  "const",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "Draw_Stats :: struct {\n\tsubmissions:       u32,\n\testimated_batches: u32,\n\tsprite_draws:      u32,\n\tprimitive_draws:   u32,\n\tmaterial_binds:    u32,\n\tuniform_uploads:   u32,\n\tpass_switches:     u32,\n}",
                                            "name":  "Draw_Stats",
                                            "signature":  "Draw_Stats :: struct {",
                                            "doc":  "Per-frame draw submission and estimated SDL batching counters.\nNote: estimated_batches counts contiguous state-compatible draw runs seen by\nDraw; verify true GPU draw calls with a RenderDoc capture when benchmarking.",
                                            "line":  17,
                                            "kind":  "struct",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "Memory_Stats :: struct {\n\tprocess_working_set:   u64,\n\tprocess_private_bytes: u64,\n\tworld_arena_used:      u64,\n\tworld_arena_reserved:  u64,\n\ttemp_used:             u64,\n\ttemp_peak:             u64,\n\tpersistent_allocs:     int,\n\tpersistent_bytes:      u64,\n\tpersistent_peak_bytes: u64,\n\tpersistent_tracked:    bool,\n}",
                                            "name":  "Memory_Stats",
                                            "signature":  "Memory_Stats :: struct {",
                                            "doc":  "Memory usage snapshot across OS process RAM, world arena, frame temp scratch,\nand (in Debug builds) persistent heap tracking.",
                                            "line":  29,
                                            "kind":  "struct",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "Resource_Stats :: struct {\n\ttextures:             int,\n\trender_targets:       int,\n\tatlases:              int,\n\tfonts:                int,\n\tconfigs:              int,\n\tshaders:              int,\n\tmaterials:            int,\n\tshader_reload_errors: int,\n\tasset_reload_errors:  int,\n\tconfig_reload_errors: int,\n\taudio_reload_errors:  int,\n\tasset_reloads:        u64,\n\tconfig_reloads:       u64,\n\taudio_reloads:        u64,\n}",
                                            "name":  "Resource_Stats",
                                            "signature":  "Resource_Stats :: struct {",
                                            "doc":  "Live GPU and reload resource counts owned by Host.",
                                            "line":  43,
                                            "kind":  "struct",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "Frame_Timings :: struct {\n\tfps:              f32,\n\tframe_ms:         f32,\n\tframe_p95_ms:     f32,\n\tframe_max_ms:     f32,\n\tcpu_ms:           f32,\n\tupdate_ms:        f32,\n\tdraw_ms:          f32,\n\tpresent_ms:       f32,\n\treload_poll_ms:   f32,\n\tticks_last_frame: int,\n\ttick_hz:          int,\n\tdropped_seconds:  f64,\n}",
                                            "name":  "Frame_Timings",
                                            "signature":  "Frame_Timings :: struct {",
                                            "doc":  "Rolling frame timing summary in milliseconds and FPS.\ncpu_ms isolates CPU frame work (poll + reload + update + draw) from vsync present wait.",
                                            "line":  62,
                                            "kind":  "struct",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "World_Stats :: struct {\n\tentity_count: int,\n\tcollision:    Collision_Counters,\n}",
                                            "name":  "World_Stats",
                                            "signature":  "World_Stats :: struct {",
                                            "doc":  "World entity and collision query counters reported by the game each tick/frame.",
                                            "line":  78,
                                            "kind":  "struct",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "Diagnostics :: struct {\n\ttimings:     Frame_Timings,\n\tdraw:        Draw_Stats,\n\tmemory:      Memory_Stats,\n\tresources:   Resource_Stats,\n\tworld:       World_Stats,\n\taudio:       Audio_Stats,\n\tframe_count: u64,\n}",
                                            "name":  "Diagnostics",
                                            "signature":  "Diagnostics :: struct {",
                                            "doc":  "Snapshot of runtime performance, draw batching, memory, world stats, audio, and live resources.",
                                            "line":  84,
                                            "kind":  "struct",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "Diagnostics_State :: struct {\n\tframe_ns:         [DIAGNOSTICS_HISTORY_FRAMES]u64,\n\tcpu_ns:           [DIAGNOSTICS_HISTORY_FRAMES]u64,\n\tupdate_ns:        [DIAGNOSTICS_HISTORY_FRAMES]u64,\n\tdraw_ns:          [DIAGNOSTICS_HISTORY_FRAMES]u64,\n\tpresent_ns:       [DIAGNOSTICS_HISTORY_FRAMES]u64,\n\treload_poll_ns:   [DIAGNOSTICS_HISTORY_FRAMES]u64,\n\tsample_cursor:    int,\n\tsample_count:     int,\n\tframe_count:      u64,\n\tticks_last_frame: int,\n\ttick_hz:          int,\n\tlast_draw:        Draw_Stats,\n\tlast_memory:      Memory_Stats,\n\tlast_world:       World_Stats,\n\tlast_mem_poll_ns: u64,\n\ttemp_peak:        u64,\n}",
                                            "name":  "Diagnostics_State",
                                            "signature":  "Diagnostics_State :: struct {",
                                            "doc":  "Fixed-size rolling history stored inside Host with zero per-frame heap allocation.",
                                            "line":  95,
                                            "kind":  "struct",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "Batch_Pipeline :: enum {\n\tNone,\n\tSprite,\n\tPrimitive,\n\tDebug_Text,\n}",
                                            "name":  "Batch_Pipeline",
                                            "signature":  "Batch_Pipeline :: enum {",
                                            "doc":  "Internal batch-compatibility key tracked on Draw to estimate SDL3 batch breaks.",
                                            "line":  115,
                                            "kind":  "enum",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "Batch_Key :: struct {\n\tpipeline:     Batch_Pipeline,\n\tsdl_target:   ^sdl.Texture,\n\ttexture:      Texture_Handle,\n\tscale_mode:   sdl.ScaleMode,\n\tblend_mode:   sdl.BlendMode,\n\trender_state: ^sdl.GPURenderState,\n\thas_clip:     bool,\n\tclip_rect:    Rect,\n}",
                                            "name":  "Batch_Key",
                                            "signature":  "Batch_Key :: struct {",
                                            "doc":  "",
                                            "line":  122,
                                            "kind":  "struct",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "query_process_memory",
                                            "signature":  "query_process_memory :: proc() -\u003e (working_set, private_bytes: u64)",
                                            "doc":  "Query OS working set and private commit bytes for the current Windows process.",
                                            "line":  134,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "query_temp_allocator_used",
                                            "signature":  "query_temp_allocator_used :: proc() -\u003e u64",
                                            "doc":  "Read the bytes currently used in Odin\u0027s default context.temp_allocator before reset.",
                                            "line":  149,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "collect_resource_stats",
                                            "signature":  "collect_resource_stats :: proc(host: ^Host) -\u003e Resource_Stats",
                                            "doc":  "Count live user-owned textures, render targets, shaders, materials, and shader errors.",
                                            "line":  160,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "diagnostics_record_frame",
                                            "signature":  "diagnostics_record_frame :: proc(\n\thost: ^Host,\n\tnow_ns: u64,\n\tframe_elapsed_ns: u64,\n\tcpu_ns: u64,\n\treload_poll_ns: u64,\n\tupdate_ns: u64,\n\tdraw_ns: u64,\n\tpresent_ns: u64,\n\tticks_run: int,\n\tdraw_stats: Draw_Stats,\n)",
                                            "doc":  "Record one completed frame\u0027s timing, draw stats, and memory counters into host.\nCalled at the end of run_frame right before resetting context.temp_allocator.",
                                            "line":  216,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "avg_ns_to_ms",
                                            "signature":  "avg_ns_to_ms :: proc(samples: []u64, count: int) -\u003e f32",
                                            "doc":  "Compute the mean in milliseconds of the first count entries in a nanosecond buffer.",
                                            "line":  275,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_set_world_diagnostics",
                                            "signature":  "host_set_world_diagnostics :: proc(host: ^Host, entity_count: int, collision: Collision_Counters =",
                                            "doc":  "Report the current live entity count and collision query counters for host\u0027s\ndiagnostics snapshot and F3 overlay.",
                                            "line":  290,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_diagnostics",
                                            "signature":  "host_diagnostics :: proc(host: ^Host) -\u003e Diagnostics",
                                            "doc":  "Return a complete Diagnostics snapshot for host covering rolling FPS/timings,\ndraw submissions and estimated batches, memory usage, world stats, and live resources.",
                                            "line":  299,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "format_bytes_temp",
                                            "signature":  "format_bytes_temp :: proc(bytes: u64) -\u003e string",
                                            "doc":  "Format a byte count into a compact human-readable string (B, KB, or MB) in temp memory.",
                                            "line":  349,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "first_reload_error",
                                            "signature":  "first_reload_error :: proc(host: ^Host) -\u003e string",
                                            "doc":  "Return the first line of the first active shader or asset reload error on host, or \"\".",
                                            "line":  360,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_diagnostics_overlay",
                                            "signature":  "draw_diagnostics_overlay :: proc(draw: ^Draw, host: ^Host, anchor: [2]f32 =",
                                            "doc":  "Render a compact performance, batching, memory, and resource diagnostics overlay\nonto draw without affecting the game\u0027s own draw submission or batch counters.\nMay be called at top level (pass_depth == 0, opening a native-pixel screen pass)\nor inside an already-open screen pass. anchor is in native pixels (top-left).",
                                            "line":  413,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_diagnostics_visible",
                                            "signature":  "set_diagnostics_visible :: proc(host: ^Host, visible: bool)",
                                            "doc":  "Show or hide the built-in Host-owned F3 diagnostics overlay.",
                                            "line":  625,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "diagnostics_visible",
                                            "signature":  "diagnostics_visible :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Return whether the built-in Host-owned F3 diagnostics overlay is currently visible.",
                                            "line":  632,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "toggle_diagnostics",
                                            "signature":  "toggle_diagnostics :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Toggle the built-in Host-owned F3 diagnostics overlay and return the new visible state.",
                                            "line":  637,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_diagnostics_anchor",
                                            "signature":  "set_diagnostics_anchor :: proc(host: ^Host, anchor: [2]f32)",
                                            "doc":  "Set the top-left native-pixel anchor used by the built-in Host-owned F3 diagnostics overlay.",
                                            "line":  646,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "host_draw_builtin_overlays",
                                            "signature":  "host_draw_builtin_overlays :: proc(host: ^Host, draw: ^Draw) -\u003e bool",
                                            "doc":  "Draw all enabled Host-owned debug overlays (reload error banner, F3 diagnostics panel,\nand F4 config/entity inspector) on top of the game\u0027s frame without altering Draw_Stats.",
                                            "line":  654,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_reload_error_banner",
                                            "signature":  "draw_reload_error_banner :: proc(draw: ^Draw, host: ^Host) -\u003e bool",
                                            "doc":  "Render a compact bottom-of-screen reload-error banner whenever any shader, asset, or\nconfig reload has failed so errors are visible without opening F3 or a debugger.\nDoes nothing when there are no active reload errors and does not alter game draw stats.",
                                            "line":  681,
                                            "kind":  "proc",
                                            "file":  "diagnostics.odin"
                                        },
                                        {
                                            "body":  "Inspector_Tab :: enum {\n\tConfigs,\n\tEntities,\n\tPerf,\n}",
                                            "name":  "Inspector_Tab",
                                            "signature":  "Inspector_Tab :: enum {",
                                            "doc":  "Active tab shown by the built-in Dear ImGui F4 inspector.",
                                            "line":  21,
                                            "kind":  "enum",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "Inspector_Row :: struct {\n\tlabel: string,\n\tvalue: string,\n\tcolor: Color, // Zero color uses default light foreground.\n}",
                                            "name":  "Inspector_Row",
                                            "signature":  "Inspector_Row :: struct {",
                                            "doc":  "One key-value detail row supplied by game code for a selected entity in the F4 inspector.",
                                            "line":  28,
                                            "kind":  "struct",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "Inspector_Entity_Entry :: struct {\n\tid:       Entity_Id,\n\tname:     string,\n\ttag:      string,\n\tposition: [2]f32,\n\tsize:     [2]f32,\n\tactive:   bool,\n}",
                                            "name":  "Inspector_Entity_Entry",
                                            "signature":  "Inspector_Entity_Entry :: struct {",
                                            "doc":  "Summary entry describing one live entity for the Entity tab of the F4 inspector.",
                                            "line":  35,
                                            "kind":  "struct",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "Inspector_Entity_Hooks :: struct {\n\tuser_data:     rawptr,\n\tlist_entities: proc(user_data: rawptr, out: ^[dynamic]Inspector_Entity_Entry),\n\tinspect_rows:  proc(user_data: rawptr, id: Entity_Id, out: ^[dynamic]Inspector_Row),\n}",
                                            "name":  "Inspector_Entity_Hooks",
                                            "signature":  "Inspector_Entity_Hooks :: struct {",
                                            "doc":  "Optional callbacks letting any game expose its entities and custom fields to the\nEntity tab of the F4 inspector. Leave zeroed for Config-only inspection.",
                                            "line":  46,
                                            "kind":  "struct",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "Inspector_State :: struct {\n\topen:               bool,\n\ttab:                Inspector_Tab,\n\tselected_config:    int,\n\tselected_entity:    Entity_Id,\n\tstatus_buf:         [160]u8,\n\tstatus_len:         int,\n\tstatus_is_error:    bool,\n\tstatus_conflict:    bool,\n\tstatus_until_ns:    u64,\n\tframe_history:      [120]f32,\n\tframe_history_idx:  int,\n\tframe_history_fill: int,\n}",
                                            "name":  "Inspector_State",
                                            "signature":  "Inspector_State :: struct {",
                                            "doc":  "Host-owned state for the Dear ImGui Config, Entity, and Perf inspector.",
                                            "line":  53,
                                            "kind":  "struct",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_inspector_entity_hooks",
                                            "signature":  "set_inspector_entity_hooks :: proc(host: ^Host, hooks: Inspector_Entity_Hooks)",
                                            "doc":  "Register optional entity listing and row callbacks used by the Host-owned F4 inspector.\nCall once in init (or pass zeroed hooks to detach). No-op when DEV_TOOLS_ENABLED is false.",
                                            "line":  70,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_set_open",
                                            "signature":  "inspector_set_open :: proc(host: ^Host, open: bool)",
                                            "doc":  "Open or close the in-game F4 inspector panel. No-op when DEV_TOOLS_ENABLED is false.",
                                            "line":  82,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_toggle",
                                            "signature":  "inspector_toggle :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Toggle the in-game F4 inspector open/closed and return the new open state.\nAlways returns false when DEV_TOOLS_ENABLED is false.",
                                            "line":  95,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_is_open",
                                            "signature":  "inspector_is_open :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Return whether the in-game F4 inspector is currently open.\nAlways returns false when DEV_TOOLS_ENABLED is false.",
                                            "line":  110,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_wants_mouse",
                                            "signature":  "inspector_wants_mouse :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Return whether Dear ImGui dev tools currently own pointer hover or an active drag/widget.\nGame code can check this to avoid triggering world clicks while interacting with dev UI.",
                                            "line":  121,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_select_entity",
                                            "signature":  "inspector_select_entity :: proc(host: ^Host, id: Entity_Id)",
                                            "doc":  "Programmatically select an entity in the inspector\u0027s Entity tab.",
                                            "line":  126,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_selected_entity",
                                            "signature":  "inspector_selected_entity :: proc(host: ^Host) -\u003e Entity_Id",
                                            "doc":  "Return the currently selected Entity_Id in the inspector (zero if none).",
                                            "line":  138,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_pick_entity_at",
                                            "signature":  "inspector_pick_entity_at :: proc(\n\thost: ^Host,\n\tworld_pos: [2]f32,\n\thooks: Inspector_Entity_Hooks,\n) -\u003e (\n\tEntity_Id,\n\tbool,\n)",
                                            "doc":  "Pick the topmost entity whose {position, size} AABB contains world_pos (using hooks.list_entities),\nselect it in the inspector, and switch to the Entities tab if found.",
                                            "line":  152,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_inspector",
                                            "signature":  "draw_inspector :: proc(draw: ^Draw, host: ^Host, hooks: Inspector_Entity_Hooks =",
                                            "doc":  "Compatibility stub: Host now automatically renders the Dear ImGui F4 inspector after game.draw.\nKept so existing code calling draw_inspector continues to compile cleanly.",
                                            "line":  192,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_set_status",
                                            "signature":  "inspector_set_status :: proc(\n\tst: ^Inspector_State,\n\tmsg: string,\n\tis_error: bool,\n\tconflict: bool,\n\tduration_ns: u64 = 4_000_000_000,\n)",
                                            "doc":  "Internal helper: store a short status toast message inside Inspector_State without heap allocation.",
                                            "line":  201,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_write_scalar_f64",
                                            "signature":  "inspector_write_scalar_f64 :: proc(ptr: rawptr, kind: Config_Field_Kind, size: int, val: f64) -\u003e bool",
                                            "doc":  "Internal helper: write a scalar numeric value back into a candidate config field pointer.",
                                            "line":  219,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_read_array_elem_f64",
                                            "signature":  "inspector_read_array_elem_f64 :: proc(ptr: rawptr, f: Config_Field_Meta, comp_idx: int) -\u003e f64",
                                            "doc":  "Internal helper: read a single numeric array component at index comp_idx as f64.",
                                            "line":  268,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_write_array_elem_f64",
                                            "signature":  "inspector_write_array_elem_f64 :: proc(ptr: rawptr, f: Config_Field_Meta, comp_idx: int, val: f64)",
                                            "doc":  "Internal helper: write a single numeric array component at index comp_idx.",
                                            "line":  302,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_read_enum_i64",
                                            "signature":  "inspector_read_enum_i64 :: proc(ptr: rawptr, size: int) -\u003e i64",
                                            "doc":  "Internal helper: read an enum field\u0027s current signed value.",
                                            "line":  321,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_write_enum_i64",
                                            "signature":  "inspector_write_enum_i64 :: proc(ptr: rawptr, size: int, val: i64)",
                                            "doc":  "Internal helper: write an enum field\u0027s integer value.",
                                            "line":  336,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_commit_candidate",
                                            "signature":  "inspector_commit_candidate :: proc(host: ^Host, id: Config_Id, cand: []u8)",
                                            "doc":  "Internal helper: validate and publish a candidate config buffer via config_apply_bytes.",
                                            "line":  350,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_draw_config_fields_imgui",
                                            "signature":  "inspector_draw_config_fields_imgui :: proc(host: ^Host, id: Config_Id)",
                                            "doc":  "Render reflected Dear ImGui widgets for every field of registered config id.\nReusable by custom ImGui tools in addition to the built-in F4 Inspector.",
                                            "line":  359,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_draw_imgui",
                                            "signature":  "inspector_draw_imgui :: proc(host: ^Host)",
                                            "doc":  "Render the built-in Dear ImGui F4 Inspector window (Configs, Entities, and Perf tabs).\nCalled automatically by imgui_backend_render_frame when host.inspector.open is true.",
                                            "line":  625,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_draw_configs_tab_imgui",
                                            "signature":  "inspector_draw_configs_tab_imgui :: proc(host: ^Host)",
                                            "doc":  "Internal helper: draw the Configs tab inside the Dear ImGui F4 inspector.",
                                            "line":  677,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_draw_entities_tab_imgui",
                                            "signature":  "inspector_draw_entities_tab_imgui :: proc(host: ^Host, hooks: Inspector_Entity_Hooks)",
                                            "doc":  "Internal helper: draw the Entities tab inside the Dear ImGui F4 inspector.",
                                            "line":  767,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "inspector_draw_perf_tab_imgui",
                                            "signature":  "inspector_draw_perf_tab_imgui :: proc(host: ^Host, diag: Diagnostics)",
                                            "doc":  "Internal helper: draw the Perf tab inside the Dear ImGui F4 inspector.",
                                            "line":  828,
                                            "kind":  "proc",
                                            "file":  "inspector.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ImGui_Draw_Proc",
                                            "signature":  "ImGui_Draw_Proc :: #type proc(user_data: rawptr, host: ^Host)",
                                            "doc":  "Callback invoked once per frame inside Host\u0027s active Dear ImGui frame when DEV_TOOLS_ENABLED is true.",
                                            "line":  15,
                                            "kind":  "const",
                                            "file":  "imgui_backend.odin"
                                        },
                                        {
                                            "body":  "ImGui_State :: struct {\n\tinitialized:      bool,\n\twants_mouse:      bool,\n\twants_keyboard:   bool,\n\twants_text_input: bool,\n\tdraw_user_data:   rawptr,\n\tdraw_cb:          ImGui_Draw_Proc,\n}",
                                            "name":  "ImGui_State",
                                            "signature":  "ImGui_State :: struct {",
                                            "doc":  "Host-owned Dear ImGui backend state (active only when DEV_TOOLS_ENABLED is true).",
                                            "line":  18,
                                            "kind":  "struct",
                                            "file":  "imgui_backend.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "set_imgui_draw_callback",
                                            "signature":  "set_imgui_draw_callback :: proc(host: ^Host, user_data: rawptr, cb: ImGui_Draw_Proc)",
                                            "doc":  "Register an optional custom Dear ImGui draw callback invoked each frame inside Host\u0027s ImGui pass.\nPass nil to detach. No-op when DEV_TOOLS_ENABLED is false.",
                                            "line":  29,
                                            "kind":  "proc",
                                            "file":  "imgui_backend.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "imgui_wants_mouse",
                                            "signature":  "imgui_wants_mouse :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Return whether Dear ImGui currently captures pointer input (hovering or dragging a dev window/widget).\nAlways returns false when DEV_TOOLS_ENABLED is false.",
                                            "line":  44,
                                            "kind":  "proc",
                                            "file":  "imgui_backend.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "imgui_wants_keyboard",
                                            "signature":  "imgui_wants_keyboard :: proc(host: ^Host) -\u003e bool",
                                            "doc":  "Return whether Dear ImGui currently captures keyboard input (e.g. editing a numeric or text field).\nAlways returns false when DEV_TOOLS_ENABLED is false.",
                                            "line":  55,
                                            "kind":  "proc",
                                            "file":  "imgui_backend.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "imgui_apply_monodin_style",
                                            "signature":  "imgui_apply_monodin_style :: proc(scale: f32)",
                                            "doc":  "Apply a clean dark Slate/Sky-Blue MonOdin visual style to the active ImGui context.",
                                            "line":  65,
                                            "kind":  "proc",
                                            "file":  "imgui_backend.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "imgui_backend_init",
                                            "signature":  "imgui_backend_init :: proc(host: ^Host, hidden: bool) -\u003e bool",
                                            "doc":  "Initialize Dear ImGui with SDL3 + SDL_Renderer3 on host when DEV_TOOLS_ENABLED is true.\nSkips initialization for hidden headless verification windows to avoid unnecessary overhead.",
                                            "line":  115,
                                            "kind":  "proc",
                                            "file":  "imgui_backend.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "imgui_backend_shutdown",
                                            "signature":  "imgui_backend_shutdown :: proc(host: ^Host)",
                                            "doc":  "Shut down Dear ImGui and release its SDL3 / SDL_Renderer3 backend resources cleanly.",
                                            "line":  157,
                                            "kind":  "proc",
                                            "file":  "imgui_backend.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "imgui_backend_process_event",
                                            "signature":  "imgui_backend_process_event :: proc(im: ^ImGui_State, event: ^sdl.Event)",
                                            "doc":  "Forward one polled SDL3 event into Dear ImGui and refresh input capture flags.",
                                            "line":  172,
                                            "kind":  "proc",
                                            "file":  "imgui_backend.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "imgui_backend_render_frame",
                                            "signature":  "imgui_backend_render_frame :: proc(host: ^Host)",
                                            "doc":  "Run one Dear ImGui frame (drawing the F4 Inspector and any registered custom dev UI)\nand render directly onto Host\u0027s SDL_Renderer backbuffer.",
                                            "line":  190,
                                            "kind":  "proc",
                                            "file":  "imgui_backend.odin"
                                        }
                                    ],
                        "title":  "Diagnostics, Profiler \u0026 ImGui Inspector",
                        "files":  [
                                      "diagnostics.odin",
                                      "inspector.odin",
                                      "imgui_backend.odin"
                                  ],
                        "id":  "diagnostics",
                        "desc":  "Rolling FPS/CPU/update/draw/present timings, submission vs estimated-batch counters, memory stats, Host-owned F3 overlay \u0026 reload banners, and the Dear ImGui F4 inspector \u0026 dev-tool backend."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "Color",
                                            "signature":  "Color :: [4]u8",
                                            "doc":  "8-bit per channel RGBA color ({r, g, b, a}, each in 0..255).",
                                            "line":  6,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_rgb",
                                            "signature":  "color_rgb :: #force_inline proc \"contextless\" (r, g, b: u8) -\u003e Color",
                                            "doc":  "Construct an opaque Color from 8-bit red, green, and blue channels (alpha = 255).",
                                            "line":  9,
                                            "kind":  "proc",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_rgba",
                                            "signature":  "color_rgba :: #force_inline proc \"contextless\" (r, g, b, a: u8) -\u003e Color",
                                            "doc":  "Construct a Color from 8-bit red, green, blue, and alpha channels.",
                                            "line":  14,
                                            "kind":  "proc",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_hex",
                                            "signature":  "color_hex :: #force_inline proc \"contextless\" (rgb: u32, alpha: u8 = 255) -\u003e Color",
                                            "doc":  "Construct a Color from a packed 24-bit 0xRRGGBB integer plus optional alpha (defaults to 255).",
                                            "line":  19,
                                            "kind":  "proc",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_hex_rgba",
                                            "signature":  "color_hex_rgba :: #force_inline proc \"contextless\" (rgba: u32) -\u003e Color",
                                            "doc":  "Construct a Color from a packed 32-bit 0xRRGGBBAA integer.",
                                            "line":  29,
                                            "kind":  "proc",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_from_f32",
                                            "signature":  "color_from_f32 :: #force_inline proc \"contextless\" (r, g, b: f32, a: f32 = 1.0) -\u003e Color",
                                            "doc":  "Construct a Color from normalized floating-point channels in [0..1] (clamped).",
                                            "line":  39,
                                            "kind":  "proc",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_to_f32",
                                            "signature":  "color_to_f32 :: #force_inline proc \"contextless\" (c: Color) -\u003e [4]f32",
                                            "doc":  "Convert an 8-bit RGBA Color to normalized [0..1] floats (useful for HLSL shader uniforms).",
                                            "line":  49,
                                            "kind":  "proc",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_lighten",
                                            "signature":  "color_lighten :: #force_inline proc \"contextless\" (c: Color, amount: f32) -\u003e Color",
                                            "doc":  "Lighten c toward WHITE by amount in [0..1] while preserving its alpha channel.",
                                            "line":  55,
                                            "kind":  "proc",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_darken",
                                            "signature":  "color_darken :: #force_inline proc \"contextless\" (c: Color, amount: f32) -\u003e Color",
                                            "doc":  "Darken c toward BLACK by amount in [0..1] while preserving its alpha channel.",
                                            "line":  62,
                                            "kind":  "proc",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "TRANSPARENT",
                                            "signature":  "TRANSPARENT :: Color{0, 0, 0, 0}",
                                            "doc":  "",
                                            "line":  72,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BLACK",
                                            "signature":  "BLACK       :: Color{0, 0, 0, 255}",
                                            "doc":  "",
                                            "line":  73,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "WHITE",
                                            "signature":  "WHITE       :: Color{255, 255, 255, 255}",
                                            "doc":  "",
                                            "line":  74,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ALICE_BLUE",
                                            "signature":  "ALICE_BLUE              :: Color{240, 248, 255, 255}",
                                            "doc":  "Standard XNA / MonoGame / CSS3 / X11 named colors (alphabetical).",
                                            "line":  77,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ANTIQUE_WHITE",
                                            "signature":  "ANTIQUE_WHITE           :: Color{250, 235, 215, 255}",
                                            "doc":  "",
                                            "line":  78,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "AQUA",
                                            "signature":  "AQUA                    :: Color{0, 255, 255, 255}",
                                            "doc":  "",
                                            "line":  79,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "AQUAMARINE",
                                            "signature":  "AQUAMARINE              :: Color{127, 255, 212, 255}",
                                            "doc":  "",
                                            "line":  80,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "AZURE",
                                            "signature":  "AZURE                   :: Color{240, 255, 255, 255}",
                                            "doc":  "",
                                            "line":  81,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BEIGE",
                                            "signature":  "BEIGE                   :: Color{245, 245, 220, 255}",
                                            "doc":  "",
                                            "line":  82,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BISQUE",
                                            "signature":  "BISQUE                  :: Color{255, 228, 196, 255}",
                                            "doc":  "",
                                            "line":  83,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BLANCHED_ALMOND",
                                            "signature":  "BLANCHED_ALMOND         :: Color{255, 235, 205, 255}",
                                            "doc":  "",
                                            "line":  84,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BLUE",
                                            "signature":  "BLUE                    :: Color{0, 0, 255, 255}",
                                            "doc":  "",
                                            "line":  85,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BLUE_VIOLET",
                                            "signature":  "BLUE_VIOLET             :: Color{138, 43, 226, 255}",
                                            "doc":  "",
                                            "line":  86,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BROWN",
                                            "signature":  "BROWN                   :: Color{165, 42, 42, 255}",
                                            "doc":  "",
                                            "line":  87,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BURLY_WOOD",
                                            "signature":  "BURLY_WOOD              :: Color{222, 184, 135, 255}",
                                            "doc":  "",
                                            "line":  88,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CADET_BLUE",
                                            "signature":  "CADET_BLUE              :: Color{95, 158, 160, 255}",
                                            "doc":  "",
                                            "line":  89,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CHARTREUSE",
                                            "signature":  "CHARTREUSE              :: Color{127, 255, 0, 255}",
                                            "doc":  "",
                                            "line":  90,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CHOCOLATE",
                                            "signature":  "CHOCOLATE               :: Color{210, 105, 30, 255}",
                                            "doc":  "",
                                            "line":  91,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CORAL",
                                            "signature":  "CORAL                   :: Color{255, 127, 80, 255}",
                                            "doc":  "",
                                            "line":  92,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CORNFLOWER_BLUE",
                                            "signature":  "CORNFLOWER_BLUE         :: Color{100, 149, 237, 255}",
                                            "doc":  "",
                                            "line":  93,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CORNSILK",
                                            "signature":  "CORNSILK                :: Color{255, 248, 220, 255}",
                                            "doc":  "",
                                            "line":  94,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CRIMSON",
                                            "signature":  "CRIMSON                 :: Color{220, 20, 60, 255}",
                                            "doc":  "",
                                            "line":  95,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CYAN",
                                            "signature":  "CYAN                    :: Color{0, 255, 255, 255}",
                                            "doc":  "",
                                            "line":  96,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_BLUE",
                                            "signature":  "DARK_BLUE               :: Color{0, 0, 139, 255}",
                                            "doc":  "",
                                            "line":  97,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_CYAN",
                                            "signature":  "DARK_CYAN               :: Color{0, 139, 139, 255}",
                                            "doc":  "",
                                            "line":  98,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_GOLDENROD",
                                            "signature":  "DARK_GOLDENROD          :: Color{184, 134, 11, 255}",
                                            "doc":  "",
                                            "line":  99,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_GRAY",
                                            "signature":  "DARK_GRAY               :: Color{169, 169, 169, 255}",
                                            "doc":  "",
                                            "line":  100,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_GREY",
                                            "signature":  "DARK_GREY               :: DARK_GRAY",
                                            "doc":  "",
                                            "line":  101,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_GREEN",
                                            "signature":  "DARK_GREEN              :: Color{0, 100, 0, 255}",
                                            "doc":  "",
                                            "line":  102,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_KHAKI",
                                            "signature":  "DARK_KHAKI              :: Color{189, 183, 107, 255}",
                                            "doc":  "",
                                            "line":  103,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_MAGENTA",
                                            "signature":  "DARK_MAGENTA            :: Color{139, 0, 139, 255}",
                                            "doc":  "",
                                            "line":  104,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_OLIVE_GREEN",
                                            "signature":  "DARK_OLIVE_GREEN        :: Color{85, 107, 47, 255}",
                                            "doc":  "",
                                            "line":  105,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_ORANGE",
                                            "signature":  "DARK_ORANGE             :: Color{255, 140, 0, 255}",
                                            "doc":  "",
                                            "line":  106,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_ORCHID",
                                            "signature":  "DARK_ORCHID             :: Color{153, 50, 204, 255}",
                                            "doc":  "",
                                            "line":  107,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_RED",
                                            "signature":  "DARK_RED                :: Color{139, 0, 0, 255}",
                                            "doc":  "",
                                            "line":  108,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_SALMON",
                                            "signature":  "DARK_SALMON             :: Color{233, 150, 122, 255}",
                                            "doc":  "",
                                            "line":  109,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_SEA_GREEN",
                                            "signature":  "DARK_SEA_GREEN          :: Color{143, 188, 143, 255}",
                                            "doc":  "",
                                            "line":  110,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_SLATE_BLUE",
                                            "signature":  "DARK_SLATE_BLUE         :: Color{72, 61, 139, 255}",
                                            "doc":  "",
                                            "line":  111,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_SLATE_GRAY",
                                            "signature":  "DARK_SLATE_GRAY         :: Color{47, 79, 79, 255}",
                                            "doc":  "",
                                            "line":  112,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_SLATE_GREY",
                                            "signature":  "DARK_SLATE_GREY         :: DARK_SLATE_GRAY",
                                            "doc":  "",
                                            "line":  113,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_TURQUOISE",
                                            "signature":  "DARK_TURQUOISE          :: Color{0, 206, 209, 255}",
                                            "doc":  "",
                                            "line":  114,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DARK_VIOLET",
                                            "signature":  "DARK_VIOLET             :: Color{148, 0, 211, 255}",
                                            "doc":  "",
                                            "line":  115,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DEEP_PINK",
                                            "signature":  "DEEP_PINK               :: Color{255, 20, 147, 255}",
                                            "doc":  "",
                                            "line":  116,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DEEP_SKY_BLUE",
                                            "signature":  "DEEP_SKY_BLUE           :: Color{0, 191, 255, 255}",
                                            "doc":  "",
                                            "line":  117,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DIM_GRAY",
                                            "signature":  "DIM_GRAY                :: Color{105, 105, 105, 255}",
                                            "doc":  "",
                                            "line":  118,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DIM_GREY",
                                            "signature":  "DIM_GREY                :: DIM_GRAY",
                                            "doc":  "",
                                            "line":  119,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "DODGER_BLUE",
                                            "signature":  "DODGER_BLUE             :: Color{30, 144, 255, 255}",
                                            "doc":  "",
                                            "line":  120,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "FIREBRICK",
                                            "signature":  "FIREBRICK               :: Color{178, 34, 34, 255}",
                                            "doc":  "",
                                            "line":  121,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "FLORAL_WHITE",
                                            "signature":  "FLORAL_WHITE            :: Color{255, 250, 240, 255}",
                                            "doc":  "",
                                            "line":  122,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "FOREST_GREEN",
                                            "signature":  "FOREST_GREEN            :: Color{34, 139, 34, 255}",
                                            "doc":  "",
                                            "line":  123,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "FUCHSIA",
                                            "signature":  "FUCHSIA                 :: Color{255, 0, 255, 255}",
                                            "doc":  "",
                                            "line":  124,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "GAINSBORO",
                                            "signature":  "GAINSBORO               :: Color{220, 220, 220, 255}",
                                            "doc":  "",
                                            "line":  125,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "GHOST_WHITE",
                                            "signature":  "GHOST_WHITE             :: Color{248, 248, 255, 255}",
                                            "doc":  "",
                                            "line":  126,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "GOLD",
                                            "signature":  "GOLD                    :: Color{255, 215, 0, 255}",
                                            "doc":  "",
                                            "line":  127,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "GOLDENROD",
                                            "signature":  "GOLDENROD               :: Color{218, 165, 32, 255}",
                                            "doc":  "",
                                            "line":  128,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "GRAY",
                                            "signature":  "GRAY                    :: Color{128, 128, 128, 255}",
                                            "doc":  "",
                                            "line":  129,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "GREY",
                                            "signature":  "GREY                    :: GRAY",
                                            "doc":  "",
                                            "line":  130,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "GREEN",
                                            "signature":  "GREEN                   :: Color{0, 128, 0, 255}",
                                            "doc":  "",
                                            "line":  131,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "GREEN_YELLOW",
                                            "signature":  "GREEN_YELLOW            :: Color{173, 255, 47, 255}",
                                            "doc":  "",
                                            "line":  132,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "HONEYDEW",
                                            "signature":  "HONEYDEW                :: Color{240, 255, 240, 255}",
                                            "doc":  "",
                                            "line":  133,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "HOT_PINK",
                                            "signature":  "HOT_PINK                :: Color{255, 105, 180, 255}",
                                            "doc":  "",
                                            "line":  134,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "INDIAN_RED",
                                            "signature":  "INDIAN_RED              :: Color{205, 92, 92, 255}",
                                            "doc":  "",
                                            "line":  135,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "INDIGO",
                                            "signature":  "INDIGO                  :: Color{75, 0, 130, 255}",
                                            "doc":  "",
                                            "line":  136,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "IVORY",
                                            "signature":  "IVORY                   :: Color{255, 255, 240, 255}",
                                            "doc":  "",
                                            "line":  137,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "KHAKI",
                                            "signature":  "KHAKI                   :: Color{240, 230, 140, 255}",
                                            "doc":  "",
                                            "line":  138,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LAVENDER",
                                            "signature":  "LAVENDER                :: Color{230, 230, 250, 255}",
                                            "doc":  "",
                                            "line":  139,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LAVENDER_BLUSH",
                                            "signature":  "LAVENDER_BLUSH          :: Color{255, 240, 245, 255}",
                                            "doc":  "",
                                            "line":  140,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LAWN_GREEN",
                                            "signature":  "LAWN_GREEN              :: Color{124, 252, 0, 255}",
                                            "doc":  "",
                                            "line":  141,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LEMON_CHIFFON",
                                            "signature":  "LEMON_CHIFFON           :: Color{255, 250, 205, 255}",
                                            "doc":  "",
                                            "line":  142,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_BLUE",
                                            "signature":  "LIGHT_BLUE              :: Color{173, 216, 230, 255}",
                                            "doc":  "",
                                            "line":  143,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_CORAL",
                                            "signature":  "LIGHT_CORAL             :: Color{240, 128, 128, 255}",
                                            "doc":  "",
                                            "line":  144,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_CYAN",
                                            "signature":  "LIGHT_CYAN              :: Color{224, 255, 255, 255}",
                                            "doc":  "",
                                            "line":  145,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_GOLDENROD_YELLOW",
                                            "signature":  "LIGHT_GOLDENROD_YELLOW  :: Color{250, 250, 210, 255}",
                                            "doc":  "",
                                            "line":  146,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_GRAY",
                                            "signature":  "LIGHT_GRAY              :: Color{211, 211, 211, 255}",
                                            "doc":  "",
                                            "line":  147,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_GREY",
                                            "signature":  "LIGHT_GREY              :: LIGHT_GRAY",
                                            "doc":  "",
                                            "line":  148,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_GREEN",
                                            "signature":  "LIGHT_GREEN             :: Color{144, 238, 144, 255}",
                                            "doc":  "",
                                            "line":  149,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_PINK",
                                            "signature":  "LIGHT_PINK              :: Color{255, 182, 193, 255}",
                                            "doc":  "",
                                            "line":  150,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_SALMON",
                                            "signature":  "LIGHT_SALMON            :: Color{255, 160, 122, 255}",
                                            "doc":  "",
                                            "line":  151,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_SEA_GREEN",
                                            "signature":  "LIGHT_SEA_GREEN         :: Color{32, 178, 170, 255}",
                                            "doc":  "",
                                            "line":  152,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_SKY_BLUE",
                                            "signature":  "LIGHT_SKY_BLUE          :: Color{135, 206, 250, 255}",
                                            "doc":  "",
                                            "line":  153,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_SLATE_GRAY",
                                            "signature":  "LIGHT_SLATE_GRAY        :: Color{119, 136, 153, 255}",
                                            "doc":  "",
                                            "line":  154,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_SLATE_GREY",
                                            "signature":  "LIGHT_SLATE_GREY        :: LIGHT_SLATE_GRAY",
                                            "doc":  "",
                                            "line":  155,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_STEEL_BLUE",
                                            "signature":  "LIGHT_STEEL_BLUE        :: Color{176, 196, 222, 255}",
                                            "doc":  "",
                                            "line":  156,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIGHT_YELLOW",
                                            "signature":  "LIGHT_YELLOW            :: Color{255, 255, 224, 255}",
                                            "doc":  "",
                                            "line":  157,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIME",
                                            "signature":  "LIME                    :: Color{0, 255, 0, 255}",
                                            "doc":  "",
                                            "line":  158,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LIME_GREEN",
                                            "signature":  "LIME_GREEN              :: Color{50, 205, 50, 255}",
                                            "doc":  "",
                                            "line":  159,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LINEN",
                                            "signature":  "LINEN                   :: Color{250, 240, 230, 255}",
                                            "doc":  "",
                                            "line":  160,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MAGENTA",
                                            "signature":  "MAGENTA                 :: Color{255, 0, 255, 255}",
                                            "doc":  "",
                                            "line":  161,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MAROON",
                                            "signature":  "MAROON                  :: Color{128, 0, 0, 255}",
                                            "doc":  "",
                                            "line":  162,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MEDIUM_AQUAMARINE",
                                            "signature":  "MEDIUM_AQUAMARINE       :: Color{102, 205, 170, 255}",
                                            "doc":  "",
                                            "line":  163,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MEDIUM_BLUE",
                                            "signature":  "MEDIUM_BLUE             :: Color{0, 0, 205, 255}",
                                            "doc":  "",
                                            "line":  164,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MEDIUM_ORCHID",
                                            "signature":  "MEDIUM_ORCHID           :: Color{186, 85, 211, 255}",
                                            "doc":  "",
                                            "line":  165,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MEDIUM_PURPLE",
                                            "signature":  "MEDIUM_PURPLE           :: Color{147, 112, 219, 255}",
                                            "doc":  "",
                                            "line":  166,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MEDIUM_SEA_GREEN",
                                            "signature":  "MEDIUM_SEA_GREEN        :: Color{60, 179, 113, 255}",
                                            "doc":  "",
                                            "line":  167,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MEDIUM_SLATE_BLUE",
                                            "signature":  "MEDIUM_SLATE_BLUE       :: Color{123, 104, 238, 255}",
                                            "doc":  "",
                                            "line":  168,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MEDIUM_SPRING_GREEN",
                                            "signature":  "MEDIUM_SPRING_GREEN     :: Color{0, 250, 154, 255}",
                                            "doc":  "",
                                            "line":  169,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MEDIUM_TURQUOISE",
                                            "signature":  "MEDIUM_TURQUOISE        :: Color{72, 209, 204, 255}",
                                            "doc":  "",
                                            "line":  170,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MEDIUM_VIOLET_RED",
                                            "signature":  "MEDIUM_VIOLET_RED       :: Color{199, 21, 133, 255}",
                                            "doc":  "",
                                            "line":  171,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MIDNIGHT_BLUE",
                                            "signature":  "MIDNIGHT_BLUE           :: Color{25, 25, 112, 255}",
                                            "doc":  "",
                                            "line":  172,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MINT_CREAM",
                                            "signature":  "MINT_CREAM              :: Color{245, 255, 250, 255}",
                                            "doc":  "",
                                            "line":  173,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MISTY_ROSE",
                                            "signature":  "MISTY_ROSE              :: Color{255, 228, 225, 255}",
                                            "doc":  "",
                                            "line":  174,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MOCCASIN",
                                            "signature":  "MOCCASIN                :: Color{255, 228, 181, 255}",
                                            "doc":  "",
                                            "line":  175,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "NAVAJO_WHITE",
                                            "signature":  "NAVAJO_WHITE            :: Color{255, 222, 173, 255}",
                                            "doc":  "",
                                            "line":  176,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "NAVY",
                                            "signature":  "NAVY                    :: Color{0, 0, 128, 255}",
                                            "doc":  "",
                                            "line":  177,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "OLD_LACE",
                                            "signature":  "OLD_LACE                :: Color{253, 245, 230, 255}",
                                            "doc":  "",
                                            "line":  178,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "OLIVE",
                                            "signature":  "OLIVE                   :: Color{128, 128, 0, 255}",
                                            "doc":  "",
                                            "line":  179,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "OLIVE_DRAB",
                                            "signature":  "OLIVE_DRAB              :: Color{107, 142, 35, 255}",
                                            "doc":  "",
                                            "line":  180,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ORANGE",
                                            "signature":  "ORANGE                  :: Color{255, 165, 0, 255}",
                                            "doc":  "",
                                            "line":  181,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ORANGE_RED",
                                            "signature":  "ORANGE_RED              :: Color{255, 69, 0, 255}",
                                            "doc":  "",
                                            "line":  182,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ORCHID",
                                            "signature":  "ORCHID                  :: Color{218, 112, 214, 255}",
                                            "doc":  "",
                                            "line":  183,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PALE_GOLDENROD",
                                            "signature":  "PALE_GOLDENROD          :: Color{238, 232, 170, 255}",
                                            "doc":  "",
                                            "line":  184,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PALE_GREEN",
                                            "signature":  "PALE_GREEN              :: Color{152, 251, 152, 255}",
                                            "doc":  "",
                                            "line":  185,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PALE_TURQUOISE",
                                            "signature":  "PALE_TURQUOISE          :: Color{175, 238, 238, 255}",
                                            "doc":  "",
                                            "line":  186,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PALE_VIOLET_RED",
                                            "signature":  "PALE_VIOLET_RED         :: Color{219, 112, 147, 255}",
                                            "doc":  "",
                                            "line":  187,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PAPAYA_WHIP",
                                            "signature":  "PAPAYA_WHIP             :: Color{255, 239, 213, 255}",
                                            "doc":  "",
                                            "line":  188,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PEACH_PUFF",
                                            "signature":  "PEACH_PUFF              :: Color{255, 218, 185, 255}",
                                            "doc":  "",
                                            "line":  189,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PERU",
                                            "signature":  "PERU                    :: Color{205, 133, 63, 255}",
                                            "doc":  "",
                                            "line":  190,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PINK",
                                            "signature":  "PINK                    :: Color{255, 192, 203, 255}",
                                            "doc":  "",
                                            "line":  191,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PLUM",
                                            "signature":  "PLUM                    :: Color{221, 160, 221, 255}",
                                            "doc":  "",
                                            "line":  192,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "POWDER_BLUE",
                                            "signature":  "POWDER_BLUE             :: Color{176, 224, 230, 255}",
                                            "doc":  "",
                                            "line":  193,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PURPLE",
                                            "signature":  "PURPLE                  :: Color{128, 0, 128, 255}",
                                            "doc":  "",
                                            "line":  194,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "REBECCA_PURPLE",
                                            "signature":  "REBECCA_PURPLE          :: Color{102, 51, 153, 255}",
                                            "doc":  "",
                                            "line":  195,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "RED",
                                            "signature":  "RED                     :: Color{255, 0, 0, 255}",
                                            "doc":  "",
                                            "line":  196,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ROSY_BROWN",
                                            "signature":  "ROSY_BROWN              :: Color{188, 143, 143, 255}",
                                            "doc":  "",
                                            "line":  197,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ROYAL_BLUE",
                                            "signature":  "ROYAL_BLUE              :: Color{65, 105, 225, 255}",
                                            "doc":  "",
                                            "line":  198,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SADDLE_BROWN",
                                            "signature":  "SADDLE_BROWN            :: Color{139, 69, 19, 255}",
                                            "doc":  "",
                                            "line":  199,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SALMON",
                                            "signature":  "SALMON                  :: Color{250, 128, 114, 255}",
                                            "doc":  "",
                                            "line":  200,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SANDY_BROWN",
                                            "signature":  "SANDY_BROWN             :: Color{244, 164, 96, 255}",
                                            "doc":  "",
                                            "line":  201,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SEA_GREEN",
                                            "signature":  "SEA_GREEN               :: Color{46, 139, 87, 255}",
                                            "doc":  "",
                                            "line":  202,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SEA_SHELL",
                                            "signature":  "SEA_SHELL               :: Color{255, 245, 238, 255}",
                                            "doc":  "",
                                            "line":  203,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SIENNA",
                                            "signature":  "SIENNA                  :: Color{160, 82, 45, 255}",
                                            "doc":  "",
                                            "line":  204,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SILVER",
                                            "signature":  "SILVER                  :: Color{192, 192, 192, 255}",
                                            "doc":  "",
                                            "line":  205,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SKY_BLUE",
                                            "signature":  "SKY_BLUE                :: Color{135, 206, 235, 255}",
                                            "doc":  "",
                                            "line":  206,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SLATE_BLUE",
                                            "signature":  "SLATE_BLUE              :: Color{106, 90, 205, 255}",
                                            "doc":  "",
                                            "line":  207,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SLATE_GRAY",
                                            "signature":  "SLATE_GRAY              :: Color{112, 128, 144, 255}",
                                            "doc":  "",
                                            "line":  208,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SLATE_GREY",
                                            "signature":  "SLATE_GREY              :: SLATE_GRAY",
                                            "doc":  "",
                                            "line":  209,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SNOW",
                                            "signature":  "SNOW                    :: Color{255, 250, 250, 255}",
                                            "doc":  "",
                                            "line":  210,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SPRING_GREEN",
                                            "signature":  "SPRING_GREEN            :: Color{0, 255, 127, 255}",
                                            "doc":  "",
                                            "line":  211,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "STEEL_BLUE",
                                            "signature":  "STEEL_BLUE              :: Color{70, 130, 180, 255}",
                                            "doc":  "",
                                            "line":  212,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "TAN",
                                            "signature":  "TAN                     :: Color{210, 180, 140, 255}",
                                            "doc":  "",
                                            "line":  213,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "TEAL",
                                            "signature":  "TEAL                    :: Color{0, 128, 128, 255}",
                                            "doc":  "",
                                            "line":  214,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "THISTLE",
                                            "signature":  "THISTLE                 :: Color{216, 191, 216, 255}",
                                            "doc":  "",
                                            "line":  215,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "TOMATO",
                                            "signature":  "TOMATO                  :: Color{255, 99, 71, 255}",
                                            "doc":  "",
                                            "line":  216,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "TURQUOISE",
                                            "signature":  "TURQUOISE               :: Color{64, 224, 208, 255}",
                                            "doc":  "",
                                            "line":  217,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "VIOLET",
                                            "signature":  "VIOLET                  :: Color{238, 130, 238, 255}",
                                            "doc":  "",
                                            "line":  218,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "WHEAT",
                                            "signature":  "WHEAT                   :: Color{245, 222, 179, 255}",
                                            "doc":  "",
                                            "line":  219,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "WHITE_SMOKE",
                                            "signature":  "WHITE_SMOKE             :: Color{245, 245, 245, 255}",
                                            "doc":  "",
                                            "line":  220,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "YELLOW",
                                            "signature":  "YELLOW                  :: Color{255, 255, 0, 255}",
                                            "doc":  "",
                                            "line":  221,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "YELLOW_GREEN",
                                            "signature":  "YELLOW_GREEN            :: Color{154, 205, 50, 255}",
                                            "doc":  "",
                                            "line":  222,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CHARCOAL",
                                            "signature":  "CHARCOAL                :: Color{36, 40, 50, 255}",
                                            "doc":  "Additional game-dev \u0026 modern UI palette favorites.",
                                            "line":  225,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "OBSIDIAN",
                                            "signature":  "OBSIDIAN                :: Color{18, 22, 32, 255}",
                                            "doc":  "",
                                            "line":  226,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SLATE_DARK",
                                            "signature":  "SLATE_DARK              :: Color{30, 41, 59, 255}",
                                            "doc":  "",
                                            "line":  227,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "AMBER",
                                            "signature":  "AMBER                   :: Color{245, 158, 11, 255}",
                                            "doc":  "",
                                            "line":  228,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "EMERALD",
                                            "signature":  "EMERALD                 :: Color{16, 185, 129, 255}",
                                            "doc":  "",
                                            "line":  229,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ROSE",
                                            "signature":  "ROSE                    :: Color{244, 63, 94, 255}",
                                            "doc":  "",
                                            "line":  230,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "COBALT",
                                            "signature":  "COBALT                  :: Color{0, 71, 171, 255}",
                                            "doc":  "",
                                            "line":  231,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "COPPER",
                                            "signature":  "COPPER                  :: Color{184, 115, 51, 255}",
                                            "doc":  "",
                                            "line":  232,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BRONZE",
                                            "signature":  "BRONZE                  :: Color{205, 127, 50, 255}",
                                            "doc":  "",
                                            "line":  233,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CREAM",
                                            "signature":  "CREAM                   :: Color{255, 253, 208, 255}",
                                            "doc":  "",
                                            "line":  234,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MINT",
                                            "signature":  "MINT                    :: Color{62, 180, 137, 255}",
                                            "doc":  "",
                                            "line":  235,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PEACH",
                                            "signature":  "PEACH                   :: Color{255, 203, 164, 255}",
                                            "doc":  "",
                                            "line":  236,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "LILAC",
                                            "signature":  "LILAC                   :: Color{200, 162, 200, 255}",
                                            "doc":  "",
                                            "line":  237,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "RUBY",
                                            "signature":  "RUBY                    :: Color{224, 17, 95, 255}",
                                            "doc":  "",
                                            "line":  238,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SAPPHIRE",
                                            "signature":  "SAPPHIRE                :: Color{15, 82, 186, 255}",
                                            "doc":  "",
                                            "line":  239,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "JADE",
                                            "signature":  "JADE                    :: Color{0, 168, 107, 255}",
                                            "doc":  "",
                                            "line":  240,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "OCHRE",
                                            "signature":  "OCHRE                   :: Color{204, 119, 34, 255}",
                                            "doc":  "",
                                            "line":  241,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SEPIA",
                                            "signature":  "SEPIA                   :: Color{112, 66, 20, 255}",
                                            "doc":  "",
                                            "line":  242,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "BURGUNDY",
                                            "signature":  "BURGUNDY                :: Color{128, 0, 32, 255}",
                                            "doc":  "",
                                            "line":  243,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CERULEAN",
                                            "signature":  "CERULEAN                :: Color{0, 123, 167, 255}",
                                            "doc":  "",
                                            "line":  244,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "PERIWINKLE",
                                            "signature":  "PERIWINKLE              :: Color{204, 204, 255, 255}",
                                            "doc":  "",
                                            "line":  245,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "CHARTREUSE_BRIGHT",
                                            "signature":  "CHARTREUSE_BRIGHT       :: Color{223, 255, 0, 255}",
                                            "doc":  "",
                                            "line":  246,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ELECTRIC_BLUE",
                                            "signature":  "ELECTRIC_BLUE           :: Color{125, 249, 255, 255}",
                                            "doc":  "",
                                            "line":  247,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "NEON_GREEN",
                                            "signature":  "NEON_GREEN              :: Color{57, 255, 20, 255}",
                                            "doc":  "",
                                            "line":  248,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "NEON_PINK",
                                            "signature":  "NEON_PINK               :: Color{255, 16, 240, 255}",
                                            "doc":  "",
                                            "line":  249,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "NEON_PURPLE",
                                            "signature":  "NEON_PURPLE             :: Color{176, 38, 255, 255}",
                                            "doc":  "",
                                            "line":  250,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "SUNSET_ORANGE",
                                            "signature":  "SUNSET_ORANGE           :: Color{253, 94, 83, 255}",
                                            "doc":  "",
                                            "line":  251,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "MONO_ORANGE",
                                            "signature":  "MONO_ORANGE             :: Color{231, 60, 0, 255}",
                                            "doc":  "",
                                            "line":  252,
                                            "kind":  "const",
                                            "file":  "color.odin"
                                        }
                                    ],
                        "title":  "Colors \u0026 Named Palette",
                        "files":  [
                                      "color.odin"
                                  ],
                        "id":  "colors",
                        "desc":  "RGBA Color type, hex/float/lighten/darken helpers, and 175+ standard XNA/MonoGame/CSS3/X11 and game-dev named color constants."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "",
                                            "name":  "Vec2",
                                            "signature":  "Vec2 :: [2]f32",
                                            "doc":  "Convenience non-distinct alias for 2D floating-point vectors.\nFully interchangeable with [2]f32 and core:math/linalg operations.",
                                            "line":  9,
                                            "kind":  "const",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_length",
                                            "signature":  "vec2_length :: #force_inline proc \"contextless\" (v: Vec2) -\u003e f32",
                                            "doc":  "Return the Euclidean length (magnitude) of v.",
                                            "line":  12,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_length_sq",
                                            "signature":  "vec2_length_sq :: #force_inline proc \"contextless\" (v: Vec2) -\u003e f32",
                                            "doc":  "Return the squared Euclidean length of v (avoids a square root for distance comparisons).",
                                            "line":  17,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_distance",
                                            "signature":  "vec2_distance :: #force_inline proc \"contextless\" (a, b: Vec2) -\u003e f32",
                                            "doc":  "Return the Euclidean distance between points a and b.",
                                            "line":  22,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_distance_sq",
                                            "signature":  "vec2_distance_sq :: #force_inline proc \"contextless\" (a, b: Vec2) -\u003e f32",
                                            "doc":  "Return the squared Euclidean distance between points a and b.",
                                            "line":  27,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_normalize",
                                            "signature":  "vec2_normalize :: #force_inline proc \"contextless\" (v: Vec2) -\u003e Vec2",
                                            "doc":  "Return a unit-length copy of v, or {0, 0} when v has zero length (safe against NaN).",
                                            "line":  32,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_clamp_length",
                                            "signature":  "vec2_clamp_length :: #force_inline proc \"contextless\" (v: Vec2, max_length: f32) -\u003e Vec2",
                                            "doc":  "Clamp the length of v to at most max_length while preserving its direction.",
                                            "line":  37,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_dot",
                                            "signature":  "vec2_dot :: #force_inline proc \"contextless\" (a, b: Vec2) -\u003e f32",
                                            "doc":  "Return the 2D dot product of a and b.",
                                            "line":  45,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_cross",
                                            "signature":  "vec2_cross :: #force_inline proc \"contextless\" (a, b: Vec2) -\u003e f32",
                                            "doc":  "Return the 2D scalar cross product (determinant) a.x * b.y - a.y * b.x.\nPositive when b is counter-clockwise from a in MonOdin\u0027s Y-up World Space.",
                                            "line":  51,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_perp",
                                            "signature":  "vec2_perp :: #force_inline proc \"contextless\" (v: Vec2) -\u003e Vec2",
                                            "doc":  "Return the 90-degree counter-clockwise perpendicular vector {-v.y, v.x} in Y-up World Space.",
                                            "line":  56,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_rotate",
                                            "signature":  "vec2_rotate :: #force_inline proc \"contextless\" (v: Vec2, radians: f32) -\u003e Vec2",
                                            "doc":  "Rotate v counter-clockwise by radians in MonOdin\u0027s Y-up World Space.",
                                            "line":  61,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_from_angle",
                                            "signature":  "vec2_from_angle :: #force_inline proc \"contextless\" (radians: f32) -\u003e Vec2",
                                            "doc":  "Return a unit direction vector pointing at radians (0 = +X right, PI/2 = +Y up).",
                                            "line":  67,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_angle",
                                            "signature":  "vec2_angle :: #force_inline proc \"contextless\" (v: Vec2) -\u003e f32",
                                            "doc":  "Return the counter-clockwise angle of v in radians in [-PI, PI] (0 = +X right, PI/2 = +Y up).",
                                            "line":  73,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_lerp",
                                            "signature":  "vec2_lerp :: #force_inline proc \"contextless\" (a, b: Vec2, t: f32) -\u003e Vec2",
                                            "doc":  "Linearly interpolate between vectors a and b by t (0 returns a, 1 returns b).",
                                            "line":  78,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "vec2_reflect",
                                            "signature":  "vec2_reflect :: #force_inline proc \"contextless\" (v, normal: Vec2) -\u003e Vec2",
                                            "doc":  "Reflect velocity or direction v across unit surface normal.",
                                            "line":  83,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "angle_wrap",
                                            "signature":  "angle_wrap :: proc \"contextless\" (radians: f32) -\u003e f32",
                                            "doc":  "Wrap an angle in radians into the canonical range (-PI, PI].",
                                            "line":  88,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "angle_delta",
                                            "signature":  "angle_delta :: #force_inline proc \"contextless\" (from, to: f32) -\u003e f32",
                                            "doc":  "Return the shortest signed angular difference from -\u003e to in radians within (-PI, PI].",
                                            "line":  97,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "angle_lerp",
                                            "signature":  "angle_lerp :: #force_inline proc \"contextless\" (from, to, t: f32) -\u003e f32",
                                            "doc":  "Interpolate along the shortest angular arc from from to to (both in radians) by t.",
                                            "line":  102,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "angle_move_toward",
                                            "signature":  "angle_move_toward :: proc \"contextless\" (from, to, max_delta: f32) -\u003e f32",
                                            "doc":  "Step an angle in radians from from toward to along the shortest arc by at most max_delta.",
                                            "line":  107,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "damp_f32",
                                            "signature":  "damp_f32 :: #force_inline proc \"contextless\" (current, target, lambda, dt: f32) -\u003e f32",
                                            "doc":  "Smoothly approach target from current using frame-rate independent exponential damping.\nlambda controls responsiveness (higher = faster, e.g. 6..18); dt is in seconds.",
                                            "line":  120,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "damp_vec2",
                                            "signature":  "damp_vec2 :: #force_inline proc \"contextless\" (current, target: Vec2, lambda, dt: f32) -\u003e Vec2",
                                            "doc":  "Smoothly approach target vector from current using frame-rate independent exponential damping.\nlambda controls responsiveness (higher = faster); dt is in seconds.",
                                            "line":  129,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "damp_color",
                                            "signature":  "damp_color :: #force_inline proc \"contextless\" (current, target: Color, lambda, dt: f32) -\u003e Color",
                                            "doc":  "Smoothly approach target color from current using frame-rate independent exponential damping.\nlambda controls responsiveness (higher = faster); dt is in seconds.",
                                            "line":  139,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "damp",
                                            "signature":  "damp :: proc",
                                            "doc":  "Frame-rate independent exponential smoothing for f32, Vec2 ([2]f32), and Color.",
                                            "line":  147,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "move_toward_f32",
                                            "signature":  "move_toward_f32 :: proc \"contextless\" (current, target, max_delta: f32) -\u003e f32",
                                            "doc":  "Move scalar current toward target by at most max_delta without overshooting.",
                                            "line":  154,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "move_toward_vec2",
                                            "signature":  "move_toward_vec2 :: proc \"contextless\" (current, target: Vec2, max_delta: f32) -\u003e Vec2",
                                            "doc":  "Move 2D point current toward target by at most max_delta units without overshooting.",
                                            "line":  166,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "move_toward",
                                            "signature":  "move_toward :: proc",
                                            "doc":  "Move current toward target by at most max_delta without overshooting (f32 or Vec2).",
                                            "line":  179,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "spring_step_f32",
                                            "signature":  "spring_step_f32 :: proc \"contextless\" (value, velocity: ^f32, target, stiffness, damping, dt: f32)",
                                            "doc":  "Advance a damped scalar spring by dt seconds using semi-implicit Euler integration.\nstiffness controls pull strength (e.g. 120..400); damping controls settling (e.g. 12..30).",
                                            "line":  186,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "spring_step_vec2",
                                            "signature":  "spring_step_vec2 :: proc \"contextless\" (value, velocity: ^Vec2, target: Vec2, stiffness, damping, dt: f32)",
                                            "doc":  "Advance a damped 2D vector spring by dt seconds using semi-implicit Euler integration.\nstiffness controls pull strength (e.g. 120..400); damping controls settling (e.g. 12..30).",
                                            "line":  197,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "spring_step",
                                            "signature":  "spring_step :: proc",
                                            "doc":  "Advance a damped harmonic spring (f32 or Vec2) toward target by dt seconds.",
                                            "line":  207,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_from_center",
                                            "signature":  "rect_from_center :: #force_inline proc \"contextless\" (center, size: Vec2) -\u003e Rect",
                                            "doc":  "Build a Rect centered at center with width size[0] and height size[1].",
                                            "line":  213,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_center",
                                            "signature":  "rect_center :: #force_inline proc \"contextless\" (r: Rect) -\u003e Vec2",
                                            "doc":  "Return the center point of rectangle r.",
                                            "line":  223,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_size",
                                            "signature":  "rect_size :: #force_inline proc \"contextless\" (r: Rect) -\u003e Vec2",
                                            "doc":  "Return the width and height of rectangle r as a Vec2.",
                                            "line":  228,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_contains",
                                            "signature":  "rect_contains :: #force_inline proc \"contextless\" (r: Rect, p: Vec2) -\u003e bool",
                                            "doc":  "Return whether point p lies inside rectangle r (inclusive left/top, exclusive right/bottom).",
                                            "line":  233,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_overlaps",
                                            "signature":  "rect_overlaps :: #force_inline proc \"contextless\" (a, b: Rect) -\u003e bool",
                                            "doc":  "Return whether rectangles a and b have a non-empty overlapping area.",
                                            "line":  238,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_intersection",
                                            "signature":  "rect_intersection :: proc \"contextless\" (a, b: Rect) -\u003e (Rect, bool)",
                                            "doc":  "Return the overlapping intersection rectangle of a and b and whether they overlap.",
                                            "line":  243,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_expand",
                                            "signature":  "rect_expand :: #force_inline proc \"contextless\" (r: Rect, amount: f32) -\u003e Rect",
                                            "doc":  "Expand rectangle r outward by amount on all four sides (negative values shrink).",
                                            "line":  255,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_inset",
                                            "signature":  "rect_inset :: #force_inline proc \"contextless\" (r: Rect, amount: f32) -\u003e Rect",
                                            "doc":  "Inset rectangle r inward by amount on all four sides, clamping dimensions to \u003e= 0.",
                                            "line":  262,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_clamp_point",
                                            "signature":  "rect_clamp_point :: #force_inline proc \"contextless\" (r: Rect, p: Vec2) -\u003e Vec2",
                                            "doc":  "Clamp point p so it stays within rectangle r\u0027s bounds.",
                                            "line":  267,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_lerp",
                                            "signature":  "rect_lerp :: #force_inline proc \"contextless\" (a, b: Rect, t: f32) -\u003e Rect",
                                            "doc":  "Linearly interpolate between rectangles a and b component-wise by t.",
                                            "line":  275,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rect_to_aabb",
                                            "signature":  "rect_to_aabb :: #force_inline proc \"contextless\" (r: Rect) -\u003e AABB",
                                            "doc":  "Convert a Rect (x, y, w, h) to a collision AABB (min, max).",
                                            "line":  285,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "aabb_to_rect",
                                            "signature":  "aabb_to_rect :: #force_inline proc \"contextless\" (box: AABB) -\u003e Rect",
                                            "doc":  "Convert a collision AABB (min, max) to a Rect (x, y, w, h).",
                                            "line":  290,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_lerp",
                                            "signature":  "color_lerp :: #force_inline proc \"contextless\" (a, b: Color, t: f32) -\u003e Color",
                                            "doc":  "Linearly interpolate between RGBA colors a and b by t (clamped to [0..1]).",
                                            "line":  295,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_with_alpha",
                                            "signature":  "color_with_alpha :: #force_inline proc \"contextless\" (c: Color, alpha: u8) -\u003e Color",
                                            "doc":  "Return a copy of color c with its alpha channel replaced by alpha (0..255).",
                                            "line":  306,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "color_from_hsv",
                                            "signature":  "color_from_hsv :: proc \"contextless\" (h_deg, s, v: f32, alpha: u8 = 255) -\u003e Color",
                                            "doc":  "Convert HSV color coordinates (hue in degrees [0..360), saturation [0..1], value [0..1])\nplus optional alpha (0..255) into an RGBA Color.",
                                            "line":  312,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rand_range_f32",
                                            "signature":  "rand_range_f32 :: proc(lo, hi: f32, gen := context.random_generator) -\u003e f32",
                                            "doc":  "Return a uniform random f32 in [lo, hi] using gen (defaults to context.random_generator).",
                                            "line":  349,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rand_range_int",
                                            "signature":  "rand_range_int :: proc(lo, hi: int, gen := context.random_generator) -\u003e int",
                                            "doc":  "Return a uniform random integer in the inclusive range [lo, hi] using gen.",
                                            "line":  357,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rand_unit_vec2",
                                            "signature":  "rand_unit_vec2 :: proc(gen := context.random_generator) -\u003e Vec2",
                                            "doc":  "Return a uniformly distributed 2D unit direction vector using gen.",
                                            "line":  365,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "rand_point_in_circle",
                                            "signature":  "rand_point_in_circle :: proc(radius: f32, gen := context.random_generator) -\u003e Vec2",
                                            "doc":  "Return a uniformly distributed random point inside a circle of radius centered at {0, 0}.",
                                            "line":  370,
                                            "kind":  "proc",
                                            "file":  "math2d.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "Ease",
                                            "signature":  "Ease :: ease.Ease",
                                            "doc":  "Re-export Odin\u0027s 31 standard easing curves (.Linear, .Cubic_Out, .Elastic_Out, .Bounce_Out, etc.).",
                                            "line":  8,
                                            "kind":  "const",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "Tween_Loop :: enum {\n\tOnce,      // Run once (or repeat_count times if \u003e 1) and stay at `to`.\n\tLoop,      // Jump back to `from` and replay each cycle.\n\tPing_Pong, // Alternate forward (`from` -\u003e `to`) and backward (`to` -\u003e `from`).\n}",
                                            "name":  "Tween_Loop",
                                            "signature":  "Tween_Loop :: enum {",
                                            "doc":  "Repeat behavior for a tween once its duration finishes.",
                                            "line":  11,
                                            "kind":  "enum",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "TWEEN_MAX_CHAIN_STEPS",
                                            "signature":  "TWEEN_MAX_CHAIN_STEPS :: 8",
                                            "doc":  "Maximum number of sequential steps stored inline inside one managed Tween_Group slot.",
                                            "line":  18,
                                            "kind":  "const",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_eval_ease",
                                            "signature":  "tween_eval_ease :: proc(kind: Ease, t: f32) -\u003e f32",
                                            "doc":  "Evaluate easing curve kind at normalized progress t (clamped to [0..1]).\nNote: overshoot curves such as .Back_Out and .Elastic_Out may return values outside [0..1].",
                                            "line":  22,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_interpolate",
                                            "signature":  "tween_interpolate :: proc(from, to: $T, t: f32) -\u003e T",
                                            "doc":  "Interpolate between from and to by eased factor t for f32, Vec2 ([2]f32), Color, or Rect.",
                                            "line":  28,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "Tween :: struct($T: typeid) {\n\tfrom:         T,\n\tto:           T,\n\tduration:     f32,        // Duration of one cycle in seconds (\u003c= 0 finishes immediately).\n\tdelay:        f32,        // Optional startup delay in seconds before interpolation starts.\n\telapsed:      f32,        // Active elapsed time in seconds (negative while counting down delay).\n\tease_kind:    Ease,       // Easing curve applied to each cycle\u0027s normalized progress.\n\tloop_mode:    Tween_Loop, // .Once, .Loop, or .Ping_Pong.\n\trepeat_count: int,        // For .Loop/.Ping_Pong: 0 = infinite, \u003e 0 = total cycles to play.\n\tcycles_done:  int,        // Number of completed cycles so far.\n\tpaused:       bool,\n\tfinished:     bool,\n\tping_back:    bool,       // Internal direction flag for .Ping_Pong cycles.\n}",
                                            "name":  "Tween",
                                            "signature":  "Tween :: struct($T: typeid) {",
                                            "doc":  "Zero-allocation value-type tween that can be embedded directly in any entity or UI struct.\nSupports f32, Vec2 ([2]f32), Color, and Rect with delay, easing, looping, and ping-pong.",
                                            "line":  44,
                                            "kind":  "struct",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_make",
                                            "signature":  "tween_make :: proc(\n\tfrom, to: $T,\n\tduration: f32,\n\tease_kind: Ease = .Cubic_Out,\n\tdelay: f32 = 0,\n\tloop_mode: Tween_Loop = .Once,\n\trepeat_count: int = 0,\n) -\u003e Tween(T)",
                                            "doc":  "Construct a value-type Tween(T) from `from` to `to` over `duration` seconds.\nSupported value types: f32, Vec2 ([2]f32), Color, and Rect.",
                                            "line":  61,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_progress",
                                            "signature":  "tween_progress :: proc(tw: Tween($T)) -\u003e f32",
                                            "doc":  "Return the normalized linear progress in [0..1] for tw\u0027s active cycle (0 while in delay).",
                                            "line":  83,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_value",
                                            "signature":  "tween_value :: proc(tw: Tween($T)) -\u003e T",
                                            "doc":  "Evaluate tw\u0027s current eased value without advancing its timer.",
                                            "line":  98,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_step",
                                            "signature":  "tween_step :: proc(tw: ^Tween($T), dt: f32) -\u003e (value: T, finished: bool)",
                                            "doc":  "Advance value-type tween tw by dt seconds and return its current value and finished state.",
                                            "line":  113,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_reset",
                                            "signature":  "tween_reset :: proc(tw: ^Tween($T))",
                                            "doc":  "Reset tw back to its starting state (re-arming any configured delay and clearing finished).",
                                            "line":  161,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_reverse",
                                            "signature":  "tween_reverse :: proc(tw: ^Tween($T))",
                                            "doc":  "Smoothly reverse tw in place from its current progress so it animates back toward `from`.",
                                            "line":  172,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "Tween_Handle :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Tween_Handle",
                                            "signature":  "Tween_Handle :: struct {",
                                            "doc":  "Generational handle identifying one managed tween or sequence inside a Tween_Group.",
                                            "line":  191,
                                            "kind":  "struct",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_handle_valid",
                                            "signature":  "tween_handle_valid :: proc(handle: Tween_Handle) -\u003e bool",
                                            "doc":  "Return whether handle refers to a non-zero tween handle.",
                                            "line":  197,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "Tween_Kind :: enum {\n\tF32,\n\tVec2,\n\tColor,\n\tRect,\n}",
                                            "name":  "Tween_Kind",
                                            "signature":  "Tween_Kind :: enum {",
                                            "doc":  "Supported value kinds inside a managed Tween_Group slot.",
                                            "line":  202,
                                            "kind":  "enum",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "Tween_Value :: union {\n\tf32,\n\tVec2,\n\tColor,\n\tRect,\n}",
                                            "name":  "Tween_Value",
                                            "signature":  "Tween_Value :: union {",
                                            "doc":  "Tagged value stored in a managed Tween_Group step or live sample.",
                                            "line":  210,
                                            "kind":  "union",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "Tween_Step_Spec :: struct {\n\tis_wait:      bool,\n\tfrom:         Tween_Value,\n\tto:           Tween_Value,\n\tuse_current:  bool, // When true, step starts from the slot\u0027s current value when entered.\n\tduration:     f32,\n\tdelay:        f32,\n\tease_kind:    Ease,\n\tloop_mode:    Tween_Loop,\n\trepeat_count: int,\n}",
                                            "name":  "Tween_Step_Spec",
                                            "signature":  "Tween_Step_Spec :: struct {",
                                            "doc":  "One step inside a managed Tween_Group slot (either an interpolation or a pure wait).",
                                            "line":  218,
                                            "kind":  "struct",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "Tween_Slot :: struct {\n\talive:       bool,\n\tgeneration:  u32,\n\towner:       Entity_Id,\n\tkind:        Tween_Kind,\n\tcurrent:     Tween_Value,\n\tsteps:       [TWEEN_MAX_CHAIN_STEPS]Tween_Step_Spec,\n\tstep_count:  int,\n\tactive_step: int,\n\telapsed:     f32,\n\tcycles_done: int,\n\tping_back:   bool,\n\tpaused:      bool,\n\tfinished:    bool,\n\tauto_remove: bool,\n}",
                                            "name":  "Tween_Slot",
                                            "signature":  "Tween_Slot :: struct {",
                                            "doc":  "Pooled slot inside a Tween_Group holding up to TWEEN_MAX_CHAIN_STEPS sequential steps.",
                                            "line":  231,
                                            "kind":  "struct",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "Tween_Group :: struct {\n\tslots:     [dynamic]Tween_Slot,\n\tallocator: mem.Allocator,\n}",
                                            "name":  "Tween_Group",
                                            "signature":  "Tween_Group :: struct {",
                                            "doc":  "User-owned runner for handle-based tweens and sequences.\nKeep separate groups for gameplay vs UI so pausing/resetting a level only affects gameplay tweens.",
                                            "line":  250,
                                            "kind":  "struct",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_group_init",
                                            "signature":  "tween_group_init :: proc(group: ^Tween_Group, allocator := context.allocator, initial_capacity := 32)",
                                            "doc":  "Initialize a Tween_Group using allocator (defaults to context.allocator).\nRelease with tween_group_destroy when backed by a persistent allocator.",
                                            "line":  257,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_group_destroy",
                                            "signature":  "tween_group_destroy :: proc(group: ^Tween_Group)",
                                            "doc":  "Destroy a Tween_Group and free its slot array.",
                                            "line":  266,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_group_clear",
                                            "signature":  "tween_group_clear :: proc(group: ^Tween_Group)",
                                            "doc":  "Cancel every tween in group while preserving allocated slot capacity.",
                                            "line":  275,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_group_prune_finished",
                                            "signature":  "tween_group_prune_finished :: proc(group: ^Tween_Group)",
                                            "doc":  "Remove all finished slots from group, invalidating their handles.",
                                            "line":  291,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_group_active_count",
                                            "signature":  "tween_group_active_count :: proc(group: ^Tween_Group) -\u003e int",
                                            "doc":  "Return the number of live (not cancelled) tweens currently stored in group.",
                                            "line":  307,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_resolve_slot",
                                            "signature":  "tween_resolve_slot :: proc(group: ^Tween_Group, handle: Tween_Handle) -\u003e ^Tween_Slot",
                                            "doc":  "Resolve handle to its live slot pointer in group, or nil if stale or out of range.",
                                            "line":  321,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_interpolate_value",
                                            "signature":  "tween_interpolate_value :: proc(from, to: Tween_Value, t: f32) -\u003e Tween_Value",
                                            "doc":  "Interpolate two Tween_Value payloads of matching type by eased factor t.",
                                            "line":  333,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_group_alloc_slot",
                                            "signature":  "tween_group_alloc_slot :: proc(\n\tgroup: ^Tween_Group,\n\tkind: Tween_Kind,\n\tfrom, to: Tween_Value,\n\tduration: f32,\n\tease_kind: Ease,\n\tdelay: f32,\n\tloop_mode: Tween_Loop,\n\trepeat_count: int,\n\towner: Entity_Id,\n\tauto_remove: bool,\n) -\u003e Tween_Handle",
                                            "doc":  "Allocate or reuse a slot in group and initialize its first step.",
                                            "line":  352,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_start_f32",
                                            "signature":  "tween_start_f32 :: proc(\n\tgroup: ^Tween_Group,\n\tfrom, to: f32,\n\tduration: f32,\n\tease_kind: Ease = .Cubic_Out,\n\tdelay: f32 = 0,\n\tloop_mode: Tween_Loop = .Once,\n\trepeat_count: int = 0,\n\towner: Entity_Id =",
                                            "doc":  "Start a managed f32 tween inside group and return its generational handle.",
                                            "line":  415,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_start_vec2",
                                            "signature":  "tween_start_vec2 :: proc(\n\tgroup: ^Tween_Group,\n\tfrom, to: Vec2,\n\tduration: f32,\n\tease_kind: Ease = .Cubic_Out,\n\tdelay: f32 = 0,\n\tloop_mode: Tween_Loop = .Once,\n\trepeat_count: int = 0,\n\towner: Entity_Id =",
                                            "doc":  "Start a managed Vec2 ([2]f32) tween inside group and return its generational handle.",
                                            "line":  430,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_start_color",
                                            "signature":  "tween_start_color :: proc(\n\tgroup: ^Tween_Group,\n\tfrom, to: Color,\n\tduration: f32,\n\tease_kind: Ease = .Cubic_Out,\n\tdelay: f32 = 0,\n\tloop_mode: Tween_Loop = .Once,\n\trepeat_count: int = 0,\n\towner: Entity_Id =",
                                            "doc":  "Start a managed Color tween inside group and return its generational handle.",
                                            "line":  445,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_start_rect",
                                            "signature":  "tween_start_rect :: proc(\n\tgroup: ^Tween_Group,\n\tfrom, to: Rect,\n\tduration: f32,\n\tease_kind: Ease = .Cubic_Out,\n\tdelay: f32 = 0,\n\tloop_mode: Tween_Loop = .Once,\n\trepeat_count: int = 0,\n\towner: Entity_Id =",
                                            "doc":  "Start a managed Rect tween inside group and return its generational handle.",
                                            "line":  460,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_then_wait",
                                            "signature":  "tween_then_wait :: proc(group: ^Tween_Group, handle: Tween_Handle, duration: f32) -\u003e bool",
                                            "doc":  "Append a hold/wait step of duration seconds onto an existing tween sequence.\nReturns false if handle is invalid or the sequence already holds TWEEN_MAX_CHAIN_STEPS steps.",
                                            "line":  476,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_then_f32",
                                            "signature":  "tween_then_f32 :: proc(\n\tgroup: ^Tween_Group,\n\thandle: Tween_Handle,\n\tto: f32,\n\tduration: f32,\n\tease_kind: Ease = .Cubic_Out,\n\tdelay: f32 = 0,\n) -\u003e bool",
                                            "doc":  "Append a sequential f32 target step onto an existing .F32 tween handle.",
                                            "line":  491,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_then_vec2",
                                            "signature":  "tween_then_vec2 :: proc(\n\tgroup: ^Tween_Group,\n\thandle: Tween_Handle,\n\tto: Vec2,\n\tduration: f32,\n\tease_kind: Ease = .Cubic_Out,\n\tdelay: f32 = 0,\n) -\u003e bool",
                                            "doc":  "Append a sequential Vec2 target step onto an existing .Vec2 tween handle.",
                                            "line":  517,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_then_color",
                                            "signature":  "tween_then_color :: proc(\n\tgroup: ^Tween_Group,\n\thandle: Tween_Handle,\n\tto: Color,\n\tduration: f32,\n\tease_kind: Ease = .Cubic_Out,\n\tdelay: f32 = 0,\n) -\u003e bool",
                                            "doc":  "Append a sequential Color target step onto an existing .Color tween handle.",
                                            "line":  543,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_then_rect",
                                            "signature":  "tween_then_rect :: proc(\n\tgroup: ^Tween_Group,\n\thandle: Tween_Handle,\n\tto: Rect,\n\tduration: f32,\n\tease_kind: Ease = .Cubic_Out,\n\tdelay: f32 = 0,\n) -\u003e bool",
                                            "doc":  "Append a sequential Rect target step onto an existing .Rect tween handle.",
                                            "line":  569,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_group_update",
                                            "signature":  "tween_group_update :: proc(group: ^Tween_Group, dt: f32)",
                                            "doc":  "Advance all active, unpaused tweens and sequences in group by dt seconds.",
                                            "line":  595,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_get_f32",
                                            "signature":  "tween_get_f32 :: proc(group: ^Tween_Group, handle: Tween_Handle) -\u003e (f32, bool)",
                                            "doc":  "Read the current f32 value of handle in group. Returns (0, false) if invalid or wrong type.",
                                            "line":  716,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_get_vec2",
                                            "signature":  "tween_get_vec2 :: proc(group: ^Tween_Group, handle: Tween_Handle) -\u003e (Vec2, bool)",
                                            "doc":  "Read the current Vec2 value of handle in group. Returns ({0, 0}, false) if invalid or wrong type.",
                                            "line":  726,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_get_color",
                                            "signature":  "tween_get_color :: proc(group: ^Tween_Group, handle: Tween_Handle) -\u003e (Color, bool)",
                                            "doc":  "Read the current Color value of handle in group. Returns ({}, false) if invalid or wrong type.",
                                            "line":  736,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_get_rect",
                                            "signature":  "tween_get_rect :: proc(group: ^Tween_Group, handle: Tween_Handle) -\u003e (Rect, bool)",
                                            "doc":  "Read the current Rect value of handle in group. Returns ({}, false) if invalid or wrong type.",
                                            "line":  746,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_is_active",
                                            "signature":  "tween_is_active :: proc(group: ^Tween_Group, handle: Tween_Handle) -\u003e bool",
                                            "doc":  "Return whether handle is alive and still animating (not finished) inside group.",
                                            "line":  756,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_is_finished",
                                            "signature":  "tween_is_finished :: proc(group: ^Tween_Group, handle: Tween_Handle) -\u003e bool",
                                            "doc":  "Return whether handle has finished (or been removed/invalidated).",
                                            "line":  762,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_set_paused",
                                            "signature":  "tween_set_paused :: proc(group: ^Tween_Group, handle: Tween_Handle, paused: bool)",
                                            "doc":  "Pause or resume a single managed tween or sequence in group.",
                                            "line":  768,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_cancel",
                                            "signature":  "tween_cancel :: proc(group: ^Tween_Group, handle: Tween_Handle)",
                                            "doc":  "Cancel and free handle inside group, invalidating the handle immediately.",
                                            "line":  775,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "tween_cancel_owner",
                                            "signature":  "tween_cancel_owner :: proc(group: ^Tween_Group, owner: Entity_Id)",
                                            "doc":  "Cancel all tweens in group associated with owner Entity_Id (safe to call on entity despawn).",
                                            "line":  786,
                                            "kind":  "proc",
                                            "file":  "tween.odin"
                                        }
                                    ],
                        "title":  "2D Math Helpers \u0026 Tweening",
                        "files":  [
                                      "math2d.odin",
                                      "tween.odin"
                                  ],
                        "id":  "math_tween",
                        "desc":  "Game-focused 2D vector, shortest-arc angle, exponential damp, spring, Rect, Color/HSV, and random helpers (math2d.odin) plus zero-allocation value Tween(T) and managed Tween_Group sequences built on core:math/ease (tween.odin)."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "Ldtk_Layer_Kind :: enum {\n\tInt_Grid,\n\tTiles,\n\tAuto_Layer,\n\tEntities,\n}",
                                            "name":  "Ldtk_Layer_Kind",
                                            "signature":  "Ldtk_Layer_Kind :: enum {",
                                            "doc":  "Kind of LDtk layer imported from a .ldtk project or external .ldtkl level.",
                                            "line":  13,
                                            "kind":  "enum",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "Ldtk_Field_Kind :: enum {\n\tNull,\n\tInt,\n\tFloat,\n\tBool,\n\tString,\n\tColor,\n\tPoint,\n}",
                                            "name":  "Ldtk_Field_Kind",
                                            "signature":  "Ldtk_Field_Kind :: enum {",
                                            "doc":  "Runtime value kind carried by one LDtk entity field instance.",
                                            "line":  21,
                                            "kind":  "enum",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "Ldtk_Field :: struct {\n\tname:       string,\n\ttype_name:  string,\n\tkind:       Ldtk_Field_Kind,\n\tint_val:    i64,\n\tfloat_val:  f64,\n\tbool_val:   bool,\n\tstring_val: string,\n\tcolor_val:  Color,\n\tpoint_val:  [2]i32, // Grid coordinates {cx, cy} for LDtk Point fields.\n}",
                                            "name":  "Ldtk_Field",
                                            "signature":  "Ldtk_Field :: struct {",
                                            "doc":  "One typed custom field attached to an imported LDtk entity instance.",
                                            "line":  32,
                                            "kind":  "struct",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "Ldtk_Entity :: struct {\n\tidentifier: string,\n\tiid:        string,\n\tposition:   [2]f32, // Bottom-left world position in Y-up level space (adjusted by pivot and flipped from LDtk Y-down).\n\traw_px:     [2]f32, // Raw LDtk pivot pixel position inside the level (original LDtk Y-down).\n\tpivot:      [2]f32, // Normalized pivot in [0..1].\n\tsize:       [2]f32,\n\tfields:     []Ldtk_Field,\n}",
                                            "name":  "Ldtk_Entity",
                                            "signature":  "Ldtk_Entity :: struct {",
                                            "doc":  "One entity spawn marker imported from an LDtk Entities layer.",
                                            "line":  45,
                                            "kind":  "struct",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "Ldtk_Tile :: struct {\n\tpos:     [2]f32, // Bottom-left position in Y-up level space.\n\tsrc:     Rect,   // Source rectangle in tileset texture pixels.\n\tflip:    Flip,   // Horizontal and/or vertical UV flip decoded from LDtk\u0027s bitmask `f`.\n\talpha:   f32,    // Per-tile opacity in [0..1].\n\ttile_id: int,\n}",
                                            "name":  "Ldtk_Tile",
                                            "signature":  "Ldtk_Tile :: struct {",
                                            "doc":  "One renderable tile imported from an LDtk Tiles, AutoLayer, or auto-tiled IntGrid layer.",
                                            "line":  56,
                                            "kind":  "struct",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "Ldtk_Layer :: struct {\n\tidentifier:      string,\n\tkind:            Ldtk_Layer_Kind,\n\tgrid_size:       int,\n\tcols:            int,\n\trows:            int,\n\tlevel_height:    f32,    // Parent level height in pixels used to convert LDtk Y-down rows into Y-up world coordinates.\n\toffset:          [2]f32, // World-space layer offset (Y-up).\n\topacity:         f32,\n\tvisible:         bool,\n\ttileset_uid:     int,\n\ttileset_texture: Texture_Handle,\n\tint_grid:        []i32,\n\ttiles:           []Ldtk_Tile,\n\tentities:        []Ldtk_Entity,\n}",
                                            "name":  "Ldtk_Layer",
                                            "signature":  "Ldtk_Layer :: struct {",
                                            "doc":  "One imported LDtk layer instance. Layers in Ldtk_Level.layers are stored bottom-to-top\nso iterating forward draws in the exact visual order shown in LDtk.",
                                            "line":  66,
                                            "kind":  "struct",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "Ldtk_Level :: struct {\n\tuid:        int,\n\tidentifier: string,\n\tiid:        string,\n\tworld_pos:  [2]f32,\n\tsize:       [2]f32,\n\tbg_color:   Color,\n\tlayers:     []Ldtk_Layer, // Ordered bottom-to-top for natural back-to-front drawing.\n}",
                                            "name":  "Ldtk_Level",
                                            "signature":  "Ldtk_Level :: struct {",
                                            "doc":  "One imported LDtk level (either embedded inside .ldtk or loaded from an external .ldtkl file).",
                                            "line":  84,
                                            "kind":  "struct",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "Ldtk_Tileset :: struct {\n\tuid:            int,\n\tidentifier:     string,\n\trel_path:       string,\n\tresolved_path:  string,\n\ttile_grid_size: int,\n\tpixel_size:     [2]i32,\n\ttexture:        Texture_Handle,\n}",
                                            "name":  "Ldtk_Tileset",
                                            "signature":  "Ldtk_Tileset :: struct {",
                                            "doc":  "One tileset definition from an LDtk project and its deduplicated GPU texture handle.",
                                            "line":  95,
                                            "kind":  "struct",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "Ldtk_Map :: struct {\n\tallocator:  mem.Allocator,\n\tpath:       string,\n\tbg_color:   Color,\n\ttilesets:   []Ldtk_Tileset,\n\tlevels:     []Ldtk_Level,\n\tscope:      Asset_Scope,\n\tfile_stamp: File_Stamp,\n}",
                                            "name":  "Ldtk_Map",
                                            "signature":  "Ldtk_Map :: struct {",
                                            "doc":  "Loaded LDtk project containing deduplicated tileset textures and imported levels.\nRelease CPU memory and owned GPU textures with destroy_ldtk_map.",
                                            "line":  107,
                                            "kind":  "struct",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "Ldtk_Load_Desc :: struct {\n\tscope:         Asset_Scope,    // Lifetime scope for loaded tileset textures (defaults to .World).\n\tfilter:        Texture_Filter, // Sampling filter for tileset textures (.Default uses .Nearest for crisp tiles).\n\tskip_textures: bool,           // Set true to parse map data without loading GPU textures (e.g., headless data checks).\n\tlevel_filter:  string,         // Optional level identifier; empty loads all levels in the project.\n}",
                                            "name":  "Ldtk_Load_Desc",
                                            "signature":  "Ldtk_Load_Desc :: struct {",
                                            "doc":  "Options passed to load_ldtk_map.",
                                            "line":  118,
                                            "kind":  "struct",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_parse_hex_color",
                                            "signature":  "ldtk_parse_hex_color :: proc(hex: string, fallback: Color =",
                                            "doc":  "Parse a \"#RRGGBB\" or \"#RRGGBBAA\" hex color string into a framework Color.",
                                            "line":  126,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_json_int",
                                            "signature":  "ldtk_json_int :: proc(obj: json.Object, key: string, fallback: int = 0) -\u003e int",
                                            "doc":  "Internal JSON helper: read an integer field from a JSON object with fallback.",
                                            "line":  153,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_json_f32",
                                            "signature":  "ldtk_json_f32 :: proc(obj: json.Object, key: string, fallback: f32 = 0) -\u003e f32",
                                            "doc":  "Internal JSON helper: read a float field from a JSON object with fallback.",
                                            "line":  168,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_json_bool",
                                            "signature":  "ldtk_json_bool :: proc(obj: json.Object, key: string, fallback: bool = false) -\u003e bool",
                                            "doc":  "Internal JSON helper: read a bool field from a JSON object with fallback.",
                                            "line":  183,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_json_string",
                                            "signature":  "ldtk_json_string :: proc(obj: json.Object, key: string) -\u003e string",
                                            "doc":  "Internal JSON helper: read a string field from a JSON object (returns \"\" if missing or null).",
                                            "line":  195,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_json_vec2",
                                            "signature":  "ldtk_json_vec2 :: proc(obj: json.Object, key: string, fallback: [2]f32 =",
                                            "doc":  "Internal JSON helper: read a 2-element numeric array as [2]f32.",
                                            "line":  207,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_lookup_tileset",
                                            "signature":  "ldtk_lookup_tileset :: proc(tilesets: []Ldtk_Tileset, uid: int) -\u003e (Texture_Handle, int, bool)",
                                            "doc":  "Internal helper: find a loaded tileset\u0027s texture handle and tile grid size by UID.",
                                            "line":  229,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_parse_tiles",
                                            "signature":  "ldtk_parse_tiles :: proc(\n\tarr: json.Array,\n\tgrid_size: int,\n\tlevel_h: f32,\n\tallocator: mem.Allocator,\n) -\u003e []Ldtk_Tile",
                                            "doc":  "Internal helper: parse one LDtk tile array (gridTiles or autoLayerTiles) into dst.",
                                            "line":  239,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_parse_fields",
                                            "signature":  "ldtk_parse_fields :: proc(arr: json.Array, allocator: mem.Allocator) -\u003e []Ldtk_Field",
                                            "doc":  "Internal helper: parse one LDtk entity fieldInstances array.",
                                            "line":  289,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_parse_layers",
                                            "signature":  "ldtk_parse_layers :: proc(\n\tarr: json.Array,\n\ttilesets: []Ldtk_Tileset,\n\tlevel_h: f32,\n\tallocator: mem.Allocator,\n) -\u003e []Ldtk_Layer",
                                            "doc":  "Internal helper: parse one LDtk layerInstances array into bottom-to-top Ldtk_Layer slices.",
                                            "line":  362,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "load_ldtk_map",
                                            "signature":  "load_ldtk_map :: proc(\n\thost: ^Host,\n\tpath: string,\n\tdesc: Ldtk_Load_Desc =",
                                            "doc":  "Load an LDtk (.ldtk) project file (including optional external .ldtkl level files) using\nOdin\u0027s stdlib core:encoding/json. When host != nil and !desc.skip_textures, automatically\nloads and deduplicates each tileset PNG through load_texture_png.\nRelease CPU memory and owned GPU textures with destroy_ldtk_map.",
                                            "line":  496,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "destroy_ldtk_map",
                                            "signature":  "destroy_ldtk_map :: proc(host: ^Host, ldtk_map: ^Ldtk_Map)",
                                            "doc":  "Release all CPU memory and GPU tileset textures owned by ldtk_map.\nSafe to call on a zeroed or already-destroyed Ldtk_Map.",
                                            "line":  685,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_map_has_changed",
                                            "signature":  "ldtk_map_has_changed :: proc(ldtk_map: ^Ldtk_Map) -\u003e bool",
                                            "doc":  "Check whether the source .ldtk file on disk has changed since load_ldtk_map (and update\nthe stored stamp when changed). Always returns false when LIVE_RELOAD_ENABLED is false.",
                                            "line":  738,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_find_level",
                                            "signature":  "ldtk_find_level :: proc(ldtk_map: ^Ldtk_Map, identifier: string) -\u003e (^Ldtk_Level, bool)",
                                            "doc":  "Find a loaded LDtk level by its identifier string.",
                                            "line":  756,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_find_layer",
                                            "signature":  "ldtk_find_layer :: proc(level: ^Ldtk_Level, identifier: string) -\u003e (^Ldtk_Layer, bool)",
                                            "doc":  "Find a layer inside level by its identifier string.",
                                            "line":  769,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_entity_field",
                                            "signature":  "ldtk_entity_field :: proc(entity: ^Ldtk_Entity, name: string) -\u003e (Ldtk_Field, bool)",
                                            "doc":  "Look up a custom field on entity by name.",
                                            "line":  782,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_field_int",
                                            "signature":  "ldtk_field_int :: proc(entity: ^Ldtk_Entity, name: string, fallback: i64 = 0) -\u003e i64",
                                            "doc":  "Read an integer custom field from entity, returning fallback if missing or a different kind.",
                                            "line":  795,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_field_float",
                                            "signature":  "ldtk_field_float :: proc(entity: ^Ldtk_Entity, name: string, fallback: f32 = 0) -\u003e f32",
                                            "doc":  "Read a float custom field from entity, returning fallback if missing or a different kind.",
                                            "line":  808,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_field_bool",
                                            "signature":  "ldtk_field_bool :: proc(entity: ^Ldtk_Entity, name: string, fallback: bool = false) -\u003e bool",
                                            "doc":  "Read a boolean custom field from entity, returning fallback if missing or a different kind.",
                                            "line":  821,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_field_string",
                                            "signature":  "ldtk_field_string :: proc(entity: ^Ldtk_Entity, name: string, fallback: string = \"\") -\u003e string",
                                            "doc":  "Read a string (or enum) custom field from entity, returning fallback if missing.",
                                            "line":  829,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_field_color",
                                            "signature":  "ldtk_field_color :: proc(entity: ^Ldtk_Entity, name: string, fallback: Color = WHITE) -\u003e Color",
                                            "doc":  "Read a Color custom field from entity, returning fallback if missing.",
                                            "line":  837,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_field_point",
                                            "signature":  "ldtk_field_point :: proc(entity: ^Ldtk_Entity, name: string, fallback: [2]i32 =",
                                            "doc":  "Read a grid Point ({cx, cy}) custom field from entity, returning fallback if missing.",
                                            "line":  845,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_cell_matches",
                                            "signature":  "ldtk_cell_matches :: proc(cell_val: i32, match_values: []i32) -\u003e bool",
                                            "doc":  "Internal helper: return whether cell_val matches any value in match_values (or \u003e 0 if match_values is empty).",
                                            "line":  853,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_build_merged_aabbs",
                                            "signature":  "ldtk_build_merged_aabbs :: proc(\n\tlayer: ^Ldtk_Layer,\n\tmatch_values: []i32,\n\tallocator: mem.Allocator,\n\tworld_offset: [2]f32 =",
                                            "doc":  "Build 2D greedy rectangle-merged collision AABBs from layer.int_grid for all cells matching\nmatch_values (or any non-zero cell when match_values is empty). Merging contiguous tile\nruns into minimal rectangles eliminates internal tile-seam snags and shrinks broad-phase counts.",
                                            "line":  868,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "ldtk_append_colliders",
                                            "signature":  "ldtk_append_colliders :: proc(\n\tout: ^[dynamic]Collider,\n\tlayer: ^Ldtk_Layer,\n\tmatch_values: []i32,\n\tcategory: Collision_Mask,\n\tbase_entity_index: u32 = 0xFFFF_0000,\n\tworld_offset: [2]f32 =",
                                            "doc":  "Build greedy rectangle-merged AABBs from layer.int_grid and append them directly as\nactive framework Collider entries into out (ready for Spatial_Grid_Provider or sweeps).\nReturns the number of merged colliders appended.",
                                            "line":  939,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_ldtk_layer",
                                            "signature":  "draw_ldtk_layer :: proc(\n\tdraw: ^Draw,\n\tlayer: ^Ldtk_Layer,\n\torigin: [2]f32 =",
                                            "doc":  "Draw all tiles in one LDtk layer via batched draw_sprite submissions inside an active\nworld or target pass. Returns true immediately if the layer is hidden or has no tiles.",
                                            "line":  961,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "draw_ldtk_level",
                                            "signature":  "draw_ldtk_level :: proc(\n\tdraw: ^Draw,\n\tlevel: ^Ldtk_Level,\n\torigin: [2]f32 =",
                                            "doc":  "Draw all visible tile and auto-layers in level in bottom-to-top order inside an active\nworld or target pass.",
                                            "line":  1003,
                                            "kind":  "proc",
                                            "file":  "ldtk.odin"
                                        }
                                    ],
                        "title":  "LDtk Tilemap Importer",
                        "files":  [
                                      "ldtk.odin"
                                  ],
                        "id":  "ldtk",
                        "desc":  "Zero-dependency LDtk 1.5.x (.ldtk / external .ldtkl) JSON loader with deduplicated tileset textures, batched layer drawing, typed entity custom fields, and greedy rectangle-merged collision AABBs."
                    },
                    {
                        "symbols":  [
                                        {
                                            "body":  "Particle_Shape :: enum {\n\tPoint,  // Spawn at the exact emitter/burst origin.\n\tBox,    // Uniform random point inside a box of size shape_size ({width, height}).\n\tCircle, // Uniform random point inside an ellipse/circle of radii shape_size ({rx, ry}, or {r, r} when ry \u003c= 0).\n\tRing,   // Uniform random point on a ring between inner radius shape_size[1] and outer radius shape_size[0].\n}",
                                            "name":  "Particle_Shape",
                                            "signature":  "Particle_Shape :: enum {",
                                            "doc":  "Emission volume shape used when spawning particles.",
                                            "line":  9,
                                            "kind":  "enum",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "Particle_Space :: enum {\n\tWorld, // Particles stay in world space after spawning (ideal for trails, smoke, sparks, dust).\n\tLocal, // Particles move with their parent emitter (ideal for shields, auras, attached flames).\n}",
                                            "name":  "Particle_Space",
                                            "signature":  "Particle_Space :: enum {",
                                            "doc":  "Coordinate space used to simulate emitted particles.",
                                            "line":  17,
                                            "kind":  "enum",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "Particle_Visual :: enum {\n\tSquare,    // Built-in 1x1 crisp white square (host_white_texture).\n\tCircle,    // Built-in 32x32 anti-aliased disc (host_particle_circle_texture).\n\tSoft_Glow, // Built-in 64x64 smooth radial glow (host_particle_glow_texture).\n}",
                                            "name":  "Particle_Visual",
                                            "signature":  "Particle_Visual :: enum {",
                                            "doc":  "Built-in Host texture shape used when no custom Texture_Handle is bound to an emitter or burst.",
                                            "line":  23,
                                            "kind":  "enum",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "Particle_Config :: struct {\n\tshape:               Particle_Shape,  // Spawn volume (.Point, .Box, .Circle, .Ring).\n\tshape_size:          Vec2,            // Box {w, h}, Circle {rx, ry}, or Ring {outer_r, inner_r}.\n\tspace:               Particle_Space,  // .World or .Local (follows moving emitter).\n\temit_rate:           f32,             // Continuous spawn rate in particles per second.\n\tburst_count:         int,             // Particles spawned on cycle start (when duration \u003e 0 or emit_rate \u003c= 0) and by particles_burst.\n\tduration:            f32,             // Emitter cycle length in seconds (\u003c= 0 emits continuously, or auto-uses lifetime_max for looping bursts).\n\tloop:                bool,            // Restart the emitter cycle automatically when duration elapses.\n\tlifetime_min:        f32,             // Minimum particle lifetime in seconds.\n\tlifetime_max:        f32,             // Maximum particle lifetime in seconds.\n\tspeed_min:           f32,             // Minimum initial speed in world units per second.\n\tspeed_max:           f32,             // Maximum initial speed in world units per second.\n\tangle_min_deg:       f32,             // Minimum launch angle in degrees (Y-up CCW; 0 = +X, 90 = +Y).\n\tangle_max_deg:       f32,             // Maximum launch angle in degrees.\n\tgravity:             Vec2,            // Constant acceleration in world units per second^2 (e.g. {0, -240}).\n\tdrag:                f32,             // Exponential velocity damping rate (\u003e= 0; higher slows faster).\n\trotation_min_deg:    f32,             // Minimum initial sprite rotation in degrees.\n\trotation_max_deg:    f32,             // Maximum initial sprite rotation in degrees.\n\tangular_vel_min_deg: f32,             // Minimum angular velocity in degrees per second.\n\tangular_vel_max_deg: f32,             // Maximum angular velocity in degrees per second.\n\talign_to_velocity:   bool,            // Rotate each particle to face its current velocity vector.\n\tsize_start_min:      f32,             // Minimum starting particle height/diameter in world units.\n\tsize_start_max:      f32,             // Maximum starting particle height/diameter in world units.\n\tsize_end_min:        f32,             // Minimum ending particle height/diameter in world units.\n\tsize_end_max:        f32,             // Maximum ending particle height/diameter in world units.\n\tsize_ease:           Ease,            // Easing curve interpolating size_start -\u003e size_end over lifetime.\n\taspect:              f32,             // Width/height ratio (\u003c= 0 defaults to 1.0; \u003e 1 stretches along X/velocity).\n\tcolor_start:         Color,           // Starting RGBA tint color.\n\tcolor_end:           Color,           // Ending RGBA tint color.\n\tcolor_ease:          Ease,            // Easing curve interpolating color_start -\u003e color_end over lifetime.\n\tvisual:              Particle_Visual, // Built-in shape used when no custom Texture_Handle is bound.\n\tblend:               Blend_Mode,      // Blend mode (.Alpha, .Additive, .Premultiplied_Alpha, .None).\n\tfilter:              Texture_Filter,  // Sampling filter (.Default, .Nearest, .Linear).\n\tframe_rect:          [4]f32,          // Optional {x, y, w, h} base frame in texture pixels; zero uses full sheet grid.\n\tframe_count:         int,             // Number of sprite frames in the strip/grid (\u003c= 1 = single frame).\n\tframe_cols:          int,             // Columns in the sprite grid (\u003c= 0 treats frames as one horizontal row).\n\tframe_fps:           f32,             // Flipbook playback rate in FPS (\u003c= 0 plays one full cycle across lifetime).\n\tanimate_frames:      bool,            // Advance through sprite frames over lifetime (flipbook animation).\n\trandom_start_frame:  bool,            // Pick a random starting frame index in 0 ..\u003c frame_count per particle.\n}",
                                            "name":  "Particle_Config",
                                            "signature":  "Particle_Config :: struct {",
                                            "doc":  "Data-driven particle preset compatible with register_config(), .cfg prefab files, and the F4 inspector.\nAngles are specified in degrees (Y-up counter-clockwise: 0 = right, 90 = up, 180 = left, 270 = down).\nZero-valued configs fall back to sensible defaults via particle_config_normalize.",
                                            "line":  32,
                                            "kind":  "struct",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "Particle_Emitter_Handle :: struct {\n\tindex:      u32,\n\tgeneration: u32,\n}",
                                            "name":  "Particle_Emitter_Handle",
                                            "signature":  "Particle_Emitter_Handle :: struct {",
                                            "doc":  "Generational handle referencing a continuous emitter managed inside a Particle_System.\nA zero-valued Particle_Emitter_Handle{} is always invalid.",
                                            "line":  75,
                                            "kind":  "struct",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "Particle :: struct {\n\tposition:          Vec2,\n\tprev_position:     Vec2,\n\tvelocity:          Vec2,\n\tgravity:           Vec2,\n\tdrag:              f32,\n\tage:               f32,\n\tlifetime:          f32,\n\tsize_start:        f32,\n\tsize_end:          f32,\n\taspect:            f32,\n\tsize_ease:         Ease,\n\trotation:          f32,\n\tprev_rotation:     f32,\n\tangular_vel:       f32,\n\talign_to_velocity: bool,\n\tcolor_start:       Color,\n\tcolor_end:         Color,\n\tcolor_ease:        Ease,\n\ttexture:           Texture_Handle,\n\tvisual:            Particle_Visual,\n\tblend:             Blend_Mode,\n\tfilter:            Texture_Filter,\n\tframe_rect:        [4]f32,\n\tframe_count:       i16,\n\tframe_cols:        i16,\n\tstart_frame:       i16,\n\tframe_fps:         f32,\n\tanimate_frames:    bool,\n\tlocal_emitter_id:  u32, // 0 = World space; non-zero = tracks matching Particle_Emitter.local_id.\n}",
                                            "name":  "Particle",
                                            "signature":  "Particle :: struct {",
                                            "doc":  "One live simulated particle stored densely inside Particle_System.",
                                            "line":  81,
                                            "kind":  "struct",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "Particle_Emitter :: struct {\n\tconfig:        Particle_Config,\n\ttexture:       Texture_Handle,\n\tposition:      Vec2,\n\tprev_position: Vec2,\n\temit_accum:    f32,\n\telapsed:       f32,\n\tlocal_id:      u32,\n\tgeneration:    u32,\n\tcycle_started: bool,\n\tactive:        bool,\n\talive:         bool,\n}",
                                            "name":  "Particle_Emitter",
                                            "signature":  "Particle_Emitter :: struct {",
                                            "doc":  "One managed continuous emitter stored inside Particle_System.",
                                            "line":  114,
                                            "kind":  "struct",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "Particle_System :: struct {\n\tallocator:         mem.Allocator,\n\tparticles:         []Particle,\n\tcount:             int,\n\temitters:          [dynamic]Particle_Emitter,\n\temitter_free_list: [dynamic]u32,\n\tnext_local_id:     u32,\n\trng_state:         u64,\n}",
                                            "name":  "Particle_System",
                                            "signature":  "Particle_System :: struct {",
                                            "doc":  "Fixed-capacity, zero-hot-path-allocation 2D particle simulation and batching pool.\nCreate with particles_init (e.g. on host_allocators(host).world_allocator) and release with particles_destroy.",
                                            "line":  130,
                                            "kind":  "struct",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particle_config_default",
                                            "signature":  "particle_config_default :: proc() -\u003e Particle_Config",
                                            "doc":  "Return a ready-to-use default Particle_Config (upward soft-glow burst fading to transparent).",
                                            "line":  141,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "register_particle_config",
                                            "signature":  "register_particle_config :: proc(\n\thost: ^Host,\n\tpath: string,\n\tdefaults: Particle_Config =",
                                            "doc":  "Register a hot-reloadable Particle_Config prefab stored in a .cfg file on host,\nattaching standard numeric bounds so the F4 inspector and manual edits stay valid.\nReturns the typed Config_Handle(Particle_Config) and whether registration succeeded.",
                                            "line":  187,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_init",
                                            "signature":  "particles_init :: proc(\n\tps: ^Particle_System,\n\tallocator: mem.Allocator,\n\tmax_particles: int = 1024,\n\tseed: u64 = 0x9E37_79B9_7F4A_7C15,\n)",
                                            "doc":  "Initialize a Particle_System with capacity max_particles using allocator and optional PRNG seed.\nPre-allocates particle storage once so update, burst, and draw never allocate on the heap.",
                                            "line":  240,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_destroy",
                                            "signature":  "particles_destroy :: proc(ps: ^Particle_System)",
                                            "doc":  "Release all memory owned by ps. Safe to call on a zeroed or arena-backed Particle_System.",
                                            "line":  258,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_clear",
                                            "signature":  "particles_clear :: proc(ps: ^Particle_System)",
                                            "doc":  "Clear all active particles in ps without destroying registered continuous emitters.",
                                            "line":  271,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_count",
                                            "signature":  "particles_count :: proc(ps: ^Particle_System) -\u003e int",
                                            "doc":  "Return the number of currently active particles in ps.",
                                            "line":  278,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_capacity",
                                            "signature":  "particles_capacity :: proc(ps: ^Particle_System) -\u003e int",
                                            "doc":  "Return the maximum particle capacity of ps.",
                                            "line":  283,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_next_u64",
                                            "signature":  "particles_next_u64 :: #force_inline proc \"contextless\" (ps: ^Particle_System) -\u003e u64",
                                            "doc":  "Internal fast xorshift64* PRNG returning a uniform u64.",
                                            "line":  288,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_rand01",
                                            "signature":  "particles_rand01 :: #force_inline proc \"contextless\" (ps: ^Particle_System) -\u003e f32",
                                            "doc":  "Internal PRNG helper returning a uniform f32 in [0, 1).",
                                            "line":  301,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_rand_range",
                                            "signature":  "particles_rand_range :: #force_inline proc \"contextless\" (ps: ^Particle_System, a, b: f32) -\u003e f32",
                                            "doc":  "Internal PRNG helper returning a uniform f32 in [lo, hi] (handles inverted lo \u003e hi cleanly).",
                                            "line":  307,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_sample_shape",
                                            "signature":  "particles_sample_shape :: proc(ps: ^Particle_System, shape: Particle_Shape, shape_size: Vec2) -\u003e Vec2",
                                            "doc":  "Internal helper: sample a local spawn offset according to shape and shape_size.",
                                            "line":  317,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_spawn_one",
                                            "signature":  "particles_spawn_one :: proc(\n\tps: ^Particle_System,\n\torigin: Vec2,\n\tcfg: Particle_Config,\n\ttexture: Texture_Handle,\n\tlocal_emitter_id: u32,\n) -\u003e bool",
                                            "doc":  "Internal helper: spawn one particle into ps at origin using cfg, optional texture, and optional local_id.\nWhen ps is full, returns false without allocating.",
                                            "line":  344,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_burst",
                                            "signature":  "particles_burst :: proc(\n\tps: ^Particle_System,\n\tposition: Vec2,\n\tcfg: Particle_Config,\n\tcount: int = 0,\n\ttexture: Texture_Handle =",
                                            "doc":  "Spawn a one-shot burst of particles at position using cfg and optional custom texture.\nIf count \u003c= 0, uses cfg.burst_count (defaulting to 16 if both are \u003c= 0).\nReturns the number of particles actually spawned (capped by remaining pool capacity).",
                                            "line":  433,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_resolve_emitter",
                                            "signature":  "particles_resolve_emitter :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle) -\u003e ^Particle_Emitter",
                                            "doc":  "Resolve handle to a live Particle_Emitter inside ps, or nil if invalid or removed.",
                                            "line":  458,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_emitter_valid",
                                            "signature":  "particles_emitter_valid :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle) -\u003e bool",
                                            "doc":  "Return whether handle refers to a live emitter in ps.",
                                            "line":  470,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_add_emitter",
                                            "signature":  "particles_add_emitter :: proc(\n\tps: ^Particle_System,\n\tposition: Vec2,\n\tcfg: Particle_Config,\n\ttexture: Texture_Handle =",
                                            "doc":  "Add a continuous particle emitter to ps at position using cfg and optional custom texture.\nWhen cfg.space == .Local, particles spawned by this emitter automatically move with it whenever\nparticles_set_emitter_pos is called. Returns a generational Particle_Emitter_Handle.",
                                            "line":  477,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_remove_emitter",
                                            "signature":  "particles_remove_emitter :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle) -\u003e bool",
                                            "doc":  "Remove an emitter from ps. Particles already spawned by it finish out their remaining lifetime.",
                                            "line":  529,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_set_emitter_pos",
                                            "signature":  "particles_set_emitter_pos :: proc(\n\tps: ^Particle_System,\n\thandle: Particle_Emitter_Handle,\n\tposition: Vec2,\n\tteleport: bool = false,\n)",
                                            "doc":  "Update a continuous emitter\u0027s position. If teleport is true, resets prev_position so\nlocal-space particles and fast-motion trail sub-stepping do not bridge the jump.",
                                            "line":  546,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_set_emitter_config",
                                            "signature":  "particles_set_emitter_config :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle, cfg: Particle_Config)",
                                            "doc":  "Replace a continuous emitter\u0027s Particle_Config (ideal for live-reloading .cfg presets).\nIf loop is enabled on a finished emitter, resumes it automatically.",
                                            "line":  564,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_restart_emitter",
                                            "signature":  "particles_restart_emitter :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle)",
                                            "doc":  "Restart an emitter from t = 0 (firing its opening cycle burst if configured) and mark it active.",
                                            "line":  580,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_set_emitter_texture",
                                            "signature":  "particles_set_emitter_texture :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle, texture: Texture_Handle)",
                                            "doc":  "Bind or clear a custom Texture_Handle on a continuous emitter (zero handle uses cfg.visual).",
                                            "line":  592,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_set_emitter_active",
                                            "signature":  "particles_set_emitter_active :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle, active: bool)",
                                            "doc":  "Enable or pause emission on a continuous emitter (resetting elapsed time when reactivated after expiry).",
                                            "line":  600,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_emitter_burst",
                                            "signature":  "particles_emitter_burst :: proc(ps: ^Particle_System, handle: Particle_Emitter_Handle, count: int = 0) -\u003e int",
                                            "doc":  "Fire an immediate burst from an existing emitter using its current position, config, and texture.\nWhen em.config.space == .Local, burst particles also track the emitter as it moves.",
                                            "line":  615,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_update",
                                            "signature":  "particles_update :: proc(ps: ^Particle_System, dt: f32)",
                                            "doc":  "Advance all active particles and continuous emitters in ps by dt seconds.\nHandles prev_position capture for draw interpolation, gravity/drag integration, local-space\nemitter motion tracking, sub-stepped emission along fast-moving emitter paths, and swap-remove cleanup.",
                                            "line":  638,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particle_resolve_texture",
                                            "signature":  "particle_resolve_texture :: proc(store: ^Texture_Store, p: ^Particle) -\u003e Texture_Handle",
                                            "doc":  "Internal helper: resolve a particle\u0027s active Texture_Handle (custom or built-in shape).",
                                            "line":  770,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particle_compute_uvs",
                                            "signature":  "particle_compute_uvs :: proc(\n\tp: ^Particle,\n\tslot: ^Texture_Slot,\n\tt: f32,\n) -\u003e (\n\tu0, v0, u1, v1: f32,\n)",
                                            "doc":  "Internal helper: compute UV rect for particle p on texture slot at normalized lifetime progress t.",
                                            "line":  786,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        },
                                        {
                                            "body":  "",
                                            "name":  "particles_draw",
                                            "signature":  "particles_draw :: proc(draw: ^Draw, ps: ^Particle_System, alpha: f32 = 1) -\u003e bool",
                                            "doc":  "Draw all active particles in ps inside the active render pass (World, Screen, or Target).\nGroups particles by (texture, blend, filter) into temp vertex buffers and submits one batched\nGPU draw call per unique material state. Pass frame.alpha (0..1) for smooth sub-tick interpolation.",
                                            "line":  866,
                                            "kind":  "proc",
                                            "file":  "particles.odin"
                                        }
                                    ],
                        "title":  "2D Particle System",
                        "files":  [
                                      "particles.odin"
                                  ],
                        "id":  "particles",
                        "desc":  "Fixed-capacity batched Particle_System, World \u0026 Local space continuous emitters, one-shot bursts, built-in Square/Circle/Soft_Glow visuals, flipbook/random-frame sprites, and .cfg prefabs."
                    }
                ],
    "generatedAt":  "2026-12-04 22:29 UTC",
    "totalSymbols":  1015
};

