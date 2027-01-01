//! The window for the site settings.
const std = @import("std");
const beam_constants = @import("../constants/beam.zig");
const scrollback = @import("../constants/scrollback.zig");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const folder_dialog = @import("folder_dialog.zig");
const Form = @import("Form.zig");
const StarChoices = @import("StarChoices.zig");
const Alias = @import("../show/Library.zig").Alias;
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");
const Zones = @import("../site/tz/Zones.zig");
const Defocus = @import("../render/beam.zig").Defocus;
const port_name = @import("../dial_box/port_name.zig");
const ports = @import("../dial_box/ports.zig");
const DialBox = @import("../dial_box/Reader.zig");

const SettingsDialog = @This();

const Field = Settings.Field;

const id_field = 100;
const id_browse = 200;
const field_count = @typeInfo(Field).@"enum".field_names.len;

const rows = [_]struct { field: Field, label: []const u8, kind: enum { text, folder, zone, port } = .text }{
    .{ .field = .site, .label = "Site name" },
    .{ .field = .latitude, .label = "Latitude (dd:mm:ss, south is negative)" },
    .{ .field = .longitude, .label = "Longitude (dd:mm:ss, west is negative)" },
    .{ .field = .time_zone, .label = "Time zone", .kind = .zone },
    .{ .field = .dsuser, .label = "User files (dsuser); if empty, " ++ Field.defaultValue(.dsuser), .kind = .folder },
    .{ .field = .ad, .label = "Object library (ad:); if empty, the built-in one", .kind = .folder },
    .{ .field = .defocus_core, .label = "Most defocus: width, in sharp beam widths" },
    .{ .field = .defocus_penumbra, .label = "Defocus: width of the glow, in beam widths" },
    .{ .field = .defocus_share, .label = "Most defocus: light in the glow, percent" },
    .{ .field = .scrollback, .label = "Messages and commands: lines to scroll back" },
    .{ .field = .dialbox_port, .label = "Dial box: serial port", .kind = .port },
};

/// In the time zone list: use the zone of this computer.
const follow_system = "Follow system";
/// In the list of ports: there is no dial box.
const no_port_label = "None";

// Sizes at 100 percent.
const width = 720;
const margin = 14;
const label_width = 270;
const line_height = 32;
const box_height = Form.box_height;
const button_width = Form.button_width;
const alias_height = 84;
const note_height = 34;

form: Form = .{ .on_button = onButton },
boxes: std.EnumArray(Field, ?w.HWND) = .initFill(null),
aliases: ?w.HWND = null,
stars: StarChoices = .{},
gpa: std.mem.Allocator = undefined,
io: std.Io = undefined,
zones: *const Zones = undefined,
/// Does everything on the serial line.
dial_box: *DialBox = undefined,
/// A test of the dial box was requested and has no result yet.
test_pending: bool = false,

