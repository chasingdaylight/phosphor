//! The command window's state: the line being typed, its completion,
//! the history and what was answered. Knows nothing of windows.
const std = @import("std");
const complete = @import("complete.zig");
const grammar = @import("grammar.zig");
const History = @import("History.zig");
const Player = @import("../show/Player.zig");

const Console = @This();

pub const Key = enum { left, right, home, end, up, down, page_up, page_down, backspace, delete, tab, enter, escape };

pub const Line = struct { kind: enum { command, answer, problem }, text: []const u8 };

const max_line = 512;

gpa: std.mem.Allocator,
player: *Player,
/// History and output.
arena: std.heap.ArenaAllocator,
/// The current completion.
scratch: std.heap.ArenaAllocator,
line: std.ArrayList(u8) = .empty,
cursor: usize = 0,
output: std.ArrayList(Line) = .empty,
history: std.ArrayList([]const u8) = .empty,
/// Keeps the history for the next run.
store: History,
/// Place in the history while going through it.
recalled: ?usize = null,
found: complete.Result = .{ .start = 0 },
selected: usize = 0,
/// The arrow keys were used on the list.
chosen: bool = false,
closed: bool = false,
/// `end`, `exit` or `quit` was typed.
ended: bool = false,

pub fn init(gpa: std.mem.Allocator, player: *Player, store: History) error{OutOfMemory}!Console {
    var console: Console = .{ .gpa = gpa, .player = player, .store = store, .arena = .init(gpa), .scratch = .init(gpa) };
    errdefer console.arena.deinit();
    try store.load(console.arena.allocator(), &console.history);
    return console;
}

pub fn deinit(console: *Console) void {
    console.line.deinit(console.gpa);
    console.arena.deinit();
    console.scratch.deinit();
}

/// The list to show under the cursor.
pub fn items(console: *const Console) []const complete.Item {
    return if (console.closed) &.{} else console.found.items;
}

pub fn hint(console: *const Console) []const u8 {
    return if (console.closed) "" else console.found.hint;
}

fn update(console: *Console) error{OutOfMemory}!void {
    _ = console.scratch.reset(.retain_capacity);
    console.selected = 0;
    console.chosen = false;
    console.closed = false;
    console.found = .{ .start = 0 };
    // An empty line lists nothing until Tab asks.
    if (console.line.items.len == 0) return;
    console.found = try complete.complete(console.scratch.allocator(), console.player, console.line.items[0..console.cursor]);
}

pub fn say(console: *Console, kind: @FieldType(Line, "kind"), text: []const u8) error{OutOfMemory}!void {
    const arena = console.arena.allocator();
    try console.output.append(arena, .{ .kind = kind, .text = try arena.dupe(u8, text) });
}

pub fn insert(console: *Console, char: u8) error{OutOfMemory}!void {
    if (char < 32 or char > 126 or console.line.items.len >= max_line) return;
    try console.line.insert(console.gpa, console.cursor, char);
    console.cursor += 1;
    console.recalled = null;
    try console.update();
}

fn setLine(console: *Console, text: []const u8) error{OutOfMemory}!void {
    console.line.clearRetainingCapacity();
    try console.line.appendSlice(console.gpa, text);
    console.cursor = text.len;
}

/// Puts an item of the list in place of the word at the cursor.
pub fn accept(console: *Console, index: usize) error{OutOfMemory}!void {
    const list = console.items();
    if (index >= list.len) return;
    const item = list[index];
    const start = console.found.start;
    try console.line.replaceRange(console.gpa, start, console.cursor - start, item.text);
    console.cursor = start + item.text.len;
    // A folder goes on to its contents.
    if (item.kind != .folder and console.cursor == console.line.items.len) {
        try console.line.append(console.gpa, ' ');
        console.cursor += 1;
    }
    try console.update();
}

