//! A table of values separated by commas or another character, whose first
//! line names the columns. Lines that begin with `#` are comments. Quoted
//! cells may contain commas, but not quotes.
const std = @import("std");

const Csv = @This();

const max_columns = 64;

lines: std.mem.SplitIterator(u8, .scalar),
separator: u8,
/// Number of the present line, from 1.
line: u32 = 0,
names: [max_columns][]const u8 = @splat(""),
cells: [max_columns][]const u8 = @splat(""),

/// `bytes` must live as long as the texts are used.
pub fn init(bytes: []const u8) Csv {
    return initSeparator(bytes, ',');
}

/// The same for another separator.
pub fn initSeparator(bytes: []const u8, separator: u8) Csv {
    // Some programs begin a text with this mark.
    const table = if (std.mem.startsWith(u8, bytes, "\xEF\xBB\xBF")) bytes[3..] else bytes;
    var csv: Csv = .{ .separator = separator, .lines = std.mem.splitScalar(u8, table, '\n') };
    if (csv.next()) csv.names = csv.cells;
    return csv;
}

/// Goes to the next line that is not empty; false if there is none.
pub fn next(csv: *Csv) bool {
    while (csv.lines.next()) |raw| {
        csv.line += 1;
        var rest = std.mem.trimEnd(u8, raw, "\r");
        if (std.mem.trim(u8, rest, " \t").len == 0 or rest[0] == '#') continue;
        csv.cells = @splat("");
        for (&csv.cells) |*cell| {
            var end = std.mem.findScalar(u8, rest, csv.separator) orelse rest.len;
            if (rest.len > 0 and rest[0] == '"') {
                const quote = std.mem.findScalarPos(u8, rest, 1, '"') orelse rest.len;
                cell.* = rest[1..quote];
                end = std.mem.findScalarPos(u8, rest, quote, csv.separator) orelse rest.len;
            } else cell.* = rest[0..end];
            if (end >= rest.len) break;
            rest = rest[end + 1 ..];
        }
        return true;
    }
    return false;
}

/// Whether the table has the column.
pub fn has(csv: *const Csv, column: []const u8) bool {
    return for (csv.names) |name| {
        if (std.mem.eql(u8, name, column)) break true;
    } else false;
}

/// Empty if the line or the table lacks it.
pub fn text(csv: *const Csv, column: []const u8) []const u8 {
    for (csv.names, csv.cells) |name, cell| {
        if (name.len > 0 and std.mem.eql(u8, name, column)) return cell;
    }
    return "";
}

pub fn number(csv: *const Csv, column: []const u8) ?f64 {
    const value = std.fmt.parseFloat(f64, std.mem.trim(u8, csv.text(column), " \t")) catch return null;
    return if (std.math.isFinite(value)) value else null;
}

/// A whole number, 0 if there is none.
pub fn integer(csv: *const Csv, column: []const u8) u32 {
    return std.fmt.parseInt(u32, std.mem.trim(u8, csv.text(column), " \t"), 10) catch 0;
}
