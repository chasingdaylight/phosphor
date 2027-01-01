//! The constellation figures: chains of stars from `../data/figures.txt`,
//! still (`constori`) and moving (`constorip`), and all 88 at once
//! (`const88`, `const88p`). Which stars they join is entered by hand; the
//! places of the stars are from `sky/Stars.zig`. See `../data/sources.md`.
const std = @import("std");
const Model = @import("../model/Model.zig");
const Stars = @import("../sky/Stars.zig");
const Pen = @import("Pen.zig");
const star_fields = @import("star_fields.zig");

const Error = error{OutOfMemory};

const prefix = "const";
const moving_suffix = "p";
const all_suffix = "88";

/// Figures that are not constellations, so not in `const88`.
pub const non_constellations = [_][]const u8{ "dip", "ldp", "str", "wtr", "wcr" };

/// Without their prefix, in the order of the file.
pub const list = figures: {
    @setEvalBranchQuota(1_000_000);
    var found: []const []const u8 = &.{};
    var chains: ChainReader = .init;
    while (chains.next()) |chain| {
        if (found.len > 0 and std.mem.eql(u8, found[found.len - 1], chain.figure)) continue;
        found = found ++ .{chain.figure};
    }
    break :figures found;
};

/// Model names.
pub const names = all: {
    @setEvalBranchQuota(10_000);
    var made: []const []const u8 = &.{};
    for (list ++ .{all_suffix}) |figure| made = made ++ .{ prefix ++ figure, prefix ++ figure ++ moving_suffix };
    break :all made;
};

pub const Chain = struct {
    figure: []const u8,
    /// For `Stars.find`.
    stars: std.mem.SplitIterator(u8, .sequence),
};

/// The chains of the file, those of a figure in sequence.
pub const ChainReader = struct {
    lines: std.mem.TokenIterator(u8, .any),

    pub const init: ChainReader = .{ .lines = std.mem.tokenizeAny(u8, @embedFile("../data/figures.txt"), "\r\n") };

    pub fn next(chains: *ChainReader) ?Chain {
        while (chains.lines.next()) |line| {
            if (line[0] == '#') continue;
            const figure, const stars = std.mem.cut(u8, line, ": ") orelse continue;
            return .{ .figure = figure, .stars = std.mem.splitSequence(u8, stars, ", ") };
        }
        return null;
    }
};

/// Null for an unknown name.
pub fn make(gpa: std.mem.Allocator, stars: *const Stars, name: []const u8) Error!?Model {
    const index = for (names, 0..) |it, i| {
        if (std.ascii.eqlIgnoreCase(it, name)) break i;
    } else return null;
    // Each figure has two names; the second is the moving one.
    const figure = if (index / 2 < list.len) list[index / 2] else null;
    return try draw(gpa, stars, figure, index % 2 == 1);
}

/// All constellations if `figure` is null.
fn draw(gpa: std.mem.Allocator, stars: *const Stars, figure: ?[]const u8, moves: bool) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    pen.model.parametric = moves;
    var chains: ChainReader = .init;
    while (chains.next()) |chain| {
        if (if (figure) |one| !std.mem.eql(u8, one, chain.figure) else isNonConstellation(chain.figure)) continue;
        var star_names = chain.stars;
        var begins = true;
        while (star_names.next()) |star_name| {
            // A star missing in the table breaks the chain.
            const star = stars.find(star_name) orelse {
                begins = true;
                continue;
            };
            try if (begins) pen.move(star.place) else pen.draw(star.place);
            begins = false;
            if (moves) pen.records.items[pen.records.items.len - 1].delta = .{ .pos = star_fields.driftOffset(star), .brightness = 0 };
        }
    }
    return pen.finish();
}

fn isNonConstellation(figure: []const u8) bool {
    return for (non_constellations) |it| {
        if (std.mem.eql(u8, it, figure)) break true;
    } else false;
}
