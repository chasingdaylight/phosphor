//! The part of the settings window for choosing the star catalog: a line for
//! each, with its file and a download button.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const bounded_text = @import("../bounded_text.zig");
const folder_dialog = @import("folder_dialog.zig");
const Form = @import("Form.zig");
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");
const places = @import("../site/places.zig");
const Download = @import("../sky/catalogs/Download.zig");
const load = @import("../sky/catalogs/load.zig");
const Source = @import("../sky/catalogs/source.zig").Source;

const StarChoices = @This();

const Handles = std.EnumArray(Source, ?w.HWND);

const sources = std.enums.values(Source);
const id_choice = 300;
const id_label = 320;
const id_browse = 340;
const id_download = 360;

// Sizes at 100 percent.
const mark_width = 18;
const label_width = 252;
const gap = 8;
const line_height = 30;
/// Total height.
pub const height = 26 + sources.len * line_height + 6;

arena: std.mem.Allocator = undefined,
radio_buttons: Handles = .initFill(null),
file_boxes: Handles = .initFill(null),
/// Where each download is kept; null for nowhere.
files: std.EnumArray(Source, ?[]const u8) = .initFill(null),
mirrors: std.EnumArray(Source, []const []const u8) = .initFill(&.{}),
download: ?Download = null,

/// `choices` must not move while the form is open.
pub fn open(choices: *StarChoices, form: *Form, arena: std.mem.Allocator, environ: *const std.process.Environ.Map, settings: *const Settings, site: *const Site, left: i32, first: i32, width: i32) error{ OutOfMemory, WindowSystem }!void {
    choices.* = .{ .arena = arena };
    _ = try form.child(arena, "STATIC", "The stars; those that are not built in are downloaded, each under its own terms:", 0, .{ left, first, width, Form.box_height }, 0);
    const rows_top = first + 26;
    const locked: u32 = if (site.overridden.contains(.stars)) extra.style.disabled else 0;
    // The radio buttons come first, to be one group for the keys.
    for (sources, 0..) |source, i| {
        const top = rows_top + @as(i32, @intCast(i)) * line_height;
        const group: u32 = if (i == 0) extra.style.group | extra.style.tab_stop else 0;
        choices.radio_buttons.set(source, try form.child(arena, "BUTTON", "", extra.style.radio | group | locked, .{ left, top + 3, mark_width, 18 }, id_choice + i));
    }
    for (sources, 0..) |source, i| {
        const top = rows_top + @as(i32, @intCast(i)) * line_height;
        const terms = source.terms();
        const label = if (terms.len > 0) try arena.print("{s} ({s})", .{ source.title(), terms }) else source.title();
        const group: u32 = if (i == 0) extra.style.group else 0;
        const field = Settings.starFile(source) orelse {
            _ = try form.child(arena, "STATIC", label, extra.style.notify | group, .{ left + mark_width, top + 3, width - mark_width, Form.box_height }, id_label + i);
            continue;
        };
        _ = try form.child(arena, "STATIC", label, extra.style.notify | group, .{ left + mark_width, top + 3, label_width, Form.box_height }, id_label + i);
        choices.files.set(source, try places.statePath(arena, environ, source.fileName()));
        choices.mirrors.set(source, try settings.mirrors(arena, source));
        const fixed: u32 = if (site.overridden.contains(field)) extra.style.disabled else 0;
        const text = if (fixed != 0) site.values.get(field) else settings.get(field.variable()) orelse "";
        const box_left = left + mark_width + label_width;
        const buttons_left = left + width - 2 * Form.button_width - gap;
        choices.file_boxes.set(source, try form.child(arena, "EDIT", text, extra.style.edit | fixed, .{ box_left, top, buttons_left - gap - box_left, Form.box_height }, 0));
        _ = try form.child(arena, "BUTTON", "Browse...", extra.style.tab_stop | fixed, .{ buttons_left, top, Form.button_width, Form.box_height }, id_browse + i);
        _ = try form.child(arena, "BUTTON", "Download", extra.style.tab_stop | fixed, .{ buttons_left + Form.button_width + gap, top, Form.button_width, Form.box_height }, id_download + i);
    }
    choices.selectSource(site.stars.source);
}

/// Call before the form is closed.
pub fn close(choices: *StarChoices) void {
    if (choices.download) |*download| download.stop();
    choices.download = null;
}

fn selectSource(choices: *StarChoices, chosen: Source) void {
    for (sources) |source| _ = w.SendMessageW(choices.radio_buttons.get(source), w.BM_SETCHECK, @intFromBool(source == chosen), 0);
}

