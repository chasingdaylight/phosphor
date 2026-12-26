//! 3 by 3 matrices (rows) and the affine maps built from them.
const vec = @import("vec.zig");

pub const Mat = [3]vec.Vec;

pub const identity: Mat = .{ .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0, 0, 1 } };

pub fn apply(m: Mat, v: vec.Vec) vec.Vec {
    return .{ vec.dot(m[0], v), vec.dot(m[1], v), vec.dot(m[2], v) };
}

const applyMat = apply;

pub fn transpose(m: Mat) Mat {
    return .{
        .{ m[0][0], m[1][0], m[2][0] },
        .{ m[0][1], m[1][1], m[2][1] },
        .{ m[0][2], m[1][2], m[2][2] },
    };
}

pub fn mul(a: Mat, b: Mat) Mat {
    const columns = transpose(b);
    var out: Mat = undefined;
    for (0..3) |i| {
        for (0..3) |j| out[i][j] = vec.dot(a[i], columns[j]);
    }
    return out;
}

/// `m` times a diagonal matrix: each column scaled.
pub fn scaled(m: Mat, factors: vec.Vec) Mat {
    var out = m;
    for (0..3) |i| {
        for (0..3) |j| out[i][j] *= factors[j];
    }
    return out;
}

/// Rotations by an angle in radians, counterclockwise seen from
/// the positive end of the axis.
pub fn rotX(angle: f64) Mat {
    const c = @cos(angle);
    const s = @sin(angle);
    return .{ .{ 1, 0, 0 }, .{ 0, c, -s }, .{ 0, s, c } };
}

pub fn rotY(angle: f64) Mat {
    const c = @cos(angle);
    const s = @sin(angle);
    return .{ .{ c, 0, s }, .{ 0, 1, 0 }, .{ -s, 0, c } };
}

pub fn rotZ(angle: f64) Mat {
    const c = @cos(angle);
    const s = @sin(angle);
    return .{ .{ c, -s, 0 }, .{ s, c, 0 }, .{ 0, 0, 1 } };
}

/// The rotation by an angle in radians about a unit axis.
pub fn about(axis: vec.Vec, angle: f64) Mat {
    const c = @cos(angle);
    const s = @sin(angle);
    const x, const y, const z = axis;
    const k = 1 - c;
    return .{
        .{ c + x * x * k, x * y * k - z * s, x * z * k + y * s },
        .{ y * x * k + z * s, c + y * y * k, y * z * k - x * s },
        .{ z * x * k - y * s, z * y * k + x * s, c + z * z * k },
    };
}

/// The map p -> m p + t.
pub const Affine = struct {
    m: Mat = identity,
    t: vec.Vec = .{ 0, 0, 0 },

    pub fn apply(affine: Affine, point: vec.Vec) vec.Vec {
        return vec.add(applyMat(affine.m, point), affine.t);
    }

    /// The map that applies `inner` first, then `outer`.
    pub fn after(outer: Affine, inner: Affine) Affine {
        return .{ .m = mul(outer.m, inner.m), .t = outer.apply(inner.t) };
    }
};
