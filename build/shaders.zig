//! The shaders, which are Zig too: the compiler writes SPIR-V itself.
const std = @import("std");
const rstd = @import("rstd");

const rstdbuild = rstd.buildutils;
const Build = rstdbuild.Build;

/// The SPIR-V files: the shaders of the program, and those of
/// `src/gpu/Lines.zig`, which only some programs use.
pub const Shaders = struct { all: rstdbuild.LazyPath, lines: rstdbuild.LazyPath };

pub fn add(b: *Build) Shaders {
    const lines = object(b, "line_shaders", "src/gpu/line_shaders.zig");
    lines.root_module.addAnonymousImport("lines", .{ .root_source_file = b.path("src/constants/lines.zig") });
    // `src/gpu/shared.zig` needs it for the lids.
    lines.root_module.addAnonymousImport("lens_cover", .{ .root_source_file = b.path("src/constants/lens_cover.zig") });
    const all = object(b, "shaders", "src/gpu/shaders.zig");
    // A module does not import files from outside its own folder.
    all.root_module.addAnonymousImport("beam", .{ .root_source_file = b.path("src/constants/beam.zig") });
    const gaussian = b.createModule(.{ .root_source_file = b.path("src/render/gaussian.zig") });
    gaussian.addAnonymousImport("erf", .{ .root_source_file = b.path("src/constants/erf.zig") });
    all.root_module.addImport("gaussian", gaussian);
    all.root_module.addAnonymousImport("lens_cover", .{ .root_source_file = b.path("src/constants/lens_cover.zig") });
    all.root_module.addAnonymousImport("room_lights", .{ .root_source_file = b.path("src/constants/room_lights.zig") });
    all.root_module.addAnonymousImport("theater_light", .{ .root_source_file = b.path("src/constants/theater_light.zig") });
    all.root_module.addAnonymousImport("projector", .{ .root_source_file = b.path("src/constants/projector.zig") });
    const projector_mark = b.createModule(.{ .root_source_file = b.path("src/constants/projector_mark.zig") });
    projector_mark.addAnonymousImport("letter", .{ .root_source_file = b.path("src/render/Letter.zig") });
    all.root_module.addImport("projector_mark", projector_mark);
    all.root_module.addAnonymousImport("carpet", .{ .root_source_file = b.path("src/constants/carpet.zig") });
    all.root_module.addAnonymousImport("mouse", .{ .root_source_file = b.path("src/constants/mouse.zig") });
    all.root_module.addAnonymousImport("console", .{ .root_source_file = b.path("src/constants/console.zig") });
    b.step("shaders", "Write the shaders to zig-out/shaders.spv").dependOn(&b.addInstallFile(all.getEmittedBin(), "shaders.spv").step);
    return .{ .all = all.getEmittedBin(), .lines = lines.getEmittedBin() };
}

fn object(b: *Build, name: []const u8, root: []const u8) *rstdbuild.CompileStep {
    return b.addObject(.{
        .name = name,
        .use_llvm = false,
        .root_module = b.createModule(.{
            .root_source_file = b.path(root),
            .target = b.resolveTargetQuery(.{
                .cpu_arch = .spirv32,
                .os_tag = .vulkan,
                .cpu_model = .{ .explicit = &std.Target.spirv.cpu.vulkan_v1_2 },
                .ofmt = .spirv,
            }),
            .optimize = .fast,
        }),
    });
}
