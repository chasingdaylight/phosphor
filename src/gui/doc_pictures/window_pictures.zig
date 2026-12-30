//! The pictures of the window and its panes. Every crop and label is
//! placed by the boxes that the panes themselves are drawn in.
const std = @import("std");
const Box = @import("../Box.zig");
const DialChoice = @import("../DialChoice.zig");
const DomeClock = @import("../DomeClock.zig");
const Session = @import("Session.zig");
const LabeledPicture = @import("LabeledPicture.zig");
const dials_constants = @import("../../constants/dials.zig");
const doc_pictures_constants = @import("../../constants/doc_pictures.zig");
const ButtonBox = @import("../../show/ButtonBox.zig");

const Error = Session.Error;
const row = doc_pictures_constants.label.row;

/// What is typed for the list of the command window; short forms, to show
/// that the list follows them too.
const typed_text = "adj star ";

/// The whole window, with the names of its parts.
pub fn window(session: *Session) Error!LabeledPicture {
    try session.typeText(typed_text);
    const canvas = try session.window();
    try session.eraseTyped(typed_text.len);
    const screen = &session.app.screen.?;
    var sheet: LabeledPicture = try .cut(canvas, canvas.bounds(), .{});
    const below = 3 * screen.font.height;
    sheet.labelAt("Dome master", belowTop(screen.dome, below));
    sheet.labelAt("Theater view", belowTop(screen.theater, below));
    // Between the second and the third row of buttons.
    const first = screen.buttons.cellAt(0, 1);
    const last = screen.buttons.cellAt(3, 2);
    sheet.labelAt("Button box", .{ .x = @divTrunc(first.x + last.right(), 2), .y = @divTrunc(first.bottom() + last.y, 2) });
    const switch_box = screen.dials.switchBox();
    sheet.labelAt("Dials", .{ .x = screen.dials.box.x + 4 * screen.font.width, .y = LabeledPicture.middle(switch_box).y });
    sheet.labelAt("Inspector", aboveBottom(screen.inspector.box, below));
    // Right of the list.
    const console = screen.console.box;
    sheet.labelAt("Command window", .{ .x = console.right() - @divTrunc(console.width, 4), .y = console.bottom() - below });
    sheet.labelAt("Messages", LabeledPicture.middle(screen.messages.box));
    const bar = LabeledPicture.middle(screen.status.box);
    sheet.labelWithLines("Status bar", .{ .x = screen.messages.box.x + @divTrunc(screen.messages.box.width, 2), .y = screen.status.box.y - row }, &.{.{ .x = screen.messages.box.x + @divTrunc(screen.messages.box.width, 3), .y = bar.y }});
    return sheet;
}

/// A point in the middle of a box, `by` pixels below its top.
fn belowTop(box: Box, by: i32) LabeledPicture.Point {
    return .{ .x = LabeledPicture.middle(box).x, .y = box.y + by };
}

/// The same above its bottom.
fn aboveBottom(box: Box, by: i32) LabeledPicture.Point {
    return .{ .x = LabeledPicture.middle(box).x, .y = box.bottom() - by };
}

/// The dome master, with what each clock tells.
pub fn clocks(session: *Session) Error!LabeledPicture {
    const canvas = try session.window();
    const screen = &session.app.screen.?;
    var sheet: LabeledPicture = try .cut(canvas, screen.dome, .{});
    const sync = clockTextBox(screen.clocks.getPtrConst(.sync));
    const render = clockTextBox(screen.clocks.getPtrConst(.render));
    const sky = clockTextBox(screen.clocks.getPtrConst(.sky));
    const line_length = 2 * row;
    {
        const label = "Time code that the show follows";
        const to = LabeledPicture.edge(sync, .right);
        sheet.labelWithLines(label, .{ .x = to.x + line_length + @divTrunc(sheet.widthOf(label), 2), .y = to.y }, &.{to});
    }
    {
        const label = "Time code of the pictures";
        sheet.labelWithLines(label, .{ .x = render.x + @divTrunc(sheet.widthOf(label), 2), .y = render.y - line_length }, &.{LabeledPicture.edge(render, .top)});
    }
    {
        const label = "Date and time of the sky";
        sheet.labelWithLines(label, .{ .x = sky.right() - @divTrunc(sheet.widthOf(label), 2), .y = sky.y - line_length }, &.{LabeledPicture.edge(sky, .top)});
    }
    return sheet;
}

/// Where the words of a clock are in its box.
fn clockTextBox(clock: *const DomeClock) Box {
    var lines: i32 = if (clock.kind == .sky) 1 else 0;
    var longest: usize = 0;
    var parts = std.mem.splitScalar(u8, clock.text(), '\n');
    while (parts.next()) |part| {
        lines += 1;
        longest = @max(longest, part.len);
    }
    const width = @as(i32, @intCast(longest)) * clock.font.width;
    const height = lines * clock.font.height;
    return .{
        .x = if (clock.kind == .sky) clock.box.right() - clock.gap - width else clock.box.x + clock.gap,
        .y = clock.box.bottom() - clock.gap - height,
        .width = width,
        .height = height,
    };
}

