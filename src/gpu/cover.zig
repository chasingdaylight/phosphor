//! The shadow of the lens cover: two quarter spheres over the lens, hinged
//! on the line from east to west, that turn open like eyelids. For the
//! shaders and the processor alike.
const std = @import("std");
const lens_cover = @import("lens_cover");

const softness = lens_cover.softness;

/// Where the edges of the two lids are.
pub const Lids = extern struct {
    /// Sine and cosine of their angle from the zenith.
    sine: f32,
    cosine: f32,
    /// 1 if they are out of the way.
    away: f32,

    pub const open: Lids = .{ .sine = 1, .cosine = 0, .away = 1 };

    /// `opening` is 0 when closed and 1 when open.
    pub fn at(opening: f64) Lids {
        if (opening >= 1) return .open;
        const angle = @max(opening, 0) * (std.math.pi / 2.0 + softness);
        return .{ .sine = @floatCast(@sin(angle)), .cosine = @floatCast(@cos(angle)), .away = 0 };
    }
};

/// Part of the light that gets past the lids to a point of the dome
/// master: `x` and `y` from its center, 1 at the circle, `y` to the front
/// or the back.
pub fn past(lids: Lids, x: f32, y: f32) f32 {
    if (lids.away > 0) return 1;
    const radius = @sqrt(x * x + y * y);
    const angle = @min(radius, 1) * (std.math.pi / 2.0);
    const up = @cos(angle);
    const along: f32 = if (radius > 1e-6) @sin(angle) * @abs(y) / radius else 0;
    // Sine of the angle from the edge of the lid on this side.
    const inside = up * lids.sine - along * lids.cosine;
    const share = @min(@max(inside / softness, 0), 1);
    return share * share * (3 - 2 * share);
}
