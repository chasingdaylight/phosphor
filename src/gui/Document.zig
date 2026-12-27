//! A text file while it is edited. It is UTF-8 if it can be; else its
//! bytes are shown one to a character, as Latin letters, so that none is
//! lost. Its lines end as they did.
const std = @import("std");
const limits = @import("../constants/limits.zig");

const Document = @This();

pub const Error = error{ OutOfMemory, FileTooBig, CannotRead };

arena: std.mem.Allocator,
file: []const u8,
/// What the file held when it was last read or written; null if there
/// is none yet.
bytes: ?[]const u8 = null,
coding: enum { utf8, latin } = .utf8,
ending: enum { lf, crlf } = .lf,
/// Both kinds of line end were in the file.
mixed: bool = false,

pub fn open(arena: std.mem.Allocator, io: std.Io, file: []const u8) Error!Document {
    var document: Document = .{ .arena = arena, .file = try arena.dupe(u8, file) };
    document.bytes = try document.read(io);
    const bytes = document.bytes orelse return document;
    if (!std.unicode.utf8ValidateSlice(bytes)) document.coding = .latin;
    const lines = std.mem.count(u8, bytes, "\n");
    const pairs = std.mem.count(u8, bytes, "\r\n");
    if (pairs * 2 > lines) document.ending = .crlf;
    document.mixed = (pairs > 0 and pairs < lines) or std.mem.count(u8, bytes, "\r") > pairs;
    return document;
}

/// Null if there is no such file.
fn read(document: *const Document, io: std.Io) Error!?[]const u8 {
    return std.Io.Dir.cwd().readFileAlloc(io, document.file, document.arena, .limited(limits.edited_bytes)) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.FileNotFound => null,
        error.StreamTooLong => error.FileTooBig,
        else => error.CannotRead,
    };
}

/// For the editor: a CR ends each line.
pub fn shown(document: *const Document) error{OutOfMemory}![:0]const u16 {
    const arena = document.arena;
    const bytes = document.bytes orelse "";
    const wide = switch (document.coding) {
        .utf8 => std.unicode.utf8ToUtf16LeAlloc(arena, bytes) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            // `open` has checked it.
            error.InvalidUtf8 => unreachable,
        },
        .latin => latin: {
            const made = try arena.alloc(u16, bytes.len);
            for (made, bytes) |*char, byte| char.* = byte;
            break :latin made;
        },
    };
    var text: std.ArrayList(u16) = .empty;
    for (wide, 0..) |char, i| {
        if (char == '\n' and i > 0 and wide[i - 1] == '\r') continue;
        try text.append(arena, if (char == '\n') '\r' else char);
    }
    return text.toOwnedSliceSentinel(document.arena, 0);
}

pub const Save = union(enum) {
    done,
    /// The file is not what it was; ask before writing over it.
    differs,
    /// A character that no such file can hold, in this line.
    foreign: usize,
    failed: anyerror,
};

/// `text` is as `shown` gives it. Without `force` a file that another
/// program changed is left as it is.
pub fn save(document: *Document, io: std.Io, text: []const u16, force: bool) error{OutOfMemory}!Save {
    const arena = document.arena;
    var wide: std.ArrayList(u16) = .empty;
    var line: usize = 1;
    for (text) |char| {
        if (char == '\r') {
            line += 1;
            if (document.ending == .crlf) try wide.append(arena, '\r');
            try wide.append(arena, '\n');
            continue;
        }
        if (document.coding == .latin and char > 0xff) return .{ .foreign = line };
        try wide.append(arena, char);
    }
    const bytes = switch (document.coding) {
        .utf8 => std.unicode.utf16LeToUtf8Alloc(arena, wide.items) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return .{ .failed = error.BrokenCharacter },
        },
        .latin => latin: {
            const made = try arena.alloc(u8, wide.items.len);
            for (made, wide.items) |*byte, char| byte.* = @intCast(char);
            break :latin made;
        },
    };
    if (!force) {
        const now = document.read(io) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return .{ .failed = err },
        };
        const same = if (now) |it| std.mem.eql(u8, it, document.bytes orelse return .differs) else document.bytes == null;
        if (!same) return .differs;
    }
    document.write(io, bytes) catch |err| return .{ .failed = err };
    document.bytes = bytes;
    document.mixed = false;
    return .done;
}

fn write(document: *const Document, io: std.Io, bytes: []const u8) !void {
    var made = try std.Io.Dir.cwd().createFileAtomic(io, document.file, .{ .replace = true });
    defer made.deinit(io);
    try made.file.writeStreamingAll(io, bytes);
    try made.replace(io);
}
