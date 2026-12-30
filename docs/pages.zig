//! The documentation as a Zig module: `build.zig` gives it to the program as
//! `docs`, so that the pages are embedded from where they are.

/// A page of this folder or a picture that one shows, by its path from here.
pub fn file(comptime path: []const u8) []const u8 {
    return @embedFile(path);
}
