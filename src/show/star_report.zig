//! The text of the `show ... star` commands.
const std = @import("std");
const act = @import("Action.zig");
const physical = @import("../constants/physical.zig");
const stars_constants = @import("../constants/stars.zig");
const Stars = @import("../sky/Stars.zig");
const vec = @import("../render/vec.zig");
const attitude = @import("attitude.zig");
const value = @import("value.zig");

pub fn text(arena: std.mem.Allocator, stars: *const Stars, what: act.StarReport, name: []const u8, star: *const Stars.Star) error{OutOfMemory}![]const u8 {
    const ra_dec = attitude.toRaDec(star.place) orelse .{ 0, 0 };
    const words: []const u8 = switch (what) {
        .bayer => if (star.bayer > 0)
            try arena.print("{s} {s}", .{ stars_constants.greek[star.bayer - 1], star.constellation })
        else
            "",
        .flamsteed => if (star.flamsteed > 0) try arena.print("{d} {s}", .{ star.flamsteed, star.constellation }) else "",
        .bs => try numbered(arena, star.hr),
        .gc => try numbered(arena, star.gc),
        .hd => try numbered(arena, star.hd),
        .sao => try numbered(arena, star.sao),
        .starnumber => for (stars.list, 0..) |*one, index| {
            // That this is the place in the table is a guess.
            if (one == star) break try arena.print("{d}", .{index});
        } else "",
        // The table lacks the Durchmusterung number.
        .dm => "",
        .english => for (stars.names) |it| {
            if (star.hd > 0 and it.hd == star.hd and std.mem.eql(u8, it.language, Stars.english)) break it.name;
        } else "",
        .spectral => star.spectral,
        .distance => try arena.print("{d:.1} ly", .{vec.length(star.place)}),
        .parallax => try arena.print("{d:.4}\"", .{physical.light_year_parallax / vec.length(star.place)}),
        .ra => try arena.print("{d:.4} h", .{value.hours(ra_dec[0])}),
        .declination => try arena.print("{d:.4}", .{ra_dec[1]}),
        .vmag => try arena.print("{d:.2}", .{star.magnitude}),
    };
    return arena.print("{s} {t} {s}", .{ name, what, if (words.len > 0) words else "unknown" });
}

fn numbered(arena: std.mem.Allocator, number: u32) error{OutOfMemory}![]const u8 {
    return if (number > 0) arena.print("{d}", .{number}) else "";
}
