//! The path of a body around another at one moment. An ellipse is a stretched
//! circle: the middle of the circle becomes `center`, and any two of its
//! radii at a right angle become `to_body` and `conjugate`.
const vec = @import("../render/vec.zig");
const mat = @import("../render/mat.zig");

const Ellipse = @This();

/// From the body at the focus.
center: vec.Vec,
/// From the center to the present place of the body.
to_body: vec.Vec,
/// From the center to its place a quarter period later, as the eccentric
/// anomaly counts it.
conjugate: vec.Vec,

/// Where the body is.
pub fn position(it: Ellipse) vec.Vec {
    return vec.add(it.center, it.to_body);
}

pub fn rotated(it: Ellipse, by: mat.Mat) Ellipse {
    return .{ .center = mat.apply(by, it.center), .to_body = mat.apply(by, it.to_body), .conjugate = mat.apply(by, it.conjugate) };
}

/// Between two paths, `part` of the way from the first to the other.
pub fn lerp(a: Ellipse, b: Ellipse, part: f64) Ellipse {
    return .{ .center = vec.lerp(a.center, b.center, part), .to_body = vec.lerp(a.to_body, b.to_body, part), .conjugate = vec.lerp(a.conjugate, b.conjugate, part) };
}

/// The ellipse of a body at `at` with this velocity. `gravity` is the mass it
/// goes around times the gravitational constant. Null if it is on no ellipse.
pub fn ofMotion(at: vec.Vec, velocity: vec.Vec, gravity: f64) ?Ellipse {
    const distance = vec.length(at);
    const axis = 1 / (2 / distance - vec.dot(velocity, velocity) / gravity);
    if (!(axis > 0)) return null;
    const momentum = vec.cross(at, velocity);
    // Toward the periapsis, with the eccentricity as its length.
    const eccentricity_vector = vec.sub(vec.scale(vec.cross(velocity, momentum), 1 / gravity), vec.scale(at, 1 / distance));
    const center = vec.scale(eccentricity_vector, -axis);
    return .{ .center = center, .to_body = vec.sub(at, center), .conjugate = vec.scale(velocity, distance * @sqrt(axis / gravity)) };
}

/// Turns and stretches a circle of radius 1 in the x-z plane to the ellipse,
/// with +x to the body and +z ahead. Anything off the plane is stretched by
/// the mean of the two half axes. Null if the ellipse is flat.
pub fn stretch(it: Ellipse) ?mat.Mat {
    const across = vec.cross(it.conjugate, it.to_body);
    const squares = vec.dot(it.to_body, it.to_body) + vec.dot(it.conjugate, it.conjugate);
    const normal_scale = @sqrt(squares + 2 * vec.length(across)) / 2;
    const up = vec.normalize(across) orelse return null;
    return mat.transpose(.{ it.to_body, vec.scale(up, normal_scale), it.conjugate });
}
