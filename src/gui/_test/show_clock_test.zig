const std = @import("std");
const show_clock = @import("../show_clock.zig");
const physical = @import("../../constants/physical.zig");

const testing = std.testing;

test "clock: local time of the show date" {
    var buffer: show_clock.Buffer = undefined;
    try testing.expectEqualStrings("December 31, 1999 18:00:00 UTC-6", show_clock.formatWithOffset(&buffer, physical.jdj2k - 0.5, -6 * 3600));
    try testing.expectEqualStrings("January 1, 2000 05:30:00 UTC+5:30", show_clock.formatWithOffset(&buffer, physical.jdj2k - 0.5, 5.5 * 3600));
    try testing.expectEqualStrings("JD 1.000000e300", show_clock.text(&buffer, 1e300, .computer));
    try testing.expect(show_clock.text(&buffer, 0, .computer).len > 0);
}

test "clock: two lines" {
    try testing.expectEqualDeep([3][]const u8{ "06:20:49 UTC-6", "November 20, 1981", "JD 2444928.5" }, show_clock.lines("November 20, 1981 06:20:49 UTC-6\nJD 2444928.5"));
    try testing.expectEqualDeep([3][]const u8{ "", "JD 1.000000e300", "" }, show_clock.lines("JD 1.000000e300"));
    var buffer: show_clock.Buffer = undefined;
    try testing.expect(std.mem.endsWith(u8, show_clock.withJulian(&buffer, physical.jdj2k - 0.5, .computer), "\nJD 2451544.50000"));
    try testing.expectEqualStrings("JD 1.000000e300", show_clock.withJulian(&buffer, 1e300, .computer));
}
