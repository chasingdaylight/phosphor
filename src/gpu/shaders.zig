//! All shaders, compiled to SPIR-V by the build. Every entry point is
//! named after its file.
comptime {
    _ = @import("shaders/mark.zig");
    _ = @import("shaders/enlarge.zig");
    _ = @import("shaders/tone.zig");
    _ = @import("shaders/picture.zig");
    _ = @import("shaders/theater.zig");
    _ = @import("shaders/block.zig");
}
