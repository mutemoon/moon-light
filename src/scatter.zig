const std = @import("std");
const math = @import("math");
const map = @import("sim/map.zig");
const assets = @import("assets.zig");
const walls = @import("sculpt/terrain.zig");
const style = @import("style.zig");
const T = map.terrain;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;

pub const Item = struct { asset: assets.Asset, p: Vec2, y: f32, yaw: f32, s: Vec3, hue: [3]f32 = style.gold, vein: f32 = 0 };
pub const Lamp = struct { p: Vec2, team: u8 };
pub var items: std.ArrayList(Item) = .empty;
pub var first: [assets.chunks * assets.chunks + 1]u32 = @splat(0);
pub const Glow = struct { p: Vec2, hot: bool };
pub var glows: std.ArrayList(Glow) = .empty;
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
    if (p.x < -56 or p.y < -56 or p.x > T.size + 56 or p.y > T.size + 56) return null;
    const fx = std.math.clamp((p.x + assets.chunk_margin) / assets.chunk_m, 0.0, @as(f32, assets.chunks) - 0.001);
    const fy = std.math.clamp((p.y + assets.chunk_margin) / assets.chunk_m, 0.0, @as(f32, assets.chunks) - 0.001);
    return @as(usize, @intFromFloat(fy)) * assets.chunks + @as(usize, @intFromFloat(fx));
}

const Bins = struct {
    gpa: std.mem.Allocator,
    l: [assets.chunks * assets.chunks]std.ArrayList(Item) = @splat(.empty),
    fn put(b: *Bins, a: assets.Asset, p: Vec2, y: f32, yaw: f32, k: f32, tall: f32) void {
        b.add(.{ .asset = a, .p = p, .y = y, .yaw = yaw, .s = .init(k, k * tall, k) });
    }
    fn add(b: *Bins, it: Item) void {
        const c = chunkOf(it.p) orelse return;
        b.l[c].append(b.gpa, it) catch {};
    }
};

pub fn build(gpa: std.mem.Allocator) !void {
    if (items.items.len > 0) return;
    T.ensure();
    var b: Bins = .{ .gpa = gpa };
    groups(&b);
    outerRuins(&b);
    surfaceDebris(&b);
    for (&b.l) |*l| for (l.items) |it| if (it.asset == .caps or (it.asset == .bloom and rnd(@intFromFloat(it.p.x * 8), @intFromFloat(it.p.y * 8), 51) < 0.18)) try glows.append(gpa, .{ .p = it.p, .hot = false });
    facing(&b);
    fallen(&b);
    baffles(&b);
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
    glows.deinit(gpa);
    glows = .empty;
    items = .empty;
    lamps = .empty;
}

fn out(p: Vec2) Vec2 {
    const e: f32 = 0.5;
    return .{ .x = T.wall(p.add(.{ .x = e })) - T.wall(p.sub(.{ .x = e })), .y = T.wall(p.add(.{ .y = e })) - T.wall(p.sub(.{ .y = e })) };
}

fn surfaceDebris(b: *Bins) void {
    const gap: f32 = 1.05;
    const n: i32 = @trunc(T.size / gap);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{ .x = (@as(f32, @floatFromInt(i)) + rnd(i, j, 31)) * gap, .y = (@as(f32, @floatFromInt(j)) + rnd(i, j, 32)) * gap };
            const d = T.wall(p);
            if (d < 0.08 or T.pave(p) > 0.05) continue;
            const r = rnd(i, j, 33);
            const size = rnd(i, j, 34);
            const yaw = rnd(i, j, 35) * std.math.tau;
            const y = T.floor(p) - 0.03;
            const w = T.water(p);
            const drift = T.noise(p.x * 0.26 + 21, p.y * 0.26);
            if (w < 0.9) {
                if (w < -1.1) {
                    if (w > -2.3 and drift > 0.22 and r < 0.06) b.put(.lily, p, T.water_level + 0.01, yaw, 0.7 + 0.5 * size, 1);
                } else if (T.laneAt(p) < 0.1 and w > -0.3) {
                    if (drift > 0.18 and r < 0.14) b.put(.rush, p, @max(y, T.water_level - 0.08), out(p).angle(), 0.8 + 0.3 * size, 1) else if (drift < -0.10 and r < 0.10) b.put(.pebbles, p, y - 0.02, yaw, 0.4 + 0.7 * size * size, 1);
                }
                continue;
            }
            const lane = T.laneAt(p);
            if (lane > 0.35 or T.brush(p) < 0.25) continue;
            if (d < 0.85 and r > 0.965) {
                b.put(if (size < 0.52) .stump else .log, p, y, if (size < 0.52) yaw else out(p).angle() + 1.45, 0.65 + 0.35 * rnd(i, j, 36), 1);
            } else if (d < 1.35 and drift > 0.16 and r < 0.08) {
                b.put(.fern, p, y, yaw, 0.6 + 0.6 * size, 1);
            } else if (d < 1.8 and r < 0.09) {
                b.put(if (size < 0.55) .grass else .pebbles, p, y - 0.01, yaw, 0.55 + 0.75 * size * size, 1);
            } else if (d < 1.2 and drift > 0.24 and r < 0.025) {
                b.put(.bloom, p, y, yaw, 0.85 + 0.3 * size, 1);
            }
        }
    }
}

