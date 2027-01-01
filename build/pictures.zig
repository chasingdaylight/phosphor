//! The pictures of the documentation, which the program has in it for the
//! help window and also makes itself.
const rstd = @import("rstd");
const program = @import("program.zig");
const doc_pictures = @import("../src/constants/doc_pictures.zig");
const file_ending = @import("../src/gui/doc_pictures/file_ending.zig");

const rstdbuild = rstd.buildutils;
const Build = rstdbuild.Build;

/// The pictures that a program has in it: the checked-in copies, blank
/// ones, or those in a folder that a step made.
pub const Pictures = union(enum) { copies, blank, made: rstdbuild.LazyPath };

/// Each picture by the name that `src/gui/help_pages.zig` imports.
pub fn addToModule(b: *Build, mod: *rstdbuild.Module, pictures: Pictures) void {
    inline for (doc_pictures.names) |name| {
        const ending = comptime file_ending.of(name);
        mod.addAnonymousImport(doc_pictures.import_prefix ++ name ++ ending, .{ .root_source_file = switch (pictures) {
            .copies => b.path(doc_pictures.folder ++ name ++ ending),
            .blank => b.path(doc_pictures.blank ++ ending),
            .made => |folder| folder.path(b, name ++ ending),
        } });
    }
}

/// The program is built twice: once with blank pictures, to make them, and
/// once more with those that it made. Returns the folder of the pictures.
/// The run also writes the checked-in copies again where they differ.
pub fn addStep(b: *Build, parts: program.Parts) !rstdbuild.LazyPath {
    const run = b.addRunArtifact(try program.add(b, parts, .blank));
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
