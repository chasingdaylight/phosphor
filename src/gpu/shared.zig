//! What the renderer and the shaders must agree on.
const cover = @import("cover.zig");

pub const Vec2 = @Vector(2, f32);
pub const Vec4 = @Vector(4, f32);

/// One spot, resting or swept, as `Raster` collects it. The peak changes
/// linearly from end to end.
pub const Mark = extern struct { x0: f32, y0: f32, x1: f32, y1: f32, sigma: f32, peaks: [2]f32 };

/// A box in the theater, as `../theater/Part.zig` makes it.
pub const Block = extern struct {
    /// Meters; z is up, -y the front.
    center: [3]f32,
    /// Turn about z, radians.
    yaw: f32,
    half: [3]f32,
    shade: f32,
    /// Color, times the shade.
    tint: [3]f32,
    /// Turn about its own x axis before the other: the top goes to the back.
    lean: f32,
};

/// Limit for the constants of every shader.
pub const push_size = 128;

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
    /// Shown over the picture, as gray glass.
    lids: cover.Lids = .open,
    /// 1 to show them black.
    black: f32 = 0,
};

pub const TheaterPush = extern struct {
    /// Eye position; tangent of half the vertical field.
    eye: [4]f32,
    /// Camera axes; `right` has the aspect ratio in w, and `up` and `ahead` the
    /// red and green light of the cove lights.
    right: [4]f32,
    up: [4]f32,
    ahead: [4]f32,
    /// Dome radius, height of its center, and sine and cosine of its lean to the
    /// front.
    dome: [4]f32,
    /// Half of the dome field in radians, picture brightness, floor slope, and
    /// the coarsest level of the picture.
    params: [4]f32,
    lids: cover.Lids = .open,
    /// Light of the dark room, of the house lights, and of the strobe, and the
    /// blue light of the cove lights.
    lamps: [4]f32,
};

/// One straight line in space with round ends, for `Lines.zig`; a dot if both
/// ends are the same.
pub const Line = extern struct {
    from: [3]f32,
    /// Half its width, in pixels.
    half_width: f32,
    to: [3]f32,
    unused: f32 = 0,
    /// Red, green, blue, and how much it covers; each 0 to 1.
    color: [4]f32,
};

/// The camera that sees the lines.
pub const LinePush = extern struct {
    /// The eye, and the tangent of half the vertical field.
    eye: [4]f32,
    right: [4]f32,
    up: [4]f32,
    ahead: [4]f32,
    /// Width and height of the picture in pixels, and the distance from
    /// the eye before which nothing is drawn.
    size: [4]f32,
};
