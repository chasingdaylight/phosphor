//! Tells whether a new picture differs from the one in a file by more than
//! a tolerance, so that a picture file is written again only then.
const std = @import("std");
const png = @import("png.zig");
const png_read = @import("png_read.zig");

pub const Tolerance = struct {
    /// The most that red, green, or blue of a pixel may differ.
    channel: u8,
    /// How many pixels of a million may differ by more.
    pixels_per_million: u32,
};

/// Whether two pictures of the same size are alike. Both are red, green,
/// and blue of each pixel.
pub fn alike(old: []const u8, new: []const u8, tolerance: Tolerance) bool {
    if (old.len != new.len) return false;
    const pixels = old.len / 3;
    const allowed = pixels * tolerance.pixels_per_million / 1_000_000;
    var differing: usize = 0;
    for (0..pixels) |i| {
        const a = old[3 * i ..][0..3];
        const b = new[3 * i ..][0..3];
        const differs = for (a, b) |x, y| {
            if (@max(x, y) - @min(x, y) > tolerance.channel) break true;
        } else false;
        if (!differs) continue;
        differing += 1;
        if (differing > allowed) return false;
    }
    return true;
}

/// Red, green, and blue of each pixel, row by row from the top.
pub const Picture = struct {
    width: u32,
    height: u32,
    rgb: []const u8,

    /// For `png.encode`.
    pub fn row(picture: *const Picture, y: u32, rgb: []u8) void {
        @memcpy(rgb, picture.rgb[3 * @as(usize, y) * picture.width ..][0..rgb.len]);
    }
};

/// Whether the PNG file `png_bytes` shows the picture. A file that cannot be
/// read shows nothing.
pub fn fileMatches(gpa: std.mem.Allocator, png_bytes: []const u8, picture: Picture, tolerance: Tolerance) error{OutOfMemory}!bool {
    const old = png_read.decode(gpa, png_bytes) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.NotPng,
        error.TruncatedChunk,
        error.ChecksumMismatch,
        error.MisplacedHeader,
        error.WrongHeaderSize,
        error.UnsupportedFormat,
        error.EmptyImage,
        error.ImageTooLarge,
        error.MissingImageData,
        error.CorruptImageData,
        error.WrongImageDataSize,
        error.UnknownFilter,
        => return false,
    };
    defer old.deinit(gpa);
    return old.width == picture.width and alike(old.rgb, picture.rgb, tolerance);
}

pub const Written = struct {
    state: enum { kept, changed, new },
    /// The file as it is now. The caller frees it.
    bytes: []const u8,
};

/// Writes a picture to the PNG file `path`, unless the file there already
/// shows it.
pub fn writeIfChanged(gpa: std.mem.Allocator, io: std.Io, folder: std.Io.Dir, path: []const u8, picture: Picture, tolerance: Tolerance) !Written {
    const existing: ?[]u8 = folder.readFileAlloc(io, path, gpa, .unlimited) catch |err| switch (err) {
        error.FileNotFound => null,
        else => return err,
    };
    defer if (existing) |it| gpa.free(it);
    if (existing) |it| if (try fileMatches(gpa, it, picture, tolerance)) return .{ .state = .kept, .bytes = try gpa.dupe(u8, it) };
    var file: std.Io.Writer.Allocating = .init(gpa);
    defer file.deinit();
    png.encode(gpa, &file.writer, picture.width, picture.height, &picture) catch return error.OutOfMemory;
    try folder.writeFile(io, .{ .sub_path = path, .data = file.written() });
    return .{ .state = if (existing == null) .new else .changed, .bytes = try file.toOwnedSlice() };
}