pub fn select(console: *Console, step: isize) void {
    const count = console.items().len;
    if (count == 0) return;
    const at = @as(isize, @intCast(console.selected)) + step;
    console.selected = @intCast(std.math.clamp(at, 0, @as(isize, @intCast(count - 1))));
    console.chosen = true;
}

fn recall(console: *Console, back: bool) error{OutOfMemory}!void {
    const count = console.history.items.len;
    const at = console.recalled orelse count;
    const next = if (back) at -| 1 else at + 1;
    if (count == 0 or (!back and at >= count)) return;
    console.recalled = if (next >= count) null else next;
    try console.setLine(if (next >= count) "" else console.history.items[next]);
    console.closed = true;
}

/// True if Enter should take the list's item, not run the line: it
/// was picked, or a file name is not finished.
fn entersItem(console: *const Console) bool {
    const list = console.items();
    if (list.len == 0) return false;
    if (console.chosen) return true;
    const item = list[console.selected];
    const typed = console.line.items[console.found.start..console.cursor];
    return switch (item.kind) {
        .show, .picture, .folder => typed.len > 0 and !std.ascii.eqlIgnoreCase(item.text, typed),
        .keyword, .qualifier, .object => false,
    };
}

pub fn press(console: *Console, key: Key) error{OutOfMemory}!void {
    const listing = console.items().len > 0;
    switch (key) {
        .left => console.cursor -|= 1,
        .right => console.cursor = @min(console.cursor + 1, console.line.items.len),
        .home => console.cursor = 0,
        .end => console.cursor = console.line.items.len,
        .up => return if (listing and console.recalled == null) console.select(-1) else console.recall(true),
        .down => return if (listing and console.recalled == null) console.select(1) else console.recall(false),
        .page_up => return console.select(-8),
        .page_down => return console.select(8),
        .backspace => {
            if (console.cursor == 0) return;
            console.cursor -= 1;
            _ = console.line.orderedRemove(console.cursor);
        },
        .delete => {
            if (console.cursor == console.line.items.len) return;
            _ = console.line.orderedRemove(console.cursor);
        },
        .tab => {
            if (listing) return console.accept(console.selected);
            console.closed = false;
            console.found = try complete.complete(console.scratch.allocator(), console.player, console.line.items[0..console.cursor]);
            return;
        },
        .enter => return if (console.entersItem()) console.accept(console.selected) else console.run(),
        .escape => {
            if (listing) console.closed = true else try console.setLine("");
            return;
        },
    }
    console.recalled = null;
    try console.update();
}

/// Adds a line to the history, unless it repeats the last one.
fn remember(console: *Console, text: []const u8) error{OutOfMemory}!void {
    const history = console.history.items;
    if (history.len > 0 and std.mem.eql(u8, history[history.len - 1], text)) return;
    try console.history.append(console.arena.allocator(), text);
    console.store.add(text);
}

fn explain(err: anyerror) []const u8 {
    return switch (err) {
        error.UnknownWord => "a word is not known here",
        error.AmbiguousWord => "an abbreviation fits more than one word",
        error.MissingWord => "something is missing at the end",
        error.BadValue => "a value cannot be read",
        else => @errorName(err),
    };
}

fn run(console: *Console) error{OutOfMemory}!void {
    const arena = console.arena.allocator();
    const text = try arena.dupe(u8, std.mem.trim(u8, console.line.items, " \t"));
    try console.setLine("");
    console.recalled = null;
    try console.update();
    if (text.len == 0) return;
    try console.remember(text);
    try console.output.append(arena, .{ .kind = .command, .text = text });
    if (grammar.leaves(text)) {
        console.ended = true;
        return;
    }
    const before = console.player.messages.items.len;
    console.player.command(text) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return console.say(.problem, explain(err)),
    };
    // What the command itself made known; the shows' go elsewhere.
    for (console.player.messages.items[before..]) |message| {
        try console.say(if (message.kind == .problem) .problem else .answer, message.text);
    }
}
