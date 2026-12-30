//! Reads a star catalog file, packed with gzip or not.
const std = @import("std");
const limits = @import("../../constants/limits.zig");
const star_catalogs = @import("../../constants/star_catalogs.zig");
const Stars = @import("../Stars.zig");
const Entry = @import("Entry.zig");
const merge = @import("merge.zig");
const Source = @import("source.zig").Source;

const flate = std.compress.flate;

pub const Error = Entry.ReadError || std.Io.Dir.ReadFileAllocError || error{ BadGzip, TooFewStars };

/// For both the packed and the unpacked file.
pub const max_bytes = limits.file_bytes;

/// The built-in stars with the values from the file.
pub fn stars(gpa: std.mem.Allocator, arena: std.mem.Allocator, io: std.Io, source: Source, file: []const u8) Error!merge.Merged {
    const built_in: Stars = try .init(arena);
    var scratch: std.heap.ArenaAllocator = .init(gpa);
    defer scratch.deinit();
    const bytes = try std.Io.Dir.cwd().readFileAlloc(io, file, scratch.allocator(), .limited(max_bytes));
    return merge.merge(arena, &built_in, try entries(scratch.allocator(), source, bytes));
}

pub fn entries(arena: std.mem.Allocator, source: Source, bytes: []const u8) Error![]Entry {
    const list = try source.read(arena, if (std.mem.startsWith(u8, bytes, star_catalogs.gzip_signature)) try unpack(arena, bytes) else bytes);
    return if (list.len < star_catalogs.least_stars) error.TooFewStars else list;
}

fn unpack(arena: std.mem.Allocator, bytes: []const u8) error{ OutOfMemory, BadGzip }![]const u8 {
    var in: std.Io.Reader = .fixed(bytes);
    var window: [flate.max_window_len]u8 = undefined;
    var stream: flate.Decompress = .init(&in, .gzip, &window);
    return stream.reader.allocRemaining(arena, .limited(max_bytes)) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.ReadFailed, error.StreamTooLong => error.BadGzip,
    };
}

/// What went wrong, for the operator.
pub fn message(err: Error) []const u8 {
    return switch (err) {
        error.FileNotFound => "there is no such file",
        error.NotThisCatalog => "it is not a file of this catalog",
        error.TooFewStars => "it has too few stars",
        error.BadGzip => "it is damaged",
        error.OutOfMemory => "there is not enough memory",
        else => @errorName(err),
    };
}