/// The row of the step buttons and the jog wheel, in a pause.
pub fn stepping(session: *Session) Error!LabeledPicture {
    _ = try session.app.show_history.submit(.{ .system = .pause });
    const canvas = try session.window();
    _ = try session.app.show_history.submit(.{ .system = .pause });
    const screen = &session.app.screen.?;
    const steps = &screen.steps;
    const messages = screen.messages.box;
    // The title row of the messages, as high as the wheel needs.
    const part: Box = .{ .x = messages.x, .y = messages.y, .width = messages.width, .height = steps.wheel.bottom() - messages.y + steps.gap };
    var sheet: LabeledPicture = try .cut(canvas, part, .{ .bottom = row });
    const back = steps.buttonBox(false);
    sheet.labelOnSide("Back", .bottom, LabeledPicture.outsideEdge(back, .bottom), -back.width);
    sheet.labelOnSide("Forward", .bottom, LabeledPicture.outsideEdge(steps.buttonBox(true), .bottom), 0);
    sheet.labelOnSide("Jog wheel", .bottom, LabeledPicture.middle(steps.wheel), 2 * steps.wheel.width);
    return sheet;
}

/// The button box, with the buttons beside it and the row of the levels.
pub fn buttonBox(session: *Session) Error!LabeledPicture {
    const canvas = try session.window();
    const pane = &session.app.screen.?.buttons;
    const first = pane.cellAt(0, 0);
    // Room at the sides for the two labels above.
    var sheet: LabeledPicture = try .cut(canvas, pane.box, .{ .left = first.width, .top = row, .right = first.width, .bottom = row });
    const buttons_center_x = @divTrunc(first.x + pane.cellAt(3, 0).right(), 2);
    sheet.labelOnSide("Buttons of the show", .top, .{ .x = buttons_center_x, .y = first.y }, -first.width);
    const side_cell = pane.sideCell(0, 0);
    sheet.labelOnSide("Projector, show, and lights", .top, .{ .x = @divTrunc(side_cell.x + pane.sideCell(1, 0).right(), 2), .y = side_cell.y }, first.width);
    sheet.labelOnSide("Previous level", .bottom, LabeledPicture.outsideEdge(pane.levelCell(0, 0), .bottom), 0);
    // The 16th button and the arrow do the same.
    const last = pane.cellOf(ButtonBox.count);
    sheet.labelOnSideAll("Next level", .bottom, &.{ LabeledPicture.outsideEdge(pane.levelCell(3, 3), .bottom), LabeledPicture.edge(last, .right) }, 2 * first.width);
    return sheet;
}

/// The dials, with the menu and the value of each.
pub fn dialPane(session: *Session) Error!LabeledPicture {
    const canvas = try session.window();
    const pane = &session.app.screen.?.dials;
    const left = 4 * row;
    var sheet: LabeledPicture = try .cut(canvas, pane.box, .{ .left = left, .top = row, .bottom = row });
    {
        // Left of the switch, so that the line slants.
        const label = "All dials on or off";
        sheet.labelOnSide(label, .top, LabeledPicture.edge(pane.switchBox(), .left), -@divTrunc(sheet.widthOf(label), 2) - row);
    }
    sheet.labelOnSide("What it turns", .left, LabeledPicture.edge(pane.menuBox(0), .left), 0);
    sheet.labelOnSide("Value", .left, LabeledPicture.edge(pane.valueBox(1), .left), 0);
    sheet.labelOnSide("Dial", .bottom, LabeledPicture.middle(pane.knobBox(dials_constants.rows - 1)), 0);
    return sheet;
}

/// The dials with the list of one menu open.
pub fn dialMenu(session: *Session) Error!LabeledPicture {
    const player = session.app.player;
    {
        const pane = &session.app.screen.?.dials;
        pane.choice = DialChoice.init(&player.devices.dials, &player.stage, 0);
    }
    const canvas = try session.window();
    const pane = &session.app.screen.?.dials;
    const list = pane.listBox() orelse pane.box;
    pane.choice = null;
    const bottom = @min(@max(pane.box.bottom(), list.bottom() + pane.gap), @as(i32, @intCast(canvas.height)));
    return .cut(canvas, .{ .x = pane.box.x, .y = pane.box.y, .width = pane.box.width, .height = bottom - pane.box.y }, .{});
}

/// The command window, with the list of what can come next.
pub fn commandWindow(session: *Session) Error!LabeledPicture {
    try session.typeText(typed_text);
    const canvas = try session.window();
    try session.eraseTyped(typed_text.len);
    const box = session.app.screen.?.console.box;
    return .cut(canvas, box, .{});
}

/// The inspector with its menu open.
pub fn inspector(session: *Session) Error!LabeledPicture {
    {
        const pane = &session.app.screen.?.inspector;
        pane.list = .{ .highlighted = @backingInt(pane.kind) };
    }
    const open_canvas = try session.window();
    const pane = &session.app.screen.?.inspector;
    const list = if (pane.list) |it| it.box else pane.choice;
    pane.list = null;
    const bottom = @min(list.bottom() + pane.gap, pane.box.bottom());
    const part: Box = .{ .x = pane.box.x, .y = pane.box.y, .width = pane.box.width, .height = bottom - pane.box.y };
    // The menu hides what is shown, so the pane is there twice.
    var sheet: LabeledPicture = try .cut(open_canvas, part, .{ .left = part.width + row });
    errdefer sheet.deinit();
    sheet.paste(try session.window(), part, .{ .x = 0, .y = 0 });
    return sheet;
}
