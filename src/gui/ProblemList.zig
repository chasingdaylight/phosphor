//! The problems of a show, below the text of the editor: a Markdown list in
//! a text control. A click on a line number goes to that line.
const std = @import("std");
const w = @import("win32").everything;
const Form = @import("Form.zig");
const RichEdit = @import("richedit.zig");
const rich_style = @import("rich_style.zig");
const theme = @import("theme.zig");
const render = @import("markdown/render.zig");
const check = @import("../show/check.zig");

const ProblemList = @This();

/// Most problems listed at once.
const max_listed = 500;

edit: RichEdit = .{},
/// Each leads to the problem whose number it names, as `#3`.
links: []const render.Link = &.{},

pub fn open(parent: ?w.HWND, font: ?w.HFONT) error{WindowSystem}!ProblemList {
    return .{ .edit = try .open(parent, font, .{ .read_only = true, .wrapped = true }) };
}

pub fn close(list: *ProblemList) void {
    list.edit.close();
}

/// The messages are Markdown. `arena` must last as long as they are shown.
pub fn show(list: *ProblemList, arena: std.mem.Allocator, flaws: []const check.Flaw) error{OutOfMemory}!void {
    var markdown: std.Io.Writer.Allocating = .init(arena);
    const out = &markdown.writer;
    out.print("Problems: **{d}**. Click a line number to go to it.\n\n", .{flaws.len}) catch return error.OutOfMemory;
    for (flaws[0..@min(flaws.len, max_listed)], 0..) |flaw, number| {
        out.print("- [line {d}](#{d}): {s}{s}\n", .{ flaw.line, number, flaw.message, if (flaw.refused) "" else " (only the Digistar refuses it)" }) catch return error.OutOfMemory;
    }
    const page = try render.render(arena, markdown.written(), 0);
    list.links = page.links;
    list.edit.setText(try Form.wideOf(arena, page.text));
    list.edit.setTextColor(theme.text);
    rich_style.apply(&list.edit, page);
    list.edit.enableLinkEvents();
}

/// The number of the problem whose line number was clicked, if that is
/// what a notification of the window tells.
pub fn clicked(list: *const ProblemList, notification: *const w.NMHDR) ?usize {
    if (notification.hwndFrom != list.edit.handle or notification.code != w.EN_LINK) return null;
    const event: *const w.ENLINK = @ptrCast(@alignCast(notification));
    if (event.msg != w.WM_LBUTTONUP) return null;
    const at = event.chrg.cpMin;
    for (list.links) |link| {
        if (link.span.start <= at and at < link.span.end) return std.fmt.parseInt(usize, link.target[1..], 10) catch null;
    }
    return null;
}
