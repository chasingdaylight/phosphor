//! `phosphor scan DIR`: read every model under a folder and count
//! the outcomes.
const std = @import("std");
const vla = @import("../model/vla.zig");
const vl = @import("../model/vl.zig");

const Tally = struct {
    files: usize = 0,
    with_records: usize = 0,
    empty: usize = 0,
    skipped_lines: usize = 0,
    records: usize = 0,
};

pub fn run(gpa: std.mem.Allocator, io: std.Io, out: *std.Io.Writer, path: []const u8) !void {
    var dir = try std.Io.Dir.cwd().openDir(io, path, .{ .iterate = true });
    defer dir.close(io);
    var walker = try dir.walk(gpa);
    defer walker.deinit();
    var ascii: Tally = .{};
    var binary: Tally = .{};
    var failures: std.EnumArray(Failure, usize) = .initFill(0);
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const is_vla = std.ascii.endsWithIgnoreCase(entry.basename, ".vla");
        if (!is_vla and !std.ascii.endsWithIgnoreCase(entry.basename, ".vl")) continue;
        const bytes = try entry.dir.readFileAlloc(io, entry.basename, gpa, .limited(1 << 30));
        defer gpa.free(bytes);
        const tally = if (is_vla) &ascii else &binary;
        tally.files += 1;
        var model = if (is_vla) try vla.parse(gpa, bytes) else vl.parse(gpa, bytes) catch |err| {
            if (err == error.OutOfMemory) return err;
            failures.getPtr(failureOf(err)).* += 1;
            continue;
        };
        defer model.deinit();
        tally.records += model.records.len;
        tally.skipped_lines += model.skipped_lines;
        if (model.records.len > 0) tally.with_records += 1 else tally.empty += 1;
    }
    try report(out, ".vla", ascii);
    try report(out, ".vl", binary);
    for (std.enums.values(Failure)) |failure| {
        if (failures.get(failure) > 0) try out.print("  .vl {t}: {d}\n", .{ failure, failures.get(failure) });
    }
}

const Failure = enum { too_short, is_text, wrong_magic, offset_out_of_range, negative_count, size_mismatch, unknown_type_code };

fn failureOf(err: vl.Error) Failure {
    return switch (err) {
        error.TooShort => .too_short,
        error.IsText => .is_text,
        error.WrongMagic => .wrong_magic,
        error.OffsetOutOfRange => .offset_out_of_range,
        error.NegativeCount => .negative_count,
        error.SizeMismatch => .size_mismatch,
        error.UnknownTypeCode => .unknown_type_code,
        error.OutOfMemory => unreachable,
    };
}

fn report(out: *std.Io.Writer, name: []const u8, tally: Tally) !void {
    try out.print("{s}: {d} files, {d} read with records, {d} without, {d} records, {d} lines skipped\n", .{
        name, tally.files, tally.with_records, tally.empty, tally.records, tally.skipped_lines,
    });
}