fn facing(b: *Bins) void {
    const gap: f32 = 1.25;
    const n: i32 = @trunc(T.size / gap);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{ .x = (@as(f32, @floatFromInt(i)) + rnd(i, j, 41)) * gap, .y = (@as(f32, @floatFromInt(j)) + rnd(i, j, 42)) * gap };
            const d = T.wall(p);
            if (d < -0.06 or d > 0.24) continue;
            if (T.built(p) > 0.35 or T.water(p) <= 0.6 or T.laneAt(p) > 0.25 or T.brush(p) < 0.25) continue;
            const r = rnd(i, j, 43);
            if (r >= 0.14) continue;
            const size = rnd(i, j, 44);
            const zone = T.noise(p.x * 0.13 + 80, p.y * 0.13) + T.noise(p.x * 0.35, p.y * 0.35 + 12) * 0.4;
            if (zone >= -0.02) continue;
            const face = out(p).angle() + (size - 0.5) * 0.20;
            b.put(.roots, p, T.floor(p) - 0.03, face, 0.65 + 0.42 * size, 1);
        }
    }
}

fn redZone(p: Vec2) bool {
    return (p.x - p.y) * (T.size - p.x - p.y) > 0;
}

fn fallen(b: *Bins) void {
    const beat_: f32 = 8.5;
    const n: i32 = @trunc(T.size / beat_);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            if (rnd(i, j, 71) > 0.12) continue;
            const p0: Vec2 = .{ .x = (@as(f32, @floatFromInt(i)) + 0.2 + 0.6 * rnd(i, j, 72)) * beat_, .y = (@as(f32, @floatFromInt(j)) + 0.2 + 0.6 * rnd(i, j, 73)) * beat_ };
            const d0 = T.wall(p0);
            if (d0 > 2.5 or d0 < -2.5) continue;
            const p = onto(p0, 0.24);
            if (@abs(T.wall(p) - 0.24) > 0.22 or T.rise(p) < 0.7) continue;
            const o = out(p).norm();
            const al: Vec2 = .{ .x = -o.y, .y = o.x };
            const k = 0.92 + 0.26 * rnd(i, j, 74);
            if (@abs(T.wall(p.add(al.mul(1.8 * k))) - 0.24) > 0.55 or @abs(T.wall(p.sub(al.mul(1.8 * k))) - 0.24) > 0.55) continue;
            if (T.laneAt(p) > 0.2 or T.built(p) > 0.35 or T.pave(p) > 0.1 or T.water(p) < 0.8 or T.brush(p) < 0.25) continue;
            const flip: f32 = if (rnd(i, j, 75) < 0.5) 0 else std.math.pi;
            b.put(.trunk, p, T.floor(p) - 0.05 * k, al.angle() + flip, k, 1);
        }
    }
}

