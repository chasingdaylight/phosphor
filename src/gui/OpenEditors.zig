//! The files being edited, each in its own window.
const std = @import("std");
const App = @import("App.zig");
const Editor = @import("Editor.zig");
const Window = @import("Window.zig");

const OpenEditors = @This();

gpa: std.mem.Allocator,
io: std.Io,
open: std.ArrayList(*Editor) = .empty,

pub fn deinit(editors: *OpenEditors) void {
    for (editors.open.items) |editor| editor.deinit();
    editors.open.deinit(editors.gpa);
}

fn openFile(editors: *OpenEditors, window: *const Window, app: *App, file: []const u8) error{OutOfMemory}!void {
    for (editors.open.items) |editor| {
        if (std.ascii.eqlIgnoreCase(editor.document.file, file)) return editor.raise();
    }
    try editors.open.ensureUnusedCapacity(editors.gpa, 1);
    const editor = Editor.open(editors.gpa, editors.io, file, window.handle, window.scale()) catch |err| {
        const reason = switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.FileTooBig => "the file is too big to edit",
            error.CannotRead => "the file cannot be read",
            error.WindowSystem => "the system has no window for it",
        };
        return app.console.appendOutput(.problem, reason);
    };
    editors.open.appendAssumeCapacity(editor);
}

/// Opens the file the console asked for, and runs a step of every editor.
pub fn update(editors: *OpenEditors, window: *const Window, app: *App, seconds: f64) error{OutOfMemory}!void {
    if (app.console.edit_file) |file| {
        app.console.edit_file = null;
        try editors.openFile(window, app, file);
    }
    var index: usize = 0;
    while (index < editors.open.items.len) {
        const editor = editors.open.items[index];
        if (try editor.step(app.player, seconds)) {
            try app.player.library.markEdited(editor.document.file);
            try app.console.appendOutput(.answer, try app.console.arena.allocator().print("Saved {s}; load it again to see it.", .{editor.document.file}));
            app.panes_need_redraw = true;
        }
        if (editor.should_close) {
            _ = editors.open.orderedRemove(index);
            editor.deinit();
        } else index += 1;
    }
}

/// Call before the program ends. False if a file is not saved; the operator
/// is then asked about it.
pub fn closeAll(editors: *OpenEditors) error{OutOfMemory}!bool {
    for (editors.open.items) |editor| {
        try editor.requestClose();
        if (!editor.should_close) return false;
    }
    return true;
}
