//! The pictures of the dialogs, the editor, and the help window. Each is
//! opened as its menu entry opens it, but unseen, and drawn by itself.
const std = @import("std");
const w = @import("win32").everything;
const AboutDialog = @import("../AboutDialog.zig");
const Editor = @import("../Editor.zig");
const HelpWindow = @import("../HelpWindow.zig");
const SettingsDialog = @import("../SettingsDialog.zig");
const StatsDialog = @import("../StatsDialog.zig");
const TheaterDialog = @import("../TheaterDialog.zig");
const Session = @import("Session.zig");
const LabeledPicture = @import("LabeledPicture.zig");
const capture = @import("capture.zig");
const help_pages = @import("../help_pages.zig");
const doc_pictures_constants = @import("../../constants/doc_pictures.zig");

const Error = Session.Error;

/// A show of our own for the editor. `color` is no word of the language,
/// so that the editor has an error to point out.
const editor_sample =
    \\; A ship comes and goes.
    \\       declare local ship
    \\0:00   draw stellar ship
    \\0:02   adjust ship brightness 60 /until +3
    \\+5     adjust ship color 40
    \\0:10   erase stellar ship
    \\       end
    \\
;
const editor_file = "ship.sfa";

/// The help window opens on this page.
const help_page = "docs/window.md";

pub fn settings(session: *Session) Error!LabeledPicture {
    const preferences = session.preferences;
    var dialog: SettingsDialog = .{};
    try dialog.open(session.gpa, session.arena, session.io, session.environ, session.owner, 1, &preferences.settings, session.site, &preferences.zones, &preferences.dial_box, doc_pictures_constants.settings_file);
    defer dialog.close();
    return session.captured(dialog.form.handle, .controls);
}

pub fn theater(session: *Session) Error!LabeledPicture {
    var dialog: TheaterDialog = .{};
    try dialog.open(session.arena, session.owner, 1, session.app.theater.settings, doc_pictures_constants.settings_file);
    defer dialog.form.close();
    return session.captured(dialog.form.handle, .controls);
}

pub fn statistics(session: *Session) Error!LabeledPicture {
    const preferences = session.preferences;
    const library = session.app.player.library;
    var dialog: StatsDialog = .init(session.gpa);
    defer dialog.deinit();
    try dialog.open(session.owner, 1, &.{
        .stars = try library.starTable(),
        .source = library.star_choice.source,
        .slots = &preferences.slots,
        .aliases = library.aliases.len,
        .ad = session.site.ad,
        .zones = &preferences.zones,
    });
    return session.captured(dialog.dialog.form.handle, .controls);
}

pub fn about(session: *Session) Error!LabeledPicture {
    var dialog: AboutDialog = .{};
    try dialog.open(session.arena, session.owner, 1);
    defer dialog.close();
    return session.captured(dialog.form.handle, .controls);
}

/// The editor on a show with an error, small enough to read on a page.
pub fn editor(session: *Session) Error!LabeledPicture {
    session.work.writeFile(session.io, .{ .sub_path = editor_file, .data = editor_sample }) catch return error.CannotWrite;
    const file = try std.Io.Dir.path.join(session.arena, &.{ session.work_path, editor_file });
    const editor_window = try Editor.open(session.gpa, session.io, file, session.owner, 1);
    defer editor_window.deinit();
    var window_width: i32 = doc_pictures_constants.editor_width;
    var window_height: i32 = doc_pictures_constants.editor_height;
    // The second time makes up for the frame and the menu.
    for (0..2) |_| {
        _ = w.SetWindowPos(editor_window.handle, null, 0, 0, window_width, window_height, .{ .NOMOVE = 1, .NOZORDER = 1, .NOACTIVATE = 1 });
        var client_rect: w.RECT = std.mem.zeroes(w.RECT);
        _ = w.GetClientRect(editor_window.handle, &client_rect);
        window_width += doc_pictures_constants.editor_width - client_rect.right;
        window_height += doc_pictures_constants.editor_height - client_rect.bottom;
    }
    // Long enough for it to look for errors and to color the text.
    for (0..3) |_| {
        capture.processMessages();
        _ = try editor_window.step(session.app.player, 1);
    }
    return session.captured(editor_window.handle, .controls);
}

/// The help window. It shows the pictures of this run.
pub fn help(session: *Session) Error!LabeledPicture {
    const page = for (help_pages.all, 0..) |page, index| {
        if (std.mem.eql(u8, page.path, help_page)) break index;
    } else help_pages.start;
    var window: HelpWindow = .{};
    try window.open(session.gpa, session.owner, 1, page);
    defer window.close();
    return session.captured(window.form.handle, .pictures);
}
