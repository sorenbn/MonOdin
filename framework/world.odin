package framework

import "base:intrinsics"
import "core:mem"

// Generational handle identifying an entity in an Entity_Pool.
// A zero-valued Entity_Id{} (generation == 0) is always invalid.
Entity_Id :: struct {
	index:      u32,
	generation: u32,
}

Entity_Flag :: enum u32 {
	Active,
	Visible,
	Collidable,
}

Entity_Flags :: distinct bit_set[Entity_Flag; u32]

ENTITY_FLAGS_DEFAULT :: Entity_Flags{.Active, .Visible, .Collidable}

// Common entity header that game entity structs may embed (`using header: Entity_Header`).
// When an entity type has a `flags: Entity_Flags` field, destroy_entity immediately
// clears .Active and .Collidable before deferred dense compaction runs.
Entity_Header :: struct {
	id:    Entity_Id,
	flags: Entity_Flags,
}

Entity_Slot :: struct {
	dense_index:     u32,
	generation:      u32,
	alive:           bool, // False immediately on destroy_entity, before dense compaction.
	in_dense:        bool, // True while an element occupies dense[dense_index].
	pending_destroy: bool,
	pending_spawn:   bool,
}

Pending_Entity_Spawn :: struct($Entity: typeid) {
	id:    Entity_Id,
	value: Entity,
}

// Contiguous dense entity storage with generational handles, handle-to-dense-index
// mapping, immediate-deactivation destroy, and deferred swap-removal compaction.
// Usable headlessly without a window or Host.
Entity_Pool :: struct($Entity: typeid) {
	allocator:       mem.Allocator,
	dense:           [dynamic]Entity,
	dense_ids:       [dynamic]Entity_Id,
	slots:           [dynamic]Entity_Slot,
	free_slots:      [dynamic]u32,
	pending_spawns:  [dynamic]Pending_Entity_Spawn(Entity),
	pending_destroy: [dynamic]Entity_Id,
	live_count:      int,
	iter_depth:      int,
}

// Return whether id carries a non-zero generation (does not test pool membership).
entity_id_valid :: proc(id: Entity_Id) -> bool {
	return id.generation != 0
}

// Initialize pool with allocator (typically host_allocators(host).world_allocator)
// and optional initial capacity to avoid early resizes.
entity_pool_init :: proc(pool: ^Entity_Pool($Entity), allocator: mem.Allocator, capacity: int = 0) {
	pool^ = {}
	pool.allocator = allocator
	pool.dense.allocator = allocator
	pool.dense_ids.allocator = allocator
	pool.slots.allocator = allocator
	pool.free_slots.allocator = allocator
	pool.pending_spawns.allocator = allocator
	pool.pending_destroy.allocator = allocator

	if capacity > 0 {
		reserve(&pool.dense, capacity)
		reserve(&pool.dense_ids, capacity)
		reserve(&pool.slots, capacity)
	}
}

// Release all backing arrays owned by pool (unnecessary if backed by a reset arena).
entity_pool_destroy :: proc(pool: ^Entity_Pool($Entity)) {
	delete(pool.dense)
	delete(pool.dense_ids)
	delete(pool.slots)
	delete(pool.free_slots)
	delete(pool.pending_spawns)
	delete(pool.pending_destroy)
	pool^ = {}
}

// Clear all entities from pool while preserving allocated capacity and bumping all
// occupied slot generations so existing handles stay permanently invalidated.
entity_pool_clear :: proc(pool: ^Entity_Pool($Entity)) {
	clear(&pool.dense)
	clear(&pool.dense_ids)
	clear(&pool.pending_spawns)
	clear(&pool.pending_destroy)
	clear(&pool.free_slots)

	for &slot, idx in pool.slots {
		if slot.alive || slot.in_dense || slot.pending_spawn {
			slot.generation += 1
			if slot.generation == 0 {
				slot.generation = 1
			}
		}
		slot.alive = false
		slot.in_dense = false
		slot.pending_destroy = false
		slot.pending_spawn = false
		slot.dense_index = 0
		append(&pool.free_slots, u32(idx))
	}

	pool.live_count = 0
	pool.iter_depth = 0
}

// Mark the beginning of an iteration scope over pool's dense storage. Spawns
// requested while iter_depth > 0 are queued until flush_entity_pool.
entity_pool_begin_iter :: proc(pool: ^Entity_Pool($Entity)) {
	pool.iter_depth += 1
}

// End an iteration scope opened by entity_pool_begin_iter.
entity_pool_end_iter :: proc(pool: ^Entity_Pool($Entity)) {
	if pool.iter_depth > 0 {
		pool.iter_depth -= 1
	}
}

// Spawn a new entity initialized to value and return its generational Entity_Id.
// If Entity has an `id: Entity_Id` field, populates it automatically. When called
// while iterating (iter_depth > 0), defers dense insertion until flush_entity_pool
// while still returning the entity's final Entity_Id immediately.
spawn_entity :: proc(pool: ^Entity_Pool($Entity), value: Entity) -> Entity_Id {
	slot_index: u32
	gen: u32 = 1

	if len(pool.free_slots) > 0 {
		slot_index = pop(&pool.free_slots)
		gen = pool.slots[slot_index].generation
		if gen == 0 {
			gen = 1
		}
	} else {
		slot_index = u32(len(pool.slots))
		append(&pool.slots, Entity_Slot{generation = 1})
	}

	id := Entity_Id{index = slot_index, generation = gen}
	entity := value
	when intrinsics.type_has_field(Entity, "id") {
		entity.id = id
	}

	slot := &pool.slots[slot_index]
	slot.generation = gen
	slot.alive = true
	slot.pending_destroy = false
	pool.live_count += 1

	if pool.iter_depth > 0 {
		slot.in_dense = false
		slot.pending_spawn = true
		append(&pool.pending_spawns, Pending_Entity_Spawn(Entity){id = id, value = entity})
	} else {
		dense_idx := u32(len(pool.dense))
		append(&pool.dense, entity)
		append(&pool.dense_ids, id)
		slot.dense_index = dense_idx
		slot.in_dense = true
		slot.pending_spawn = false
	}

	return id
}

