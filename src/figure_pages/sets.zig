//! Sets of constellation figures: of each figure the lines, as pairs of HR
//! numbers.
const std = @import("std");
const figure_pages_constants = @import("../constants/figure_pages.zig");
const ChainReader = @import("../objects/figures.zig").ChainReader;
const StarTable = @import("StarTable.zig");

/// Two stars, the lower HR number first.
pub const Line = [2]u32;
/// The stars that the lines of a figure join, in sequence.
pub const Chains = std.array_hash_map.String(std.ArrayList([]const u32));
/// The lines of each figure, each once, in order.
pub const Lines = std.array_hash_map.String([]const Line);
/// A set and its name.
pub const Set = struct {
    name: []const u8,
    lines: Lines,

    /// The lines of a figure; none if the set lacks it.
    pub fn of(set: Set, figure: []const u8) []const Line {
        return set.lines.get(figure) orelse &.{};
    }
};

/// The name of the figure of a constellation.
pub fn figureName(arena: std.mem.Allocator, constellation: []const u8) error{OutOfMemory}![]const u8 {
    const name = try std.ascii.allocLowerString(arena, constellation);
    for (figure_pages_constants.renamed) |pair| {
        if (std.mem.eql(u8, pair[0], name)) return pair[1];
    }
    return name;
}

/// The chains of the built-in figures.
pub fn builtIn(arena: std.mem.Allocator, stars: *const StarTable) error{ OutOfMemory, StarNotInTable }!Chains {
    var reader: ChainReader = .init;
    return read(arena, stars, &reader);
}

/// The chains of a text like `../data/figures.txt`.
pub fn fromText(arena: std.mem.Allocator, stars: *const StarTable, text: []const u8) error{ OutOfMemory, StarNotInTable }!Chains {
    var reader: ChainReader = .{ .lines = std.mem.tokenizeAny(u8, text, "\r\n") };
    return read(arena, stars, &reader);
}

fn read(arena: std.mem.Allocator, stars: *const StarTable, reader: *ChainReader) error{ OutOfMemory, StarNotInTable }!Chains {
    var chains: Chains = .empty;
    while (reader.next()) |chain| {
        var found: std.ArrayList(u32) = .empty;
        var star_names = chain.stars;
        while (star_names.next()) |star_name| {
            const star = stars.find(star_name) orelse {
                std.log.err("figure {s}: the star {s} is not in the table", .{ chain.figure, star_name });
                return error.StarNotInTable;
            };
            try found.append(arena, star.hr);
        }
        const entry = try chains.getOrPutValue(arena, chain.figure, .empty);
        try entry.value_ptr.append(arena, found.items);
    }
    return chains;
}

/// The lines of the chains, each once; to the stars that are meant, unless
/// the set is `exact`.
pub fn linesOfChains(arena: std.mem.Allocator, stars: *const StarTable, chains: Chains, exact: bool) error{OutOfMemory}!Lines {
    var found: Lines = .empty;
    for (chains.keys(), chains.values()) |figure, figure_chains| {
        var ends: std.ArrayList(u32) = .empty;
        for (figure_chains.items) |chain| {
            for (chain) |hr| {
                if (std.mem.findScalar(u32, ends.items, hr) == null) try ends.append(arena, hr);
            }
        }
        var lines: std.ArrayList(Line) = .empty;
        for (figure_chains.items) |chain| {
            for (1..@max(chain.len, 1)) |i| {
                const a = if (exact) chain[i - 1] else stars.intendedStar(stars.by_hr.get(chain[i - 1]).?, ends.items).hr;
                const b = if (exact) chain[i] else stars.intendedStar(stars.by_hr.get(chain[i]).?, ends.items).hr;
                if (a != b) try lines.append(arena, .{ @min(a, b), @max(a, b) });
            }
        }
        std.mem.sort(Line, lines.items, {}, before);
        var kept: usize = 0;
        for (lines.items) |line| {
            if (kept > 0 and std.meta.eql(lines.items[kept - 1], line)) continue;
            lines.items[kept] = line;
            kept += 1;
        }
        try found.put(arena, figure, lines.items[0..kept]);
    }
    return found;
}

fn before(_: void, a: Line, b: Line) bool {
    return if (a[0] != b[0]) a[0] < b[0] else a[1] < b[1];
}
