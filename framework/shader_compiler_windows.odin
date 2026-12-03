package framework

import "base:runtime"
import "core:fmt"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:sync"
import win32 "core:sys/windows"
import "core:thread"

DEFAULT_SHADER_PROFILE :: "ps_6_0"
PINNED_WINDOWS_SDK_VERSION :: "10.0.26100.0"

File_Stamp :: struct {
	write_time: u64,
	size:       u64,
}

Tracked_File :: struct {
	path:  string,
	stamp: File_Stamp,
}

Compile_Output :: struct {
	ok:             bool,
	sharing_locked: bool,
	dxil:           []u8,
	asm_text:       string,
	diagnostic:     string,
}

Shader_Compile_Job :: struct {
	shader:         Shader_Handle,
	seq:            u64,
	dxc_path:       string,
	source_path:    string,
	entrypoint:     string,
	extra_textures: int,
	layout:         Uniform_Layout,
}

Shader_Compile_Result :: struct {
	shader:              Shader_Handle,
	seq:                 u64,
	ok:                  bool,
	sharing_locked:      bool,
	dxil:                []u8,
	num_samplers:        u32,
	num_uniform_buffers: u32,
	diagnostic:          string,
	dependencies:        [dynamic]Tracked_File,
}

Shader_Worker :: struct {
	allocator: mem.Allocator, // Thread-safe heap allocator independent of main-thread tracking allocator.
	mutex:     sync.Mutex,
	cond:      sync.Cond,
	pending:   [dynamic]Shader_Compile_Job,
	completed: [dynamic]Shader_Compile_Result,
	thread:    ^thread.Thread,
	stop:      bool,
	started:   bool,
	temp_seq:  u64,
}

// Validate that dxc_path points to an existing dxc.exe AND that its companion
// dxil.dll exists in the same directory so compiled DXIL is signed for Direct3D 12.
// Allocates err_msg with allocator on failure.
validate_dxc_path :: proc(dxc_path: string, allocator: mem.Allocator) -> (err_msg: string, ok: bool) {
	if len(dxc_path) == 0 {
		return fmt.aprintf(
			"DXC path is empty. Install Windows SDK %s or set MONODIN_DXC to dxc.exe.",
			PINNED_WINDOWS_SDK_VERSION,
			allocator = allocator,
		), false
	}

	if !os.is_file(dxc_path) {
		return fmt.aprintf(
			"DXC compiler not found at '%s'. Install Windows SDK %s or set MONODIN_DXC.",
			dxc_path,
			PINNED_WINDOWS_SDK_VERSION,
			allocator = allocator,
		), false
	}

	dxc_dir := filepath.dir(dxc_path)
	dxil_path, join_err := filepath.join({dxc_dir, "dxil.dll"}, context.temp_allocator)
	if join_err != nil || !os.is_file(dxil_path) {
		return fmt.aprintf(
			"DXC companion dxil.dll is missing beside '%s'. Direct3D 12 requires signed DXIL binaries; keep dxil.dll in the same directory as dxc.exe.",
			dxc_path,
			allocator = allocator,
		), false
	}

	return "", true
}

// Resolve the active dxc.exe path (checking override_path, then MONODIN_DXC, then
// the pinned Windows SDK x64 directory) and verify companion dxil.dll is present.
// Returned path or error string is allocated with allocator.
resolve_dxc_path :: proc(
	override_path: string = "",
	allocator := context.temp_allocator,
) -> (
	dxc_path: string,
	err_msg: string,
	ok: bool,
) {
	candidate := override_path
	if len(candidate) == 0 {
		candidate = os.get_env("MONODIN_DXC", context.temp_allocator)
	}
	if len(candidate) == 0 {
		program_files := os.get_env("ProgramFiles(x86)", context.temp_allocator)
		if len(program_files) > 0 {
			joined, _ := filepath.join(
				{program_files, "Windows Kits", "10", "bin", PINNED_WINDOWS_SDK_VERSION, "x64", "dxc.exe"},
				context.temp_allocator,
			)
			candidate = joined
		}
	}

	val_err, valid := validate_dxc_path(candidate, allocator)
	if !valid {
		return "", val_err, false
	}

	return strings.clone(candidate, allocator), "", true
}

