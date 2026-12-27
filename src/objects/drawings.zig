//! What is drawn from data files: each line of the files
//! `../data/*.lines` and `../data/*.dots` is a brightness and
//! pairs of longitude and latitude in degrees; one pair is a dot, more are
//! a line. `../data/sources.md` names what each is made from.
const std = @import("std");
const Model = @import("../model/Model.zig");
const vec = @import("../render/vec.zig");
const Pen = @import("Pen.zig");

pub fn draw(gpa: std.mem.Allocator, data: []const u8, radius: f64) error{OutOfMemory}!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    var lines = std.mem.tokenizeAny(u8, data, "\r\n");
    while (lines.next()) |line| {
        if (line[0] == '#') continue;
        var words = std.mem.tokenizeScalar(u8, line, ' ');
        pen.brightness = @floatCast(number(&words) orelse continue);
        var place = pair(&words, radius) orelse continue;
        var following = pair(&words, radius);
        if (following == null) {
            try pen.dot(place);
            continue;
        }
        try pen.move(place);
        while (following) |next| : (following = pair(&words, radius)) {
            place = next;
            try pen.draw(place);
        }
    }
    return pen.finish();
}

const Words = std.mem.TokenIterator(u8, .scalar);

fn number(words: *Words) ?f64 {
    return std.fmt.parseFloat(f64, words.next() orelse return null) catch null;
}

fn pair(words: *Words, radius: f64) ?vec.Vec {
    const longitude = number(words) orelse return null;
    const latitude = number(words) orelse return null;
    return vec.scale(Pen.direction(std.math.degreesToRadians(longitude), std.math.degreesToRadians(latitude)), radius);
}
