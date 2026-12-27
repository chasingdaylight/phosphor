//! Names that mean something without a declaration.
const std = @import("std");

/// Objects whose model in the object library has another name.
const renamed = std.StaticStringMapWithEql([]const u8, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{ "disk", "raster" },
    .{ "phased", "phase" },
    .{ "galequator", "galequat" },
    .{ "precircles", "precircle" },
    .{ "rstars", "randstar" },
    .{ "gsky", "gamma300" },
    .{ "isky", "ir12" },
    .{ "xsky", "xray" },
    .{ "sunobj", "ras100" },
    .{ "moonobj", "pha100" },
});

/// Those without a model that Phosphor could show.
const bare = std.StaticStringMapWithEql(void, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{"sunproj"}, .{"sunprog"}, .{"sunnrp"},  .{"moonproj"},  .{"moonprog"}, .{"moonnrp"},
    .{"sunball"}, .{"iau"},     .{"stellar"}, .{"obstinate"}, .{"galactic"}, .{"precess"},
    .{"dome1"},   .{"dome2"},   .{"dome3"},   .{"dome4"},     .{"stars"},
});

/// The model in the object library of the object of that name.
pub fn modelOf(name: []const u8) []const u8 {
    return renamed.get(name) orelse name;
}

pub fn has(name: []const u8) bool {
    return renamed.has(name) or bare.has(name);
}
