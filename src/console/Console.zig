//! The state of the command window: the typed line, its completion, the
//! history, and the output. Knows nothing of windows.
const std = @import("std");
const complete = @import("complete.zig");
const History = @import("History.zig");
const fade = @import("fade.zig");
const explain = @import("../show/explain.zig");
const lex = @import("../show/lex.zig");
const parser = @import("../show/parse.zig");
const ls = @import("ls.zig");
const man = @import("man.zig");
const shell = @import("shell.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const ShowHistory = @import("../show/History.zig");
const inputs = @import("../show/input.zig");

const Console = @This();

pub const Key = enum {
    left,
    right,
    home,
    end,
    up,
    down,
    page_up,
    page_down,
    backspace,
    delete,
    tab,
    enter,
    escape,

    /// Whether the key moves along the line.
    pub fn moves(key: Key) bool {
        return switch (key) {
            .left, .right, .home, .end => true,
            else => false,
        };
    }
};

pub const Line = struct { kind: enum { command, answer, problem }, text: []const u8 };

const max_line = 512;

gpa: std.mem.Allocator,
player: *Player,
/// If set, what goes into the player goes through it.
show_history: ?*ShowHistory = null,
/// History and output.
arena: std.heap.ArenaAllocator,
/// The current completion.
scratch: std.heap.ArenaAllocator,
line: std.ArrayList(u8) = .empty,
cursor: usize = 0,
/// The other end of the selection in the line.
mark: ?usize = null,
/// Pasted lines still to come, each after the one before has run.
pasted: std.ArrayList([]const u8) = .empty,
output: std.ArrayList(Line) = .empty,
history: std.ArrayList([]const u8) = .empty,
/// Keeps the history for the next run.
history_file: History,
/// Current place while going through the history.
history_index: ?usize = null,
completion: complete.Result = .{ .start = 0 },
/// The list item picked with the arrow keys.
highlighted_item: ?usize = null,
list_hidden: bool = false,
/// The operator was told that the history file fails.
history_failed: bool = false,
/// `end`, `exit`, or `quit` was typed.
exit_requested: bool = false,
/// Characters across in the command window.
width: usize = 80,
/// The file that `edit` named, until the window opens it.
edit_file: ?[]const u8 = null,

pub fn init(gpa: std.mem.Allocator, player: *Player, history_file: History) error{OutOfMemory}!Console {
    var console: Console = .{ .gpa = gpa, .player = player, .history_file = history_file, .arena = .init(gpa), .scratch = .init(gpa) };
    errdefer console.arena.deinit();
    history_file.load(console.arena.allocator(), &console.history) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => try console.historyProblem("read", err),
    };
    return console;
}

pub fn deinit(console: *Console) void {
    console.line.deinit(console.gpa);
    console.arena.deinit();
    console.scratch.deinit();
}

/// The folder that names start from, as `/dsuser/park`. The text is in
/// `buffer`, if it has room, or in memory that stays valid.
pub fn folder(console: *const Console, buffer: []u8) []const u8 {
    const top = Library.system_root;
    const name = console.player.whereLive().directory;
    if (name.len == 0) return top[0 .. top.len - 1];
    if (!Library.isRelative(name)) return name;
    return std.mem.print(buffer, "{s}{s}", .{ top, name }) catch name;
}

/// The list to show under the cursor.
pub fn items(console: *const Console) []const complete.Item {
    return if (console.list_hidden) &.{} else console.completion.items;
}

pub fn hint(console: *const Console) []const u8 {
    return if (console.list_hidden) "" else console.completion.hint;
}

fn refreshCompletion(console: *Console) error{OutOfMemory}!void {
    _ = console.scratch.reset(.retain_capacity);
    console.highlighted_item = null;
    console.list_hidden = false;
    console.completion = .{ .start = 0 };
    // An empty line lists nothing until Tab is pressed.
    if (console.line.items.len == 0) return;
    console.completion = try complete.complete(console.scratch.allocator(), console.player, console.line.items[0..console.cursor]);
}

pub fn appendOutput(console: *Console, kind: @FieldType(Line, "kind"), text: []const u8) error{OutOfMemory}!void {
    const arena = console.arena.allocator();
    try console.output.append(arena, .{ .kind = kind, .text = try arena.dupe(u8, text) });
}

/// Start and end of the selection in the line.
pub fn selected(console: *const Console) ?[2]usize {
    const mark = console.mark orelse return null;
    return if (mark == console.cursor) null else .{ @min(mark, console.cursor), @max(mark, console.cursor) };
}

/// Types text in place of the selection.
fn replaceSelection(console: *Console, text: []const u8) error{OutOfMemory}!void {
    const from, const to = console.selected() orelse .{ console.cursor, console.cursor };
    const room = max_line -| (console.line.items.len - (to - from));
    const taken = text[0..@min(text.len, room)];
    try console.line.replaceRange(console.gpa, from, to - from, taken);
    console.cursor = from + taken.len;
    console.mark = null;
    console.history_index = null;
    try console.refreshCompletion();
}

