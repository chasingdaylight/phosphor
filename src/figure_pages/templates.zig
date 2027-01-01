//! The pages without their data: the files in `tools/figures`, which the
//! build provides by these names.

const folder = "tools/figures/";

/// All of them, for the build.
pub const files = [_][]const u8{
    "page.html",          "page.css",          "shared.css",       "sky.js",
    "labels.js",          "view.js",           "drawing.js",       "lines.js",
    "editor.js",          "gallery.js",        "export.js",        "page.js",
    "viewer/viewer.html", "viewer/viewer.css", "viewer/sphere.js", "viewer/viewer.js",
};

/// The name by which a file is imported.
pub fn importName(comptime file: []const u8) []const u8 {
    return folder ++ file;
}

/// The files with a line end between them.
pub fn joined(comptime names: []const []const u8) []const u8 {
    comptime {
        var text: []const u8 = "";
        for (names, 0..) |name, i| text = text ++ (if (i > 0) "\n" else "") ++ @embedFile(importName(name));
        return text;
    }
}

/// What the editor and the gallery page share.
pub const shared_scripts = [_][]const u8{ "sky.js", "labels.js" };
pub const shared_style = "shared.css";
