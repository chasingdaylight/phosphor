//! The names of the stars after the first, and the languages of all.
const std = @import("std");
const Csv = @import("../sky/Csv.zig");
const StarTable = @import("StarTable.zig");

pub const Error = error{ OutOfMemory, UnknownLanguage, NoSuchOtherName };

/// A language and how it is abbreviated.
pub const Language = struct { name: []const u8, short: []const u8 };

/// A name after the first, with its meaning and the abbreviations of its
/// languages if they are known.
pub const OtherName = struct { name: []const u8, meaning: []const u8 = "", languages: []const []const u8 = &.{} };

/// The abbreviations of the languages of each first name.
pub const FirstTags = std.StringHashMapUnmanaged([]const []const u8);

pub fn languages(arena: std.mem.Allocator) error{OutOfMemory}![]const Language {
    var found: std.ArrayList(Language) = .empty;
    var csv: Csv = .init(@embedFile("../data/star_table/languages.csv"));
    while (csv.next()) try found.append(arena, .{ .name = csv.text("language"), .short = csv.text("abbreviation") });
    return found.items;
}

/// The abbreviations of the languages of a row, which has `; ` between two.
fn tags(arena: std.mem.Allocator, csv: *const Csv, known_languages: []const Language) Error![]const []const u8 {
    var found: std.ArrayList([]const u8) = .empty;
    var language_names = std.mem.splitSequence(u8, csv.text("language"), "; ");
    while (language_names.next()) |name| {
        const language = for (known_languages) |it| {
            if (std.mem.eql(u8, it.name, name)) break it;
        } else {
            std.log.err("line {d}: the language {s} is not in languages.csv", .{ csv.line, name });
            return error.UnknownLanguage;
        };
        try found.append(arena, language.short);
    }
    return found.items;
}

pub fn firstTags(arena: std.mem.Allocator, known_languages: []const Language) Error!FirstTags {
    var found: FirstTags = .empty;
    var csv: Csv = .init(@embedFile("../data/star_table/star_meanings.csv"));
    while (csv.next()) try found.put(arena, csv.text("name"), try tags(arena, &csv, known_languages));
    return found;
}

/// The names of each star after the first, by HR number.
pub fn otherNames(arena: std.mem.Allocator, stars: *const StarTable, known_languages: []const Language) Error!std.AutoHashMapUnmanaged(u32, []OtherName) {
    var found: std.AutoHashMapUnmanaged(u32, []OtherName) = .empty;
    for (stars.all) |star| {
        const others = try arena.alloc(OtherName, star.other_names.len);
        for (others, star.other_names) |*other, name| other.* = .{ .name = name };
        try found.put(arena, star.hr, others);
    }
    var csv: Csv = .init(@embedFile("../data/star_table/other_meanings.csv"));
    while (csv.next()) {
        const others: []OtherName = found.get(csv.integer("hr")) orelse &.{};
        const other = for (others) |*it| {
            if (std.mem.eql(u8, it.name, csv.text("name"))) break it;
        } else {
            std.log.err("HR {s} has no other name {s}", .{ csv.text("hr"), csv.text("name") });
            return error.NoSuchOtherName;
        };
        other.meaning = csv.text("meaning");
        other.languages = try tags(arena, &csv, known_languages);
    }
    return found;
}
