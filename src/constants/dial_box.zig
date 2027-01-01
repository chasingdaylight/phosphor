//! The SunDials dial box on a serial line, for `../dial_box/`. The line and
//! the reports are as the Solaris manual page bd(7M) describes them. The
//! commands and the numbers below them were measured on a box of the model
//! DLS80-1012; `docs/dial-box.md` has the measurements.

/// 9,600 baud, 8 data bits, no parity, 1 stop bit.
pub const baud = 9600;
pub const data_bits = 8;

/// A report is three bytes: the dial, then how far it turned as a signed
/// number, high byte first. Clockwise is positive.
pub const report_length = 3;
/// The first byte of a report: this plus the dial, from 0 down the left
/// column and then down the right.
pub const first_dial_byte = 0x80;

/// Makes the box send the sum of the counts of a moving dial about 30 times
/// a second, in place of one report for each count. The box does not reply,
/// and it forgets the command when switched off.
pub const init_command = [_]u8{ 0x90, 0x00, 0x0A };
/// Makes the box test itself. One that works replies with
/// `self_test_reply`, and then reports no turns until `reset_command`.
pub const self_test_command = [_]u8{ 0x10, 0x00, 0x00 };
pub const self_test_reply = [_]u8{ 0x01, 0x02 };
/// Puts the box back to how it is after switching on.
pub const reset_command = [_]u8{ 0x1F, 0x00, 0x00 };

pub const counts_per_turn = 256;

/// A report with more counts is noise; the most seen in one was 13.
pub const max_report_counts = 1024;

/// A read without bytes ends after this long, so that the reader can be
/// stopped. A report that is not complete by then is dropped.
pub const read_timeout_ms = 100;
pub const write_timeout_ms = 500;
/// How long the reply to `self_test_command` may take; ours took 0.2 s.
pub const self_test_timeout_ms = 1000;
/// `init_command` is sent again no sooner than this.
pub const init_interval_ms = 1000;
/// A port that cannot be opened is tried again after this long.
pub const retry_interval_ms = 1000;

/// More reports of one dial within `report_window_ms` mean that the box
/// sends one for each count: it was switched off and on. A box after
/// `init_command` sends three or four.
pub const report_window_ms = 100;
pub const max_reports_per_window = 6;

/// The highest port number, `COM256`.
pub const max_port_number = 256;
pub const port_prefix = "COM";
