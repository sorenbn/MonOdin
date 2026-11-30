package framework

import "core:mem"

// Allocator handles borrowed by the game's lifecycle callbacks.
Game_Allocators :: struct {
    // Use for data that survives world resets, such as settings and shared caches.
    // Free or delete each allocation with this allocator when its owner is done.
    persistent_allocator: mem.Allocator,

    // Use for entities and other data owned by the active world.
    // Reclaim these allocations together with reset_world_memory.
    world_allocator: mem.Allocator,
}

// Reset allocators.world_allocator after releasing resources owned by the world.
// Discard all pointers, slices, and strings backed by the arena after this call.
reset_world_memory :: proc(allocators: ^Game_Allocators) {
    free_all(allocators.world_allocator)
}
