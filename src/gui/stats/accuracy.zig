//! Tables of how far off the built-in data is, from `../../data/accuracy/`,
//! as tab-separated lines.
const std = @import("std");
const Csv = @import("../../sky/Csv.zig");

const Error = error{ OutOfMemory, WriteFailed };
const Writer = std.Io.Writer;

const stars = @embedFile("../../data/accuracy/stars.csv");
const bodies = @embedFile("../../data/accuracy/bodies.csv");
const models = @embedFile("../../data/accuracy/models.csv");

pub fn writeStars(out: *Writer) Error!void {
    try out.writeAll("Median / 90 % within / worst\tPhosphor\t\tDigistar II\n");
    var csv: Csv = .init(stars);
    while (csv.next()) try out.print("{s}, {s}\t{s} / {s} / {s}\t\t{s} / {s} / {s}\n", .{
        csv.text("quantity"),        csv.text("unit"),
        csv.text("phosphor_median"), csv.text("phosphor_90"),
        csv.text("phosphor_worst"),  csv.text("digistar_median"),
        csv.text("digistar_90"),     csv.text("digistar_worst"),
    });
}

const Row = struct { value: f64, cells: [6][]const u8 };

fn greaterValue(_: void, a: Row, b: Row) bool {
    return a.value > b.value;
}

fn lesserValue(_: void, a: Row, b: Row) bool {
    return a.value < b.value;
}

/// The rows of a table with a value in `column`.
fn rowsOf(arena: std.mem.Allocator, table: []const u8, column: []const u8, columns: [6][]const u8) error{OutOfMemory}![]Row {
    var rows: std.ArrayList(Row) = .empty;
    var csv: Csv = .init(table);
    while (csv.next()) {
        var row: Row = .{ .value = csv.number(column) orelse continue, .cells = undefined };
        for (&row.cells, columns) |*cell, name| cell.* = csv.text(name);
        try rows.append(arena, row);
    }
    return rows.items;
}

/// Farthest off first. Only moons if `moons`, else all other bodies.
pub fn writeBodies(arena: std.mem.Allocator, out: *Writer, moons: bool, max_rows: usize) Error!void {
    const rows = try rowsOf(arena, bodies, "phosphor_worst", .{ "body", "kind", "phosphor_median", "phosphor_worst", "digistar_median", "digistar_worst" });
    std.mem.sort(Row, rows, {}, greaterValue);
    try out.writeAll("Median / worst, degrees\tPhosphor\t\tDigistar II\n");
    var remaining = max_rows;
    for (rows) |row| {
        if (remaining == 0) break;
        if (std.mem.eql(u8, row.cells[1], "moon") != moons) continue;
        try out.print("{s}\t{s} / {s}\t\t{s} / {s}\n", .{ row.cells[0], row.cells[2], row.cells[3], row.cells[4], row.cells[5] });
        remaining -= 1;
    }
}

/// Least alike first.
pub fn writeModels(arena: std.mem.Allocator, out: *Writer, max_rows: usize) Error!void {
    const rows = try rowsOf(arena, models, "alike", .{ "model", "alike", "light", "size", "phosphor", "digistar" });
    std.mem.sort(Row, rows, {}, lesserValue);
    try out.writeAll("Object\tAlike\tLight\tSize\tPhosphor\tDigistar II\n");
    for (rows[0..@min(max_rows, rows.len)]) |row| {
        for (row.cells, 0..) |cell, i| try out.print("{s}{s}", .{ if (i == 0) "" else "\t", cell });
        try out.writeAll("\n");
    }
}

pub fn modelCount() usize {
    var csv: Csv = .init(models);
    var found: usize = 0;
    while (csv.next()) found += 1;
    return found;
}
