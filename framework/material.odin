package framework

import "core:fmt"
import "core:mem"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

DEFAULT_SHADER_POLL_NS :: u64(50_000_000)      // 50 ms filesystem poll interval.
DEFAULT_SHADER_DEBOUNCE_NS :: u64(75_000_000)  // 75 ms save debounce window.
MAX_SHARING_LOCK_RETRIES :: 12

// Generational handle referencing a compiled fragment shader owned by Host.
// Zero-valued Shader_Handle{} is invalid.
Shader_Handle :: struct {
	index:      u32,
	generation: u32,
}

// Generational handle referencing a Material instance owned by Host.
// Zero-valued Material_Handle{} selects SDL's default sprite rendering path.
Material_Handle :: struct {
	index:      u32,
	generation: u32,
}

// Texture coordinate wrapping mode for additional material textures (t1+ / s1+).
Address_Mode :: enum {
	Clamp,
	Repeat,
}

// Binding specification for an additional material texture (t1+ / s1+ in space2).
Material_Texture_Binding :: struct {
	texture: Texture_Handle,
	filter:  Texture_Filter, // .Default inherits the host's default texture filter.
	address: Address_Mode,   // Defaults to .Clamp.
}

// Creation descriptor for a fragment shader.
// Supply precompiled dxil_bytes or dxil_path for release builds, and/or source_path
// for HLSL compilation and live development reload.
Shader_Desc :: struct {
	name:           string,  // Human-readable name for diagnostics.
	source_path:    string,  // Optional HLSL source path for DXC compile and hot reload.
	dxil_path:      string,  // Optional precompiled .dxil file path.
	dxil_bytes:     []u8,    // Optional precompiled DXIL binary bytes in memory.
	entrypoint:     string,  // Defaults to "main".
	uniform_type:   typeid,  // Optional Odin struct matching cbuffer b0,space3 (nil = no uniforms).
	extra_textures: int,     // Number of additional textures bound at t1..tN,space2 (0..4).
	watch:          bool,    // Enable live file watching when source_path is set.
}

Shader_Info :: struct {
	revision:            u32,
	num_samplers:        u32,
	num_uniform_buffers: u32,
	extra_textures:      int,
	uniform_size:        u32,
	watching:            bool,
	compiling:           bool,
}

// Creation descriptor for a Material instance backed by a compiled Shader_Handle.
Material_Desc :: struct {
	shader:          Shader_Handle,
	primary_texture: Texture_Handle,             // Optional fixed atlas; validated against Sprite_Region.texture.
	extra_textures:  []Material_Texture_Binding, // Bound to t1..tN / s1..sN in space2.
}

Shader_Slot :: struct {
	sdl_shader:           ^sdl.GPUShader,
	name:                 string,
	source_path:          string,
	entrypoint:           string,
	layout:               Uniform_Layout,
	extra_textures:       int,
	num_samplers:         u32,
	num_uniform_buffers:  u32,
	watch:                bool,
	dependencies:         [dynamic]Tracked_File,
	dirty:                bool,
	dirty_since_ns:       u64,
	retry_count:          int,
	compiling:            bool,
	latest_requested_seq: u64,
	installed_seq:        u64,
	last_error:           string,
	generation:           u32,
	revision:             u32,
	alive:                bool,
}

Material_Slot :: struct {
	shader:              Shader_Handle,
	primary_texture:     Texture_Handle,
	extra_count:         int,
	extra_textures:      [MAX_MATERIAL_EXTRA_TEXTURES]Material_Texture_Binding,
	extra_revisions:     [MAX_MATERIAL_EXTRA_TEXTURES]u32,
	uniform_bytes:       [MAX_UNIFORM_BYTES]u8,
	uniform_size:        u32,
	uniform_dirty:       bool,
	sdl_render_state:    ^sdl.GPURenderState,
	generation:          u32,
	revision:            u32,
	alive:               bool,
}

Material_Store :: struct {
	allocator:       mem.Allocator,
	device:          ^sdl.GPUDevice,
	renderer:        ^sdl.Renderer,
	samplers:        [Filter_Mode][Address_Mode]^sdl.GPUSampler,
	shaders:         [dynamic]Shader_Slot,
	shader_free:     [dynamic]u32,
	materials:       [dynamic]Material_Slot,
	material_free:   [dynamic]u32,
	retired_shaders: [dynamic]^sdl.GPUShader, // Keeps reloaded shader pointers unique until shutdown to avoid SDL3 GPU renderer PSO-cache pointer aliasing.
	worker:          Shader_Worker,
	dxc_override:    string,
	debounce_ns:     u64,
	poll_interval:   u64,
	last_poll_ns:    u64,
	sync_compile_id: u64,
}

// Return whether handle carries a non-zero generation.
shader_handle_valid :: proc(handle: Shader_Handle) -> bool {
	return handle.generation != 0
}

// Return whether handle carries a non-zero generation.
material_handle_valid :: proc(handle: Material_Handle) -> bool {
	return handle.generation != 0
}

