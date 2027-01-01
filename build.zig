const std = @import("std");
const templates = @import("src/figure_pages/templates.zig");
const doc_pictures = @import("src/constants/doc_pictures.zig");
const file_ending = @import("src/gui/doc_pictures/file_ending.zig");
const web_pages = @import("src/constants/web_pages.zig");
const version = @import("src/version.zig");

pub fn build(b: *std.Build) error{OutOfMemory}!void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const shaders = compileShaders(b);
    const vulkan = b.dependency("vulkan", .{ .registry = b.dependency("vulkan_headers", .{}).path("registry/vk.xml") }).module("vulkan-zig");
    const constellations = addPageSteps(b);
    const options = b.addOptions();
    const release = b.option(bool, "release", "Build a release: the version is the one of build.zig.zon as it is") orelse false;
    const base_version = @import("build.zig.zon").version;
    const git = gitState(b);
    options.addOption([]const u8, "version", try version.full(b.allocator, base_version, git, release));
    options.addOption([]const u8, "pictured_version", try version.pictured(b.allocator, base_version, git, release));
    const parts: Parts = .{ .target = target, .optimize = optimize, .shaders = shaders, .vulkan = vulkan, .constellations = constellations, .options = options };
    // With the checked-in copies of the pictures in it.
    const program_only = addProgram(b, parts, .copies);
    b.step("program", "Build the program only, with the checked-in pictures in it").dependOn(&b.addInstallArtifact(program_only, .{}).step);
    const skip_pictures = b.option(bool, "no-doc-pictures", "Do not make the pictures of the documentation; the program gets the checked-in ones") orelse false;
    const makes_pictures = !skip_pictures and target.result.os.tag == .windows and b.graph.host.result.os.tag == .windows and target.result.cpu.arch == b.graph.host.result.cpu.arch;
    const exe = if (makes_pictures) addProgram(b, parts, .{ .made = addPictureStep(b, parts) }) else program_only;
    b.installArtifact(exe);
    b.getInstallStep().dependOn(&b.addInstallFile(constellations, web_pages.constellations).step);
    // For other programs that build on this one.
    const library = b.addModule("phosphor", .{ .root_source_file = b.path("src/library.zig"), .target = target, .optimize = optimize });
    addImports(b, library, shaders, vulkan, constellations);

    const test_mod = b.createModule(.{
        .root_source_file = b.path("src/__root__.zig"),
        .target = target,
        .optimize = optimize,
    });
    addImports(b, test_mod, shaders, vulkan, constellations);
    addPictures(b, test_mod, .copies);
    const test_options = b.addOptions();
    test_options.addOption(bool, "require_gpu", b.option(bool, "require-gpu", "Fail the GPU test without Vulkan 1.3 instead of skipping it") orelse false);
    // Tests read the pictures of the documentation.
    test_options.addOptionPathUntracked("source_root", b.path("."));
    addTemplates(b, test_mod);
    test_mod.addOptions("test_options", test_options);
    const tests = b.addTest(.{ .root_module = test_mod });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}

/// What git knows of the files here; null if they are in no git repository
/// or git is not installed.
fn gitState(b: *std.Build) ?version.Git {
    const here: std.Build.RunOptions = .{ .stderr_behavior = .ignore, .cwd = .{ .dir = b.root.root_dir.handle } };
    const changes = switch (b.runFallible(&.{ "git", "status", "--porcelain", "--untracked-files=no" }, here)) {
        .success => |stdout| stdout,
        else => return null,
    };
    var git: version.Git = switch (b.runFallible(&.{ "git", "describe", "--tags", "--match", "v[0-9]*", "--long" }, here)) {
        .success => |described| version.parseDescribe(described) orelse .{},
        else => .{},
    };
    git.changed = std.mem.trim(u8, changes, " \r\n").len > 0;
    return git;
}

/// What every build of the program shares.
const Parts = struct {
    target: std.Build.ResolvedTarget,
    optimize: std.lang.Optimize,
    shaders: Shaders,
    vulkan: *std.Build.Module,
    constellations: std.Build.LazyPath,
    options: *std.Build.Step.Options,
};

/// The pictures of the documentation that a program has in it: the
/// checked-in copies, blank ones, or those in a folder that a step made.
const Pictures = union(enum) { copies, blank, made: std.Build.LazyPath };

