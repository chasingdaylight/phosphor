//! The window for the theater and the projector beam. It stays open beside
//! the main window, and changes show at once.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const Form = @import("Form.zig");
const color_dialog = @import("color_dialog.zig");
const Settings = @import("../theater/Settings.zig");
const seating = @import("../theater/seating.zig");
const Rate = @import("../show/frame_rate.zig").Rate;

const TheaterDialog = @This();

const Number = Settings.Number;

const id_defaults = 100;
const id_cove = 101;

/// The slider moves by `step`; the box takes any number.
pub const rows = [_]struct { number: Number, label: []const u8, step: f64 }{
    .{ .number = .diameter, .label = "Dome: diameter (m)", .step = 0.5 },
    .{ .number = .tilt, .label = "Dome: tilt to the front (degrees)", .step = 1 },
    .{ .number = .rim, .label = "Dome: height of the rim (m)", .step = 0.1 },
    .{ .number = .field, .label = "Dome: sky it shows (degrees)", .step = 5 },
    .{ .number = .beam, .label = "Projector: beam width (%)", .step = 5 },
    .{ .number = .brightness, .label = "Projector: beam brightness (%)", .step = 5 },
    .{ .number = .saturation, .label = "Projector: beam saturation (%)", .step = 5 },
    .{ .number = .light, .label = "Theater view: picture light (%)", .step = 5 },
    .{ .number = .dark, .label = "Room with the house lights off (%)", .step = 1 },
    .{ .number = .bright, .label = "Room with the house lights on (%)", .step = 5 },
    .{ .number = .reflectivity, .label = "Seats: light they throw back (%)", .step = 5 },
    .{ .number = .cove_red, .label = "Cove lights: red", .step = 5 },
    .{ .number = .cove_green, .label = "Cove lights: green", .step = 5 },
    .{ .number = .cove_blue, .label = "Cove lights: blue", .step = 5 },
    .{ .number = .taper, .label = "Strobe: taper of the flash (s)", .step = 0.05 },
    .{ .number = .render_fps, .label = "Render rate (fps)", .step = 1 },
};
/// The parts of the cove color, which also have a dialog.
const cove = [_]Number{ .cove_red, .cove_green, .cove_blue };
const plans = std.enums.values(seating.Plan);
const rates = std.enums.values(Rate);

const about =
    "The projector beam is drawn that way everywhere, in the dome master too: a saturation of 0 is white, and 100 the greenest. " ++
    "The picture light only makes the finished picture brighter or darker in the theater view, with the room that it lights. " ++
    "The light of the room goes from 0, pitch black, to 100, fully lit, with fine steps near the dark. " ++
    "Red, green, and blue go from 0 to 255.";

// Sizes at 100 percent.
const width = 600;
const margin = 14;
const label_width = 220;
const box_width = 64;
const choice_width = 120;
const line_height = 28;
const about_height = 68;
const note_height = 36;
const height = 2 * margin + (rows.len + 3) * line_height + about_height + note_height + Form.box_height + 12;

const Row = struct {
    slider: ?w.HWND = null,
    box: ?w.HWND = null,
    /// As last seen, to detect changes by the operator.
    slider_position: isize = 0,
    text: [32]u16 = undefined,
    length: usize = 0,

    /// True if the text changed since the last call.
    fn textChanged(row: *Row) bool {
        var text: [32]u16 = undefined;
        const length: usize = @intCast(@max(w.GetWindowTextW(row.box, @ptrCast(&text), text.len), 0));
        if (std.mem.eql(u16, text[0..length], row.text[0..row.length])) return false;
        row.text = text;
        row.length = length;
        return true;
    }

    fn write(row: *Row, value: f64) void {
        var buffer: [32]u8 = undefined;
        const text = std.mem.printSentinel(&buffer, "{d}", .{value}, 0) catch return;
        _ = w.SetWindowTextA(row.box, text);
        _ = row.textChanged();
    }

    fn read(row: *const Row, number: Number) ?f64 {
        var buffer: [32]u8 = undefined;
        for (row.text[0..row.length], buffer[0..row.length]) |char, *slot| slot.* = std.math.cast(u8, char) orelse return null;
        return number.read(std.mem.trim(u8, buffer[0..row.length], " \t"));
    }

    fn setSlider(row: *Row, value: f64, step: f64) void {
        _ = w.SendMessageW(row.slider, w.TBM_SETPOS, 1, sliderPosition(value, step));
        row.slider_position = w.SendMessageW(row.slider, extra.slider_position, 0, 0);
    }
};