// Query a file's last-write timestamp and byte size without opening a conflicting handle.
// Returns sharing_locked = true on transient Win32 sharing/lock errors.
query_file_stamp :: proc(path: string) -> (stamp: File_Stamp, sharing_locked: bool, exists: bool) {
	wide := win32.utf8_to_wstring(path, context.temp_allocator)
	data: win32.WIN32_FILE_ATTRIBUTE_DATA
	if !win32.GetFileAttributesExW(wide, win32.GetFileExInfoStandard, &data) {
		code := win32.GetLastError()
		if code == win32.ERROR_SHARING_VIOLATION || code == win32.ERROR_LOCK_VIOLATION {
			return {}, true, false
		}
		return {}, false, false
	}

	write_time := (u64(data.ftLastWriteTime.dwHighDateTime) << 32) | u64(data.ftLastWriteTime.dwLowDateTime)
	file_size := (u64(data.nFileSizeHigh) << 32) | u64(data.nFileSizeLow)
	return {write_time = write_time, size = file_size}, false, true
}

// Read a UTF-8 file while permitting concurrent editor writers/renames.
// Returns sharing_locked = true when Win32 reports ERROR_SHARING_VIOLATION or ERROR_LOCK_VIOLATION.
read_file_tolerant :: proc(
	path: string,
	allocator: mem.Allocator,
) -> (
	bytes: []u8,
	sharing_locked: bool,
	ok: bool,
) {
	wide := win32.utf8_to_wstring(path, context.temp_allocator)
	share_flags := win32.FILE_SHARE_READ | win32.FILE_SHARE_WRITE | win32.FILE_SHARE_DELETE
	handle := win32.CreateFileW(
		wide,
		win32.GENERIC_READ,
		share_flags,
		nil,
		win32.OPEN_EXISTING,
		win32.FILE_ATTRIBUTE_NORMAL,
		nil,
	)
	if handle == win32.INVALID_HANDLE_VALUE {
		code := win32.GetLastError()
		if code == win32.ERROR_SHARING_VIOLATION || code == win32.ERROR_LOCK_VIOLATION {
			return nil, true, false
		}
		return nil, false, false
	}
	defer win32.CloseHandle(handle)

	file_size: win32.LARGE_INTEGER
	if !win32.GetFileSizeEx(handle, &file_size) || file_size < 0 {
		return nil, false, false
	}

	size := int(file_size)
	buf, alloc_err := make([]u8, size, allocator)
	if alloc_err != nil {
		return nil, false, false
	}

	total_read := 0
	for total_read < size {
		chunk: win32.DWORD
		to_read := win32.DWORD(min(size - total_read, 1 << 20))
		if !win32.ReadFile(handle, &buf[total_read], to_read, &chunk, nil) {
			code := win32.GetLastError()
			delete(buf, allocator)
			if code == win32.ERROR_SHARING_VIOLATION || code == win32.ERROR_LOCK_VIOLATION {
				return nil, true, false
			}
			return nil, false, false
		}
		if chunk == 0 {
			break
		}
		total_read += int(chunk)
	}

	return buf[:total_read], false, true
}

// Release all path strings and slice storage owned by a Tracked_File list.
tracked_files_destroy :: proc(files: ^[dynamic]Tracked_File, allocator: mem.Allocator) {
	for file in files {
		delete(file.path, allocator)
	}
	delete(files^)
	files^ = {}
}

