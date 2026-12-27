//! Opens the page with the constellations, which comes with the program.
const std = @import("std");
const w = @import("win32/constants.zig");
const Form = @import("Form.zig");
const App = @import("App.zig");
const links = @import("../constants/links.zig");
const places = @import("../site/places.zig");

/// `over` is the window that asks.
pub fn open(arena: std.mem.Allocator, io: std.Io, app: *App, over: w.Handle) !void {
    const beside = try places.besideProgram(arena, io, links.constellations) orelse
        return app.console.say(.problem, "Cannot open the constellations: the folder of the program is unknown.");
    const file = try std.Io.Dir.path.resolveAlloc(arena, &.{beside});
    std.Io.Dir.cwd().access(io, file, .{}) catch |err|
        return app.console.say(.problem, try app.console.arena.allocator().print("Cannot open {s}: {t}", .{ file, err }));
    if (try inBrowser(arena, over, file)) return;
    if (!w.opened(w.ShellExecuteW(over, w.wide("open"), try Form.wideOf(arena, file), null, null, w.show_normal)))
        return app.console.say(.problem, try app.console.arena.allocator().print("No program opens {s}.", .{file}));
}

/// Asks for the browser by name, because another program, such as an editor,
/// may be the one that opens `.html` files. False if it did not start.
fn inBrowser(arena: std.mem.Allocator, over: w.Handle, file: []const u8) !bool {
    var browser: [1024:0]u16 = undefined;
    var room: u32 = browser.len;
    if (w.AssocQueryStringW(w.association.protocol, w.association.executable, w.wide("https"), w.wide("open"), &browser, &room) != 0) return false;
    const quoted = try Form.wideOf(arena, try arena.print("\"{s}\"", .{file}));
    return w.opened(w.ShellExecuteW(over, w.wide("open"), &browser, quoted, null, w.show_normal));
}
