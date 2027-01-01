//! Turns the blocks of a Markdown page into the text of a window and the
//! places in it that have their own look or lead somewhere.
const std = @import("std");
const notes = @import("../notes.zig");
const anchor = @import("anchor.zig");
const parser = @import("parse.zig");
const spans = @import("spans.zig");
const table = @import("table.zig");

const Span = notes.Span;

pub const Style = enum {
    /// The headings of the first, second, and further levels.
    title,
    heading,
    subheading,
    bold,
    /// Monospaced.
    code,
    /// Monospaced too, so that the columns line up.
    table,
    /// The line that stands for an image, or the words below one.
    picture,
};

pub const Run = struct { span: Span, style: Style };

pub const Link = struct {
    span: Span,
    /// As written: an address, a file, or `#heading`.
    target: []const u8,
};

pub const Heading = struct {
    span: Span,
    level: u8,
    /// Without marks.
    text: []const u8,
    /// What a link calls it.
    anchor: []const u8,
};

/// A list item: its lines after the first begin below its text.
pub const Indent = struct { span: Span, depth: u8 };

/// An image that is a paragraph of its own, in a file that `showsPicture`
/// accepts.
pub const Picture = struct {
    /// The one character that holds its place, for the window to replace.
    at: usize,
    /// The file, as written.
    target: []const u8,
    /// Its words, on the line below; empty if it has none.
    caption: Span,
};

pub const Page = struct {
    /// Lines end in a CR. Places are in UTF-16 units, as the window counts.
    text: []const u8,
    runs: []const Run,
    links: []const Link,
    headings: []const Heading,
    indents: []const Indent,
    pictures: []const Picture,

    /// The heading that a link means by `name`.
    pub fn find(page: Page, name: []const u8) ?Heading {
        for (page.headings) |heading| if (std.ascii.eqlIgnoreCase(heading.anchor, name)) return heading;
        return null;
    }
};

const bullet = "\u{2022}";
/// The character that stands for an object in a text.
pub const picture_mark = "\u{fffc}";
const picture_kinds = [_][]const u8{ ".png", ".jpg", ".jpeg", ".svg" };

/// Whether a window can show the image in this file, or only its words.
pub fn showsPicture(target: []const u8) bool {
    for (picture_kinds) |kind| if (std.ascii.endsWithIgnoreCase(target, kind)) return true;
    return false;
}

