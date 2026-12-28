//! The mouse of the workstation: boxes for its pad and cord, and one around the
//! body, which a shader of its own draws.
const size = @import("../constants/mouse.zig");
const console = @import("../constants/console.zig");
const on = @import("on_desk.zig").on;
const Part = @import("Part.zig");

pub const parts = [_]Part{on(size.side, size.back, 0, size.pad, console.shade.pad, console.red)} ++ cord();

pub const body = on(0, 0, 2.0 * size.pad[2], .{ size.half_width, size.half_length, size.box_height / 2.0 }, console.shade.case, console.cream).moved(size.side, size.back, size.turn);

fn cord() [size.cord.len]Part {
    var made: [size.cord.len]Part = undefined;
    for (size.cord, &made) |piece, *part| {
        part.* = on(0, 0, piece.up, .{ size.cord_half, piece.half_length, size.cord_half }, 0.8 * console.shade.case, console.cream).moved(piece.side, piece.back, piece.turn);
    }
    return made;
}
