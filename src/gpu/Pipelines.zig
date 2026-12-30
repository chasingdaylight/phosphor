//! The pipelines: which shaders run on what, and how their output is
//! combined.
const std = @import("std");
const vk = @import("vulkan");
const Gpu = @import("Gpu.zig");
const Texture = @import("Texture.zig");
const shared = @import("shared.zig");

const Pipelines = @This();

const code align(4) = @embedFile("shaders.spv").*;

pub const Name = enum {
    /// Spots, added up.
    mark,
    enlarge,
    tone,
    picture,
    theater,
    block,
    carpet,
    lens,
    mouse,
    projector_mark,
    /// The round monitor on the desk of the operator.
    preview,
};

layout: vk.PipelineLayout,
all: std.EnumArray(Name, vk.Pipeline),

pub const Kind = struct {
    vertex: [*:0]const u8 = "cover_vertex",
    fragment: [*:0]const u8,
    format: vk.Format = Texture.color_format,
    /// How it is combined with what is there: replaces it, adds to it, or covers
    /// it by its alpha.
    blend: enum { none, add, cover } = .none,
    /// Whether there is a depth buffer, and whether it is used.
    depth: enum { none, ignored, used } = .none,
    /// Bytes per instance; 0 if nothing is read from a buffer.
    stride: u32 = 0,
    attributes: []const vk.VertexInputAttributeDescription = &.{},
    strip: bool = false,

    fn with(kind: Kind, fragment: [*:0]const u8, blend: @FieldType(Kind, "blend")) Kind {
        var other = kind;
        other.fragment = fragment;
        other.blend = blend;
        return other;
    }
};

const mark_attributes = [_]vk.VertexInputAttributeDescription{
    .{ .location = 0, .binding = 0, .format = .r32g32b32a32_sfloat, .offset = @offsetOf(shared.Mark, "x0") },
    .{ .location = 1, .binding = 0, .format = .r32g32b32_sfloat, .offset = @offsetOf(shared.Mark, "sigma") },
};
const block_attributes = [_]vk.VertexInputAttributeDescription{
    .{ .location = 0, .binding = 0, .format = .r32g32b32a32_sfloat, .offset = @offsetOf(shared.Block, "center") },
    .{ .location = 1, .binding = 0, .format = .r32g32b32a32_sfloat, .offset = @offsetOf(shared.Block, "half") },
    .{ .location = 2, .binding = 0, .format = .r32g32b32a32_sfloat, .offset = @offsetOf(shared.Block, "tint") },
};

fn kindOf(name: Name, energy: vk.Format) Kind {
    const block: Kind = .{ .vertex = "block_vertex", .fragment = "block_fragment", .depth = .used, .stride = @sizeOf(shared.Block), .attributes = &block_attributes };
    return switch (name) {
        .mark => .{ .vertex = "mark_vertex", .fragment = "mark_fragment", .format = energy, .blend = .add, .stride = @sizeOf(shared.Mark), .attributes = &mark_attributes, .strip = true },
        .enlarge => .{ .fragment = "enlarge_fragment", .format = energy },
        .tone => .{ .fragment = "tone_fragment" },
        .picture => .{ .fragment = "picture_fragment" },
        .theater => .{ .fragment = "theater_fragment", .depth = .ignored },
        .block => block,
        .carpet => block.with("carpet_fragment", .none),
        .lens => block.with("lens_fragment", .cover),
        .mouse => block.with("mouse_fragment", .cover),
        .projector_mark => block.with("projector_mark_fragment", .none),
        .preview => block.with("preview_fragment", .cover),
    };
}

/// Makes all at once, as a driver may take long to compile each.
pub fn init(gpu: *Gpu, io: std.Io) Gpu.Error!Pipelines {
    const d = &gpu.d;
    const module = try Gpu.check(d.createShaderModule(gpu.device, &.{ .code_size = code.len, .p_code = @ptrCast(&code) }, null));
    defer d.destroyShaderModule(gpu.device, module, null);
    const constants = [_]vk.PushConstantRange{.{ .stage_flags = push_stages, .offset = 0, .size = shared.push_size }};
    // The picture that a shader reads, and the lettering.
    const sets = [_]vk.DescriptorSetLayout{ gpu.set_layout, gpu.set_layout };
    var pipelines: Pipelines = .{ .all = .initFill(.null), .layout = try Gpu.check(d.createPipelineLayout(gpu.device, &.{
        .set_layout_count = sets.len,
        .p_set_layouts = &sets,
        .push_constant_range_count = 1,
        .p_push_constant_ranges = &constants,
    }, null)) };
    errdefer pipelines.deinit(gpu);
    var tasks: std.EnumArray(Name, std.Io.Future(Gpu.Error!vk.Pipeline)) = undefined;
    for (std.enums.values(Name)) |name| tasks.set(name, io.async(make, .{ gpu, module, pipelines.layout, kindOf(name, gpu.energy_format) }));
    var failed: ?Gpu.Error = null;
    for (std.enums.values(Name)) |name| {
        if (tasks.getPtr(name).await(io)) |made| pipelines.all.set(name, made) else |err| failed = err;
    }
    return failed orelse pipelines;
}

pub fn deinit(pipelines: *Pipelines, gpu: *Gpu) void {
    for (pipelines.all.values) |pipeline| gpu.d.destroyPipeline(gpu.device, pipeline, null);
    gpu.d.destroyPipelineLayout(gpu.device, pipelines.layout, null);
}

pub const push_stages: vk.ShaderStageFlags = .{ .vertex = true, .fragment = true };