// Initialize store using device, renderer, and allocator. Call material_store_destroy
// on shutdown before destroying textures or closing the platform.
material_store_init :: proc(
	store: ^Material_Store,
	device: ^sdl.GPUDevice,
	renderer: ^sdl.Renderer,
	debounce_ms: int,
	allocator: mem.Allocator,
) {
	store.allocator = allocator
	store.device = device
	store.renderer = renderer
	store.shaders.allocator = allocator
	store.shader_free.allocator = allocator
	store.materials.allocator = allocator
	store.material_free.allocator = allocator
	store.retired_shaders.allocator = allocator
	store.debounce_ns = u64(debounce_ms) * 1_000_000 if debounce_ms > 0 else DEFAULT_SHADER_DEBOUNCE_NS
	store.poll_interval = min(DEFAULT_SHADER_POLL_NS, store.debounce_ns)
	when LIVE_RELOAD_ENABLED {
		shader_worker_init(&store.worker)
	}
}

// Stop and join async compiler jobs, then release all materials, shaders, and GPU
// samplers owned by store. In debug builds, reports any unreleased user resources.
material_store_destroy :: proc(store: ^Material_Store) {
	// Finish or cancel background compile jobs strictly before tearing down GPU objects.
	when LIVE_RELOAD_ENABLED {
		shader_worker_destroy(&store.worker)
	}

	when ODIN_DEBUG {
		leaked_materials := 0
		for mat in store.materials {
			if mat.alive {
				leaked_materials += 1
			}
		}
		if leaked_materials > 0 {
			fmt.eprintf("Material_Store shutdown cleaned up %d unreleased material(s).\n", leaked_materials)
		}

		leaked_shaders := 0
		for sh in store.shaders {
			if sh.alive {
				leaked_shaders += 1
			}
		}
		if leaked_shaders > 0 {
			fmt.eprintf("Material_Store shutdown cleaned up %d unreleased shader(s).\n", leaked_shaders)
		}
	}

	for &mat in store.materials {
		if mat.sdl_render_state != nil {
			sdl.DestroyGPURenderState(mat.sdl_render_state)
			mat.sdl_render_state = nil
		}
		mat.alive = false
	}

	for &sh in store.shaders {
		shader_slot_release_resources(&sh, store.device, store.allocator)
	}

	for retired in store.retired_shaders {
		if retired != nil {
			sdl.ReleaseGPUShader(store.device, retired)
		}
	}
	delete(store.retired_shaders)

	for f in Filter_Mode {
		for a in Address_Mode {
			if store.samplers[f][a] != nil {
				sdl.ReleaseGPUSampler(store.device, store.samplers[f][a])
				store.samplers[f][a] = nil
			}
		}
	}

	delete(store.dxc_override, store.allocator)
	delete(store.material_free)
	delete(store.materials)
	delete(store.shader_free)
	delete(store.shaders)
	store^ = {}
}

// Release all CPU and GPU resources owned by one Shader_Slot.
shader_slot_release_resources :: proc(
	slot: ^Shader_Slot,
	device: ^sdl.GPUDevice,
	allocator: mem.Allocator,
) {
	if slot.sdl_shader != nil {
		sdl.ReleaseGPUShader(device, slot.sdl_shader)
		slot.sdl_shader = nil
	}
	delete(slot.name, allocator)
	delete(slot.source_path, allocator)
	delete(slot.entrypoint, allocator)
	delete(slot.last_error, allocator)
	uniform_layout_destroy(&slot.layout)
	tracked_files_destroy(&slot.dependencies, allocator)
	slot.name = ""
	slot.source_path = ""
	slot.entrypoint = ""
	slot.last_error = ""
	slot.alive = false
}

// Resolve handle to a live Shader_Slot, or nil if invalid or destroyed.
shader_store_resolve :: proc(store: ^Material_Store, handle: Shader_Handle) -> ^Shader_Slot {
	if handle.generation == 0 || int(handle.index) >= len(store.shaders) {
		return nil
	}

	slot := &store.shaders[handle.index]
	if !slot.alive || slot.generation != handle.generation {
		return nil
	}

	return slot
}

// Resolve handle to a live Material_Slot, or nil if invalid or destroyed.
material_store_resolve :: proc(store: ^Material_Store, handle: Material_Handle) -> ^Material_Slot {
	if handle.generation == 0 || int(handle.index) >= len(store.materials) {
		return nil
	}

	slot := &store.materials[handle.index]
	if !slot.alive || slot.generation != handle.generation {
		return nil
	}

	return slot
}

