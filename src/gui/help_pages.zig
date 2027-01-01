//! The pages of the help window: those that the index of the documentation
//! lists, from the module `docs` that `build.zig` makes of `docs/`, with the
//! language reference; where a link in one of them leads; and the pictures
//! that they show.
const std = @import("std");
const path_of = std.Io.Dir.path;
const web_pages = @import("../constants/web_pages.zig");
const doc_pictures = @import("../constants/doc_pictures.zig");
const documentation = @import("docs");
const render = @import("markdown/render.zig");

pub const Page = struct {
    /// From the top of the repository, as links between the pages count.
    path: []const u8,
    markdown: []const u8,

    /// The words of its first heading.
    pub fn title(page: Page) []const u8 {
        var lines = std.mem.tokenizeAny(u8, page.markdown, "\r\n");
        while (lines.next()) |line| if (std.mem.startsWith(u8, line, "# ")) return std.mem.trim(u8, line[2..], " ");
        return page.path;
    }
};

const docs_folder = "docs/";
const index_path = docs_folder ++ "readme.md";
const reference_path = "src/data/reference.md";

/// The index page, where Help begins, and every page that it links to, in
/// its order: a row there is all that a new page needs.
pub const all = found: {
    @setEvalBranchQuota(200_000);
    var list: []const Page = &.{pageAt(index_path)};
    var remaining = list[0].markdown;
    next: while (std.mem.cut(u8, remaining, "](")) |link| {
        _, remaining = link;
        const link_target = (std.mem.cutScalar(u8, remaining, ')') orelse break)[0];
        const target = (std.mem.cutScalar(u8, link_target, '#') orelse .{ link_target, "" })[0];
        if (!std.mem.endsWith(u8, target, ".md") or std.mem.find(u8, target, "://") != null) continue;
        const path = normalizePath(docs_folder ++ target);
        for (list) |known| if (std.mem.eql(u8, known.path, path)) continue :next;
        list = list ++ [_]Page{pageAt(path)};
    }
    break :found list[0..list.len].*;
};

pub const start = 0;
pub const reference = indexOf(reference_path);

/// Where a page is in `all`; the index page must link to it.
fn indexOf(comptime path: []const u8) usize {
    for (all, 0..) |page, index| {
        if (std.mem.eql(u8, page.path, path)) return index;
    }
    @compileError(index_path ++ " does not link to " ++ path);
}

/// A path without its `.` and `..` steps.
fn normalizePath(comptime path: []const u8) []const u8 {
    var normalized: []const u8 = "";
    var parts = std.mem.splitScalar(u8, path, '/');
    while (parts.next()) |part| {
        if (std.mem.eql(u8, part, "..")) {
            normalized = normalized[0 .. std.mem.findScalarLast(u8, normalized, '/') orelse 0];
        } else if (part.len > 0 and !std.mem.eql(u8, part, ".")) {
            normalized = if (normalized.len == 0) part else normalized ++ "/" ++ part;
        }
    }
    return normalized;
}

/// The page at a path from the top of the repository.
fn pageAt(comptime path: []const u8) Page {
    if (std.mem.eql(u8, path, reference_path)) return .{ .path = path, .markdown = @import("../console/reference.zig").markdown };
    if (!std.mem.startsWith(u8, path, docs_folder)) @compileError(index_path ++ " links to " ++ path ++ ", which is not in " ++ docs_folder);
    return .{ .path = path, .markdown = documentation.file(path[docs_folder.len..]) };
}

pub const Picture = struct {
    /// From the top of the repository, like the path of a page.
    path: []const u8,
    bytes: []const u8,
};

/// Every picture that a page of `docs/` names, found in its text and
/// embedded; a file that is missing stops the build.
pub const pictures = found: {
    @setEvalBranchQuota(4_000_000);
    var list: []const Picture = &.{};
    for (all) |page| {
        const folder = (path_of.dirnamePosix(page.path) orelse continue) ++ "/";
        var remaining = page.markdown;
        next: while (std.mem.cut(u8, remaining, "![")) |image| {
            _, remaining = image;
            const alt_text, const after = std.mem.cut(u8, remaining, "](") orelse break;
            if (std.mem.findScalar(u8, alt_text, '\n') != null) continue;
            const target = (std.mem.cutScalar(u8, after, ')') orelse break)[0];
            if (!render.showsPicture(target) or std.mem.find(u8, target, "://") != null) continue;
            const path = normalizePath(folder ++ target);
            if (!std.mem.startsWith(u8, path, docs_folder)) continue;
            for (list) |known| if (std.mem.eql(u8, known.path, path)) continue :next;
            list = list ++ [_]Picture{.{ .path = path, .bytes = if (isMade(path)) @embedFile(doc_pictures.import_prefix ++ path[doc_pictures.folder.len..]) else documentation.file(path[docs_folder.len..]) }};
        }
    }
    break :found list;
};

/// Whether the program makes the picture at this path itself. It then has
/// the one that `build.zig` gives it, not the checked-in copy.
fn isMade(comptime path: []const u8) bool {
    if (!std.mem.startsWith(u8, path, doc_pictures.folder)) return false;
    const file = path[doc_pictures.folder.len..];
    const name = file[0 .. std.mem.findScalarLast(u8, file, '.') orelse return false];
    for (doc_pictures.names) |made| if (std.mem.eql(u8, made, name)) return true;
    return false;
}

pub const Target = union(enum) {
    /// One of the pages, and the heading in it that the link names.
    page: struct { index: usize, anchor: ?[]const u8 },
    /// Another file of Phosphor, by its path from the top of the repository.
    file: []const u8,
    /// A web page.
    address: []const u8,
};

/// Where a link written in page `from` leads.
pub fn resolve(arena: std.mem.Allocator, from: usize, target: []const u8) error{OutOfMemory}!Target {
    // The program has this page in it, and opens its own.
    if (std.mem.eql(u8, target, web_pages.constellations_download)) return .{ .file = web_pages.constellations };
    if (std.mem.find(u8, target, "://") != null) return .{ .address = target };
    const file, const name = std.mem.cutScalar(u8, target, '#') orelse .{ target, "" };
    const heading: ?[]const u8 = if (name.len > 0) name else null;
    if (file.len == 0) return .{ .page = .{ .index = from, .anchor = heading } };
    const folder = path_of.dirnamePosix(all[from].path) orelse "";
    const path = try path_of.resolveAllocPosix(arena, &.{ folder, file });
    for (all, 0..) |page, index| {
        if (std.mem.eql(u8, page.path, path)) return .{ .page = .{ .index = index, .anchor = heading } };
    }
    return .{ .file = path };
}

/// Pictures that take the place of those in `pictures`. The program that
/// makes the pictures of the documentation still has the earlier ones.
pub var replacement_pictures: []const Picture = &.{};

/// The file of a picture that page `from` names, if it is one of `pictures`.
pub fn pictureOf(arena: std.mem.Allocator, from: usize, target: []const u8) error{OutOfMemory}!?[]const u8 {
    switch (try resolve(arena, from, target)) {
        .file => |path| for ([_][]const Picture{ replacement_pictures, pictures }) |list| for (list) |picture| {
            if (std.mem.eql(u8, picture.path, path)) return picture.bytes;
        },
        .page, .address => {},
    }
    return null;
}

/// The web page of a file of Phosphor.
pub fn addressOf(arena: std.mem.Allocator, path: []const u8) error{OutOfMemory}![]const u8 {
    return std.mem.concat(arena, u8, &.{ web_pages.files, path });
}
