//! The shadow of the lens cover: two quarter spheres over the lens, hinged on
//! the east-west line, that open like eyelids. Shared by the shaders and the
//! processor.
const std = @import("std");
const lens_cover = @import("lens_cover");

const softness = lens_cover.softness;

/// The edges of the two lids. Their shadow is not cast from where they are, but
/// reaches the rim of the dome when they are clear of the light.
pub const Lids = extern struct {
    /// Sine and cosine of the angle of their shadow from the zenith.
    sine: f32,
    cosine: f32,
    /// 1 if there is no shadow.
    unshadowed: f32,
    /// Angle of the lids themselves from the zenith.
    turned: f32,

    const full = std.math.pi / 2.0 + softness;
    pub const open: Lids = .{ .sine = 1, .cosine = 0, .unshadowed = 1, .turned = full };

    /// `opening` is 0 for closed and 1 for open.
    pub fn at(opening: f64) Lids {
        const turned: f32 = @floatCast(std.math.clamp(opening, 0, 1) * full);
        if (opening >= lens_cover.clear) return .{ .sine = 1, .cosine = 0, .unshadowed = 1, .turned = turned };
        const angle = @max(opening, 0) / lens_cover.clear * full;
        return .{ .sine = @floatCast(@sin(angle)), .cosine = @floatCast(@cos(angle)), .unshadowed = 0, .turned = turned };
    }
};

/// Share of the light that passes the lids to a point of the dome master:
/// `x` and `y` from its center, 1 at the circle, `y` toward the front or
/// back.
pub fn transmittance(lids: Lids, x: f32, y: f32) f32 {
    if (lids.unshadowed > 0) return 1;
    const radius = @sqrt(x * x + y * y);
    const angle = @min(radius, 1) * (std.math.pi / 2.0);
    const up = @cos(angle);
    const along: f32 = if (radius > 1e-6) @sin(angle) * @abs(y) / radius else 0;
    // Sine of the angle from the lid edge on this side.
    const inside = up * lids.sine - along * lids.cosine;
    const share = @min(@max(inside / softness, 0), 1);
    return share * share * (3 - 2 * share);
}
