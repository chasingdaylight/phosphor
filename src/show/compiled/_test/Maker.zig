//! Makes small compiled shows for tests.
const std = @import("std");
const compiled_show = @import("../../../constants/compiled_show.zig");

const Maker = @This();

arena: std.mem.Allocator,
bytes: std.ArrayList(u8) = .empty,
count: u32 = 0,
/// The number of the last declared global.
globals: u32 = 0,

const Operand = union(enum) { word: u32, float: f32, text: []const u8 };

pub fn init(arena: std.mem.Allocator) !Maker {
    var maker: Maker = .{ .arena = arena };
    try maker.bytes.appendNTimes(arena, 0, compiled_show.file.header_size);
    return maker;
}

fn put(maker: *Maker, value: u32) !void {
    var word: [4]u8 = undefined;
    std.mem.writeInt(u32, &word, value, .big);
    try maker.bytes.appendSlice(maker.arena, &word);
}

pub fn record(maker: *Maker, time: f32, command: u32, operands: []const Operand) !void {
    const start = maker.bytes.items.len;
    try maker.put(0);
    try maker.put(@bitCast(time));
    try maker.put(command);
    try maker.put(0);
    for (operands) |operand| switch (operand) {
        .word => |value| try maker.put(value),
        .float => |value| try maker.put(@bitCast(value)),
        .text => |words| {
            try maker.bytes.appendSlice(maker.arena, words);
            try maker.bytes.append(maker.arena, 0);
        },
    };
    while ((maker.bytes.items.len - start) % 8 != 0 or maker.bytes.items.len - start < compiled_show.size.min) try maker.bytes.append(maker.arena, 0);
    std.mem.writeInt(u32, maker.bytes.items[start..][0..4], @intCast(maker.bytes.items.len - start), .big);
    maker.count += 1;
}

const global_table: u32 = @bitCast(@as(i32, -2));

pub fn declare(maker: *Maker, time: f32, name: []const u8) !void {
    maker.globals += 1;
    try maker.record(time, 8, &.{ .{ .word = global_table }, .{ .word = maker.globals }, .{ .text = name } });
}

pub fn brightness(maker: *Maker, time: f32, object: u32, value: u32, until: f32) !void {
    try maker.record(time, 0, &.{ .{ .word = global_table }, .{ .word = object }, .{ .word = 1 }, .{ .word = value }, .{ .float = until } });
}

pub fn draw(maker: *Maker, time: f32, object: u32) !void {
    try maker.record(time, 10, &.{ .{ .word = 0 }, .{ .word = global_table }, .{ .word = object } });
}

pub fn end(maker: *Maker, time: f32) !void {
    try maker.record(time, 11, &.{});
}

pub fn finish(maker: *Maker) ![]u8 {
    try maker.bytes.appendNTimes(maker.arena, 0, 8);
    const bytes = maker.bytes.items;
    std.mem.writeInt(u32, bytes[0..4], compiled_show.file.magic, .big);
    std.mem.writeInt(u32, bytes[4..8], @intCast(bytes.len), .big);
    std.mem.writeInt(u32, bytes[8..12], maker.count, .big);
    return bytes;
}
