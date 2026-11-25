//! Everything that stands still on the land, grown from moon.map with a fixed seed: groves on the walls, scrub at their
//! feet, reeds in the brush, and the marked set pieces. Built once at start; drawn by view.zig.
const std = @import("std");
const math = @import("math.zig");
const map = @import("sim/map.zig");
const assets = @import("assets.zig");
const walls = @import("sculpt/terrain.zig");
const T = map.terrain;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;

pub const Item = struct { asset: assets.Asset, p: Vec2, y: f32, yaw: f32, s: Vec3 };
pub const Lamp = struct { p: Vec2, team: u8 };
pub var items: std.ArrayList(Item) = .empty;
/// Items of chunk i are items[first[i]..first[i + 1]].
pub var first: [assets.chunks * assets.chunks + 1]u32 = @splat(0);
pub var lamps: std.ArrayList(Lamp) = .empty;

fn rnd(a: i32, b: i32, c: i32) f32 {
    var x: u64 = @bitCast(@as(i64, a) * 73856093 + @as(i64, b) * 19349663 + @as(i64, c) * 83492791 + @as(i64, @trunc(T.seed)) * 2654435761);
    x ^= x >> 30;
    x *%= 0xBF58476D1CE4E5B9;
    x ^= x >> 27;
    x *%= 0x94D049BB133111EB;
    x ^= x >> 31;
    return @as(f32, @floatFromInt(x % 65536)) / 65536;
}

fn chunkOf(p: Vec2) ?usize {
    const x = (p.x + assets.chunk_margin) / assets.chunk_m;
    const y = (p.y + assets.chunk_margin) / assets.chunk_m;
    if (x < 0 or y < 0 or x >= assets.chunks or y >= assets.chunks) return null;
    return @as(usize, @intFromFloat(y)) * assets.chunks + @as(usize, @intFromFloat(x));
}

const Bins = struct {
    gpa: std.mem.Allocator,
    l: [assets.chunks * assets.chunks]std.ArrayList(Item) = @splat(.empty),
    fn put(b: *Bins, a: assets.Asset, p: Vec2, y: f32, yaw: f32, k: f32, tall: f32) void {
        const c = chunkOf(p) orelse return;
        b.l[c].append(b.gpa, .{ .asset = a, .p = p, .y = y, .yaw = yaw, .s = .init(k, k * tall, k) }) catch {};
    }
};

pub fn build(gpa: std.mem.Allocator) !void {
    if (items.items.len > 0) return;
    T.ensure();
    var b: Bins = .{ .gpa = gpa };
    grove(&b);
    reeds(&b);
    setPieces(gpa, &b);
    for (&b.l, 0..) |*l, i| {
        first[i] = @intCast(items.items.len);
        try items.appendSlice(gpa, l.items);
        l.deinit(gpa);
    }
    first[b.l.len] = @intCast(items.items.len);
}
pub fn deinit(gpa: std.mem.Allocator) void {
    items.deinit(gpa);
    lamps.deinit(gpa);
    items = .empty;
    lamps = .empty;
}

const step: f32 = 1.1;
fn grove(b: *Bins) void {
    const n: i32 = @trunc((T.size + 18) / step);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{
                .x = -9 + (@as(f32, @floatFromInt(i)) + 0.15 + 0.7 * rnd(i, j, 1)) * step,
                .y = -9 + (@as(f32, @floatFromInt(j)) + 0.15 + 0.7 * rnd(i, j, 2)) * step,
            };
            const d = T.wall(p);
            const r = rnd(i, j, 3);
            const yaw = rnd(i, j, 4) * std.math.tau;
            const size = rnd(i, j, 5);
            // Woods gather and leave bald rock between: one low-frequency mask decides both.
            const wood = T.noise(p.x * 0.085 + 40, p.y * 0.085) + T.noise(p.x * 0.21, p.y * 0.21 + 70) * 0.45;
            if (d > 0) { // open ground: scrub and stones only against the wall, off the roads
                if (d < 0.55 and wood > 0.0 and r < 0.30 and T.laneAt(p) < 0.05 and T.pave(p) < 0.05 and T.water(p) > 0.6) {
                    if (T.built(p) > 0.5 or r < 0.10) b.put(if (r < 0.10) .saggar else .rubble, p, T.floor(p) - 0.06, yaw, 0.42 + size * 0.45, 1) else b.put(.bush, p, T.floor(p) - 0.05, yaw, 0.45 + size * 0.35, 0.9);
                }
                continue;
            }
            const deep = -d;
            const built = T.built(p);
            const y = walls.topAt(p);
            // Nothing may hide a fighter standing behind it.
            const cap = 0.30 + deep * 0.42;
            if (built > 0.5) {
                if (deep > 1.7 and rnd(i, j, 8) < 0.022) {
                    b.put(.flue, p, y - 0.25, yaw * 0.06 + 0.785, 1.0 + size * 0.5, 1 + 0.35 * r);
                } else if (wood > 0.05 and r < 0.20 and deep > 0.4) b.put(.bush, p, y - 0.06, yaw, @min(cap, 0.5 + size * 0.5), 1) else if (wood > 0.12 and r > 0.88 and deep > 1.0) b.put(.pine_b, p, y - 0.1, yaw, @min(cap, 0.8 + size * 0.4), 1) else if (wood < -0.12 and r > 0.40 and r < 0.52 and deep > 0.35) b.put(if (r < 0.46) .saggar else .rubble, p, y - 0.08, yaw, @min(cap + 0.2, 0.45 + size * 0.5), 1);
                continue;
            }
            const border = deep > 3.4;
            const need: f32 = if (border) -0.22 else -0.16;
            if (wood > need and deep > 0.55) {
                if (r < 0.16) b.put(.bush, p, y - 0.06, yaw, @min(cap, 0.5 + size * 0.6), 1) else if (r < 0.74) {
                    const k = @min(cap + (if (border) @as(f32, 0.4) else 0.1), 0.55 + size * size * 0.85);
                    b.put(if (rnd(i, j, 6) < 0.6) .pine_a else .pine_b, p, y - 0.12, yaw, k, 0.9 + 0.35 * rnd(i, j, 7));
                }
            } else if (wood < -0.18 and r < 0.10 and deep > 0.5) {
                b.put(if (r < 0.05) .rock_a else .rubble, p, y - 0.05, yaw, @min(cap, 0.4 + size * 0.5), 1);
            }
        }
    }
}