const beat: f32 = 5.6;
fn groups(b: *Bins) void {
    const n: i32 = @trunc((T.size + 4) / beat);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p0: Vec2 = .{ .x = -2 + (@as(f32, @floatFromInt(i)) + 0.15 + 0.7 * rnd(i, j, 1)) * beat, .y = -2 + (@as(f32, @floatFromInt(j)) + 0.15 + 0.7 * rnd(i, j, 2)) * beat };
            const d0 = T.wall(p0);
            if (d0 > 1.6 or d0 < -3.4) continue;
            const p = onto(p0, -0.88 - 0.55 * rnd(i, j, 3));
            const d = T.wall(p);
            if (d > -0.35 or T.rise(p) < 0.55) continue;
            const role = rnd(i, j, 4);
            const o = out(p).norm();
            const along: Vec2 = .{ .x = -o.y, .y = o.x };
            group(b, p, o, along, if (rnd(i, j, 5) < 0.5) -1 else 1, role, i, j);
        }
    }
}
fn at(p: Vec2, o: Vec2, along: Vec2, x: f32, y: f32) Vec2 {
    return p.add(along.mul(x)).add(o.mul(y));
}
fn snap45(a: f32) f32 {
    const q = std.math.pi * 0.25;
    return @round(a / q) * q;
}
fn nearCamp(p: Vec2) bool {
    const inv_u: f32 = 1.0 / map.unit_per_m;
    for (map.spots) |s| {
        for (0..2) |t| {
            const cp = map.forTeam(s.p, @intCast(t)).mul(inv_u);
            if (p.dist(cp) < 11.5) return true;
        }
    }
    return false;
}
fn group(b: *Bins, p: Vec2, o: Vec2, al: Vec2, hand: f32, role: f32, i: i32, j: i32) void {
    if (T.built(p) > 0.35) {
        return;
    }
    if (role < 0.62) {
        foot(b, p, o, al, hand, i, j);
    }
    const r = rnd(i, j, 7);
    if (role < 0.36 and r < 0.38) {
        const q = onto(at(p, o, al, hand * 0.9, 0.45), 0.52);
        if (T.wall(q) > 0.28 and T.laneAt(q) < 0.25 and T.pave(q) < 0.08 and T.water(q) > 0.65 and T.brush(q) > 0.25 and nearCamp(q)) {
            const yaw45 = snap45(rnd(i, j, 8) * std.math.tau);
            b.put(.saggar, q, T.floor(q) - 0.04, yaw45, 0.56 + 0.16 * r, 0.95);
        }
    }
}
fn foot(b: *Bins, p: Vec2, o: Vec2, al: Vec2, hand: f32, i: i32, j: i32) void {
    const f = onto(p, 0.35);
    for (0..4) |n_| {
        const n: i32 = @intCast(n_);
        const u_ = rnd(i, j, 60 + n);
        const w = rnd(i, j, 80 + n);
        const q = at(f, o, al, hand * (u_ * u_ * 2.8 - 0.7), w * w * 0.95);
        if (T.wall(q) < 0.12 or T.laneAt(q) > 0.35 or T.water(q) < 0.6 or T.brush(q) < 0.2) continue;
        const glow = n_ == 1 and rnd(i, j, 13) < 0.20;
        const a: assets.Asset = if (glow) .caps else if (n_ == 0) .fern else if (n_ == 2) .pebbles else .grass;
        b.put(a, q, T.floor(q) - 0.03, rnd(i, j, 99 + n) * std.math.tau, if (glow) 0.85 + 0.3 * w else 0.55 + 0.45 * (1.0 - u_), 1);
    }
}

const HeroCrater = struct { x: f32, y: f32, r: f32, rim_h: f32 };
const hero_craters = [_]HeroCrater{
    .{ .x = -28.0, .y = 128.0, .r = 21.5, .rim_h = 1.32 },
    .{ .x = 184.0, .y = 118.0, .r = 15.0, .rim_h = 1.08 },
    .{ .x = 188.0, .y = 68.0, .r = 15.5, .rim_h = 1.12 },
    .{ .x = 180.0, .y = 22.0, .r = 12.8, .rim_h = 0.94 },
    .{ .x = 210.0, .y = 90.0, .r = 10.5, .rim_h = 0.78 },
    .{ .x = -36.0, .y = 62.0, .r = 12.2, .rim_h = 0.88 },
    .{ .x = -32.0, .y = 12.0, .r = 10.8, .rim_h = 0.80 },
    .{ .x = 30.0, .y = -32.0, .r = 12.0, .rim_h = 0.88 },
    .{ .x = 108.0, .y = -34.0, .r = 13.8, .rim_h = 0.98 },
    .{ .x = 34.0, .y = 180.0, .r = 13.0, .rim_h = 0.94 },
    .{ .x = 122.0, .y = 182.0, .r = 12.2, .rim_h = 0.88 },
};

