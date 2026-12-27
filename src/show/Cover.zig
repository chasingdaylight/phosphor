//! The lens cover: two quarter spheres that turn open about the line
//! where they meet, as eyelids do. It goes by the operator's time, not
//! the show's; see pace.zig.
const travel_seconds = @import("lens_cover").travel_seconds;

const Cover = @This();

/// 0 is closed, 1 open. It begins open, so that a show without a word
/// about the projector is seen.
opening: f64 = 1,
/// Where the last command sends it.
wanted: enum { closed, open } = .open,

/// Can turn back halfway.
pub fn advance(cover: *Cover, seconds: f64) void {
    const way = seconds / travel_seconds;
    cover.opening = switch (cover.wanted) {
        .closed => @max(0, cover.opening - way),
        .open => @min(1, cover.opening + way),
    };
}

pub fn moving(cover: Cover) bool {
    return cover.opening != @as(f64, if (cover.wanted == .open) 1 else 0);
}