fn addProgram(b: *std.Build, parts: Parts, pictures: Pictures) *std.Build.Step.Compile {
    const mod = b.createModule(.{
        .root_source_file = b.path("src/__main__.zig"),
        .target = parts.target,
        .optimize = parts.optimize,
    });
    addImports(b, mod, parts.shaders, parts.vulkan, parts.constellations);
    mod.addOptions("build_options", parts.options);
    // Left out where programs have no resources.
    mod.addWin32ResourceFile(.{ .file = b.path("src/gui/phosphor.rc") });
    addPictures(b, mod, pictures);
    return b.addExecutable(.{ .name = "phosphor", .root_module = mod, .win32_manifest = b.path("src/gui/phosphor.manifest") });
}

/// Each picture by the name that `src/gui/help_pages.zig` imports.
fn addPictures(b: *std.Build, mod: *std.Build.Module, pictures: Pictures) void {
    inline for (doc_pictures.names) |name| {
        const ending = comptime file_ending.of(name);
        mod.addAnonymousImport(doc_pictures.import_prefix ++ name ++ ending, .{ .root_source_file = switch (pictures) {
            .copies => b.path(doc_pictures.folder ++ name ++ ending),
            .blank => b.path(doc_pictures.blank ++ ending),
            .made => |folder| folder.path(b, name ++ ending),
        } });
    }
}

/// The program makes the pictures of its own documentation, which it has
/// in it for the help window. So it is built twice: once with blank
/// pictures, to make them, and once more with those that it made. Returns
/// the folder of the pictures. The run also writes the checked-in copies
/// again where they differ.
fn addPictureStep(b: *std.Build, parts: Parts) std.Build.LazyPath {
    const run = b.addRunArtifact(addProgram(b, parts, .blank));
    run.addArg("doc-pictures");
    run.addDirectoryArg2(b.path(doc_pictures.folder), .{});
    const made = run.addOutputDirectoryArg2("doc-pictures", .{});
    // It runs again for another program, or when a copy changed. A new
    // picture has no copy yet.
    inline for (doc_pictures.names) |name| {
        const copy = doc_pictures.folder ++ name ++ comptime file_ending.of(name);
        if (b.root.root_dir.handle.access(b.graph.io, copy, .{})) |_| run.addFileInput(b.path(copy)) else |_| {}
    }
    return made;
}

/// The pages with the constellation figures, which a program for this
/// computer writes. Returns the gallery page, which the program has in it;
/// the build installs it too, and so does `constellations` alone.
fn addPageSteps(b: *std.Build) std.Build.LazyPath {
    const mod = b.createModule(.{ .root_source_file = b.path("src/figure_pages.zig"), .target = b.graph.host });
    mod.addAnonymousImport("license", .{ .root_source_file = b.path("LICENSE") });
    addTemplates(b, mod);
    const tool = b.addExecutable(.{ .name = "figure_pages", .root_module = mod });

    const gallery = b.addRunArtifact(tool);
    gallery.addArg("gallery");
    const page = gallery.addOutputFileArg2(web_pages.constellations, .{});
    b.step("constellations", "Write the page of the constellations to zig-out").dependOn(&b.addInstallFile(page, web_pages.constellations).step);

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
    return page;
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
fn addImports(b: *std.Build, mod: *std.Build.Module, shaders: Shaders, vulkan: *std.Build.Module, constellations: std.Build.LazyPath) void {
    mod.addAnonymousImport(web_pages.constellations, .{ .root_source_file = constellations });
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
    mod.addAnonymousImport("arimo_italic.ttf", .{ .root_source_file = arimo.path("text-fonts/arimo/fonts/ttf/Arimo-Italic.ttf") });
    // The monospace font of the window.
    const mono = b.dependency("rhcm", .{});
    mod.addAnonymousImport("mono_regular.ttf", .{ .root_source_file = mono.path("RHyperCommitMono-Regular.ttf") });
    mod.addAnonymousImport("mono_bold.ttf", .{ .root_source_file = mono.path("RHyperCommitMono-Bold.ttf") });
    mod.addAnonymousImport("mono_italic.ttf", .{ .root_source_file = mono.path("RHyperCommitMono-Italic.ttf") });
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
