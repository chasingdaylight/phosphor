//! Checks in the background for a newer release of the time zones, and keeps
//! it for the next time. The server is asked once a day, and at each midnight
//! in a program that keeps running.
const std = @import("std");
const files = @import("../../files.zig");
const web = @import("../../web.zig");
const limits = @import("../../constants/limits.zig");
const source = @import("../../constants/time_zone_data.zig");
const Zones = @import("Zones.zig");

const Update = @This();

const stamp_bytes = 64;

pub const Outcome = union(enum) {
    /// There is nothing newer.
    current,
    /// The text of a newer release, already checked; the caller frees it.
    newer: []u8,
    failed: anyerror,
};

gpa: std.mem.Allocator,
io: std.Io,
/// Where it is kept; null for nowhere. This and `version` must live until it
/// is stopped.
file: ?[]const u8,
/// The release already known.
version: []const u8,
folder: []const u8 = source.folder,
work: ?std.Io.Future(void) = null,
/// Asks even if the server answered recently.
at_once: bool = false,
ended: std.atomic.Value(bool) = .init(false),
/// Read only once, after it has ended.
outcome: ?Outcome = null,

/// `update` must not move until it is stopped.
pub fn start(update: *Update) void {
    update.work = update.io.concurrent(run, .{update}) catch |err| {
        update.outcome = .{ .failed = err };
        return update.ended.store(true, .release);
    };
}

/// Checks again, now that `version` is known.
pub fn again(update: *Update, version: []const u8) void {
    update.stop();
    update.ended.store(false, .release);
    update.version = version;
    update.at_once = true;
    update.start();
}

/// Ends it if still running.
pub fn stop(update: *Update) void {
    if (update.work) |*work| work.cancel(update.io);
    update.work = null;
    if (update.outcome) |outcome| if (outcome == .newer) update.gpa.free(outcome.newer);
    update.outcome = null;
}

/// The outcome, once; null before and after.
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
    if (!update.at_once and update.wasAsked()) return .current;
    // A few bytes, so that the rest is fetched only if useful.
    const latest = try update.get(source.version_file, 64);
    defer gpa.free(latest);
    if (!Zones.isNewer(std.mem.trim(u8, latest, " \r\n"), update.version)) {
        try update.remember(update.version);
        return .current;
    }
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
    // If it cannot be kept, it is fetched again next time.
    if (update.file) |file| {
        if (files.save(update.io, file, text, .make)) try update.remember(zones.version) else |err| if (err == error.Canceled) return err;
    }
    return .{ .newer = text };
}

/// Whether the server answered recently and had nothing newer than the known
/// release.
fn wasAsked(update: *const Update) bool {
    var name: [std.Io.Dir.max_path_bytes]u8 = undefined;
    var buffer: [stamp_bytes]u8 = undefined;
    const stamp = std.Io.Dir.cwd().readFile(update.io, update.stampFile(&name) orelse return false, &buffer) catch return false;
    var words = std.mem.tokenizeAny(u8, stamp, " \r\n");
    const then = std.fmt.parseInt(i64, words.next() orelse return false, 10) catch return false;
    if (!std.mem.eql(u8, words.next() orelse return false, update.version)) return false;
    const now = std.Io.Clock.real.now(update.io).toSeconds();
    // A stamp from the future came from a wrong clock.
    return then <= now and now - then < source.asked_every.toSeconds();
}

/// If this fails, the server is asked again next time.
fn remember(update: *const Update, version: []const u8) error{Canceled}!void {
    var name: [std.Io.Dir.max_path_bytes]u8 = undefined;
    var buffer: [stamp_bytes]u8 = undefined;
    const now = std.Io.Clock.real.now(update.io).toSeconds();
    const stamp = std.mem.print(&buffer, "{d} {s}\n", .{ now, version }) catch return;
    files.save(update.io, update.stampFile(&name) orelse return, stamp, .make) catch |err| if (err == error.Canceled) return error.Canceled;
}

fn stampFile(update: *const Update, buffer: []u8) ?[]const u8 {
    return std.mem.print(buffer, "{s}" ++ source.asked_ending, .{update.file orelse return null}) catch null;
}

fn get(update: *Update, comptime name: []const u8, most: usize) ![]u8 {
    var buffer: [256]u8 = undefined;
    var received: std.atomic.Value(usize) = .init(0);
    return web.get(update.gpa, update.io, try std.mem.print(&buffer, "{s}" ++ name, .{update.folder}), .{ .bytes = most, .patience = source.patience }, &received);
}
