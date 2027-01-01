//! Lines in space on the GPU, each as wide in pixels as it says, with round
//! ends and soft edges. Its shaders and its pipeline are apart from the
//! others, so only a program that draws lines has them and waits for them.
const std = @import("std");
const vk = @import("vulkan");
const Buffer = @import("Buffer.zig");
const Gpu = @import("Gpu.zig");
const Pipelines = @import("Pipelines.zig");
const pass = @import("pass.zig");
const shared = @import("shared.zig");

const Lines = @This();

const code align(4) = @embedFile("line_shaders.spv").*;

pub const Line = shared.Line;

/// Some of the lines, seen by one camera in one part of the picture.
pub const View = struct {
    area: pass.Area,
    /// As `LineCamera.push` makes it for the size of the area.
    push: shared.LinePush,
    /// The first line, and how many.
    first: u32,
    count: u32,
};

const attributes = [_]vk.VertexInputAttributeDescription{
    .{ .location = 0, .binding = 0, .format = .r32g32b32a32_sfloat, .offset = @offsetOf(Line, "from") },
    .{ .location = 1, .binding = 0, .format = .r32g32b32a32_sfloat, .offset = @offsetOf(Line, "to") },
    .{ .location = 2, .binding = 0, .format = .r32g32b32a32_sfloat, .offset = @offsetOf(Line, "color") },
};

layout: vk.PipelineLayout,
pipeline: vk.Pipeline,
buffer: Buffer = .{ .use = .vertices },

/// For pictures of `Texture.color_format`, without a depth buffer.
pub fn init(gpu: *Gpu) Gpu.Error!Lines {
    const d = &gpu.d;
    const module = try Gpu.check(d.createShaderModule(gpu.device, &.{ .code_size = code.len, .p_code = @ptrCast(&code) }, null));
    defer d.destroyShaderModule(gpu.device, module, null);
    const constants = [_]vk.PushConstantRange{.{ .stage_flags = Pipelines.push_stages, .offset = 0, .size = @sizeOf(shared.LinePush) }};
    const layout = try Gpu.check(d.createPipelineLayout(gpu.device, &.{ .push_constant_range_count = 1, .p_push_constant_ranges = &constants }, null));
    errdefer d.destroyPipelineLayout(gpu.device, layout, null);
    const pipeline = try Pipelines.make(gpu, module, layout, .{
        .vertex = "line_vertex",
        .fragment = "line_fragment",
        .blend = .cover,
        .stride = @sizeOf(Line),
        .attributes = &attributes,
        .strip = true,
    });
    return .{ .layout = layout, .pipeline = pipeline };
}

pub fn deinit(lines: *Lines, gpu: *Gpu) void {
    lines.buffer.deinit(gpu);
    gpu.d.destroyPipeline(gpu.device, lines.pipeline, null);
    gpu.d.destroyPipelineLayout(gpu.device, lines.layout, null);
}

/// Copies the lines that the next picture shows. The last picture must be
/// done: see `Gpu.wait`.
pub fn set(lines: *Lines, gpu: *Gpu, all: []const Line) Gpu.Error!void {
    try lines.buffer.reserve(gpu, all.len * @sizeOf(Line));
    @memcpy(lines.buffer.items(Line)[0..all.len], all);
}

/// Records the drawing of the lines over what the picture has, between
/// `pass.begin` and `pass.end`. Leaves the pass limited to the last area.
pub fn draw(lines: *const Lines, gpu: *Gpu, views: []const View) void {
    const d = &gpu.d;
    d.cmdBindPipeline(gpu.commands, .graphics, lines.pipeline);
    d.cmdBindVertexBuffers(gpu.commands, 0, &.{lines.buffer.handle}, &.{0});
    for (views) |view| {
        if (view.count == 0 or view.area.width == 0 or view.area.height == 0) continue;
        pass.setArea(gpu, view.area);
        d.cmdPushConstants(gpu.commands, lines.layout, Pipelines.push_stages, 0, @sizeOf(shared.LinePush), @ptrCast(&view.push));
        d.cmdDraw(gpu.commands, 4, view.count, 0, view.first);
    }
}
