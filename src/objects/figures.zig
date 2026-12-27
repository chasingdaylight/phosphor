//! The figures of the constellations: chains of stars from
//! `../data/figures.txt`, still (`constori`) and moving (`constorip`), and all
//! 88 at once (`const88`, `const88p`). Which stars they join is entered by
//! hand; where those are is from `sky/Stars.zig`. See `../data/sources.md`.
const std = @import("std");
const Model = @import("../model/Model.zig");
const Stars = @import("../sky/Stars.zig");
const Pen = @import("Pen.zig");
const star_fields = @import("star_fields.zig");

const Error = error{OutOfMemory};

const prefix = "const";
const moving = "p";
const together = "88";

/// The figures that are no constellation, so not in `const88`.
pub const others = [_][]const u8{ "dip", "ldp", "str", "wtr", "wcr" };

/// Without their prefix, in the order of the file.
pub const list = figures: {
    @setEvalBranchQuota(1_000_000);
    var found: []const []const u8 = &.{};
    var chains: Chains = .init;
    while (chains.next()) |chain| {
        if (found.len > 0 and std.mem.eql(u8, found[found.len - 1], chain.figure)) continue;
        found = found ++ .{chain.figure};
    }
    break :figures found;
};

/// Of the models.
pub const names = all: {
    @setEvalBranchQuota(10_000);
    var made: []const []const u8 = &.{};
    for (list ++ .{together}) |figure| made = made ++ .{ prefix ++ figure, prefix ++ figure ++ moving };
    break :all made;
};

pub const Chain = struct {
    figure: []const u8,
    /// For `Stars.find`.
    stars: std.mem.SplitIterator(u8, .sequence),
};

/// The chains of the file, those of a figure one after the other.
pub const Chains = struct {
    lines: std.mem.TokenIterator(u8, .any),

    pub const init: Chains = .{ .lines = std.mem.tokenizeAny(u8, @embedFile("../data/figures.txt"), "\r\n") };

    pub fn next(chains: *Chains) ?Chain {
        while (chains.lines.next()) |line| {
            if (line[0] == '#') continue;
            const figure, const stars = std.mem.cut(u8, line, ": ") orelse continue;
            return .{ .figure = figure, .stars = std.mem.splitSequence(u8, stars, ", ") };
        }
        return null;
    }
};

/// Null if there is none of that name.
pub fn make(gpa: std.mem.Allocator, stars: *const Stars, name: []const u8) Error!?Model {
    const index = for (names, 0..) |it, i| {
        if (std.ascii.eqlIgnoreCase(it, name)) break i;
    } else return null;
    // Each figure has two names, the second one for the moving one.
    const figure = if (index / 2 < list.len) list[index / 2] else null;
    return try draw(gpa, stars, figure, index % 2 == 1);
}

/// All constellations if `figure` is null.
fn draw(gpa: std.mem.Allocator, stars: *const Stars, figure: ?[]const u8, moves: bool) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    pen.model.parametric = moves;
    var chains: Chains = .init;
    while (chains.next()) |chain| {
        if (if (figure) |one| !std.mem.eql(u8, one, chain.figure) else isOther(chain.figure)) continue;
        var words = chain.stars;
        var begins = true;
        while (words.next()) |word| {
            // Where a table lacks a star, the chain is broken.
            const star = stars.find(word) orelse {
                begins = true;
                continue;
            };
            try if (begins) pen.move(star.place) else pen.draw(star.place);
            begins = false;
            if (moves) pen.records.items[pen.records.items.len - 1].delta = .{ .pos = star_fields.drifted(star), .brightness = 0 };
        }
    }
    return pen.finish();
}

fn isOther(figure: []const u8) bool {
    return for (others) |it| {
        if (std.mem.eql(u8, it, figure)) break true;
    } else false;
}
