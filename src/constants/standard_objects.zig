//! The sizes of the standard objects that `../objects/catalog.zig` names.
const physical = @import("physical.zig");
const Disk = @import("../objects/disks.zig").Disk;

pub const plain: Disk = .{ .radius = 1e12, .lines = 25 };
pub const plain_50: Disk = .{ .radius = 1000, .lines = 100 };
pub const plain_100: Disk = .{ .radius = 1000, .lines = 199, .inset = true };
pub const hatched: Disk = .{ .radius = 1000, .lines = 51, .inset = true, .crossed = true };
pub const phased: Disk = .{ .radius = 1e12, .lines = 25, .phased = true };
pub const phased_50: Disk = .{ .radius = 0.5, .lines = 50, .phased = true };
pub const phased_100: Disk = .{ .radius = 0.5, .lines = 100, .phased = true };

/// Of the drawings in `../data/`, in light years.
pub const radius = struct {
    pub const earth = 1.0 / physical.light_year;
    pub const moon = 1;
    pub const milky_way = 31.9;
    pub const nebula = 1000;
    pub const survey = 1e25 / physical.light_year;
    pub const infrared_12 = 1e24 / physical.light_year;
};
