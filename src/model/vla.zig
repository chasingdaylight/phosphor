//! Reader for the ASCII model format (`.vla`).
const std = @import("std");
const Model = @import("Model.zig");

const Key = enum { intensity, parametric, content, filetype, depth_cue, default_draw, coordsys, author, site, library_id, comment };

/// Keyword fragments in the order in which they are tested.
const keys = [_]struct { []const u8, Key }{
    .{ "int", .intensity }, .{ "para", .parametric }, .{ "cont", .content },
    .{ "type", .filetype }, .{ "depth", .depth_cue }, .{ "default", .default_draw },
    .{ "coo", .coordsys },  .{ "aut", .author },      .{ "site", .site },
    .{ "id", .library_id }, .{ "com", .comment },
};

const Raw = struct { code: u8, values: [4]f64, count: u8 };

const Header = struct {
    full_intensity: bool = false,
    paired: bool = false,
    trails: bool = false,
    left: bool = false,
};

/// Parses the text of a `.vla` file. Lines that cannot be read are
/// counted in `skipped_lines`, not reported as errors.
pub fn parse(gpa: std.mem.Allocator, text: []const u8) error{OutOfMemory}!Model {
    var model: Model = .init(gpa);
    errdefer model.deinit();
    const arena = model.arena.allocator();
    var header: Header = .{};
    var comments: std.ArrayList([]const u8) = .empty;
    var raw: std.ArrayList(Raw) = .empty;
    defer raw.deinit(gpa);
    var in_header = true;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |full_line| {
        const line = std.mem.trim(u8, full_line, " \t\r");
        if (line.len == 0 or line[0] == ';') continue;
        if (in_header and std.ascii.startsWithIgnoreCase(line, "set")) {
            try setDirective(&model, &header, &comments, arena, line[3..]);
            continue;
        }
        in_header = false;
        if (dataLine(line)) |record| {
            try raw.append(gpa, record);
        } else {
            model.skipped_lines += 1;
        }
    }
    model.comments = try comments.toOwnedSlice(arena);
    model.parametric = header.paired;
    model.records = try assemble(arena, &model, header, raw.items);
    return model;
}

fn setDirective(
    model: *Model,
    header: *Header,
    comments: *std.ArrayList([]const u8),
    arena: std.mem.Allocator,
    rest: []const u8,
) error{OutOfMemory}!void {
    const body = std.mem.trim(u8, rest, " \t");
    const split = std.mem.findAny(u8, body, " \t") orelse body.len;
    const word = body[0..split];
    const value = std.mem.trim(u8, body[split..], " \t");
    const key = for (keys) |entry| {
        if (std.ascii.findIgnoreCase(word, entry[0]) != null) break entry[1];
    } else return;
    switch (key) {
        .intensity => header.full_intensity = has(value, "f") and !has(value, "e"),
        .parametric => {
            header.paired = !has(value, "n") and (has(value, "p") or has(value, "s"));
            header.trails = has(value, "trail");
        },
        .coordsys => header.left = has(value, "l"),
        .depth_cue => model.depth_cue = switch (if (value.len > 0) value[0] else '0') {
            '1' => 1,
            '2' => 2,
            else => 0,
        },
        .default_draw => model.frame = if (has(value, "gal"))
            .galactic
        else if (has(value, "obst"))
            .obstinate
        else if (has(value, "pr"))
            .precess
        else
            .stellar,
        .author => model.author = try arena.dupe(u8, value),
        .site => model.site = try arena.dupe(u8, value),
        .library_id => model.library_id = try arena.dupe(u8, value),
        .comment => try comments.append(arena, try arena.dupe(u8, value)),
        .content, .filetype => {},
    }
}

fn has(haystack: []const u8, needle: []const u8) bool {
    return std.ascii.findIgnoreCase(haystack, needle) != null;
}

/// One data line: an optional designator and three or four numbers.
fn dataLine(line: []const u8) ?Raw {
    var tokens = std.mem.tokenizeAny(u8, line, " \t");
    var token = tokens.next() orelse return null;
    var record: Raw = .{ .code = 'D', .values = @splat(0), .count = 0 };
    if (token.len == 1 and std.mem.findScalar(u8, "PLDV", std.ascii.toUpper(token[0])) != null) {
        record.code = std.ascii.toUpper(token[0]);
        token = tokens.next() orelse return null;
    }
    while (record.count < 4) {
        record.values[record.count] = std.fmt.parseFloat(f64, token) catch return null;
        record.count += 1;
        token = tokens.next() orelse break;
    }
    return if (record.count < 3) null else record;
}

fn point(header: Header, raw: Raw) Model.Point {
    const brightness: f32 = if (header.full_intensity or raw.count < 4) 1 else @floatCast(raw.values[3]);
    const xyz: [3]f64 = raw.values[0..3].*;
    return .{ .pos = if (header.left) Model.fromLeftMeters(xyz) else xyz, .brightness = brightness };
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
            .kind = switch (base.code) {
                'P' => .move,
                'L' => .draw,
                else => .dot,
            },
            .point = point(header, base),
        };
        if (header.paired) {
            var delta = point(header, raw[i * step + 1]);
            if (raw[i * step + 1].count < 4) delta.brightness = 0;
            record.delta = delta;
        }
    }
    return records;
}

/// Each pair is a line that grows from its point with the parameter,
/// as the raster lines of the phased disks do.
fn trails(arena: std.mem.Allocator, header: Header, raw: []const Raw) error{OutOfMemory}![]Model.Record {
    const records = try arena.alloc(Model.Record, raw.len / 2 * 2);
    for (0..records.len / 2) |i| {
        const from = point(header, raw[2 * i]);
        var delta = point(header, raw[2 * i + 1]);
        delta.brightness = 0;
        records[2 * i] = .{ .kind = .move, .point = from, .delta = .{ .pos = .{ 0, 0, 0 }, .brightness = 0 } };
        records[2 * i + 1] = .{ .kind = .draw, .point = from, .delta = delta };
    }
    return records;
}
