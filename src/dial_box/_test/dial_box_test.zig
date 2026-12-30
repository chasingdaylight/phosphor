const std = @import("std");
const protocol = @import("../../constants/dial_box.zig");
const Input = @import("../../show/dials/Input.zig");
const Decoder = @import("../Decoder.zig");
const Session = @import("../Session.zig");
const port_name = @import("../port_name.zig");
const self_test = @import("../self_test.zig");

const testing = std.testing;

/// Parts of a turn, as `Input` keeps them.
fn turned(input: *Input, dial: usize) i64 {
    return input.pending_turns[dial].load(.monotonic);
}

const count = (1 << 16) / protocol.counts_per_turn;

test "dial box: reports are decoded, and other bytes are invalid" {
    var decoder: Decoder = .{};
    try testing.expectEqual(Decoder.Result.invalid, decoder.push(0x5A));
    try testing.expectEqual(Decoder.Result.incomplete, decoder.push(0x80));
    try testing.expectEqual(Decoder.Result.incomplete, decoder.push(0x00));
    try testing.expectEqual(Decoder.Report{ .dial = 0, .counts = 13 }, decoder.push(0x0D).report);
    // Counterclockwise, on the last dial; the bytes of a number may look
    // like a first byte.
    for ([_]u8{ 0x87, 0xFF }) |byte| try testing.expectEqual(Decoder.Result.incomplete, decoder.push(byte));
    try testing.expectEqual(Decoder.Report{ .dial = 7, .counts = -124 }, decoder.push(0x84).report);
    try testing.expectEqual(Decoder.Result.invalid, decoder.push(0x88));
    // Too far for one report.
    for ([_]u8{ 0x81, 0x40 }) |byte| try testing.expectEqual(Decoder.Result.incomplete, decoder.push(byte));
    try testing.expectEqual(Decoder.Result.invalid, decoder.push(0x00));
    // Half a report, then a timeout.
    try testing.expect(!decoder.reset());
    _ = decoder.push(0x82);
    try testing.expect(decoder.reset());
    try testing.expectEqual(Decoder.Result.invalid, decoder.push(0x01));
}

test "dial box: the dials turn, and the init command is sent when needed" {
    var input: Input = .{};
    var session: Session = .{};
    // At first.
    try testing.expect(session.shouldSendInit(5000));
    try testing.expect(!session.shouldSendInit(5001));
    // A box after the init command: a report every 33 ms, here from two
    // dials.
    var now: u64 = 5010;
    for (0..40) |_| {
        session.handleBytes(&.{ 0x80, 0x00, 0x04, 0x85, 0xFF, 0xFE }, now, &input);
        now += 33;
    }
    try testing.expectEqual(40 * 4 * count, turned(&input, 0));
    try testing.expectEqual(-40 * 2 * count, turned(&input, 5));
    try testing.expect(!session.shouldSendInit(now));
    // Switched off and on, it sends each count, in whatever chunks the
    // computer reads.
    session.handleBytes(&.{ 0x83, 0x00, 0x01 }, now, &input);
    for (0..protocol.max_reports_per_window) |_| session.handleBytes(&.{ 0x83, 0x00, 0x01 }, now + 16, &input);
    try testing.expectEqual((protocol.max_reports_per_window + 1) * count, turned(&input, 3));
    try testing.expect(session.shouldSendInit(now + 20));
    // Not again within the interval, whatever arrives.
    session.handleBytes(&.{0x00}, now + 30, &input);
    try testing.expect(!session.shouldSendInit(now + 900));
    try testing.expect(session.shouldSendInit(now + 20 + protocol.init_interval_ms));
    // A report cut short by a timeout.
    session.handleBytes(&.{ 0x80, 0x00 }, now + 5000, &input);
    try testing.expect(!session.shouldSendInit(now + 5001));
    session.handleTimeout();
    try testing.expect(session.shouldSendInit(now + 5100));
    session.handleBytes(&.{ 0x00, 0x80, 0x00, 0x01 }, now + 9000, &input);
    try testing.expectEqual((40 * 4 + 1) * count, turned(&input, 0));
}

test "dial box: the reply to the self-test" {
    try testing.expect(self_test.containsReply(&.{ 0x01, 0x02 }));
    try testing.expect(self_test.containsReply(&.{ 0x80, 0x00, 0x01, 0x01, 0x02 }));
    for ([_][]const u8{ "", &.{0x01}, &.{ 0x02, 0x01 }, &.{0x5A} }) |bytes| try testing.expect(!self_test.containsReply(bytes));
}

test "dial box: the names of the ports" {
    try testing.expectEqual(3, port_name.parse("COM3").?);
    try testing.expectEqual(256, port_name.parse("com256").?);
    for ([_][]const u8{ "", "COM", "COM0", "COM03", "COM257", "COM3 ", "LPT1", "3", "COM-1", "COM99999999" }) |text| try testing.expect(port_name.parse(text) == null);
    var buffer: [port_name.max_length]u8 = undefined;
    try testing.expectEqualStrings("COM256", port_name.format(&buffer, 256));
}