form: Form = .{ .on_button = onButton },
controls: [rows.len]Row = @splat(.{}),
seats: ?w.HWND = null,
sync_fps: ?w.HWND = null,
sync_dropframe: ?w.HWND = null,
/// The status line about what is saved.
note: [:0]const u8 = "",
/// The settings when it was opened, and now.
initial: Settings = .{},
settings: Settings = .{},
/// The usual values were requested.
reset_requested: bool = false,
/// Chosen in the color dialog.
picked: ?color_dialog.Color = null,

/// `dialog` must not move while it is open.
pub fn open(dialog: *TheaterDialog, arena: std.mem.Allocator, owner: ?w.HWND, scale: f64, settings: Settings, file: ?[]const u8) error{ OutOfMemory, WindowSystem }!void {
    const form = &dialog.form;
    if (form.handle != null) {
        _ = w.SetFocus(form.handle);
        return;
    }
    dialog.* = .{ .initial = settings, .settings = settings };
    try form.open(owner, scale, w.L("Theater"), .{ .width = width, .height = height, .place = .corner });
    errdefer form.close();
    var top: i32 = margin;
    const right = width - margin;
    for (rows, &dialog.controls) |it, *row| {
        if (it.number == cove[0]) {
            _ = try form.child(arena, "STATIC", "Cove lights: color", 0, .{ margin, top + 3, label_width, Form.box_height }, 0);
            _ = try form.child(arena, "BUTTON", "Choose...", extra.style.tab_stop, .{ margin + label_width, top, Form.button_width, Form.box_height + 2 }, id_cove);
            top += line_height;
        }
        _ = try form.child(arena, "STATIC", it.label, 0, .{ margin, top + 3, label_width, Form.box_height }, 0);
        row.slider = try form.child(arena, w.TRACKBAR_CLASS, "", extra.style.slider, .{ margin + label_width, top, right - box_width - 8 - margin - label_width, Form.box_height + 2 }, 0);
        row.box = try form.child(arena, "EDIT", "", extra.style.edit, .{ right - box_width, top, box_width, Form.box_height }, 0);
        const range_min, const range_max = it.number.range();
        _ = w.SendMessageW(row.slider, w.TBM_SETRANGEMIN, 0, sliderPosition(range_min, it.step));
        _ = w.SendMessageW(row.slider, w.TBM_SETRANGEMAX, 0, sliderPosition(range_max, it.step));
        _ = w.SendMessageW(row.slider, w.TBM_SETPAGESIZE, 0, 5);
        top += line_height;
    }
    _ = try form.child(arena, "STATIC", "Seats", 0, .{ margin, top + 3, label_width, Form.box_height }, 0);
    // The height includes the open list.
    dialog.seats = try form.child(arena, "COMBOBOX", "", extra.style.choice, .{ margin + label_width, top, choice_width, 6 * Form.box_height }, 0);
    for (plans) |plan| {
        const wide_label = try Form.wideOf(arena, switch (plan) {
            .rows => "Rows",
            .rings => "Rings",
            .none => "None",
        });
        _ = w.SendMessageW(dialog.seats, w.CB_ADDSTRING, 0, @bitCast(@intFromPtr(wide_label.ptr)));
    }
    top += line_height;
    _ = try form.child(arena, "STATIC", "Sync rate (fps)", 0, .{ margin, top + 3, label_width, Form.box_height }, 0);
    dialog.sync_fps = try form.child(arena, "COMBOBOX", "", extra.style.choice, .{ margin + label_width, top, choice_width, (rates.len + 2) * Form.box_height }, 0);
    for (rates) |rate| {
        const wide_label = try Form.wideOf(arena, rate.title());
        _ = w.SendMessageW(dialog.sync_fps, w.CB_ADDSTRING, 0, @bitCast(@intFromPtr(wide_label.ptr)));
    }
    const check_left = margin + label_width + choice_width + 16;
    dialog.sync_dropframe = try form.child(arena, "BUTTON", "Drop-frame at 29.97 and 59.94", extra.style.tab_stop | extra.style.check, .{ check_left, top, right - check_left, Form.box_height }, 0);
    top += line_height + 4;
    _ = try form.child(arena, "STATIC", about, 0, .{ margin, top, width - 2 * margin, about_height }, 0);
    top += about_height;
    dialog.note = if (file) |name|
        try arena.printSentinel("Changes are saved when this window closes, in {s}", .{name}, 0)
    else
        "There is no place to save these; they hold for this run.";
    form.status = try form.child(arena, "STATIC", dialog.note, 0, .{ margin, top, width - 2 * margin, note_height }, 0);
    top += note_height + 8;
    _ = try form.child(arena, "BUTTON", "Usual values", extra.style.tab_stop, .{ margin, top, 110, Form.box_height + 4 }, id_defaults);
    _ = try form.child(arena, "BUTTON", "Close", extra.style.tab_stop | extra.style.default_button, .{ right - Form.button_width, top, Form.button_width, Form.box_height + 4 }, @backingInt(w.IDCANCEL));
    dialog.fill();
    form.showBeside(dialog.controls[0].slider);
}

