//! The Hipparcos Catalogue: its own file `hip_main.dat`, with fields
//! separated by bars, or a table of VizieR (I/239/hip_main), separated by
//! tabs. <https://cdsarc.cds.unistra.fr/ftp/I/239/ReadMe>
const std = @import("std");
const hipparcos_fields = @import("../../constants/star_catalogs.zig").hipparcos;
const physical = @import("../../constants/physical.zig");
const Csv = @import("../Csv.zig");
const Entry = @import("Entry.zig");

pub fn read(arena: std.mem.Allocator, bytes: []const u8) Entry.ReadError![]Entry {
    return if (std.mem.startsWith(u8, bytes, "H|")) readBars(arena, bytes) else readTable(arena, bytes);
}

fn readBars(arena: std.mem.Allocator, bytes: []const u8) Entry.ReadError![]Entry {
    var list: std.ArrayList(Entry) = .empty;
    var lines = std.mem.tokenizeAny(u8, bytes, "\r\n");
    while (lines.next()) |line| {
        var fields: [hipparcos_fields.count][]const u8 = @splat("");
        var each = std.mem.splitScalar(u8, line, '|');
        for (&fields) |*it| it.* = std.mem.trim(u8, each.next() orelse break, " ");
        var entry: Entry = .at(physical.hipparcos_epoch, value(fields[hipparcos_fields.ra]) orelse continue, value(fields[hipparcos_fields.dec]) orelse continue, value(fields[hipparcos_fields.east]), value(fields[hipparcos_fields.north]));
        entry.hd = std.fmt.parseInt(u32, fields[hipparcos_fields.hd], 10) catch 0;
        entry.magnitude = value(fields[hipparcos_fields.magnitude]);
        entry.distance = Entry.distanceFromParallax(value(fields[hipparcos_fields.parallax]), value(fields[hipparcos_fields.parallax_error]));
        entry.spectral = fields[hipparcos_fields.spectral];
        try list.append(arena, entry);
    }
    return list.items;
}

fn value(text: []const u8) ?f64 {
    return std.fmt.parseFloat(f64, text) catch null;
}

fn readTable(arena: std.mem.Allocator, bytes: []const u8) Entry.ReadError![]Entry {
    var csv: Csv = .initSeparator(bytes, '\t');
    if (!csv.has("HIP") or !csv.has("RAICRS") or !csv.has("e_Plx")) return error.NotThisCatalog;
    var list: std.ArrayList(Entry) = .empty;
    while (csv.next()) {
        var entry: Entry = .at(physical.hipparcos_epoch, csv.number("RAICRS") orelse continue, csv.number("DEICRS") orelse continue, csv.number("pmRA"), csv.number("pmDE"));
        entry.hd = csv.integer("HD");
        entry.magnitude = csv.number("Vmag");
        entry.distance = Entry.distanceFromParallax(csv.number("Plx"), csv.number("e_Plx"));
        entry.spectral = std.mem.trim(u8, csv.text("SpType"), " ");
        try list.append(arena, entry);
    }
    return list.items;
}