// Recursively scan source_path and any local #include "..." dependencies, recording
// each file's normalized path and Win32 write stamp. Tolerates sharing locks so the
// watcher can retry cleanly on the next poll.
scan_hlsl_dependencies :: proc(
	source_path: string,
	allocator: mem.Allocator,
) -> (
	deps: [dynamic]Tracked_File,
	sharing_locked: bool,
	ok: bool,
) {
	deps.allocator = allocator

	root_clean, clean_err := filepath.clean(source_path, context.temp_allocator)
	if clean_err != nil {
		return deps, false, false
	}
	root_dir := filepath.dir(root_clean)

	stack: [dynamic]string
	stack.allocator = context.temp_allocator
	append(&stack, root_clean)

	for len(stack) > 0 {
		current := pop(&stack)

		already_seen := false
		for existing in deps {
			if strings.equal_fold(existing.path, current) {
				already_seen = true
				break
			}
		}
		if already_seen {
			continue
		}

		stamp, stamp_locked, exists := query_file_stamp(current)
		if stamp_locked {
			tracked_files_destroy(&deps, allocator)
			return {}, true, false
		}
		if !exists {
			if len(deps) == 0 {
				tracked_files_destroy(&deps, allocator)
				return {}, false, false
			}
			// Missing optional/broken include: let DXC report the exact include error.
			continue
		}

		content, read_locked, read_ok := read_file_tolerant(current, context.temp_allocator)
		if read_locked {
			tracked_files_destroy(&deps, allocator)
			return {}, true, false
		}
		if !read_ok {
			if len(deps) == 0 {
				tracked_files_destroy(&deps, allocator)
				return {}, false, false
			}
			continue
		}

		append(&deps, Tracked_File{path = strings.clone(current, allocator), stamp = stamp})

		cur_dir := filepath.dir(current)
		remaining := string(content)
		for len(remaining) > 0 {
			line: string
			if nl := strings.index_byte(remaining, '\n'); nl >= 0 {
				line = remaining[:nl]
				remaining = remaining[nl + 1:]
			} else {
				line = remaining
				remaining = ""
			}

			trimmed := strings.trim_space(line)
			if !strings.has_prefix(trimmed, "#include") {
				continue
			}

			rest := strings.trim_space(trimmed[len("#include"):])
			if len(rest) < 3 || rest[0] != '"' {
				continue
			}
			end_quote := strings.index_byte(rest[1:], '"')
			if end_quote <= 0 {
				continue
			}

			rel := rest[1 : 1 + end_quote]
			resolved: string
			if os.is_absolute_path(rel) {
				resolved, _ = filepath.clean(rel, context.temp_allocator)
			} else {
				candidate, _ := filepath.join({cur_dir, rel}, context.temp_allocator)
				if os.is_file(candidate) {
					resolved, _ = filepath.clean(candidate, context.temp_allocator)
				} else {
					fallback, _ := filepath.join({root_dir, rel}, context.temp_allocator)
					resolved, _ = filepath.clean(fallback, context.temp_allocator)
				}
			}

			if len(resolved) > 0 {
				append(&stack, resolved)
			}
		}
	}

	return deps, false, true
}

