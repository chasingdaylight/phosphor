//! The time code labels on the frames of `phosphor play`, for
//! `../cli/FrameLabels.zig` and `../cli/FrameCodes.zig`, and the list beside
//! the frames.

/// Height of a line as a part of the side of the picture, and its limits in
/// pixels. The longest label then fits beside the dome.
pub const height = 1.0 / 48.0;
pub const least_height = 11;
pub const most_height = 60;
/// In heights of a line: from the edge of the picture, between the two
/// lines, and kept free around the dome.
pub const margin = 0.4;
pub const line_gap = 0.1;
pub const clearance = 0.3;
/// Brightness of the title and of the code, 0 to 255.
pub const title_gray = 130;
pub const code_gray = 215;
/// Characters of the longest code, that at 120 frames per second.
pub const code_columns = 12;
/// The list of the frames with their time codes, in the folder of the frames.
pub const list_name = "frames.csv";
pub const list_heading = "file,show_seconds,render_time_code,sync_time_code\n";
