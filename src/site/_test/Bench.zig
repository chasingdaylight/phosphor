//! Site settings and a separate environment, for tests.
const std = @import("std");
const Settings = @import("../Settings.zig");
const Site = @import("../Site.zig");

const testing = std.testing;
const Bench = @This();

arena: std.heap.ArenaAllocator,
environ: std.process.Environ.Map,
/// Empty at first.
settings: Settings,

/// `bench` must not move.
pub fn init(bench: *Bench) void {
    bench.arena = .init(testing.allocator);
    bench.environ = .init(testing.allocator);
    bench.settings = .{ .arena = bench.arena.allocator() };
}

pub fn deinit(bench: *Bench) void {
    bench.environ.deinit();
    bench.arena.deinit();
}

/// The site from the settings, the environment, and the command line.
pub fn site(bench: *Bench, given: @TypeOf(Site.empty_command_line)) !Site {
    return .of(bench.arena.allocator(), &bench.settings, &bench.environ, given);
}
