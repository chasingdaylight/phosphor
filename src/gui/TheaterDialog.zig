//! The window for the theater and the projector's beam. It stays open
//! beside the main window, and what is changed in it is seen at once.
const std = @import("std");
const w = @import("win32/constants.zig");
const Form = @import("Form.zig");
const Settings = @import("../theater/Settings.zig");
const seating = @import("../theater/seating.zig");

const TheaterDialog = @This();

const Number = Settings.Number;

const id_usual = 100;

/// The slider goes by `step`; the box takes any number.
const rows = [_]struct { number: Number, label: []const u8, step: f64 }{
    .{ .number = .diameter, .label = "Dome: diameter (m)", .step = 0.5 },
    .{ .number = .tilt, .label = "Dome: tilt to the front (degrees)", .step = 1 },
    .{ .number = .rim, .label = "Dome: height of the rim (m)", .step = 0.1 },
    .{ .number = .field, .label = "Dome: sky it shows (degrees)", .step = 5 },
    .{ .number = .beam, .label = "Projector: beam width (%)", .step = 5 },
    .{ .number = .brightness, .label = "Projector: beam brightness (%)", .step = 5 },
    .{ .number = .light, .label = "Audience's view: picture light (%)", .step = 5 },
};
const plans = std.enums.values(seating.Plan);

const about =
    "The projector's beam is drawn that way everywhere, in the dome master too. " ++
    "The picture light only makes the finished picture brighter or darker in the audience's view, with the room that it lights.";

// Sizes at 100 percent.
const width = 600;
const margin = 14;
const label_width = 220;
const box_width = 64;
const line_height = 32;
const about_height = 52;
const note_height = 36;
const height = 2 * margin + (rows.len + 1) * line_height + about_height + note_height + Form.box_height + 12;

const Row = struct {
    slider: w.Handle = null,
    box: w.Handle = null,
    /// As last seen, to tell what the operator changed.
    place: isize = 0,
    text: [32]u16 = undefined,
    length: usize = 0,

    /// True if the text is another than the last time.
    fn look(row: *Row) bool {
        var text: [32]u16 = undefined;
        const length: usize = @intCast(@max(w.GetWindowTextW(row.box, &text, text.len), 0));
        if (std.mem.eql(u16, text[0..length], row.text[0..row.length])) return false;
        row.text = text;
        row.length = length;
        return true;
    }

    fn write(row: *Row, value: f64) void {
        var buffer: [32]u8 = undefined;
        const words = std.mem.printSentinel(&buffer, "{d}", .{value}, 0) catch return;
        _ = w.SetWindowTextA(row.box, words);
        _ = row.look();
    }

    fn read(row: *const Row, number: Number) ?f64 {
        var buffer: [32]u8 = undefined;
        for (row.text[0..row.length], buffer[0..row.length]) |char, *slot| slot.* = std.math.cast(u8, char) orelse return null;
        return number.read(std.mem.trim(u8, buffer[0..row.length], " \t"));
    }

    fn slide(row: *Row, value: f64, step: f64) void {
        _ = w.SendMessageW(row.slider, w.track_bar.set_place, 1, placeOf(value, step));
        row.place = w.SendMessageW(row.slider, w.track_bar.place, 0, 0);
    }
};

form: Form = .{ .on_button = onButton },
controls: [rows.len]Row = @splat(.{}),
seats: w.Handle = null,
/// What is saved, for the line below.
note: [:0]const u8 = "",
/// When it was opened, and now.
before: Settings = .{},
settings: Settings = .{},
/// The usual values were asked for.
reset: bool = false,