fn fill(dialog: *TheaterDialog) void {
    for (rows, &dialog.controls) |it, *row| {
        const value = it.number.fieldPtr(&dialog.settings).*;
        row.write(value);
        row.setSlider(value, it.step);
    }
    dialog.boundRim();
    _ = w.SendMessageW(dialog.seats, w.CB_SETCURSEL, @backingInt(dialog.settings.seats), 0);
    _ = w.SendMessageW(dialog.sync_fps, w.CB_SETCURSEL, @backingInt(dialog.settings.sync_fps), 0);
    _ = w.SendMessageW(dialog.sync_dropframe, w.BM_SETCHECK, @intFromBool(dialog.settings.sync_dropframe), 0);
    dialog.form.setStatus(dialog.note);
}

/// Ends the rim slider at the highest rim the dome allows.
fn boundRim(dialog: *TheaterDialog) void {
    for (rows, &dialog.controls) |it, *row| if (it.number == .rim) {
        _ = w.SendMessageW(row.slider, w.TBM_SETRANGEMAX, 1, sliderPosition(Settings.highestRim(dialog.settings.diameter), it.step));
        row.setSlider(dialog.settings.rim, it.step);
    };
}

/// Takes the changes since the last call; true if there were any.
pub fn update(dialog: *TheaterDialog) bool {
    if (dialog.form.handle == null) return false;
    const old = dialog.settings;
    if (dialog.reset_requested) {
        dialog.reset_requested = false;
        dialog.settings = .{};
        dialog.fill();
        return !std.meta.eql(old, dialog.settings);
    }
    if (dialog.picked) |color| {
        dialog.picked = null;
        for (cove, color) |number, part| number.fieldPtr(&dialog.settings).* = part;
        dialog.fill();
        return !std.meta.eql(old, dialog.settings);
    }
    for (rows, &dialog.controls) |it, *row| {
        const value = it.number.fieldPtr(&dialog.settings);
        const position = w.SendMessageW(row.slider, extra.slider_position, 0, 0);
        if (position != row.slider_position) {
            row.slider_position = position;
            value.* = sliderValue(position, it.step);
            row.write(value.*);
            dialog.form.setStatus(dialog.note);
        } else if (row.textChanged()) {
            if (row.read(it.number)) |number| {
                value.* = number;
                row.setSlider(number, it.step);
                dialog.form.setStatus(dialog.note);
            } else {
                var buffer: [64]u8 = undefined;
                const range_min, const range_max = it.number.range();
                dialog.form.setStatus(std.mem.printSentinel(&buffer, "That must be a number from {d} to {d}.", .{ range_min, range_max }, 0) catch "That cannot be.");
            }
        }
    }
    if (std.math.cast(usize, w.SendMessageW(dialog.seats, w.CB_GETCURSEL, 0, 0))) |chosen| {
        if (chosen < plans.len) dialog.settings.seats = plans[chosen];
    }
    if (std.math.cast(usize, w.SendMessageW(dialog.sync_fps, w.CB_GETCURSEL, 0, 0))) |chosen| {
        if (chosen < rates.len) dialog.settings.sync_fps = rates[chosen];
    }
    dialog.settings.sync_dropframe = w.SendMessageW(dialog.sync_dropframe, w.BM_GETCHECK, 0, 0) != 0;
    if (old.diameter != dialog.settings.diameter) dialog.boundRim();
    return !std.meta.eql(old, dialog.settings);
}

pub fn sliderPosition(value: f64, step: f64) isize {
    return @intFromFloat(@round(value / step));
}

/// Rounds off the stray digits that steps below 1 leave.
pub fn sliderValue(position: isize, step: f64) f64 {
    return @round(@as(f64, @floatFromInt(position)) * step * 100) / 100;
}

fn onButton(form: *Form, button: usize) void {
    const dialog: *TheaterDialog = @fieldParentPtr("form", form);
    switch (button) {
        id_defaults => dialog.reset_requested = true,
        id_cove => {
            var color: color_dialog.Color = undefined;
            for (cove, &color) |number, *part| part.* = @intFromFloat(@round(number.fieldPtr(&dialog.settings).*));
            dialog.picked = color_dialog.choose(form.handle, form.owner, color);
        },
        else => {},
    }
}
