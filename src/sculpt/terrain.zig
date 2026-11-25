//! Wall meshes grown from moon.map: the fields of sim/terrain.zig lifted into cliffs and kiln masonry, in 12x12 chunks.
//! `zig build` reruns this only when the map or this file changes. Nothing here knows where a wall is.
const std = @import("std");
const T = @import("../sim/terrain.zig");
const s = @import("sdf.zig");
const sk = @import("../skeleton.zig");
const style = @import("../style.zig");
const assets = @import("../assets.zig");
const Vec2 = @import("../math.zig").Vec2;
const Meter = @import("meter.zig").Meter;
const V = s.V;
const v = s.v;

const cell: f32 = 0.28;
const span = 50; // cells per chunk side = 14 m
const tall = 34;
const floor_y: f32 = -1.5;
const n = [3]usize{ span + 2, tall, span + 2 };

/// Everything about a column that does not change with height.
const Column = struct { d: f32, g: f32, rise: f32, b: f32, x: f32, y: f32, big: Block = .{}, small: Block = .{}, n1: f32 = 0, n2: f32 = 0 };
/// The stone of a 2D Voronoi a column falls in: its own push, height and tilt, and the distance to its edge.
const Block = struct { a: f32 = 0, b: f32 = 0, tilt: f32 = 0, e: f32 = 1 };
fn block(x: f32, z: f32, freq: f32, salt: f32) Block {
    const qx = x * freq;
    const qz = z * freq;
    const ix = @floor(qx);
    const iz = @floor(qz);
    var f1: f32 = 9;
    var f2: f32 = 9;
    var r: Block = .{};
    for (0..9) |k| {
        const cx = ix + @as(f32, @floatFromInt(k % 3)) - 1;
        const cz = iz + @as(f32, @floatFromInt(k / 3)) - 1;
        const ox = cx + s.hash(cx, cz, salt);
        const oz = cz + s.hash(cz, salt, cx);
        const d = @sqrt((qx - ox) * (qx - ox) + (qz - oz) * (qz - oz));
        if (d < f1) {
            f2 = f1;
            f1 = d;
            r.a = s.hash(cx, salt + 2, cz);
            r.b = s.hash(salt + 5, cz, cx);
            r.tilt = ((qx - ox) * (r.a - 0.5) + (qz - oz) * (r.b - 0.5)) / freq;
        } else f2 = @min(f2, d);
    }
    r.e = (f2 - f1) / freq;
    return r;
}
fn column(x: f32, z: f32) Column {
    const p: Vec2 = .{ .x = x, .y = -z };
    const out = @max(0, @max(@max(-p.x, p.x - T.size), @max(-p.y, p.y - T.size)));
    // Beyond the edge the land keeps climbing, then breaks up.
    const far = out * 0.30 + T.noise(x * 0.11, z * 0.11) * @min(out, 6) * 0.9;
    var c: Column = .{ .d = T.wall(p), .g = T.floor(p), .rise = T.rise(p) + far, .b = T.built(p) * s.smooth(1, 0, out), .x = x, .y = z };
    if (out > 10) c.d = 9; // lost in the night anyway
    if (c.d > 1.6) return c;
    c.n1 = T.noise(x * 0.35 + 3, z * 0.35);
    c.n2 = T.noise(x * 1.1, z * 1.1 + 17);
    if (c.b < 0.99) {
        const wx = x + c.n2 * 0.25;
        const wz = z + T.noise(x * 0.9 + 50, z * 0.9) * 0.3;
        c.big = block(wx, wz, 0.46, 1);
        c.small = block(wx, wz, 0.95, 7);
    }
    return c;
}
fn dist(c: Column, y: f32) f32 {
    if (c.d > 1.6) return c.d - 0.9;
    const h = y - c.g;
    const n3 = T.noise(c.x * 2.6 + 9, c.y * 2.6 + y * 1.3);
    // Wild walls read in three plain shapes: a soft mound, a step of turf, and boulders gathered in a few places on top.
    const n2 = c.n2;
    const swell = c.n1 * 0.45;
    const mound_top = c.rise * (0.30 + 0.10 * c.n1);
    const mound = s.smax(c.d + 0.08 + n2 * 0.22 + @max(h, 0) * 0.16, (h - mound_top) * 0.9, 0.42);
    const step_top = c.rise * 0.50 + c.n1 * 0.30;
    const step = s.smax(c.d + 1.05 + swell + @max(h, 0) * 0.12, (h - step_top) * 0.9, 0.36);
    // Where boulders gather (a slow mask), each voronoi stone stands by itself: own height, own lean, wide clean gaps.
    const gather = s.smooth(-0.12, 0.10, T.noise(c.x * 0.15 + 31, c.y * 0.15 + 7));
    const pick = c.big.a;
    const top = c.rise * gather * (0.34 + 0.78 * pick * pick) + c.big.tilt * 0.75;
    const gap = (0.20 - c.big.e * 0.5);
    const stone = s.smax(s.smax(c.d + 0.16 + (c.big.b - 0.5) * 0.55 + @max(h, 0) * 0.11, gap, 0.16), (h - top) * 0.85, 0.22);
    const small_top = c.rise * gather * (0.12 + 0.26 * c.small.b) + c.small.tilt * 0.5;
    const small = s.smax(s.smax(c.d - 0.02 + c.small.a * 0.5 + @max(h, 0) * 0.2, 0.14 - c.small.e * 0.5, 0.12), (h - small_top) * 0.85, 0.16);
    const wild = @min(s.smin(mound, step, 0.30), @min(stone, small));
    if (c.b < 0.01) return wild;
    // Masonry. Two families by region: terraces that step back, and dragon kilns with a barrel roof. Some corners have fallen in.
    const kind = T.noise(c.x * 0.05 + 12, c.y * 0.05 + 4);
    const fallen = s.smooth(0.20, 0.32, T.noise(c.x * 0.16 + 60, c.y * 0.16)) * s.smooth(1.8, 0.2, -c.d);
    const rise = @round(c.rise / 0.8) * 0.8 * (1 - fallen * 0.62);
    const n4 = T.noise(@floor(c.x / 1.1) * 3.1, @floor(c.y / 1.1) * 5.7);
    const notch = if (n4 > 0.33) @as(f32, 0.42) else 0;
    const cap = s.smooth(rise * 0.55 - 0.30, rise * 0.55 - 0.26, h) * s.smooth(rise * 0.55 + 0.02, rise * 0.55 - 0.02, h) * 0.16;
    const foot = s.smooth(0.46, 0.34, h) * 0.20;
    const rough = n3 * (0.02 + 0.4 * fallen) + fallen * h * 0.35;
    const face = c.d + h * 0.03 - cap - foot + 0.04 + rough;
    const low = s.smax(face, h - rise * 0.55 + notch * s.smooth(1.2, 0.3, -c.d) + n4 * 0.10, 0.14);
    const tier = s.smax(c.d + 0.95 + rough, h - rise, 0.14);
    const vault = s.smax(face, (h - rise * (0.50 + 0.62 * @sqrt(std.math.clamp(-c.d / 2.6, 0, 1))) - 0.05 * s.smooth(0.10, 0.16, @abs(@mod(c.x * 0.7071 + c.y * 0.7071, 2.3) - 1.15))) * 0.8, 0.14);
    const cut = if (kind > 0.0) vault else @min(low, tier);
    return wild + (cut - wild) * c.b;
}
fn f(p: V) f32 {
    return dist(column(p.x, p.z), p.y);
}