/// `dialog` and `zones` must not move while it is open.
pub fn open(dialog: *SettingsDialog, gpa: std.mem.Allocator, arena: std.mem.Allocator, io: std.Io, environ: *const std.process.Environ.Map, owner: ?w.HWND, scale: f64, settings: *const Settings, site: *const Site, zones: *const Zones, dial_box: *DialBox, file: ?[]const u8) error{ OutOfMemory, WindowSystem }!void {
    const form = &dialog.form;
    if (form.handle != null) return;
    dialog.gpa = gpa;
    dialog.io = io;
    dialog.zones = zones;
    dialog.dial_box = dial_box;
    dialog.test_pending = false;
    const height = 2 * margin + (rows.len + 3) * line_height + StarChoices.height + alias_height;
    try form.open(owner, scale, w.L("Settings"), .{ .width = width, .height = height });
    errdefer form.close();

    var top: i32 = margin;
    for (rows) |row| {
        const field_id: usize = @backingInt(row.field);
        const button_space: i32 = if (row.kind == .folder or row.kind == .port) button_width + 8 else 0;
        const box_width = width - 2 * margin - label_width - button_space;
        _ = try form.child(arena, "STATIC", row.label, 0, .{ margin, top + 3, label_width, box_height }, 0);
        // Values set by the command line or the environment are read-only.
        const fixed = site.overridden.contains(row.field);
        const locked = lock(site, row.field);
        const text = if (fixed) site.values.get(row.field) else settings.get(row.field.variable()) orelse "";
        const box = if (row.kind == .zone or row.kind == .port)
            // The height includes the open list.
            try form.child(arena, "COMBOBOX", "", extra.style.editable_choice | locked, .{ margin + label_width, top, box_width, 14 * box_height }, id_field + field_id)
        else
            try form.child(arena, "EDIT", text, extra.style.edit | locked, .{ margin + label_width, top, box_width, box_height }, id_field + field_id);
        dialog.boxes.set(row.field, box);
        if (row.kind == .zone) {
            try fill(arena, box, &[_][]const u8{follow_system}, "");
            try fill(arena, box, try zones.list(arena), if (Site.followsSystem(text)) follow_system else text);
        }
        if (row.kind == .port) {
            _ = try form.child(arena, "BUTTON", "Test", extra.style.tab_stop, .{ width - margin - button_width, top, button_width, box_height }, id_browse + field_id);
            try fill(arena, box, &[_][]const u8{no_port_label}, "");
            try fill(arena, box, try ports.list(arena), if (text.len > 0) text else no_port_label);
        }
        if (row.kind == .folder) _ = try form.child(arena, "BUTTON", "Browse...", extra.style.tab_stop | locked, .{ width - margin - button_width, top, button_width, box_height }, id_browse + field_id);
        top += line_height;
    }
    try dialog.stars.open(form, arena, environ, settings, site, margin, top + 4, width - 2 * margin);
    top += StarChoices.height;
    _ = try form.child(arena, "STATIC", "Folder aliases, one to a line:\nobj /dsuser/shows/objects\nmakes obj: a name for that folder.", 0, .{ margin, top + 3, label_width, alias_height }, 0);
    var list: std.Io.Writer.Allocating = .init(arena);
    for (try settings.aliases(arena)) |alias| list.writer.print("{s} {s}\r\n", .{ alias.name, alias.folder }) catch return error.OutOfMemory;
    dialog.aliases = try form.child(arena, "EDIT", list.written(), extra.style.edit | extra.style.multiline, .{ margin + label_width, top, width - 2 * margin - label_width, alias_height }, id_field + 50);
    top += alias_height + 10;
    const note = try arena.print("{s}{s}\n{s}", .{
        if (file == null) "There is no place to save these." else "Saved in ",
        file orelse "",
        if (site.overridden.count() > 0) "What is gray is set by the command line or the environment for this run." else "",
    });
    form.status = try form.child(arena, "STATIC", note, 0, .{ margin, top, width - 2 * margin, note_height }, 0);
    top += note_height + 8;
    _ = try form.addOkCancel(arena, width - margin, top, "OK");
    form.show(dialog.boxes.get(.site));
}

/// Lists all names and puts `text` in the field.
fn fill(arena: std.mem.Allocator, box: ?w.HWND, names: anytype, text: []const u8) error{OutOfMemory}!void {
    for (names) |name| {
        const wide_name = try Form.wideOf(arena, name);
        _ = w.SendMessageW(box, w.CB_ADDSTRING, 0, @bitCast(@intFromPtr(wide_name.ptr)));
    }
    _ = w.SetWindowTextW(box, try Form.wideOf(arena, text));
}

/// Also cancels a download.
pub fn close(dialog: *SettingsDialog) void {
    dialog.stars.close();
    dialog.form.close();
}

pub fn update(dialog: *SettingsDialog) error{OutOfMemory}!void {
    if (dialog.form.handle == null) return;
    try dialog.stars.update(&dialog.form);
    if (dialog.test_pending) if (dialog.dial_box.pollTestResult()) |result| {
        dialog.test_pending = false;
        dialog.form.setStatus(result.message());
    };
}

fn lock(site: *const Site, field: Field) u32 {
    return if (site.overridden.contains(field)) extra.style.disabled else 0;
}

