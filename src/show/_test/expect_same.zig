//! Deep equality of two players in all that a snapshot covers, driven by the
//! types. Numbers must be the same bit for bit; pointers are followed, so two
//! players on two libraries can be compared.
const std = @import("std");
const deep_copy = @import("../deep_copy.zig");
const Model = @import("../../model/Model.zig");
const Player = @import("../Player.zig");
const Snapshot = @import("../Snapshot.zig");
const Trail = @import("../Trail.zig");

pub const Error = error{Differs};

pub fn players(a: *const Player, b: *const Player) Error!void {
    return same(Player, a, b, "player");
}

fn skips(comptime T: type, comptime name: []const u8) bool {
    // Each model has its own allocator.
    return Snapshot.isExcluded(T, name) or (T == Model and std.mem.eql(u8, name, "arena"));
}

fn isEnumMap(comptime T: type) bool {
    return @typeInfo(T) == .@"struct" and @hasDecl(T, "Indexer") and @hasField(T, "bits") and @hasField(T, "values");
}

fn differs(comptime where: []const u8) Error {
    std.debug.print("differs: {s}\n", .{where});
    return error.Differs;
}

fn same(comptime T: type, a: *const T, b: *const T, comptime where: []const u8) Error!void {
    if (T == Trail) {
        if (a.count != b.count) return differs(where ++ ".count");
        for (0..a.count) |i| {
            const x, const y = .{ a.at(i), b.at(i) };
            try same(@TypeOf(x), &x, &y, where ++ "[]");
        }
        return;
    }
    if (comptime deep_copy.listOf(T)) |Child| {
        if (a.items.len != b.items.len) return differs(where ++ ".len");
        for (a.items, b.items, 0..) |*x, *y, i| {
            errdefer std.debug.print("at {d} of {s}\n", .{ i, where });
            try same(Child, x, y, where ++ "[]");
        }
        return;
    }
    if (comptime deep_copy.mapOf(T)) |pair| {
        if (a.count() != b.count()) return differs(where ++ ".count");
        if (pair.ordered) {
            for (a.keys(), b.keys(), a.values(), b.values()) |*key, *other, *x, *y| {
                try same(pair.key, key, other, where ++ ".key");
                try same(pair.value, x, y, where ++ ".value");
            }
            return;
        }
        var each = a.iterator();
        while (each.next()) |entry| {
            const other = b.getPtr(entry.key_ptr.*) orelse return differs(where ++ ".key");
            try same(pair.value, entry.value_ptr, other, where ++ ".value");
        }
        return;
    }
    if (comptime isEnumMap(T)) {
        for (&a.values, &b.values, 0..) |*x, *y, i| {
            if (a.bits.isSet(i) != b.bits.isSet(i)) return differs(where ++ ".key");
            if (a.bits.isSet(i)) try same(@TypeOf(x.*), x, y, where ++ ".value");
        }
        return;
    }
    switch (@typeInfo(T)) {
        .void => {},
        .bool, .int, .@"enum", .error_set => if (a.* != b.*) return differs(where),
        .float => if (!std.mem.eql(u8, std.mem.asBytes(a), std.mem.asBytes(b))) {
            std.debug.print("{d} and {d}\n", .{ a.*, b.* });
            return differs(where);
        },
        .optional => |it| {
            if (a.* == null or b.* == null) return if (a.* == null and b.* == null) {} else differs(where);
            try same(it.child, &a.*.?, &b.*.?, where);
        },
        .array => |it| for (a, b) |*x, *y| try same(it.child, x, y, where ++ "[]"),
        .pointer => |it| switch (it.size) {
            .one => if (a.* != b.*) try same(it.child, a.*, b.*, where ++ ".*"),
            .slice => {
                if (a.len != b.len) return differs(where ++ ".len");
                if (a.ptr == b.ptr) return;
                if (it.child == u8) return if (std.mem.eql(u8, a.*, b.*)) {} else {
                    std.debug.print("\"{s}\" and \"{s}\"\n", .{ a.*, b.* });
                    return differs(where);
                };
                for (a.*, b.*, 0..) |*x, *y, i| {
                    errdefer std.debug.print("at {d} of {s}\n", .{ i, where });
                    try same(it.child, x, y, where ++ "[]");
                }
            },
            else => @compileError("decide how to compare " ++ @typeName(T)),
        },
        .@"struct" => |it| inline for (it.field_names) |name| {
            if (comptime !skips(T, name)) try same(@FieldType(T, name), &@field(a, name), &@field(b, name), where ++ "." ++ name);
        },
        .@"union" => {
            if (std.meta.activeTag(a.*) != std.meta.activeTag(b.*)) return differs(where);
            switch (a.*) {
                inline else => |*x, tag| try same(@TypeOf(x.*), x, &@field(b, @tagName(tag)), where ++ "." ++ @tagName(tag)),
            }
        },
        else => @compileError("decide how to compare " ++ @typeName(T)),
    }
}