/// `dialog` must not move while it is open.
pub fn open(dialog: *TheaterDialog, arena: std.mem.Allocator, owner: w.Handle, scale: f64, settings: Settings, file: ?[]const u8) error{ OutOfMemory, WindowSystem }!void {
    const form = &dialog.form;
    if (form.handle != null) {
        _ = w.SetFocus(form.handle);
        return;
    }
    dialog.* = .{ .before = settings, .settings = settings };
    try form.open(owner, scale, w.wide("Theater"), .{ .width = width, .height = height, .place = .corner });
    errdefer form.close();
    var top: i32 = margin;
    const right = width - margin;
    for (rows, &dialog.controls) |it, *row| {
        _ = try form.child(arena, "STATIC", it.label, 0, .{ margin, top + 3, label_width, Form.box_height }, 0);
        row.slider = try form.child(arena, w.track_bar.class, "", w.track_bar.style, .{ margin + label_width, top, right - box_width - 8 - margin - label_width, Form.box_height + 2 }, 0);
        row.box = try form.child(arena, "EDIT", "", w.control.edit, .{ right - box_width, top, box_width, Form.box_height }, 0);
        const least, const most = it.number.range();
        _ = w.SendMessageW(row.slider, w.track_bar.set_least, 0, placeOf(least, it.step));
        _ = w.SendMessageW(row.slider, w.track_bar.set_most, 0, placeOf(most, it.step));
        _ = w.SendMessageW(row.slider, w.track_bar.set_page, 0, 5);
        top += line_height;
    }
    _ = try form.child(arena, "STATIC", "Seats", 0, .{ margin, top + 3, label_width, Form.box_height }, 0);
    // The height is that of the list when it is down.
    dialog.seats = try form.child(arena, "COMBOBOX", "", w.control.choice, .{ margin + label_width, top, 120, 6 * Form.box_height }, 0);
    for (plans) |plan| {
        const words = try Form.wideOf(arena, switch (plan) {
            .rows => "Rows",
            .rings => "Rings",
            .none => "None",
        });
        _ = w.SendMessageW(dialog.seats, w.combo_box.add, 0, @bitCast(@intFromPtr(words.ptr)));
    }
    top += line_height + 4;
    _ = try form.child(arena, "STATIC", about, 0, .{ margin, top, width - 2 * margin, about_height }, 0);
    top += about_height;
    dialog.note = if (file) |name|
        try arena.printSentinel("Changes are saved when this window closes, in {s}", .{name}, 0)
    else
        "There is no place to save these; they hold for this run.";
    form.status = try form.child(arena, "STATIC", dialog.note, 0, .{ margin, top, width - 2 * margin, note_height }, 0);
    top += note_height + 8;
    _ = try form.child(arena, "BUTTON", "Usual values", w.control.tab_stop, .{ margin, top, 110, Form.box_height + 4 }, id_usual);
    _ = try form.child(arena, "BUTTON", "Close", w.control.tab_stop | w.control.default_button, .{ right - Form.button_width, top, Form.button_width, Form.box_height + 4 }, w.id_cancel);
    dialog.fill();
    form.showBeside(dialog.controls[0].slider);
}

fn fill(dialog: *TheaterDialog) void {
    for (rows, &dialog.controls) |it, *row| {
        const value = it.number.in(&dialog.settings).*;
        row.write(value);
        row.slide(value, it.step);
    }
    dialog.boundRim();
    _ = w.SendMessageW(dialog.seats, w.combo_box.select, @backingInt(dialog.settings.seats), 0);
    dialog.form.setStatus(dialog.note);
}

/// The rim's slider ends where the dome allows no more.
fn boundRim(dialog: *TheaterDialog) void {
    for (rows, &dialog.controls) |it, *row| if (it.number == .rim) {
        _ = w.SendMessageW(row.slider, w.track_bar.set_most, 1, placeOf(Settings.highestRim(dialog.settings.diameter), it.step));
        row.slide(dialog.settings.rim, it.step);
    };
}

/// Takes what was changed since the last call; true if anything was.
pub fn update(dialog: *TheaterDialog) bool {
    if (dialog.form.handle == null) return false;
    const old = dialog.settings;
    if (dialog.reset) {
        dialog.reset = false;
        dialog.settings = .{};
        dialog.fill();
        return !std.meta.eql(old, dialog.settings);
    }
    for (rows, &dialog.controls) |it, *row| {
        const value = it.number.in(&dialog.settings);
        const place = w.SendMessageW(row.slider, w.track_bar.place, 0, 0);
        if (place != row.place) {
            row.place = place;
            value.* = valueOf(place, it.step);
            row.write(value.*);
            dialog.form.setStatus(dialog.note);
        } else if (row.look()) {
            if (row.read(it.number)) |number| {
                value.* = number;
                row.slide(number, it.step);
                dialog.form.setStatus(dialog.note);
            } else {
                var buffer: [64]u8 = undefined;
                const least, const most = it.number.range();
                dialog.form.setStatus(std.mem.printSentinel(&buffer, "That must be a number from {d} to {d}.", .{ least, most }, 0) catch "That cannot be.");
            }
        }
    }
    if (std.math.cast(usize, w.SendMessageW(dialog.seats, w.combo_box.selected, 0, 0))) |chosen| {
        if (chosen < plans.len) dialog.settings.seats = plans[chosen];
    }
    if (old.diameter != dialog.settings.diameter) dialog.boundRim();
    return !std.meta.eql(old, dialog.settings);
}

fn placeOf(value: f64, step: f64) isize {
    return @intFromFloat(@round(value / step));
}

/// Without the last digits that steps of a tenth leave.
fn valueOf(place: isize, step: f64) f64 {
    return @round(@as(f64, @floatFromInt(place)) * step * 10) / 10;
}

fn onButton(form: *Form, button: usize) void {
    const dialog: *TheaterDialog = @fieldParentPtr("form", form);
    if (button == id_usual) dialog.reset = true;
}

test "theater dialog: the sliders reach every end, and their values are short" {
    for (rows) |it| for (it.number.range()) |end| {
        try std.testing.expectEqual(end, valueOf(placeOf(end, it.step), it.step));
    };
    try std.testing.expectEqual(2.4, valueOf(24, 0.1));
}
