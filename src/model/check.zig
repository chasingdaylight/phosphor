//! Checks a model text (`.vla`) for its author: the lines that the reader
//! skips, and why.
const std = @import("std");
const Flaw = @import("../Flaw.zig");
const vla = @import("vla.zig");

/// The flaws are in `arena`, in the order of the lines.
pub fn check(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![]const Flaw {
    var report: vla.Report = .{};
    var model = try vla.parseWith(arena, text, .{}, &report);
    model.deinit();
    var flaws: std.ArrayList(Flaw) = .empty;
    var lines: vla.LineReader = .init(text);
    var number: u32 = 0;
    var data_count: usize = 0;
    var unreadable: usize = 0;
    var last_readable: ?Flaw = null;
    while (lines.nextAny()) |each| {
        number += 1;
        const start = @intFromPtr(each.text.ptr) - @intFromPtr(each.raw.ptr);
        var flaw: Flaw = .{ .line = number, .start = start, .end = start + each.text.len, .refused = true, .message = "" };
        switch (each.kind) {
            .blank, .comment => {},
            .garbled => {
                flaw.message = "neither a setting nor a point; it is skipped";
                try flaws.append(arena, flaw);
            },
            .set => if (vla.settingOf(each.text[3..]) == null) {
                flaw.message = try unknownSetting(arena, each.text[3..]);
                try flaws.append(arena, flaw);
            },
            .data => {
                defer data_count += 1;
                if (unreadable < report.unreadable.items.len and report.unreadable.items[unreadable] == data_count) {
                    unreadable += 1;
                    flaw.message = try unreadableReason(arena, each.text);
                    try flaws.append(arena, flaw);
                } else last_readable = flaw;
            },
        }
    }
    if (report.unpaired) if (last_readable) |last| {
        var flaw = last;
        flaw.message = "the points come in pairs, and this one has no second line; it is skipped";
        try flaws.append(arena, flaw);
    };
    return flaws.items;
}

/// `rest` is what follows `set`.
fn unknownSetting(arena: std.mem.Allocator, rest: []const u8) error{OutOfMemory}![]const u8 {
    var words = std.mem.tokenizeAny(u8, rest, " \t");
    const word = words.next() orelse return "the setting has no name; it is skipped";
    return arena.print("`{s}` is not a setting; it is skipped", .{word});
}

fn unreadableReason(arena: std.mem.Allocator, line: []const u8) error{OutOfMemory}![]const u8 {
    if (std.ascii.startsWithIgnoreCase(line, "set")) return "a setting must come before the first point; it is skipped";
    var words = std.mem.tokenizeAny(u8, line, " \t");
    const first = words.next().?;
    if (std.ascii.isAlphabetic(first[0]) and !vla.hasDesignator(line)) {
        return arena.print("`{s}` is not a kind of point; it can be `P`, `L`, `D`, or `V`", .{first});
    }
    return "a point needs three numbers; the line is skipped";
}