fn reeds(b: *Bins) void {
    const gap: f32 = 0.50;
    const n: i32 = @trunc(T.size / gap);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{ .x = (@as(f32, @floatFromInt(i)) + rnd(i, j, 11)) * gap, .y = (@as(f32, @floatFromInt(j)) + rnd(i, j, 12)) * gap };
            const d = T.brush(p);
            if (d > 0.05 or T.wall(p) < 0.15) continue;
            const k = 0.72 + 0.5 * rnd(i, j, 13) * T.smooth(0.1, -1.0, d) + T.noise(p.x * 0.5, p.y * 0.5) * 0.3;
            b.put(.reed, p, T.floor(p) - 0.03, rnd(i, j, 14) * std.math.tau, k, 1.0 + 0.25 * rnd(i, j, 15));
        }
    }
}

/// Walks downhill in wall distance so marked pieces sit on walls wherever the map moves them.
fn onto(p0: Vec2, want: f32) Vec2 {
    var p = p0;
    for (0..40) |_| {
        const d = T.wall(p);
        if (@abs(d - want) < 0.12) break;
        const e: f32 = 0.4;
        const g: Vec2 = .{ .x = T.wall(p.add(.{ .x = e })) - T.wall(p.sub(.{ .x = e })), .y = T.wall(p.add(.{ .y = e })) - T.wall(p.sub(.{ .y = e })) };
        p = p.add(g.norm().mul(std.math.clamp(want - d, -0.3, 0.3)));
    }
    return p;
}

fn setPieces(gpa: std.mem.Allocator, b: *Bins) void {
    for (map.spots, 0..) |s, si| for (0..2) |t| {
        const team: u8 = @intCast(t);
        const p0 = map.forTeam(s.p, team).mul(1 / map.unit_per_m);
        const id: i32 = @intCast(si);
        const r = rnd(id, 5, 21);
        const turn: f32 = if (team == 0) 0 else std.math.pi;
        const yaw = r * std.math.tau + turn;
        switch (s.kind) {
            'L' => {
                const p = if (T.wall(p0) < 0.4) onto(p0, 0.45) else p0;
                lamps.append(gpa, .{ .p = p, .team = team }) catch {};
            },
            'P' => {
                const p = onto(p0, -1.0);
                b.put(.pine_a, p, walls.topAt(p) - 0.1, yaw, 1.25 + 0.4 * r, 1.15);
            },
            'R' => {
                const p = onto(p0, -0.5);
                b.put(.rock_a, p, walls.topAt(p) - 0.3, yaw, 0.95 + 0.5 * r, 1.0);
            },
            'J' => {
                const p = onto(p0, -0.2);
                b.put(.jar, p, T.floor(p) - 0.05, yaw, 0.8 + 0.35 * r, 1);
            },
            'S' => {
                const p = onto(p0, -0.9);
                b.put(.saggar, p, walls.topAt(p) - 0.06, yaw, 0.8 + 0.3 * r, 1);
                b.put(.saggar, p.add(Vec2.fromAngle(yaw).mul(1.3)), T.floor(p), yaw + 2, 0.5, 0.8);
            },
            'K' => { // faces out of the wall
                const p = onto(p0, -0.12);
                const e: f32 = 0.5;
                const g: Vec2 = .{ .x = T.wall(p.add(.{ .x = e })) - T.wall(p.sub(.{ .x = e })), .y = T.wall(p.add(.{ .y = e })) - T.wall(p.sub(.{ .y = e })) };
                b.put(.mouth, p, T.floor(p), g.angle(), 1.25, 1.1);
            },
            'c', 'b', 'r' => { // camp dressing: offset, never on the spot itself
                const big = s.kind != 'c';
                const o = onto(p0, 0.5);
                b.put(if (s.kind == 'r') .saggar else .rock_b, o, T.floor(o) - 0.08, yaw, if (big) 0.75 else 0.5, 1);
                if (big) {
                    const q = p0.add(Vec2.fromAngle(yaw).mul(0.6));
                    b.put(.rubble, q, T.floor(q) - 0.2, yaw, 0.9, 0.6);
                }
            },
            else => {},
        }
    };
}
