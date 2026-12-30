//! The folder that keeps what the figure editor fetches, so that each file is
//! asked for once.
const std = @import("std");
const figure_pages_constants = @import("../constants/figure_pages.zig");
const web = @import("../web.zig");

const Cache = @This();

gpa: std.mem.Allocator,
io: std.Io,
folder: std.Io.Dir,

/// The text of a file of the folder. A missing one is fetched from `address`
/// first, with these headers.
pub fn text(cache: Cache, arena: std.mem.Allocator, name: []const u8, address: []const u8, headers: []const std.http.Header) ![]const u8 {
    return cache.folder.readFileAlloc(cache.io, name, arena, .limited(figure_pages_constants.largest_file)) catch |err| switch (err) {
        error.FileNotFound => {
            var received: std.atomic.Value(usize) = .init(0);
            const bytes = web.getWith(cache.gpa, cache.io, address, headers, .{ .bytes = figure_pages_constants.largest_file, .idle_timeout = figure_pages_constants.timeout }, &received) catch |problem| {
                std.log.err("{s}: cannot fetch {s}: {t}", .{ name, address, problem });
                return problem;
            };
            defer cache.gpa.free(bytes);
            try cache.folder.writeFile(cache.io, .{ .sub_path = name, .data = bytes });
            return arena.dupe(u8, bytes);
        },
        else => |other| return other,
    };
}
