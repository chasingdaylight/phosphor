//! A Digistar II model: dots and polylines with a brightness each.
//! Positions are right-handed, in light-years; +z is the north
//! celestial pole and +x is right ascension 0.
const std = @import("std");

const Model = @This();

/// Meters, as a Digistar II has it.
pub const light_year = 9.460528404879359e15;

/// The reference frame a model is drawn in by default.
pub const Frame = enum { unset, stellar, galactic, precess, obstinate };

pub const Kind = enum { dot, move, draw };

pub const Point = struct {
    pos: [3]f64,
    brightness: f32,
};

pub const Record = struct {
    kind: Kind,
    point: Point,
    /// What parameter u = 1 adds to the point, in a parametric model.
    delta: ?Point = null,
};

pub const Counts = struct { dots: usize = 0, moves: usize = 0, draws: usize = 0 };

arena: std.heap.ArenaAllocator,
records: []Record = &.{},
parametric: bool = false,
depth_cue: u2 = 0,
frame: Frame = .unset,
/// Brightness is the undecoded depth-cued encoding of a `.vl`.
raw_depth_brightness: bool = false,
author: []const u8 = "",
site: []const u8 = "",
library_id: []const u8 = "",
comments: []const []const u8 = &.{},
/// Data lines of a `.vla` that could not be read.
skipped_lines: u32 = 0,

pub fn init(gpa: std.mem.Allocator) Model {
    return .{ .arena = .init(gpa) };
}

pub fn deinit(model: *Model) void {
    model.arena.deinit();
}

pub fn counts(model: *const Model) Counts {
    var result: Counts = .{};
    for (model.records) |record| switch (record.kind) {
        .dot => result.dots += 1,
        .move => result.moves += 1,
        .draw => result.draws += 1,
    };
    return result;
}

/// A left-handed position in meters (`.vl`, `LEFT` `.vla`) as
/// right-handed light-years.
pub fn fromLeftMeters(v: [3]f64) [3]f64 {
    return .{ v[0] / light_year, v[2] / light_year, v[1] / light_year };
}