// Request destruction of id. Immediately marks the entity dead (so entity_get and
// entity_valid fail right away) and clears its .Active and .Collidable flags (when
// Entity has a `flags: Entity_Flags` field) so subsequent collision sweeps in the
// same tick cannot hit it. Dense swap-removal is deferred until flush_entity_pool.
// Returns false if id is already invalid or destroyed.
destroy_entity :: proc(pool: ^Entity_Pool($Entity), id: Entity_Id) -> bool {
	if id.generation == 0 || int(id.index) >= len(pool.slots) {
		return false
	}

	slot := &pool.slots[id.index]
	if !slot.alive || slot.generation != id.generation || slot.pending_destroy {
		return false
	}

	slot.alive = false
	slot.pending_destroy = true
	if pool.live_count > 0 {
		pool.live_count -= 1
	}

	if slot.in_dense {
		when intrinsics.type_has_field(Entity, "flags") {
			pool.dense[slot.dense_index].flags -= {.Active, .Collidable}
		}
	}

	append(&pool.pending_destroy, id)
	return true
}

// Commit deferred destroys (via O(1) swap-removal while updating dense-index maps
// and incrementing freed slot generations) and append any deferred spawns.
// Must be called outside entity iteration (iter_depth == 0).
flush_entity_pool :: proc(pool: ^Entity_Pool($Entity)) {
	if pool.iter_depth > 0 {
		return
	}

	for id in pool.pending_destroy {
		if int(id.index) >= len(pool.slots) {
			continue
		}
		slot := &pool.slots[id.index]
		if !slot.pending_destroy || slot.generation != id.generation {
			continue
		}

		if slot.in_dense {
			remove_idx := int(slot.dense_index)
			last_idx := len(pool.dense) - 1
			if remove_idx < last_idx {
				moved_id := pool.dense_ids[last_idx]
				pool.dense[remove_idx] = pool.dense[last_idx]
				pool.dense_ids[remove_idx] = moved_id
				pool.slots[moved_id.index].dense_index = u32(remove_idx)
			}
			pop(&pool.dense)
			pop(&pool.dense_ids)
			slot.in_dense = false
		}

		slot.pending_destroy = false
		slot.pending_spawn = false
		slot.dense_index = 0
		slot.generation += 1
		if slot.generation == 0 {
			slot.generation = 1
		}
		append(&pool.free_slots, id.index)
	}
	clear(&pool.pending_destroy)

	for pending in pool.pending_spawns {
		slot := &pool.slots[pending.id.index]
		if !slot.alive || !slot.pending_spawn || slot.generation != pending.id.generation {
			continue
		}

		dense_idx := u32(len(pool.dense))
		append(&pool.dense, pending.value)
		append(&pool.dense_ids, pending.id)
		slot.dense_index = dense_idx
		slot.in_dense = true
		slot.pending_spawn = false
	}
	clear(&pool.pending_spawns)
}

// Return whether id resolves to a currently live (non-destroyed) entity in pool.
entity_valid :: proc(pool: ^Entity_Pool($Entity), id: Entity_Id) -> bool {
	if id.generation == 0 || int(id.index) >= len(pool.slots) {
		return false
	}

	slot := &pool.slots[id.index]
	return slot.alive && slot.generation == id.generation
}

// Borrow a temporary pointer to the live entity identified by id, or nil if stale,
// destroyed, or not yet committed from a deferred spawn. Do not retain across pool
// mutations (spawn_entity or flush_entity_pool).
entity_get :: proc(pool: ^Entity_Pool($Entity), id: Entity_Id) -> ^Entity {
	if id.generation == 0 || int(id.index) >= len(pool.slots) {
		return nil
	}

	slot := &pool.slots[id.index]
	if !slot.alive || !slot.in_dense || slot.generation != id.generation {
		return nil
	}

	return &pool.dense[slot.dense_index]
}

// Return whether the entity currently at dense_index is still live (not destroyed
// mid-tick awaiting flush_entity_pool).
entity_dense_alive :: proc(pool: ^Entity_Pool($Entity), dense_index: int) -> bool {
	if dense_index < 0 || dense_index >= len(pool.dense_ids) {
		return false
	}

	id := pool.dense_ids[dense_index]
	slot := &pool.slots[id.index]
	return slot.alive && slot.generation == id.generation
}

// Return the number of currently live entities in pool (excluding destroyed entities
// awaiting flush_entity_pool).
entity_count :: proc(pool: ^Entity_Pool($Entity)) -> int {
	return pool.live_count
}

// Borrow the contiguous dense backing slice for fast iteration. When iterating
// mid-tick before flush_entity_pool, skip entries where entity_dense_alive is false
// (or .Active not_in entity.flags).
entity_dense_slice :: proc(pool: ^Entity_Pool($Entity)) -> []Entity {
	return pool.dense[:]
}
