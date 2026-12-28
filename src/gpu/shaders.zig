//! All shaders, compiled to SPIR-V by the build. Entry points are named after
//! their files.
comptime {
    _ = @import("shaders/mark.zig");
    _ = @import("shaders/enlarge.zig");
    _ = @import("shaders/tone.zig");
    _ = @import("shaders/picture.zig");
    _ = @import("shaders/theater.zig");
    _ = @import("shaders/block.zig");
    _ = @import("shaders/carpet.zig");
    _ = @import("shaders/lens.zig");
    _ = @import("shaders/mouse.zig");
    _ = @import("shaders/projector_mark.zig");
    _ = @import("shaders/preview.zig");
}
