//! `phosphor check SHOW...`: lists what is wrong with show files, by line.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const check = @import("../show/check.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");
const places = @import("../site/places.zig");

pub const usage =
    \\usage: phosphor check SHOW.sfa...
    \\  Lists the lines that are refused, and those that Phosphor takes
    \\  but the Digistar did not, and tells how a show and its compiled
    \\  file (.sf) go together. The object library is looked for as by
    \\  the window.
    \\
;

pub fn run(init: std.process.Init, out: *std.Io.Writer, args: []const []const u8) !void {
    if (args.len == 0) {
        try out.writeAll(usage);
        return error.BadUsage;
    }
    const arena = init.arena.allocator();
    const file = try places.besideProgram(arena, init.io, Settings.file_name);
    const site: Site = try .fromFile(arena, init.io, init.environ_map, Site.empty_command_line, file);
    var library: Library = .init(init.gpa, init.io, site.dsuser, site.ad);
    defer library.deinit();
    library.aliases = site.aliases;
    library.star_choice = site.stars;
    var player: Player = try .init(arena, &library, site.position);
    var count: usize = 0;
    var refused: usize = 0;
    for (args) |name| {
        if (!std.ascii.endsWithIgnoreCase(name, ".inc")) try reportPair(&player, out, name);
        if (std.ascii.endsWithIgnoreCase(name, Library.show_kind.compiled)) continue;
        const text = std.Io.Dir.cwd().readFileAlloc(init.io, name, arena, .limited(limits.checked_bytes)) catch |err| {
            try out.print("cannot read {s}: {t}\n", .{ name, err });
            refused += 1;
            continue;
        };
        const flaws = try check.check(arena, text, if (std.ascii.endsWithIgnoreCase(name, ".inc")) null else player.known());
        for (flaws) |flaw| {
            try out.print("{s}:{d}:{d}: {s}: {s}\n", .{ name, flaw.line, flaw.start + 1, if (flaw.refused) "refused" else "not on the Digistar", flaw.message });
        }
        count += flaws.len;
        for (flaws) |flaw| refused += @intFromBool(flaw.refused);
    }
    try out.print("{d} lines to look at in {d} files\n", .{ count, args.len });
    if (refused > 0) return error.Refused;
}

/// What the text and the compiled file give together.
fn reportPair(player: *Player, out: *std.Io.Writer, name: []const u8) !void {
    const library = player.library;
    const found = try library.at(name) orelse return;
    if (found.compiled == null) return;
    const script = try player.scriptOf(found, .{ .real_folder = found.realFolder() });
    for (library.remarks.items) |remark| try out.print("{s}: {s}\n", .{ name, remark });
    library.remarks.clearRetainingCapacity();
    if (found.text == null or script == null) try out.print("{s}: {d} commands, compiled\n", .{ name, if (script) |it| it.cues.len else 0 });
}
