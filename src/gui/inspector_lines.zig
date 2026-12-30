//! The lines of the inspector pane, for `InspectorPane.zig`: what plays, what is
//! drawn in each frame, the objects of each file, the state of the show, and
//! what is kept to step back.
const std = @import("std");
const Player = @import("../show/Player.zig");
const ShowHistory = @import("../show/History.zig");
const Runner = @import("../show/Runner.zig");
const tree_lines = @import("tree_lines.zig");
const Frame = @import("../show/Action.zig").Frame;

/// One frame alone follows `frames`, which shows them all.
pub const Kind = enum { playing, frames, stellar, obstinate, galactic, precess, objects, status, history };

pub fn nameOf(kind: Kind) []const u8 {
    return switch (kind) {
        .playing => "Playing",
        .frames => "Frames",
        .stellar => "Stellar",
        .obstinate => "Obstinate",
        .galactic => "Galactic",
        .precess => "Precess",
        .objects => "Objects",
        .status => "Status",
        .history => "History",
    };
}

/// The frame that a view is about alone; these are indented in the menu.
pub fn frameOf(kind: Kind) ?Frame {
    return switch (kind) {
        .stellar => .stellar,
        .obstinate => .obstinate,
        .galactic => .galactic,
        .precess => .precess,
        .playing, .frames, .objects, .status, .history => null,
    };
}

fn kindOf(frame: Frame) Kind {
    return switch (frame) {
        .stellar => .stellar,
        .obstinate => .obstinate,
        .galactic => .galactic,
        .precess => .precess,
    };
}

/// What only the window knows.
pub const WindowState = struct {
    /// The label of the renderer button; its lines are joined.
    renderer: []const u8 = "",
    /// Pictures per second.
    rate: f64 = 0,
    /// What lets the show step back; null if nothing does.
    show_history: ?*const ShowHistory = null,
};

fn megabytes(bytes: usize) f64 {
    return @as(f64, @floatFromInt(bytes)) / (1 << 20);
}

/// Lines kept; what is beyond is left out.
const max_lines = 512;
/// Files looked at for the tree of those playing, counted from the newest.
const max_runners = 4096;