pub fn insert(console: *Console, char: u8) error{OutOfMemory}!void {
    if (char < 32 or char > 126) return;
    try console.replaceSelection(&.{char});
}

pub fn removeSelected(console: *Console) error{OutOfMemory}!void {
    if (console.selected() != null) try console.replaceSelection("");
}

/// Inserts the first line at the cursor; nothing runs by itself.
pub fn paste(console: *Console, text: []const u8) error{OutOfMemory}!void {
    const arena = console.arena.allocator();
    console.pasted.clearRetainingCapacity();
    var first: ?[]const u8 = null;
    var lines = std.mem.tokenizeAny(u8, text, "\r\n");
    while (lines.next()) |line| {
        const clean = try arena.dupe(u8, line);
        std.mem.replaceScalar(u8, clean, '\t', ' ');
        for (clean) |*char| if (char.* < 32 or char.* > 126) {
            char.* = '?';
        };
        if (first == null) first = clean else try console.pasted.append(arena, clean);
    }
    try console.replaceSelection(first orelse return);
}

/// Moves the cursor and selects what it passes over.
pub fn extendSelection(console: *Console, key: Key) error{OutOfMemory}!void {
    const mark = console.mark orelse console.cursor;
    try console.press(key);
    console.mark = mark;
}

/// The mouse is at a character of the line; `dragging` selects from the old
/// place to it.
pub fn moveCursorTo(console: *Console, place: usize, dragging: bool) error{OutOfMemory}!void {
    const to = @min(place, console.line.items.len);
    if (dragging and to == console.cursor) return;
    const mark = if (dragging) console.mark orelse console.cursor else null;
    console.cursor = to;
    try console.refreshCompletion();
    console.list_hidden = true;
    console.mark = mark;
}

pub fn selectAll(console: *Console) void {
    console.mark = 0;
    console.cursor = console.line.items.len;
}

fn setLine(console: *Console, text: []const u8) error{OutOfMemory}!void {
    console.line.clearRetainingCapacity();
    try console.line.appendSlice(console.gpa, text);
    console.cursor = text.len;
    console.mark = null;
}

/// Replaces the word at the cursor with a list item.
pub fn accept(console: *Console, index: usize) error{OutOfMemory}!void {
    const list = console.items();
    if (index >= list.len) return;
    const item = list[index];
    const start = console.completion.start;
    console.mark = null;
    try console.line.replaceRange(console.gpa, start, console.cursor - start, item.text);
    console.cursor = start + item.text.len;
    // After a folder, its contents are listed.
    if (item.kind != .folder and console.cursor == console.line.items.len) {
        try console.line.append(console.gpa, ' ');
        console.cursor += 1;
    }
    try console.refreshCompletion();
}

/// Going up from the first item clears the pick.
pub fn moveHighlight(console: *Console, step: isize) void {
    const count: isize = @intCast(console.items().len);
    if (count == 0) return;
    const now: isize = if (console.highlighted_item) |index| @intCast(index) else -1;
    const next = @min(now + step, count - 1);
    console.highlighted_item = if (next < 0) null else @intCast(next);
}

fn recallHistory(console: *Console, older: bool) error{OutOfMemory}!void {
    const count = console.history.items.len;
    const at = console.history_index orelse count;
    const next = if (older) at -| 1 else at + 1;
    if (count == 0 or (!older and at >= count)) return;
    console.history_index = if (next >= count) null else next;
    try console.setLine(if (next >= count) "" else console.history.items[next]);
    console.list_hidden = true;
}

pub fn press(console: *Console, key: Key) error{OutOfMemory}!void {
    const listing = console.items().len > 0;
    switch (key) {
        .left => console.cursor -|= 1,
        .right => console.cursor = @min(console.cursor + 1, console.line.items.len),
        .home => console.cursor = 0,
        .end => console.cursor = console.line.items.len,
        .up => return if (listing and console.history_index == null) console.moveHighlight(-1) else console.recallHistory(true),
        .down => return if (listing and console.history_index == null) console.moveHighlight(1) else console.recallHistory(false),
        .page_up => return console.moveHighlight(-8),
        .page_down => return console.moveHighlight(8),
        .backspace => {
            if (console.selected() != null) return console.replaceSelection("");
            if (console.cursor == 0) return;
            console.cursor -= 1;
            _ = console.line.orderedRemove(console.cursor);
        },
        .delete => {
            if (console.selected() != null) return console.replaceSelection("");
            if (console.cursor == console.line.items.len) return;
            _ = console.line.orderedRemove(console.cursor);
        },
        .tab => {
            if (listing) return console.accept(console.highlighted_item orelse 0);
            console.list_hidden = false;
            console.highlighted_item = null;
            console.completion = try complete.complete(console.scratch.allocator(), console.player, console.line.items[0..console.cursor]);
            return;
        },
        .enter => {
            if (listing) if (console.highlighted_item) |index| return console.accept(index);
            return console.run();
        },
        .escape => {
            if (listing) {
                console.list_hidden = true;
                return;
            }
            console.pasted.clearRetainingCapacity();
            return console.setLine("");
        },
    }
    console.mark = null;
    console.history_index = null;
    try console.refreshCompletion();
}

