//! The keywords of a model's text (`.vla`), for `../model/vla.zig`.

pub const Key = enum { intensity, parametric, content, filetype, depth_cue, default_draw, coordsys, author, site, library_id, comment };

/// Keyword fragments in the order in which they are tested.
pub const keys = [_]struct { []const u8, Key }{
    .{ "int", .intensity }, .{ "para", .parametric }, .{ "cont", .content },
    .{ "type", .filetype }, .{ "depth", .depth_cue }, .{ "default", .default_draw },
    .{ "coo", .coordsys },  .{ "aut", .author },      .{ "site", .site },
    .{ "id", .library_id }, .{ "com", .comment },
};
