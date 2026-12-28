//! Keywords and their abbreviations: a word stands for the one keyword it is
//! a prefix of, among those valid at its position.
const std = @import("std");

pub const MatchError = error{ UnknownWord, AmbiguousWord };

pub const Verb = enum {
    adjust,
    advance,
    attitude,
    audio,
    backaway,
    body,
    buttons,
    clear,
    @"continue",
    date,
    declare,
    dials,
    diurnal,
    draw,
    end,
    erase,
    face,
    goto,
    include,
    initialize,
    lights,
    main,
    make,
    output,
    pause,
    play,
    pmoon,
    projector,
    psun,
    reset,
    save,
    set,
    show,
    stop,
    synchronize,
    tour,
};

/// The keywords of enum `E`.
pub fn namesOf(comptime E: type) []const []const u8 {
    return comptime blk: {
        const tags = std.enums.values(E);
        var names: [tags.len][]const u8 = undefined;
        for (&names, tags) |*name, tag| name.* = @tagName(tag);
        const result = names;
        break :blk &result;
    };
}

/// The keyword of enum `E` that `word` abbreviates, ignoring case. A word
/// longer than a keyword also matches it (`definitions`).
pub fn match(comptime E: type, word: []const u8) MatchError!E {
    var found: ?E = null;
    var count: usize = 0;
    for (std.enums.values(E)) |tag| {
        const name = @tagName(tag);
        if (std.ascii.eqlIgnoreCase(name, word)) return tag;
        if (std.ascii.startsWithIgnoreCase(name, word)) {
            found = tag;
            count += 1;
        }
    }
    if (count == 1) return found.?;
    if (count > 1) return error.AmbiguousWord;
    for (std.enums.values(E)) |tag| {
        if (std.ascii.startsWithIgnoreCase(word, @tagName(tag))) return tag;
    }
    return error.UnknownWord;
}
