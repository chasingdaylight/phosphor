//! What the renderer and the shaders must agree on.
const cover = @import("cover.zig");

pub const Vec2 = @Vector(2, f32);
pub const Vec4 = @Vector(4, f32);

/// One spot, resting or swept, as `Raster` collects it. The peak changes
/// linearly from end to end.
pub const Mark = extern struct { x0: f32, y0: f32, x1: f32, y1: f32, sigma: f32, peaks: [2]f32 };

/// A box in the theater: part of a seat or the projector.
pub const Block = extern struct {
    /// Meters; z is up, -y the front.
    center: [3]f32,
    /// Turn about z, radians.
    yaw: f32,
    half: [3]f32,
    shade: f32,
};

/// Limit for the constants of every shader.
pub const push_size = 112;

pub const MarkPush = extern struct { side: f32 };

pub const EnlargePush = extern struct {
    /// One pixel of the target, in texture coordinates of the source.
    step: [2]f32,
};

pub const TonePush = extern struct {
    /// Linear color of a saturated phosphor, and the exposure.
    color: [4]f32,
    side: f32,
    gamma: f32,
    /// 1 to black out everything outside the dome circle.
    round: f32,
    lids: cover.Lids = .open,
};

pub const PicturePush = extern struct {
    /// Color outside the circle, if `pixel` is not 0.
    frame: [4]f32 = @splat(0),
    /// Size of a screen pixel as a fraction of the picture.
    pixel: f32 = 0,
    /// 1 if the picture is read as light and must be coded again.
    light: f32,
    /// Shown as gray glass over the picture.
    lids: cover.Lids = .open,
};

pub const TheaterPush = extern struct {
    /// Eye position; tangent of half the vertical field.
    eye: [4]f32,
    /// Camera axes; `right` has the aspect ratio in w.
    right: [4]f32,
    up: [4]f32,
    ahead: [4]f32,
    /// Dome radius, height of its center, and sine and cosine of its lean to the
    /// front.
    dome: [4]f32,
    /// Half of the dome field in radians, picture brightness, floor slope, and
    /// the coarsest level of the picture.
    more: [4]f32,
    lids: cover.Lids = .open,
    unused: f32 = 0,
};
