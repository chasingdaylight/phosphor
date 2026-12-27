//! Fetches a star catalog in the background, from the first of its mirrors
//! that sends all of it.
const std = @import("std");
const load = @import("load.zig");
const Source = @import("source.zig").Source;

const Download = @This();

pub const State = enum(u8) { idle, running, done, failed };

/// A mirror that sends nothing for so long is given up.
const patience: std.Io.Duration = .fromSeconds(60);
const glance: std.Io.Duration = .fromMilliseconds(100);
const piece = 1 << 16;

gpa: std.mem.Allocator,
io: std.Io,
source: Source = .sao,
/// Where it is put. Both are read when it is not running.
file: []const u8 = "",
state: std.atomic.Value(State) = .init(.idle),
/// Of the present mirror.
received: std.atomic.Value(usize) = .init(0),
/// The number of the present mirror.
mirror: std.atomic.Value(usize) = .init(0),
/// Why the last mirror failed.
problem: ?anyerror = null,
work: ?std.Io.Future(void) = null,

/// `download` must not move, and the mirrors and `file` must stay, until it
/// is stopped.
pub fn start(download: *Download, source: Source, mirrors: []const []const u8, file: []const u8) std.Io.ConcurrentError!void {
    download.stop();
    download.source = source;
    download.file = file;
    download.problem = null;
    download.received.store(0, .monotonic);
    download.mirror.store(0, .monotonic);
    download.state.store(.running, .release);
    errdefer download.state.store(.idle, .release);
    download.work = try download.io.concurrent(run, .{ download, mirrors });
}

/// Ends one that is running; what it has got is dropped.
pub fn stop(download: *Download) void {
    if (download.work) |*work| work.cancel(download.io);
    download.work = null;
    download.state.store(.idle, .release);
}

fn run(download: *Download, mirrors: []const []const u8) void {
    for (mirrors, 0..) |address, i| {
        download.mirror.store(i, .monotonic);
        download.received.store(0, .monotonic);
        if (download.watch(address)) {
            return download.state.store(.done, .release);
        } else |err| {
            download.problem = err;
            if (err == error.Canceled) break;
        }
    }
    download.state.store(.failed, .release);
}

const Attempt = struct {
    ended: std.atomic.Value(bool) = .init(false),
    result: anyerror!void = {},

    fn make(attempt: *Attempt, download: *Download, address: []const u8) void {
        attempt.result = download.fetch(address);
        attempt.ended.store(true, .release);
    }
};

/// Fetches from one mirror, as long as something comes.
fn watch(download: *Download, address: []const u8) !void {
    const io = download.io;
    var attempt: Attempt = .{};
    var work = try io.concurrent(Attempt.make, .{ &attempt, download, address });
    defer work.cancel(io);
    var seen: usize = 0;
    var since = std.Io.Clock.awake.now(io);
    while (!attempt.ended.load(.acquire)) {
        try io.sleep(glance, .awake);
        const received = download.received.load(.monotonic);
        const now = std.Io.Clock.awake.now(io);
        if (received != seen) {
            seen = received;
            since = now;
        } else if (since.durationTo(now).toNanoseconds() > patience.toNanoseconds()) return error.NoAnswer;
    }
    return attempt.result;
}

fn fetch(download: *Download, address: []const u8) !void {
    const gpa = download.gpa;
    var client: std.http.Client = .{ .allocator = gpa, .io = download.io };
    defer client.deinit();
    // As it is stored: a packed file stays packed.
    var request = try client.request(.GET, try .parse(address), .{ .headers = .{ .accept_encoding = .{ .override = "identity" }, .user_agent = .{ .override = "phosphor" } } });
    defer request.deinit();
    try request.sendBodiless();
    var redirects: [8 * 1024]u8 = undefined;
    var response = try request.receiveHead(&redirects);
    if (response.head.status != .ok) return error.NotFound;
    var buffer: [4096]u8 = undefined;
    const reader = response.reader(&buffer);
    var bytes: std.Io.Writer.Allocating = .init(gpa);
    defer bytes.deinit();
    while (true) {
        const count = reader.stream(&bytes.writer, .limited(piece)) catch |err| switch (err) {
            error.EndOfStream => break,
            else => |other| return other,
        };
        if (download.received.fetchAdd(count, .monotonic) + count > load.max_bytes) return error.StreamTooLong;
    }
    try download.keep(bytes.written());
}

/// Puts it in its place if it is what it should be.
pub fn keep(download: *const Download, bytes: []const u8) !void {
    var arena: std.heap.ArenaAllocator = .init(download.gpa);
    defer arena.deinit();
    _ = try load.entries(arena.allocator(), download.source, bytes);
    var made = try std.Io.Dir.cwd().createFileAtomic(download.io, download.file, .{ .make_path = true, .replace = true });
    defer made.deinit(download.io);
    try made.file.writeStreamingAll(download.io, bytes);
    try made.replace(download.io);
}
