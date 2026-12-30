//! Finds the reports of the dial box in the bytes of the serial line.
const protocol = @import("../constants/dial_box.zig");
const dial_count = @import("../constants/dials.zig").count;

const Decoder = @This();

pub const Report = struct {
    /// From 0, down the left column, then down the right.
    dial: usize,
    /// Clockwise if positive.
    counts: i32,
};

pub const Result = union(enum) {
    /// The report is not complete yet.
    incomplete,
    report: Report,
    /// The byte belongs to no report.
    invalid,
};

/// Bytes of the present report; 0 between reports.
length: usize = 0,
buffer: [protocol.report_length]u8 = undefined,

pub fn push(decoder: *Decoder, byte: u8) Result {
    if (decoder.length == 0 and (byte < protocol.first_dial_byte or byte >= protocol.first_dial_byte + dial_count)) return .invalid;
    decoder.buffer[decoder.length] = byte;
    decoder.length += 1;
    if (decoder.length < protocol.report_length) return .incomplete;
    decoder.length = 0;
    const counts: i16 = @bitCast((@as(u16, decoder.buffer[1]) << 8) | decoder.buffer[2]);
    if (@abs(@as(i32, counts)) > protocol.max_report_counts) return .invalid;
    return .{ .report = .{ .dial = decoder.buffer[0] - protocol.first_dial_byte, .counts = counts } };
}

/// Drops a report that is not complete. True if there was one.
pub fn reset(decoder: *Decoder) bool {
    defer decoder.length = 0;
    return decoder.length > 0;
}
