//! The version of this build, from `build.zig.zon` and what git knows of
//! the files here; `src/version.zig` has the rule.
const std = @import("std");
const rstd = @import("rstd");
const version = @import("../src/version.zig");

const Build = rstd.buildutils.Build;

pub const Versions = struct {
    /// What the program reports.
    full: []const u8,
    /// What the pictures of the documentation show.
    pictured: []const u8,
};

pub fn of(b: *Build, base: []const u8, release: bool) error{OutOfMemory}!Versions {
    const git = state(b);
    return .{
        .full = try version.full(b.allocator, base, git, release),
        .pictured = try version.pictured(b.allocator, base, git, release),
    };
}

/// Null if the files are in no git repository or git is not installed.
fn state(b: *Build) ?version.Git {
    // The answer of git changes with every commit and every edit, which a
    // kept configuration would not see. So, each build configures anew.
    b.graph.poisonCache();
    const here: Build.RunOptions = .{ .stderr_behavior = .ignore, .cwd = .{ .dir = b.root.root_dir.handle } };
    const changes = switch (b.runFallible(&.{ "git", "status", "--porcelain", "--untracked-files=no" }, here)) {
        .success => |stdout| stdout,
        else => return null,
    };
    var git: version.Git = switch (b.runFallible(&.{ "git", "describe", "--tags", "--match", "v[0-9]*", "--long" }, here)) {
        .success => |described| version.parseDescribe(described) orelse .{},
        else => .{},
    };
    git.changed = std.mem.trim(u8, changes, " \r\n").len > 0;
    return git;
}
