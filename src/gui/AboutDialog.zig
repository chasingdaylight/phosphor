//! The window that says what the program is: its version, its license,
//! and buttons for the sources of its data and for the licenses.
const std = @import("std");
const version = @import("build_options").version;
const links = @import("../constants/links.zig");
const w = @import("win32/constants.zig");
const Form = @import("Form.zig");
const NotesDialog = @import("NotesDialog.zig");
const licenses = @import("licenses.zig");
const sources = @import("sources.zig");

const AboutDialog = @This();

const id_sources = 100;
const id_licenses = 101;

const sources_layout: NotesDialog.Layout = .{
    .title = w.wide("Sources of the built-in data"),
    .width = 1290,
    .index_height = 350,
    .tabs = &.{ 88, 218, 543, 718 },
};
const licenses_layout: NotesDialog.Layout = .{ .title = w.wide("Licenses"), .width = 760, .index_height = 206 };

// Sizes at 100 percent.
const width = 560;
const margin = 14;
const icon_size = 64;
const text_left = margin + icon_size + margin;
const line_height = 22;
const button_height = Form.box_height + 4;

/// An empty one is a gap.
const lines = [_][]const u8{
    "Phosphor " ++ version,
    "An interpreter and beam renderer for Digistar II shows.",
    "",
    "Copyright (c) 2026 Randy Eckman/Chasing Daylight Technologies LLC",
    "MIT license.",
    links.home,
    "",
    "The stars, orbits and drawings that are built in come from the",
    "sources in the table.",
};

form: Form = .{ .on_button = onButton },
sources_dialog: NotesDialog = .{},
/// Over About or over the sources.
licenses_dialog: NotesDialog = .{},
/// The program's icon.
picture: w.Handle = null,
/// The button that was pressed.
requested: ?usize = null,

/// `dialog` must not move while it is open.
pub fn open(dialog: *AboutDialog, arena: std.mem.Allocator, owner: w.Handle, scale: f64) error{OutOfMemory}!void {
    dialog.build(arena, owner, scale) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => {},
    };
}

fn build(dialog: *AboutDialog, arena: std.mem.Allocator, owner: w.Handle, scale: f64) error{ OutOfMemory, WindowSystem }!void {
    const form = &dialog.form;
    if (form.handle != null) return;
    const bottom = 2 * margin + lines.len * line_height;
    try form.open(owner, scale, w.wide("About Phosphor"), .{ .width = width, .height = bottom + button_height + margin });
    errdefer dialog.closeForm();
    const side = form.at(icon_size);
    dialog.picture = w.LoadImageA(w.GetModuleHandleA(null), w.program_icon, w.image_icon, side, side, 0);
    const frame = try form.child(arena, "STATIC", "", w.control.icon, .{ margin, margin, icon_size, icon_size }, 0);
    _ = w.SendMessageW(frame, w.set_icon, @intFromPtr(dialog.picture), 0);
    for (lines, 0..) |line, row| {
        const top: i32 = @intCast(margin + row * line_height);
        if (line.len > 0) _ = try form.child(arena, "STATIC", line, 0, .{ text_left, top, width - text_left - margin, line_height }, 0);
    }
    _ = try form.child(arena, "BUTTON", "Sources...", w.control.tab_stop, .{ margin, bottom, Form.button_width + 10, button_height }, id_sources);
    _ = try form.child(arena, "BUTTON", "Licenses...", w.control.tab_stop, .{ margin + Form.button_width + 18, bottom, Form.button_width + 10, button_height }, id_licenses);
    const close_button = try form.child(arena, "BUTTON", "Close", w.control.tab_stop | w.control.default_button, .{ width - margin - Form.button_width, bottom, Form.button_width, button_height }, w.id_cancel);
    form.show(close_button);
}

pub fn close(dialog: *AboutDialog) void {
    dialog.licenses_dialog.close();
    dialog.sources_dialog.close();
    dialog.closeForm();
}

fn closeForm(dialog: *AboutDialog) void {
    dialog.form.close();
    if (dialog.picture != null) _ = w.DestroyIcon(dialog.picture);
    dialog.picture = null;
}

/// Opens the windows that were asked for, and closes what the operator is
/// done with.
pub fn update(dialog: *AboutDialog, arena: std.mem.Allocator) error{OutOfMemory}!void {
    dialog.follow(arena) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => {},
    };
    if (dialog.form.answer != .none) dialog.close();
}

fn follow(dialog: *AboutDialog, arena: std.mem.Allocator) error{ OutOfMemory, WindowSystem }!void {
    if (dialog.requested) |button| {
        dialog.requested = null;
        if (button == id_sources) try dialog.openSources(arena) else try dialog.openLicenses(arena, dialog.form.handle);
    }
    // A window takes those over it along.
    if (dialog.sources_dialog.form.answer != .none) dialog.licenses_dialog.close();
    _ = try dialog.licenses_dialog.update(arena);
    if (try dialog.sources_dialog.update(arena)) |license| {
        try dialog.openLicenses(arena, dialog.sources_dialog.form.handle);
        dialog.licenses_dialog.showNote(license);
    }
}

fn openSources(dialog: *AboutDialog, arena: std.mem.Allocator) error{ OutOfMemory, WindowSystem }!void {
    const table = try sources.shownTable(arena);
    try dialog.sources_dialog.open(arena, dialog.form.handle, dialog.form.scale, sources_layout, .{ .index = table.text, .links = table.links, .notes = try sources.shownNotes(arena) });
}

/// `owner`: About, or the sources.
fn openLicenses(dialog: *AboutDialog, arena: std.mem.Allocator, owner: w.Handle) error{ OutOfMemory, WindowSystem }!void {
    const texts = try licenses.shown(arena);
    const contents = try licenses.contents(arena, texts);
    try dialog.licenses_dialog.open(arena, owner, dialog.form.scale, licenses_layout, .{ .index = contents.text, .links = contents.links, .notes = texts });
}

fn onButton(form: *Form, button: usize) void {
    const dialog: *AboutDialog = @fieldParentPtr("form", form);
    if (button == id_sources or button == id_licenses) dialog.requested = button;
}
