//! The help window: the pages of the documentation and the language
//! reference, with their contents on the left. A link goes to its page and
//! heading, or opens the browser. The main window still takes input.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const theme = @import("theme.zig");
const notes = @import("notes.zig");
const help_pages = @import("help_pages.zig");
const render = @import("markdown/render.zig");
const rich_style = @import("rich_style.zig");
const rich_picture = @import("rich_picture.zig");
const Form = @import("Form.zig");
const RichEdit = @import("richedit.zig");

const HelpWindow = @This();

// Sizes at 100 percent.
const width = 1280;
const height = 800;
const margin = 14;
const index_width = 280;
const button_height = Form.box_height + 4;
/// The most characters across for a table: what fits beside the contents.
const table_width = 128;
/// Blanks before a heading in the contents, for each level below the page.
const index_indent = 3;
const id_back = 100;

/// A line of the contents: a page, or a heading of the page shown.
const Entry = struct { span: notes.Span, page: usize, heading: ?usize = null };
/// Where the reader was: a page and the first character in view.
const Place = struct { page: usize, at: usize };
const Request = union(enum) { entry: Entry, link: []const u8, back };

const no_page: render.Page = .{ .text = "", .runs = &.{}, .links = &.{}, .headings = &.{}, .indents = &.{}, .pictures = &.{} };

form: Form = .{ .on_button = onButton, .on_notify = onNotify },
index: RichEdit = .{},
body: RichEdit = .{},
back: ?w.HWND = null,
gpa: ?std.mem.Allocator = null,
/// Holds the page shown and its contents; emptied for the next page.
arena: ?std.heap.ArenaAllocator = null,
current: usize = 0,
page: render.Page = no_page,
entries: []const Entry = &.{},
history: std.ArrayList(Place) = .empty,
/// What was clicked.
requested: ?Request = null,

/// Opens the window on a page of `help_pages.all`, or goes to it if the
/// window is open. `window` must not move while it is open.
pub fn open(window: *HelpWindow, gpa: std.mem.Allocator, owner: ?w.HWND, scale: f64, page: usize) error{OutOfMemory}!void {
    if (window.form.handle == null) window.build(gpa, owner, scale) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => return window.close(),
    } else {
        try window.pushHistory();
        _ = w.SetForegroundWindow(window.form.handle);
    }
    try window.show(page, null);
}

fn build(window: *HelpWindow, gpa: std.mem.Allocator, owner: ?w.HWND, scale: f64) error{ OutOfMemory, WindowSystem }!void {
    const form = &window.form;
    try form.open(owner, scale, w.L("Phosphor help"), .{ .width = width, .height = height });
    window.gpa = gpa;
    window.arena = .init(gpa);
    const bottom = height - margin - button_height;
    const pane_height = bottom - 2 * margin;
    window.index = try .open(form.handle, form.font, .{ .read_only = true });
    form.put(window.index.handle, .{ margin, margin, index_width, pane_height });
    window.body = try .open(form.handle, form.font, .{ .read_only = true, .wrapped = true });
    form.put(window.body.handle, .{ 2 * margin + index_width, margin, width - 3 * margin - index_width, pane_height });
    const arena = window.arena.?.allocator();
    window.back = try form.child(arena, "BUTTON", "Back", extra.style.tab_stop, .{ margin, bottom, Form.button_width, button_height }, id_back);
    const close_button = try form.child(arena, "BUTTON", "Close", extra.style.tab_stop | extra.style.default_button, .{ width - margin - Form.button_width, bottom, Form.button_width, button_height }, @backingInt(w.IDCANCEL));
    form.showBeside(close_button);
}

pub fn close(window: *HelpWindow) void {
    window.index.close();
    window.body.close();
    window.form.close();
    if (window.gpa) |gpa| window.history.deinit(gpa);
    if (window.arena) |*arena| arena.deinit();
    window.* = .{};
}

/// Follows what was clicked, and closes when the reader is done. Returns the
/// path of a file of Phosphor that a link names and that is no page here,
/// for the owner to open; it lives in `arena`.
pub fn update(window: *HelpWindow, arena: std.mem.Allocator) error{OutOfMemory}!?[]const u8 {
    if (window.form.handle == null) return null;
    if (window.form.answer != .none) {
        window.close();
        return null;
    }
    const request = window.requested orelse return null;
    window.requested = null;
    switch (request) {
        .back => if (window.history.pop()) |place| {
            try window.show(place.page, null);
            window.body.scrollTo(place.at);
        },
        .entry => |entry| {
            try window.pushHistory();
            try window.show(entry.page, null);
            if (entry.heading) |heading| window.goTo(window.page.headings[heading]);
        },
        .link => |written| switch (try help_pages.resolve(arena, window.current, written)) {
            .address => |address| try Form.browse(arena, window.form.handle, address),
            .file => |path| return path,
            .page => |found| {
                // The words of the link are in the page that goes.
                const anchor = if (found.anchor) |name| try arena.dupe(u8, name) else null;
                try window.pushHistory();
                try window.show(found.index, anchor);
            },
        },
    }
    _ = w.EnableWindow(window.back, @intFromBool(window.history.items.len > 0));
    return null;
}

