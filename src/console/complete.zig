//! Completion of a command line: what the word at the cursor could be, and
//! how it is written.
const std = @import("std");
const grammar = @import("grammar.zig");
const catalog = @import("../objects/catalog.zig");
const lex = @import("../show/lex.zig");
const Player = @import("../show/Player.zig");
const Library = @import("../show/Library.zig");

pub const Item = struct {
    /// What replaces the word at the cursor.
    text: []const u8,
    /// What the list shows.
    label: []const u8,
    kind: enum { keyword, qualifier, object, show, picture, folder },
};

pub const Result = struct {
    /// Where the word at the cursor starts.
    start: usize,
    items: []const Item = &.{},
    hint: []const u8 = "",
};

const Word = struct { start: usize, text: []const u8 };

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == ',';
}

/// The words before the cursor; the last is being typed and may be empty.
fn split(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![]const Word {
    var list: std.ArrayList(Word) = .empty;
    var i: usize = 0;
    while (true) {
        while (i < text.len and isSpace(text[i])) i += 1;
        const start = i;
        if (i < text.len and text[i] == '\'') {
            i = if (std.mem.findScalarPos(u8, text, i + 1, '\'')) |close| close + 1 else text.len;
            if (i == text.len and text[i - 1] != '\'') return &.{};
        }
        while (i < text.len and !isSpace(text[i])) i += 1;
        try list.append(arena, .{ .start = start, .text = text[start..i] });
        if (i >= text.len) return list.items;
    }
}

/// `text` is the line up to the cursor. The result lives in `arena`.
pub fn complete(arena: std.mem.Allocator, player: *Player, text: []const u8) error{OutOfMemory}!Result {
    var all = try split(arena, text);
    if (all.len == 0) return .{ .start = text.len };
    if (all.len > 1 and lex.parseTime(all[0].text) != null) all = all[1..];
    const word = all[all.len - 1];
    var before: std.ArrayList([]const u8) = .empty;
    for (all[0 .. all.len - 1]) |each| try before.append(arena, each.text);
    const place = placeOf(before.items, word);
    var list: List = .{ .arena = arena, .typed = place.typed, .prefix = place.prefix };
    for (place.next.keywords) |name| try list.add(name, name, if (place.prefix.len > 0) .qualifier else .keyword);
    if (place.next.objects) try listObjects(&list, player);
    if (place.next.files) |files| try listFiles(&list, player, files);
    return .{ .start = word.start, .items = try list.ranked(), .hint = place.next.hint };
}

const Place = struct {
    next: grammar.Next,
    typed: []const u8,
    /// Kept in front of the choice: `/`, or `100/`.
    prefix: []const u8 = "",
};

fn placeOf(before: []const []const u8, word: Word) Place {
    // The last qualifier, if one was begun, decides what follows.
    var at = before.len;
    while (at > 1) {
        at -= 1;
        const slash = std.mem.findScalarLast(u8, before[at], '/') orelse continue;
        const wants_file = grammar.after(before[0..at]).files != null;
        if (wants_file) break;
        const name = before[at][slash + 1 ..];
        if (name.len == 0 or !std.ascii.isAlphabetic(name[0])) break;
        if (at + 1 == before.len) {
            if (std.mem.findScalar(u8, word.text, '/')) |next| if (next == 0) break;
            return .{ .next = grammar.afterQualifier(name), .typed = word.text };
        }
        break;
    }
    const next = if (at < before.len and at > 1) grammar.Next{} else grammar.after(before);
    if (next.files == null and before.len > 0) {
        if (std.mem.findScalarLast(u8, word.text, '/')) |slash| return .{
            .next = .{ .keywords = grammar.qualifiers(before[0]) },
            .typed = word.text[slash + 1 ..],
            .prefix = word.text[0 .. slash + 1],
        };
    }
    return .{ .next = next, .typed = word.text };
}

const List = struct {
    arena: std.mem.Allocator,
    typed: []const u8,
    prefix: []const u8,
    /// Items that start with the typed text; `other_matches` has those that contain it.
    prefix_matches: std.ArrayList(Item) = .empty,
    other_matches: std.ArrayList(Item) = .empty,

    fn add(list: *List, name: []const u8, label: []const u8, kind: @FieldType(Item, "kind")) error{OutOfMemory}!void {
        const found = std.ascii.findIgnoreCase(name, list.typed) orelse return;
        const text = if (list.prefix.len > 0) try std.mem.concat(list.arena, u8, &.{ list.prefix, name }) else name;
        const into = if (found == 0) &list.prefix_matches else &list.other_matches;
        try into.append(list.arena, .{ .text = text, .label = label, .kind = kind });
    }

    fn ranked(list: *List) error{OutOfMemory}![]const Item {
        // Nothing to offer once the only candidate is typed in full.
        if (list.prefix_matches.items.len == 1 and std.ascii.eqlIgnoreCase(list.prefix_matches.items[0].label, list.typed)) return &.{};
        try list.prefix_matches.appendSlice(list.arena, list.other_matches.items);
        return list.prefix_matches.items;
    }
};

const Lower = struct {
    fn lessThan(_: void, a: []const u8, b: []const u8) bool {
        return std.ascii.lessThanIgnoreCase(a, b);
    }
};

/// Sorted names of the entries in a folder of our copies.
const Folder = struct {
    files: []const []const u8 = &.{},
    folders: []const []const u8 = &.{},
};

fn readFolder(arena: std.mem.Allocator, io: std.Io, path: []const u8, extensions: []const []const u8, keep_extension: bool) error{OutOfMemory}!Folder {
    var dir = std.Io.Dir.cwd().openDir(io, path, .{ .iterate = true }) catch return .{};
    defer dir.close(io);
    var files: std.ArrayList([]const u8) = .empty;
    var folders: std.ArrayList([]const u8) = .empty;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    var entries = dir.iterate();
    while (entries.next(io) catch null) |entry| {
        if (std.mem.findAny(u8, entry.name, " \t,'") != null or entry.name[0] == '.') continue;
        if (entry.kind == .directory) {
            try folders.append(arena, try arena.dupe(u8, entry.name));
            continue;
        }
        for (extensions) |extension| {
            if (!std.ascii.endsWithIgnoreCase(entry.name, extension)) continue;
            const stem = try arena.dupe(u8, if (keep_extension) entry.name else entry.name[0 .. entry.name.len - extension.len]);
            // Many files exist both as text and compiled.
            if (!(try seen.getOrPut(arena, stem)).found_existing) try files.append(arena, stem);
            break;
        }
    }
    std.mem.sort([]const u8, files.items, {}, Lower.lessThan);
    std.mem.sort([]const u8, folders.items, {}, Lower.lessThan);
    return .{ .files = files.items, .folders = folders.items };
}

fn listFiles(list: *List, player: *Player, files: grammar.Files) error{OutOfMemory}!void {
    const library = player.library;
    const typed = list.typed;
    const inside = if (std.mem.findScalarLast(u8, typed, '/')) |slash| slash + 1 else 0;
    const written = typed[0..inside];
    const where = player.whereLive();
    const base = if (try library.realPath(written)) |absolute|
        absolute
    else if (std.mem.startsWith(u8, written, "/"))
        null
    else if (try library.folder(where)) |folder|
        try std.Io.Dir.path.join(list.arena, &.{ folder, written })
    else
        null;
    // Matched and shown by the last part, but written with the whole path.
    list.typed = typed[inside..];
    list.prefix = written;
    if (base) |folder| {
        const found = try readFolder(list.arena, library.io, folder, switch (files) {
            .shows => &.{ ".sfa", ".sf" },
            .pictures => &.{ ".vla", ".vl", ".afa", ".af" },
            .folders => &.{},
            .texts => &Library.text_extensions,
        }, files == .texts);
        for (found.files) |name| try list.add(name, name, if (files == .pictures) .picture else .show);
        for (found.folders) |name| {
            const marked = try std.mem.concat(list.arena, u8, &.{ name, "/" });
            try list.add(marked, marked, .folder);
        }
    }
    if (inside == 0 or std.mem.eql(u8, written, "/")) {
        list.prefix = "";
        list.typed = typed;
        try list.add(Library.system_root, Library.system_root, .folder);
    }
}

/// Objects in use first, then the standard ones: from the library folder
/// and built in.
fn listObjects(list: *List, player: *Player) error{OutOfMemory}!void {
    var names: std.ArrayList([]const u8) = .empty;
    for (player.stage.bodies.items[1..]) |body| {
        const theirs = body.owner != null and body.owner != Player.live;
        if (body.name.len > 0 and !theirs) try names.append(list.arena, body.name);
    }
    std.mem.sort([]const u8, names.items, {}, Lower.lessThan);
    for (names.items) |name| try list.add(name, name, .object);
    const standard = try readFolder(list.arena, player.library.io, player.library.ad, &.{ ".vla", ".vl" }, false);
    var all: std.ArrayList([]const u8) = .empty;
    var found: std.StringHashMapUnmanaged(void) = .empty;
    for ([_][]const []const u8{ standard.files, catalog.names() }) |each| for (each) |name| {
        if ((try found.getOrPut(list.arena, try std.ascii.allocLowerString(list.arena, name))).found_existing) continue;
        if (player.stage.find(name) == null) try all.append(list.arena, name);
    };
    std.mem.sort([]const u8, all.items, {}, Lower.lessThan);
    for (all.items) |name| try list.add(name, name, .object);
}
