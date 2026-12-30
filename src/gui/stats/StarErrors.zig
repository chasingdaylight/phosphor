//! How far off the built-in stars are, from the `_error` columns of
//! `../../data/stars.csv`: rough steps, measured against ESA's Hipparcos.
const std = @import("std");
const greek = @import("../../constants/stars.zig").greek;
const Csv = @import("../../sky/Csv.zig");

const StarErrors = @This();

pub const Kind = enum {
    place,
    distance,
    light,
    motion,

    fn column(kind: Kind) []const u8 {
        return switch (kind) {
            .place => "angles_error",
            .distance => "distance_error",
            .light => "magnitude_error",
            .motion => "motion_error",
        };
    }

    /// Each step covers errors above the step before it, up to itself; the last
    /// also covers all beyond it.
    pub fn steps(kind: Kind) []const u16 {
        return if (kind == .place) &.{ 1, 2, 5, 10, 25, 50 } else &.{ 5, 10, 25, 50, 100, 250, 1000 };
    }

    pub fn unit(kind: Kind) []const u8 {
        return if (kind == .place) "arc sec" else "%";
    }
};

pub const Row = struct {
    name: []const u8,
    magnitude: f64,
    /// Null where Hipparcos has no reliable value.
    errors: std.EnumArray(Kind, ?u16),
    /// From 0 (best) to 100.
    score: ?u16,

    fn errorFor(row: *const Row, kind: ?Kind) ?u16 {
        return if (kind) |one| row.errors.get(one) else row.score;
    }
};

rows: []const Row,

pub fn init(arena: std.mem.Allocator) error{OutOfMemory}!StarErrors {
    var rows: std.ArrayList(Row) = .empty;
    var csv: Csv = .init(@embedFile("../../data/stars.csv"));
    while (csv.next()) {
        var errors: std.EnumArray(Kind, ?u16) = .initFill(null);
        for (std.enums.values(Kind)) |kind| errors.set(kind, step(&csv, kind.column()));
        try rows.append(arena, .{ .name = try nameOf(arena, &csv), .magnitude = csv.number("vmag") orelse 0, .errors = errors, .score = step(&csv, "error_score") });
    }
    return .{ .rows = rows.items };
}

fn step(csv: *const Csv, column: []const u8) ?u16 {
    return std.fmt.parseInt(u16, csv.text(column), 10) catch null;
}

/// The English name, else the letter or number in the constellation, else the
/// number in the Bright Star Catalogue.
fn nameOf(arena: std.mem.Allocator, csv: *const Csv) error{OutOfMemory}![]const u8 {
    if (csv.text("name").len > 0) return csv.text("name");
    const constellation = csv.text("constellation");
    const bayer = csv.integer("bayer");
    if (constellation.len > 0 and bayer > 0 and bayer <= greek.len) {
        const letter = greek[bayer - 1];
        return arena.print("{c}{s}{s} {s}", .{ std.ascii.toUpper(letter[0]), letter[1..], csv.text("bayer_index"), constellation });
    }
    if (constellation.len > 0 and csv.integer("flamsteed") > 0) return arena.print("{d} {s}", .{ csv.integer("flamsteed"), constellation });
    return arena.print("HR {d}", .{csv.integer("hr")});
}

/// Number of stars with this error.
pub fn count(errors: *const StarErrors, kind: Kind, error_step: ?u16) usize {
    var found: usize = 0;
    for (errors.rows) |*row| found += @intFromBool(row.errors.get(kind) == error_step);
    return found;
}

/// Stars with the largest error, or the highest score if `kind` is null. Ties
/// put the brighter star first.
pub fn worst(errors: *const StarErrors, arena: std.mem.Allocator, kind: ?Kind, max_count: usize) error{OutOfMemory}![]const Row {
    var rated: std.ArrayList(Row) = .empty;
    for (errors.rows) |row| if (row.errorFor(kind) != null) try rated.append(arena, row);
    std.mem.sort(Row, rated.items, kind, isWorse);
    return rated.items[0..@min(max_count, rated.items.len)];
}

fn isWorse(kind: ?Kind, a: Row, b: Row) bool {
    const one, const two = .{ a.errorFor(kind).?, b.errorFor(kind).? };
    return if (one != two) one > two else a.magnitude < b.magnitude;
}