fn inConvoyCorridor(p: Vec2) bool {
    const rays = [2]struct { o: Vec2, d: Vec2 }{
        .{ .o = .{ .x = 134.5, .y = 13.5 }, .d = .{ .x = 0.7071, .y = -0.7071 } },
        .{ .o = .{ .x = 13.5, .y = 134.5 }, .d = .{ .x = -0.7071, .y = 0.7071 } },
    };
    for (rays) |ry| {
        const rel = p.sub(ry.o);
        const along = rel.x * ry.d.x + rel.y * ry.d.y;
        if (along > -2.0 and along < 44.0) {
            const lat = @abs(rel.x * -ry.d.y + rel.y * ry.d.x);
            if (lat < 7.8) return true;
        }
    }
    return false;
}

fn outerClear(p: Vec2) bool {
    if (-T.wall(p) < 5.2 or T.laneAt(p) > 0.05) return false;
    if (inConvoyCorridor(p)) return false;
    const bastions = [4]Vec2{
        .{ .x = -4.5, .y = 47.0 },
        .{ .x = 47.0, .y = -4.5 },
        .{ .x = 101.0, .y = 152.5 },
        .{ .x = 152.5, .y = 101.0 },
    };
    for (bastions) |bp| if (p.dist(bp) < 8.0) return false;
    if ((p.x >= 14.0 and p.x <= 46.0 and p.y >= -2.0 and p.y <= 6.0) or
        (p.x >= -2.0 and p.x <= 6.0 and p.y >= 14.0 and p.y <= 46.0) or
        (p.x >= 102.0 and p.x <= 134.0 and p.y >= 142.0 and p.y <= 150.0) or
        (p.x >= 142.0 and p.x <= 150.0 and p.y >= 102.0 and p.y <= 134.0)) return false;
    const overpasses = [2]Vec2{
        .{ .x = 13.5, .y = 134.5 },
        .{ .x = 134.5, .y = 13.5 },
    };
    for (overpasses) |op| if (p.dist(op) < 14.5) return false;
    const blue_fnt = map.fountain.mul(1.0 / map.unit_per_m);
    const red_fnt = map.turned(map.fountain).mul(1.0 / map.unit_per_m);
    if (p.dist(blue_fnt) < 14.8 or p.dist(red_fnt) < 14.8) return false;
    const breaches = [7]struct { p: Vec2, r: f32 }{
        .{ .p = .{ .x = 82.0, .y = 5.5 }, .r = 11.5 },
        .{ .p = .{ .x = 66.0, .y = 142.5 }, .r = 11.5 },
        .{ .p = .{ .x = 5.5, .y = 75.0 }, .r = 9.5 },
        .{ .p = .{ .x = 142.5, .y = 43.0 }, .r = 8.5 },
        .{ .p = .{ .x = 142.5, .y = 75.0 }, .r = 8.5 },
        .{ .p = .{ .x = 67.0, .y = 6.0 }, .r = 8.5 },
        .{ .p = .{ .x = 82.0, .y = 142.0 }, .r = 8.5 },
    };
    for (breaches) |br| if (p.dist(br.p) < br.r) return false;
    const solar_farms = [4]struct { a: Vec2, c: Vec2, b: Vec2 }{
        .{ .a = .{ .x = 53.0, .y = -5.2 }, .c = .{ .x = 57.5, .y = -5.2 }, .b = .{ .x = 62.0, .y = -5.2 } },
        .{ .a = .{ .x = -5.2, .y = 53.5 }, .c = .{ .x = -5.2, .y = 58.0 }, .b = .{ .x = -5.2, .y = 62.5 } },
        .{ .a = .{ .x = 87.5, .y = 153.2 }, .c = .{ .x = 92.0, .y = 153.2 }, .b = .{ .x = 96.5, .y = 153.2 } },
        .{ .a = .{ .x = 153.2, .y = 85.5 }, .c = .{ .x = 153.2, .y = 90.0 }, .b = .{ .x = 153.2, .y = 94.5 } },
    };
    for (solar_farms) |sf| {
        if (p.dist(sf.c) < 5.5 or p.dist(sf.a) < 4.0 or p.dist(sf.b) < 4.0) return false;
    }
    const flank_solars = [8]Vec2{
        .{ .x = 25.5, .y = -5.2 },   .{ .x = 37.5, .y = -5.2 },
        .{ .x = -5.2, .y = 25.5 },   .{ .x = -5.2, .y = 37.5 },
        .{ .x = 110.5, .y = 153.2 }, .{ .x = 122.5, .y = 153.2 },
        .{ .x = 153.2, .y = 110.5 }, .{ .x = 153.2, .y = 122.5 },
    };
    for (flank_solars) |fs| if (p.dist(fs) < 4.2) return false;
    for (hero_craters) |hc| {
        const d = p.dist(.{ .x = hc.x, .y = hc.y });
        if (d < hc.r * 1.05) return false;
    }
    return true;
}