const Out = struct { verts: std.ArrayList(sk.Vertex) = .empty, idx: std.ArrayList(u32) = .empty };

fn chunk(gpa: std.mem.Allocator, out: *Out, cx: usize, cy: usize) !void {
    const ox = -assets.chunk_margin + @as(f32, @floatFromInt(cx)) * assets.chunk_m - cell;
    const oz = -(-assets.chunk_margin + @as(f32, @floatFromInt(cy + 1)) * assets.chunk_m) - cell;
    const grid = try gpa.alloc(f32, n[0] * n[1] * n[2]);
    defer gpa.free(grid);
    const ids = try gpa.alloc(u32, grid.len);
    defer gpa.free(ids);
    @memset(ids, std.math.maxInt(u32));
    const at = struct {
        fn a(x: usize, y: usize, z: usize) usize {
            return (z * n[1] + y) * n[0] + x;
        }
    }.a;
    const pos = struct {
        fn a(o0: f32, o2: f32, x: f32, y: f32, z: f32) V {
            return v(o0 + x * cell, floor_y + y * cell, o2 + z * cell);
        }
    }.a;
    var any = false;
    for (0..n[2]) |z| for (0..n[0]) |x| {
        const q = pos(ox, oz, @floatFromInt(x), 0, @floatFromInt(z));
        const c = column(q.x, q.z);
        for (0..n[1]) |y| {
            const d = dist(c, floor_y + @as(f32, @floatFromInt(y)) * cell);
            grid[at(x, y, z)] = if (y == n[1] - 1) @max(d, 0.01) else d;
            any = any or d < 0;
        }
    };
    if (!any) return;
    for (0..n[2] - 1) |z| for (0..n[1] - 1) |y| for (0..n[0] - 1) |x| {
        var c: [8]f32 = undefined;
        var mask: u8 = 0;
        for (0..8) |k| {
            c[k] = grid[at(x + (k & 1), y + (k >> 1 & 1), z + (k >> 2))];
            if (c[k] < 0) mask |= @as(u8, 1) << @intCast(k);
        }
        if (mask == 0 or mask == 255) continue;
        var sum = v(0, 0, 0);
        var cnt: f32 = 0;
        for (0..8) |a| for ([_]usize{ 1, 2, 4 }) |bit| {
            const b = a | bit;
            if (b == a or (c[a] < 0) == (c[b] < 0)) continue;
            const t = c[a] / (c[a] - c[b]);
            const pa = v(@floatFromInt(a & 1), @floatFromInt(a >> 1 & 1), @floatFromInt(a >> 2));
            const pb = v(@floatFromInt(b & 1), @floatFromInt(b >> 1 & 1), @floatFromInt(b >> 2));
            sum = sum.add(pa.add(pb.sub(pa).mul(t)));
            cnt += 1;
        };
        const m = sum.mul(1 / cnt);
        const p = pos(ox, oz, @as(f32, @floatFromInt(x)) + m.x, @as(f32, @floatFromInt(y)) + m.y, @as(f32, @floatFromInt(z)) + m.z);
        ids[at(x, y, z)] = @intCast(out.verts.items.len);
        try out.verts.append(gpa, vertex(p));
    };
    for (1..n[2] - 1) |z| for (1..n[1] - 1) |y| for (1..n[0] - 1) |x| {
        const d0 = grid[at(x, y, z)];
        const axes = [3][3]usize{ .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0, 0, 1 } };
        for (axes, 0..) |ax, ai| {
            const d1 = grid[at(x + ax[0], y + ax[1], z + ax[2])];
            if ((d0 < 0) == (d1 < 0)) continue;
            const b1 = axes[(ai + 1) % 3];
            const b2 = axes[(ai + 2) % 3];
            const q = [4]u32{ ids[at(x, y, z)], ids[at(x - b1[0], y - b1[1], z - b1[2])], ids[at(x - b1[0] - b2[0], y - b1[1] - b2[1], z - b1[2] - b2[2])], ids[at(x - b2[0], y - b2[1], z - b2[2])] };
            for (q) |i| {
                if (i == std.math.maxInt(u32)) break;
            } else {
                const order: [6]u8 = if (d0 < 0) .{ 0, 1, 2, 0, 2, 3 } else .{ 0, 2, 1, 0, 3, 2 };
                for (order) |o| try out.idx.append(gpa, q[o]);
            }
        }
    };
}

