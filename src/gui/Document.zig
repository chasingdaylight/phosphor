//! A text file being edited. It is read as UTF-8 if valid, else as Latin
//! letters, one byte each, so that none is lost. Line ends are kept.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const files = @import("../files.zig");

const Document = @This();

pub const Error = error{ OutOfMemory, FileTooBig, CannotRead };

arena: std.mem.Allocator,
file: []const u8,
/// The file as last read or written; null if there is none yet.
bytes: ?[]const u8 = null,
encoding: enum { utf8, latin } = .utf8,
line_ending: enum { lf, crlf } = .lf,
/// The file had both kinds of line end.
mixed: bool = false,

pub fn open(arena: std.mem.Allocator, io: std.Io, file: []const u8) Error!Document {
    var document: Document = .{ .arena = arena, .file = try arena.dupe(u8, file) };
    document.bytes = try document.read(io);
    const bytes = document.bytes orelse return document;
    if (!std.unicode.utf8ValidateSlice(bytes)) document.encoding = .latin;
    const lines = std.mem.count(u8, bytes, "\n");
    const pairs = std.mem.count(u8, bytes, "\r\n");
    if (pairs * 2 > lines) document.line_ending = .crlf;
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

/// The text for the editor: each line ends in a CR.
pub fn editorText(document: *const Document) error{OutOfMemory}![:0]const u16 {
    const arena = document.arena;
    const bytes = document.bytes orelse "";
    const wide = switch (document.encoding) {
        .utf8 => std.unicode.utf8ToUtf16LeAlloc(arena, bytes) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            // Checked in `open`.
            error.InvalidUtf8 => unreachable,
        },
        .latin => latin: {
            const converted = try arena.alloc(u16, bytes.len);
            for (converted, bytes) |*char, byte| char.* = byte;
            break :latin converted;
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
    /// The file has changed; ask before overwriting it.
    differs,
    /// This line has a character that a Latin file cannot hold.
    foreign: usize,
    failed: anyerror,
};

/// `text` is in the format of `editorText`. Without `force`, a file that another
/// program changed is left alone.
pub fn save(document: *Document, io: std.Io, text: []const u16, force: bool) error{OutOfMemory}!Save {
    const arena = document.arena;
    var wide: std.ArrayList(u16) = .empty;
    var line: usize = 1;
    for (text) |char| {
        if (char == '\r') {
            line += 1;
            if (document.line_ending == .crlf) try wide.append(arena, '\r');
            try wide.append(arena, '\n');
            continue;
        }
        if (document.encoding == .latin and char > 0xff) return .{ .foreign = line };
        try wide.append(arena, char);
    }
    const bytes = switch (document.encoding) {
        .utf8 => std.unicode.utf16LeToUtf8Alloc(arena, wide.items) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return .{ .failed = error.BrokenCharacter },
        },
        .latin => latin: {
            const converted = try arena.alloc(u8, wide.items.len);
            for (converted, wide.items) |*byte, char| byte.* = @intCast(char);
            break :latin converted;
        },
    };
    if (!force) {
        const on_disk = document.read(io) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return .{ .failed = err },
        };
        const same = if (on_disk) |it| std.mem.eql(u8, it, document.bytes orelse return .differs) else document.bytes == null;
        if (!same) return .differs;
    }
    files.save(io, document.file, bytes, .expect) catch |err| return .{ .failed = err };
    document.bytes = bytes;
    document.mixed = false;
    return .done;
}
