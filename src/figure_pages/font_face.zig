//! The font of the pages, inside them, so that they look the same without a
//! network and on a computer that has no Arimo.
const std = @import("std");

/// Arimo with all its weights, unchanged, from `arimo.tar.gz` of the release
/// `v0.1.1` of <https://github.com/chasingdaylight/fonts>; see
/// `../data/licenses.md`.
const file = @embedFile("arimo.woff2");

const head =
    \\/* Arimo: Copyright 2026 The Arimo Project Authors (https://github.com/googlefonts/Arimo),
    \\   SIL Open Font License 1.1, https://openfontlicense.org */
    \\@font-face {
    \\  font-family: Arimo;
    \\  font-weight: 400 700;
    \\  src: url(data:font/woff2;base64,
;
const tail = ") format(\"woff2\");\n}\n";

/// The style rule that defines the font, to go before the other rules.
pub fn rule(arena: std.mem.Allocator) error{OutOfMemory}![]const u8 {
    const encoder = std.base64.standard.Encoder;
    const text = try arena.alloc(u8, head.len + encoder.calcSize(file.len) + tail.len);
    @memcpy(text[0..head.len], head);
    const encoded = encoder.encode(text[head.len..][0..encoder.calcSize(file.len)], file);
    @memcpy(text[head.len + encoded.len ..], tail);
    return text;
}
