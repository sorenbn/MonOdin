package framework

TICK_UNITS :: u64(1_000_000_000)

MAX_CATCH_UP_TICKS :: 8

MAX_FRAME_NS :: u64(250_000_000)

Tick_Clock :: struct {
    remainder:       u64,
    dropped_seconds: f64,
}

Tick_Batch :: struct {
    count: int,
    alpha: f64,
}

// Schedule fixed updates for elapsed_ns at tick_hz. reset discards accumulated
// time after an interruption. Returns the tick count and draw interpolation.
schedule_ticks :: proc(clock: ^Tick_Clock, elapsed_ns: u64, tick_hz: u64, reset: bool) -> Tick_Batch {
    if reset {
        clock.remainder = 0
        return {alpha = 1}
    }

    accepted_ns := min(elapsed_ns, MAX_FRAME_NS)
    clock.dropped_seconds += f64(elapsed_ns - accepted_ns) / f64(TICK_UNITS)

    // Keeping ticks in scaled nanoseconds avoids rounding once per rendered frame.
    accumulated := clock.remainder + accepted_ns * tick_hz
    available := accumulated / TICK_UNITS
    count := min(available, MAX_CATCH_UP_TICKS)

    clock.remainder = accumulated % TICK_UNITS
    clock.dropped_seconds += f64(available - count) / f64(tick_hz)

    return {int(count), f64(clock.remainder) / f64(TICK_UNITS)}
}