fn outerFloorY(p: Vec2) f32 {
    const out_d = @max(0.0, @max(@max(-p.x, p.x - T.size), @max(-p.y, p.y - T.size)));
    const mask = T.smooth(1.0, 6.0, out_d);
    if (mask <= 0.001) return T.floor(p);
    var lift: f32 = 0.0;
    for (hero_craters) |hc| {
        const d = p.dist(.{ .x = hc.x, .y = hc.y });
        const rw = d / hc.r;
        if (rw >= 1.0 and rw < 2.05) {
            const q = (rw - 1.0) / 0.30;
            const rim = hc.rim_h * @exp(-q * q) * T.smooth(2.05, 1.48, rw);
            lift = @max(lift, rim * 0.65);
        }
    }
    return T.floor(p) + lift * mask;
}

fn craterRimBias(p: Vec2) f32 {
    var best: f32 = 0.0;
    for (hero_craters) |hc| {
        const d = p.dist(.{ .x = hc.x, .y = hc.y });
        const rw = d / hc.r;
        if (rw >= 1.05 and rw < 1.65) {
            const dr = rw - 1.20;
            const rim = @exp(-(dr * dr) / 0.048);
            best = @max(best, rim * 0.38);
        }
    }
    return best;
}

fn placeBoulderCluster(b: *Bins, p: Vec2, k: f32, yaw: f32, seed_i: i32, seed_j: i32, sat_count: usize) void {
    if (!outerClear(p)) return;
    const tall = 0.72 + rnd(seed_i, seed_j, 26) * 0.24;
    const hero_sink = @max(0.24, k * 0.28);
    b.put(.rock_a, p, outerFloorY(p) - hero_sink, yaw, k, tall);
    for (0..sat_count) |si| {
        const sn: i32 = @intCast(si);
        const ang = yaw + rnd(seed_i, seed_j, 120 + sn) * std.math.tau;
        const dist = 0.92 * k + rnd(seed_i, seed_j, 130 + sn) * 2.55;
        const q = p.add(Vec2.fromAngle(ang).mul(dist));
        if (!outerClear(q)) continue;
        const sk = 0.44 + rnd(seed_i, seed_j, 140 + sn) * 0.56;
        const syaw = rnd(seed_i, seed_j, 150 + sn) * std.math.tau;
        if (si == 0 or rnd(seed_i, seed_j, 160 + sn) < 0.64) {
            const rub_sink = @max(0.14, sk * 0.24);
            b.put(.rubble, q, outerFloorY(q) - rub_sink, syaw, sk, 0.62 + 0.28 * rnd(seed_i, seed_j, 170 + sn));
        } else {
            b.put(.pebbles, q, outerFloorY(q) - 0.04, syaw, 0.68 + 0.68 * sk, 0.85);
        }
    }
}

