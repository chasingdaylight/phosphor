//! Writes the pages with the constellation figures; the build runs it.
//!
//! - `gallery PAGE`: `docs/constellations.html`, from the built-in data
//!   alone.
//! - `editor CACHE_FOLDER PAGE SETS_FOLDER [SET...]`: the figure editor. The
//!   sets of the IAU and of Stellarium are fetched once into the cache
//!   folder. Each text file in the sets folder, and each SET, is one more set
//!   like `data/figures.txt`, named after its file.
const std = @import("std");
const figure_pages_constants = @import("constants/figure_pages.zig");
const editor = @import("figure_pages/editor.zig");
const gallery = @import("figure_pages/gallery.zig");

const usage =
    \\usage: figure_pages gallery PAGE
    \\       figure_pages editor CACHE_FOLDER PAGE SETS_FOLDER [SET...]
    \\
;
const set_ending = ".txt";

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.File.stdout().writerStreaming(init.io, &buffer);
    const out = &writer.interface;
    defer out.flush() catch {};
    const cwd = std.Io.Dir.cwd();
    if (args.len == 3 and std.mem.eql(u8, args[1], "gallery")) {
        return cwd.writeFile(init.io, .{ .sub_path = args[2], .data = try gallery.page(arena) });
    }
    if (args.len < 5 or !std.mem.eql(u8, args[1], "editor")) {
        try out.writeAll(usage);
        out.flush() catch {};
        std.process.exit(2);
    }
    try cwd.createDirPath(init.io, args[2]);
    var folder = try cwd.openDir(init.io, args[2], .{});
    defer folder.close(init.io);
    var own: std.ArrayList(editor.UserSet) = .empty;
    for (try listSetFiles(arena, init.io, args[4])) |file| try own.append(arena, try read(arena, init.io, file));
    for (args[5..]) |file| try own.append(arena, try read(arena, init.io, file));
    const page = try editor.page(arena, .{ .gpa = init.gpa, .io = init.io, .folder = folder }, own.items);
    try cwd.writeFile(init.io, .{ .sub_path = args[3], .data = page.text });
    try out.print("{d} figures in {s}, sets:", .{ page.figures, args[3] });
    for (page.sets, 0..) |set, i| try out.print("{s} {s}", .{ if (i > 0) "," else "", set.name });
    try out.writeByte('\n');
}

/// The set files of a folder, by name; none if the folder is missing.
fn listSetFiles(arena: std.mem.Allocator, io: std.Io, path: []const u8) ![]const []const u8 {
    var files: std.ArrayList([]const u8) = .empty;
    var folder = std.Io.Dir.cwd().openDir(io, path, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return &.{},
        else => |other| return other,
    };
    defer folder.close(io);
    var entries = folder.iterate();
    while (try entries.next(io)) |entry| {
        if (entry.kind == .directory or !std.ascii.endsWithIgnoreCase(entry.name, set_ending)) continue;
        try files.append(arena, try std.Io.Dir.path.join(arena, &.{ path, entry.name }));
    }
    std.mem.sort([]const u8, files.items, {}, before);
    return files.items;
}

fn before(_: void, a: []const u8, b: []const u8) bool {
    return std.ascii.lessThanIgnoreCase(a, b);
}

fn read(arena: std.mem.Allocator, io: std.Io, file: []const u8) !editor.UserSet {
    return .{
        .name = std.Io.Dir.path.stem(file),
        .text = try std.Io.Dir.cwd().readFileAlloc(io, file, arena, .limited(figure_pages_constants.largest_file)),
    };
}