// Run DXC as a hidden Windows child process (CREATE_NO_WINDOW) with redirected
// stdout/stderr pipes, returning the compiled DXIL binary, disassembly text, and
// any compiler diagnostics. Output buffers are allocated with allocator.
compile_hlsl_hidden :: proc(
	dxc_path: string,
	source_path: string,
	entrypoint: string,
	temp_id: u64,
	allocator: mem.Allocator,
) -> Compile_Output {
	result: Compile_Output

	val_err, valid := validate_dxc_path(dxc_path, allocator)
	if !valid {
		result.diagnostic = val_err
		return result
	}

	tmp_dir, tmp_err := os.temp_dir(context.temp_allocator)
	if tmp_err != nil || len(tmp_dir) == 0 {
		result.diagnostic = strings.clone("Could not locate temporary directory for shader compile.", allocator)
		return result
	}

	pid := os.get_pid()
	dxil_file := fmt.tprintf("%s\\monodin_dxc_%d_%d.dxil", tmp_dir, pid, temp_id)
	asm_file := fmt.tprintf("%s\\monodin_dxc_%d_%d.asm", tmp_dir, pid, temp_id)
	defer {
		_ = os.remove(dxil_file)
		_ = os.remove(asm_file)
	}

	source_dir := filepath.dir(source_path)
	cmd := fmt.tprintf(
		"\"%s\" -T %s -E %s -Ges -WX -O3 -I \"%s\" -Fo \"%s\" -Fc \"%s\" \"%s\"",
		dxc_path,
		DEFAULT_SHADER_PROFILE,
		entrypoint,
		source_dir,
		dxil_file,
		asm_file,
		source_path,
	)

	sa := win32.SECURITY_ATTRIBUTES {
		nLength        = size_of(win32.SECURITY_ATTRIBUTES),
		bInheritHandle = true,
	}
	read_pipe, write_pipe: win32.HANDLE
	if !win32.CreatePipe(&read_pipe, &write_pipe, &sa, 0) {
		result.diagnostic = strings.clone("Failed to create pipe for DXC diagnostics.", allocator)
		return result
	}
	defer win32.CloseHandle(read_pipe)

	_ = win32.SetHandleInformation(read_pipe, win32.HANDLE_FLAG_INHERIT, 0)

	si := win32.STARTUPINFOW {
		cb         = size_of(win32.STARTUPINFOW),
		dwFlags    = win32.STARTF_USESTDHANDLES,
		hStdOutput = write_pipe,
		hStdError  = write_pipe,
	}
	pi: win32.PROCESS_INFORMATION

	cmd_wide := win32.utf8_to_wstring(cmd, context.temp_allocator)
	app_wide := win32.utf8_to_wstring(dxc_path, context.temp_allocator)

	created := win32.CreateProcessW(
		app_wide,
		cmd_wide,
		nil,
		nil,
		true,
		win32.CREATE_NO_WINDOW,
		nil,
		nil,
		&si,
		&pi,
	)
	// Close parent's copy of write_pipe immediately so ReadFile reaches EOF when DXC exits.
	win32.CloseHandle(write_pipe)

	if !created {
		result.diagnostic = fmt.aprintf(
			"Failed to launch DXC '%s' (Win32 error %d).",
			dxc_path,
			win32.GetLastError(),
			allocator = allocator,
		)
		return result
	}
	defer {
		win32.CloseHandle(pi.hThread)
		win32.CloseHandle(pi.hProcess)
	}

	pipe_buf: [dynamic]u8
	pipe_buf.allocator = context.temp_allocator
	chunk_buf: [4096]u8
	for {
		bytes_read: win32.DWORD
		read_ok := win32.ReadFile(read_pipe, &chunk_buf[0], len(chunk_buf), &bytes_read, nil)
		if !read_ok || bytes_read == 0 {
			break
		}
		append(&pipe_buf, ..chunk_buf[:bytes_read])
	}

	_ = win32.WaitForSingleObject(pi.hProcess, win32.INFINITE)
	exit_code: win32.DWORD = 1
	_ = win32.GetExitCodeProcess(pi.hProcess, &exit_code)

	output_text := strings.trim_space(string(pipe_buf[:]))
	if exit_code != 0 {
		lower := strings.to_lower(output_text, context.temp_allocator)
		if strings.contains(lower, "sharing violation") ||
		   strings.contains(lower, "used by another process") ||
		   strings.contains(lower, "permission denied") {
			result.sharing_locked = true
		}

		if len(output_text) > 0 {
			result.diagnostic = strings.clone(output_text, allocator)
		} else {
			result.diagnostic = fmt.aprintf(
				"DXC failed with exit code %d compiling '%s'.",
				exit_code,
				source_path,
				allocator = allocator,
			)
		}
		return result
	}

	dxil_bytes, _, dxil_ok := read_file_tolerant(dxil_file, allocator)
	if !dxil_ok || len(dxil_bytes) == 0 {
		delete(dxil_bytes, allocator)
		result.diagnostic = strings.clone("DXC succeeded but produced no DXIL binary.", allocator)
		return result
	}

	asm_bytes, _, asm_ok := read_file_tolerant(asm_file, allocator)
	if !asm_ok || len(asm_bytes) == 0 {
		delete(dxil_bytes, allocator)
		delete(asm_bytes, allocator)
		result.diagnostic = strings.clone("DXC succeeded but produced no disassembly reflection.", allocator)
		return result
	}

	result.ok = true
	result.dxil = dxil_bytes
	result.asm_text = string(asm_bytes)
	return result
}

