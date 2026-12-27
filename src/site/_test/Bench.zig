//! A site's settings and an environment of its own, for tests.
const std = @import("std");
const Settings = @import("../Settings.zig");
const Site = @import("../Site.zig");

const testing = std.testing;
const Bench = @This();

arena: std.heap.ArenaAllocator,
environ: std.process.Environ.Map,
/// Nothing is set yet.
settings: Settings,

/// `bench` must stay where it is.
pub fn init(bench: *Bench) void {
    bench.arena = .init(testing.allocator);
    bench.environ = .init(testing.allocator);
    bench.settings = .{ .arena = bench.arena.allocator() };
}

pub fn deinit(bench: *Bench) void {
    bench.environ.deinit();
    bench.arena.deinit();
}

/// The site as the settings, the environment and the command line have it.
pub fn site(bench: *Bench, given: @TypeOf(Site.nothing)) !Site {
    return .of(bench.arena.allocator(), &bench.settings, &bench.environ, given);
}
