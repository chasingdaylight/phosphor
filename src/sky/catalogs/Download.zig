//! Fetches a star catalog in the background, from the first of its mirrors
//! that sends all of it.
const std = @import("std");
const load = @import("load.zig");
const catalogs = @import("../../constants/star_catalogs.zig");
const files = @import("../../files.zig");
const web = @import("../../web.zig");
const Source = @import("source.zig").Source;

const Download = @This();

pub const State = enum(u8) { idle, running, done, failed };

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
        if (download.fetch(address)) {
            return download.state.store(.done, .release);
        } else |err| {
            download.problem = err;
            if (err == error.Canceled) break;
        }
    }
    download.state.store(.failed, .release);
}

fn fetch(download: *Download, address: []const u8) !void {
    const bytes = try web.get(download.gpa, download.io, address, .{ .bytes = load.max_bytes, .patience = catalogs.patience }, &download.received);
    defer download.gpa.free(bytes);
    try download.keep(bytes);
}

/// Puts it in its place if it is what it should be.
pub fn keep(download: *const Download, bytes: []const u8) !void {
    var arena: std.heap.ArenaAllocator = .init(download.gpa);
    defer arena.deinit();
    _ = try load.entries(arena.allocator(), download.source, bytes);
    try files.save(download.io, download.file, bytes, .make);
}