pub const Lines = struct {
    text: [1 << 15]u8 = undefined,
    ends: [max_lines]u32 = undefined,
    /// Bytes of each line that are in bold; none if empty.
    bolds: [max_lines][2]u16 = undefined,
    /// Lines that say only that there is nothing.
    faint: [max_lines]bool = undefined,
    count: usize = 0,

    pub fn get(lines: *const Lines, index: usize) []const u8 {
        return lines.text[if (index == 0) 0 else lines.ends[index - 1]..lines.ends[index]];
    }

    pub fn fill(lines: *Lines, kind: Kind, player: *const Player, window_state: WindowState) void {
        var out: std.Io.Writer = .fixed(&lines.text);
        lines.count = 0;
        // A full buffer ends the list.
        (switch (kind) {
            .playing => lines.writePlaying(&out, player),
            .frames => lines.writeFrames(&out, player),
            .stellar, .obstinate, .galactic, .precess => lines.writeFrame(&out, player, frameOf(kind).?, ""),
            .objects => lines.writeObjects(&out, player),
            .status => lines.writeStatus(&out, player, window_state),
            .history => lines.writeHistory(&out, player, window_state.show_history),
        }) catch {};
    }

    /// What is kept to step a paused show back, and each snapshot, newest
    /// first.
    fn writeHistory(lines: *Lines, out: *std.Io.Writer, player: *const Player, show_history: ?*const ShowHistory) std.Io.Writer.Error!void {
        const history = show_history orelse return lines.add(out, "No history is kept here", .{});
        const marks = history.marks.items;
        if (marks.len == 0) return lines.add(out, "Nothing is kept yet", .{});
        try lines.add(out, "Begins at {d:.1} s, show time {d:.1} s: {s}", .{ marks[0].at, marks[0].now, switch (history.why) {
            .start => "program start",
            .reset => "reset",
            .taken_over => "renderer taken over",
            .settings => "settings changed",
        } });
        const mebi = 1 << 20;
        try lines.add(out, "Snapshots: {d}, {d:.1} of {d:.0} MiB", .{ marks.len, megabytes(history.snapshotBytes()), history.rules.snapshot_bytes / mebi });
        try lines.add(out, "First snapshot: {d:.1} MiB", .{megabytes(marks[0].bytes)});
        const journal = &history.journal;
        try lines.add(out, "Journal: {d} pictures, {d} inputs, {d:.1} MiB", .{ journal.times.items.len, journal.entries.items.len, megabytes(journal.bytes()) });
        try lines.add(out, "Can step back over {d:.1} s", .{history.endTime() - history.startTime()});
        const pictures_back = journal.times.items.len - history.place.pictures;
        if (pictures_back == 0) try lines.add(out, "At the end of the journal", .{}) else try lines.add(out, "{d} picture{s} back, {d:.2} s", .{ pictures_back, if (pictures_back == 1) "" else "s", history.endTime() - player.time });
        var index = marks.len;
        while (index > 0) {
            index -= 1;
            const mark = marks[index];
            try lines.add(out, "  {d:.1} s, show time {d:.1} s, {d:.0} KiB", .{ mark.at, mark.now, @as(f64, @floatFromInt(mark.bytes)) / 1024 });
        }
    }

    fn add(lines: *Lines, out: *std.Io.Writer, comptime format: []const u8, args: anytype) std.Io.Writer.Error!void {
        if (lines.count == max_lines) return error.WriteFailed;
        try out.print(format, args);
        lines.ends[lines.count] = @intCast(out.buffered().len);
        lines.bolds[lines.count] = .{ 0, 0 };
        lines.faint[lines.count] = false;
        lines.count += 1;
    }

    pub fn isFaint(lines: *const Lines, index: usize) bool {
        return lines.faint[index];
    }

    pub fn boldOf(lines: *const Lines, index: usize) [2]usize {
        return .{ lines.bolds[index][0], lines.bolds[index][1] };
    }

    /// Deeper levels are drawn without the lines of those above.
    const Rails = [64]bool;

    /// Makes the last of these words in the newest line bold.
    fn setBold(lines: *Lines, substring: []const u8) void {
        const line = lines.get(lines.count - 1);
        const at = std.mem.findLast(u8, line, substring) orelse return;
        lines.bolds[lines.count - 1] = .{ @intCast(at), @intCast(at + substring.len) };
    }

    /// The files playing as a tree, newest first: below each file, on lines
    /// of `tree_lines`, are those that it started. A file that has ended is
    /// listed while one that it started plays.
    fn writePlaying(lines: *Lines, out: *std.Io.Writer, player: *const Player) std.Io.Writer.Error!void {
        const runners = player.runners.items;
        // Only the newest are looked at; a file starts after its parent.
        const first = runners.len -| max_runners;
        var listed: [max_runners]bool = undefined;
        var i = runners.len;
        while (i > first) {
            i -= 1;
            listed[i - first] = i != Player.live and !runners[i].done();
        }
        i = runners.len;
        while (i > first) {
            i -= 1;
            const parent = runners[i].parent orelse continue;
            if (listed[i - first] and parent >= first) listed[parent - first] = true;
        }
        var rails: Rails = undefined;
        try lines.writeChildren(out, runners, first, &listed, null, &rails, 0);
        if (lines.count == 0) try lines.add(out, "nothing playing", .{});
    }

    /// `rails` tells for each level above whether a line runs down through it.
    fn writeChildren(lines: *Lines, out: *std.Io.Writer, runners: []const Runner, first: usize, listed: *const [max_runners]bool, parent: ?u32, rails: *Rails, depth: usize) std.Io.Writer.Error!void {
        var next = startedBy(runners, first, listed, parent, runners.len);
        while (next) |i| {
            const runner = runners[i];
            next = startedBy(runners, first, listed, parent, i);
            if (depth > 0) {
                for (rails[0..@min(depth - 1, rails.len)]) |runs| try out.writeAll(if (runs) tree_lines.line_prefix else tree_lines.blank_prefix);
                try out.writeAll(if (next != null) tree_lines.branch_prefix else tree_lines.last_prefix);
                if (depth <= rails.len) rails[depth - 1] = next != null;
            }
            const kind: []const u8 = if (runner.system) "(sys show)" else if (runner.main) "(main)" else "";
            const waits: []const u8 = if (runner.wait_until != null) ", waits for the time code" else "";
            if (runner.done()) {
                try lines.add(out, "{s}: ended", .{runner.name});
            } else {
                try lines.add(out, "{s}: cmd {d}/{d}{s}{s}", .{ runner.name, runner.next + 1, runner.script.cues.len, kind, waits });
                if (runner.main) lines.setBold("(main)");
            }
            try lines.writeChildren(out, runners, first, listed, @intCast(i), rails, depth + 1);
        }
    }

    /// The newest file before `before` that `parent` started, among those shown.
    fn startedBy(runners: []const Runner, first: usize, listed: *const [max_runners]bool, parent: ?u32, before: usize) ?usize {
        var i = before;
        while (i > first) {
            i -= 1;
            if (!listed[i - first]) continue;
            // One whose parent is no longer looked at stands at the top.
            const parent_index = if (runners[i].parent) |it| if (it >= first) it else null else null;
            if (parent_index == parent) return i;
        }
        return null;
    }

    /// What is drawn in each frame.
    fn writeFrames(lines: *Lines, out: *std.Io.Writer, player: *const Player) std.Io.Writer.Error!void {
        for (std.enums.values(Frame)) |frame| {
            try lines.add(out, "{s}", .{nameOf(kindOf(frame))});
            try lines.writeFrame(out, player, frame, "  ");
        }
    }

    /// What is drawn in one frame.
    fn writeFrame(lines: *Lines, out: *std.Io.Writer, player: *const Player, frame: Frame, indent: []const u8) std.Io.Writer.Error!void {
        var any = false;
        for (player.stage.bodies.items) |body| {
            if (body.draw_frame != frame or body.name.len == 0) continue;
            any = true;
            try lines.addBody(out, body, indent);
        }
        if (any) return;
        try lines.add(out, "{s}(nothing drawn)", .{indent});
        lines.faint[lines.count - 1] = true;
    }

    /// The objects that each file declared for itself, then those that all
    /// files share.
    fn writeObjects(lines: *Lines, out: *std.Io.Writer, player: *const Player) std.Io.Writer.Error!void {
        const bodies = player.stage.bodies.items;
        var i = player.runners.items.len;
        while (i > 0) {
            i -= 1;
            var named = false;
            for (bodies) |body| {
                if (body.owner != @as(u32, @intCast(i)) or body.name.len == 0) continue;
                if (!named) try lines.add(out, "{s}", .{if (i == Player.live) "typed commands" else player.runners.items[i].name});
                named = true;
                try lines.addBody(out, body, "  ");
            }
        }
        try lines.add(out, "shared by all files", .{});
        for (bodies) |body| {
            if (body.owner == null and body.name.len > 0 and (!body.builtin or body.shape != null)) try lines.addBody(out, body, "  ");
        }
    }

    fn addBody(lines: *Lines, out: *std.Io.Writer, body: anytype, indent: []const u8) std.Io.Writer.Error!void {
        const frames = if (body.shape) |shape| shape.frames.len else 0;
        if (frames == 0) return lines.add(out, "{s}{s}: no model", .{ indent, body.name });
        if (frames == 1) return lines.add(out, "{s}{s}: 1 model, brightness {d:.0}", .{ indent, body.name, body.values.get(.brightness)[0] });
        try lines.add(out, "{s}{s}: {d} frames, brightness {d:.0}", .{ indent, body.name, frames, body.values.get(.brightness)[0] });
    }

    fn writeStatus(lines: *Lines, out: *std.Io.Writer, player: *const Player, window_state: WindowState) std.Io.Writer.Error!void {
        const stage = &player.stage;
        try lines.add(out, "Show time: {d:.1} s", .{stage.now});
        try lines.add(out, "Date: {d:.5} JED", .{stage.date()});
        try lines.add(out, "Show: {s}", .{if (player.paused) "paused" else if (player.fast_run != null) "runs fast" else if (player.playingCount() > 0) "playing" else "ready"});
        try lines.add(out, "Speed: {d:.3}", .{if (player.paused) 0 else player.speedOf()});
        try lines.add(out, "Update: {d:.0} ms", .{player.update});
        try lines.add(out, "Files playing: {d}", .{player.playingCount()});
        try lines.add(out, "Objects: {d}", .{stage.bodies.items.len});
        try lines.add(out, "Gradual changes: {d}", .{stage.tweens.items.len});
        try lines.add(out, "Beam: {s}", .{if (stage.beam_on) "on" else "off"});
        try lines.add(out, "Lens cover: {s}", .{if (stage.cover.wanted == .closed) "closed" else "open"});
        try lines.add(out, "Messages: {d}", .{player.messages.items.len});
        var label: [32]u8 = undefined;
        const length = @min(label.len, window_state.renderer.len);
        @memcpy(label[0..length], window_state.renderer[0..length]);
        std.mem.replaceScalar(u8, label[0..length], '\n', ' ');
        try lines.add(out, "Renderer: {s}, {d:.0} fps", .{ label[0..length], window_state.rate });
    }
};
