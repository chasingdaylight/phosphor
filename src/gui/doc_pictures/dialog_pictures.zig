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
const Sheet = @import("Sheet.zig");
const capture = @import("capture.zig");
const help_pages = @import("../help_pages.zig");
const sizes = @import("../../constants/doc_pictures.zig");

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

pub fn settings(session: *Session) Error!Sheet {
    const preferences = session.preferences;
    var dialog: SettingsDialog = .{};
    try dialog.open(session.gpa, session.arena, session.io, session.environ, session.owner, 1, &preferences.settings, session.site, &preferences.zones, &preferences.dial_box, sizes.settings_file);
    defer dialog.close();
    return session.captured(dialog.form.handle, .controls);
}

pub fn theater(session: *Session) Error!Sheet {
    var dialog: TheaterDialog = .{};
    try dialog.open(session.arena, session.owner, 1, session.app.theater.settings, sizes.settings_file);
    defer dialog.form.close();
    return session.captured(dialog.form.handle, .controls);
}

pub fn statistics(session: *Session) Error!Sheet {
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

pub fn about(session: *Session) Error!Sheet {
    var dialog: AboutDialog = .{};
    try dialog.open(session.arena, session.owner, 1);
    defer dialog.close();
    return session.captured(dialog.form.handle, .controls);
}

/// The editor on a show with an error, small enough to read on a page.
pub fn editor(session: *Session) Error!Sheet {
    session.work.writeFile(session.io, .{ .sub_path = editor_file, .data = editor_sample }) catch return error.CannotWrite;
    const file = try std.Io.Dir.path.join(session.arena, &.{ session.work_path, editor_file });
    const made = try Editor.open(session.gpa, session.io, file, session.owner, 1);
    defer made.deinit();
    var wide: i32 = sizes.editor_width;
    var high: i32 = sizes.editor_height;
    // The second time makes up for the frame and the menu.
    for (0..2) |_| {
        _ = w.SetWindowPos(made.handle, null, 0, 0, wide, high, .{ .NOMOVE = 1, .NOZORDER = 1, .NOACTIVATE = 1 });
        var inside: w.RECT = std.mem.zeroes(w.RECT);
        _ = w.GetClientRect(made.handle, &inside);
        wide += sizes.editor_width - inside.right;
        high += sizes.editor_height - inside.bottom;
    }
    // Long enough for it to look for errors and to color the text.
    for (0..3) |_| {
        capture.pump();
        _ = try made.step(session.app.player, 1);
    }
    return session.captured(made.handle, .controls);
}

/// The help window. It shows the pictures of this run.
pub fn help(session: *Session) Error!Sheet {
    const page = for (help_pages.all, 0..) |page, index| {
        if (std.mem.eql(u8, page.path, help_page)) break index;
    } else help_pages.start;
    var window: HelpWindow = .{};
    try window.open(session.gpa, session.owner, 1, page);
    defer window.close();
    return session.captured(window.form.handle, .pictures);
}
