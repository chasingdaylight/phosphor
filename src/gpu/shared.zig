//! What the renderer and the shaders must agree on.
const cover = @import("cover.zig");

pub const Vec2 = @Vector(2, f32);
pub const Vec4 = @Vector(4, f32);

/// One spot, resting or swept, as `Raster` collects it. The peak goes evenly
/// from one end to the other.
pub const Mark = extern struct { x0: f32, y0: f32, x1: f32, y1: f32, sigma: f32, peaks: [2]f32 };

/// A box in the theater: a seat's part, or the projector's.
pub const Block = extern struct {
    /// Meters; z is up, -y the front.
    center: [3]f32,
    /// Turn about z, radians.
    yaw: f32,
    half: [3]f32,
    shade: f32,
};

/// Every shader's constants fit this.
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
    /// 1 to black out what is outside the dome's circle.
    round: f32,
    lids: cover.Lids = .open,
};

pub const PicturePush = extern struct {
    /// Color of what is outside the circle, if `pixel` is not 0.
    frame: [4]f32 = @splat(0),
    /// A pixel of the screen, as a part of the picture.
    pixel: f32 = 0,
    /// 1 if the picture is read as light and must be coded again.
    light: f32,
    /// Seen as gray glass over the picture.
    lids: cover.Lids = .open,
};

pub const TheaterPush = extern struct {
    /// Where the eye is; tangent of half the vertical field.
    eye: [4]f32,
    /// The camera's axes; `right` has the aspect ratio in w.
    right: [4]f32,
    up: [4]f32,
    ahead: [4]f32,
    /// Radius, height of the dome's center, and its lean to the front:
    /// sine and cosine.
    dome: [4]f32,
    /// Half of the dome's field in radians, brightness of the picture,
    /// slope of the floor, and the coarsest level of the picture.
    more: [4]f32,
    lids: cover.Lids = .open,
    unused: f32 = 0,
};