fn outerLandmarkClusters(b: *Bins) void {
    const nw = hero_craters[0];
    const nw_angles = [_]f32{ -0.42, 0.18, 0.78, 1.55, 2.38, 3.22, -1.22 };
    for (nw_angles, 0..) |ang, idx| {
        const id: i32 = @intCast(idx + 500);
        const mult = 1.12 + 0.24 * rnd(id, 1, 7);
        const p: Vec2 = .{ .x = nw.x + @cos(ang) * nw.r * mult, .y = nw.y + @sin(ang) * nw.r * mult };
        const k = 1.18 + 0.58 * rnd(id, 2, 7);
        placeBoulderCluster(b, p, k, ang + 0.9, id, 11, 3);
    }

    for (hero_craters[1..5], 0..) |ec, ci| {
        const cid: i32 = @intCast(ci + 600);
        for (0..3) |ri| {
            const rid: i32 = @intCast(ri);
            const ang = (@as(f32, @floatFromInt(ri)) * 2.15) + rnd(cid, rid, 3) * 1.15;
            const mult = 1.12 + 0.26 * rnd(cid, rid, 4);
            const p: Vec2 = .{ .x = ec.x + @cos(ang) * ec.r * mult, .y = ec.y + @sin(ang) * ec.r * mult };
            const k = 1.08 + 0.56 * rnd(cid, rid, 5);
            placeBoulderCluster(b, p, k, ang + 1.3, cid, rid + 20, 2 + (ri % 2));
        }
    }

    const breach_margins = [_]struct { p: Vec2, dir: Vec2, reach: f32 }{
        .{ .p = .{ .x = 82.0, .y = 5.5 }, .dir = .{ .x = 0.0, .y = -1.0 }, .reach = 12.6 },
        .{ .p = .{ .x = 66.0, .y = 142.5 }, .dir = .{ .x = 0.0, .y = 1.0 }, .reach = 12.6 },
        .{ .p = .{ .x = 5.5, .y = 75.0 }, .dir = .{ .x = -1.0, .y = 0.0 }, .reach = 10.6 },
        .{ .p = .{ .x = 142.5, .y = 43.0 }, .dir = .{ .x = 1.0, .y = 0.0 }, .reach = 9.6 },
        .{ .p = .{ .x = 142.5, .y = 75.0 }, .dir = .{ .x = 1.0, .y = 0.0 }, .reach = 9.6 },
    };
    for (breach_margins, 0..) |bm, bi| {
        const bid: i32 = @intCast(bi + 700);
        const tang = Vec2{ .x = -bm.dir.y, .y = bm.dir.x };
        for (0..4) |mi| {
            const mid: i32 = @intCast(mi);
            const fwd = bm.reach + rnd(bid, mid, 1) * 5.8;
            const lat = (rnd(bid, mid, 2) - 0.5) * 11.0;
            const q = bm.p.add(bm.dir.mul(fwd)).add(tang.mul(lat));
            if (!outerClear(q)) continue;
            const yaw = rnd(bid, mid, 3) * std.math.tau;
            const sc = 0.54 + rnd(bid, mid, 4) * 0.48;
            if (mi == 0) {
                const bk = 0.72 + rnd(bid, mid, 5) * 0.34;
                b.put(.rock_b, q, outerFloorY(q) - @max(0.14, bk * 0.24), yaw, bk, 0.86);
            } else if (mi < 3) {
                b.put(.rubble, q, outerFloorY(q) - @max(0.14, sc * 0.24), yaw, sc, 0.62 + 0.26 * rnd(bid, mid, 6));
            } else {
                b.put(.pebbles, q, outerFloorY(q) - 0.04, yaw, 0.75 + sc * 0.55, 0.85);
            }
        }
    }
}

fn outerRuins(b: *Bins) void {
    outerLandmarkClusters(b);
    const pad: f32 = 45.0;
    const gap: f32 = 7.4;
    const span = T.size + pad * 2.0;
    const n: i32 = @trunc(span / gap);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{
                .x = -pad + (@as(f32, @floatFromInt(i)) + 0.12 + 0.76 * rnd(i, j, 21)) * gap,
                .y = -pad + (@as(f32, @floatFromInt(j)) + 0.12 + 0.76 * rnd(i, j, 22)) * gap,
            };
            if (!outerClear(p)) continue;

            const out_d = @max(0.0, @max(@max(-p.x, p.x - T.size), @max(-p.y, p.y - T.size)));
            const rim_bias = craterRimBias(p);
            const rocky_zone = @max(T.smooth(8.0, 20.0, out_d), T.smooth(0.04, 0.22, rim_bias));
            const ejecta = T.noise(p.x * 0.055 + 14.0, p.y * 0.055 - 9.0) * 0.22 + rim_bias;
            const r = rnd(i, j, 23);
            const hero_thresh = std.math.clamp((0.03 + 0.11 * rocky_zone) + ejecta * 0.44, 0.015, 0.28);
            const frag_thresh = std.math.clamp(hero_thresh + (0.07 + 0.13 * rocky_zone) + ejecta * 0.24, hero_thresh + 0.04, 0.48);

            const size = rnd(i, j, 24);
            const yaw = rnd(i, j, 25) * std.math.tau;
            if (r < hero_thresh) {
                const k = 1.12 + size * 0.62;
                const sat_n: usize = 2 + @as(usize, @intFromFloat(rnd(i, j, 27) * 2.99));
                placeBoulderCluster(b, p, k, yaw, i, j, sat_n);
            } else if (r < frag_thresh) {
                if (rnd(i, j, 28) < 0.64) {
                    const k = 0.46 + size * 0.56;
                    b.put(.rubble, p, outerFloorY(p) - @max(0.14, k * 0.24), yaw, k, 0.62 + 0.26 * rnd(i, j, 29));
                } else {
                    b.put(.pebbles, p, outerFloorY(p) - 0.04, yaw, 0.70 + size * 0.65, 0.85);
                }
            }
        }
    }
}

