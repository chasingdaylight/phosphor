//! The path of a body around another at one moment. An ellipse is a stretched
//! circle: the middle of the circle becomes `center`, and any two of its
//! radii at a right angle become `toward` and `ahead`.
const vec = @import("../render/vec.zig");
const mat = @import("../render/mat.zig");

const Ellipse = @This();

/// From the body at the focus.
center: vec.Vec,
/// From the center to the present place of the body.
toward: vec.Vec,
/// From the center to its place a quarter period later, as the eccentric
/// anomaly counts it.
ahead: vec.Vec,

/// Where the body is.
pub fn place(it: Ellipse) vec.Vec {
    return vec.add(it.center, it.toward);
}

pub fn turned(it: Ellipse, by: mat.Mat) Ellipse {
    return .{ .center = mat.apply(by, it.center), .toward = mat.apply(by, it.toward), .ahead = mat.apply(by, it.ahead) };
}

/// Between two paths, `part` of the way from the first to the other.
pub fn between(a: Ellipse, b: Ellipse, part: f64) Ellipse {
    return .{ .center = vec.lerp(a.center, b.center, part), .toward = vec.lerp(a.toward, b.toward, part), .ahead = vec.lerp(a.ahead, b.ahead, part) };
}

/// The ellipse of a body at `at` with this velocity. `gravity` is the mass it
/// goes around times the gravitational constant. Null if it is on no ellipse.
pub fn ofMotion(at: vec.Vec, velocity: vec.Vec, gravity: f64) ?Ellipse {
    const distance = vec.length(at);
    const axis = 1 / (2 / distance - vec.dot(velocity, velocity) / gravity);
    if (!(axis > 0)) return null;
    const momentum = vec.cross(at, velocity);
    // Toward the periapsis, with the eccentricity as its length.
    const lean = vec.sub(vec.scale(vec.cross(velocity, momentum), 1 / gravity), vec.scale(at, 1 / distance));
    const center = vec.scale(lean, -axis);
    return .{ .center = center, .toward = vec.sub(at, center), .ahead = vec.scale(velocity, distance * @sqrt(axis / gravity)) };
}

/// Turns and stretches a circle of radius 1 in the x-z plane to the ellipse,
/// with +x to the body and +z ahead. Anything off the plane is stretched by
/// the mean of the two half axes. Null if the ellipse is flat.
pub fn stretch(it: Ellipse) ?mat.Mat {
    const across = vec.cross(it.ahead, it.toward);
    const squares = vec.dot(it.toward, it.toward) + vec.dot(it.ahead, it.ahead);
    const thick = @sqrt(squares + 2 * vec.length(across)) / 2;
    const up = vec.normalize(across) orelse return null;
    return mat.transpose(.{ it.toward, vec.scale(up, thick), it.ahead });
}
