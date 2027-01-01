//! A whole stage as a message: for a renderer that starts, one that was sent
//! something too late, and a window that takes over a renderer.
const std = @import("std");
const Stage = @import("../show/Stage.zig");
const wire = @import("wire.zig");

/// All but the list of what is blinking, which has no fixed order, and what
/// belongs to one process.
const sent_fields = .{ "bodies", "tweens", "tours", "sky_date", "now", "cover", "house", "cove", "strobe", "beam_on", "date_step" };

pub fn write(writer: wire.Writer, stage: *const Stage, shapes: anytype) !void {
    inline for (sent_fields) |name| try writer.put(@field(stage, name), shapes);
    try writer.put(stage.sky.slots, shapes);
    try writer.put(stage.blinks.count(), shapes);
    var blinks = stage.blinks.iterator();
    while (blinks.next()) |blink| {
        try writer.put(blink.key_ptr.*, shapes);
        try writer.put(blink.value_ptr.*, shapes);
    }
}

/// A stage that lives in the reader's arena.
pub fn read(reader: *wire.Reader, shapes: anytype) wire.Error!Stage {
    comptime std.debug.assert(@typeInfo(Stage).@"struct".field_names.len == sent_fields.len + 4);
    var stage: Stage = .{ .arena = reader.arena };
    inline for (sent_fields) |name| @field(stage, name) = try reader.get(@FieldType(Stage, name), shapes);
    stage.sky.slots = try reader.get(@TypeOf(stage.sky.slots), shapes);
    for (0..try reader.get(u32, shapes)) |_| {
        const group = try reader.get(u8, shapes);
        try stage.blinks.put(stage.arena, group, try reader.get(Stage.Blink, shapes));
    }
    return if (isValid(&stage)) stage else error.BadMessage;
}

/// Whether every body referred to exists.
fn isValid(stage: *const Stage) bool {
    const count = stage.bodies.items.len;
    if (count == 0) return false;
    for (stage.bodies.items) |*body| {
        for (body.members.items) |member| if (member >= count) return false;
        if (body.attached_to) |other| if (other >= count) return false;
        if (body.facing) |facing| if (facing.goal == .body and facing.goal.body >= count) return false;
    }
    for (stage.tweens.items) |tween| if (tween.body >= count) return false;
    for (stage.tours.items) |tour| if (tour.body >= count or tour.stops.items.len == 0) return false;
    return true;
}
