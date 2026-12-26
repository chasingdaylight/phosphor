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

pub fn holds(box: Box, x: i32, y: i32) bool {
    return x >= box.x and x < box.right() and y >= box.y and y < box.bottom();
}

pub fn inset(box: Box, by: i32) Box {
    return .{ .x = box.x + by, .y = box.y + by, .width = @max(box.width - 2 * by, 0), .height = @max(box.height - 2 * by, 0) };
}
