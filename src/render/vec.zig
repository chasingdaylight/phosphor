//! Three-component vector helpers.
pub const Vec = [3]f64;

pub fn add(a: Vec, b: Vec) Vec {
    return .{ a[0] + b[0], a[1] + b[1], a[2] + b[2] };
}

pub fn sub(a: Vec, b: Vec) Vec {
    return .{ a[0] - b[0], a[1] - b[1], a[2] - b[2] };
}

pub fn scale(a: Vec, factor: f64) Vec {
    return .{ a[0] * factor, a[1] * factor, a[2] * factor };
}

pub fn dot(a: Vec, b: Vec) f64 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

pub fn cross(a: Vec, b: Vec) Vec {
    return .{ a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0] };
}

pub fn length(a: Vec) f64 {
    return @sqrt(dot(a, a));
}

/// Null for a zero vector.
pub fn normalize(a: Vec) ?Vec {
    const len = length(a);
    return if (len == 0) null else scale(a, 1 / len);
}

/// Unit vector to a right ascension and a declination, or the longitude and
/// latitude of any such grid, in radians.
pub fn direction(longitude: f64, latitude: f64) Vec {
    return .{ @cos(latitude) * @cos(longitude), @cos(latitude) * @sin(longitude), @sin(latitude) };
}

pub fn lerp(a: Vec, b: Vec, t: f64) Vec {
    return add(a, scale(sub(b, a), t));
}