// Release all buffers owned by a Compile_Output.
compile_output_destroy :: proc(output: ^Compile_Output, allocator: mem.Allocator) {
	delete(output.dxil, allocator)
	delete(output.asm_text, allocator)
	delete(output.diagnostic, allocator)
	output^ = {}
}

// Release all memory owned by a Shader_Compile_Job.
shader_compile_job_destroy :: proc(job: ^Shader_Compile_Job, allocator: mem.Allocator) {
	delete(job.dxc_path, allocator)
	delete(job.source_path, allocator)
	delete(job.entrypoint, allocator)
	uniform_layout_destroy(&job.layout)
	job^ = {}
}

// Release all memory owned by a Shader_Compile_Result.
shader_compile_result_destroy :: proc(res: ^Shader_Compile_Result, allocator: mem.Allocator) {
	delete(res.dxil, allocator)
	delete(res.diagnostic, allocator)
	tracked_files_destroy(&res.dependencies, allocator)
	res^ = {}
}

// Clone a Uniform_Layout onto allocator so a background thread can validate
// reflection without touching main-thread memory.
clone_uniform_layout :: proc(src: ^Uniform_Layout, allocator: mem.Allocator) -> Uniform_Layout {
	dst := Uniform_Layout {
		type_id     = src.type_id,
		struct_size = src.struct_size,
		padded_size = src.padded_size,
	}
	dst.fields.allocator = allocator
	for f in src.fields {
		append(&dst.fields, f)
	}
	return dst
}

// Initialize the async shader compiler worker using a thread-safe heap allocator.
shader_worker_init :: proc(worker: ^Shader_Worker) {
	worker.allocator = runtime.heap_allocator()
	worker.pending.allocator = worker.allocator
	worker.completed.allocator = worker.allocator
}

// Start the background compiler thread lazily when the first async compile is queued.
shader_worker_ensure_started :: proc(worker: ^Shader_Worker) -> bool {
	if worker.started {
		return true
	}

	t := thread.create(shader_worker_proc)
	if t == nil {
		return false
	}
	t.data = worker
	worker.thread = t
	worker.started = true
	thread.start(t)
	return true
}

// Enqueue an asynchronous compile job, replacing any older queued job for the same
// shader handle so superseded edits do not waste compiler work.
shader_worker_enqueue :: proc(
	worker: ^Shader_Worker,
	shader: Shader_Handle,
	seq: u64,
	dxc_path: string,
	source_path: string,
	entrypoint: string,
	extra_textures: int,
	layout: ^Uniform_Layout,
) -> bool {
	if !shader_worker_ensure_started(worker) {
		return false
	}

	job := Shader_Compile_Job {
		shader         = shader,
		seq            = seq,
		dxc_path       = strings.clone(dxc_path, worker.allocator),
		source_path    = strings.clone(source_path, worker.allocator),
		entrypoint     = strings.clone(entrypoint, worker.allocator),
		extra_textures = extra_textures,
		layout         = clone_uniform_layout(layout, worker.allocator),
	}

	sync.mutex_lock(&worker.mutex)
	for i := len(worker.pending) - 1; i >= 0; i -= 1 {
		if worker.pending[i].shader == shader {
			old := worker.pending[i]
			ordered_remove(&worker.pending, i)
			shader_compile_job_destroy(&old, worker.allocator)
		}
	}
	append(&worker.pending, job)
	sync.cond_signal(&worker.cond)
	sync.mutex_unlock(&worker.mutex)
	return true
}

