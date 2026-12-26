//! The site's settings as they are saved. The file is of the kind the
//! Digistar kept its own in, `site_info`: `setenv NAME value` lines.
//! What Phosphor does not know there stays as it is.
const std = @import("std");
const Library = @import("../show/Library.zig");
const Sky = @import("../sky/Sky.zig");
const Alias = Library.Alias;

const Settings = @This();

/// What Phosphor uses, by the variables' names.
pub const Field = enum {
    site,
    latitude,
    longitude,
    dsuser,
    ad,
    ephemeris,
    kernels,

    pub fn variable(field: Field) []const u8 {
        return switch (field) {
            .site => "DS_SITE",
            .latitude => "DS_SITE_LATITUDE",
            .longitude => "DS_SITE_LONGITUDE",
            .dsuser => "PHOSPHOR_DSUSER",
            .ad => "PHOSPHOR_AD",
            .ephemeris => "PHOSPHOR_EPHEMERIS",
            .kernels => "PHOSPHOR_KERNELS",
        };
    }

    /// What a new file says: the Boonshoft Museum of Discovery in
    /// Dayton, Ohio, whose user files Phosphor was made with.
    pub fn usual(field: Field) []const u8 {
        return switch (field) {
            .site => "Boonshoft Museum of Discovery",
            .latitude => "39:46",
            .longitude => "-84:12",
            // Beside the current folder.
            .dsuser => "../dsuser",
            // The standard object library's copy in the user files.
            .ad => Library.system_root ++ "dug/1996/ad",
            .ephemeris => @tagName(Sky.Source.vsop87),
            .kernels => "",
        };
    }
};

const Line = union(enum) {
    variable: struct { name: []const u8, value: []const u8 },
    other: []const u8,
};

pub const file_name = "site_info";
const max_bytes = 1 << 20;

arena: std.mem.Allocator,
lines: std.ArrayList(Line) = .empty,

/// Those of a site that has no file yet.
pub fn usual(arena: std.mem.Allocator) error{OutOfMemory}!Settings {
    var settings: Settings = .{ .arena = arena };
    for (std.enums.values(Field)) |field| try settings.set(field.variable(), field.usual());
    return settings;
}

/// Null if the file is not there.
pub fn load(arena: std.mem.Allocator, io: std.Io, file: []const u8) !?Settings {
    const bytes = std.Io.Dir.cwd().readFileAlloc(io, file, arena, .limited(max_bytes)) catch |err| switch (err) {
        error.FileNotFound => return null,
        else => return err,
    };
    return try parse(arena, bytes);
}

pub fn save(settings: *const Settings, io: std.Io, file: []const u8) !void {
    var made = try std.Io.Dir.cwd().createFileAtomic(io, file, .{ .make_path = true, .replace = true });
    defer made.deinit(io);
    var buffer: [4096]u8 = undefined;
    var writer = made.file.writerStreaming(io, &buffer);
    try settings.write(&writer.interface);
    try writer.interface.flush();
    try made.replace(io);
}

pub fn parse(arena: std.mem.Allocator, bytes: []const u8) error{OutOfMemory}!Settings {
    var settings: Settings = .{ .arena = arena };
    var each = std.mem.splitScalar(u8, std.mem.trimEnd(u8, bytes, "\r\n"), '\n');
    while (each.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (bytes.len == 0) break;
        try settings.lines.append(arena, try variableOf(arena, line) orelse .{ .other = line });
    }
    return settings;
}

fn variableOf(arena: std.mem.Allocator, line: []const u8) error{OutOfMemory}!?Line {
    const blank = " \t";
    var words = std.mem.tokenizeAny(u8, line, blank);
    if (!std.mem.eql(u8, words.next() orelse return null, "setenv")) return null;
    const name = words.next() orelse return null;
    return .{ .variable = .{ .name = name, .value = try unquote(arena, std.mem.trim(u8, words.rest(), blank)) } };
}

/// The first word of `text` as the shell takes it.
fn unquote(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![]const u8 {
    var made: std.ArrayList(u8) = .empty;
    var quote: ?u8 = null;
    for (text) |char| {
        if (quote) |open| {
            if (char == open) quote = null else try made.append(arena, char);
        } else switch (char) {
            '\'', '"' => quote = char,
            ' ', '\t' => break,
            else => try made.append(arena, char),
        }
    }
    return made.items;
}

pub fn write(settings: *const Settings, out: *std.Io.Writer) std.Io.Writer.Error!void {
    for (settings.lines.items) |line| switch (line) {
        .other => |text| try out.print("{s}\n", .{text}),
        .variable => |it| {
            try out.print("setenv {s} '", .{it.name});
            for (it.value) |char| {
                if (char == '\'') try out.writeAll("'\"'\"'") else if (char >= ' ') try out.writeByte(char);
            }
            try out.writeAll("'\n");
        },
    };
}

/// Null if it is not set, or empty. The last line counts.
pub fn get(settings: *const Settings, name: []const u8) ?[]const u8 {
    var found: ?[]const u8 = null;
    for (settings.lines.items) |line| {
        if (line == .variable and std.mem.eql(u8, line.variable.name, name)) found = line.variable.value;
    }
    return if (found) |value| (if (value.len > 0) value else null) else null;
}

/// An empty value removes the variable.
pub fn set(settings: *Settings, name: []const u8, value: []const u8) error{OutOfMemory}!void {
    const line: Line = .{ .variable = .{ .name = try settings.arena.dupe(u8, name), .value = try settings.arena.dupe(u8, value) } };
    var placed = value.len == 0;
    var at: usize = 0;
    while (at < settings.lines.items.len) {
        const old = settings.lines.items[at];
        if (old != .variable or !std.mem.eql(u8, old.variable.name, name)) {
            at += 1;
        } else if (placed) {
            _ = settings.lines.orderedRemove(at);
        } else {
            settings.lines.items[at] = line;
            placed = true;
            at += 1;
        }
    }
    if (!placed) try settings.lines.append(settings.arena, line);
}

/// True for a variable that stands for a folder in the names shows
/// use, `obj:` for `obj`.
pub fn isAlias(name: []const u8, value: []const u8) bool {
    for ([_][]const u8{ "DS_", "PHOSPHOR_" }) |prefix| if (std.mem.startsWith(u8, name, prefix)) return false;
    return value.len > 0 and (value[0] == '/' or (value.len > 2 and value[1] == ':'));
}

pub fn aliases(settings: *const Settings, arena: std.mem.Allocator) error{OutOfMemory}![]const Alias {
    var list: std.ArrayList(Alias) = .empty;
    for (settings.lines.items) |line| {
        if (line == .variable and isAlias(line.variable.name, line.variable.value)) try list.append(arena, .{ .name = line.variable.name, .folder = line.variable.value });
    }
    return list.items;
}

/// Replaces all of them.
pub fn setAliases(settings: *Settings, list: []const Alias) error{OutOfMemory}!void {
    var at: usize = 0;
    while (at < settings.lines.items.len) {
        const line = settings.lines.items[at];
        const kept = line != .variable or !isAlias(line.variable.name, line.variable.value) or for (list) |alias| {
            if (std.mem.eql(u8, alias.name, line.variable.name)) break true;
        } else false;
        if (kept) at += 1 else _ = settings.lines.orderedRemove(at);
    }
    for (list) |alias| try settings.set(alias.name, alias.folder);
}
