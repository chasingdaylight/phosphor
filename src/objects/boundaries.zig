//! The constellation borders, `boundori` and so on, and all 88 at once,
//! `bound88`: the lines of `../data/boundaries.txt`, as far away as the grid
//! lines. They do not follow the stars, so none of them moves.
const std = @import("std");
const Model = @import("../model/Model.zig");
const vec = @import("../render/vec.zig");
const Pen = @import("Pen.zig");
const figures = @import("figures.zig");
const distance = @import("../constants/grids.zig").distance;

const prefix = "bound";
const all_suffix = "88";

/// Model names. The constellations have the names of their figures.
pub const names = all: {
    @setEvalBranchQuota(10_000);
    var made: []const []const u8 = &.{};
    for (figures.list[0 .. figures.list.len - figures.non_constellations.len]) |figure| made = made ++ .{prefix ++ figure};
    break :all made ++ .{prefix ++ all_suffix};
};

/// Null for an unknown name.
pub fn make(gpa: std.mem.Allocator, name: []const u8) error{OutOfMemory}!?Model {
    const known = for (names) |it| {
        if (std.ascii.eqlIgnoreCase(it, name)) break it[prefix.len..];
    } else return null;
    return try draw(gpa, if (std.mem.eql(u8, known, all_suffix)) null else known);
}

/// If `constellation` is null, all borders, each once.
fn draw(gpa: std.mem.Allocator, constellation: ?[]const u8) error{OutOfMemory}!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    var borders: BorderReader = .init;
    while (borders.next()) |border| {
        if (constellation) |one| {
            for (border.between) |it| {
                if (std.mem.eql(u8, it, one)) break;
            } else continue;
        }
        var points = border.points;
        var begins = true;
        while (points.next()) |point| {
            const place = placeOf(point) orelse continue;
            try if (begins) pen.move(place) else pen.draw(place);
            begins = false;
        }
    }
    return pen.finish();
}

fn placeOf(point: []const u8) ?vec.Vec {
    const ascension, const declination = std.mem.cutScalar(u8, point, ' ') orelse return null;
    return vec.scale(vec.direction(angle(ascension) orelse return null, angle(declination) orelse return null), distance.lines);
}

fn angle(word: []const u8) ?f64 {
    return std.math.degreesToRadians(std.fmt.parseFloat(f64, word) catch return null);
}

/// Points joined by lines, between two constellations.
pub const Border = struct {
    between: [2][]const u8,
    /// Right ascension and declination of each, in degrees.
    points: std.mem.SplitIterator(u8, .sequence),
};

/// The borders of the file.
pub const BorderReader = struct {
    lines: std.mem.TokenIterator(u8, .any),

    pub const init: BorderReader = .{ .lines = std.mem.tokenizeAny(u8, @embedFile("../data/boundaries.txt"), "\r\n") };

    pub fn next(borders: *BorderReader) ?Border {
        while (borders.lines.next()) |line| {
            if (line[0] == '#') continue;
            const both, const points = std.mem.cut(u8, line, ": ") orelse continue;
            const first, const second = std.mem.cutScalar(u8, both, ' ') orelse continue;
            return .{ .between = .{ first, second }, .points = std.mem.splitSequence(u8, points, ", ") };
        }
        return null;
    }
};
