const std = @import("std");
const testing = std.testing;
const help_pages = @import("../help_pages.zig");
const picture_file = @import("../picture_file.zig");
const picture_rtf = @import("../picture_rtf.zig");

test "picture: the kind and the size of a PNG or JPEG file" {
    const window = for (help_pages.pictures) |picture| {
        if (std.mem.eql(u8, picture.path, "docs/images/command-window.png")) break picture.bytes;
    } else return error.PictureNotEmbedded;
    try testing.expectEqual(picture_file.Info{ .kind = .png, .width = 669, .height = 280 }, try picture_file.read(window));
    try testing.expectError(error.TooShort, picture_file.read(window[0..20]));
    try testing.expectError(error.UnknownFormat, picture_file.read("<svg/>"));
    try testing.expectError(error.UnknownFormat, picture_file.read(""));
    // A start, an application segment of 4 bytes, and a frame of 3 by 2.
    const jpeg = "\xff\xd8\xff\xe0\x00\x04ab\xff\xc2\x00\x0b\x08\x00\x02\x00\x03";
    try testing.expectEqual(picture_file.Info{ .kind = .jpeg, .width = 3, .height = 2 }, try picture_file.read(jpeg));
    try testing.expectError(error.TooShort, picture_file.read(jpeg[0 .. jpeg.len - 1]));
    try testing.expectError(error.NoSize, picture_file.read("\xff\xd8\xff\xda\x00\x02"));
    try testing.expectError(error.NoSize, picture_file.read("\xff\xd8\xff\xc0\x00\x0b\x08\x00\x00\x00\x03"));
    try testing.expectError(error.UnknownFormat, picture_file.read("\xff\xd8ab\x00\x02"));
}

test "picture: it fits the width, keeps its proportions, and never grows" {
    try testing.expectEqual([2]u32{ 800, 430 }, picture_rtf.fit(.{ 1600, 860 }, 800, 96));
    try testing.expectEqual([2]u32{ 300, 200 }, picture_rtf.fit(.{ 300, 200 }, 800, 96));
    try testing.expectEqual([2]u32{ 1, 1 }, picture_rtf.fit(.{ 1000, 1 }, 0, 96));
    // No higher than the control takes: 32767 twips are 2184 pixels.
    try testing.expectEqual([2]u32{ 21, 2184 }, picture_rtf.fit(.{ 100, 10000 }, 800, 96));
}

test "picture: the RTF around the bytes of a file" {
    var buffer: picture_rtf.HeaderBuffer = undefined;
    const info: picture_file.Info = .{ .kind = .png, .width = 1600, .height = 860 };
    // At 144 pixels per inch, a pixel is 10 twips.
    try testing.expectEqualStrings("{\\rtf1{\\pict\\pngblip\\picw1600\\pich860\\picwgoal8000\\pichgoal4300\\bin12 ", picture_rtf.header(&buffer, info, 12, .{ 800, 430 }, 144));
    const max_info: picture_file.Info = .{ .kind = .jpeg, .width = std.math.maxInt(u32), .height = std.math.maxInt(u32) };
    const longest = picture_rtf.header(&buffer, max_info, std.math.maxInt(usize), .{ std.math.maxInt(u32), std.math.maxInt(u32) }, 1);
    try testing.expect(std.mem.startsWith(u8, longest, "{\\rtf1{\\pict\\jpegblip\\picw4294967295"));
}
