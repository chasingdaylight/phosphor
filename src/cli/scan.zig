//! `phosphor scan DIR`: read every model, animation and show under a
//! folder and count the outcomes.
const std = @import("std");
const vla = @import("../model/vla.zig");
const vl = @import("../model/vl.zig");
const afa = @import("../anim/afa.zig");
const af = @import("../anim/af.zig");
const Script = @import("../show/Script.zig");

const Format = enum { vla, vl, afa, af, sfa, inc };

const Tally = struct {
    files: usize = 0,
    with_items: usize = 0,
    empty: usize = 0,
    /// Records of models, frames of animations, commands of shows.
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

pub fn run(gpa: std.mem.Allocator, io: std.Io, out: *std.Io.Writer, path: []const u8) !void {
    var dir = try std.Io.Dir.cwd().openDir(io, path, .{ .iterate = true });
    defer dir.close(io);
    var walker = try dir.walk(gpa);
    defer walker.deinit();
    var tallies: std.EnumArray(Format, Tally) = .initFill(.{});
    defer for (&tallies.values) |*tally| tally.failures.deinit(gpa);
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const format = formatOf(entry.basename) orelse continue;
        const bytes = try entry.dir.readFileAlloc(io, entry.basename, gpa, .limited(1 << 30));
        defer gpa.free(bytes);
        const tally = tallies.getPtr(format);
        tally.files += 1;
        const items = read(gpa, format, bytes, tally) catch |err| {
            if (err == error.OutOfMemory) return err;
            try bump(gpa, tally, @errorName(err));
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
}

fn bump(gpa: std.mem.Allocator, tally: *Tally, key: []const u8) error{OutOfMemory}!void {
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
        .sfa, .inc => {
            var arena: std.heap.ArenaAllocator = .init(gpa);
            defer arena.deinit();
            const script = try Script.parse(arena.allocator(), bytes, null);
            for (script.problems) |problem| try bump(gpa, tally, @errorName(problem.err));
            for (script.cues) |cue| {
                if (cue.action == .unsupported) try bump(gpa, tally, "not interpreted yet");
            }
            return script.cues.len;
        },
    }
}