// Return or lazily create a cached SDL GPU sampler for filter and address mode.
material_store_sampler :: proc(
	store: ^Material_Store,
	filter: Filter_Mode,
	address: Address_Mode,
) -> ^sdl.GPUSampler {
	if existing := store.samplers[filter][address]; existing != nil {
		return existing
	}

	gpu_filter: sdl.GPUFilter = .NEAREST if filter == .Nearest else .LINEAR
	gpu_addr: sdl.GPUSamplerAddressMode = .REPEAT if address == .Repeat else .CLAMP_TO_EDGE
	info := sdl.GPUSamplerCreateInfo {
		min_filter     = gpu_filter,
		mag_filter     = gpu_filter,
		mipmap_mode    = .NEAREST,
		address_mode_u = gpu_addr,
		address_mode_v = gpu_addr,
		address_mode_w = gpu_addr,
	}

	sampler := sdl.CreateGPUSampler(store.device, info)
	if sampler == nil {
		sdl_check(false, "Create GPU material sampler")
		return nil
	}

	store.samplers[filter][address] = sampler
	return sampler
}

// Resolve the underlying SDL_GPUTexture pointer from a live Texture_Handle.
texture_handle_gpu_texture :: proc(
	textures: ^Texture_Store,
	handle: Texture_Handle,
) -> (
	gpu_tex: ^sdl.GPUTexture,
	revision: u32,
	ok: bool,
) {
	slot := texture_store_resolve(textures, handle)
	if slot == nil || slot.sdl_texture == nil {
		return nil, 0, false
	}

	props := sdl.GetTextureProperties(slot.sdl_texture)
	ptr := sdl.GetPointerProperty(props, sdl.PROP_TEXTURE_GPU_TEXTURE_POINTER, nil)
	if ptr == nil {
		return nil, 0, false
	}

	return (^sdl.GPUTexture)(ptr), slot.revision, true
}

// Build a candidate SDL_GPURenderState for mat bound to gpu_shader and upload mat's
// cached uniform buffer. Does not mutate mat on failure.
material_build_sdl_state :: proc(
	store: ^Material_Store,
	textures: ^Texture_Store,
	gpu_shader: ^sdl.GPUShader,
	shader_slot: ^Shader_Slot,
	extra_bindings: []Material_Texture_Binding,
	uniform_bytes: []u8,
) -> (
	state: ^sdl.GPURenderState,
	revisions: [MAX_MATERIAL_EXTRA_TEXTURES]u32,
	ok: bool,
) {
	if len(extra_bindings) != shader_slot.extra_textures {
		fmt.eprintf(
			"Material for shader '%s' supplied %d extra texture(s), but shader expects %d.\n",
			shader_slot.name,
			len(extra_bindings),
			shader_slot.extra_textures,
		)
		return nil, {}, false
	}

	sdl_bindings: [MAX_MATERIAL_EXTRA_TEXTURES]sdl.GPUTextureSamplerBinding
	for binding, i in extra_bindings {
		gpu_tex, rev, tex_ok := texture_handle_gpu_texture(textures, binding.texture)
		if !tex_ok {
			fmt.eprintf(
				"Material extra texture slot %d for shader '%s' is invalid or has no GPU texture.\n",
				i + 1,
				shader_slot.name,
			)
			return nil, {}, false
		}

		resolved_filter := textures.default_filter
		switch binding.filter {
		case .Nearest:
			resolved_filter = .Nearest
		case .Linear:
			resolved_filter = .Linear
		case .Default:
		}

		sampler := material_store_sampler(store, resolved_filter, binding.address)
		if sampler == nil {
			return nil, {}, false
		}

		sdl_bindings[i] = {texture = gpu_tex, sampler = sampler}
		revisions[i] = rev
	}

	create_info := sdl.GPURenderStateCreateInfo {
		fragment_shader      = gpu_shader,
		num_sampler_bindings = i32(len(extra_bindings)),
		sampler_bindings     = &sdl_bindings[0] if len(extra_bindings) > 0 else nil,
	}

	state = sdl.CreateGPURenderState(store.renderer, create_info)
	if state == nil {
		sdl_check(false, "Create GPU material render state")
		return nil, {}, false
	}

	if shader_slot.num_uniform_buffers > 0 && len(uniform_bytes) > 0 {
		if !sdl_check(
			sdl.SetGPURenderStateFragmentUniforms(
				state,
				0,
				raw_data(uniform_bytes),
				u32(len(uniform_bytes)),
			),
			"Initialize material uniforms",
		) {
			sdl.DestroyGPURenderState(state)
			return nil, {}, false
		}
	}

	return state, revisions, true
}

// Replace slot.last_error cleanly on store.allocator.
shader_set_error :: proc(store: ^Material_Store, slot: ^Shader_Slot, msg: string) {
	delete(slot.last_error, store.allocator)
	slot.last_error = strings.clone(msg, store.allocator) if len(msg) > 0 else ""
}

// Replace slot.dependencies from a worker-owned dependency list.
shader_update_dependencies :: proc(
	store: ^Material_Store,
	slot: ^Shader_Slot,
	worker_deps: []Tracked_File,
) {
	tracked_files_destroy(&slot.dependencies, store.allocator)
	slot.dependencies.allocator = store.allocator
	for dep in worker_deps {
		append(
			&slot.dependencies,
			Tracked_File{
				path  = strings.clone(dep.path, store.allocator),
				stamp = dep.stamp,
			},
		)
	}
}