fn baffles(b: *Bins) void {
    const gap: f32 = 1.05;
    const n: i32 = @trunc(T.size / gap);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{
                .x = (@as(f32, @floatFromInt(i)) + 0.38 + 0.24 * rnd(i, j, 11)) * gap,
                .y = (@as(f32, @floatFromInt(j)) + 0.38 + 0.24 * rnd(i, j, 12)) * gap,
            };
            const d = T.brush(p);
            if (d > -0.04 or T.wall(p) < 0.24) continue;
            const o = out(p);
            const yaw = o.angle() + std.math.pi * 0.5 + (rnd(i, j, 14) - 0.5) * 0.04;
            const k = 0.82 + 0.14 * rnd(i, j, 13) * T.smooth(0.05, -0.85, d);
            b.put(.reed, p, T.floor(p) - 0.02, yaw, k, 0.88 + 0.12 * rnd(i, j, 15));
        }
    }
}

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
                const p = onto(p0, -1.1);
                b.put(.pine_a, p, walls.topAt(p) - 0.1, yaw, 1.05 + 0.30 * r, 1.05);
            },
            'R' => {
                const p = onto(p0, -0.5);
                b.put(.crag, p, walls.topAt(p) - 0.25, yaw, 0.90 + 0.28 * r, 1.05);
            },
            'J' => {
                const p = onto(p0, -0.2);
                b.put(.jar, p, T.floor(p) - 0.05, yaw, 0.80 + 0.30 * r, 1);
            },
            'S' => {
                const p = onto(p0, -0.9);
                b.put(.saggar, p, walls.topAt(p) - 0.06, yaw, 0.80 + 0.25 * r, 1);
                b.put(.saggar, p.add(Vec2.fromAngle(yaw).mul(1.3)), T.floor(p), yaw + 1.5, 0.55, 0.85);
            },
            'K' => {
                const p = onto(p0, -0.12);
                const g = out(p);
                b.put(.mouth, p, T.floor(p), g.angle(), 1.15, 1.05);
                glows.append(gpa, .{ .p = p.add(g.norm().mul(0.8)), .hot = true }) catch {};
            },
            'c', 'b', 'r', 'w', 't', 'h', 'g' => {
                const big = s.kind != 'c';
                const o = onto(p0, 0.5);
                b.put(if (s.kind == 'r') .saggar else .rock_b, o, T.floor(o) - 0.06, yaw, if (big) 0.78 else 0.55, 1);
                if (big) {
                    const q = p0.add(Vec2.fromAngle(yaw).mul(0.6));
                    b.put(.rubble, q, T.floor(q) - 0.16, yaw, 0.85, 0.65);
                }
                const hue = style.team[if (redZone(p0)) 1 else 0];
                const side = Vec2.fromAngle(yaw + 1.9);
                const a0 = onto(p0.add(side.mul(2.2)), -0.15);
                b.add(.{ .asset = if (big) .crag else .boulder, .p = a0, .y = T.floor(a0) - 0.15, .yaw = yaw * 3, .s = .init(0.75, if (big) 0.8 else 0.75, 0.75), .hue = hue, .vein = 1 });
                if (big) {
                    const a1 = onto(p0.add(side.mul(-2.6)), 0.05);
                    b.add(.{ .asset = .boulder, .p = a1, .y = T.floor(a1) - 0.12, .yaw = yaw * 5 + 1, .s = .init(0.55, 0.5, 0.55), .hue = hue, .vein = 0.7 });
                }
            },
            else => {},
        }
    };
}
