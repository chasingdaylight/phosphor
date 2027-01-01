const std = @import("std");
const testing = std.testing;
const version = @import("../version.zig");

test "version: a build between releases says so, and a release does not" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const after: version.Git = .{ .tag = "v1.0.0", .commits_since = 4 };
    try testing.expectEqualStrings("1.1.0-dev.4", try version.full(arena, "1.1.0", after, false));
    try testing.expectEqualStrings("1.1.0-dev", try version.pictured(arena, "1.1.0", after, false));
    try testing.expectEqualStrings("1.1.0", try version.full(arena, "1.1.0", after, true));
    try testing.expectEqualStrings("1.1.0", try version.pictured(arena, "1.1.0", after, true));
    // On the tag of the version, and without git.
    try testing.expectEqualStrings("1.1.0", try version.full(arena, "1.1.0", .{ .tag = "v1.1.0" }, false));
    try testing.expectEqualStrings("1.1.0", try version.full(arena, "1.1.0", null, false));
    // An earlier tag on this commit is not the release of this version.
    try testing.expectEqualStrings("1.1.0-dev.0", try version.full(arena, "1.1.0", .{ .tag = "v1.0.0" }, false));
    // Git without a tag in reach.
    try testing.expectEqualStrings("1.1.0-dev", try version.full(arena, "1.1.0", .{}, false));
}

test "version: changed files and a qualifier of the version itself" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const changed: version.Git = .{ .tag = "v1.0.0", .commits_since = 4, .changed = true };
    try testing.expectEqualStrings("1.1.0-dev.4+dirty", try version.full(arena, "1.1.0", changed, false));
    try testing.expectEqualStrings("1.1.0-dev", try version.pictured(arena, "1.1.0", changed, false));
    try testing.expectEqualStrings("1.1.0+dirty", try version.full(arena, "1.1.0", changed, true));
    try testing.expectEqualStrings("1.1.0-rc.1+dirty", try version.full(arena, "1.1.0-rc.1", changed, false));
    try testing.expectEqualStrings("1.1.0-rc.1", try version.pictured(arena, "1.1.0-rc.1", changed, false));
}

test "version: what git describes" {
    const git = version.parseDescribe("v1.0.0-4-ge819f68\n").?;
    try testing.expectEqualStrings("v1.0.0", git.tag.?);
    try testing.expectEqual(4, git.commits_since);
    try testing.expectEqualStrings("v1.1.0-rc.1", version.parseDescribe("v1.1.0-rc.1-0-g0123abc").?.tag.?);
    try testing.expectEqual(null, version.parseDescribe(""));
    try testing.expectEqual(null, version.parseDescribe("v1.0.0"));
}