// Set an optional explicit dxc.exe path override on host (pass "" to restore default
// MONODIN_DXC / Windows SDK discovery). Useful for diagnostics and testing.
set_shader_compiler_path :: proc(host: ^Host, dxc_path: string) {
	delete(host.materials.dxc_override, host.materials.allocator)
	host.materials.dxc_override = strings.clone(dxc_path, host.materials.allocator) if len(dxc_path) > 0 else ""
}

// Create a fragment shader on host from precompiled DXIL and/or an HLSL source file.
// Validates desc.uniform_type against HLSL 16-byte cbuffer packing rules immediately
// and validates compiled HLSL reflection against SDL's binding contract.
// Release the returned handle with destroy_shader.
create_shader :: proc(host: ^Host, desc: Shader_Desc) -> (Shader_Handle, bool) {
	store := &host.materials
	if desc.extra_textures < 0 || desc.extra_textures > MAX_MATERIAL_EXTRA_TEXTURES {
		fmt.eprintf(
			"Shader '%s' extra_textures (%d) must be in 0..%d.\n",
			desc.name,
			desc.extra_textures,
			MAX_MATERIAL_EXTRA_TEXTURES,
		)
		return {}, false
	}

	if len(desc.dxil_bytes) == 0 && len(desc.dxil_path) == 0 && len(desc.source_path) == 0 {
		fmt.eprintf("Shader '%s' must provide dxil_bytes, dxil_path, or source_path.\n", desc.name)
		return {}, false
	}

	layout, layout_err, layout_ok := validate_uniform_struct(desc.uniform_type, store.allocator)
	if !layout_ok {
		fmt.eprintf("Shader '%s' uniform layout error: %s\n", desc.name, layout_err)
		delete(layout_err, store.allocator)
		return {}, false
	}

	entrypoint := desc.entrypoint if len(desc.entrypoint) > 0 else "main"
	name := desc.name if len(desc.name) > 0 else (desc.source_path if len(desc.source_path) > 0 else desc.dxil_path)

	dxil_owned := false
	dxil_code: []u8
	defer if dxil_owned {
		delete(dxil_code, context.temp_allocator)
	}

	deps: [dynamic]Tracked_File
	deps.allocator = store.allocator
	defer if len(deps) > 0 {
		tracked_files_destroy(&deps, store.allocator)
	}

	// Choose precompiled DXIL when explicitly provided and present; otherwise compile HLSL via hidden DXC.
	loaded_precompiled := false
	if len(desc.dxil_bytes) > 0 {
		dxil_code = desc.dxil_bytes
		loaded_precompiled = true
	} else if len(desc.dxil_path) > 0 && os.is_file(desc.dxil_path) {
		bytes, _, read_ok := read_file_tolerant(desc.dxil_path, context.temp_allocator)
		if !read_ok || len(bytes) == 0 {
			fmt.eprintf("Shader '%s': failed to read precompiled DXIL '%s'.\n", name, desc.dxil_path)
			uniform_layout_destroy(&layout)
			return {}, false
		}
		dxil_code = bytes
		dxil_owned = true
		loaded_precompiled = true
	}

	if loaded_precompiled {
		when LIVE_RELOAD_ENABLED {
			if len(desc.source_path) > 0 && desc.watch {
				scanned, _, scanned_ok := scan_hlsl_dependencies(desc.source_path, store.allocator)
				if scanned_ok {
					deps = scanned
				}
			}
		}
	} else {
		dxc_path, dxc_err, dxc_ok := resolve_dxc_path(store.dxc_override, context.temp_allocator)
		if !dxc_ok {
			fmt.eprintf("Shader '%s': %s\n", name, dxc_err)
			uniform_layout_destroy(&layout)
			return {}, false
		}

		when LIVE_RELOAD_ENABLED {
			if desc.watch {
				scanned, _, scanned_ok := scan_hlsl_dependencies(desc.source_path, store.allocator)
				if scanned_ok {
					deps = scanned
				}
			}
		}

		store.sync_compile_id += 1
		compiled := compile_hlsl_hidden(
			dxc_path,
			desc.source_path,
			entrypoint,
			store.sync_compile_id,
			context.temp_allocator,
		)
		if !compiled.ok {
			fmt.eprintf("Shader '%s' compilation failed:\n%s\n", name, compiled.diagnostic)
			uniform_layout_destroy(&layout)
			return {}, false
		}

		refl, parse_err, parse_ok := parse_dxil_disassembly(compiled.asm_text, context.temp_allocator)
		defer shader_reflection_destroy(&refl)
		if !parse_ok {
			fmt.eprintf("Shader '%s' reflection parse failed: %s\n", name, parse_err)
			uniform_layout_destroy(&layout)
			return {}, false
		}

		val_err, val_ok := validate_shader_reflection(&refl, &layout, desc.extra_textures, context.temp_allocator)
		if !val_ok {
			fmt.eprintf("Shader '%s' interface validation failed: %s\n", name, val_err)
			uniform_layout_destroy(&layout)
			return {}, false
		}

		dxil_code = compiled.dxil
	}

	// Reserve the shader contract's full sampler/uniform slots so live edits that
	// temporarily leave a uniform or extra texture unused under -O3 stay bind-compatible.
	num_samplers := u32(1 + desc.extra_textures)
	num_uniform_buffers := u32(1 if layout.type_id != nil else 0)

	entry_cstr := fmt.ctprintf("%s", entrypoint)
	gpu_shader := sdl.CreateGPUShader(
		store.device,
		{
			code_size           = uint(len(dxil_code)),
			code                = raw_data(dxil_code),
			entrypoint          = entry_cstr,
			format              = {.DXIL},
			stage               = .FRAGMENT,
			num_samplers        = num_samplers,
			num_uniform_buffers = num_uniform_buffers,
		},
	)
	if gpu_shader == nil {
		sdl_check(false, fmt.tprintf("Create fragment shader '%s'", name))
		uniform_layout_destroy(&layout)
		return {}, false
	}

	index: u32
	gen: u32 = 1
	if len(store.shader_free) > 0 {
		index = pop(&store.shader_free)
		gen = store.shaders[index].generation
		if gen == 0 {
			gen = 1
		}
		store.shaders[index] = {}
	} else {
		index = u32(len(store.shaders))
		append(&store.shaders, Shader_Slot{})
	}

	slot := &store.shaders[index]
	slot^ = {
		sdl_shader          = gpu_shader,
		name                = strings.clone(name, store.allocator),
		source_path         = strings.clone(desc.source_path, store.allocator) if len(desc.source_path) > 0 else "",
		entrypoint          = strings.clone(entrypoint, store.allocator),
		layout              = layout,
		extra_textures      = desc.extra_textures,
		num_samplers        = num_samplers,
		num_uniform_buffers = num_uniform_buffers,
		watch               = (desc.watch && len(desc.source_path) > 0) when LIVE_RELOAD_ENABLED else false,
		dependencies        = deps,
		generation          = gen,
		revision            = 1,
		alive               = true,
	}
	deps = {} // Ownership transferred to slot.

	return {index = index, generation = gen}, true
}

