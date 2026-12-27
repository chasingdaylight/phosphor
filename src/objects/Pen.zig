//! Draws a model: dots and lines in light years, right-handed, +z the
//! north celestial pole.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const Model = @import("../model/Model.zig");
const vec = @import("../render/vec.zig");
const glyphs = @import("../show/glyphs.zig");

const Pen = @This();
const Error = error{OutOfMemory};

pub const meter = 1.0 / physical.light_year;

model: Model,
records: std.ArrayList(Model.Record) = .empty,
brightness: f32 = 1,

/// Ends with `finish`, or `drop` after an error.
pub fn init(gpa: std.mem.Allocator) Pen {
    return .{ .model = .init(gpa) };
}

pub fn drop(pen: *Pen) void {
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

/// A line that has no length at parameter 0 and ends at `to` at 1.
pub fn growing(pen: *Pen, from: vec.Vec, to: vec.Vec) Error!void {
    pen.model.parametric = true;
    try pen.line(from, from);
    const added = pen.records.items[pen.records.items.len - 2 ..];
    added[0].delta = .{ .pos = .{ 0, 0, 0 }, .brightness = 0 };
    added[1].delta = .{ .pos = vec.sub(to, from), .brightness = 0 };
}

/// A circle or a part of it: from `center` along `u` at the angle 0, along
/// `v` a quarter turn later. In radians.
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

/// A flat text whose middle is at `center`. `right` is as long as a letter
/// is wide, with the gap after it; `up` as it is high.
pub fn write(pen: *Pen, text: []const u8, center: vec.Vec, right: vec.Vec, up: vec.Vec) Error!void {
    var strokes: glyphs.Strokes = .{ .text = text };
    const middle = @as(f64, @floatFromInt(text.len)) / 2;
    while (strokes.next()) |it| {
        const place = vec.add(center, vec.add(vec.scale(right, it.x - middle), vec.scale(up, it.z - 0.5)));
        try if (it.begins) pen.move(place) else pen.draw(place);
    }
}

/// Unit vector to a right ascension and a declination, or the longitude and
/// latitude of any such grid, in radians.
pub fn direction(longitude: f64, latitude: f64) vec.Vec {
    return .{ @cos(latitude) * @cos(longitude), @cos(latitude) * @sin(longitude), @sin(latitude) };
}
