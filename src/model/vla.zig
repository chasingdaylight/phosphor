//! Reader for the ASCII model format (`.vla`).
const std = @import("std");
const vla_constants = @import("../constants/vla.zig");
const Model = @import("Model.zig");
const Scanner = @import("numbers.zig").Scanner;

const Key = vla_constants.Key;

/// The code is 0 if the line has none.
const Raw = struct { code: u8, values: [4]f64, count: u8 };

const Header = struct {
    full_intensity: bool = false,
    paired: bool = false,
    trails: bool = false,
    /// The file consists of lines.
    lines: bool = false,
    /// Null if the text does not say.
    left: ?bool = null,
    /// Made from a Digistar I file: the second line of a pair has the kind and
    /// brightness of both.
    old: bool = false,
};

pub const Options = struct {
    /// For a text without `coordsys`: left-handed meters, as the compiler
    /// assumed.
    left: bool = true,
};

/// Facts about the text besides its model.
pub const Report = struct {
    /// Data lines, readable or not.
    lines: usize = 0,
    /// Which of them are unreadable.
    unreadable: std.ArrayList(usize) = .empty,
    /// The text states its coordinate system.
    has_coordsys: bool = false,
    /// The points come in pairs, and the last readable one has no partner.
    unpaired: bool = false,
};

pub const Line = union(enum) { set: []const u8, data: []const u8 };

/// Any line of a text: as it is, without its blanks, and what it is.
/// `garbled` is a line before the first point that is neither a setting
/// nor a point.
pub const AnyLine = struct {
    raw: []const u8,
    text: []const u8,
    kind: enum { blank, comment, set, garbled, data },
};

/// The lines of a text that carry data or settings.
pub const LineReader = struct {
    split: std.mem.SplitIterator(u8, .scalar),
    in_header: bool = true,

    pub fn init(text: []const u8) LineReader {
        return .{ .split = std.mem.splitScalar(u8, text, '\n') };
    }

    pub fn next(lines: *LineReader) ?Line {
        while (lines.nextAny()) |each| switch (each.kind) {
            // The compiler skips a garbled setting.
            .blank, .comment, .garbled => {},
            .set => return .{ .set = each.text },
            .data => return .{ .data = each.text },
        };
        return null;
    }

    /// Every line in turn, also those that carry nothing.
    pub fn nextAny(lines: *LineReader) ?AnyLine {
        const raw = lines.split.next() orelse return null;
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0) return .{ .raw = raw, .text = line, .kind = .blank };
        if (line[0] == ';') return .{ .raw = raw, .text = line, .kind = .comment };
        if (lines.in_header) {
            if (std.ascii.startsWithIgnoreCase(line, "set")) return .{ .raw = raw, .text = line, .kind = .set };
            if (!startsData(line)) return .{ .raw = raw, .text = line, .kind = .garbled };
        }
        lines.in_header = false;
        return .{ .raw = raw, .text = line, .kind = .data };
    }
};

fn startsData(line: []const u8) bool {
    if (std.ascii.isDigit(line[0]) or std.mem.findScalar(u8, "+-.", line[0]) != null) return true;
    return designator(line) != null;
}

/// Whether a line begins with the letter of a kind of point.
pub fn hasDesignator(line: []const u8) bool {
    return designator(line) != null;
}

fn designator(line: []const u8) ?u8 {
    const code = std.ascii.toUpper(line[0]);
    if (std.mem.findScalar(u8, "PLDV", code) == null) return null;
    return if (line.len == 1 or std.mem.findScalar(u8, " \t+-.0123456789", line[1]) != null) code else null;
}

/// Parses the text of a `.vla` file. Unreadable lines are counted in
/// `skipped_lines`, not reported as errors.
pub fn parse(gpa: std.mem.Allocator, text: []const u8) error{OutOfMemory}!Model {
    return parseWith(gpa, text, .{}, null);
}

/// The lists in `report` are allocated with `gpa`.
pub fn parseWith(gpa: std.mem.Allocator, text: []const u8, options: Options, report: ?*Report) error{OutOfMemory}!Model {
    var model: Model = .init(gpa);
    errdefer model.deinit();
    const arena = model.arena.allocator();
    var header: Header = .{};
    var comments: std.ArrayList([]const u8) = .empty;
    var raw: std.ArrayList(Raw) = .empty;
    defer raw.deinit(gpa);
    var lines: LineReader = .init(text);
    var count: usize = 0;
    while (lines.next()) |each| switch (each) {
        .set => |line| try setDirective(&model, &header, &comments, arena, line[3..]),
        .data => |line| {
            if (dataLine(line)) |record| {
                try raw.append(gpa, record);
            } else {
                model.skipped_lines += 1;
                if (report) |to| try to.unreadable.append(gpa, count);
            }
            count += 1;
        },
    };
    if (report) |to| {
        to.lines = count;
        to.has_coordsys = header.left != null;
        to.unpaired = (header.paired or header.trails or hasChangeLine(raw.items)) and raw.items.len % 2 == 1;
    }
    if (header.left == null) header.left = options.left;
    model.comments = try comments.toOwnedSlice(arena);
    header.paired = header.paired or hasChangeLine(raw.items);
    model.parametric = header.paired;
    model.records = try assemble(arena, &model, header, raw.items);
    // No line leads to the first point.
    if (model.records.len > 0 and model.records[0].kind == .draw) model.records[0].kind = .move;
    return model;
}