/// Adds a line to the history, unless it repeats the last one.
fn addToHistory(console: *Console, text: []const u8) error{OutOfMemory}!void {
    const history = console.history.items;
    if (history.len > 0 and std.mem.eql(u8, history[history.len - 1], text)) return;
    try console.history.append(console.arena.allocator(), text);
    console.history_file.add(text) catch |err| try console.historyProblem("kept", err);
}

/// Tells the operator once; the commands go on without the file.
fn historyProblem(console: *Console, what: []const u8, err: anyerror) error{OutOfMemory}!void {
    if (console.history_failed) return;
    console.history_failed = true;
    try console.appendOutput(.problem, try console.arena.allocator().print("The earlier commands cannot be {s}: the file reports {t}.", .{ what, err }));
}

/// Why the player refused the line.
fn reasonFor(console: *Console, text: []const u8, err: anyerror) error{OutOfMemory}![]const u8 {
    const arena = console.arena.allocator();
    if (parser.faultOf(try lex.split(arena, text))) |fault| return explain.fault(arena, fault);
    // Only the time after `/until` is read outside the parser.
    return if (err == error.BadValue) "the time after /until cannot be read" else @errorName(err);
}

fn runShellCommand(console: *Console, command: shell.Command) error{OutOfMemory}!void {
    const arena = console.arena.allocator();
    const player = console.player;
    switch (command) {
        .leave => console.exit_requested = true,
        .fade => _ = try console.submitQuietly(.{ .text = .{ .name = "fade", .bytes = fade.show } }),
        .directory => |name| {
            if (try console.submitQuietly(.{ .enter = name })) return console.appendOutput(.answer, player.whereLive().directory);
            try console.appendOutput(.problem, if (std.mem.startsWith(u8, name, "..")) try arena.print("{s} is not in a folder that shows can use; the top is /dsuser or an alias", .{name}) else try arena.print("there is no folder {s}", .{name}));
        },
        .present => {
            var buffer: [1024]u8 = undefined;
            try console.appendOutput(.answer, console.folder(&buffer));
        },
        .list => |name| {
            const lines = try ls.listFolder(arena, player.library, name, player.whereLive(), console.width) orelse
                return console.appendOutput(.problem, try arena.print("there is no folder {s}", .{if (name.len > 0) name else player.whereLive().directory}));
            if (lines.len == 0) return console.appendOutput(.answer, "the folder is empty");
            for (lines) |line| try console.appendOutput(.answer, line);
        },
        .edit => |name| {
            if (name.len == 0) return console.appendOutput(.problem, "edit needs the name of a file, such as main.sfa");
            console.edit_file = try player.library.textFile(name, player.whereLive());
            if (console.edit_file == null) try console.appendOutput(.problem, try arena.print("no .sfa, .inc, .vla, or .afa file {s}; to begin one, write its extension too", .{name}));
        },
        .manual => |name| {
            // `appendOutput` keeps its own copy of each line.
            var short_lived: std.heap.ArenaAllocator = .init(console.gpa);
            defer short_lived.deinit();
            // Only the first word counts: `man set brightness` is `man set`.
            const found = try man.lookup(short_lived.allocator(), name[0 .. std.mem.findAny(u8, name, " \t") orelse name.len]);
            for (found.lines) |line| try console.appendOutput(if (found.found) .answer else .problem, line);
        },
    }
}

/// Into the player, through its history if there is one.
fn submit(console: *Console, input: inputs.Input) inputs.Error!bool {
    return if (console.show_history) |past| past.handleInput(input) else inputs.perform(console.player, input);
}

/// The same for what is no typed line.
fn submitQuietly(console: *Console, input: inputs.Input) error{OutOfMemory}!bool {
    return console.submit(input) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => false,
    };
}

fn run(console: *Console) error{OutOfMemory}!void {
    try console.runLine();
    if (console.pasted.items.len > 0) {
        try console.setLine(console.pasted.orderedRemove(0));
        console.list_hidden = true;
    }
}

fn runLine(console: *Console) error{OutOfMemory}!void {
    const arena = console.arena.allocator();
    const text = try arena.dupe(u8, std.mem.trim(u8, console.line.items, " \t"));
    try console.setLine("");
    console.history_index = null;
    try console.refreshCompletion();
    if (text.len == 0) return;
    try console.addToHistory(text);
    try console.output.append(arena, .{ .kind = .command, .text = text });
    if (shell.parse(text)) |own| return console.runShellCommand(own);
    const before = console.player.messages.items.len;
    _ = console.submit(.{ .command = text }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return console.appendOutput(.problem, try console.reasonFor(text, err)),
    };
    // Messages from the command itself; those of the shows go elsewhere.
    for (console.player.messages.items[before..]) |message| {
        try console.appendOutput(if (message.kind == .problem) .problem else .answer, message.text);
    }
}
