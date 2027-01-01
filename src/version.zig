//! The version that a build gives the program: the one of `build.zig.zon`,
//! with what git knows of the files. `build.zig` asks git and calls this.
const std = @import("std");

/// What git says of the files the program is built from.
pub const Git = struct {
    /// The nearest tag before the commit, if git finds one.
    tag: ?[]const u8 = null,
    /// Commits since that tag.
    commits_since: usize = 0,
    /// A checked-in file differs from the commit.
    changed: bool = false,
};

/// Marks a build between releases, and one of changed files.
const between_releases = "-dev";
const changed_files = "+dirty";

/// `base` is the version of `build.zig.zon`. `git` is null outside of a git
/// repository. A build is a release if it is said to be, if `base` has a tag
/// on this commit, or without git, as from an unpacked archive. Another
/// build of a `base` without a qualifier of its own (such as `-rc.1`) gets
/// `-dev`, and the commits since the last tag if git knows them. Changed
/// files add `+dirty`.
pub fn full(arena: std.mem.Allocator, base: []const u8, git: ?Git, release: bool) error{OutOfMemory}![]const u8 {
    const state = git orelse return base;
    const dirty = if (state.changed) changed_files else "";
    if (release or hasQualifier(base) or isTagged(base, state)) return arena.print("{s}{s}", .{ base, dirty });
    if (state.tag == null) return arena.print("{s}" ++ between_releases ++ "{s}", .{ base, dirty });
    return arena.print("{s}" ++ between_releases ++ ".{d}{s}", .{ base, state.commits_since, dirty });
}

/// The version in the pictures of the documentation: without what changes
/// from one commit to the next, so that the pictures stay as they are.
pub fn pictured(arena: std.mem.Allocator, base: []const u8, git: ?Git, release: bool) error{OutOfMemory}![]const u8 {
    const state = git orelse return base;
    if (release or hasQualifier(base) or isTagged(base, state)) return base;
    return arena.print("{s}" ++ between_releases, .{base});
}

/// Reads `TAG-COMMITS-gHASH`, as `git describe --tags --long` writes it.
pub fn parseDescribe(described: []const u8) ?Git {
    const line = std.mem.trim(u8, described, " \r\n");
    const before_hash = line[0 .. std.mem.findScalarLast(u8, line, '-') orelse return null];
    const count_at = std.mem.findScalarLast(u8, before_hash, '-') orelse return null;
    const commits_since = std.fmt.parseInt(usize, before_hash[count_at + 1 ..], 10) catch return null;
    return .{ .tag = before_hash[0..count_at], .commits_since = commits_since };
}

fn hasQualifier(base: []const u8) bool {
    return std.mem.findScalar(u8, base, '-') != null;
}

fn isTagged(base: []const u8, git: Git) bool {
    const tag = git.tag orelse return false;
    return git.commits_since == 0 and tag.len == base.len + 1 and tag[0] == 'v' and std.mem.eql(u8, tag[1..], base);
}