// Destroy a compiled shader and invalidate its handle.
// Fails if any live Material still references this shader or if draw is active.
destroy_shader :: proc(host: ^Host, handle: Shader_Handle) -> bool {
	if host.draw_active {
		fmt.eprintln("Cannot destroy a shader while draw is active.")
		return false
	}

	store := &host.materials
	slot := shader_store_resolve(store, handle)
	if slot == nil {
		return false
	}

	for mat in store.materials {
		if mat.alive && mat.shader == handle {
			fmt.eprintf("Cannot destroy shader '%s' while a live material references it.\n", slot.name)
			return false
		}
	}

	shader_slot_release_resources(slot, store.device, store.allocator)
	slot.generation += 1
	if slot.generation == 0 {
		slot.generation = 1
	}
	append(&store.shader_free, handle.index)
	return true
}

// Query live metadata for a shader handle. Second result is false if stale/invalid.
shader_info :: proc(host: ^Host, handle: Shader_Handle) -> (Shader_Info, bool) {
	slot := shader_store_resolve(&host.materials, handle)
	if slot == nil {
		return {}, false
	}

	return {
		revision            = slot.revision,
		num_samplers        = slot.num_samplers,
		num_uniform_buffers = slot.num_uniform_buffers,
		extra_textures      = slot.extra_textures,
		uniform_size        = u32(slot.layout.padded_size),
		watching            = slot.watch,
		compiling           = slot.compiling,
	}, true
}

// Return the most recent reload or compilation diagnostic recorded for handle,
// or an empty string when the shader is healthy. Borrowed from Host until next reload.
shader_last_error :: proc(host: ^Host, handle: Shader_Handle) -> string {
	slot := shader_store_resolve(&host.materials, handle)
	if slot == nil {
		return ""
	}

	return slot.last_error
}

// Return the number of live shaders that currently have a recorded reload error.
host_shader_reload_errors :: proc(host: ^Host) -> int {
	count := 0
	for sh in host.materials.shaders {
		if sh.alive && len(sh.last_error) > 0 {
			count += 1
		}
	}
	return count
}

// Queue an immediate asynchronous recompile of a source-backed shader without waiting
// for the file watcher debounce window. Returns false if handle has no source_path
// or DXC/dxil.dll validation fails.
reload_shader_now :: proc(host: ^Host, handle: Shader_Handle) -> bool {
	when !LIVE_RELOAD_ENABLED {
		_ = host
		_ = handle
		return false
	} else {
		store := &host.materials
		slot := shader_store_resolve(store, handle)
		if slot == nil || len(slot.source_path) == 0 {
			return false
		}

		return dispatch_shader_compile(store, handle, slot)
	}
}

