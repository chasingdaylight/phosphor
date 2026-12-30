//! Every picture of the documentation and what makes it, in the order of
//! `names` in `../../constants/doc_pictures.zig`. They are made in that
//! order: the scene only plays on, and the help window, the last, shows
//! the others.
const std = @import("std");
const Session = @import("Session.zig");
const LabeledPicture = @import("LabeledPicture.zig");
const dialog_pictures = @import("dialog_pictures.zig");
const dome_pictures = @import("dome_pictures.zig");
const window_pictures = @import("window_pictures.zig");
const names = @import("../../constants/doc_pictures.zig").names;

pub const Maker = *const fn (*Session) Session.Error!LabeledPicture;

pub const Entry = struct { name: []const u8, make: Maker };

const makers = [_]Entry{
    .{ .name = "window", .make = window_pictures.window },
    .{ .name = "clocks", .make = window_pictures.clocks },
    .{ .name = "stepping", .make = window_pictures.stepping },
    .{ .name = "button-box", .make = window_pictures.buttonBox },
    .{ .name = "dials", .make = window_pictures.dialPane },
    .{ .name = "dial-menu", .make = window_pictures.dialMenu },
    .{ .name = "command-window", .make = window_pictures.commandWindow },
    .{ .name = "inspector", .make = window_pictures.inspector },
    .{ .name = "theater", .make = dome_pictures.audience },
    .{ .name = "operator", .make = dome_pictures.operator },
    .{ .name = "dome-winter-sky", .make = dome_pictures.winterSky },
    .{ .name = "dome-solar-system", .make = dome_pictures.solarSystem },
    .{ .name = "settings-dialog", .make = dialog_pictures.settings },
    .{ .name = "theater-dialog", .make = dialog_pictures.theater },
    .{ .name = "statistics", .make = dialog_pictures.statistics },
    .{ .name = "about", .make = dialog_pictures.about },
    .{ .name = "editor", .make = dialog_pictures.editor },
    .{ .name = "help", .make = dialog_pictures.help },
};

/// One entry for each name, checked when the program is built.
pub const all = checked: {
    if (makers.len != names.len) @compileError("the pictures of the documentation and their makers differ in number");
    for (makers, names) |entry, name| {
        if (!std.mem.eql(u8, entry.name, name)) @compileError("no maker in this place for the picture " ++ name);
    }
    break :checked makers;
};
