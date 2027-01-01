//! Steps through the words of a line and remembers where it stopped.
const std = @import("std");
const physical = @import("../../constants/physical.zig");
const lex = @import("../lex.zig");
const value = @import("../value.zig");
const keywords = @import("../keywords.zig");

const Cursor = @This();

pub const Error = keywords.MatchError || error{ MissingWord, BadValue };

/// What a word of a line was read as.
pub const Role = enum { keyword, number, name, unread };

/// Why a line is refused.
pub const Fault = struct {
    err: Error,
    /// The word at fault, a slice of the line; null if one is missing.
    word: ?[]const u8,
    /// The keywords that could stand there; empty if it is not a keyword.
    expected: []const []const u8,
};

words: []const []const u8,
at: usize = 0,
/// The path glued to a keyword (`pi/digistar/x`), to be read next.
glued: ?[]const u8 = null,
/// The word read last, and what could have stood there.
last: ?[]const u8 = null,
expected: []const []const u8 = &.{},
/// One per word, or empty if not wanted.
roles: []Role = &.{},

pub fn next(cursor: *Cursor) Error![]const u8 {
    return cursor.consume(.name, &.{});
}

pub fn consume(cursor: *Cursor, role: Role, expected: []const []const u8) Error![]const u8 {
    cursor.expected = expected;
    cursor.last = null;
    if (cursor.glued) |path| {
        cursor.glued = null;
        cursor.last = path;
        return path;
    }
    if (cursor.at >= cursor.words.len) return error.MissingWord;
    cursor.last = cursor.words[cursor.at];
    if (cursor.at < cursor.roles.len) cursor.roles[cursor.at] = role;
    cursor.at += 1;
    return cursor.last.?;
}

pub fn keyword(cursor: *Cursor, comptime E: type) Error!E {
    const word = try cursor.consume(.keyword, keywords.namesOf(E));
    const slash = std.mem.findScalar(u8, word, '/') orelse return keywords.match(E, word);
    cursor.glued = word[slash..];
    return keywords.match(E, word[0..slash]);
}

/// Consumes `word` (or a prefix of it) if it comes next.
pub fn accept(cursor: *Cursor, comptime word: []const u8) bool {
    if (cursor.at >= cursor.words.len) return false;
    const found = cursor.words[cursor.at];
    if (!std.ascii.isAlphabetic(found[0]) or !std.ascii.startsWithIgnoreCase(word, found)) return false;
    if (cursor.at < cursor.roles.len) cursor.roles[cursor.at] = .keyword;
    cursor.at += 1;
    return true;
}

pub fn number(cursor: *Cursor) Error!f64 {
    return value.number(try cursor.consume(.number, &.{})) orelse error.BadValue;
}

pub fn angle(cursor: *Cursor) Error!f64 {
    return value.angle(try cursor.consume(.number, &.{})) orelse error.BadValue;
}

/// The fraction is dropped.
pub fn integer(cursor: *Cursor) Error!f64 {
    return @trunc(try cursor.number());
}

/// Three angles, the first in hours if `hours`. Each is wrapped to within
/// half a turn, unless they are rates.
pub fn angles(cursor: *Cursor, hours: bool, rate: bool) Error![3]f64 {
    var turn: [3]f64 = undefined;
    for (&turn, 0..) |*degrees, i| {
        degrees.* = try cursor.angle() * @as(f64, if (hours and i == 0) physical.degrees_per_hour else 1);
        if (!rate) degrees.* = value.wrapped(degrees.*);
    }
    return turn;
}

pub fn distance(cursor: *Cursor) Error!f64 {
    const first = cursor.at;
    _ = try cursor.consume(.number, &.{});
    cursor.at = first;
    defer if (cursor.roles.len > 0) @memset(cursor.roles[first..cursor.at], .number);
    return value.distance(cursor.words, &cursor.at) orelse error.BadValue;
}

pub fn small(cursor: *Cursor) Error!u8 {
    const n = try cursor.number();
    if (n < 0 or n > 255) return error.BadValue;
    return @intFromFloat(n);
}

pub fn atEnd(cursor: *const Cursor) bool {
    return cursor.at >= cursor.words.len;
}

/// Seconds, from `[m:]s`.
pub fn seconds(cursor: *Cursor) Error!f64 {
    return (lex.parseTime(try cursor.consume(.number, &.{})) orelse return error.BadValue).seconds;
}

/// The remaining words.
pub fn remaining(cursor: *Cursor, role: Role) []const []const u8 {
    const left = cursor.words[cursor.at..];
    if (cursor.roles.len > 0) @memset(cursor.roles[cursor.at..], role);
    cursor.at = cursor.words.len;
    return left;
}
