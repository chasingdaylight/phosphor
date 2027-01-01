//! The build of Phosphor: the program, its tests, and the steps that write
//! its pages. Each part has a file here.
pub const zon = @import("../build.zig.zon");
pub const rstd = @import("rstd");

const git_version = @import("git_version.zig");
const pages = @import("pages.zig");
const pictures = @import("pictures.zig");
const program = @import("program.zig");
const shaders = @import("shaders.zig");
const web_pages = @import("../src/constants/web_pages.zig");

const rstdbuild = rstd.buildutils;
const Build = rstdbuild.Build;

pub fn build(b: *Build) !void {
    const target = rstdbuild.getTarget(b);
    const optimize = rstdbuild.getOptimize(b);
    // With the Vulkan bindings, which the program shares with it. No BLAS
    // kernels: nothing here calls them.
    const rstd_mod = try rstdbuild.addRstd(b, target, null, true, .{ .optimize = optimize, .blas_cores = .none });
    const release = b.option(bool, "release", "Build a release: the version is the one of build.zig.zon as it is") orelse false;
    const versions = try git_version.of(b, zon.version, release);
    // Shared with rstd, which reads the name and the version of the program.
    const options = try rstdbuild.addBuildOptionsModule(b, @tagName(zon.name), versions.full, &rstd_mod);
    options.addOption([]const u8, "pictured_version", versions.pictured);
    const parts: program.Parts = .{
        .target = target,
        .optimize = optimize,
        .shaders = shaders.add(b),
        .rstd = rstd_mod,
        .constellations = pages.add(b),
        .options = options,
    };

    // With the checked-in copies of the pictures in it.
    const program_only = try program.add(b, parts, .copies);
    b.step("program", "Build the program only, with the checked-in pictures in it").dependOn(&b.addInstallArtifact(program_only, .{}).step);
    const skip_pictures = b.option(bool, "no-doc-pictures", "Do not make the pictures of the documentation; the program gets the checked-in ones") orelse false;
    const host = b.graph.host.result;
    const makes_pictures = !skip_pictures and target.result.os.tag == .windows and host.os.tag == .windows and target.result.cpu.arch == host.cpu.arch;
    const exe = if (makes_pictures) try program.add(b, parts, .{ .made = try pictures.addStep(b, parts) }) else program_only;
    b.installArtifact(exe);
    b.getInstallStep().dependOn(&b.addInstallFile(parts.constellations, web_pages.constellations).step);

    // For other programs that build on this one.
    const library = b.addModule("phosphor", .{ .root_source_file = b.path("src/library.zig"), .target = target, .optimize = optimize });
    program.addImports(b, library, parts);

    const test_mod = b.createModule(.{
        .root_source_file = b.path("src/__root__.zig"),
        .target = target,
        .optimize = optimize,
    });
    program.addImports(b, test_mod, parts);
    pictures.addToModule(b, test_mod, .copies);
    const test_options = b.addOptions();
    test_options.addOption(bool, "require_gpu", b.option(bool, "require-gpu", "Fail the GPU test without Vulkan 1.3 instead of skipping it") orelse false);
    // Tests read the pictures of the documentation.
    test_options.addOptionPathUntracked("source_root", b.path("."));
    pages.addTemplates(b, test_mod);
    test_mod.addOptions("test_options", test_options);
    const tests = b.addTest(.{ .root_module = test_mod });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}
