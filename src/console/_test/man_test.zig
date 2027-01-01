const std = @import("std");
const testing = std.testing;
const check = @import("../../show/check.zig");
const keywords = @import("../../show/keywords.zig");
const grammar = @import("../grammar.zig");
const man = @import("../man.zig");
const reference = @import("../reference.zig");
const shell = @import("../shell.zig");

test "reference: every command has a section, with what it is for and its shortest form" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const all = try reference.sections(arena.allocator());
    for (grammar.verbs()) |name| {
        errdefer std.debug.print("{s}\n", .{name});
        const section = try reference.find(all, name);
        try testing.expect(section.kind() != .topic);
        try testing.expect(std.mem.endsWith(u8, section.summary(), "."));
        try testing.expect(std.mem.find(u8, section.body, name) != null);
        const verb = std.meta.stringToEnum(keywords.Verb, name) orelse continue;
        try testing.expectEqualStrings(name, section.title);
        const mark = "Shortest form: ";
        const from = (std.mem.find(u8, section.body, mark) orelse return error.TestUnexpectedResult) + mark.len;
        const short = section.body[from .. std.mem.findScalarPos(u8, section.body, from, '.') orelse return error.TestUnexpectedResult];
        try testing.expectEqual(verb, try keywords.match(keywords.Verb, short));
        if (short.len > 1) try testing.expectError(error.AmbiguousWord, keywords.match(keywords.Verb, short[0 .. short.len - 1]));
    }
    // No section is left over.
    for (all) |section| {
        if (section.kind() == .topic) continue;
        for (grammar.verbs()) |name| {
            if (std.mem.eql(u8, name, section.title)) break;
        } else return error.TestUnexpectedResult;
    }
}

test "reference: plain ASCII, so that a place on the screen is a byte" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const text = try reference.plainText(arena.allocator());
    for (text.text) |byte| try testing.expect(byte == '\r' or (byte >= ' ' and byte <= '~'));
    try testing.expect(std.mem.find(u8, text.text, "`") == null);
    try testing.expect(std.mem.startsWith(u8, text.text, "This text was written for Phosphor"));
}

test "man: a command, in full or shortened, and a topic" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const whole = try man.lookup(arena.allocator(), "adjust");
    try testing.expect(whole.found);
    try testing.expectEqualStrings("adjust", whole.lines[0]);
    try testing.expectEqualStrings("Changes one property of an object.", whole.lines[1]);
    try testing.expectEqualStrings("Shortest form: adj. Before scalar or vector, a single s is read as scale, as the oldest shows write it.", whole.lines[whole.lines.len - 1]);
    var syntax = false;
    for (whole.lines) |line| syntax = syntax or std.mem.eql(u8, line, "adjust NAME definition picture FILE");
    try testing.expect(syntax);
    for ([_][2][]const u8{ .{ "adj", "adjust" }, .{ "GOTO", "goto" }, .{ "g", "goto" }, .{ "help", "man" }, .{ "quit", "exit" }, .{ "ls", "ls" }, .{ "end", "end" }, .{ "time", "Times" }, .{ "QUALIFIERS", "Qualifiers" } }) |pair| {
        errdefer std.debug.print("{s}\n", .{pair[0]});
        const found = try man.lookup(arena.allocator(), pair[0]);
        try testing.expect(found.found);
        try testing.expectEqualStrings(pair[1], found.lines[0]);
        try testing.expect(found.lines.len > 3);
    }
}

test "man: an unknown name and one that is too short" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const unknown = try man.lookup(arena.allocator(), "xyzzy");
    try testing.expect(!unknown.found);
    try testing.expectEqual(1, unknown.lines.len);
    try testing.expectEqualStrings("there is no command or topic xyzzy; man alone lists them", unknown.lines[0]);
    const short = try man.lookup(arena.allocator(), "p");
    try testing.expect(!short.found);
    try testing.expectEqualStrings("`p` is too short; it could be `pause`, `play`, `pmoon`, `projector`, or `psun`", short.lines[0]);
}

test "man: alone, it lists every command and topic" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const list = try man.lookup(arena.allocator(), "");
    try testing.expect(list.found);
    const all = try reference.sections(arena.allocator());
    try testing.expectEqual(all.len + 4, list.lines.len);
    try testing.expectEqualStrings("Commands of the show language:", list.lines[0]);
    try testing.expectEqualStrings("  adjust        Changes one property of an object.", list.lines[1]);
    try testing.expect(std.mem.startsWith(u8, list.lines[list.lines.len - 1], "Type man NAME"));
    for (all) |section| {
        errdefer std.debug.print("{s}\n", .{section.title});
        const start = try std.mem.concat(arena.allocator(), u8, &.{ "  ", section.title, " " });
        for (list.lines) |line| {
            if (std.mem.startsWith(u8, line, start) and std.mem.endsWith(u8, line, section.summary())) break;
        } else return error.TestUnexpectedResult;
    }
}

test "man: typed only, with the commands as what can follow" {
    try testing.expectEqualStrings("goto", shell.parse("man goto").?.manual);
    try testing.expectEqualStrings("adj", shell.parse(" HELP  adj ").?.manual);
    try testing.expectEqualStrings("", shell.parse("help").?.manual);
    try testing.expectEqual(null, shell.parse("manual"));
    try testing.expectEqual(grammar.verbs().len, grammar.after(&.{"man"}).keywords.len);
    try testing.expectEqual(0, grammar.after(&.{ "help", "goto" }).keywords.len);
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    // A show file cannot have them.
    const flaws = try check.check(arena.allocator(), " man goto\n help\n end\n", null);
    try testing.expectEqual(2, flaws.len);
    for (flaws) |flaw| try testing.expect(flaw.refused);
}
