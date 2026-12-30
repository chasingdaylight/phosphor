//! The boxes that form the monitor, keyboard, and mouse of the workstation.
const size = @import("../constants/workstation.zig");
const console = @import("../constants/console.zig");
const mouse = @import("mouse.zig");
const onDesk = @import("on_desk.zig").onDesk;
const Part = @import("Part.zig");

const shade = console.shade;
const plain = [3]f32{ 1, 1, 1 };

pub const parts = monitor() ++ keyboard() ++ mouse.parts;

fn monitor() [1 + size.monitor.behind.len + size.monitor.pieces.len + size.monitor.panes.len]Part {
    const it = size.monitor;
    var made: [1 + it.behind.len + it.pieces.len + it.panes.len]Part = undefined;
    made[0] = onDesk(0, it.back - it.half[1], it.foot, it.half, shade.case, console.cream);
    var from = it.back - 2.0 * it.half[1];
    for (it.behind, made[1..][0..it.behind.len]) |piece, *part| {
        const half = [3]f32{ it.half[0] - piece.inset, piece.depth / 2, it.half[2] - piece.inset };
        part.* = onDesk(0, from - piece.depth / 2.0, it.foot + piece.inset, half, it.behind_shade, console.cream);
        from -= piece.depth;
    }
    for (it.pieces, made[1 + it.behind.len ..][0..it.pieces.len]) |piece, *part| {
        part.* = onDesk(piece.side, it.back + piece.out, piece.up, piece.half, piece.shade, piece.tint);
    }
    const middle = it.foot + it.half[2] + it.screen_up;
    for (it.panes, made[1 + it.behind.len + it.pieces.len ..]) |pane, *part| {
        const half = [3]f32{ pane.half[0], it.glass, pane.half[1] };
        part.* = onDesk(pane.at[0], it.back + pane.level * it.glass, middle + pane.at[1] - half[2], half, pane.shade, pane.tint);
    }
    return made;
}

const board = size.keyboard;
const key_count = keyCount();

fn keyCount() usize {
    var sum: usize = 0;
    for (board.rows) |row| {
        for (row) |width| sum += @intFromBool(width > 0);
    }
    for ([_][]const []const u8{ &board.left, &board.middle, &board.right }) |group| {
        for (group) |row| {
            for (row) |mark| sum += @intFromBool(mark == '#');
        }
    }
    return sum;
}

fn keyboard() [2 + key_count]Part {
    @setEvalBranchQuota(20_000);
    var made: [2 + key_count]Part = undefined;
    made[0] = onDesk(0, board.back, 0, board.half, board.body_shade, plain);
    made[1] = onDesk(0, board.back + board.half[1] + board.rest, 0, .{ board.half[0], board.rest, board.rest_half_height }, shade.pad, console.lilac);
    var n: usize = 2;
    // Groups from the left of the operator.
    var from: f64 = board.half[0] - board.gap;
    for ([_]?[]const []const u8{ &board.left, null, &board.middle, &board.right }) |marks| {
        for (board.rows, 0..) |widths, row| {
            var side = from;
            if (marks) |group| {
                for (group[row]) |mark| {
                    if (mark == '#') {
                        made[n] = key(side, 1, row);
                        n += 1;
                    }
                    side -= board.pitch;
                }
            } else for (widths) |width| {
                if (width > 0) {
                    made[n] = key(side, width, row);
                    n += 1;
                }
                side -= board.pitch * if (width > 0) width else 0.5;
            }
        }
        const wide: f64 = if (marks) |group| @floatFromInt(group[0].len) else board.main_wide;
        from -= wide * board.pitch + board.gap;
    }
    return made;
}

/// `side` is that of its left edge.
fn key(side: f64, width: f32, row: usize) Part {
    const row_gap: f64 = if (row == 0) board.far_row else 0;
    const back = board.back + (@as(f64, @floatFromInt(row)) - 2.5) * board.pitch - row_gap + board.nearer;
    return onDesk(side - board.pitch * width / 2.0, back, 2 * board.half[2], .{ board.pitch * width / 2 - board.space, board.pitch / 2.0 - board.space, board.key_height / 2.0 }, shade.knob, plain);
}
