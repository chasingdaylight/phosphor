//! Where the bodies of the solar system are: by the SPICE kernels, if
//! some are in use, or by the built-in theories.
const std = @import("std");
const Model = @import("../model/Model.zig");
const vec = @import("../render/vec.zig");
const theory = @import("theory.zig");
pub const Kernels = @import("Kernels.zig");
pub const Name = @import("Name.zig").Name;

const Sky = @This();

pub const Source = enum { vsop87, spice };

const light_years = theory.au_km * 1000 / Model.light_year;

kernels: ?*Kernels = null,

/// True if there are kernels but they do not have the body then.
pub fn lacks(sky: *const Sky, name: Name, jed: f64) bool {
    const kernels = sky.kernels orelse return false;
    return kernels.files.items.len > 0 and kernels.position(name, jed) == null;
}

/// From the Sun, in light years.
pub fn position(sky: *const Sky, name: Name, jed: f64) vec.Vec {
    const place = (if (sky.kernels) |kernels| kernels.position(name, jed) else null) orelse theory.position(name, jed);
    return vec.scale(place, light_years);
}
