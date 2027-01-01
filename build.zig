const std = @import("std");
const templates = @import("src/figure_pages/templates.zig");
const doc_pictures = @import("src/constants/doc_pictures.zig");
const file_ending = @import("src/gui/doc_pictures/file_ending.zig");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const mod = b.createModule(.{
        .root_source_file = b.path("src/__main__.zig"),
        .target = target,
        .optimize = optimize,
    });
    const shaders = compileShaders(b);
    const vulkan = b.dependency("vulkan", .{ .registry = b.dependency("vulkan_headers", .{}).path("registry/vk.xml") }).module("vulkan-zig");
    addImports(b, mod, shaders, vulkan);
    const options = b.addOptions();
    options.addOption([]const u8, "version", @import("build.zig.zon").version);
    mod.addOptions("build_options", options);
    // Left out where programs have no resources.
    mod.addWin32ResourceFile(.{ .file = b.path("src/gui/phosphor.rc") });
    const exe = addProgram(b, mod);
    const skip_pictures = b.option(bool, "no-doc-pictures", "Leave the pictures of the documentation as they are") orelse false;
    if (!skip_pictures and target.result.os.tag == .windows and b.graph.host.result.os.tag == .windows and target.result.cpu.arch == b.graph.host.result.cpu.arch) {
        exe.step.dependOn(addPictureStep(b, mod));
    }
    b.installArtifact(exe);
    // Without the pictures and the pages, which the plain build makes too.
    const program_only = if (skip_pictures) exe else addProgram(b, mod);
    b.step("program", "Build the program only, with the pictures and pages as they are").dependOn(&b.addInstallArtifact(program_only, .{}).step);
    addPageSteps(b);
    // For other programs that build on this one.
    const library = b.addModule("phosphor", .{ .root_source_file = b.path("src/library.zig"), .target = target, .optimize = optimize });
    addImports(b, library, shaders, vulkan);

    const test_mod = b.createModule(.{
        .root_source_file = b.path("src/__root__.zig"),
        .target = target,
        .optimize = optimize,
    });
    addImports(b, test_mod, shaders, vulkan);
    const test_options = b.addOptions();
    test_options.addOption(bool, "require_gpu", b.option(bool, "require-gpu", "Fail the GPU test without Vulkan 1.3 instead of skipping it") orelse false);
    // A test compares the checked-in constellation page with a new one.
    test_options.addOptionPathUntracked("source_root", b.path("."));
    addTemplates(b, test_mod);
    test_mod.addOptions("test_options", test_options);
    const tests = b.addTest(.{ .root_module = test_mod });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}

fn addProgram(b: *std.Build, mod: *std.Build.Module) *std.Build.Step.Compile {
    return b.addExecutable(.{ .name = "phosphor", .root_module = mod, .win32_manifest = b.path("src/gui/phosphor.manifest") });
}

/// The program makes the pictures of its own documentation, which it has
/// in it for the help window. So it is built twice: once to make the
/// pictures, and, after this step, once more to be installed. The second
/// time costs nothing unless a picture changed, since both are built the
/// same way from the same files.
fn addPictureStep(b: *std.Build, mod: *std.Build.Module) *std.Build.Step {
    // A picture without a file gets a blank one first: the program has the
    // pictures in it, and could not be built without.
    const seed = b.addRunArtifact(b.addExecutable(.{ .name = "doc_picture_seed", .root_module = b.createModule(.{ .root_source_file = b.path("src/doc_picture_seed.zig"), .target = b.graph.host }) }));
    seed.addDirectoryArg2(b.path(doc_pictures.folder), .{});
    seed.has_side_effects = true;
    const maker = addProgram(b, mod);
    maker.step.dependOn(&seed.step);
    const run = b.addRunArtifact(maker);
    run.addArg("doc-pictures");
    run.addDirectoryArg2(b.path(doc_pictures.folder), .{});
    // With an output, the step runs again only for another program or
    // other pictures.
    _ = run.addOutputDirectoryArg2("doc-pictures", .{});
    inline for (doc_pictures.names) |name| {
        run.addFileInput(b.path(doc_pictures.folder ++ name ++ comptime file_ending.of(name)));
    }
    return &run.step;
}

/// The pages with the constellation figures, which a program for this
/// computer writes. The gallery page is installed, and is checked in too:
/// the build writes that copy again, and so does `constellations` alone.
fn addPageSteps(b: *std.Build) void {
    const mod = b.createModule(.{ .root_source_file = b.path("src/figure_pages.zig"), .target = b.graph.host });
    mod.addAnonymousImport("license", .{ .root_source_file = b.path("LICENSE") });
    addTemplates(b, mod);
    const tool = b.addExecutable(.{ .name = "figure_pages", .root_module = mod });

    const gallery = b.addRunArtifact(tool);
    gallery.addArg("gallery");
    const page = gallery.addOutputFileArg2("constellations.html", .{});
    // The window opens it from the Help menu.
    b.getInstallStep().dependOn(&b.addInstallFile(page, "docs/constellations.html").step);
    const update = b.addUpdateSourceFiles();
    update.addCopyFileToSource(page, "docs/constellations.html");
    b.getInstallStep().dependOn(&update.step);
    b.step("constellations", "Write docs/constellations.html again").dependOn(&update.step);

    const output = b.option([]const u8, "figure-editor", "Where figure-editor writes the page (default: figure-editor.html)") orelse "figure-editor.html";
    const cache = b.option([]const u8, "figure-cache", "Where figure-editor keeps what it fetches (default: .zig-cache/figure-editor)") orelse ".zig-cache/figure-editor";
    const sets = b.option([]const []const u8, "figure-set", "One more set of figures for figure-editor, a file like src/data/figures.txt") orelse &.{};
    const editor = b.addRunArtifact(tool);
    // The paths are from the root of the repository.
    editor.setCwd(b.path("."));
    editor.has_side_effects = true;
    editor.addArgs(&.{ "editor", cache, output, "figure-sets" });
    editor.addArgs(sets);
    b.step("figure-editor", "Write the figure editor page; the first time, it fetches the other sets").dependOn(&editor.step);
}

