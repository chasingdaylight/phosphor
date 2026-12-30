//! Deep copies of state that owns lists and maps, driven by its types, so
//! that a field added later is copied too. `rules` decide what is left out
//! and what is shared:
//! `skips(T, name)` is true for a field of struct `T` that is not copied, and
//! `shares(T)` for a type kept as it is, pointers included, because what it
//! points to never changes and outlives the copy.
//! A pointer that the rules do not cover does not compile.
const std = @import("std");

const Kind = enum { whole, list, map, ordered, optional, array, fields };

/// The element type, if `T` is a `std.ArrayList`.
pub fn listOf(comptime T: type) ?type {
    if (@typeInfo(T) != .@"struct" or !@hasField(T, "items") or !@hasField(T, "capacity")) return null;
    const Child = switch (@typeInfo(@FieldType(T, "items"))) {
        .pointer => |it| it.child,
        else => return null,
    };
    return if (T == std.ArrayList(Child)) Child else null;
}

pub const Pair = struct { key: type, value: type, ordered: bool };

/// The key and value types, if `T` is a hash map of the kinds used here.
pub fn mapOf(comptime T: type) ?Pair {
    if (@typeInfo(T) != .@"struct" or !@hasDecl(T, "KV")) return null;
    const K = @FieldType(T.KV, "key");
    const V = @FieldType(T.KV, "value");
    if (K == []const u8) return if (T == std.array_hash_map.String(V)) .{ .key = K, .value = V, .ordered = true } else null;
    if (T == std.AutoHashMapUnmanaged(K, V)) return .{ .key = K, .value = V, .ordered = false };
    return if (T == std.array_hash_map.Auto(K, V)) .{ .key = K, .value = V, .ordered = true } else null;
}

