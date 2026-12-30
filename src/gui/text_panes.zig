//! Routes the mouse, the keys, and the clipboard to the panes whose text can
//! be selected: the typed line, the command output, the messages, the line
//! about what is playing, and the inspector.
const std = @import("std");
const App = @import("App.zig");
const Screen = @import("Screen.zig");
const At = @import("Window.zig").Event.At;

/// Where the mouse selects, and what Copy and Select all apply to.
pub const Target = enum { line, commands, messages, playing, inspector };

pub fn holds(screen: *const Screen, at: At) bool {
    return screen.messages.box.contains(at.x, at.y) or screen.console.box.contains(at.x, at.y) or screen.inspector.box.contains(at.x, at.y);
}

/// Ends all selections but that of the typed line.
pub fn clear(screen: *Screen) void {
    screen.console.view.clear();
    screen.messages.view.clear();
    screen.messages.playing.clear();
    screen.inspector.view.clear();
}

/// The mouse button went up.
pub fn release(screen: *Screen) void {
    screen.messages.view.drag_target = .nothing;
    screen.messages.playing.drag_target = .nothing;
    screen.console.view.drag_target = .nothing;
    screen.inspector.view.drag_target = .nothing;
}

/// The mouse button went down outside the buttons, the dials, and the views.
pub fn press(app: *App, screen: *Screen, at: At) error{OutOfMemory}!void {
    if (screen.inspector.press(at.x, at.y)) return;
    if (!holds(screen, at)) return;
    // Only one has a selection, but a scroll bar can be held besides.
    if (screen.messages.playing.press(screen.messages.playingLine(), at.x, at.y)) {
        beginSelection(app, screen, .playing, at);
    } else if (screen.messages.view.press(app.messages(), at.x, at.y)) {
        const selects = screen.messages.view.drag_target == .text;
        if (selects) beginSelection(app, screen, .messages, at) else setDragTarget(app, .messages, at);
    } else if (screen.inspector.view.press(screen.inspector.source(), at.x, at.y)) {
        const selects = screen.inspector.view.drag_target == .text;
        if (selects) beginSelection(app, screen, .inspector, at) else setDragTarget(app, .inspector, at);
    } else if (screen.console.view.press(app.commands(), at.x, at.y)) {
        setDragTarget(app, .commands, at);
    } else if (screen.console.box.contains(at.x, at.y)) {
        app.text_target = .line;
        if (screen.console.charAt(at.x, at.y)) |place| {
            app.drag_position = at;
            return app.console.moveCursorTo(place, false);
        }
    }
    if (screen.messages.view.drag_target != .bar and screen.console.view.drag_target != .bar and screen.inspector.view.drag_target != .bar) app.console.mark = null;
}

fn setDragTarget(app: *App, target: Target, at: At) void {
    app.text_target = target;
    app.drag_position = at;
}

/// Begins a selection there, which ends those elsewhere.
fn beginSelection(app: *App, screen: *Screen, target: Target, at: At) void {
    setDragTarget(app, target, at);
    if (target != .commands) screen.console.view.clear();
    if (target != .messages) screen.messages.view.clear();
    if (target != .playing) screen.messages.playing.clear();
    if (target != .inspector) screen.inspector.view.clear();
}

/// The mouse moved with the button down.
pub fn drag(app: *App, screen: *Screen, at: At) error{OutOfMemory}!void {
    switch (app.text_target) {
        .messages => screen.messages.view.drag(app.messages(), at.x, at.y),
        .playing => screen.messages.playing.drag(screen.messages.playingLine(), at.x, at.y),
        .inspector => screen.inspector.view.drag(screen.inspector.source(), at.x, at.y),
        .commands => screen.console.view.drag(app.commands(), at.x, at.y),
        .line => if (app.console.line.items.len > 0) try app.console.moveCursorTo(screen.console.charNear(at.x), true),
    }
}

pub fn selectAll(app: *App, screen: *Screen) void {
    switch (app.text_target) {
        .line => app.console.selectAll(),
        .commands => screen.console.view.selectAll(app.commands()),
        .messages => screen.messages.view.selectAll(app.messages()),
        .playing => screen.messages.playing.selectAll(screen.messages.playingLine()),
        .inspector => screen.inspector.view.selectAll(screen.inspector.source()),
    }
}

/// The selection, which the caller frees; null if there is none.
pub fn copy(app: *App, screen: *Screen, gpa: std.mem.Allocator) error{OutOfMemory}!?[]u8 {
    return switch (app.text_target) {
        .line => if (app.console.selected()) |it| try gpa.dupe(u8, app.console.line.items[it[0]..it[1]]) else null,
        .commands => screen.console.view.copy(gpa, app.commands()),
        .messages => screen.messages.view.copy(gpa, app.messages()),
        .playing => screen.messages.playing.copy(gpa, screen.messages.playingLine()),
        .inspector => screen.inspector.view.copy(gpa, screen.inspector.source()),
    };
}

/// Up is positive.
pub fn page(app: *App, screen: *Screen, pages: i64) void {
    switch (app.text_target) {
        .messages, .playing => screen.messages.view.page(app.messages(), pages),
        .inspector => screen.inspector.view.page(screen.inspector.source(), pages),
        .line, .commands => screen.console.view.page(app.commands(), pages),
    }
}

pub fn wheel(app: *App, screen: *Screen, at: At, lines: i32) void {
    if (screen.console.box.contains(at.x, at.y)) screen.console.wheel(&app.console, at.x, at.y, lines);
    if (screen.messages.box.contains(at.x, at.y)) screen.messages.view.scrollBy(app.messages(), lines);
    if (screen.inspector.box.contains(at.x, at.y)) screen.inspector.view.scrollBy(screen.inspector.source(), lines);
}
