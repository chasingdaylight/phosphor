//! The operator's own bodies, five asteroids and five comets: what the
//! planet editor changes, and the table it is kept in, a CSV file whose
//! first line names the columns.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const Csv = @import("Csv.zig");
const Name = @import("Name.zig").Name;
const Orbit = @import("Orbit.zig");
const places = @import("../site/places.zig");
pub const usual = @import("../constants/small_bodies.zig").usual;

const Slots = @This();

pub const file_name = "planets.csv";

pub const names = [_]Name{ .asteroid1, .asteroid2, .asteroid3, .asteroid4, .asteroid5, .comet1, .comet2, .comet3, .comet4, .comet5 };

pub const Slot = struct {
    orbit: Orbit,
    /// Meters. Nothing is drawn by it yet.
    radius: f64,
    notes: []const u8 = "",
};

/// The columns that are numbers.
pub const Number = enum {
    epoch,
    inclination,
    node,
    perihelion,
    axis,
    year,
    eccentricity,
    longitude,
    radius,

    fn column(number: Number) []const u8 {
        return switch (number) {
            .epoch => "epoch_jd",
            .inclination => "inclination_deg",
            .node => "node_deg",
            .perihelion => "perihelion_longitude_deg",
            .axis => "axis_au",
            .year => "period_years",
            .eccentricity => "eccentricity",
            .longitude => "mean_longitude_deg",
            .radius => "radius_m",
        };
    }

    pub fn of(number: Number, slot: *const Slot) f64 {
        var copy = slot.*;
        return number.in(&copy).*;
    }

    pub fn in(number: Number, slot: *Slot) *f64 {
        return switch (number) {
            .radius => &slot.radius,
            inline else => |tag| &@field(slot.orbit, @tagName(tag)),
        };
    }
};

/// What is wrong with the table.
pub const Problem = union(enum) {
    not_read: struct { file: []const u8, err: anyerror },
    /// The first line that cannot be used, and how many there are.
    lines: struct { file: []const u8, first: u32, count: u32 },

    pub fn format(problem: Problem, out: *std.Io.Writer) std.Io.Writer.Error!void {
        switch (problem) {
            .not_read => |it| try out.print("Cannot read {s}: {t}. The asteroids and comets are the usual ones.", .{ it.file, it.err }),
            .lines => |it| try out.print("{d} of the lines in {s} cannot be used, the first being line {d}; the usual ones are in their place.", .{ it.count, it.file, it.first }),
        }
    }
};

list: [names.len]Slot = usual,
problem: ?Problem = null,

pub fn indexOf(name: Name) ?usize {
    return std.mem.findScalar(Name, &names, name);
}

/// True for what the operator's bodies may go around: not each other.
pub fn isParent(name: Name) bool {
    return indexOf(name) == null;
}

/// Those kept next to the program, where the settings are too.
pub fn beside(arena: std.mem.Allocator, io: std.Io) error{OutOfMemory}!Slots {
    const file = try places.besideProgram(arena, io, file_name) orelse return .{};
    return load(arena, io, file);
}

/// The usual ones if there is no such file. What is wrong is in their
/// `problem`, which keeps `file`.
pub fn load(arena: std.mem.Allocator, io: std.Io, file: []const u8) error{OutOfMemory}!Slots {
    const bytes = std.Io.Dir.cwd().readFileAlloc(io, file, arena, .limited(limits.settings_bytes)) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.FileNotFound => return .{},
        else => return .{ .problem = .{ .not_read = .{ .file = file, .err = err } } },
    };
    return parse(bytes, file);
}

/// `bytes` and `file` must stay as long as the slots.
pub fn parse(bytes: []const u8, file: []const u8) Slots {
    var slots: Slots = .{};
    var bad: u32 = 0;
    var first: u32 = 0;
    var csv: Csv = .init(bytes);
    while (csv.next()) {
        const index = if (Name.find(csv.text("name"))) |name| indexOf(name) else null;
        if (index) |at| if (read(&csv)) |slot| {
            slots.list[at] = slot;
            continue;
        };
        bad += 1;
        if (first == 0) first = csv.line;
    }
    if (bad > 0) slots.problem = .{ .lines = .{ .file = file, .first = first, .count = bad } };
    return slots;
}

/// Null if something is missing or cannot be.
fn read(csv: *const Csv) ?Slot {
    var slot = usual[0];
    for (std.enums.values(Number)) |number| number.in(&slot).* = csv.number(number.column()) orelse return null;
    slot.orbit.parent = Name.find(csv.text("parent")) orelse return null;
    slot.notes = csv.text("notes");
    return if (slot.orbit.possible() and isParent(slot.orbit.parent)) slot else null;
}

pub fn write(slots: *const Slots, out: *std.Io.Writer) std.Io.Writer.Error!void {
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
            try out.print(",{d}", .{number.of(slot)});
        }
        try out.writeAll(",\"");
        // The table has no way to write a quote or a new line.
        for (slot.notes) |char| if (char >= ' ') try out.writeByte(if (char == '"') '\'' else char);
        try out.writeAll("\"\n");
    }
}

pub fn save(slots: *const Slots, io: std.Io, file: []const u8) !void {
    var made = try std.Io.Dir.cwd().createFileAtomic(io, file, .{ .make_path = true, .replace = true });
    defer made.deinit(io);
    var buffer: [4096]u8 = undefined;
    var writer = made.file.writerStreaming(io, &buffer);
    try slots.write(&writer.interface);
    try writer.interface.flush();
    try made.replace(io);
}
