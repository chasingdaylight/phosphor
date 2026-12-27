//! Numbers as the Digistar's programs read them: as much of the text as
//! makes a number, whatever comes after it.
const std = @import("std");

/// Reads numbers one after the other: `-4.950.05` is two.
pub const Scanner = struct {
    text: []const u8,
    at: usize = 0,

    /// Null at the end and at what is no number.
    pub fn next(scanner: *Scanner) ?f64 {
        const text = scanner.text;
        while (scanner.at < text.len and isBlank(text[scanner.at])) scanner.at += 1;
        const start = scanner.at;
        var i = start;
        if (i < text.len and (text[i] == '-' or text[i] == '+')) i += 1;
        const whole = digits(text, i);
        i += whole;
        var fraction: usize = 0;
        if (i < text.len and text[i] == '.') {
            fraction = digits(text, i + 1);
            i += 1 + fraction;
        }
        if (whole + fraction == 0) return null;
        if (i < text.len and (text[i] == 'e' or text[i] == 'E')) {
            var k = i + 1;
            if (k < text.len and (text[k] == '-' or text[k] == '+')) k += 1;
            const power = digits(text, k);
            if (power > 0) i = k + power;
        }
        scanner.at = i;
        return std.fmt.parseFloat(f64, text[start..i]) catch null;
    }
};

fn isBlank(c: u8) bool {
    return c == ' ' or c == '\t';
}

fn digits(text: []const u8, from: usize) usize {
    var i = from;
    while (i < text.len and std.ascii.isDigit(text[i])) i += 1;
    return i - @min(from, i);
}

test Scanner {
    const cases = [_]struct { []const u8, []const f64 }{
        .{ "1 -2.5\t.5 1e3", &.{ 1, -2.5, 0.5, 1000 } },
        .{ "-4.950.05 7", &.{ -4.95, 0.05, 7 } },
        .{ "1*000000 2", &.{1} },
        .{ "1.0P", &.{1} },
        .{ "2e 3", &.{2} },
        .{ "1.", &.{1} },
        .{ "-", &.{} },
    };
    for (cases) |case| {
        var scanner: Scanner = .{ .text = case[0] };
        for (case[1]) |value| try std.testing.expectEqual(value, scanner.next().?);
        try std.testing.expectEqual(null, scanner.next());
    }
}