fn u8f(x: f32) u8 {
    return @intFromFloat(std.math.clamp(x, 0, 1) * 255);
}

fn vertex(p: V) sk.Vertex {
    const e = cell * 0.6;
    const g = v(f(p.add(v(e, 0, 0))) - f(p.sub(v(e, 0, 0))), f(p.add(v(0, e, 0))) - f(p.sub(v(0, e, 0))), f(p.add(v(0, 0, e))) - f(p.sub(v(0, 0, e)))).norm();
    var occ: f32 = 0;
    var w: f32 = 1;
    for (1..5) |i| {
        const r = 0.30 * @as(f32, @floatFromInt(i));
        const q = p.add(g.mul(r));
        const c = column(q.x, q.z);
        occ += @max(0, r - @min(dist(c, q.y), @max(q.y - c.g, 0) + 0.10)) / r * w;
        w *= 0.8;
    }
    // Convexity: how much the surface falls away around the point.
    const t1 = (if (@abs(g.y) < 0.9) v(0, 1, 0) else v(1, 0, 0)).cross(g).norm();
    const t2 = g.cross(t1);
    var curv: f32 = 0;
    for ([_]V{ t1, t2, t1.mul(-1), t2.mul(-1) }) |t| curv += f(p.add(t.mul(0.45)));
    const c = column(p.x, p.z);
    const mt = style.materials.get(if (c.b > 0.5) .kiln else .cliff);
    return .{
        .p = .{ p.x, p.y, p.z },
        .n = .{ g.x, g.y, g.z },
        .color = .{ u8f(mt.col[0]), u8f(mt.col[1]), u8f(mt.col[2]), 0 },
        // metal carries "built", unused otherwise by this family
        .mat = .{ u8f(c.b), u8f(mt.rough), u8f(std.math.clamp(1 - occ * 0.40, 0.15, 1)), u8f(std.math.clamp(0.5 + curv / 0.45 * 0.5, 0, 1)) },
        .bones = .{ 0, 0, @intFromEnum(if (c.b > 0.5) style.Mat.kiln else style.Mat.cliff), @intFromEnum(style.Family.rock) },
        .weights = .{ 255, 0, 0, 0 },
    };
}

