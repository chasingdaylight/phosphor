//! The pipelines: which shaders run on what, and how their output is
//! combined.
const std = @import("std");
const vk = @import("vk.zig");
const Gpu = @import("Gpu.zig");
const Texture = @import("Texture.zig");
const shared = @import("shared.zig");

const Pipelines = @This();

const code align(4) = @embedFile("shaders.spv").*;

layout: vk.PipelineLayout,
/// Spots, added up.
mark: vk.Pipeline,
enlarge: vk.Pipeline,
tone: vk.Pipeline,
picture: vk.Pipeline,
theater: vk.Pipeline,
block: vk.Pipeline,

const Kind = struct {
    vertex: [*:0]const u8 = "cover_vertex",
    fragment: [*:0]const u8,
    format: vk.Format = Texture.color_format,
    add: bool = false,
    /// Whether there is a depth buffer, and whether it is used.
    depth: enum { none, ignored, used } = .none,
    /// Bytes per instance; 0 if nothing is read from a buffer.
    stride: u32 = 0,
    attributes: []const vk.VertexInputAttributeDescription = &.{},
    strip: bool = false,
};

const mark_attributes = [_]vk.VertexInputAttributeDescription{
    .{ .location = 0, .format = vk.VK_FORMAT_R32G32B32A32_SFLOAT, .offset = @offsetOf(shared.Mark, "x0") },
    .{ .location = 1, .format = vk.VK_FORMAT_R32G32B32_SFLOAT, .offset = @offsetOf(shared.Mark, "sigma") },
};
const block_attributes = [_]vk.VertexInputAttributeDescription{
    .{ .location = 0, .format = vk.VK_FORMAT_R32G32B32A32_SFLOAT, .offset = @offsetOf(shared.Block, "center") },
    .{ .location = 1, .format = vk.VK_FORMAT_R32G32B32A32_SFLOAT, .offset = @offsetOf(shared.Block, "half") },
};

pub fn init(gpu: *Gpu) Gpu.Error!Pipelines {
    const d = &gpu.d;
    var module: vk.ShaderModule = .none;
    try Gpu.check(d.vkCreateShaderModule(gpu.device, &.{ .code_size = code.len, .p_code = @ptrCast(&code) }, null, &module));
    defer d.vkDestroyShaderModule(gpu.device, module, null);
    var all: Pipelines = undefined;
    const constants = [_]vk.PushConstantRange{.{ .stage_flags = push_stages, .size = shared.push_size }};
    try Gpu.check(d.vkCreatePipelineLayout(gpu.device, &.{
        .set_layout_count = 1,
        .p_set_layouts = &.{gpu.set_layout},
        .push_constant_range_count = 1,
        .p_push_constant_ranges = &constants,
    }, null, &all.layout));
    const energy = gpu.energy_format;
    all.mark = try make(gpu, module, all.layout, .{ .vertex = "mark_vertex", .fragment = "mark_fragment", .format = energy, .add = true, .stride = @sizeOf(shared.Mark), .attributes = &mark_attributes, .strip = true });
    all.enlarge = try make(gpu, module, all.layout, .{ .fragment = "enlarge_fragment", .format = energy });
    all.tone = try make(gpu, module, all.layout, .{ .fragment = "tone_fragment" });
    all.picture = try make(gpu, module, all.layout, .{ .fragment = "picture_fragment" });
    all.theater = try make(gpu, module, all.layout, .{ .fragment = "theater_fragment", .depth = .ignored });
    all.block = try make(gpu, module, all.layout, .{ .vertex = "block_vertex", .fragment = "block_fragment", .depth = .used, .stride = @sizeOf(shared.Block), .attributes = &block_attributes });
    return all;
}

pub fn deinit(all: *Pipelines, gpu: *Gpu) void {
    for ([_]vk.Pipeline{ all.mark, all.enlarge, all.tone, all.picture, all.theater, all.block }) |pipeline| {
        gpu.d.vkDestroyPipeline(gpu.device, pipeline, null);
    }
    gpu.d.vkDestroyPipelineLayout(gpu.device, all.layout, null);
}

const push_stages = vk.VK_SHADER_STAGE_VERTEX_BIT | vk.VK_SHADER_STAGE_FRAGMENT_BIT;