// Drain all finished compile results produced by the background thread into out.
// Caller owns each result and must release it with shader_compile_result_destroy.
shader_worker_take_results :: proc(
	worker: ^Shader_Worker,
	out: ^[dynamic]Shader_Compile_Result,
) {
	sync.mutex_lock(&worker.mutex)
	if len(worker.completed) > 0 {
		for res in worker.completed {
			append(out, res)
		}
		clear(&worker.completed)
	}
	sync.mutex_unlock(&worker.mutex)
}

// Signal the background compiler thread to stop, join it, and release all queued
// jobs and unconsumed results. Must be called before destroying GPU resources.
shader_worker_destroy :: proc(worker: ^Shader_Worker) {
	if worker.started {
		sync.mutex_lock(&worker.mutex)
		worker.stop = true
		sync.cond_broadcast(&worker.cond)
		sync.mutex_unlock(&worker.mutex)

		thread.join(worker.thread)
		thread.destroy(worker.thread)
		worker.thread = nil
		worker.started = false
	}

	for &job in worker.pending {
		shader_compile_job_destroy(&job, worker.allocator)
	}
	delete(worker.pending)

	for &res in worker.completed {
		shader_compile_result_destroy(&res, worker.allocator)
	}
	delete(worker.completed)

	worker^ = {}
}

// Background worker thread entry point: compiles HLSL via hidden DXC, parses and
// validates reflection off the main thread, and posts results for top-of-frame install.
shader_worker_proc :: proc(t: ^thread.Thread) {
	worker := (^Shader_Worker)(t.data)
	alloc := worker.allocator

	for {
		defer free_all(context.temp_allocator)

		sync.mutex_lock(&worker.mutex)
		for !worker.stop && len(worker.pending) == 0 {
			sync.cond_wait(&worker.cond, &worker.mutex)
		}

		if worker.stop {
			sync.mutex_unlock(&worker.mutex)
			return
		}

		job := worker.pending[0]
		ordered_remove(&worker.pending, 0)
		worker.temp_seq += 1
		temp_id := worker.temp_seq
		sync.mutex_unlock(&worker.mutex)

		res := execute_compile_job(&job, temp_id, alloc)
		shader_compile_job_destroy(&job, alloc)

		sync.mutex_lock(&worker.mutex)
		if worker.stop {
			sync.mutex_unlock(&worker.mutex)
			shader_compile_result_destroy(&res, alloc)
			return
		}
		append(&worker.completed, res)
		sync.mutex_unlock(&worker.mutex)
	}
}

// Run include scan, hidden DXC compile, and reflection interface validation for one job.
execute_compile_job :: proc(
	job: ^Shader_Compile_Job,
	temp_id: u64,
	allocator: mem.Allocator,
) -> Shader_Compile_Result {
	res := Shader_Compile_Result {
		shader = job.shader,
		seq    = job.seq,
	}

	deps, deps_locked, deps_ok := scan_hlsl_dependencies(job.source_path, allocator)
	if deps_locked {
		res.sharing_locked = true
		return res
	}
	if deps_ok {
		res.dependencies = deps
	}

	compiled := compile_hlsl_hidden(job.dxc_path, job.source_path, job.entrypoint, temp_id, allocator)
	defer compile_output_destroy(&compiled, allocator)

	if compiled.sharing_locked {
		res.sharing_locked = true
		return res
	}
	if !compiled.ok {
		res.diagnostic = strings.clone(compiled.diagnostic, allocator)
		return res
	}

	refl, parse_err, parse_ok := parse_dxil_disassembly(compiled.asm_text, context.temp_allocator)
	defer shader_reflection_destroy(&refl)
	if !parse_ok {
		res.diagnostic = strings.clone(parse_err, allocator)
		return res
	}

	val_err, val_ok := validate_shader_reflection(&refl, &job.layout, job.extra_textures, allocator)
	if !val_ok {
		res.diagnostic = val_err
		return res
	}

	res.ok = true
	res.dxil = compiled.dxil
	compiled.dxil = nil // Transferred to res.
	res.num_samplers = refl.num_samplers
	res.num_uniform_buffers = refl.num_uniform_buffers
	return res
}