const total = assets.chunks * assets.chunks;
fn worker(gpa: std.mem.Allocator, outs: []Out, next: *std.atomic.Value(usize), meter: *Meter) void {
    while (!meter.stop.load(.acquire)) {
        const i = next.fetchAdd(1, .monotonic);
        if (i >= total) return;
        chunk(gpa, &outs[i], i % assets.chunks, i / assets.chunks) catch @panic("terrain failed");
        _ = meter.done.fetchAdd(1, .monotonic);
    }
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const path = it.next() orelse return error.MissingOutput;
    var meter: Meter = .{};
    try std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = path, .data = try make(init.gpa, &meter) });
}

/// One mesh per wall chunk as one blob. A stopped meter gives error.Stopped.
pub fn make(gpa: std.mem.Allocator, meter: *Meter) ![]u8 {
    T.ensure();
    var outs: [total]Out = @splat(.{});
    defer for (&outs) |*o| {
        o.verts.deinit(gpa);
        o.idx.deinit(gpa);
    };
    _ = meter.total.fetchAdd(total, .monotonic);
    var next: std.atomic.Value(usize) = .init(0);
    try meter.crew(worker, .{ gpa, &outs, &next, meter });
    if (meter.stop.load(.acquire)) return error.Stopped;
    var heads: [total]sk.Header = undefined;
    var verts: std.ArrayList(sk.Vertex) = .empty;
    defer verts.deinit(gpa);
    var idx: std.ArrayList(u32) = .empty;
    defer idx.deinit(gpa);
    for (&outs, &heads) |*o, *h| {
        const base: u32 = @intCast(verts.items.len);
        h.* = .{ .first_index = @intCast(idx.items.len), .index_count = @intCast(o.idx.items.len), .first_vertex = base, .vertex_count = @intCast(o.verts.items.len) };
        try verts.appendSlice(gpa, o.verts.items);
        for (o.idx.items) |i| try idx.append(gpa, i + base);
    }
    return std.mem.concat(gpa, u8, &.{ std.mem.sliceAsBytes(heads[0..]), std.mem.sliceAsBytes(verts.items), std.mem.sliceAsBytes(idx.items) });
}

/// Height of the wall surface at a point (its floor when open). Vegetation stands on this.
pub fn topAt(p: Vec2) f32 {
    const c = column(p.x, -p.y);
    var y = c.g + @max(c.rise, 0) * 1.3 + 1.6;
    while (y > c.g) : (y -= 0.06) if (dist(c, y) < 0) return y;
    return c.g;
}
