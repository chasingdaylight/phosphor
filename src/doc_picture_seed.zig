//! Puts a blank picture where a picture of the documentation has no file
//! yet: the program has the pictures in it, so it could not be built to
//! make a new one. The build runs this before it builds the program.
//!
//! usage: doc_picture_seed PICTURE_FOLDER
const std = @import("std");
const doc_pictures_constants = @import("constants/doc_pictures.zig");
const file_ending = @import("gui/doc_pictures/file_ending.zig");
const png = @import("render/png.zig");

const blank_svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1\" height=\"1\"/>\n";

/// One black pixel.
const Blank = struct {
    pub fn row(_: *const Blank, _: u32, rgb: []u8) void {
        @memset(rgb, 0);
    }
};

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 2) return error.NoPictureFolder;
    var folder = try std.Io.Dir.cwd().openDir(init.io, args[1], .{});
    defer folder.close(init.io);
    for (doc_pictures_constants.names) |name| {
        const ending = file_ending.of(name);
        const file = try arena.print("{s}{s}", .{ name, ending });
        folder.access(init.io, file, .{}) catch |err| switch (err) {
            error.FileNotFound => if (std.mem.eql(u8, ending, ".svg")) {
                try folder.writeFile(init.io, .{ .sub_path = file, .data = blank_svg });
            } else {
                var blank: std.Io.Writer.Allocating = .init(arena);
                try png.encode(arena, &blank.writer, 1, 1, &Blank{});
                try folder.writeFile(init.io, .{ .sub_path = file, .data = blank.written() });
            },
            else => return err,
        };
    }
}