pub fn make(gpu: *Gpu, module: vk.ShaderModule, layout: vk.PipelineLayout, kind: Kind) Gpu.Error!vk.Pipeline {
    const stages = [_]vk.PipelineShaderStageCreateInfo{
        .{ .stage = .{ .vertex = true }, .module = module, .p_name = kind.vertex },
        .{ .stage = .{ .fragment = true }, .module = module, .p_name = kind.fragment },
    };
    const binding = [_]vk.VertexInputBindingDescription{.{ .binding = 0, .stride = kind.stride, .input_rate = .instance }};
    const input: vk.PipelineVertexInputStateCreateInfo = .{
        .vertex_binding_description_count = @intFromBool(kind.stride > 0),
        .p_vertex_binding_descriptions = &binding,
        .vertex_attribute_description_count = @intCast(kind.attributes.len),
        .p_vertex_attribute_descriptions = kind.attributes.ptr,
    };
    const assembly: vk.PipelineInputAssemblyStateCreateInfo = .{
        .topology = if (kind.strip) .triangle_strip else .triangle_list,
        .primitive_restart_enable = .false,
    };
    const viewport: vk.PipelineViewportStateCreateInfo = .{ .viewport_count = 1, .scissor_count = 1 };
    const raster: vk.PipelineRasterizationStateCreateInfo = .{
        .depth_clamp_enable = .false,
        .rasterizer_discard_enable = .false,
        .polygon_mode = .fill,
        .cull_mode = .{},
        .front_face = .counter_clockwise,
        .depth_bias_enable = .false,
        .depth_bias_constant_factor = 0,
        .depth_bias_clamp = 0,
        .depth_bias_slope_factor = 0,
        .line_width = 1,
    };
    const samples: vk.PipelineMultisampleStateCreateInfo = .{
        .rasterization_samples = .{ .@"1" = true },
        .sample_shading_enable = .false,
        .min_sample_shading = 0,
        .alpha_to_coverage_enable = .false,
        .alpha_to_one_enable = .false,
    };
    const no_stencil: vk.StencilOpState = .{ .fail_op = .keep, .pass_op = .keep, .depth_fail_op = .keep, .compare_op = .always, .compare_mask = 0, .write_mask = 0, .reference = 0 };
    const depth: vk.PipelineDepthStencilStateCreateInfo = .{
        .depth_test_enable = .fromBool(kind.depth == .used),
        .depth_write_enable = .fromBool(kind.depth == .used),
        .depth_compare_op = .less,
        .depth_bounds_test_enable = .false,
        .stencil_test_enable = .false,
        .front = no_stencil,
        .back = no_stencil,
        .min_depth_bounds = 0,
        .max_depth_bounds = 1,
    };
    const one = vk.BlendFactor.one;
    const under: vk.BlendFactor = if (kind.blend == .cover) .one_minus_src_alpha else .one;
    const blend = [_]vk.PipelineColorBlendAttachmentState{.{
        .blend_enable = .fromBool(kind.blend != .none),
        .src_color_blend_factor = one,
        .dst_color_blend_factor = under,
        .color_blend_op = .add,
        .src_alpha_blend_factor = one,
        .dst_alpha_blend_factor = under,
        .alpha_blend_op = .add,
        .color_write_mask = .{ .r = true, .g = true, .b = true, .a = true },
    }};
    const dynamic = [_]vk.DynamicState{ .viewport, .scissor };
    const colors = [_]vk.Format{kind.format};
    const target: vk.PipelineRenderingCreateInfo = .{
        .view_mask = 0,
        .color_attachment_count = 1,
        .p_color_attachment_formats = &colors,
        .depth_attachment_format = if (kind.depth == .none) .undefined else Texture.depth_format,
        .stencil_attachment_format = .undefined,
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
        .p_color_blend_state = &.{ .logic_op_enable = .false, .logic_op = .copy, .attachment_count = 1, .p_attachments = &blend, .blend_constants = @splat(0) },
        .p_dynamic_state = &.{ .dynamic_state_count = dynamic.len, .p_dynamic_states = &dynamic },
        .layout = layout,
        .subpass = 0,
        .base_pipeline_index = -1,
    }};
    var pipeline: vk.Pipeline = .null;
    _ = try Gpu.check(gpu.d.createGraphicsPipelines(gpu.device, .null, &info, null, (&pipeline)[0..1]));
    return pipeline;
}

/// Selects a pipeline and sets its constants and picture.
pub fn use(pipelines: *const Pipelines, gpu: *Gpu, name: Name, constants: anytype, picture: ?*const Texture) void {
    const d = &gpu.d;
    d.cmdBindPipeline(gpu.commands, .graphics, pipelines.all.get(name));
    const bytes = std.mem.asBytes(constants);
    if (bytes.len > 0) d.cmdPushConstants(gpu.commands, pipelines.layout, push_stages, 0, @intCast(bytes.len), bytes.ptr);
    if (picture) |texture| pipelines.bind(gpu, 0, texture);
}

/// Sets the lettering for all that follows in the frame.
pub fn bindLettering(pipelines: *const Pipelines, gpu: *Gpu, lettering: *const Texture) void {
    pipelines.bind(gpu, 1, lettering);
}

fn bind(pipelines: *const Pipelines, gpu: *Gpu, set: u32, texture: *const Texture) void {
    gpu.d.cmdBindDescriptorSets(gpu.commands, .graphics, pipelines.layout, set, &.{texture.set}, null);
}
