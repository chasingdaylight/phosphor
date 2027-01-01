//! `phosphor facts`: what another program must know to work with this one, as
//! JSON. The Blender add-on asks for it, so that it has no copies that could
//! differ.
const std = @import("std");
const beam = @import("../constants/beam.zig");
const theater = @import("../constants/theater.zig");
const message = @import("../link/message.zig");

pub const command = "facts";
pub const usage =
    \\usage: phosphor facts
    \\  Prints, as JSON, the numbers of the messages of `phosphor renderer`
    \\  and the beam of a new theater with the ranges of its settings.
    \\
;

pub fn run(out: *std.Io.Writer) std.Io.Writer.Error!void {
    try out.print(
        \\{{"record": {d},
        \\ "ask": {{"model": {d}, "show": {d}, "frame": {d}}},
        \\ "refused": {d},
        \\ "answers": {{"model": {d}, "show": {d}, "frame": {d}}},
        \\ "beam": {{"brightness": {d}, "least_brightness": {d}, "most_brightness": {d},
        \\  "width": {d}, "least_width": {d}, "most_width": {d},
        \\  "saturation": {d}, "most_saturation": {d}}}}}
        \\
    , .{
        message.Records.parts,
        number(message.ToRenderer, .model),
        number(message.ToRenderer, .show),
        number(message.ToRenderer, .frame),
        number(message.FromRenderer, .refused),
        number(message.FromRenderer, .model),
        number(message.FromRenderer, .show),
        number(message.FromRenderer, .picture),
        theater.defaults.brightness,
        theater.min.percent,
        theater.max.percent,
        theater.defaults.beam,
        @round(100 * beam.min_width),
        @round(100 * beam.max_width),
        theater.defaults.saturation,
        theater.max.share,
    });
}

fn number(comptime Message: type, tag: std.meta.Tag(Message)) u32 {
    return @backingInt(tag);
}
