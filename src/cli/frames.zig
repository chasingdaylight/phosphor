//! Finished frames: drawn on the GPU or the processor, and written as PNG
//! files on several cores.
const std = @import("std");
const Gpu = @import("../gpu/Gpu.zig");
const Buffer = @import("../gpu/Buffer.zig");
const Dome = @import("../gpu/Dome.zig");
const Pipelines = @import("../gpu/Pipelines.zig");
const Image = @import("../render/Image.zig");
const Raster = @import("../render/Raster.zig");
const Lids = @import("../gpu/cover.zig").Lids;
const png = @import("../render/png.zig");
const tone = @import("../render/tone.zig");

/// Four bytes per pixel: blue, green, red, and one unused.
pub const Rows = struct {
    pixels: []const u8,
    width: usize,

    pub fn row(rows: *const Rows, y: u32, rgb: []u8) void {
        const from = rows.pixels[y * rows.width * 4 ..][0 .. rows.width * 4];
        for (0..rows.width) |x| rgb[3 * x ..][0..3].* = .{ from[4 * x + 2], from[4 * x + 1], from[4 * x] };
    }
};

/// Turns the marks of a raster into pixels.
pub const Maker = union(enum) {
    gpu: OnGpu,
    processor: OnProcessor,

    const OnGpu = struct { gpu: Gpu, pipelines: Pipelines, dome: Dome, readback: Buffer };
    const OnProcessor = struct { gpa: std.mem.Allocator, image: Image, look: tone.Look, table: tone.Table };

    pub fn initGpu(raster: *const Raster) Gpu.Error!Maker {
        var gpu: Gpu = try .init(false);
        errdefer gpu.deinit();
        var pipelines: Pipelines = try .init(&gpu, raster.io);
        errdefer pipelines.deinit(&gpu);
        var dome: Dome = try .init(&gpu, raster, false);
        errdefer dome.deinit(&gpu);
        var readback: Buffer = .{ .use = .download };
        try readback.reserve(&gpu, dome.picture.byteCount());
        return .{ .gpu = .{ .gpu = gpu, .pipelines = pipelines, .dome = dome, .readback = readback } };
    }

    pub fn initProcessor(gpa: std.mem.Allocator, size: u32, look: tone.Look) error{OutOfMemory}!Maker {
        return .{ .processor = .{ .gpa = gpa, .image = try .init(gpa, size), .look = look, .table = .init(look) } };
    }

    pub fn deinit(maker: *Maker) void {
        switch (maker.*) {
            .gpu => |*it| {
                it.readback.deinit(&it.gpu);
                it.dome.deinit(&it.gpu);
                it.pipelines.deinit(&it.gpu);
                it.gpu.deinit();
            },
            .processor => |*it| it.image.deinit(it.gpa),
        }
    }

    pub fn title(maker: *const Maker) []const u8 {
        return switch (maker.*) {
            .gpu => |*it| it.gpu.title(),
            .processor => "the processor",
        };
    }

    /// Fills `pixels` in the layout of `Rows`.
    pub fn render(maker: *Maker, raster: *Raster, look: tone.Look, lids: Lids, pixels: []u8) Gpu.Error!void {
        switch (maker.*) {
            .gpu => |*it| {
                _ = try it.gpu.begin();
                try it.dome.draw(&it.gpu, &it.pipelines, raster, look, .round, lids);
                it.dome.picture.copyTo(&it.gpu, &it.readback);
                try it.gpu.submit(&.{}, &.{});
                try it.gpu.wait();
                @memcpy(pixels, it.readback.bytes[0..pixels.len]);
            },
            .processor => |*it| {
                raster.finish(&it.image, .round);
                it.image.shade(lids);
                if (!std.meta.eql(it.look, look)) {
                    it.look = look;
                    it.table = .init(look);
                }
                for (it.image.energy, 0..) |energy, i| {
                    const rgb = it.table.of(energy);
                    pixels[4 * i ..][0..4].* = .{ rgb[2], rgb[1], rgb[0], 0 };
                }
            },
        }
    }
};