fn make(gpu: *Gpu, module: vk.ShaderModule, layout: vk.PipelineLayout, kind: Kind) Gpu.Error!vk.Pipeline {
    const stages = [_]vk.PipelineShaderStageCreateInfo{
        .{ .stage = vk.VK_SHADER_STAGE_VERTEX_BIT, .module = module, .p_name = kind.vertex },
        .{ .stage = vk.VK_SHADER_STAGE_FRAGMENT_BIT, .module = module, .p_name = kind.fragment },
    };
    const binding = [_]vk.VertexInputBindingDescription{.{ .stride = kind.stride, .input_rate = vk.VK_VERTEX_INPUT_RATE_INSTANCE }};
    const input: vk.PipelineVertexInputStateCreateInfo = .{
        .vertex_binding_description_count = @intFromBool(kind.stride > 0),
        .p_vertex_binding_descriptions = &binding,
        .vertex_attribute_description_count = @intCast(kind.attributes.len),
        .p_vertex_attribute_descriptions = kind.attributes.ptr,
    };
    const assembly: vk.PipelineInputAssemblyStateCreateInfo = .{
        .topology = if (kind.strip) vk.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP else vk.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
    };
    const viewport: vk.PipelineViewportStateCreateInfo = .{ .viewport_count = 1, .scissor_count = 1 };
    const raster: vk.PipelineRasterizationStateCreateInfo = .{
        .polygon_mode = vk.VK_POLYGON_MODE_FILL,
        .cull_mode = vk.VK_CULL_MODE_NONE,
        .line_width = 1,
    };
    const samples: vk.PipelineMultisampleStateCreateInfo = .{ .rasterization_samples = vk.VK_SAMPLE_COUNT_1_BIT };
    const depth: vk.PipelineDepthStencilStateCreateInfo = .{
        .depth_test_enable = @intFromBool(kind.depth == .used),
        .depth_write_enable = @intFromBool(kind.depth == .used),
        .depth_compare_op = vk.VK_COMPARE_OP_LESS,
    };
    const one = vk.VK_BLEND_FACTOR_ONE;
    const blend = [_]vk.PipelineColorBlendAttachmentState{.{
        .blend_enable = @intFromBool(kind.add),
        .src_color_blend_factor = one,
        .dst_color_blend_factor = one,
        .src_alpha_blend_factor = one,
        .dst_alpha_blend_factor = one,
        .color_write_mask = 0xf,
    }};
    const dynamic = [_]vk.DynamicState{ vk.VK_DYNAMIC_STATE_VIEWPORT, vk.VK_DYNAMIC_STATE_SCISSOR };
    const colors = [_]vk.Format{kind.format};
    const target: vk.PipelineRenderingCreateInfo = .{
        .color_attachment_count = 1,
        .p_color_attachment_formats = &colors,
        .depth_attachment_format = if (kind.depth == .none) vk.VK_FORMAT_UNDEFINED else Texture.depth_format,
    };
    const info = [_]vk.GraphicsPipelineCreateInfo{.{
        .p_next = &target,
        .stage_count = stages.len,
        .p_stages = &stages,
        .p_vertex_input_state = &input,
        .p_input_assembly_state = &assembly,
        .p_viewport_state = &viewport,
        .p_rasterization_state = &raster,
        .p_multisample_state = &samples,
        .p_depth_stencil_state = &depth,
        .p_color_blend_state = &.{ .attachment_count = 1, .p_attachments = &blend },
        .p_dynamic_state = &.{ .dynamic_state_count = dynamic.len, .p_dynamic_states = &dynamic },
        .layout = layout,
    }};
    var pipeline: vk.Pipeline = .none;
    try Gpu.check(gpu.d.vkCreateGraphicsPipelines(gpu.device, .none, 1, &info, null, (&pipeline)[0..1]));
    return pipeline;
}

/// Selects a pipeline and sets its constants and picture.
pub fn use(all: *const Pipelines, gpu: *Gpu, pipeline: vk.Pipeline, constants: anytype, picture: ?*const Texture) void {
    const d = &gpu.d;
    d.vkCmdBindPipeline(gpu.commands, vk.VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
    const bytes = std.mem.asBytes(constants);
    if (bytes.len > 0) d.vkCmdPushConstants(gpu.commands, all.layout, push_stages, 0, @intCast(bytes.len), bytes.ptr);
    if (picture) |texture| d.vkCmdBindDescriptorSets(gpu.commands, vk.VK_PIPELINE_BIND_POINT_GRAPHICS, all.layout, 0, 1, &.{texture.set}, 0, &.{});
}