/// The pages without their data, by the names that `templates.zig` has.
fn addTemplates(b: *std.Build, mod: *std.Build.Module) void {
    inline for (templates.files) |file| {
        mod.addAnonymousImport(templates.importName(file), .{ .root_source_file = b.path(templates.importName(file)) });
    }
    // The font inside the pages.
    mod.addAnonymousImport("arimo.woff2", .{ .root_source_file = b.dependency("arimo", .{}).path("text-fonts/arimo/fonts/webfonts/Arimo[wght].woff2") });
}

/// What the program and its tests import by name.
fn addImports(b: *std.Build, mod: *std.Build.Module, shaders: Shaders, vulkan: *std.Build.Module) void {
    mod.addImport("vulkan", vulkan);
    // Only used on Windows; elsewhere, nothing of it is compiled.
    mod.addImport("win32", b.dependency("win32", .{}).module("win32"));
    mod.addAnonymousImport("shaders.spv", .{ .root_source_file = shaders.all });
    mod.addAnonymousImport("line_shaders.spv", .{ .root_source_file = shaders.lines });
    mod.addAnonymousImport("erf", .{ .root_source_file = b.path("src/constants/erf.zig") });
    mod.addAnonymousImport("lens_cover", .{ .root_source_file = b.path("src/constants/lens_cover.zig") });
    mod.addAnonymousImport("room_lights", .{ .root_source_file = b.path("src/constants/room_lights.zig") });
    mod.addAnonymousImport("letter", .{ .root_source_file = b.path("src/render/Letter.zig") });
    mod.addAnonymousImport("license", .{ .root_source_file = b.path("LICENSE") });
    // The font of the dialogs and of the labels on the pictures.
    const arimo = b.dependency("arimo", .{});
    mod.addAnonymousImport("arimo_regular.ttf", .{ .root_source_file = arimo.path("text-fonts/arimo/fonts/ttf/Arimo-Regular.ttf") });
    mod.addAnonymousImport("arimo_bold.ttf", .{ .root_source_file = arimo.path("text-fonts/arimo/fonts/ttf/Arimo-Bold.ttf") });
    // The monospace font of the window.
    const mono = b.dependency("rhcm", .{});
    mod.addAnonymousImport("mono_regular.ttf", .{ .root_source_file = mono.path("RHyperCommitMono-Regular.ttf") });
    mod.addAnonymousImport("mono_bold.ttf", .{ .root_source_file = mono.path("RHyperCommitMono-Bold.ttf") });
    // The pages of the help window.
    mod.addImport("docs", b.createModule(.{ .root_source_file = b.path("docs/pages.zig") }));
}

/// The SPIR-V files: the shaders of the program, and those of
/// `src/gpu/Lines.zig`, which only some programs use.
const Shaders = struct { all: std.Build.LazyPath, lines: std.Build.LazyPath };

/// The shaders are Zig too; the compiler writes SPIR-V itself.
fn shaderObject(b: *std.Build, name: []const u8, root: []const u8) *std.Build.Step.Compile {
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

fn compileShaders(b: *std.Build) Shaders {
    const lines = shaderObject(b, "line_shaders", "src/gpu/line_shaders.zig");
    lines.root_module.addAnonymousImport("lines", .{ .root_source_file = b.path("src/constants/lines.zig") });
    // `src/gpu/shared.zig` needs it for the lids.
    lines.root_module.addAnonymousImport("lens_cover", .{ .root_source_file = b.path("src/constants/lens_cover.zig") });
    const object = shaderObject(b, "shaders", "src/gpu/shaders.zig");
    // A module does not import files from outside its own folder.
    object.root_module.addAnonymousImport("beam", .{ .root_source_file = b.path("src/constants/beam.zig") });
    const gaussian = b.createModule(.{ .root_source_file = b.path("src/render/gaussian.zig") });
    gaussian.addAnonymousImport("erf", .{ .root_source_file = b.path("src/constants/erf.zig") });
    object.root_module.addImport("gaussian", gaussian);
    object.root_module.addAnonymousImport("lens_cover", .{ .root_source_file = b.path("src/constants/lens_cover.zig") });
    object.root_module.addAnonymousImport("room_lights", .{ .root_source_file = b.path("src/constants/room_lights.zig") });
    object.root_module.addAnonymousImport("theater_light", .{ .root_source_file = b.path("src/constants/theater_light.zig") });
    object.root_module.addAnonymousImport("projector", .{ .root_source_file = b.path("src/constants/projector.zig") });
    const projector_mark = b.createModule(.{ .root_source_file = b.path("src/constants/projector_mark.zig") });
    projector_mark.addAnonymousImport("letter", .{ .root_source_file = b.path("src/render/Letter.zig") });
    object.root_module.addImport("projector_mark", projector_mark);
    object.root_module.addAnonymousImport("carpet", .{ .root_source_file = b.path("src/constants/carpet.zig") });
    object.root_module.addAnonymousImport("mouse", .{ .root_source_file = b.path("src/constants/mouse.zig") });
    object.root_module.addAnonymousImport("console", .{ .root_source_file = b.path("src/constants/console.zig") });
    b.step("shaders", "Write the shaders to zig-out/shaders.spv").dependOn(&b.addInstallFile(object.getEmittedBin(), "shaders.spv").step);
    return .{ .all = object.getEmittedBin(), .lines = lines.getEmittedBin() };
}
