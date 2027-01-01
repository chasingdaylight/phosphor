//! The window for the operator's own asteroids and comets: one line each,
//! with the orbit in columns.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const Form = @import("Form.zig");
const Name = @import("../sky/Name.zig").Name;
const SmallBodies = @import("../sky/SmallBodies.zig");

const PlanetEditor = @This();

const Number = SmallBodies.Number;

const id_defaults = 100;
const id_box = 200;

/// The columns, left to right.
const Column = union(enum) { number: Number, parent, notes };
const columns = [_]struct { column: Column, title: []const u8, width: i32 }{
    .{ .column = .{ .number = .epoch }, .title = "Julian date\n", .width = 112 },
    .{ .column = .{ .number = .inclination }, .title = "Inclination\n(deg)", .width = 88 },
    .{ .column = .{ .number = .node }, .title = "Ascending\nnode (deg)", .width = 88 },
    .{ .column = .{ .number = .perihelion }, .title = "Longitude of\nperihelion (deg)", .width = 96 },
    .{ .column = .{ .number = .axis }, .title = "Semi-major\naxis (AU)", .width = 104 },
    .{ .column = .{ .number = .year }, .title = "Body year\n(tropical years)", .width = 96 },
    .{ .column = .{ .number = .eccentricity }, .title = "Eccentricity\n", .width = 104 },
    .{ .column = .{ .number = .longitude }, .title = "Mean longitude at\nthat date (deg)", .width = 104 },
    .{ .column = .parent, .title = "Parent body\n", .width = 92 },
    .{ .column = .{ .number = .radius }, .title = "Radius\n(m)", .width = 76 },
    .{ .column = .notes, .title = "Notes\n", .width = 170 },
};

// Sizes at 100 percent.
const margin = 14;
const name_width = 70;
const gap = 4;
const title_height = 36;
const line_height = 29;
const note_height = 52;
const width = blk: {
    var total: i32 = 2 * margin + name_width;
    for (columns) |it| total += it.width + gap;
    break :blk total - gap;
};
const height = 2 * margin + title_height + SmallBodies.names.len * line_height + note_height + Form.box_height + 12;

const parents = blk: {
    var list: []const Name = &.{};
    for (std.enums.values(Name)) |name| if (SmallBodies.isParent(name)) {
        list = list ++ .{name};
    };
    break :blk list;
};

form: Form = .{ .on_button = onButton },
/// Set while it is open.
arena: std.mem.Allocator = undefined,
boxes: [SmallBodies.names.len][columns.len]?w.HWND = @splat(@splat(null)),

/// `editor` must not move while it is open.
pub fn open(editor: *PlanetEditor, arena: std.mem.Allocator, owner: ?w.HWND, scale: f64, slots: *const SmallBodies, file: ?[]const u8) error{ OutOfMemory, WindowSystem }!void {
    const form = &editor.form;
    if (form.handle != null) return;
    editor.arena = arena;
    try form.open(owner, scale, w.L("Planet editor"), .{ .width = width, .height = height });
    errdefer form.close();
    var left: i32 = margin + name_width;
    for (columns) |it| {
        _ = try form.child(arena, "STATIC", it.title, 0, .{ left, margin, it.width, title_height }, 0);
        left += it.width + gap;
    }
    var top: i32 = margin + title_height;
    for (SmallBodies.names, &editor.boxes, 0..) |name, *line, row| {
        _ = try form.child(arena, "STATIC", @tagName(name), 0, .{ margin, top + 3, name_width, Form.box_height }, 0);
        left = margin + name_width;
        for (columns, line, 0..) |it, *box, i| {
            const id = id_box + row * columns.len + i;
            box.* = if (it.column == .parent)
                // The height includes the open list.
                try form.child(arena, "COMBOBOX", "", extra.style.choice, .{ left, top, it.width, 12 * Form.box_height }, id)
            else
                try form.child(arena, "EDIT", "", extra.style.edit, .{ left, top, it.width, Form.box_height }, id);
            if (it.column == .parent) for (parents) |parent| {
                const wide_name = try Form.wideOf(arena, @tagName(parent));
                _ = w.SendMessageW(box.*, w.CB_ADDSTRING, 0, @bitCast(@intFromPtr(wide_name.ptr)));
            };
            left += it.width + gap;
        }
        top += line_height;
    }
    try editor.fill(slots);
    top += 6;
    const note = try arena.print("The angles are on the ecliptic and equinox of J2000.\n{s}{s}", .{
        if (file == null) "There is no place to save these." else "Saved in ",
        file orelse "",
    });
    form.status = try form.child(arena, "STATIC", note, 0, .{ margin, top, width - 2 * margin, note_height - 8 }, 0);
    top += note_height;
    _ = try form.child(arena, "BUTTON", "Usual values", extra.style.tab_stop, .{ margin, top, 110, Form.box_height + 4 }, id_defaults);
    _ = try form.addOkCancel(arena, width - margin, top, "OK");
    form.show(editor.boxes[0][0]);
}

fn fill(editor: *PlanetEditor, slots: *const SmallBodies) error{OutOfMemory}!void {
    for (&slots.list, &editor.boxes) |*slot, *line| for (columns, line) |it, box| {
        const text = switch (it.column) {
            .number => |number| try editor.arena.print("{d}", .{number.value(slot)}),
            .notes => slot.notes,
            .parent => {
                const index = std.mem.findScalar(Name, parents, slot.orbit.parent) orelse 0;
                _ = w.SendMessageW(box, w.CB_SETCURSEL, index, 0);
                continue;
            },
        };
        _ = w.SetWindowTextW(box, try Form.wideOf(editor.arena, text));
    };
}

/// Puts the input into `slots`. If something is invalid, tells the operator,
/// changes nothing, and returns false.
pub fn readInput(editor: *PlanetEditor, arena: std.mem.Allocator, slots: *SmallBodies) error{OutOfMemory}!bool {
    const form = &editor.form;
    var edited: SmallBodies = .{};
    for (SmallBodies.names, &edited.list, &editor.boxes) |name, *slot, *line| {
        for (columns, line) |it, box| switch (it.column) {
            .number => |number| {
                const text = try Form.textOf(arena, box);
                const value = std.fmt.parseFloat(f64, text) catch std.math.nan(f64);
                if (!std.math.isFinite(value)) return form.rejectInput(box, try arena.printSentinel("{t}: \"{s}\" is not a number.", .{ name, text }, 0));
                const problem: ?[]const u8 = switch (number) {
                    .axis, .year => if (value > 0) null else "The semi-major axis and the body year must be more than 0.",
                    .eccentricity => if (value >= 0 and value < 1) null else "The eccentricity must be at least 0 and less than 1.",
                    .radius => if (value >= 0) null else "The radius cannot be less than 0.",
                    else => null,
                };
                if (problem) |message| return form.rejectInput(box, try arena.printSentinel("{t}: {s}", .{ name, message }, 0));
                number.fieldPtr(slot).* = value;
            },
            .parent => {
                const chosen = std.math.cast(usize, w.SendMessageW(box, w.CB_GETCURSEL, 0, 0)) orelse 0;
                slot.orbit.parent = parents[@min(chosen, parents.len - 1)];
            },
            .notes => slot.notes = try Form.textOf(arena, box),
        };
    }
    slots.* = edited;
    return true;
}

fn onButton(form: *Form, button: usize) void {
    const editor: *PlanetEditor = @fieldParentPtr("form", form);
    if (button == id_defaults) editor.fill(&.{}) catch form.setStatus("There is no memory left.");
}
