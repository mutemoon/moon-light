const std = @import("std");
const T = @import("../sim/terrain.zig");
const sk = @import("../skeleton.zig");
const assets = @import("../assets.zig");
const Vec2 = @import("math").Vec2;
const Meter = @import("meter.zig").Meter;
const params = @import("../arch/params.zig");
const chunker = @import("../arch/chunker.zig");
const world = @import("../arch/world.zig");

const total = assets.chunks * assets.chunks;

pub fn main(init: std.process.Init) !void {
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const path = it.next() orelse return error.MissingOutput;
    var meter: Meter = .{};
    try std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = path, .data = try make(init.gpa, &meter) });
}

pub fn make(gpa: std.mem.Allocator, meter: *Meter) ![]u8 {
    T.ensure();
    _ = meter.total.fetchAdd(total, .monotonic);
    const cfg = params.load(gpa);
    var grid = chunker.ChunkGrid.init(gpa);
    defer grid.deinit();

    try world.compile(gpa, &grid, cfg);
    if (meter.stop.load(.acquire)) return error.Stopped;

    var heads: [total]sk.Header = undefined;
    var verts: std.ArrayList(sk.Vertex) = .empty;
    defer verts.deinit(gpa);
    var idx: std.ArrayList(u32) = .empty;
    defer idx.deinit(gpa);
    for (&grid.chunks, &heads) |*cm, *h| {
        const base: u32 = @intCast(verts.items.len);
        h.* = .{
            .first_index = @intCast(idx.items.len),
            .index_count = @intCast(cm.idx.items.len),
            .first_vertex = base,
            .vertex_count = @intCast(cm.verts.items.len),
        };
        try verts.appendSlice(gpa, cm.verts.items);
        for (cm.idx.items) |i| try idx.append(gpa, i + base);
        _ = meter.done.fetchAdd(1, .monotonic);
    }
    return std.mem.concat(gpa, u8, &.{
        std.mem.sliceAsBytes(heads[0..]),
        std.mem.sliceAsBytes(verts.items),
        std.mem.sliceAsBytes(idx.items),
    });
}

pub fn topAt(p: Vec2) f32 {
    const g = T.floor(p);
    const d = T.wall(p);
    if (d >= 0) return g;
    if (T.built(p) > 0.38) return g + 2.55;
    const out = @max(0.0, @max(@max(-p.x, p.x - T.size), @max(-p.y, p.y - T.size)));
    if (out > 0.5 or -d > 2.6) return g;
    return g + 1.85;
}
