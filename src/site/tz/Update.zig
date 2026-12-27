//! Looks in the background whether there is a newer release of the time
//! zones, and keeps it for the next time.
const std = @import("std");
const files = @import("../../files.zig");
const web = @import("../../web.zig");
const limits = @import("../../constants/limits.zig");
const source = @import("../../constants/time_zones.zig");
const Zones = @import("Zones.zig");

const Update = @This();

pub const Outcome = union(enum) {
    /// There is nothing newer.
    current,
    /// The text of a newer release, which reads well; to be freed.
    newer: []u8,
    failed: anyerror,
};

gpa: std.mem.Allocator,
io: std.Io,
/// Where it is kept; null for nowhere. Both must stay until it is stopped.
file: ?[]const u8,
/// The release that is known.
version: []const u8,
folder: []const u8 = source.folder,
work: ?std.Io.Future(void) = null,
ended: std.atomic.Value(bool) = .init(false),
/// Read when it has ended, and once.
outcome: ?Outcome = null,

/// `update` must not move until it is stopped.
pub fn start(update: *Update) void {
    update.work = update.io.concurrent(run, .{update}) catch |err| {
        update.outcome = .{ .failed = err };
        return update.ended.store(true, .release);
    };
}

/// Ends it if it still runs.
pub fn stop(update: *Update) void {
    if (update.work) |*work| work.cancel(update.io);
    update.work = null;
    if (update.outcome) |outcome| if (outcome == .newer) update.gpa.free(outcome.newer);
    update.outcome = null;
}

/// What came of it, once; null before and after.
pub fn poll(update: *Update) ?Outcome {
    if (!update.ended.load(.acquire)) return null;
    defer update.outcome = null;
    return update.outcome;
}

fn run(update: *Update) void {
    update.outcome = update.look() catch |err| .{ .failed = err };
    update.ended.store(true, .release);
}

fn look(update: *Update) !Outcome {
    const gpa = update.gpa;
    // A few bytes, so that the rest is fetched only when it is of use.
    const latest = try update.get(source.version_file, 64);
    defer gpa.free(latest);
    if (!Zones.isNewer(std.mem.trim(u8, latest, " \r\n"), update.version)) return .current;
    const text = try update.get(source.data_file, limits.time_zone_bytes);
    errdefer gpa.free(text);
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    const zones = try Zones.parse(arena.allocator(), text);
    try zones.check();
    if (!Zones.isNewer(zones.version, update.version)) {
        gpa.free(text);
        return .current;
    }
    // If it cannot be kept it is fetched again the next time.
    if (update.file) |file| files.save(update.io, file, text, .make) catch |err| if (err == error.Canceled) return err;
    return .{ .newer = text };
}

fn get(update: *Update, comptime name: []const u8, most: usize) ![]u8 {
    var buffer: [256]u8 = undefined;
    var received: std.atomic.Value(usize) = .init(0);
    return web.get(update.gpa, update.io, try std.mem.print(&buffer, "{s}" ++ name, .{update.folder}), .{ .bytes = most, .patience = source.patience }, &received);
}
