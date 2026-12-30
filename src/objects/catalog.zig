//! The standard objects, by the names shows use for them. They stand in for
//! names missing in the object library. They are our own; the sources of
//! those in `../data/` are in `../data/sources.md` and at the top of each
//! file there.
const std = @import("std");
const standard_objects = @import("../constants/standard_objects.zig");
const star_fields_constants = @import("../constants/star_fields.zig");
const Model = @import("../model/Model.zig");
const Stars = @import("../sky/Stars.zig");
const boundaries = @import("boundaries.zig");
const disks = @import("disks.zig");
const drawings = @import("drawings.zig");
const figures = @import("figures.zig");
const galaxies = @import("galaxies.zig");
const grids = @import("grids.zig");
const shapes = @import("shapes.zig");
const star_fields = @import("star_fields.zig");

const Maker = union(enum) {
    figure: *const fn (std.mem.Allocator) error{OutOfMemory}!Model,
    disk: disks.Disk,
    field: star_fields.Field,
    drifting: star_fields.Field,
    trails: star_fields.Field,
    random: star_fields.RandomField,
    drawing: struct { data: []const u8, radius: f64 },
};

const makers = std.StaticStringMapWithEql(Maker, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{ "dot", Maker{ .figure = shapes.dot } },
    .{ "otherdot", Maker{ .figure = shapes.dotOpposite } },
    .{ "sundot", Maker{ .figure = shapes.dotAtOrigin } },
    .{ "smpdot", Maker{ .figure = shapes.dotAtOrigin } },
    .{ "cross", Maker{ .figure = shapes.cross } },
    .{ "cube", Maker{ .figure = shapes.cube } },
    .{ "sphere", Maker{ .figure = shapes.sphere } },
    .{ "orrery", Maker{ .figure = shapes.orbit } },
    .{ "f22", Maker{ .figure = shapes.meteor } },

    .{ "raster", Maker{ .disk = standard_objects.plain } },
    .{ "ras50", Maker{ .disk = standard_objects.plain_50 } },
    .{ "ras100", Maker{ .disk = standard_objects.plain_100 } },
    .{ "rasthatch", Maker{ .disk = standard_objects.hatched } },
    .{ "phase", Maker{ .disk = standard_objects.phased } },
    .{ "pha50", Maker{ .disk = standard_objects.phased_50 } },
    .{ "pha100", Maker{ .disk = standard_objects.phased_100 } },

    .{ "celestial", Maker{ .figure = grids.celestial } },
    .{ "ecliptic", Maker{ .figure = grids.eclipticPath } },
    .{ "galequat", Maker{ .figure = grids.galacticEquator } },
    .{ "meridian", Maker{ .figure = grids.meridian } },
    .{ "cardinal", Maker{ .figure = grids.cardinal } },
    .{ "precircle", Maker{ .figure = grids.precessionCircles } },

    .{ "stars", Maker{ .field = star_fields_constants.all } },
    .{ "dstars", Maker{ .field = star_fields_constants.in_space } },
    .{ "stars625", Maker{ .field = star_fields_constants.visible } },
    .{ "stars0", Maker{ .field = star_fields_constants.contrast_0 } },
    .{ "stars05", Maker{ .field = star_fields_constants.contrast_05 } },
    .{ "stars1", Maker{ .field = star_fields_constants.contrast_1 } },
    .{ "pstars", Maker{ .drifting = star_fields_constants.all } },
    .{ "pstars1", Maker{ .drifting = star_fields_constants.bright } },
    .{ "tstars", Maker{ .trails = star_fields_constants.all } },
    .{ "tstars1", Maker{ .trails = star_fields_constants.bright } },
    .{ "randstar", Maker{ .random = star_fields_constants.anywhere } },
    .{ "randstar1", Maker{ .random = star_fields_constants.anywhere_bright } },
    .{ "rndgstar", Maker{ .random = star_fields_constants.elsewhere } },
    .{ "rndgstar1", Maker{ .random = star_fields_constants.elsewhere_bright } },

    .{ "spiralgal", Maker{ .figure = galaxies.spiral } },
    .{ "barspigal", Maker{ .figure = galaxies.barred } },
    .{ "milkygal", Maker{ .figure = galaxies.milkyWay } },
    .{ "ellipgal", Maker{ .figure = galaxies.elliptical } },
    .{ "irreggal", Maker{ .figure = galaxies.irregular } },

    .{ "globe", Maker{ .drawing = .{ .data = @embedFile("../data/earth.lines"), .radius = standard_objects.radius.earth } } },
    .{ "moon", Maker{ .drawing = .{ .data = @embedFile("../data/moon.lines"), .radius = standard_objects.radius.moon } } },
    .{ "milkyway", Maker{ .drawing = .{ .data = @embedFile("../data/milkyway.lines"), .radius = standard_objects.radius.milky_way } } },
    .{ "m31", Maker{ .drawing = .{ .data = @embedFile("../data/m31.lines"), .radius = standard_objects.radius.nebula } } },
    .{ "m42", Maker{ .drawing = .{ .data = @embedFile("../data/m42.lines"), .radius = standard_objects.radius.nebula } } },
    .{ "ir12", Maker{ .drawing = .{ .data = @embedFile("../data/ir12.dots"), .radius = standard_objects.radius.infrared_12 } } },
    .{ "ir25", Maker{ .drawing = .{ .data = @embedFile("../data/ir25.dots"), .radius = standard_objects.radius.survey } } },
    .{ "ir60", Maker{ .drawing = .{ .data = @embedFile("../data/ir60.dots"), .radius = standard_objects.radius.survey } } },
    .{ "ir100", Maker{ .drawing = .{ .data = @embedFile("../data/ir100.dots"), .radius = standard_objects.radius.survey } } },
    .{ "radsph", Maker{ .drawing = .{ .data = @embedFile("../data/radio.dots"), .radius = standard_objects.radius.survey } } },
    .{ "radsph1", Maker{ .drawing = .{ .data = @embedFile("../data/radio1.dots"), .radius = standard_objects.radius.survey } } },
    .{ "gamma70", Maker{ .drawing = .{ .data = @embedFile("../data/gamma70.dots"), .radius = standard_objects.radius.survey } } },
    .{ "gamma150", Maker{ .drawing = .{ .data = @embedFile("../data/gamma150.dots"), .radius = standard_objects.radius.survey } } },
    .{ "gamma300", Maker{ .drawing = .{ .data = @embedFile("../data/gamma300.dots"), .radius = standard_objects.radius.survey } } },
    .{ "xray", Maker{ .drawing = .{ .data = @embedFile("../data/xray.dots"), .radius = standard_objects.radius.survey } } },
});

/// Null for an unknown name.
pub fn make(gpa: std.mem.Allocator, stars: *const Stars, name: []const u8) error{OutOfMemory}!?Model {
    return switch (makers.get(name) orelse return try figures.make(gpa, stars, name) orelse try boundaries.make(gpa, name)) {
        .figure => |figure| try figure(gpa),
        .disk => |disk| try disks.make(gpa, disk),
        .field => |field| try star_fields.field(gpa, stars, field),
        .drifting => |field| try star_fields.drifting(gpa, stars, field),
        .trails => |field| try star_fields.trails(gpa, stars, field),
        .random => |chance| try star_fields.random(gpa, chance),
        .drawing => |it| try drawings.draw(gpa, it.data, it.radius),
    };
}

pub fn names() []const []const u8 {
    return comptime makers.keys() ++ figures.names ++ boundaries.names;
}