/// Notes the place in view, for Back.
fn pushHistory(window: *HelpWindow) error{OutOfMemory}!void {
    const at = window.body.lineStart(window.body.visible()[0]);
    try window.history.append(window.gpa.?, .{ .page = window.current, .at = at });
}

/// Shows a page from its top, or from the heading that `anchor` names.
fn show(window: *HelpWindow, number: usize, anchor: ?[]const u8) error{OutOfMemory}!void {
    if (window.form.handle == null) return;
    if (number != window.current or window.page.text.len == 0) {
        _ = window.arena.?.reset(.retain_capacity);
        const arena = window.arena.?.allocator();
        window.current = number;
        window.page = try render.render(arena, help_pages.all[number].markdown, table_width);
        window.body.setText(try Form.wideOf(arena, window.page.text));
        window.body.setTextColor(theme.text);
        // As wide as the text is now: the window has one size.
        for (window.page.pictures) |picture| {
            try rich_picture.put(arena, &window.body, picture.at, try help_pages.pictureOf(arena, number, picture.target));
        }
        rich_style.apply(&window.body, window.page);
        window.body.enableLinkEvents();
        try window.fillContents(arena);
    }
    _ = w.EnableWindow(window.back, @intFromBool(window.history.items.len > 0));
    // Without this, parts of a new page can stay blank until it is scrolled.
    defer _ = w.InvalidateRect(window.body.handle, null, 1);
    if (anchor) |name| if (window.page.find(name)) |heading| return window.goTo(heading);
    window.body.selectRange(0, 0);
    window.body.scrollTo(0);
}

/// Marks a heading and scrolls to it.
fn goTo(window: *const HelpWindow, heading: render.Heading) void {
    window.body.selectRange(heading.span.start, heading.span.end);
    window.body.scrollTo(heading.span.start);
}

/// Fills the contents: every page, and below the one shown, its headings.
fn fillContents(window: *HelpWindow, arena: std.mem.Allocator) error{OutOfMemory}!void {
    var builder: notes.TextBuilder = .{};
    var entries: std.ArrayList(Entry) = .empty;
    var bold: notes.Span = .{};
    for (help_pages.all, 0..) |page, number| {
        if (number > 0) try builder.add(arena, "\r");
        const span = try builder.addSpan(arena, page.title());
        try entries.append(arena, .{ .span = span, .page = number });
        if (number != window.current) continue;
        bold = span;
        for (window.page.headings, 0..) |heading, at| {
            if (heading.level < 2) continue;
            try builder.add(arena, "\r");
            try builder.text.appendNTimes(arena, ' ', index_indent * (heading.level - 1));
            builder.units += index_indent * (heading.level - 1);
            try entries.append(arena, .{ .span = try builder.addSpan(arena, heading.text), .page = number, .heading = at });
        }
    }
    window.entries = entries.items;
    const first = window.index.visible()[0];
    window.index.setText(try Form.wideOf(arena, builder.text.items));
    window.index.setTextColor(theme.text);
    window.index.bold(bold.start, bold.end);
    for (window.entries) |entry| window.index.link(entry.span.start, entry.span.end);
    window.index.enableLinkEvents();
    window.index.selectRange(0, 0);
    window.index.scrollTo(window.index.lineStart(first));
}

fn onButton(form: *Form, button: usize) void {
    const window: *HelpWindow = @fieldParentPtr("form", form);
    if (button == id_back) window.requested = .back;
}

fn onNotify(form: *Form, notification: *const w.NMHDR) void {
    const window: *HelpWindow = @fieldParentPtr("form", form);
    if (notification.code != w.EN_LINK) return;
    const link_event: *const w.ENLINK = @ptrCast(@alignCast(notification));
    if (link_event.msg != w.WM_LBUTTONUP) return;
    const at = link_event.chrg.cpMin;
    if (notification.hwndFrom == window.index.handle) {
        for (window.entries) |entry| if (entry.span.start <= at and at < entry.span.end) {
            window.requested = .{ .entry = entry };
        };
    } else for (window.page.links) |link| if (link.span.start <= at and at < link.span.end) {
        window.requested = .{ .link = link.target };
    };
}
