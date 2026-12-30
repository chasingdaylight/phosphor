//! Draws a model: dots and lines in light years, right-handed, with +z toward
//! the north celestial pole.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const Model = @import("../model/Model.zig");
const vec = @import("../render/vec.zig");
const letters = @import("letters.zig");

const Pen = @This();
const Error = error{OutOfMemory};

pub const meter = 1.0 / physical.light_year;

model: Model,
records: std.ArrayList(Model.Record) = .empty,
brightness: f32 = 1,

/// End with `finish`, or with `deinit` after an error.
pub fn init(gpa: std.mem.Allocator) Pen {
    return .{ .model = .init(gpa) };
}

pub fn deinit(pen: *Pen) void {
    pen.model.deinit();
}

pub fn finish(pen: *Pen) Model {
    pen.model.records = pen.records.items;
    return pen.model;
}

fn add(pen: *Pen, kind: Model.Kind, place: vec.Vec) Error!void {
    try pen.records.append(pen.model.arena.allocator(), .{ .kind = kind, .point = .{ .pos = place, .brightness = pen.brightness } });
}

pub fn dot(pen: *Pen, place: vec.Vec) Error!void {
    try pen.add(.dot, place);
}

pub fn move(pen: *Pen, place: vec.Vec) Error!void {
    try pen.add(.move, place);
}

pub fn draw(pen: *Pen, place: vec.Vec) Error!void {
    try pen.add(.draw, place);
}

pub fn line(pen: *Pen, from: vec.Vec, to: vec.Vec) Error!void {
    try pen.move(from);
    try pen.draw(to);
}

/// A line with no length at parameter 0 that ends at `to` at 1.
pub fn growing(pen: *Pen, from: vec.Vec, to: vec.Vec) Error!void {
    pen.model.parametric = true;
    try pen.line(from, from);
    const added = pen.records.items[pen.records.items.len - 2 ..];
    added[0].delta = .{ .pos = .{ 0, 0, 0 }, .brightness = 0 };
    added[1].delta = .{ .pos = vec.sub(to, from), .brightness = 0 };
}

/// A circle or a part of it, in radians: from `center` along `u` at the angle
/// 0, along `v` a quarter turn later.
pub fn arc(pen: *Pen, center: vec.Vec, u: vec.Vec, v: vec.Vec, from: f64, to: f64, pieces: usize) Error!void {
    for (0..pieces + 1) |i| {
        const angle = from + (to - from) * @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(pieces));
        const place = vec.add(center, vec.add(vec.scale(u, @cos(angle)), vec.scale(v, @sin(angle))));
        try if (i == 0) pen.move(place) else pen.draw(place);
    }
}

pub fn circle(pen: *Pen, center: vec.Vec, u: vec.Vec, v: vec.Vec, pieces: usize) Error!void {
    try pen.arc(center, u, v, 0, std.math.tau, pieces);
}

/// A flat text with its middle at `center`. `right` is as long as the step
/// from one letter to the next, `up` as the height of a capital.
pub fn write(pen: *Pen, text: []const u8, center: vec.Vec, right: vec.Vec, up: vec.Vec) Error!void {
    const middle = @as(f64, @floatFromInt(text.len - 1)) / 2;
    const unit = vec.length(up) / letters.height;
    const across = vec.scale(right, unit / vec.length(right));
    for (text, 0..) |char, i| {
        const origin = vec.add(center, vec.scale(right, @as(f64, @floatFromInt(i)) - middle));
        var points = letters.pointsOf(char);
        while (points.next()) |it| {
            const place = vec.add(origin, vec.add(vec.scale(across, it.x), vec.scale(up, it.y / letters.height - 0.5)));
            try if (it.begins) pen.move(place) else pen.draw(place);
        }
    }
}