// Dispatch one async compile job for slot, updating latest_requested_seq so older
// in-flight compiles are automatically superseded.
dispatch_shader_compile :: proc(
	store: ^Material_Store,
	handle: Shader_Handle,
	slot: ^Shader_Slot,
) -> bool {
	dxc_path, dxc_err, dxc_ok := resolve_dxc_path(store.dxc_override, context.temp_allocator)
	if !dxc_ok {
		shader_set_error(store, slot, dxc_err)
		fmt.eprintf("Shader '%s' reload error: %s\n", slot.name, dxc_err)
		slot.dirty = false
		slot.compiling = false
		return false
	}

	slot.latest_requested_seq += 1
	slot.dirty = false
	slot.compiling = true

	if !shader_worker_enqueue(
		&store.worker,
		handle,
		slot.latest_requested_seq,
		dxc_path,
		slot.source_path,
		slot.entrypoint,
		slot.extra_textures,
		&slot.layout,
	) {
		slot.compiling = false
		shader_set_error(store, slot, "Failed to start background shader compiler thread.")
		return false
	}

	return true
}

// Create a cached Material instance on host referencing desc.shader and optional
// additional textures (t1+ / s1+ in space2). Release with destroy_material.
create_material :: proc(host: ^Host, desc: Material_Desc) -> (Material_Handle, bool) {
	store := &host.materials
	shader_slot := shader_store_resolve(store, desc.shader)
	if shader_slot == nil {
		fmt.eprintln("create_material called with an invalid or destroyed Shader_Handle.")
		return {}, false
	}

	if texture_handle_valid(desc.primary_texture) &&
	   texture_store_resolve(&host.textures, desc.primary_texture) == nil {
		fmt.eprintln("create_material primary_texture is invalid or destroyed.")
		return {}, false
	}

	uniform_size := u32(shader_slot.layout.padded_size)
	zero_uniforms: [MAX_UNIFORM_BYTES]u8
	sdl_state, revisions, build_ok := material_build_sdl_state(
		store,
		&host.textures,
		shader_slot.sdl_shader,
		shader_slot,
		desc.extra_textures,
		zero_uniforms[:uniform_size],
	)
	if !build_ok {
		return {}, false
	}

	index: u32
	gen: u32 = 1
	if len(store.material_free) > 0 {
		index = pop(&store.material_free)
		gen = store.materials[index].generation
		if gen == 0 {
			gen = 1
		}
		store.materials[index] = {}
	} else {
		index = u32(len(store.materials))
		append(&store.materials, Material_Slot{})
	}

	mat := &store.materials[index]
	mat^ = {
		shader           = desc.shader,
		primary_texture  = desc.primary_texture,
		extra_count      = len(desc.extra_textures),
		extra_revisions  = revisions,
		uniform_size     = uniform_size,
		uniform_dirty    = false,
		sdl_render_state = sdl_state,
		generation       = gen,
		revision         = 1,
		alive            = true,
	}
	for b, i in desc.extra_textures {
		mat.extra_textures[i] = b
	}

	return {index = index, generation = gen}, true
}

// Destroy a material instance and release its cached SDL_GPURenderState.
// Must be called outside an active draw callback.
destroy_material :: proc(host: ^Host, handle: Material_Handle) -> bool {
	if host.draw_active {
		fmt.eprintln("Cannot destroy a material while draw is active.")
		return false
	}

	store := &host.materials
	mat := material_store_resolve(store, handle)
	if mat == nil {
		return false
	}

	if mat.sdl_render_state != nil {
		sdl.DestroyGPURenderState(mat.sdl_render_state)
		mat.sdl_render_state = nil
	}

	mat.alive = false
	mat.generation += 1
	if mat.generation == 0 {
		mat.generation = 1
	}
	append(&store.material_free, handle.index)
	return true
}

// Update a material's uniform parameters from a typed Odin struct matching the
// shader's registered uniform_type. Skips GPU uniform re-upload when bytes are unchanged.
set_material_params :: proc(host: ^Host, handle: Material_Handle, params: ^$T) -> bool {
	if params == nil {
		fmt.eprintln("set_material_params requires a non-nil parameter pointer.")
		return false
	}

	store := &host.materials
	mat := material_store_resolve(store, handle)
	if mat == nil {
		fmt.eprintln("set_material_params called with an invalid Material_Handle.")
		return false
	}

	shader_slot := shader_store_resolve(store, mat.shader)
	if shader_slot == nil {
		return false
	}

	if shader_slot.layout.type_id != typeid_of(T) {
		fmt.eprintf(
			"Material for shader '%s' expects uniform struct %v, got %v.\n",
			shader_slot.name,
			shader_slot.layout.type_id,
			typeid_of(T),
		)
		return false
	}

	src_bytes := mem.ptr_to_bytes(params)
	padded := int(mat.uniform_size)
	if len(src_bytes) > padded || padded > MAX_UNIFORM_BYTES {
		return false
	}

	candidate: [MAX_UNIFORM_BYTES]u8
	mem.copy(&candidate[0], raw_data(src_bytes), len(src_bytes))

	if mem.compare(mat.uniform_bytes[:padded], candidate[:padded]) == 0 {
		return true
	}

	mem.copy(&mat.uniform_bytes[0], &candidate[0], padded)
	mat.uniform_dirty = true
	return true
}