fn selectedSource(choices: *const StarChoices) Source {
    return for (sources) |source| {
        if (w.SendMessageW(choices.radio_buttons.get(source), w.BM_GETCHECK, 0, 0) != 0) break source;
    } else .sao;
}

/// Puts the choice into `settings`. If a file is missing, tells the operator,
/// changes nothing, and returns false.
pub fn readInput(choices: *StarChoices, form: *Form, io: std.Io, settings: *Settings) error{OutOfMemory}!bool {
    if (choices.download != null) return form.rejectInput(null, "Wait for the download, or press Cancel to give it up.");
    const chosen = choices.selectedSource();
    const box = choices.file_boxes.get(chosen);
    if (box != null and w.IsWindowEnabled(box) != 0) {
        const path = try form.entered(choices.arena, box) orelse return false;
        std.Io.Dir.cwd().access(io, path, .{}) catch return form.rejectInput(box, "There is no such file of stars; choose one, or press Download.");
    }
    if (w.IsWindowEnabled(choices.radio_buttons.get(chosen)) != 0) try settings.set(Settings.Field.variable(.stars), @tagName(chosen));
    for (sources) |source| {
        const field = Settings.starFile(source) orelse continue;
        const it = choices.file_boxes.get(source);
        if (w.IsWindowEnabled(it) != 0) try settings.set(field.variable(), try form.entered(choices.arena, it) orelse return false);
    }
    return true;
}

pub fn press(choices: *StarChoices, form: *Form, gpa: std.mem.Allocator, io: std.Io, button: usize) void {
    if (button < id_choice or button >= id_download + sources.len) return;
    const source = sources[@min((button - id_choice) % 20, sources.len - 1)];
    switch (button - (button - id_choice) % 20) {
        id_label => if (w.IsWindowEnabled(choices.radio_buttons.get(source)) != 0) choices.selectSource(source),
        id_browse => if (folder_dialog.chooseFile(form.handle, choices.file_boxes.get(source))) choices.selectSource(source),
        id_download => choices.startDownload(form, gpa, io, source),
        else => {},
    }
}

fn startDownload(choices: *StarChoices, form: *Form, gpa: std.mem.Allocator, io: std.Io, source: Source) void {
    if (choices.download != null) return form.setStatus("One at a time: another download is running.");
    const file = choices.files.get(source) orelse return form.setStatus("There is no place to keep it.");
    choices.download = .{ .gpa = gpa, .io = io };
    choices.download.?.start(source, choices.mirrors.get(source), file) catch |err| {
        choices.download = null;
        var buffer: [120]u8 = undefined;
        form.setStatus(bounded_text.printSentinel(&buffer, "The download cannot start: {t}.", .{err}));
    };
}

/// Shows the download progress, and takes the file when done.
pub fn update(choices: *StarChoices, form: *Form) error{OutOfMemory}!void {
    const download = if (choices.download) |*it| it else return;
    const source = download.source;
    var buffer: [400]u8 = undefined;
    const state = download.state.load(.acquire);
    const status = switch (state) {
        .idle => return,
        .running => running: {
            const list = choices.mirrors.get(source);
            const mirror_index = @min(download.mirror.load(.monotonic), list.len - 1);
            const megabytes = @as(f64, @floatFromInt(download.received.load(.monotonic))) / 1e6;
            break :running bounded_text.printSentinel(&buffer, "{s}: {d:.1} MB from {s} (server {d} of {d})", .{ source.title(), megabytes, hostOf(list[mirror_index]), mirror_index + 1, list.len });
        },
        .done => bounded_text.printSentinel(&buffer, "{s} is downloaded. Press OK to use it.", .{source.title()}),
        .failed => bounded_text.printSentinel(&buffer, "No server sent {s}; the last one: {s}.", .{ source.title(), if (download.problem) |problem| @errorName(problem) else "there is none" }),
    };
    form.setStatus(status);
    if (state == .running) return;
    if (state == .done) {
        _ = w.SetWindowTextW(choices.file_boxes.get(source), try Form.wideOf(choices.arena, download.file));
        if (w.IsWindowEnabled(choices.radio_buttons.get(source)) != 0) choices.selectSource(source);
    }
    choices.close();
}

/// Shortened for the operator.
fn hostOf(address: []const u8) []const u8 {
    const uri = std.Uri.parse(address) catch return "?";
    const host = uri.host orelse return "?";
    const text = switch (host) {
        .raw, .percent_encoded => |text| text,
    };
    return text[0..@min(text.len, 80)];
}
