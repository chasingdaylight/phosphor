//! The About window: version, license, and buttons for the data sources and
//! the licenses.
const std = @import("std");
const build_options = @import("build_options");
const show_window = @import("win32/show.zig");
const web_pages = @import("../constants/web_pages.zig");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const font_files = @import("win32/fonts.zig");
const Form = @import("Form.zig");
const NotesDialog = @import("NotesDialog.zig");
const licenses = @import("licenses.zig");
const sources = @import("sources.zig");

const AboutDialog = @This();

const id_sources = 100;
const id_licenses = 101;

const sources_layout: NotesDialog.Layout = .{
    .title = w.L("Sources of the built-in data"),
    .width = 1290,
    .index_height = 350,
    .tabs = &.{ 88, 218, 543, 718 },
};
const licenses_layout: NotesDialog.Layout = .{ .title = w.L("Licenses"), .width = 760, .index_height = 206 };

// Sizes at 100 percent.
const width = 600;
const margin = 14;
const icon_size = 64;
const text_left = margin + icon_size + margin;
const line_height = 22;
const button_height = Form.box_height + 4;

/// An empty line is a gap.
const lines = [_][]const u8{
    "Phosphor " ++ build_options.version,
    "An interpreter and beam renderer for Digistar II shows.",
    "",
    "Copyright (c) 2026 Randy Eckman/Chasing Daylight Technologies LLC",
    "MIT license.",
    web_pages.home,
    "",
    "The stars, orbits, and drawings that are built in come from the",
    "sources in the table.",
};

/// The first line in the pictures of the documentation.
const pictured_first_line = "Phosphor " ++ build_options.pictured_version;

/// In bold, below the lines.
const notice =
    "Phosphor is an independent emulation of the Digistar II and contains none of its software. " ++
    "Digistar is a trademark of Evans & Sutherland, a Cosm company. " ++
    "Neither company made, sponsors, or endorses Phosphor, or has any part in it.";
const notice_height = 3 * line_height;

form: Form = .{ .on_button = onButton },
sources_dialog: NotesDialog = .{},
/// Opens over About or over the sources.
licenses_dialog: NotesDialog = .{},
/// The program icon.
icon: ?w.HICON = null,
bold: ?w.HFONT = null,
/// The button that was pressed.
requested: ?usize = null,

/// `dialog` must not move while it is open.
pub fn open(dialog: *AboutDialog, arena: std.mem.Allocator, owner: ?w.HWND, scale: f64) error{OutOfMemory}!void {
    dialog.build(arena, owner, scale) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => {},
    };
}

fn build(dialog: *AboutDialog, arena: std.mem.Allocator, owner: ?w.HWND, scale: f64) error{ OutOfMemory, WindowSystem }!void {
    const form = &dialog.form;
    if (form.handle != null) return;
    const notice_top = 2 * margin + lines.len * line_height;
    const bottom = notice_top + notice_height + margin;
    try form.open(owner, scale, w.L("About Phosphor"), .{ .width = width, .height = bottom + button_height + margin });
    errdefer dialog.closeForm();
    const icon_pixels = form.scaled(icon_size);
    dialog.icon = @ptrCast(w.LoadImageA(w.GetModuleHandleA(null), extra.program_icon, w.IMAGE_ICON, icon_pixels, icon_pixels, .{}));
    const frame = try form.child(arena, "STATIC", "", extra.style.icon, .{ margin, margin, icon_size, icon_size }, 0);
    _ = w.SendMessageW(frame, w.STM_SETICON, @intFromPtr(dialog.icon), 0);
    for (lines, 0..) |written, row| {
        const line = if (row == 0 and show_window.offscreen_owner != null) pictured_first_line else written;
        const top: i32 = @intCast(margin + row * line_height);
        if (line.len > 0) _ = try form.child(arena, "STATIC", line, 0, .{ text_left, top, width - text_left - margin, line_height }, 0);
    }
    // A single ampersand would underline the next letter.
    const escaped_notice = try std.mem.replaceOwned(u8, arena, notice, "&", "&&");
    const notice_label = try form.child(arena, "STATIC", escaped_notice, 0, .{ text_left, notice_top, width - text_left - margin, notice_height }, 0);
    dialog.bold = extra.newFont(form.scaled(12), font_files.sans, w.FW_BOLD);
    _ = w.SendMessageW(notice_label, w.WM_SETFONT, @intFromPtr(dialog.bold), 0);
    _ = try form.child(arena, "BUTTON", "Sources...", extra.style.tab_stop, .{ margin, bottom, Form.button_width + 10, button_height }, id_sources);
    _ = try form.child(arena, "BUTTON", "Licenses...", extra.style.tab_stop, .{ margin + Form.button_width + 18, bottom, Form.button_width + 10, button_height }, id_licenses);
    const close_button = try form.child(arena, "BUTTON", "Close", extra.style.tab_stop | extra.style.default_button, .{ width - margin - Form.button_width, bottom, Form.button_width, button_height }, @backingInt(w.IDCANCEL));
    form.show(close_button);
}

pub fn close(dialog: *AboutDialog) void {
    dialog.licenses_dialog.close();
    dialog.sources_dialog.close();
    dialog.closeForm();
}

fn closeForm(dialog: *AboutDialog) void {
    dialog.form.close();
    if (dialog.icon != null) _ = w.DestroyIcon(dialog.icon);
    dialog.icon = null;
    if (dialog.bold != null) _ = w.DeleteObject(dialog.bold);
    dialog.bold = null;
}

/// Opens requested windows and closes finished ones.
pub fn update(dialog: *AboutDialog, arena: std.mem.Allocator) error{OutOfMemory}!void {
    dialog.handleRequests(arena) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => {},
    };
    if (dialog.form.answer != .none) dialog.close();
}

fn handleRequests(dialog: *AboutDialog, arena: std.mem.Allocator) error{ OutOfMemory, WindowSystem }!void {
    if (dialog.requested) |button| {
        dialog.requested = null;
        if (button == id_sources) try dialog.openSources(arena) else try dialog.openLicenses(arena, dialog.form.handle);
    }
    // Closing a window also closes those over it.
    if (dialog.sources_dialog.form.answer != .none) dialog.licenses_dialog.close();
    _ = try dialog.licenses_dialog.update(arena);
    if (try dialog.sources_dialog.update(arena)) |license| {
        try dialog.openLicenses(arena, dialog.sources_dialog.form.handle);
        dialog.licenses_dialog.showNote(license);
    }
}

fn openSources(dialog: *AboutDialog, arena: std.mem.Allocator) error{ OutOfMemory, WindowSystem }!void {
    const table = try sources.buildTable(arena);
    try dialog.sources_dialog.open(arena, dialog.form.handle, dialog.form.scale, sources_layout, .{ .index = table.text, .links = table.links, .notes = try sources.toNotes(arena) });
}

/// `owner` is About or the sources.
fn openLicenses(dialog: *AboutDialog, arena: std.mem.Allocator, owner: ?w.HWND) error{ OutOfMemory, WindowSystem }!void {
    const texts = try licenses.toNotes(arena);
    const contents = try licenses.contents(arena, texts);
    try dialog.licenses_dialog.open(arena, owner, dialog.form.scale, licenses_layout, .{ .index = contents.text, .links = contents.links, .notes = texts });
}

fn onButton(form: *Form, button: usize) void {
    const dialog: *AboutDialog = @fieldParentPtr("form", form);
    if (button == id_sources or button == id_licenses) dialog.requested = button;
}
