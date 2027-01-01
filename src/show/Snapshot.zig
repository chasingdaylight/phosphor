//! The state of a player at one moment, to return to later. It owns its
//! copies, so dropping it frees them. Texts, scripts, and shapes are shared
//! with the player: they never change, and they live as long as it does.
const std = @import("std");
const deep_copy = @import("deep_copy.zig");
const Body = @import("Body.zig");
const Player = @import("Player.zig");
const Script = @import("Script.zig");
const Stage = @import("Stage.zig");
const vec = @import("../render/vec.zig");

const Snapshot = @This();

const Field = struct { of: type, name: []const u8 };

/// Not part of a snapshot: a restore leaves these as they are.
pub const excluded = [_]Field{
    // The allocators: a restore allocates from them.
    .{ .of = Player, .name = "arena" },
    .{ .of = Stage, .name = "arena" },
    // Shared with the program. It only grows, and its shapes never change.
    .{ .of = Player, .name = "library" },
    // Set by the program, not by shows.
    .{ .of = Player, .name = "site" },
    .{ .of = Player, .name = "holds" },
    .{ .of = Player, .name = "wall" },
    // The reader in the background: what it hands on is input to the show.
    .{ .of = Player, .name = "ahead" },
    // Records what comes in from outside.
    .{ .of = Player, .name = "journal" },
    // An output: whoever follows the stage needs all of it after a restore.
    .{ .of = Stage, .name = "record" },
};

/// Part of a snapshot, but not copied by the types.
const by_hand = [_]Field{
    // It only grows, so its length is enough.
    .{ .of = Player, .name = "messages" },
    // Only the points in use are kept.
    .{ .of = Body, .name = "trail" },
};

/// Kept as they are, pointers included: what they point to never changes.
const shared = [_]type{ []const u8, *const Body.Shape, Script };

comptime {
    for (excluded ++ by_hand) |field| {
        if (!@hasField(field.of, field.name)) @compileError("no such field: " ++ @typeName(field.of) ++ "." ++ field.name);
    }
}

fn listed(comptime fields: []const Field, comptime T: type, comptime name: []const u8) bool {
    @setEvalBranchQuota(10_000);
    for (fields) |field| if (field.of == T and std.mem.eql(u8, field.name, name)) return true;
    return false;
}

/// Whether a field is not part of a snapshot.
pub fn isExcluded(comptime T: type, comptime name: []const u8) bool {
    return listed(&excluded, T, name);
}

const rules = struct {
    pub fn skips(comptime T: type, comptime name: []const u8) bool {
        return isExcluded(T, name) or listed(&by_hand, T, name);
    }

    pub fn shares(comptime T: type) bool {
        for (shared) |Shared| if (T == Shared) return true;
        return false;
    }
};

const copies = deep_copy.Deep(rules);

/// The points of the trail of a body, from the oldest, and the show time of
/// the last.
const Trace = struct { body: u32, points: []vec.Vec, newest: f64 };

/// The copied fields of the player; the others are not valid.
state: Player,
/// How many messages there were.
messages: usize,
/// In the order of the bodies.
trails: std.ArrayList(Trace) = .empty,

pub fn take(gpa: std.mem.Allocator, player: *const Player) error{OutOfMemory}!Snapshot {
    var snapshot: Snapshot = .{ .state = copies.blank(Player), .messages = player.messages.items.len };
    errdefer snapshot.deinit(gpa);
    try copies.assign(gpa, Player, &snapshot.state, player);
    for (player.stage.bodies.items, 0..) |*body, index| {
        const trail = &(body.trail orelse continue);
        try snapshot.trails.ensureUnusedCapacity(gpa, 1);
        const points = try gpa.alloc(vec.Vec, trail.count);
        for (points, 0..) |*point, i| point.* = trail.at(i);
        snapshot.trails.appendAssumeCapacity(.{ .body = @intCast(index), .points = points, .newest = trail.newest });
    }
    return snapshot;
}

pub fn deinit(snapshot: *Snapshot, gpa: std.mem.Allocator) void {
    copies.free(gpa, Player, &snapshot.state);
    for (snapshot.trails.items) |trace| gpa.free(trace.points);
    snapshot.trails.deinit(gpa);
    snapshot.* = undefined;
}

/// A state that owns nothing, for `restore` to build in.
pub fn blank() Player {
    return copies.blank(Player);
}

/// A stage that owns nothing, for `copyStage` to build in. Its arena must
/// be set before it is used.
pub fn blankStage() Stage {
    return copies.blank(Stage);
}

/// Makes `to` a copy of `from` by the same rules, from `allocator`: the
/// arena, the record, and the trails of `to` stay as they are. So it is for
/// stages that leave no trails.
pub fn copyStage(allocator: std.mem.Allocator, to: *Stage, from: *const Stage) error{OutOfMemory}!void {
    try copies.assign(allocator, Stage, to, from);
}

/// Whether a `T` has parts that a restore leaves as they are.
fn hasPreserved(comptime T: type) bool {
    if (@typeInfo(T) != .@"struct" or deep_copy.listOf(T) != null or deep_copy.mapOf(T) != null) return false;
    @setEvalBranchQuota(10_000);
    const info = @typeInfo(T).@"struct";
    for (info.field_names, info.field_types) |name, Part| {
        if (isPreserved(T, name) or hasPreserved(Part)) return true;
    }
    return false;
}

fn isPreserved(comptime T: type, comptime name: []const u8) bool {
    return isExcluded(T, name) or (T == Player and std.mem.eql(u8, name, "messages"));
}

/// Swaps all that a snapshot covers.
fn exchange(comptime T: type, a: *T, b: *T) void {
    if (comptime !hasPreserved(T)) return std.mem.swap(T, a, b);
    inline for (@typeInfo(T).@"struct".field_names) |name| {
        if (comptime !isPreserved(T, name)) exchange(@FieldType(T, name), &@field(a, name), &@field(b, name));
    }
}

/// Returns the player it was taken from to that moment. The new state is
/// built in `restore_buffer`, from the arena of the player, and then changes places
/// with the old one, whose memory the next restore uses again. So the
/// snapshot may be dropped after this, and after an error the player is as
/// it was. `MessagesGone` if the player has fewer messages than it had then.
pub fn restore(snapshot: *const Snapshot, player: *Player, restore_buffer: *Player) error{ OutOfMemory, MessagesGone }!void {
    if (player.messages.items.len < snapshot.messages) return error.MessagesGone;
    try copies.assign(player.arena, Player, restore_buffer, &snapshot.state);
    var next: usize = 0;
    for (restore_buffer.stage.bodies.items, 0..) |*body, index| {
        const traces = snapshot.trails.items;
        if (next == traces.len or traces[next].body != index) {
            body.trail = null;
            continue;
        }
        if (body.trail == null) body.trail = try .init(player.arena);
        body.trail.?.refill(traces[next].points, traces[next].newest);
        next += 1;
    }
    exchange(Player, player, restore_buffer);
    player.messages.shrinkRetainingCapacity(snapshot.messages);
    // The folder of live commands follows the library, as in `resettle`.
    player.runners.items[Player.live].where.real_folder = player.library.root;
}

/// About how much memory it takes.
pub fn bytes(snapshot: *const Snapshot) usize {
    var sum: usize = @sizeOf(Snapshot) + copies.size(Player, &snapshot.state);
    sum += snapshot.trails.capacity * @sizeOf(Trace);
    for (snapshot.trails.items) |trace| sum += trace.points.len * @sizeOf(vec.Vec);
    return sum;
}
