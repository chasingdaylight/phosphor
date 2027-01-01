//! `phosphor scan DIR`: reads every model, animation, and show under a
//! folder and counts the outcomes.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const vla = @import("../model/vla.zig");
const vl = @import("../model/vl.zig");
const afa = @import("../anim/afa.zig");
const af = @import("../anim/af.zig");
const Script = @import("../show/Script.zig");
const Compiled = @import("../show/compiled/Compiled.zig");
const scan_pairs = @import("scan_pairs.zig");
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");
const places = @import("../site/places.zig");

const Format = enum { vla, vl, afa, af, sfa, inc, sf };

const Tally = struct {
    files: usize = 0,
    with_items: usize = 0,
    empty: usize = 0,
    /// Model records, animation frames, or show commands.
    items: usize = 0,
    skipped_lines: usize = 0,
    failures: std.array_hash_map.String(usize) = .empty,
};

fn formatOf(name: []const u8) ?Format {
    const dot = std.mem.findScalarLast(u8, name, '.') orelse return null;
    for (std.enums.values(Format)) |format| {
        if (std.ascii.eqlIgnoreCase(name[dot + 1 ..], @tagName(format))) return format;
    }
    return null;
}

pub fn run(init: std.process.Init, out: *std.Io.Writer, path: []const u8) !void {
    const gpa = init.gpa;
    const io = init.io;
    const arena = init.arena.allocator();
    const site: Site = try .fromFile(arena, io, init.environ_map, Site.empty_command_line, try places.besideProgram(arena, io, Settings.file_name));
    var dir = try std.Io.Dir.cwd().openDir(io, path, .{ .iterate = true });
    defer dir.close(io);
    var pairs: scan_pairs.Tally = .{ .gpa = gpa, .io = io, .out = out, .site = site };
    var walker = try dir.walk(gpa);
    defer walker.deinit();
    var tallies: std.EnumArray(Format, Tally) = .initFill(.{});
    defer for (&tallies.values) |*tally| tally.failures.deinit(gpa);
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const format = formatOf(entry.basename) orelse continue;
        const bytes = try entry.dir.readFileAlloc(io, entry.basename, gpa, .limited(limits.file_bytes));
        defer gpa.free(bytes);
        if (scan_pairs.isCompiled(entry.basename)) try pairs.add(path, entry.path);
        const tally = tallies.getPtr(format);
        tally.files += 1;
        const items = read(gpa, format, bytes, tally) catch |err| {
            if (err == error.OutOfMemory) return err;
            try countFailure(gpa, tally, @errorName(err));
            continue;
        };
        tally.items += items;
        if (items > 0) tally.with_items += 1 else tally.empty += 1;
    }
    for (std.enums.values(Format)) |format| {
        const tally = tallies.get(format);
        try out.print(".{t}: {d} files, {d} read with content, {d} without, {d} items, {d} lines skipped\n", .{
            format, tally.files, tally.with_items, tally.empty, tally.items, tally.skipped_lines,
        });
        var failures = tally.failures.iterator();
        while (failures.next()) |failure| {
            try out.print("  {s}: {d}\n", .{ failure.key_ptr.*, failure.value_ptr.* });
        }
    }
    try pairs.finish();
}

fn countFailure(gpa: std.mem.Allocator, tally: *Tally, key: []const u8) error{OutOfMemory}!void {
    const slot = try tally.failures.getOrPutValue(gpa, key, 0);
    slot.value_ptr.* += 1;
}

fn read(gpa: std.mem.Allocator, format: Format, bytes: []const u8, tally: *Tally) !usize {
    switch (format) {
        .vla, .vl => {
            var model = if (format == .vla) try vla.parse(gpa, bytes) else try vl.parse(gpa, bytes);
            defer model.deinit();
            tally.skipped_lines += model.skipped_lines;
            return model.records.len;
        },
        .afa, .af => {
            var animation = if (format == .afa) try afa.parse(gpa, bytes) else try af.parse(gpa, bytes);
            defer animation.deinit();
            return animation.frameCount();
        },
        .sf => {
            var arena: std.heap.ArenaAllocator = .init(gpa);
            defer arena.deinit();
            const compiled: Compiled = try .parse(arena.allocator(), bytes);
            if (!compiled.complete) try countFailure(gpa, tally, "damaged");
            return compiled.cues.len;
        },
        .sfa, .inc => {
            var arena: std.heap.ArenaAllocator = .init(gpa);
            defer arena.deinit();
            const script = try Script.parse(arena.allocator(), bytes, null);
            for (script.problems) |problem| try countFailure(gpa, tally, @errorName(problem.err));
            return script.cues.len;
        },
    }
}