const Builder = struct {
    arena: std.mem.Allocator,
    output: notes.TextBuilder = .{},
    runs: std.ArrayList(Run) = .empty,
    links: std.ArrayList(Link) = .empty,
    headings: std.ArrayList(Heading) = .empty,
    indents: std.ArrayList(Indent) = .empty,
    pictures: std.ArrayList(Picture) = .empty,

    fn add(builder: *Builder, text: []const u8) error{OutOfMemory}!Span {
        return builder.output.addSpan(builder.arena, text);
    }

    fn styled(builder: *Builder, text: []const u8, style: Style) error{OutOfMemory}!Span {
        const span = try builder.add(text);
        try builder.runs.append(builder.arena, .{ .span = span, .style = style });
        return span;
    }

    /// A line of text with its marks carried out. Returns where it is.
    fn line(builder: *Builder, source: []const u8) error{OutOfMemory}!Span {
        return builder.lineOf(try spans.parse(builder.arena, source));
    }

    fn lineOf(builder: *Builder, parts: []const spans.Span) error{OutOfMemory}!Span {
        const start = builder.output.units;
        for (parts) |part| {
            const span = if (part.image)
                try builder.styled(try builder.arena.print("[Picture: {s}]", .{part.text}), .picture)
            else
                try builder.add(part.text);
            if (part.bold) try builder.runs.append(builder.arena, .{ .span = span, .style = .bold });
            if (part.code) try builder.runs.append(builder.arena, .{ .span = span, .style = .code });
            if (part.image) continue;
            if (part.target) |target| try builder.links.append(builder.arena, .{ .span = span, .target = target });
        }
        return .{ .start = start, .end = builder.output.units };
    }

    /// A paragraph: an image alone gets a place of its own above its words.
    fn paragraph(builder: *Builder, source: []const u8) error{OutOfMemory}!void {
        const parts = try spans.parse(builder.arena, source);
        if (parts.len != 1 or !parts[0].image or !showsPicture(parts[0].target.?)) {
            _ = try builder.lineOf(parts);
            return;
        }
        const mark = try builder.add(picture_mark);
        if (parts[0].text.len > 0) _ = try builder.add("\r");
        const caption = try builder.styled(parts[0].text, .picture);
        try builder.pictures.append(builder.arena, .{ .at = mark.start, .target = parts[0].target.?, .caption = caption });
    }

    fn block(builder: *Builder, it: parser.Block, table_width: usize) error{OutOfMemory}!void {
        const arena = builder.arena;
        switch (it) {
            .heading => |head| {
                const span = try builder.line(head.text);
                const text = try spans.plain(arena, head.text);
                try builder.runs.append(arena, .{ .span = span, .style = switch (head.level) {
                    0, 1 => .title,
                    2 => .heading,
                    else => .subheading,
                } });
                try builder.headings.append(arena, .{ .span = span, .level = head.level, .text = text, .anchor = try anchor.of(arena, text) });
            },
            .paragraph => |text| try builder.paragraph(text),
            .item => |item| {
                const start = builder.output.units;
                _ = try builder.add(item.number orelse bullet);
                _ = try builder.add("\t");
                _ = try builder.line(item.text);
                try builder.indents.append(arena, .{ .span = .{ .start = start, .end = builder.output.units }, .depth = item.depth });
            },
            .code => |lines| _ = try builder.styled(try std.mem.join(arena, "\r", lines), .code),
            .table => |rows| {
                // The links of the cells, by where their words are in memory.
                var linked: std.ArrayList(spans.Span) = .empty;
                const plain_rows = try arena.alloc([]const []const u8, rows.len);
                for (plain_rows, rows) |*row, cells| {
                    const plain_cells = try arena.alloc([]const u8, cells.len);
                    for (plain_cells, cells) |*cell, source| {
                        var text: std.ArrayList(u8) = .empty;
                        const parts = try spans.parse(arena, source);
                        for (parts) |part| try text.appendSlice(arena, part.text);
                        var at: usize = 0;
                        for (parts) |part| {
                            if (part.target) |target| try linked.append(arena, .{ .text = text.items[at..][0..part.text.len], .target = target });
                            at += part.text.len;
                        }
                        cell.* = text.items;
                    }
                    row.* = plain_cells;
                }
                const start = builder.output.units;
                for (try table.lines(arena, plain_rows, table_width), 0..) |pieces, number| {
                    if (number > 0) _ = try builder.add("\r");
                    for (pieces) |piece| {
                        try builder.output.text.appendNTimes(arena, ' ', piece.blanks);
                        builder.output.units += piece.blanks;
                        const span = try builder.add(piece.text);
                        for (linked.items) |link| if (overlap(piece.text, link.text)) |both| {
                            const link_start = span.start + unitsOf(piece.text[0 .. @intFromPtr(both.ptr) - @intFromPtr(piece.text.ptr)]);
                            try builder.links.append(arena, .{ .span = .{ .start = link_start, .end = link_start + unitsOf(both) }, .target = link.target.? });
                        };
                    }
                }
                try builder.runs.append(arena, .{ .span = .{ .start = start, .end = builder.output.units }, .style = .table });
            },
        }
    }
};

fn unitsOf(text: []const u8) usize {
    return std.unicode.calcUtf16LeLen(text) catch text.len;
}

/// The part that two slices of one text share.
fn overlap(a: []const u8, b: []const u8) ?[]const u8 {
    const start = @max(@intFromPtr(a.ptr), @intFromPtr(b.ptr));
    const end = @min(@intFromPtr(a.ptr) + a.len, @intFromPtr(b.ptr) + b.len);
    return if (start < end) @as([*]const u8, @ptrFromInt(start))[0 .. end - start] else null;
}

/// `table_width` is the most characters across for a table.
pub fn render(arena: std.mem.Allocator, markdown: []const u8, table_width: usize) error{OutOfMemory}!Page {
    var builder: Builder = .{ .arena = arena };
    var previous: ?parser.Block = null;
    for (try parser.parse(arena, markdown)) |it| {
        if (previous) |last| {
            // The items of a list stand close together.
            _ = try builder.add(if (last == .item and it == .item) "\r" else "\r\r");
        }
        try builder.block(it, table_width);
        previous = it;
    }
    return .{
        .text = builder.output.text.items,
        .runs = builder.runs.items,
        .links = builder.links.items,
        .headings = builder.headings.items,
        .indents = builder.indents.items,
        .pictures = builder.pictures.items,
    };
}
