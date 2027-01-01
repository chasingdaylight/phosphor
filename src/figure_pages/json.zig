//! Values as the script of a page has them, written as the browser writes
//! them with `JSON.stringify`: the editor exports the gallery page that way,
//! and the generated one must be the same.
const std = @import("std");

pub const Value = union(enum) {
    whole: i64,
    number: f64,
    text: []const u8,
    truth: bool,
    list: []const Value,
    object: []const Entry,

    pub const Entry = struct { name: []const u8, value: Value };
};

/// Every whole number below this is one that a number of the script can be.
const safe_integer_limit = 1 << 53;

/// A list being made.
pub const List = std.ArrayList(Value);
/// An object being made.
pub const Object = std.ArrayList(Value.Entry);

pub const Error = std.Io.Writer.Error || error{OutOfMemory};

pub fn write(arena: std.mem.Allocator, writer: *std.Io.Writer, value: Value) Error!void {
    switch (value) {
        .whole => |it| try writer.print("{d}", .{it}),
        .number => |it| try writeNumber(writer, it),
        .text => |it| try writeText(writer, it),
        .truth => |it| try writer.writeAll(if (it) "true" else "false"),
        .list => |those| {
            try writer.writeByte('[');
            for (those, 0..) |it, i| {
                if (i > 0) try writer.writeByte(',');
                try write(arena, writer, it);
            }
            try writer.writeByte(']');
        },
        .object => |entries| {
            try writer.writeByte('{');
            for (try inOrder(arena, entries), 0..) |entry, i| {
                if (i > 0) try writer.writeByte(',');
                try writeText(writer, entry.name);
                try writer.writeByte(':');
                try write(arena, writer, entry.value);
            }
            try writer.writeByte('}');
        },
    }
}

/// A whole number has no point; others have the fewest digits that give the
/// same number, never with an exponent.
fn writeNumber(writer: *std.Io.Writer, number: f64) std.Io.Writer.Error!void {
    if (@trunc(number) == number and @abs(number) < safe_integer_limit) {
        const rounded: i64 = @intFromFloat(number);
        return writer.print("{d}", .{rounded});
    }
    try writer.print("{d}", .{number});
}

/// A less-than sign is written by its number: in a script, it could begin
/// the end of the script.
fn writeText(writer: *std.Io.Writer, string: []const u8) std.Io.Writer.Error!void {
    try writer.writeByte('"');
    for (string) |byte| switch (byte) {
        '"' => try writer.writeAll("\\\""),
        '\\' => try writer.writeAll("\\\\"),
        '\n' => try writer.writeAll("\\n"),
        '\r' => try writer.writeAll("\\r"),
        '\t' => try writer.writeAll("\\t"),
        0x08 => try writer.writeAll("\\b"),
        0x0c => try writer.writeAll("\\f"),
        0...0x07, 0x0b, 0x0e...0x1f, '<' => try writer.print("\\u{x:0>4}", .{byte}),
        else => try writer.writeByte(byte),
    };
    try writer.writeByte('"');
}

/// As a browser lists the names of an object: whole numbers first, by
/// their size, then the others as they were added.
fn inOrder(arena: std.mem.Allocator, entries: []const Value.Entry) error{OutOfMemory}![]const Value.Entry {
    const sorted = try arena.alloc(Value.Entry, entries.len);
    var count: usize = 0;
    for (entries) |entry| {
        if (!isWhole(entry.name)) continue;
        sorted[count] = entry;
        count += 1;
    }
    if (count == 0) return entries;
    std.mem.sort(Value.Entry, sorted[0..count], {}, smaller);
    for (entries) |entry| {
        if (isWhole(entry.name)) continue;
        sorted[count] = entry;
        count += 1;
    }
    return sorted;
}

fn isWhole(name: []const u8) bool {
    return name.len > 0 and std.mem.findNone(u8, name, "0123456789") == null;
}

fn smaller(_: void, a: Value.Entry, b: Value.Entry) bool {
    const first = std.mem.trimStart(u8, a.name, "0");
    const second = std.mem.trimStart(u8, b.name, "0");
    if (first.len != second.len) return first.len < second.len;
    return std.mem.order(u8, first, second) == .lt;
}

/// A script line for each value: `const NAME = value;`.
pub fn constants(arena: std.mem.Allocator, writer: *std.Io.Writer, values: []const Value.Entry) Error!void {
    for (values, 0..) |entry, i| {
        if (i > 0) try writer.writeByte('\n');
        try writer.print("const {s} = ", .{entry.name});
        try write(arena, writer, entry.value);
        try writer.writeByte(';');
    }
}

pub fn text(string: []const u8) Value {
    return .{ .text = string };
}

pub fn whole(number: u32) Value {
    return .{ .whole = number };
}
