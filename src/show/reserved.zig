//! Names that have a meaning without a declaration.
const std = @import("std");

/// Objects whose model has another name in the object library.
const model_aliases = std.StaticStringMapWithEql([]const u8, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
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

/// Objects without a model that Phosphor could show.
const no_model = std.StaticStringMapWithEql(void, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{"sunproj"}, .{"sunprog"}, .{"sunnrp"},  .{"moonproj"},  .{"moonprog"}, .{"moonnrp"},
    .{"sunball"}, .{"iau"},     .{"stellar"}, .{"obstinate"}, .{"galactic"}, .{"precess"},
    .{"dome1"},   .{"dome2"},   .{"dome3"},   .{"dome4"},     .{"stars"},
});

/// The object library model for the object of that name.
pub fn modelOf(name: []const u8) []const u8 {
    return model_aliases.get(name) orelse name;
}

pub fn has(name: []const u8) bool {
    return model_aliases.has(name) or no_model.has(name);
}
