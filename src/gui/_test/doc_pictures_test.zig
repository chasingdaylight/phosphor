const std = @import("std");
const testing = std.testing;
const source_root = @import("test_options").source_root;
const help_pages = @import("../help_pages.zig");
const doc_pictures_constants = @import("../../constants/doc_pictures.zig");
const file_ending = @import("../doc_pictures/file_ending.zig");

const readme = "readme.md";
const picture_endings = [_][]const u8{ ".png", ".svg" };
const max_file_size = 1 << 20;

fn among(names: []const []const u8, name: []const u8) bool {
    for (names) |known| if (std.mem.eql(u8, known, name)) return true;
    return false;
}

/// The name of a picture file without its ending; null for another file.
fn nameOf(file: []const u8) ?[]const u8 {
    for (picture_endings) |kind| {
        if (std.mem.endsWith(u8, file, kind)) return file[0 .. file.len - kind.len];
    }
    return null;
}

/// Whether a file of the folder is what the build step makes: one of its
/// pictures, with the ending of that picture. Sets the flag of it.
fn isBuildPicture(flags: *[doc_pictures_constants.names.len]bool, file: []const u8, name: []const u8) bool {
    return std.mem.endsWith(u8, file, file_ending.of(name)) and markPicture(flags, name);
}

/// Sets the flag of a picture of the build step; false if it is none.
fn markPicture(flags: *[doc_pictures_constants.names.len]bool, name: []const u8) bool {
    for (doc_pictures_constants.names, flags) |known, *flag| {
        if (!std.mem.eql(u8, known, name)) continue;
        flag.* = true;
        return true;
    }
    return false;
}

/// Marks in `used` each picture of the build step that the text shows, and
/// fails for a picture file of the folder that nothing makes.
fn check(text: []const u8, folder: []const u8, page: []const u8, used: *[doc_pictures_constants.names.len]bool) !void {
    var rest = text;
    while (std.mem.cut(u8, rest, folder)) |found| {
        _, rest = found;
        const end = std.mem.findAny(u8, rest, ") \"\r\n") orelse rest.len;
        const file = rest[0..end];
        if (std.mem.findScalar(u8, file, '/') != null) continue;
        const name = nameOf(file) orelse continue;
        if (among(&doc_pictures_constants.made_elsewhere, name)) continue;
        if (!isBuildPicture(used, file, name)) {
            std.debug.print("{s} shows {s}{s}, which constants/doc_pictures.zig does not name\n", .{ page, folder, file });
            return error.TestUnexpectedResult;
        }
    }
}

test "doc pictures: every picture of a page has a maker, and every one made is shown" {
    var used: [doc_pictures_constants.names.len]bool = @splat(false);
    for (help_pages.all) |page| {
        if (!std.mem.startsWith(u8, page.path, "docs/")) continue;
        try check(page.markdown, "images/", page.path, &used);
    }
    var root = try std.Io.Dir.cwd().openDir(testing.io, source_root, .{});
    defer root.close(testing.io);
    const front = try root.readFileAlloc(testing.io, readme, testing.allocator, .limited(max_file_size));
    defer testing.allocator.free(front);
    try check(front, doc_pictures_constants.folder, readme, &used);
    for (doc_pictures_constants.names, used) |name, shown| {
        if (shown) continue;
        std.debug.print("no page shows {s}{s}{s}\n", .{ doc_pictures_constants.folder, name, file_ending.of(name) });
        return error.TestUnexpectedResult;
    }
}

test "doc pictures: the folder has every picture, and no other" {
    var root = try std.Io.Dir.cwd().openDir(testing.io, source_root, .{});
    defer root.close(testing.io);
    var folder = try root.openDir(testing.io, doc_pictures_constants.folder, .{ .iterate = true });
    defer folder.close(testing.io);
    var found: [doc_pictures_constants.names.len]bool = @splat(false);
    var files = folder.iterate();
    while (try files.next(testing.io)) |entry| {
        if (entry.kind != .file) continue;
        const name = nameOf(entry.name) orelse continue;
        if (among(&doc_pictures_constants.made_elsewhere, name)) continue;
        if (!isBuildPicture(&found, entry.name, name)) {
            std.debug.print("{s}{s} is made by nothing; delete it, or name it in constants/doc_pictures.zig\n", .{ doc_pictures_constants.folder, entry.name });
            return error.TestUnexpectedResult;
        }
    }
    for (doc_pictures_constants.names, found) |name, there| {
        if (there) continue;
        std.debug.print("{s}{s}{s} is missing; run: zig build\n", .{ doc_pictures_constants.folder, name, file_ending.of(name) });
        return error.TestUnexpectedResult;
    }
}

test "doc pictures: no name comes twice, and the help window is made last" {
    for (doc_pictures_constants.names, 0..) |name, index| {
        try testing.expect(!among(doc_pictures_constants.names[0..index], name));
        try testing.expect(!among(&doc_pictures_constants.made_elsewhere, name));
    }
    // It shows the others.
    try testing.expectEqualStrings("help", doc_pictures_constants.names[doc_pictures_constants.names.len - 1]);
}
