//! The Yale Bright Star Catalogue, 5th edition, which has the stars of the
//! Digistar II: lines with each value at fixed columns.
//! <https://cdsarc.cds.unistra.fr/ftp/V/50/ReadMe>
const std = @import("std");
const yale_columns = @import("../../constants/star_catalogs.zig").yale;
const physical = @import("../../constants/physical.zig");
const Entry = @import("Entry.zig");

pub fn read(arena: std.mem.Allocator, bytes: []const u8) Entry.ReadError![]Entry {
    var list: std.ArrayList(Entry) = .empty;
    var lines = std.mem.splitScalar(u8, bytes, '\n');
    while (lines.next()) |line| {
        const hr = std.fmt.parseInt(u32, fieldText(line, yale_columns.hr), 10) catch continue;
        // A few numbers belong to objects that turned out not to be stars.
        const hours = parseSexagesimal(line, yale_columns.ra) orelse continue;
        const degrees = parseSexagesimal(line, yale_columns.dec) orelse continue;
        const south = fieldText(line, yale_columns.south).len == 1 and fieldText(line, yale_columns.south)[0] == '-';
        var entry: Entry = .at(physical.star_epoch, physical.degrees_per_hour * hours, if (south) -degrees else degrees, thousandths(line, yale_columns.east), thousandths(line, yale_columns.north));
        entry.hr = hr;
        entry.hd = std.fmt.parseInt(u32, fieldText(line, yale_columns.hd), 10) catch 0;
        entry.magnitude = value(line, yale_columns.magnitude);
        entry.spectral = fieldText(line, yale_columns.spectral);
        entry.distance = Entry.distanceFromParallax(thousandths(line, yale_columns.parallax), yale_columns.usual_error);
        entry.radial_velocity = value(line, yale_columns.away);
        try list.append(arena, entry);
    }
    return if (list.items.len > 0) list.items else error.NotThisCatalog;
}

fn fieldText(line: []const u8, it: [2]usize) []const u8 {
    if (line.len < it[0]) return "";
    return std.mem.trim(u8, line[it[0] - 1 .. @min(it[1], line.len)], " \r");
}

fn value(line: []const u8, it: [2]usize) ?f64 {
    return std.fmt.parseFloat(f64, fieldText(line, it)) catch null;
}

fn thousandths(line: []const u8, it: [2]usize) ?f64 {
    return 1000 * (value(line, it) orelse return null);
}

fn parseSexagesimal(line: []const u8, parts: [3][2]usize) ?f64 {
    const integer_part = value(line, parts[0]) orelse return null;
    const minutes = value(line, parts[1]) orelse return null;
    return integer_part + (minutes + (value(line, parts[2]) orelse return null) / 60) / 60;
}
