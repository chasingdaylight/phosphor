//! Gives the parts of a rendered Markdown page their look in a text control:
//! sizes, faces, colors, links, and the indent of list items.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const font_files = @import("win32/fonts.zig");
const theme = @import("theme.zig");
const render = @import("markdown/render.zig");
const RichEdit = @import("richedit.zig");

const code_face = std.unicode.utf8ToUtf16LeStringLiteral(font_files.mono);
/// Sizes of the headings, as multiples of the size of the text.
const title_size = 1.7;
const heading_size = 1.35;
const subheading_size = 1.12;
/// Where the text of a list item begins, in twentieths of a point, and how
/// much further in each deeper level is.
const item_indent = 260;

const TextStyle = struct {
    size: ?f64 = null,
    bold: bool = false,
    italic: bool = false,
    code: bool = false,
    color: ?u32 = null,
};

fn styleOf(style: render.Style) TextStyle {
    return switch (style) {
        .title => .{ .size = title_size, .bold = true, .color = theme.phosphor },
        .heading => .{ .size = heading_size, .bold = true, .color = theme.phosphor },
        .subheading => .{ .size = subheading_size, .bold = true, .color = theme.phosphor },
        .bold => .{ .bold = true },
        .code => .{ .code = true, .color = theme.syntax_number },
        .table => .{ .code = true },
        .picture => .{ .italic = true, .color = theme.faint },
    };
}

fn send(edit: *const RichEdit, id: u32, wparam: usize, lparam: isize) isize {
    return w.SendMessageW(edit.handle, id, wparam, lparam);
}

fn emptyFormat() w.CHARFORMAT2W {
    var format = std.mem.zeroes(w.CHARFORMAT2W);
    format.Base.cbSize = @sizeOf(w.CHARFORMAT2W);
    return format;
}

/// The text must be in the control already, in one color and size.
pub fn apply(edit: *const RichEdit, page: render.Page) void {
    // Nothing is drawn until all of it has its look.
    var count: i32 = 0;
    if (edit.document) |document| _ = document.Freeze(&count);
    defer if (edit.document) |document| {
        _ = document.Unfreeze(&count);
    };
    var default_format = emptyFormat();
    _ = send(edit, w.EM_GETCHARFORMAT, w.SCF_DEFAULT, @bitCast(@intFromPtr(&default_format)));
    const text_size: f64 = @floatFromInt(default_format.Base.yHeight);
    for (page.runs) |run| {
        const text_style = styleOf(run.style);
        var format = emptyFormat();
        format.Base.dwMask = .{ .BOLD = @intFromBool(text_style.bold), .ITALIC = @intFromBool(text_style.italic), .FACE = @intFromBool(text_style.code), .COLOR = @intFromBool(text_style.color != null), .SIZE = @intFromBool(text_style.size != null) };
        format.Base.dwEffects = .{ .BOLD = @intFromBool(text_style.bold), .ITALIC = @intFromBool(text_style.italic) };
        if (text_style.size) |size| format.Base.yHeight = @intFromFloat(@round(text_size * size));
        if (text_style.color) |rgb| format.Base.crTextColor = extra.colorOf(rgb);
        if (text_style.code) @memcpy(format.Base.szFaceName[0..code_face.len], code_face);
        edit.selectRange(run.span.start, run.span.end);
        _ = send(edit, w.EM_SETCHARFORMAT, w.SCF_SELECTION, @bitCast(@intFromPtr(&format)));
    }
    for (page.links) |link| edit.link(link.span.start, link.span.end);
    for (page.indents) |indent| {
        var format = std.mem.zeroes(w.PARAFORMAT2);
        format.Base.cbSize = @sizeOf(w.PARAFORMAT2);
        format.Base.dwMask = .{ .STARTINDENT = 1, .OFFSET = 1 };
        format.Base.dxStartIndent = item_indent * @as(i32, indent.depth);
        format.Base.dxOffset = item_indent;
        edit.selectRange(indent.span.start, indent.span.end);
        _ = send(edit, w.EM_SETPARAFORMAT, 0, @bitCast(@intFromPtr(&format)));
    }
    edit.selectRange(0, 0);
}
