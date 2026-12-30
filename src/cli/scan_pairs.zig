//! For `phosphor scan`: how well texts and their compiled files match.
const std = @import("std");
const animation_join = @import("../anim/join.zig");
const model_join = @import("../model/join.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const Site = @import("../site/Site.zig");

const kinds = [_]Library.Kind{ Library.show_kind, Library.model_kind, Library.animation_kind };

pub fn isCompiled(name: []const u8) bool {
    return for (kinds) |kind| {
        if (std.ascii.endsWithIgnoreCase(name, kind.compiled)) break true;
    } else false;
}

pub const Tally = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    out: *std.Io.Writer,
    site: Site,
    pairs: usize = 0,
    /// Compiled files without a text.
    compiled_only: usize = 0,
    remarks: usize = 0,

    /// Adds a compiled file and prints any remarks.
    pub fn add(tally: *Tally, root: []const u8, name: []const u8) !void {
        var arena_state: std.heap.ArenaAllocator = .init(tally.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        var library: Library = .init(tally.gpa, tally.io, tally.site.dsuser, tally.site.ad);
        defer library.deinit();
        library.star_choice = tally.site.stars;
        const found = try library.at(try std.Io.Dir.path.join(arena, &.{ root, name })) orelse return;
        if (found.text == null) tally.compiled_only += 1 else tally.pairs += 1;
        if (std.mem.eql(u8, found.kind.text, Library.show_kind.text)) {
            var player: Player = try .init(arena, &library, tally.site.position);
            _ = try player.scriptOf(found, .{ .real_folder = found.realFolder() });
            for (library.remarks.items) |remark| try tally.printRemark(name, remark);
        } else if (std.mem.eql(u8, found.kind.text, Library.model_kind.text)) {
            const joined = try model_join.join(tally.gpa, arena, found.name(), found.text, found.compiled, found.edited);
            if (joined.model) |it| {
                var model = it;
                model.deinit();
            }
            if (joined.message) |remark| try tally.printRemark(name, remark);
        } else {
            const joined = try animation_join.join(tally.gpa, arena, found.name(), found.text, found.compiled, found.edited);
            if (joined.animation) |it| {
                var animation = it;
                animation.deinit();
            }
            if (joined.message) |remark| try tally.printRemark(name, remark);
        }
    }

    fn printRemark(tally: *Tally, name: []const u8, remark: []const u8) !void {
        tally.remarks += 1;
        try tally.out.print("{s}: {s}\n", .{ name, remark });
    }

    pub fn finish(tally: *const Tally) !void {
        try tally.out.print("{d} files are there as a text and compiled, {d} only compiled; {d} remarks\n", .{ tally.pairs, tally.compiled_only, tally.remarks });
    }
};
