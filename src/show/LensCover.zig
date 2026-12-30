//! The lens cover: two quarter spheres that open like eyelids, about the line
//! where they meet. It follows operator time, not show time; see pace.zig.
const travel_seconds = @import("lens_cover").travel_seconds;

const LensCover = @This();

/// 0 is closed, 1 open. Starts open, so that a show that never mentions the
/// projector is visible.
opening: f64 = 1,
/// Where the last command sends it.
wanted: enum { closed, open } = .open,

/// Can turn back halfway.
pub fn advance(cover: *LensCover, seconds: f64) void {
    const delta = seconds / travel_seconds;
    cover.opening = switch (cover.wanted) {
        .closed => @max(0, cover.opening - delta),
        .open => @min(1, cover.opening + delta),
    };
}

pub fn moving(cover: LensCover) bool {
    return cover.opening != @as(f64, if (cover.wanted == .open) 1 else 0);
}
