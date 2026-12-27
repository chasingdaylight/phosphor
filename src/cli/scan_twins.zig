//! For `phosphor scan`: how the texts and their compiled files go together.
const std = @import("std");
const lists = @import("../anim/join.zig");
const models = @import("../model/join.zig");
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
    alone: usize = 0,
    remarks: usize = 0,

    /// Of a compiled file; tells what there is to tell.
    pub fn add(tally: *Tally, root: []const u8, name: []const u8) !void {
        var state: std.heap.ArenaAllocator = .init(tally.gpa);
        defer state.deinit();
        const arena = state.allocator();
        var library: Library = .init(tally.gpa, tally.io, tally.site.dsuser, tally.site.ad);
        defer library.deinit();
        library.star_choice = tally.site.stars;
        const found = try library.at(try std.Io.Dir.path.join(arena, &.{ root, name })) orelse return;
        if (found.text == null) tally.alone += 1 else tally.pairs += 1;
        if (std.mem.eql(u8, found.kind.text, Library.show_kind.text)) {
            var player: Player = try .init(arena, &library, tally.site.position);
            _ = try player.scriptOf(found, .{ .beside = found.beside() });
            for (library.remarks.items) |words| try tally.tell(name, words);
        } else if (std.mem.eql(u8, found.kind.text, Library.model_kind.text)) {
            const joined = try models.join(tally.gpa, arena, found.name(), found.text, found.compiled, found.edited);
            if (joined.model) |it| {
                var model = it;
                model.deinit();
            }
            if (joined.said) |words| try tally.tell(name, words);
        } else {
            const joined = try lists.join(tally.gpa, arena, found.name(), found.text, found.compiled, found.edited);
            if (joined.animation) |it| {
                var animation = it;
                animation.deinit();
            }
            if (joined.said) |words| try tally.tell(name, words);
        }
    }

    fn tell(tally: *Tally, name: []const u8, words: []const u8) !void {
        tally.remarks += 1;
        try tally.out.print("{s}: {s}\n", .{ name, words });
    }

    pub fn finish(tally: *const Tally) !void {
        try tally.out.print("{d} files are there as a text and compiled, {d} only compiled; {d} remarks\n", .{ tally.pairs, tally.alone, tally.remarks });
    }
};
