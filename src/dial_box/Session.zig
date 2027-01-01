//! One connection to the dial box: turns the dials of the program by the
//! bytes that arrive, and says when the box needs `init_command`. It needs
//! it at first, after a byte that belongs to no report, and when a dial
//! sends a report for each count, which a box does that was switched off
//! and on.
const protocol = @import("../constants/dial_box.zig");
const dial_count = @import("../constants/dials.zig").count;
const Input = @import("../show/dials/Input.zig");
const Decoder = @import("Decoder.zig");

const Session = @This();

/// The reports of one dial since `start_ms`.
const ReportWindow = struct { start_ms: u64 = 0, count: usize = 0 };

decoder: Decoder = .{},
windows: [dial_count]ReportWindow = @splat(.{}),
init_needed: bool = true,
/// When `init_command` was last sent; null if never.
last_init_ms: ?u64 = null,

/// `now_ms` is in milliseconds, from any moment.
pub fn handleBytes(session: *Session, bytes: []const u8, now_ms: u64, input: *Input) void {
    for (bytes) |byte| switch (session.decoder.push(byte)) {
        .incomplete => {},
        .invalid => session.init_needed = true,
        .report => |report| {
            input.add(report.dial, report.counts, protocol.counts_per_turn);
            const window = &session.windows[report.dial];
            if (now_ms - window.start_ms >= protocol.report_window_ms) window.* = .{ .start_ms = now_ms };
            window.count += 1;
            if (window.count > protocol.max_reports_per_window) session.init_needed = true;
        },
    };
}

/// A read ended without bytes.
pub fn handleTimeout(session: *Session) void {
    if (session.decoder.reset()) session.init_needed = true;
}

/// True if `init_command` must be sent now; it then counts as sent.
pub fn shouldSendInit(session: *Session, now_ms: u64) bool {
    if (!session.init_needed) return false;
    if (session.last_init_ms) |then| if (now_ms - then < protocol.init_interval_ms) return false;
    session.init_needed = false;
    session.last_init_ms = now_ms;
    session.windows = @splat(.{});
    return true;
}
