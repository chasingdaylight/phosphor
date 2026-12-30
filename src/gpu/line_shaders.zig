//! The shaders of `Lines.zig`, compiled to SPIR-V by the build. They are
//! apart from those in `shaders.zig`, so a program without lines does not
//! carry them, and since the Vulkan driver of AMD stops the program in
//! `vkCreateShaderModule`, the first time a new build runs, when they are
//! together.
comptime {
    _ = @import("shaders/line.zig");
}
