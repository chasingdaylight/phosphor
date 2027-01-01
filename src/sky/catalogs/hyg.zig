//! The HYG database: comma-separated values with named columns.
//! <https://codeberg.org/astronexus/hyg>
const std = @import("std");
const unknown = @import("../../constants/star_catalogs.zig").hyg.unknown;
const physical = @import("../../constants/physical.zig");
const Csv = @import("../Csv.zig");
const Entry = @import("Entry.zig");

pub fn read(arena: std.mem.Allocator, bytes: []const u8) Entry.ReadError![]Entry {
    var csv: Csv = .init(bytes);
    if (!csv.has("dist") or !csv.has("pmra") or !csv.has("mag")) return error.NotThisCatalog;
    var list: std.ArrayList(Entry) = .empty;
    while (csv.next()) {
        const hours = csv.number("ra") orelse continue;
        var entry: Entry = .at(physical.star_epoch, physical.degrees_per_hour * hours, csv.number("dec") orelse continue, csv.number("pmra"), csv.number("pmdec"));
        entry.hr = csv.integer("hr");
        entry.hd = csv.integer("hd");
        entry.magnitude = csv.number("mag");
        const distance = csv.number("dist") orelse unknown;
        // The first one is the Sun.
        if (distance == 0) continue;
        if (distance < unknown) entry.distance = distance * physical.parsec / physical.light_year;
        entry.radial_velocity = csv.number("rv");
        entry.spectral = csv.text("spect");
        try list.append(arena, entry);
    }
    return list.items;
}
