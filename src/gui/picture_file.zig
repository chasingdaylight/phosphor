//! Reads the kind and the size of a PNG or JPEG file from its first bytes.
const std = @import("std");
const rstd = @import("rstd");

const png = rstd.rgl.codecs.png;

pub const Kind = enum { png, jpeg };

pub const Info = struct {
    kind: Kind,
    /// In pixels.
    width: u32,
    height: u32,
};

pub const Error = error{ UnknownFormat, TooShort, NoSize };

const jpeg_start = "\xff\xd8";
/// Where the size is in a PNG file: after the signature and the length and
/// name of the first chunk, which must be the header.
const png_size_at = png.signature.len + 8;

pub fn read(bytes: []const u8) Error!Info {
    if (std.mem.startsWith(u8, bytes, &png.signature)) {
        if (bytes.len < png_size_at + 8) return error.TooShort;
        if (!std.mem.eql(u8, bytes[png.signature.len + 4 ..][0..4], "IHDR")) return error.UnknownFormat;
        return sized(.png, std.mem.readInt(u32, bytes[png_size_at..][0..4], .big), std.mem.readInt(u32, bytes[png_size_at + 4 ..][0..4], .big));
    }
    if (std.mem.startsWith(u8, bytes, jpeg_start)) return readJpeg(bytes);
    return error.UnknownFormat;
}

fn sized(kind: Kind, width: u32, height: u32) Error!Info {
    if (width == 0 or height == 0) return error.NoSize;
    return .{ .kind = kind, .width = width, .height = height };
}

/// Walks the segments up to the one that begins a frame.
fn readJpeg(bytes: []const u8) Error!Info {
    var at: usize = jpeg_start.len;
    while (true) {
        if (at + 4 > bytes.len) return error.TooShort;
        if (bytes[at] != 0xff) return error.UnknownFormat;
        const marker = bytes[at + 1];
        // Fill bytes, and markers that stand alone.
        if (marker == 0xff) {
            at += 1;
            continue;
        }
        if (marker == 0x01 or (marker >= 0xd0 and marker <= 0xd8)) {
            at += 2;
            continue;
        }
        const length = std.mem.readInt(u16, bytes[at + 2 ..][0..2], .big);
        const frame = switch (marker) {
            0xc0...0xc3, 0xc5...0xc7, 0xc9...0xcb, 0xcd...0xcf => true,
            else => false,
        };
        if (frame) {
            if (at + 9 > bytes.len) return error.TooShort;
            return sized(.jpeg, std.mem.readInt(u16, bytes[at + 7 ..][0..2], .big), std.mem.readInt(u16, bytes[at + 5 ..][0..2], .big));
        }
        // The end of the picture, or the start of its data, without a frame.
        if (marker == 0xd9 or marker == 0xda or length < 2) return error.NoSize;
        at += 2 + length;
    }
}