// Replace a material's additional texture bindings (t1+ / s1+ in space2) and
// atomically rebuild its cached GPU render state, preserving the old state on failure.
// Must be called outside an active draw callback.
set_material_textures :: proc(
	host: ^Host,
	handle: Material_Handle,
	extra_textures: []Material_Texture_Binding,
) -> bool {
	if host.draw_active {
		fmt.eprintln("Cannot replace material texture bindings while draw is active.")
		return false
	}

	store := &host.materials
	mat := material_store_resolve(store, handle)
	if mat == nil {
		return false
	}

	shader_slot := shader_store_resolve(store, mat.shader)
	if shader_slot == nil {
		return false
	}

	candidate_state, revisions, ok := material_build_sdl_state(
		store,
		&host.textures,
		shader_slot.sdl_shader,
		shader_slot,
		extra_textures,
		mat.uniform_bytes[:mat.uniform_size],
	)
	if !ok {
		return false
	}

	old_state := mat.sdl_render_state
	mat.sdl_render_state = candidate_state
	mat.extra_count = len(extra_textures)
	mat.extra_textures = {}
	for b, i in extra_textures {
		mat.extra_textures[i] = b
	}
	mat.extra_revisions = revisions
	mat.uniform_dirty = false
	mat.revision += 1

	if old_state != nil {
		sdl.DestroyGPURenderState(old_state)
	}
	return true
}

// Return the current monotonic revision of a live Material_Handle.
material_revision :: proc(host: ^Host, handle: Material_Handle) -> (u32, bool) {
	mat := material_store_resolve(&host.materials, handle)
	if mat == nil {
		return 0, false
	}

	return mat.revision, true
}

// Rebuild any live material whose additional textures reference resized_handle so
// its SDL_GPURenderState points to the updated SDL_GPUTexture.
material_store_refresh_texture :: proc(
	store: ^Material_Store,
	textures: ^Texture_Store,
	resized_handle: Texture_Handle,
) -> bool {
	for &mat in store.materials {
		if !mat.alive {
			continue
		}

		uses_texture := false
		for i in 0 ..< mat.extra_count {
			if mat.extra_textures[i].texture == resized_handle {
				uses_texture = true
				break
			}
		}
		if !uses_texture {
			continue
		}

		shader_slot := shader_store_resolve(store, mat.shader)
		if shader_slot == nil {
			continue
		}

		candidate, revisions, ok := material_build_sdl_state(
			store,
			textures,
			shader_slot.sdl_shader,
			shader_slot,
			mat.extra_textures[:mat.extra_count],
			mat.uniform_bytes[:mat.uniform_size],
		)
		if !ok {
			return false
		}

		old_state := mat.sdl_render_state
		mat.sdl_render_state = candidate
		mat.extra_revisions = revisions
		mat.uniform_dirty = false
		mat.revision += 1
		if old_state != nil {
			sdl.DestroyGPURenderState(old_state)
		}
	}

	return true
}

// Return whether any live material currently references texture_handle as a primary
// or additional texture.
material_store_references_texture :: proc(store: ^Material_Store, handle: Texture_Handle) -> bool {
	for mat in store.materials {
		if !mat.alive {
			continue
		}
		if mat.primary_texture == handle {
			return true
		}
		for i in 0 ..< mat.extra_count {
			if mat.extra_textures[i].texture == handle {
				return true
			}
		}
	}

	return false
}