fn setDirective(
    model: *Model,
    header: *Header,
    comments: *std.ArrayList([]const u8),
    arena: std.mem.Allocator,
    rest: []const u8,
) error{OutOfMemory}!void {
    const setting = settingOf(rest) orelse return;
    const value = setting.value;
    switch (setting.key) {
        .intensity => header.full_intensity = containsIgnoreCase(value, "f") and !containsIgnoreCase(value, "e"),
        .parametric => {
            header.paired = !containsIgnoreCase(value, "n") and (containsIgnoreCase(value, "p") or containsIgnoreCase(value, "s"));
            header.trails = containsIgnoreCase(value, "trail");
        },
        .coordsys => header.left = containsIgnoreCase(value, "l"),
        .depth_cue => model.depth_cue = switch (if (value.len > 0) value[0] else '0') {
            '1' => 1,
            '2' => 2,
            else => 0,
        },
        .default_draw => model.frame = if (containsIgnoreCase(value, "gal"))
            .galactic
        else if (containsIgnoreCase(value, "obst"))
            .obstinate
        else if (containsIgnoreCase(value, "pr"))
            .precess
        else
            .stellar,
        .author => model.author = try arena.dupe(u8, value),
        .site => model.site = try arena.dupe(u8, value),
        .library_id => model.library_id = try arena.dupe(u8, value),
        .comment => try comments.append(arena, try arena.dupe(u8, value)),
        .filetype => header.old = containsIgnoreCase(value, "old"),
        .content => header.lines = containsIgnoreCase(value, "line"),
    }
}

pub const Setting = struct { key: Key, value: []const u8 };

/// The setting that follows `set`; null if its word names none.
pub fn settingOf(rest: []const u8) ?Setting {
    const body = std.mem.trim(u8, rest, " \t");
    const split = std.mem.findAny(u8, body, " \t") orelse body.len;
    const word = body[0..split];
    for (vla_constants.keys) |entry| {
        if (std.ascii.findIgnoreCase(word, entry[0]) != null) return .{ .key = entry[1], .value = std.mem.trim(u8, body[split..], " \t") };
    }
    return null;
}

/// The letter `V` alone means that every second line is a change.
fn hasChangeLine(raw: []const Raw) bool {
    for (raw) |record| if (record.code == 'V') return true;
    return false;
}

fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    return std.ascii.findIgnoreCase(haystack, needle) != null;
}

/// One data line: an optional designator, then three or four numbers.
fn dataLine(line: []const u8) ?Raw {
    const code = designator(line);
    var numbers: Scanner = .{ .text = line, .at = if (code == null) 0 else 1 };
    var record: Raw = .{ .code = code orelse 0, .values = @splat(0), .count = 0 };
    while (record.count < 4) : (record.count += 1) {
        record.values[record.count] = numbers.next() orelse break;
    }
    return if (record.count < 3) null else record;
}

fn point(header: Header, raw: Raw) Model.Point {
    const brightness: f32 = if (header.full_intensity or raw.count < 4) 1 else @floatCast(raw.values[3]);
    const xyz: [3]f64 = raw.values[0..3].*;
    return .{ .pos = if (header.left orelse false) Model.fromLeftMeters(xyz) else xyz, .brightness = brightness };
}

fn assemble(
    arena: std.mem.Allocator,
    model: *Model,
    header: Header,
    raw: []const Raw,
) error{OutOfMemory}![]Model.Record {
    const step: usize = if (header.paired) 2 else 1;
    if (header.paired and raw.len % 2 == 1) model.skipped_lines += 1;
    if (header.trails) return trails(arena, header, raw);
    const records = try arena.alloc(Model.Record, raw.len / step);
    for (records, 0..) |*record, i| {
        const base = raw[i * step];
        record.* = .{
            // Lines without letters come in pairs.
            .kind = if (base.code == 0 and header.lines) (if (i % 2 == 0) .move else .draw) else kindOf(base.code),
            .point = point(header, base),
        };
        if (header.paired) {
            const second = raw[i * step + 1];
            var delta = point(header, second);
            if (header.old) {
                if (second.code != 'V' and second.code != 0) record.kind = kindOf(second.code);
                record.point.brightness = delta.brightness;
            }
            if (header.old or (second.count < 4 and !header.full_intensity)) delta.brightness = 0;
            record.delta = delta;
        }
    }
    return records;
}

fn kindOf(code: u8) Model.Kind {
    return switch (code) {
        'P' => .move,
        'L' => .draw,
        else => .dot,
    };
}

/// Each pair is a line that grows from its point with the parameter, like the
/// raster lines of the phased disks.
fn trails(arena: std.mem.Allocator, header: Header, raw: []const Raw) error{OutOfMemory}![]Model.Record {
    const records = try arena.alloc(Model.Record, raw.len / 2 * 2);
    for (0..records.len / 2) |i| {
        const from = point(header, raw[2 * i]);
        var delta = point(header, raw[2 * i + 1]);
        // The growing end has its own brightness; the start is often dark.
        const start: Model.Point = .{ .pos = from.pos, .brightness = delta.brightness };
        delta.brightness = 0;
        records[2 * i] = .{ .kind = .move, .point = from, .delta = .{ .pos = .{ 0, 0, 0 }, .brightness = 0 } };
        // Two moves draw nothing.
        records[2 * i + 1] = .{ .kind = if (raw[2 * i + 1].code == 'P') .move else .draw, .point = start, .delta = delta };
    }
    return records;
}
