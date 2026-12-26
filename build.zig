const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const mod = b.createModule(.{
        .root_source_file = b.path("src/__main__.zig"),
        .target = target,
        .optimize = optimize,
    });
    const shaders = compileShaders(b);
    mod.addAnonymousImport("shaders.spv", .{ .root_source_file = shaders });
    const options = b.addOptions();
    options.addOption([]const u8, "version", @import("build.zig.zon").version);
    mod.addOptions("build_options", options);
    const exe = b.addExecutable(.{ .name = "phosphor", .root_module = mod, .win32_manifest = b.path("src/gui/phosphor.manifest") });
    b.installArtifact(exe);

    const test_mod = b.createModule(.{
        .root_source_file = b.path("src/__root__.zig"),
        .target = target,
        .optimize = optimize,
    });
    test_mod.addAnonymousImport("shaders.spv", .{ .root_source_file = shaders });
    const tests = b.addTest(.{ .root_module = test_mod });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}

/// The shaders are Zig too; the compiler writes SPIR-V itself.
fn compileShaders(b: *std.Build) std.Build.LazyPath {
    const object = b.addObject(.{
        .name = "shaders",
        .use_llvm = false,
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/gpu/shaders.zig"),
            .target = b.resolveTargetQuery(.{
                .cpu_arch = .spirv32,
                .os_tag = .vulkan,
                .cpu_model = .{ .explicit = &std.Target.spirv.cpu.vulkan_v1_2 },
                .ofmt = .spirv,
            }),
            .optimize = .fast,
        }),
    });
    b.step("shaders", "Write the shaders to zig-out/shaders.spv").dependOn(&b.addInstallFile(object.getEmittedBin(), "shaders.spv").step);
    return object.getEmittedBin();
}
