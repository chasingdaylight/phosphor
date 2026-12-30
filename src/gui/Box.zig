//! A rectangle of pixels.
const Box = @This();

x: i32 = 0,
y: i32 = 0,
width: i32 = 0,
height: i32 = 0,

pub fn right(box: Box) i32 {
    return box.x + box.width;
}

pub fn bottom(box: Box) i32 {
    return box.y + box.height;
}

pub fn contains(box: Box, x: i32, y: i32) bool {
    return x >= box.x and x < box.right() and y >= box.y and y < box.bottom();
}

/// The part from `from` to `to`; empty if there is none.
pub fn clipped(box: Box, from: i32, to: i32) Box {
    const left = @max(box.x, from);
    return .{ .x = left, .y = box.y, .width = @max(0, @min(box.right(), to) - left), .height = box.height };
}

/// A bar along the right side from `top` down, a little narrower than `gap`.
pub fn edgeBar(box: Box, top: i32, gap: i32) Box {
    const thin = @max(1, @divTrunc(gap, 8));
    return .{ .x = box.right() - gap + thin, .y = top, .width = gap - 2 * thin, .height = @max(0, box.bottom() - gap - top) };
}

/// The part inside another box; empty if they are apart.
pub fn intersect(box: Box, other: Box) Box {
    const x = @max(box.x, other.x);
    const y = @max(box.y, other.y);
    return .{ .x = x, .y = y, .width = @max(0, @min(box.right(), other.right()) - x), .height = @max(0, @min(box.bottom(), other.bottom()) - y) };
}

pub fn inset(box: Box, amount: i32) Box {
    return .{ .x = box.x + amount, .y = box.y + amount, .width = @max(box.width - 2 * amount, 0), .height = @max(box.height - 2 * amount, 0) };
}
