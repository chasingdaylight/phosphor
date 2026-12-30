//! The names behind the numbers of a compiled show. An object is a table and
//! a place in it; the globals and locals of the show count from 1 in the
//! order of their declarations.
const std = @import("std");
const compiled_show = @import("../../constants/compiled_show.zig");
const Records = @import("Records.zig");

const Names = @This();

pub const Error = error{ OutOfMemory, UnknownObject };

/// A star has no name there, only its place in the star table of the
/// Digistar.
pub const Reference = union(enum) { observer, none, name: []const u8, star: u32 };

const Key = struct { table: i32, index: i32 };

declared: std.AutoHashMapUnmanaged(Key, []const u8) = .empty,

pub fn declare(names: *Names, arena: std.mem.Allocator, record: []const u8, name: []const u8) error{OutOfMemory}!void {
    try names.declared.put(arena, keyAt(record, 16), name);
}

pub fn isGlobal(record: []const u8) bool {
    return keyAt(record, 16).table == compiled_show.table.globals;
}

fn keyAt(record: []const u8, offset: usize) Key {
    return .{ .table = @bitCast(Records.word(record, offset)), .index = @bitCast(Records.word(record, offset + 4)) };
}

pub fn at(names: *const Names, record: []const u8, offset: usize) Error!Reference {
    const key = keyAt(record, offset);
    switch (key.table) {
        0 => return .none,
        compiled_show.table.observer => return .observer,
        compiled_show.table.stars => return .{ .star = @intCast(@max(key.index, 0)) },
        compiled_show.table.bodies => {
            if (key.index < 1 or key.index > compiled_show.body_names.len) return error.UnknownObject;
            return .{ .name = compiled_show.body_names[@intCast(key.index - 1)] };
        },
        else => return .{ .name = names.declared.get(key) orelse return error.UnknownObject },
    }
}

/// Null for the observer, or if none is given.
pub fn target(names: *const Names, record: []const u8, offset: usize) Error!?[]const u8 {
    return switch (try names.at(record, offset)) {
        .observer, .none => null,
        .name => |name| name,
        .star => error.UnknownObject,
    };
}

pub fn object(names: *const Names, record: []const u8, offset: usize) Error![]const u8 {
    return try names.target(record, offset) orelse error.UnknownObject;
}
