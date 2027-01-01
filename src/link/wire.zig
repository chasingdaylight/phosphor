//! Values as bytes, for the link to a renderer on the same computer: numbers
//! little-endian as in memory, one byte for a bool or for whether an optional
//! is present, a u32 for an enum or union tag, and a u32 count before a list.
//! A shape is sent as its number in the shared memory, which `shapes` knows.
const std = @import("std");
const sysinfo = @import("builtin");
const Shape = @import("../show/Body.zig").Shape;
const Trail = @import("../show/Trail.zig");
const SmallBodies = @import("../sky/SmallBodies.zig");

pub const Error = error{ BadMessage, OutOfMemory };

comptime {
    std.debug.assert(sysinfo.target.cpu.arch.endian() == .little);
}

/// `shapes` for messages that have none.
pub const no_shapes: NoShapes = .{};
const NoShapes = struct {
    fn numberOf(_: NoShapes, _: *const Shape) error{NoShapes}!u32 {
        return error.NoShapes;
    }

    fn at(_: NoShapes, _: u32) error{BadMessage}!*const Shape {
        return error.BadMessage;
    }
};

fn isNumber(comptime T: type) bool {
    return switch (@typeInfo(T)) {
        .int, .float => true,
        else => false,
    };
}

fn isList(comptime T: type) bool {
    return @hasField(T, "items") and @hasField(T, "capacity");
}

pub const Writer = struct {
    gpa: std.mem.Allocator,
    out: *std.ArrayList(u8),

    pub fn put(writer: Writer, value: anytype, shapes: anytype) !void {
        const T = @TypeOf(value);
        switch (T) {
            *const Shape => return writer.put(try shapes.numberOf(value), shapes),
            Trail => {
                try writer.put(@as(u32, @intCast(value.count)), shapes);
                for (0..value.count) |i| try writer.put(value.at(i), shapes);
                return;
            },
            SmallBodies => {
                for (value.list) |slot| {
                    try writer.put(slot.orbit, shapes);
                    try writer.put(slot.radius, shapes);
                }
                return;
            },
            else => {},
        }
        switch (@typeInfo(T)) {
            .void => {},
            .bool => try writer.writeBytes(&.{@intFromBool(value)}),
            .int, .float => try writer.writeBytes(std.mem.asBytes(&value)),
            .@"enum" => try writer.put(@as(u32, @intCast(@backingInt(value))), shapes),
            .optional => {
                try writer.put(value != null, shapes);
                if (value) |it| try writer.put(it, shapes);
            },
            .array => |info| if (comptime isNumber(info.child)) try writer.writeBytes(std.mem.asBytes(&value)) else for (value) |it| try writer.put(it, shapes),
            .pointer => |info| {
                comptime std.debug.assert(info.size == .slice);
                try writer.put(@as(u32, @intCast(value.len)), shapes);
                if (comptime isNumber(info.child)) try writer.writeBytes(std.mem.sliceAsBytes(value)) else for (value) |it| try writer.put(it, shapes);
            },
            .@"struct" => if (comptime isList(T)) try writer.put(value.items, shapes) else inline for (@typeInfo(T).@"struct".field_names) |name| {
                try writer.put(@field(value, name), shapes);
            },
            .@"union" => switch (value) {
                inline else => |it, tag| {
                    try writer.put(tag, shapes);
                    try writer.put(it, shapes);
                },
            },
            else => @compileError("cannot be sent: " ++ @typeName(T)),
        }
    }

    pub fn writeBytes(writer: Writer, all: []const u8) error{OutOfMemory}!void {
        try writer.out.appendSlice(writer.gpa, all);
    }
};

/// Everything it makes lives in `arena`.
pub const Reader = struct {
    arena: std.mem.Allocator,
    remaining: []const u8,

    fn readBytes(reader: *Reader, count: usize) Error![]const u8 {
        if (count > reader.remaining.len) return error.BadMessage;
        defer reader.remaining = reader.remaining[count..];
        return reader.remaining[0..count];
    }

    pub fn get(reader: *Reader, comptime T: type, shapes: anytype) Error!T {
        switch (T) {
            *const Shape => return shapes.at(try reader.get(u32, shapes)),
            Trail => {
                var trail: Trail = try .init(reader.arena);
                const count = try reader.get(u32, shapes);
                if (count > trail.points.len) return error.BadMessage;
                for (trail.points[0..count]) |*point| point.* = try reader.get(@TypeOf(point.*), shapes);
                trail.count = count;
                trail.next = count % trail.points.len;
                return trail;
            },
            SmallBodies => {
                var slots: SmallBodies = .{};
                for (&slots.list) |*slot| slot.* = .{ .orbit = try reader.get(@TypeOf(slot.orbit), shapes), .radius = try reader.get(f64, shapes) };
                return slots;
            },
            else => {},
        }
        switch (@typeInfo(T)) {
            .void => return {},
            .bool => return switch ((try reader.readBytes(1))[0]) {
                0 => false,
                1 => true,
                else => error.BadMessage,
            },
            .int, .float => return std.mem.bytesToValue(T, try reader.readBytes(@sizeOf(T))),
            .@"enum" => {
                const number = try reader.get(u32, shapes);
                for (std.enums.values(T)) |tag| if (@backingInt(tag) == number) return tag;
                return error.BadMessage;
            },
            .optional => |info| return if (try reader.get(bool, shapes)) try reader.get(info.child, shapes) else null,
            .array => |info| {
                if (comptime isNumber(info.child)) return std.mem.bytesToValue(T, try reader.readBytes(@sizeOf(T)));
                var value: T = undefined;
                for (&value) |*slot| slot.* = try reader.get(info.child, shapes);
                return value;
            },
            .pointer => |info| {
                const count = try reader.get(u32, shapes);
                if (comptime isNumber(info.child)) {
                    const from = try reader.readBytes(std.math.mul(usize, count, @sizeOf(info.child)) catch return error.BadMessage);
                    const list = try reader.arena.alloc(info.child, count);
                    @memcpy(std.mem.sliceAsBytes(list), from);
                    return list;
                }
                // Every item takes at least one byte.
                if (count > reader.remaining.len) return error.BadMessage;
                const list = try reader.arena.alloc(info.child, count);
                for (list) |*slot| slot.* = try reader.get(info.child, shapes);
                return list;
            },
            .@"struct" => {
                if (comptime isList(T)) {
                    const items = try reader.get([]const std.meta.Elem(@FieldType(T, "items")), shapes);
                    return .fromOwnedSlice(@constCast(items));
                }
                var value: T = undefined;
                inline for (@typeInfo(T).@"struct".field_names) |name| {
                    @field(value, name) = try reader.get(@FieldType(T, name), shapes);
                }
                return value;
            },
            .@"union" => switch (try reader.get(std.meta.Tag(T), shapes)) {
                inline else => |tag| return @unionInit(T, @tagName(tag), try reader.get(@FieldType(T, @tagName(tag)), shapes)),
            },
            else => @compileError("cannot be received: " ++ @typeName(T)),
        }
    }
};
