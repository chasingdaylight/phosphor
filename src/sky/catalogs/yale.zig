//! The Yale Bright Star Catalogue, 5th edition, which has the stars of the
//! Digistar II: lines with each value at fixed columns.
//! <https://cdsarc.cds.unistra.fr/ftp/V/50/ReadMe>
const std = @import("std");
const span = @import("../../constants/star_catalogs.zig").yale;
const physical = @import("../../constants/physical.zig");
const Entry = @import("Entry.zig");

pub fn read(arena: std.mem.Allocator, bytes: []const u8) Entry.ReadError![]Entry {
    var list: std.ArrayList(Entry) = .empty;
    var lines = std.mem.splitScalar(u8, bytes, '\n');
    while (lines.next()) |line| {
        const hr = std.fmt.parseInt(u32, cut(line, span.hr), 10) catch continue;
        // A few numbers belong to objects that turned out not to be stars.
        const hours = sixtieths(line, span.ra) orelse continue;
        const degrees = sixtieths(line, span.dec) orelse continue;
        const south = cut(line, span.south).len == 1 and cut(line, span.south)[0] == '-';
        var entry: Entry = .at(physical.star_epoch, physical.degrees_per_hour * hours, if (south) -degrees else degrees, thousandths(line, span.east), thousandths(line, span.north));
        entry.hr = hr;
        entry.hd = std.fmt.parseInt(u32, cut(line, span.hd), 10) catch 0;
        entry.magnitude = value(line, span.magnitude);
        entry.spectral = cut(line, span.spectral);
        entry.distance = Entry.farOff(thousandths(line, span.parallax), span.usual_error);
        entry.away = value(line, span.away);
        try list.append(arena, entry);
    }
    return if (list.items.len > 0) list.items else error.NotThisCatalog;
}

fn cut(line: []const u8, it: [2]usize) []const u8 {
    if (line.len < it[0]) return "";
    return std.mem.trim(u8, line[it[0] - 1 .. @min(it[1], line.len)], " \r");
}

fn value(line: []const u8, it: [2]usize) ?f64 {
    return std.fmt.parseFloat(f64, cut(line, it)) catch null;
}

fn thousandths(line: []const u8, it: [2]usize) ?f64 {
    return 1000 * (value(line, it) orelse return null);
}

fn sixtieths(line: []const u8, parts: [3][2]usize) ?f64 {
    const whole = value(line, parts[0]) orelse return null;
    const minutes = value(line, parts[1]) orelse return null;
    return whole + (minutes + (value(line, parts[2]) orelse return null) / 60) / 60;
}
