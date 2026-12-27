//! The Digistar's own show files that shows play, as far as what they did
//! is known.
const std = @import("std");

const System = struct { path: []const u8, text: []const u8 };

const all = [_]System{.{ .path = "/digistar/bin/reset", .text = reset }};

/// Prepares the Milky Way and the deep sky objects. It neither resets nor
/// draws; the files that play it do.
const reset =
    \\declare global milkyway
    \\declare global m31
    \\declare global m42
    \\declare global m44
    \\declare global m44_1
    \\declare global m44_2
    \\declare global m44_3
    \\declare global doublecluster
    \\adjust milkyway brightness 65
    \\adjust milkyway focus 0
    \\adjust m31 brightness 100
    \\adjust m31 focus 2
    \\adjust m42 brightness 90
    \\adjust m42 focus 2
    \\adjust m44 membership none
    \\adjust m44_1 definition picture /digistar/data/buttons/m44
    \\adjust m44_2 definition picture /digistar/data/buttons/m44
    \\adjust m44_3 definition picture /digistar/data/buttons/m44
    \\adjust m44_1 focus 0
    \\adjust m44_2 brightness 90
    \\adjust m44_2 focus 1
    \\adjust m44_3 focus 3
    \\adjust m44 membership add m44_1
    \\adjust m44 membership add m44_2
    \\adjust m44 membership add m44_3
    \\adjust doublecluster definition picture /digistar/data/buttons/ngc869-884
    \\adjust doublecluster focus 2
    \\adjust doublecluster brightness 40
;

/// The text of a show file by its path, with or without the extension.
pub fn find(path: []const u8) ?[]const u8 {
    const name = if (std.ascii.endsWithIgnoreCase(path, ".sfa")) path[0 .. path.len - ".sfa".len] else path;
    for (all) |system| if (std.ascii.eqlIgnoreCase(system.path, name)) return system.text;
    return null;
}
