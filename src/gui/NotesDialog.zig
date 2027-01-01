//! A window with an index above and notes below, for the sources and the
//! licenses. Clicking a link goes to its note, opens its page in the browser,
//! or asks for a license.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const theme = @import("theme.zig");
const notes = @import("notes.zig");
const Form = @import("Form.zig");
const RichEdit = @import("richedit.zig");

const NotesDialog = @This();

const margin = 14;
const button_height = Form.box_height + 4;

/// Sizes are at 100 percent.
pub const Layout = struct {
    title: [:0]const u16,
    width: i32,
    height: i32 = 660,
    index_height: i32,
    /// Where the index columns after the first begin, in quarters of the mean
    /// letter width.
    tabs: []const u32 = &.{},
    /// The same for the tables in the notes.
    body_tabs: []const u32 = &.{},
};

pub const Content = struct { index: []const u8, links: []const notes.Link, notes: notes.Notes };

form: Form = .{ .on_button = onButton, .on_notify = onNotify },
index: RichEdit = .{},
body: RichEdit = .{},
index_links: []const notes.Link = &.{},
body_links: []const notes.Link = &.{},
headings: []const notes.Span = &.{},
/// The link that was clicked.
requested: ?notes.Link = null,

/// While it is open, `dialog` must not move, and what `content` points to
/// must stay valid.
pub fn open(dialog: *NotesDialog, arena: std.mem.Allocator, owner: ?w.HWND, scale: f64, layout: Layout, content: Content) error{ OutOfMemory, WindowSystem }!void {
    const form = &dialog.form;
    if (form.handle != null) return;
    try form.open(owner, scale, layout.title, .{ .width = layout.width, .height = layout.height });
    errdefer dialog.close();
    const inner_width = layout.width - 2 * margin;
    const bottom = layout.height - margin - button_height;
    const body_top = 2 * margin + layout.index_height;
    dialog.index_links = content.links;
    dialog.body_links = content.notes.links;
    dialog.headings = content.notes.headings;

    dialog.index = try .open(form.handle, form.font, .{ .read_only = true });
    form.put(dialog.index.handle, .{ margin, margin, inner_width, layout.index_height });
    if (layout.tabs.len > 0) dialog.index.setTabs(layout.tabs);
    try fill(arena, &dialog.index, content.index);
    showLinks(&dialog.index, content.links);

    dialog.body = try .open(form.handle, form.font, .{ .read_only = true, .wrapped = true });
    form.put(dialog.body.handle, .{ margin, body_top, inner_width, bottom - margin - body_top });
    if (layout.body_tabs.len > 0) dialog.body.setTabs(layout.body_tabs);
    try fill(arena, &dialog.body, content.notes.text);
    for (content.notes.headings) |head| dialog.body.bold(head.start, head.end);
    showLinks(&dialog.body, content.notes.links);

    const close_button = try form.child(arena, "BUTTON", "Close", extra.style.tab_stop | extra.style.default_button, .{ layout.width - margin - Form.button_width, bottom, Form.button_width, button_height }, @backingInt(w.IDCANCEL));
    form.show(close_button);
    for ([_]*const RichEdit{ &dialog.index, &dialog.body }) |edit| {
        // Formatting selects text, which scrolls.
        edit.selectRange(0, 0);
        edit.scrollTo(0);
    }
}

fn fill(arena: std.mem.Allocator, edit: *const RichEdit, text: []const u8) error{OutOfMemory}!void {
    edit.setText(try Form.wideOf(arena, text));
    edit.setTextColor(theme.text);
}

fn showLinks(edit: *const RichEdit, links: []const notes.Link) void {
    for (links) |link| edit.link(link.span.start, link.span.end);
    edit.enableLinkEvents();
}

pub fn close(dialog: *NotesDialog) void {
    dialog.index.close();
    dialog.body.close();
    dialog.form.close();
    dialog.* = .{};
}

/// Follows a clicked link, and closes when the operator is done. Returns the
/// requested license, which the owner must show.
pub fn update(dialog: *NotesDialog, arena: std.mem.Allocator) error{OutOfMemory}!?usize {
    if (dialog.requested) |link| {
        dialog.requested = null;
        switch (link.target) {
            .note => |note| dialog.showNote(note),
            .license => |license| return license,
            .address => |address| try Form.browse(arena, dialog.form.handle, address),
        }
    }
    if (dialog.form.answer != .none) dialog.close();
    return null;
}

/// Marks the heading of a note and scrolls to it.
pub fn showNote(dialog: *const NotesDialog, note: usize) void {
    const head = dialog.headings[note];
    dialog.body.selectRange(head.start, head.end);
    dialog.body.scrollTo(head.start);
}

fn onButton(_: *Form, _: usize) void {}

fn onNotify(form: *Form, notification: *const w.NMHDR) void {
    const dialog: *NotesDialog = @fieldParentPtr("form", form);
    if (notification.code != w.EN_LINK) return;
    const links = if (notification.hwndFrom == dialog.index.handle) dialog.index_links else dialog.body_links;
    const link_event: *const w.ENLINK = @ptrCast(@alignCast(notification));
    if (link_event.msg != w.WM_LBUTTONUP) return;
    for (links) |link| {
        if (link.span.start <= link_event.chrg.cpMin and link_event.chrg.cpMin < link.span.end) dialog.requested = link;
    }
}
