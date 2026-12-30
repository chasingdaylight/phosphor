//! Tells whether two processes run the same program file: only then do they
//! share the same messages.
const std = @import("std");

/// 0 if unknown.
pub fn buildId(gpa: std.mem.Allocator, io: std.Io) u64 {
    const file = std.process.executablePathAlloc(io, gpa) catch return 0;
    defer gpa.free(file);
    const found = std.Io.Dir.cwd().statFile(io, file, .{}) catch return 0;
    var hash: std.hash.Wyhash = .init(0);
    hash.update(std.mem.asBytes(&found.size));
    hash.update(std.mem.asBytes(&found.mtime.nanoseconds));
    return hash.final();
}