/// A raster and what turns it into pixels: the GPU if wanted and available.
pub const Studio = struct {
    raster: Raster,
    maker: Maker,
    /// Why the GPU is not used.
    gpu_error: ?Gpu.Error = null,

    pub fn init(gpa: std.mem.Allocator, io: std.Io, size: u32, look: tone.Look, gpu: bool) error{OutOfMemory}!Studio {
        var gpu_error: ?Gpu.Error = null;
        if (gpu) {
            var raster: Raster = .collector(gpa, io, size);
            if (Maker.initGpu(&raster)) |maker| return .{ .raster = raster, .maker = maker } else |err| gpu_error = err;
            raster.deinit();
        }
        var raster: Raster = try .init(gpa, io, size);
        errdefer raster.deinit();
        return .{ .raster = raster, .maker = try .initProcessor(gpa, size, look), .gpu_error = gpu_error };
    }

    pub fn deinit(studio: *Studio) void {
        studio.maker.deinit();
        studio.raster.deinit();
    }

    pub fn render(studio: *Studio, look: tone.Look, lids: Lids, pixels: []u8) Gpu.Error!void {
        return studio.maker.render(&studio.raster, look, lids, pixels);
    }
};

/// Frames being written, each by its own task.
pub const Writer = struct {
    const Slot = struct {
        pixels: []u8,
        name: []const u8 = "",
        task: ?std.Io.Future(WriteError!void) = null,
    };
    const WriteError = std.Io.Writer.Error || std.Io.File.OpenError || error{OutOfMemory};

    gpa: std.mem.Allocator,
    io: std.Io,
    size: u32,
    slots: []Slot,
    next: usize = 0,

    /// Up to `count` frames can wait.
    pub fn init(gpa: std.mem.Allocator, io: std.Io, size: u32, count: usize) error{OutOfMemory}!Writer {
        const slots = try gpa.alloc(Slot, @max(count, 1));
        errdefer gpa.free(slots);
        for (slots, 0..) |*slot, i| {
            errdefer for (slots[0..i]) |made| gpa.free(made.pixels);
            slot.* = .{ .pixels = try gpa.alloc(u8, @as(usize, size) * size * 4) };
        }
        return .{ .gpa = gpa, .io = io, .size = size, .slots = slots };
    }

    /// Call `finish` first; unfinished files are dropped.
    pub fn deinit(writer: *Writer) void {
        for (writer.slots) |*slot| {
            if (slot.task) |*task| task.cancel(writer.io) catch {};
            writer.gpa.free(slot.pixels);
        }
        writer.gpa.free(writer.slots);
    }

    /// Waits for room for the next frame.
    pub fn nextPixels(writer: *Writer) WriteError![]u8 {
        const slot = &writer.slots[writer.next];
        if (slot.task) |*task| {
            defer slot.task = null;
            try task.await(writer.io);
        }
        return slot.pixels;
    }

    /// Starts writing what was put in `nextPixels`. `name` must live until it is done.
    pub fn submit(writer: *Writer, name: []const u8) void {
        const slot = &writer.slots[writer.next];
        slot.name = name;
        slot.task = writer.io.async(write, .{ writer.gpa, writer.io, name, slot.pixels, writer.size });
        writer.next = (writer.next + 1) % writer.slots.len;
    }

    pub fn finish(writer: *Writer) WriteError!void {
        for (0..writer.slots.len) |_| {
            _ = try writer.nextPixels();
            writer.next = (writer.next + 1) % writer.slots.len;
        }
    }

    fn write(gpa: std.mem.Allocator, io: std.Io, name: []const u8, pixels: []const u8, size: u32) WriteError!void {
        var file = try std.Io.Dir.cwd().createFile(io, name, .{});
        defer file.close(io);
        var buffer: [1 << 16]u8 = undefined;
        var out = file.writerStreaming(io, &buffer);
        const rows: Rows = .{ .pixels = pixels, .width = size };
        try png.encode(gpa, &out.interface, size, size, &rows);
        try out.interface.flush();
    }
};