pub fn Deep(comptime rules: type) type {
    return struct {
        /// Whether a plain assignment copies all of a `T`.
        pub fn isPlainCopy(comptime T: type) bool {
            if (rules.shares(T)) return true;
            return switch (@typeInfo(T)) {
                .void, .bool, .int, .float, .@"enum", .error_set => true,
                .optional => |it| isPlainCopy(it.child),
                .array => |it| isPlainCopy(it.child),
                .@"union" => |it| {
                    for (it.field_types) |Field| if (!isPlainCopy(Field)) @compileError("no deep copy of a union that owns memory: " ++ @typeName(T));
                    return true;
                },
                .@"struct" => |it| {
                    if (listOf(T) != null or mapOf(T) != null) return false;
                    for (it.field_names, it.field_types) |name, Field| if (rules.skips(T, name) or !isPlainCopy(Field)) return false;
                    return true;
                },
                else => @compileError("decide how a deep copy treats " ++ @typeName(T)),
            };
        }

        fn kindOf(comptime T: type) Kind {
            if (isPlainCopy(T)) return .whole;
            if (listOf(T) != null) return .list;
            if (mapOf(T)) |pair| {
                if (!isPlainCopy(pair.key) or !isPlainCopy(pair.value)) @compileError("no deep copy of a map that owns memory: " ++ @typeName(T));
                return if (pair.ordered) .ordered else .map;
            }
            return switch (@typeInfo(T)) {
                .optional => .optional,
                .array => .array,
                .@"struct" => .fields,
                else => comptime unreachable,
            };
        }

        /// A value that owns nothing, to `assign` to. Skipped fields have
        /// their defaults; those without one, and whole values, are
        /// undefined.
        pub fn blank(comptime T: type) T {
            switch (comptime kindOf(T)) {
                .whole => return undefined,
                .list, .map, .ordered => return .empty,
                .optional => return null,
                .array => return @splat(blank(@typeInfo(T).array.child)),
                .fields => {
                    var made: T = undefined;
                    const info = @typeInfo(T).@"struct";
                    inline for (info.field_names, info.field_types, info.field_attrs) |name, Field, attrs| {
                        if (comptime rules.skips(T, name)) {
                            if (comptime attrs.defaultValue(Field)) |default_value| @field(made, name) = default_value;
                        } else @field(made, name) = blank(Field);
                    }
                    return made;
                },
            }
        }

        /// Makes `to` a copy of `from` that shares no memory with it but what
        /// the rules share. Memory that `to` owns is used again or freed.
        /// After an error, `to` is a valid part of the copy, to `free`.
        pub fn assign(allocator: std.mem.Allocator, comptime T: type, to: *T, from: *const T) error{OutOfMemory}!void {
            switch (comptime kindOf(T)) {
                .whole => to.* = from.*,
                .list => {
                    const Child = listOf(T).?;
                    const wanted = from.items;
                    if (comptime isPlainCopy(Child)) {
                        to.clearRetainingCapacity();
                        if (to.capacity < wanted.len) try to.ensureTotalCapacityPrecise(allocator, wanted.len);
                        return to.appendSliceAssumeCapacity(wanted);
                    }
                    while (to.items.len > wanted.len) {
                        var gone = to.pop().?;
                        free(allocator, Child, &gone);
                    }
                    if (to.capacity < wanted.len) try to.ensureTotalCapacityPrecise(allocator, wanted.len);
                    for (to.items, wanted[0..to.items.len]) |*slot, *it| try assign(allocator, Child, slot, it);
                    for (wanted[to.items.len..]) |*it| {
                        const slot = to.addOneAssumeCapacity();
                        slot.* = blank(Child);
                        try assign(allocator, Child, slot, it);
                    }
                },
                .map => {
                    to.clearRetainingCapacity();
                    try to.ensureTotalCapacity(allocator, from.count());
                    var each = from.iterator();
                    while (each.next()) |entry| to.putAssumeCapacity(entry.key_ptr.*, entry.value_ptr.*);
                },
                .ordered => {
                    to.clearRetainingCapacity();
                    try to.ensureTotalCapacity(allocator, from.count());
                    for (from.keys(), from.values()) |key, value| to.putAssumeCapacity(key, value);
                },
                .optional => {
                    const Child = @typeInfo(T).optional.child;
                    if (from.*) |*it| {
                        if (to.* == null) to.* = blank(Child);
                        try assign(allocator, Child, &to.*.?, it);
                    } else {
                        if (to.*) |*gone| free(allocator, Child, gone);
                        to.* = null;
                    }
                },
                .array => for (to, from) |*slot, *it| try assign(allocator, @typeInfo(T).array.child, slot, it),
                .fields => inline for (@typeInfo(T).@"struct".field_names) |name| {
                    if (comptime !rules.skips(T, name)) try assign(allocator, @FieldType(T, name), &@field(to, name), &@field(from, name));
                },
            }
        }

        /// Frees what `it` owns; `it` is blank after this.
        pub fn free(allocator: std.mem.Allocator, comptime T: type, it: *T) void {
            switch (comptime kindOf(T)) {
                .whole => {},
                .list => {
                    const Child = listOf(T).?;
                    if (comptime !isPlainCopy(Child)) for (it.items) |*each| free(allocator, Child, each);
                    it.deinit(allocator);
                    it.* = .empty;
                },
                .map, .ordered => {
                    it.deinit(allocator);
                    it.* = .empty;
                },
                .optional => {
                    if (it.*) |*each| free(allocator, @typeInfo(T).optional.child, each);
                    it.* = null;
                },
                .array => for (it) |*each| free(allocator, @typeInfo(T).array.child, each),
                .fields => inline for (@typeInfo(T).@"struct".field_names) |name| {
                    if (comptime !rules.skips(T, name)) free(allocator, @FieldType(T, name), &@field(it, name));
                },
            }
        }

        /// About how many bytes `it` owns outside itself.
        pub fn size(comptime T: type, it: *const T) usize {
            switch (comptime kindOf(T)) {
                .whole => return 0,
                .list => {
                    const Child = listOf(T).?;
                    var sum: usize = it.capacity * @sizeOf(Child);
                    if (comptime !isPlainCopy(Child)) for (it.items) |*each| {
                        sum += size(Child, each);
                    };
                    return sum;
                },
                .map, .ordered => {
                    const pair = mapOf(T).?;
                    // With a byte or a number for each slot.
                    const extra: usize = if (pair.ordered) 2 * @sizeOf(u32) else 1;
                    return it.capacity() * (@sizeOf(pair.key) + @sizeOf(pair.value) + extra);
                },
                .optional => return if (it.*) |*each| size(@typeInfo(T).optional.child, each) else 0,
                .array => {
                    var sum: usize = 0;
                    for (it) |*each| sum += size(@typeInfo(T).array.child, each);
                    return sum;
                },
                .fields => {
                    var sum: usize = 0;
                    inline for (@typeInfo(T).@"struct".field_names) |name| {
                        if (comptime !rules.skips(T, name)) sum += size(@FieldType(T, name), &@field(it, name));
                    }
                    return sum;
                },
            }
        }
    };
}
