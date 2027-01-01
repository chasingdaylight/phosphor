//! Tells whether two processes run the same program file: only then do they
//! share the same messages.
const std = @import("std");

pub const Error = std.process.ExecutablePathAllocError || std.Io.Dir.StatFileError;

pub fn buildId(gpa: std.mem.Allocator, io: std.Io) Error!u64 {
    const file = try std.process.executablePathAlloc(io, gpa);
    defer gpa.free(file);
    const found = try std.Io.Dir.cwd().statFile(io, file, .{});
    var hash: std.hash.Wyhash = .init(0);
    hash.update(std.mem.asBytes(&found.size));
    hash.update(std.mem.asBytes(&found.mtime.nanoseconds));
    return hash.final();
}