/// Puts the input into `settings`. If something is invalid, tells the
/// operator, changes nothing, and returns false.
pub fn readInput(dialog: *SettingsDialog, arena: std.mem.Allocator, io: std.Io, settings: *Settings) error{OutOfMemory}!bool {
    var values: std.EnumArray(Field, ?[]const u8) = .initFill(null);
    for (rows) |row| {
        const box = dialog.boxes.get(row.field);
        if (w.IsWindowEnabled(box) == 0) continue;
        const entered = try dialog.form.entered(arena, box) orelse return false;
        const follows_system = row.field == .time_zone and (Site.followsSystem(entered) or std.ascii.eqlIgnoreCase(entered, follow_system));
        const no_port = row.field == .dialbox_port and std.ascii.eqlIgnoreCase(entered, no_port_label);
        const text = if (follows_system) comptime Field.defaultValue(.time_zone) else if (no_port) "" else entered;
        values.set(row.field, text);
        if (text.len == 0) continue;
        switch (row.field) {
            .site => {},
            .defocus_core, .defocus_penumbra, .defocus_share => if (Site.readDefocus(row.field, text) == null) return dialog.form.rejectInput(box, switch (row.field) {
                .defocus_core => comptime rangeMessage(beam_constants.defocus.core_range, 1),
                .defocus_penumbra => comptime rangeMessage(beam_constants.defocus.penumbra_range, 1),
                else => comptime rangeMessage(beam_constants.defocus.share_range, 100),
            }),
            .scrollback => if (Site.readScrollback(text) == null) return dialog.form.rejectInput(box, comptime rangeMessage(scrollback.range, 1)),
            .latitude, .longitude => if (Site.readPlace(row.field, text) == null) return dialog.form.rejectInput(box, "That is not a latitude or longitude; write 40:46:00 or -111.88."),
            .time_zone => if (!follows_system and try dialog.zones.find(arena, text) == null) return dialog.form.rejectInput(box, "There is no such time zone; choose one from the list, such as US/Central or America/Chicago."),
            .dsuser, .ad => {
                // The box for the user files comes first.
                const path = if (row.field == .dsuser) text else try Site.resolvePath(arena, text, try dialog.dsuser(arena) orelse return false);
                var folder = std.Io.Dir.cwd().openDir(io, path, .{}) catch return dialog.form.rejectInput(box, "There is no such folder.");
                folder.close(io);
            },
            .dialbox_port => if (port_name.parse(text) == null) return dialog.form.rejectInput(box, "That is not a serial port; choose one from the list, such as COM3, or None."),
            // Handled by `StarChoices` and `TheaterDialog`.
            .stars, .stars_hyg, .stars_gaia, .stars_hipparcos, .stars_yale => unreachable,
            .theater_diameter, .theater_tilt, .theater_rim, .theater_field, .theater_light, .theater_dark, .theater_bright, .theater_seat_reflectivity, .cove_red, .cove_green, .cove_blue, .strobe_taper, .theater_seats, .render_fps, .sync_fps, .sync_dropframe, .beam_width, .beam_brightness, .beam_saturation => unreachable,
        }
    }
    var list: std.ArrayList(Alias) = .empty;
    var lines = std.mem.tokenizeAny(u8, try dialog.form.entered(arena, dialog.aliases) orelse return false, "\r\n");
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t");
        if (trimmed.len == 0) continue;
        const gap = std.mem.findAny(u8, trimmed, " \t") orelse trimmed.len;
        const alias: Alias = .{ .name = trimmed[0..gap], .folder = std.mem.trim(u8, trimmed[gap..], " \t") };
        if (!Settings.isAlias(alias.name, alias.folder)) return dialog.form.rejectInput(dialog.aliases, "An alias is a name and a whole path, such as obj /dsuser/shows/objects.");
        try list.append(arena, alias);
    }
    if (!try dialog.stars.readInput(&dialog.form, io, settings)) return false;
    for (std.enums.values(Field)) |field| if (values.get(field)) |text| try settings.set(field.variable(), text);
    try settings.setAliases(list.items);
    return true;
}

/// The folder of the user files, as entered; null after telling the
/// operator that the text is broken.
fn dsuser(dialog: *SettingsDialog, arena: std.mem.Allocator) error{OutOfMemory}!?[]const u8 {
    const text = try dialog.form.entered(arena, dialog.boxes.get(.dsuser)) orelse return null;
    return if (text.len > 0) text else comptime Field.defaultValue(.dsuser);
}

fn rangeMessage(comptime range: anytype, comptime times: comptime_int) [:0]const u8 {
    return std.fmt.comptimePrint("That must be a number from {d} to {d}.", .{ range[0] * times, range[1] * times });
}

fn onButton(form: *Form, button: usize) void {
    const dialog: *SettingsDialog = @fieldParentPtr("form", form);
    if (button < id_browse) return;
    if (button >= id_browse + field_count) return dialog.stars.press(form, dialog.gpa, dialog.io, button);
    const field: Field = @fromBackingInt(@intCast(button - id_browse));
    if (field == .dialbox_port) return dialog.testPort();
    folder_dialog.choose(form.handle, dialog.boxes.get(field));
}

/// Requests a test of the port in the box; `update` shows the result.
fn testPort(dialog: *SettingsDialog) void {
    const form = &dialog.form;
    var buffer: [port_name.max_length + 2:0]u8 = undefined;
    const length: usize = @intCast(@max(0, w.GetWindowTextA(dialog.boxes.get(.dialbox_port), &buffer, buffer.len)));
    const number = port_name.parse(buffer[0..length]) orelse return form.setStatus("Choose a serial port first, such as COM3.");
    dialog.dial_box.requestTest(number);
    dialog.test_pending = true;
    form.setStatus("Testing the dial box...");
}