// Atomically install a validated compiled DXIL candidate into shader_slot and rebuild
// every dependent live Material. On any failure, rolls back all candidates and keeps
// the previous working shader and materials intact.
install_shader_candidate :: proc(
	store: ^Material_Store,
	textures: ^Texture_Store,
	handle: Shader_Handle,
	slot: ^Shader_Slot,
	res: ^Shader_Compile_Result,
) {
	entry_cstr := fmt.ctprintf("%s", slot.entrypoint)
	new_shader := sdl.CreateGPUShader(
		store.device,
		{
			code_size           = uint(len(res.dxil)),
			code                = raw_data(res.dxil),
			entrypoint          = entry_cstr,
			format              = {.DXIL},
			stage               = .FRAGMENT,
			num_samplers        = slot.num_samplers,
			num_uniform_buffers = slot.num_uniform_buffers,
		},
	)
	if new_shader == nil {
		err := fmt.tprintf("CreateGPUShader failed for '%s': %s", slot.name, sdl.GetError())
		shader_set_error(store, slot, err)
		fmt.eprintf("Shader reload failed: %s\n", err)
		return
	}

	Candidate_Material :: struct {
		index:     int,
		state:     ^sdl.GPURenderState,
		revisions: [MAX_MATERIAL_EXTRA_TEXTURES]u32,
	}

	candidates: [dynamic]Candidate_Material
	candidates.allocator = context.temp_allocator

	for &mat, idx in store.materials {
		if !mat.alive || mat.shader != handle {
			continue
		}

		cand_state, revisions, ok := material_build_sdl_state(
			store,
			textures,
			new_shader,
			slot,
			mat.extra_textures[:mat.extra_count],
			mat.uniform_bytes[:mat.uniform_size],
		)
		if !ok {
			for built in candidates {
				sdl.DestroyGPURenderState(built.state)
			}
			sdl.ReleaseGPUShader(store.device, new_shader)
			err := fmt.tprintf("Failed to rebuild dependent material for shader '%s'; keeping previous shader.", slot.name)
			shader_set_error(store, slot, err)
			fmt.eprintln(err)
			return
		}

		append(&candidates, Candidate_Material{index = idx, state = cand_state, revisions = revisions})
	}

	// Commit atomically: swap GPU states first, then retire old states before releasing old shader.
	old_shader := slot.sdl_shader
	slot.sdl_shader = new_shader
	slot.revision += 1
	slot.installed_seq = res.seq
	slot.retry_count = 0
	shader_set_error(store, slot, "")

	for built in candidates {
		mat := &store.materials[built.index]
		old_state := mat.sdl_render_state
		mat.sdl_render_state = built.state
		mat.extra_revisions = built.revisions
		mat.uniform_dirty = false
		mat.revision += 1
		if old_state != nil {
			sdl.DestroyGPURenderState(old_state)
		}
	}

	// Retire old_shader until shutdown instead of immediately releasing it: SDL3 3.4.18's
	// GPU 2D renderer caches D3D12 PSOs keyed by raw SDL_GPUShader* address, so freeing a
	// reloaded shader mid-session lets a subsequent CreateGPUShader reuse that address and
	// accidentally bind an older revision's cached pipeline state.
	if old_shader != nil {
		when LIVE_RELOAD_ENABLED {
			append(&store.retired_shaders, old_shader)
		} else {
			sdl.ReleaseGPUShader(store.device, old_shader)
		}
	}

	fmt.printf("Reloaded shader '%s' (revision %d).\n", slot.name, slot.revision)
}

// Top-of-frame main-thread service: poll watched shader files/includes with debounce,
// dispatch async hidden DXC jobs, and atomically install completed candidates before
// any SDL_Renderer draw commands are queued for the frame.
material_store_poll_reloads :: proc(
	store: ^Material_Store,
	textures: ^Texture_Store,
	now_ns: u64,
) {
	// 1. Drain completed async compile results first so newly finished shaders install promptly.
	completed: [dynamic]Shader_Compile_Result
	completed.allocator = context.temp_allocator
	shader_worker_take_results(&store.worker, &completed)

	for &res in completed {
		defer shader_compile_result_destroy(&res, store.worker.allocator)

		slot := shader_store_resolve(store, res.shader)
		if slot == nil {
			continue
		}

		// Discard superseded compilation results so an older compile never overwrites a newer one.
		if res.seq < slot.latest_requested_seq || res.seq <= slot.installed_seq {
			continue
		}

		slot.compiling = false

		if res.sharing_locked {
			if slot.retry_count < MAX_SHARING_LOCK_RETRIES {
				slot.retry_count += 1
				slot.dirty = true
				slot.dirty_since_ns = now_ns
				continue
			}
			err := fmt.tprintf("Shader '%s' remained locked after %d retries.", slot.name, MAX_SHARING_LOCK_RETRIES)
			shader_set_error(store, slot, err)
			fmt.eprintln(err)
			continue
		}

		if len(res.dependencies) > 0 {
			shader_update_dependencies(store, slot, res.dependencies[:])
		}

		if !res.ok {
			shader_set_error(store, slot, res.diagnostic)
			fmt.eprintf("Shader '%s' reload failed (keeping revision %d):\n%s\n", slot.name, slot.revision, res.diagnostic)
			continue
		}

		install_shader_candidate(store, textures, res.shader, slot, &res)
	}

	// 2. Poll watched files on a throttled interval and debounce changes before compiling.
	poll_due := store.last_poll_ns == 0 || (now_ns - store.last_poll_ns) >= store.poll_interval
	if poll_due {
		store.last_poll_ns = now_ns
	}

	for &slot, idx in store.shaders {
		if !slot.alive || !slot.watch || len(slot.source_path) == 0 {
			continue
		}

		if poll_due {
			changed := false
			if len(slot.dependencies) == 0 {
				stamp, locked, exists := query_file_stamp(slot.source_path)
				if !locked && exists {
					append(
						&slot.dependencies,
						Tracked_File{
							path  = strings.clone(slot.source_path, store.allocator),
							stamp = stamp,
						},
					)
				}
			} else {
				for &dep in slot.dependencies {
					stamp, locked, exists := query_file_stamp(dep.path)
					if locked {
						changed = true
						break
					}
					if !exists || stamp != dep.stamp {
						if exists {
							dep.stamp = stamp
						}
						changed = true
					}
				}
			}

			if changed {
				slot.dirty = true
				slot.dirty_since_ns = now_ns
				slot.retry_count = 0
			}
		}

		if slot.dirty && (now_ns - slot.dirty_since_ns) >= store.debounce_ns {
			handle := Shader_Handle{index = u32(idx), generation = slot.generation}
			_ = dispatch_shader_compile(store, handle, &slot)
		}
	}
}
