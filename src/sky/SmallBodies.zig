//! The bodies of the operator, five asteroids and five comets, which the
//! planet editor changes, and their table: a CSV file whose first line names
//! the columns.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const physical = @import("../constants/physical.zig");
const files = @import("../files.zig");
const Csv = @import("Csv.zig");
const Name = @import("Name.zig").Name;
const Orbit = @import("Orbit.zig");
const places = @import("../site/places.zig");
pub const defaults = @import("../constants/small_bodies.zig").defaults;

const SmallBodies = @This();

pub const file_name = "planets.csv";

pub const names = [_]Name{ .asteroid1, .asteroid2, .asteroid3, .asteroid4, .asteroid5, .comet1, .comet2, .comet3, .comet4, .comet5 };

pub const Slot = struct {
    orbit: Orbit,
    /// Meters. Not used for drawing yet.
    radius: f64,
    notes: []const u8 = "",
};

/// The columns that are numbers.
pub const Number = enum {
    epoch,
    inclination,
    lan,
    lop,
    sma,
    period,
    ecc,
    mean_lon,
    radius,

    fn column(number: Number) []const u8 {
        return switch (number) {
            .epoch => "epoch_jd",
            .inclination => "inc_deg",
            .lan => "lan_deg",
            .lop => "lop_deg",
            .sma => "sma_au",
            .period => "period_tropyears",
            .ecc => "ecc",
            .mean_lon => "mean_lon_deg",
            .radius => "radius_m",
        };
    }

    /// What version 1.0 called the column, where that differs.
    fn oldColumn(number: Number) ?[]const u8 {
        return switch (number) {
            .inclination => "inclination_deg",
            .lan => "node_deg",
            .lop => "perihelion_longitude_deg",
            .sma => "axis_au",
            .period => "period_years",
            .ecc => "eccentricity",
            .mean_lon => "mean_longitude_deg",
            .epoch, .radius => null,
        };
    }

    fn read(number: Number, csv: *const Csv) ?f64 {
        if (csv.number(number.column())) |found| return found;
        return csv.number(number.oldColumn() orelse return null);
    }

    /// As the file and the editor have it: the epoch is a Julian date.
    pub fn value(number: Number, slot: *const Slot) f64 {
        return switch (number) {
            .epoch => slot.orbit.epoch_mjd_jpl + physical.jdj2k,
            .radius => slot.radius,
            inline else => |tag| @field(slot.orbit, @tagName(tag)),
        };
    }

    pub fn set(number: Number, slot: *Slot, entered: f64) void {
        switch (number) {
            .epoch => slot.orbit.epoch_mjd_jpl = Orbit.mjdJplOf(entered),
            .radius => slot.radius = entered,
            inline else => |tag| @field(slot.orbit, @tagName(tag)) = entered,
        }
    }
};

/// What is wrong with the table.
pub const Problem = union(enum) {
    not_read: struct { file: []const u8, err: anyerror },
    /// The first unusable line, and how many there are.
    lines: struct { file: []const u8, first: u32, count: u32 },

    pub fn format(problem: Problem, out: *std.Io.Writer) std.Io.Writer.Error!void {
        switch (problem) {
            .not_read => |it| try out.print("Cannot read {s}: {t}. The asteroids and comets are the usual ones.", .{ it.file, it.err }),
            .lines => |it| try out.print("{d} of the lines in {s} cannot be used, the first being line {d}; the usual ones are in their place.", .{ it.count, it.file, it.first }),
        }
    }
};

list: [names.len]Slot = defaults,
problem: ?Problem = null,

pub fn indexOf(name: Name) ?usize {
    return std.mem.findScalar(Name, &names, name);
}

/// Whether the bodies of the operator may go around it: not around each
/// other.
pub fn isParent(name: Name) bool {
    return indexOf(name) == null;
}

/// Those kept next to the program, like the settings.
pub fn loadBesideProgram(arena: std.mem.Allocator, io: std.Io) error{OutOfMemory}!SmallBodies {
    const file = try places.besideProgram(arena, io, file_name) orelse return .{};
    return load(arena, io, file);
}

/// The usual ones if there is no such file. Anything wrong is in `problem`,
/// which keeps `file`.
pub fn load(arena: std.mem.Allocator, io: std.Io, file: []const u8) error{OutOfMemory}!SmallBodies {
    const bytes = std.Io.Dir.cwd().readFileAlloc(io, file, arena, .limited(limits.settings_bytes)) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.FileNotFound => return .{},
        else => return .{ .problem = .{ .not_read = .{ .file = file, .err = err } } },
    };
    return parse(bytes, file);
}

/// `bytes` and `file` must live as long as the slots.
pub fn parse(bytes: []const u8, file: []const u8) SmallBodies {
    var slots: SmallBodies = .{};
    var invalid_count: u32 = 0;
    var first_invalid_line: u32 = 0;
    var csv: Csv = .init(bytes);
    while (csv.next()) {
        const index = if (Name.find(csv.text("name"))) |name| indexOf(name) else null;
        if (index) |at| if (read(&csv)) |slot| {
            slots.list[at] = slot;
            continue;
        };
        invalid_count += 1;
        if (first_invalid_line == 0) first_invalid_line = csv.line;
    }
    if (invalid_count > 0) slots.problem = .{ .lines = .{ .file = file, .first = first_invalid_line, .count = invalid_count } };
    return slots;
}

/// Null if something is missing or impossible.
fn read(csv: *const Csv) ?Slot {
    var slot = defaults[0];
    for (std.enums.values(Number)) |number| number.set(&slot, number.read(csv) orelse return null);
    slot.orbit.parent = Name.find(csv.text("parent")) orelse return null;
    slot.notes = csv.text("notes");
    return if (slot.orbit.isValid() and isParent(slot.orbit.parent)) slot else null;
}

pub fn write(slots: *const SmallBodies, out: *std.Io.Writer) std.Io.Writer.Error!void {
    try out.writeAll("name");
    for (std.enums.values(Number)) |number| {
        if (number == .radius) try out.writeAll(",parent");
        try out.print(",{s}", .{number.column()});
    }
    try out.writeAll(",notes\n");
    for (names, &slots.list) |name, *slot| {
        try out.print("{t}", .{name});
        for (std.enums.values(Number)) |number| {
            if (number == .radius) try out.print(",{t}", .{slot.orbit.parent});
            try out.print(",{d}", .{number.value(slot)});
        }
        try out.writeAll(",\"");
        // The table cannot hold a quote or a new line.
        for (slot.notes) |char| if (char >= ' ') try out.writeByte(if (char == '"') '\'' else char);
        try out.writeAll("\"\n");
    }
}

pub fn save(slots: *const SmallBodies, io: std.Io, file: []const u8) !void {
    return files.saveFrom(io, file, slots, .make);
}
