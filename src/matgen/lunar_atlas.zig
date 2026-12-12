const std = @import("std");
const Vec2 = @import("math").Vec2;
const T = @import("../sim/terrain.zig");
const style = @import("../style.zig");
const trim = @import("trim.zig");

pub const size: u32 = 2048;
pub const mips: u32 = 12;
pub const layers: u32 = 2;
pub const world_min: f32 = -84.0;
pub const world_span: f32 = 316.0;
pub const texel_m: f32 = world_span / @as(f32, @floatFromInt(size));
pub const Atlas = trim.Atlas;

const inv_texel_m: f32 = @as(f32, @floatFromInt(size)) / world_span;
const strip_rows: usize = 32;
const strip_count: usize = @as(usize, size) / strip_rows;
const max_threads: usize = 16;
const blue_fnt = pt(6.22, 6.22);
const red_fnt = pt(141.78, 141.78);
const bastions = [4]Vec2{ pt(-4.5, 47.0), pt(47.0, -4.5), pt(101.0, 152.5), pt(152.5, 101.0) };
const overpasses = [2]Vec2{ pt(13.5, 134.5), pt(134.5, 13.5) };
const smooth = trim.smooth;
const u8f = trim.u8f;

const breaches = [10]struct { x: f32, y: f32, r: f32, ox: f32, oy: f32, strength: f32, major: bool }{
    .{ .x = 82.0, .y = 6.0, .r = 7.5, .ox = 0.0, .oy = -1.0, .strength = 1.00, .major = true },
    .{ .x = 66.0, .y = 142.0, .r = 7.5, .ox = 0.0, .oy = 1.0, .strength = 1.00, .major = true },
    .{ .x = 6.0, .y = 75.0, .r = 6.2, .ox = -1.0, .oy = 0.0, .strength = 0.95, .major = true },
    .{ .x = 142.0, .y = 43.0, .r = 6.0, .ox = 1.0, .oy = 0.0, .strength = 0.95, .major = true },
    .{ .x = 142.0, .y = 75.0, .r = 6.0, .ox = 1.0, .oy = 0.0, .strength = 0.95, .major = true },
    .{ .x = 67.0, .y = 6.2, .r = 5.6, .ox = 0.0, .oy = -1.0, .strength = 0.84, .major = true },
    .{ .x = 82.0, .y = 141.8, .r = 5.6, .ox = 0.0, .oy = 1.0, .strength = 0.84, .major = true },
    .{ .x = 6.0, .y = 109.0, .r = 5.5, .ox = -1.0, .oy = 0.0, .strength = 0.72, .major = false },
    .{ .x = 113.0, .y = 6.0, .r = 5.5, .ox = 0.0, .oy = -1.0, .strength = 0.72, .major = false },
    .{ .x = 35.0, .y = 142.0, .r = 5.5, .ox = 0.0, .oy = 1.0, .strength = 0.72, .major = false },
};

fn pt(x: f32, y: f32) Vec2 {
    return .{ .x = x, .y = y };
}
inline fn mix(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}
inline fn cmul(a: [2]f32, b: [2]f32) [2]f32 {
    return .{ a[0] * b[0] - a[1] * b[1], a[1] * b[0] + a[0] * b[1] };
}
inline fn cdot(a: [2]f32, b: [2]f32) f32 {
    return a[0] * b[0] + a[1] * b[1];
}
inline fn hash1u(n: u32, seed: u32) f32 {
    var h: u32 = n *% 747796405 +% seed *% 2891336453 +% 277803737;
    h = ((h ^ (h >> 16)) *% 0x7feb352d);
    h = (h ^ (h >> 15)) *% 0x846ca68b;
    return @as(f32, @floatFromInt((h ^ (h >> 16)) & 0xFFFF)) * (1.0 / 65535.0);
}
inline fn valNoise(x: f32, y: f32, seed: u32) f32 {
    const fx = @floor(x);
    const fy = @floor(y);
    const ix: i32 = @intFromFloat(fx);
    const iy: i32 = @intFromFloat(fy);
    var tx = x - fx;
    var ty = y - fy;
    tx = tx * tx * (3.0 - 2.0 * tx);
    ty = ty * ty * (3.0 - 2.0 * ty);
    return mix(mix(trim.hash2(ix, iy, seed), trim.hash2(ix + 1, iy, seed), tx), mix(trim.hash2(ix, iy + 1, seed), trim.hash2(ix + 1, iy + 1, seed), tx), ty);
}
inline fn ridgedNoise(x: f32, y: f32, seed: u32) f32 {
    const v = 1.0 - @abs(valNoise(x, y, seed) * 2.0 - 1.0);
    return v * v;
}
inline fn simToTexel(v: f32, hi: bool) usize {
    const raw = (v - world_min) * inv_texel_m - 0.5;
    const f = if (hi) @ceil(raw) else @floor(raw);
    return if (f <= 0.0) 0 else if (f >= @as(f32, @floatFromInt(size - 1))) size - 1 else @intFromFloat(f);
}
inline fn outsideArenaDist(px: f32, py: f32) f32 {
    const ox = @max(0.0, @max(-px, px - T.size));
    const oy = @max(0.0, @max(-py, py - T.size));
    return @sqrt(ox * ox + oy * oy);
}

const Crater = struct {
    x: f32,
    y: f32,
    r: f32,
    inv_r: f32,
    ext_r2: f32,
    depth: f32,
    rim_h: f32,
    sharp: f32,
    rays: f32,
    hero_t: f32,
    w_in_inv: f32,
    w_out_inv: f32,
    noise_freq_lo: f32,
    noise_freq_hi: f32,
    seed: u32,
    outer_only: bool,
    p: [4][2]f32,
    x0: usize,
    y0: usize,
    x1: usize,
    y1: usize,
};

fn makeCrater(x: f32, y: f32, r: f32, depth: f32, rim_h: f32, sharp: f32, rays: f32, seed: u32, outer_only: bool) Crater {
    const ext_r = r * (if (!outer_only) 1.55 else 1.76 + 0.54 * rays);
    var p: [4][2]f32 = undefined;
    for ([4]u32{ 11, 23, 37, 53 }, 0..) |s, i| {
        const a = hash1u(seed, s) * std.math.tau;
        p[i] = .{ @cos(a), @sin(a) };
    }
    return .{ .x = x, .y = y, .r = r, .inv_r = 1.0 / r, .ext_r2 = ext_r * ext_r, .depth = depth, .rim_h = rim_h, .sharp = sharp, .rays = rays, .hero_t = smooth(3.6, 8.0, r), .w_in_inv = 1.0 / mix(0.20, 0.11, sharp), .w_out_inv = 1.0 / mix(0.44, 0.28, sharp), .noise_freq_lo = 1.85 / @max(r, 2.2), .noise_freq_hi = 4.90 / @max(r, 2.2), .seed = seed, .outer_only = outer_only, .p = p, .x0 = simToTexel(x - ext_r, false), .y0 = simToTexel(y - ext_r, false), .x1 = simToTexel(x + ext_r, true), .y1 = simToTexel(y + ext_r, true) };
}

const hero_craters = [_]struct { x: f32, y: f32, r: f32, depth: f32, rim_h: f32, sharp: f32, rays: f32 }{
    .{ .x = -28.0, .y = 128.0, .r = 21.5, .depth = 3.10, .rim_h = 1.32, .sharp = 1.00, .rays = 0.92 },
    .{ .x = 184.0, .y = 118.0, .r = 15.0, .depth = 2.60, .rim_h = 1.08, .sharp = 0.96, .rays = 0.80 },
    .{ .x = 188.0, .y = 68.0, .r = 15.5, .depth = 2.68, .rim_h = 1.12, .sharp = 0.98, .rays = 0.84 },
    .{ .x = 180.0, .y = 22.0, .r = 12.8, .depth = 2.24, .rim_h = 0.94, .sharp = 0.92, .rays = 0.72 },
    .{ .x = 210.0, .y = 90.0, .r = 10.5, .depth = 1.88, .rim_h = 0.78, .sharp = 0.88, .rays = 0.60 },
    .{ .x = -36.0, .y = 62.0, .r = 12.2, .depth = 2.15, .rim_h = 0.88, .sharp = 0.90, .rays = 0.66 },
    .{ .x = -32.0, .y = 12.0, .r = 10.8, .depth = 1.92, .rim_h = 0.80, .sharp = 0.86, .rays = 0.58 },
    .{ .x = 30.0, .y = -32.0, .r = 12.0, .depth = 2.12, .rim_h = 0.88, .sharp = 0.90, .rays = 0.66 },
    .{ .x = 108.0, .y = -34.0, .r = 13.8, .depth = 2.40, .rim_h = 0.98, .sharp = 0.94, .rays = 0.74 },
    .{ .x = 34.0, .y = 180.0, .r = 13.0, .depth = 2.28, .rim_h = 0.94, .sharp = 0.92, .rays = 0.70 },
    .{ .x = 122.0, .y = 182.0, .r = 12.2, .depth = 2.14, .rim_h = 0.88, .sharp = 0.90, .rays = 0.66 },
    .{ .x = -64.0, .y = 168.0, .r = 16.5, .depth = 2.68, .rim_h = 1.10, .sharp = 0.86, .rays = 0.66 },
    .{ .x = -66.0, .y = 94.0, .r = 14.0, .depth = 2.34, .rim_h = 0.94, .sharp = 0.80, .rays = 0.54 },
    .{ .x = -62.0, .y = -32.0, .r = 15.0, .depth = 2.46, .rim_h = 1.00, .sharp = 0.82, .rays = 0.58 },
    .{ .x = 68.0, .y = -62.0, .r = 14.5, .depth = 2.40, .rim_h = 0.96, .sharp = 0.84, .rays = 0.62 },
    .{ .x = 164.0, .y = -56.0, .r = 14.0, .depth = 2.34, .rim_h = 0.94, .sharp = 0.86, .rays = 0.62 },
    .{ .x = 214.0, .y = -14.0, .r = 13.5, .depth = 2.26, .rim_h = 0.90, .sharp = 0.84, .rays = 0.58 },
    .{ .x = 214.0, .y = 148.0, .r = 14.2, .depth = 2.36, .rim_h = 0.94, .sharp = 0.84, .rays = 0.60 },
    .{ .x = 78.0, .y = 212.0, .r = 15.5, .depth = 2.52, .rim_h = 1.02, .sharp = 0.82, .rays = 0.58 },
};

fn buildCraterList(gpa: std.mem.Allocator) ![]Crater {
    var list: std.ArrayList(Crater) = .empty;
    errdefer list.deinit(gpa);
    for (hero_craters, 0..) |hc, i| try list.append(gpa, makeCrater(hc.x, hc.y, hc.r, hc.depth, hc.rim_h, hc.sharp, hc.rays, @intCast(101 + i * 17), true));

    var placed: usize = 0;
    var attempt: u32 = 0;
    while (placed < 38 and attempt < 900) : (attempt += 1) {
        const cx = world_min + 8.0 + @mod(@as(f32, @floatFromInt(attempt)) * 0.61803399 + hash1u(attempt, 307) * 0.18, 1.0) * (world_span - 16.0);
        const cy = world_min + 8.0 + @mod(@as(f32, @floatFromInt(attempt)) * 0.38196601 + hash1u(attempt, 419) * 0.18, 1.0) * (world_span - 16.0);
        const size_u = hash1u(attempt, 521);
        const r = 1.8 + size_u * size_u * 3.0;
        if (outsideArenaDist(cx, cy) < 16.5 + r * 1.1) continue;
        const clash = for (list.items, 0..) |other, oi| {
            const ms = if (oi < hero_craters.len) other.r * 1.24 + r * 1.15 else (other.r + r) * 1.65;
            if ((cx - other.x) * (cx - other.x) + (cy - other.y) * (cy - other.y) < ms * ms) break true;
        } else false;
        if (clash) continue;
        const sharp = 0.34 + 0.56 * hash1u(attempt, 631);
        const depth = r * (0.11 + 0.045 * sharp);
        try list.append(gpa, makeCrater(cx, cy, r, depth, depth * (0.34 + 0.10 * sharp), sharp, if (sharp > 0.72 and r > 3.2) (sharp - 0.66) * 1.2 else 0.0, 2000 + attempt * 13, true));
        placed += 1;
    }

    placed = 0;
    attempt = 0;
    while (placed < 36 and attempt < 600) : (attempt += 1) {
        const hc = hero_craters[@as(usize, attempt % hero_craters.len)];
        const ang = hash1u(attempt, 1301) * std.math.tau;
        const rad = hc.r * (1.26 + hash1u(attempt, 1423) * 0.92);
        const cx = hc.x + @cos(ang) * rad;
        const cy = hc.y + @sin(ang) * rad;
        const r = 0.9 + hash1u(attempt, 1783) * 1.3;
        if (cx < world_min + 5.0 or cx > world_min + world_span - 5.0 or cy < world_min + 5.0 or cy > world_min + world_span - 5.0 or outsideArenaDist(cx, cy) < 18.0 + r) continue;
        const clash = for (hero_craters) |o| {
            if ((cx - o.x) * (cx - o.x) + (cy - o.y) * (cy - o.y) < (o.r * 1.08 + r) * (o.r * 1.08 + r)) break true;
        } else false;
        if (clash) continue;
        const depth = r * (0.12 + 0.04 * (0.45 + 0.45 * hash1u(attempt, 1901)));
        try list.append(gpa, makeCrater(cx, cy, r, depth, depth * 0.34, 0.45 + 0.45 * hash1u(attempt, 1901), 0.0, 5000 + attempt * 23, true));
        placed += 1;
    }

    var interior: [32]Vec2 = undefined;
    placed = 0;
    attempt = 0;
    while (placed < 24 and attempt < 1200) : (attempt += 1) {
        const cx = 10.0 + hash1u(attempt, 733) * 128.0;
        const cy = 10.0 + hash1u(attempt, 857) * 128.0;
        const p = pt(cx, cy);
        const r = 0.9 + hash1u(attempt, 971) * 1.4;
        if (T.pave(p) > 0.08 or T.laneAt(p) > 0.15 or T.water(p) < 2.2 + r or T.wall(p) < 0.75 + r * 0.55) continue;
        const clash = for (interior[0..placed]) |ic| {
            if ((cx - ic.x) * (cx - ic.x) + (cy - ic.y) * (cy - ic.y) < 10.5 * 10.5) break true;
        } else false;
        if (clash) continue;
        interior[placed] = p;
        placed += 1;
        const depth = 0.10 + 0.10 * hash1u(attempt, 1193);
        try list.append(gpa, makeCrater(cx, cy, r, depth, depth * 0.34, 0.40 + 0.45 * hash1u(attempt, 1087), 0.0, 9000 + attempt * 19, false));
    }
    return list.toOwnedSlice(gpa);
}

const TrackSeg = struct { ax: f32, ay: f32, tx: f32, ty: f32, len: f32, s0: f32, total_len: f32, half_gauge: f32, hw_inv2: f32, outer_off: f32, berm_inv2: f32, r_max2: f32, strength: f32, closed: bool, fade_phase: f32, noise_seed: u32, x0: usize, y0: usize, x1: usize, y1: usize };
const TrackSpec = struct { pts: []const Vec2, half_gauge: f32 = 0.56, tire_w: f32 = 0.28, strength: f32 = 0.92, closed: bool = false, parallel_off: f32 = 0.0, seed: u32 = 1 };

fn catmull1(a: f32, b: f32, c: f32, d: f32, t: f32, t2: f32, t3: f32) f32 {
    return 0.5 * ((2.0 * b) + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2 + (-a + 3.0 * b - 3.0 * c + d) * t3);
}

fn appendTrackSegments(gpa: std.mem.Allocator, out: *std.ArrayList(TrackSeg), spec: TrackSpec) !void {
    const pts = spec.pts;
    if (pts.len < 2) return;
    var poly: std.ArrayList(Vec2) = .empty;
    defer poly.deinit(gpa);
    const n = pts.len;
    for (0..if (spec.closed) n else n - 1) |i| {
        const p0 = if (spec.closed) pts[(i + n - 1) % n] else (if (i == 0) pts[0].add(pts[0].sub(pts[1])) else pts[i - 1]);
        const p1 = pts[i];
        const p2 = pts[(i + 1) % n];
        const p3 = if (spec.closed) pts[(i + 2) % n] else (if (i + 2 >= n) pts[n - 1].add(pts[n - 1].sub(pts[n - 2])) else pts[i + 2]);
        const steps: usize = @max(2, @as(usize, @intFromFloat(@ceil(p1.dist(p2) / 1.15))));
        for (0..steps) |k| {
            const t = @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(steps));
            try poly.append(gpa, pt(catmull1(p0.x, p1.x, p2.x, p3.x, t, t * t, t * t * t), catmull1(p0.y, p1.y, p2.y, p3.y, t, t * t, t * t * t)));
        }
    }
    if (!spec.closed) try poly.append(gpa, pts[n - 1]);
    const m = poly.items.len;
    if (@abs(spec.parallel_off) > 1e-4) {
        const shifted = try gpa.alloc(Vec2, m);
        defer gpa.free(shifted);
        for (0..m) |i| {
            const prev = if (spec.closed) poly.items[(i + m - 1) % m] else poly.items[if (i > 0) i - 1 else 0];
            const next = if (spec.closed) poly.items[(i + 1) % m] else poly.items[if (i + 1 < m) i + 1 else m - 1];
            const tan = next.sub(prev).norm();
            shifted[i] = poly.items[i].add(pt(-tan.y, tan.x).mul(spec.parallel_off + @sin(@as(f32, @floatFromInt(i)) * 0.19 + @as(f32, @floatFromInt(spec.seed)) * 1.7) * 0.42));
        }
        @memcpy(poly.items, shifted);
    }
    const seg_count = if (spec.closed) m else m - 1;
    var total_len: f32 = 0.0;
    for (0..seg_count) |i| total_len += poly.items[i].dist(poly.items[(i + 1) % m]);
    if (total_len < 0.5) return;
    const hw = spec.tire_w * 0.72;
    const berm_sigma = spec.tire_w * 0.70;
    const outer_off = spec.half_gauge + spec.tire_w * 1.18;
    const r_max = outer_off + berm_sigma * 2.4;
    const fade_phase = hash1u(spec.seed, 29) * std.math.tau;
    var s_acc: f32 = 0.0;
    for (0..seg_count) |i| {
        const a = poly.items[i];
        const b = poly.items[(i + 1) % m];
        const dx = b.x - a.x;
        const dy = b.y - a.y;
        const len = @sqrt(dx * dx + dy * dy);
        if (len < 1e-4) continue;
        const min_x = @min(a.x, b.x) - r_max;
        const max_x = @max(a.x, b.x) + r_max;
        const min_y = @min(a.y, b.y) - r_max;
        const max_y = @max(a.y, b.y) + r_max;
        if (!(max_x < world_min or min_x > world_min + world_span or max_y < world_min or min_y > world_min + world_span)) {
            try out.append(gpa, .{ .ax = a.x, .ay = a.y, .tx = dx / len, .ty = dy / len, .len = len, .s0 = s_acc, .total_len = total_len, .half_gauge = spec.half_gauge, .hw_inv2 = 1.0 / (hw * hw), .outer_off = outer_off, .berm_inv2 = 1.0 / (berm_sigma * berm_sigma), .r_max2 = r_max * r_max, .strength = spec.strength, .closed = spec.closed, .fade_phase = fade_phase, .noise_seed = 409 +% spec.seed *% 31, .x0 = simToTexel(min_x, false), .y0 = simToTexel(min_y, false), .x1 = simToTexel(max_x, true), .y1 = simToTexel(max_y, true) });
        }
        s_acc += len;
    }
}

const t_west_nw_main = [_]Vec2{ pt(-54, -16), pt(-34, -8), pt(-17, 6), pt(-13.5, 26), pt(-14.5, 47), pt(-14.5, 64), pt(-13.5, 82), pt(-9.5, 98), pt(-4.0, 112), pt(-3.0, 128), pt(2.5, 142.0), pt(8.5, 139.5), pt(13.5, 134.5), pt(19.0, 129.0), pt(24.0, 126.0) };
const t_west_bastion_pass = [_]Vec2{ pt(-13.5, 22), pt(-6.0, 31), pt(1.6, 41), pt(2.2, 48), pt(1.6, 56), pt(-4.5, 66), pt(-13.5, 78) };
const t_south_bastion_pass = [_]Vec2{ pt(76, -14.0), pt(62, -6.0), pt(54, 1.6), pt(47, 2.2), pt(40, 1.6), pt(30, -6.0), pt(18, -13.5) };
const t_nw_crater_outer = [_]Vec2{ pt(-16, 92), pt(-34, 98), pt(-51, 112), pt(-54, 132), pt(-46, 150), pt(-26, 156), pt(-6, 154), pt(4.0, 145.0), pt(13.5, 134.5), pt(18.5, 129.5) };
const t_west_plain_arc = [_]Vec2{ pt(-72, 32), pt(-48, 35), pt(-26, 37), pt(-16.5, 46), pt(-16.5, 66), pt(-17.0, 86), pt(-36, 95), pt(-53, 114), pt(-56, 138), pt(-40, 160), pt(-14, 163) };
const t_west_spur = [_]Vec2{ pt(-72, 34), pt(-48, 36), pt(-26, 37), pt(-15.0, 42), pt(-14.0, 62) };
const t_north_patrol = [_]Vec2{ pt(-18, 156), pt(8, 156), pt(34, 158.5), pt(66, 159.0), pt(101, 162.0), pt(124, 161.5), pt(148, 160.5), pt(161, 151.0), pt(162, 132.0) };
const t_ne_haul_out = [_]Vec2{ pt(144, 160), pt(166, 158), pt(188, 150), pt(214, 168) };
const t_east_se_main = [_]Vec2{ pt(124, 24), pt(129.5, 18.5), pt(134.5, 13.5), pt(141.0, 7.0), pt(150, 0), pt(158, 8), pt(161, 24), pt(160, 44), pt(162, 66), pt(163, 86), pt(163.5, 102), pt(162.5, 120), pt(161.5, 140), pt(161.5, 154) };
const t_east_crater_weave = [_]Vec2{ pt(150, 0), pt(164, -6), pt(184, -4), pt(202, 10), pt(208, 30), pt(198, 44), pt(178, 45), pt(164, 52) };
const t_east_inner_bypass = [_]Vec2{ pt(164, 92), pt(178, 93), pt(191, 96), pt(204, 112), pt(206, 132), pt(192, 146), pt(168, 154) };
const t_se_foreground = [_]Vec2{ pt(125, 23), pt(134.5, 13.5), pt(146, 2), pt(155, -14), pt(164, -34), pt(178, -58) };
const t_south_patrol = [_]Vec2{ pt(146, 2), pt(134, -9.5), pt(112, -13.5), pt(82, -14.0), pt(47, -14.5), pt(24, -13.5), pt(2, -13.0), pt(-12, -4.0), pt(-13.5, 16) };
const t_south_outer_loop = [_]Vec2{ pt(156, -18), pt(138, -38), pt(116, -52), pt(82, -44), pt(56, -24), pt(30, -49), pt(2, -44), pt(-22, -22), pt(-46, -4), pt(-48, 26) };

const TrackGroup = struct { pts: []const Vec2, hg: f32 = 0.56, tw: f32 = 0.28, seed: u32, runs: []const [2]f32 };

fn buildTrackList(gpa: std.mem.Allocator) ![]TrackSeg {
    var segs: std.ArrayList(TrackSeg) = .empty;
    errdefer segs.deinit(gpa);
    const groups = [_]TrackGroup{
        .{ .pts = &t_west_nw_main, .seed = 11, .runs = &.{ .{ 0.96, 0 }, .{ 0.76, 1.95 } } },
        .{ .pts = &t_west_bastion_pass, .hg = 0.48, .tw = 0.24, .seed = 15, .runs = &.{.{ 0.76, 0 }} },
        .{ .pts = &t_south_bastion_pass, .hg = 0.48, .tw = 0.24, .seed = 16, .runs = &.{.{ 0.76, 0 }} },
        .{ .pts = &t_nw_crater_outer, .seed = 21, .runs = &.{ .{ 0.92, 0 }, .{ 0.72, 2.05 } } },
        .{ .pts = &t_west_plain_arc, .seed = 27, .runs = &.{ .{ 0.86, 0 }, .{ 0.68, 2.20 }, .{ 0.54, 4.40 } } },
        .{ .pts = &t_west_spur, .seed = 31, .runs = &.{ .{ 0.82, 0 }, .{ 0.60, 2.10 } } },
        .{ .pts = &t_north_patrol, .seed = 41, .runs = &.{ .{ 0.88, 0 }, .{ 0.68, 2.15 } } },
        .{ .pts = &t_ne_haul_out, .seed = 47, .runs = &.{ .{ 0.80, 0 }, .{ 0.58, 2.15 } } },
        .{ .pts = &t_east_se_main, .seed = 51, .runs = &.{ .{ 0.96, 0 }, .{ 0.76, -2.05 } } },
        .{ .pts = &t_east_crater_weave, .seed = 61, .runs = &.{ .{ 0.88, 0 }, .{ 0.68, -2.15 } } },
        .{ .pts = &t_east_inner_bypass, .seed = 65, .runs = &.{ .{ 0.82, 0 }, .{ 0.60, -2.10 } } },
        .{ .pts = &t_se_foreground, .seed = 71, .runs = &.{ .{ 0.96, 0 }, .{ 0.76, 2.05 }, .{ 0.64, -2.05 } } },
        .{ .pts = &t_south_patrol, .seed = 81, .runs = &.{ .{ 0.88, 0 }, .{ 0.68, 2.15 } } },
        .{ .pts = &t_south_outer_loop, .seed = 87, .runs = &.{ .{ 0.82, 0 }, .{ 0.60, 2.20 } } },
        .{ .pts = &.{ pt(20, 40), pt(29, 52), pt(37, 65), pt(43, 73), pt(38, 80), pt(28, 85), pt(20, 88), pt(16, 104) }, .hg = 0.46, .tw = 0.22, .seed = 101, .runs = &.{.{ 0.58, 0 }} },
        .{ .pts = &.{ pt(37, 65), pt(45, 80), pt(44, 96), pt(35, 110), pt(24, 124) }, .hg = 0.46, .tw = 0.22, .seed = 102, .runs = &.{.{ 0.52, 0 }} },
        .{ .pts = &.{ pt(40, 20), pt(55, 27), pt(70, 32), pt(77, 39), pt(85, 29), pt(97, 22), pt(114, 18) }, .hg = 0.46, .tw = 0.22, .seed = 103, .runs = &.{.{ 0.58, 0 }} },
        .{ .pts = &.{ pt(56, 46), pt(69, 53), pt(78, 46), pt(89, 45), pt(97, 38), pt(108, 30) }, .hg = 0.46, .tw = 0.22, .seed = 104, .runs = &.{.{ 0.52, 0 }} },
        .{ .pts = &.{ pt(128, 108), pt(119, 96), pt(111, 83), pt(105, 75), pt(110, 68), pt(120, 63), pt(128, 60), pt(132, 44) }, .hg = 0.46, .tw = 0.22, .seed = 105, .runs = &.{.{ 0.58, 0 }} },
        .{ .pts = &.{ pt(111, 83), pt(103, 68), pt(104, 52), pt(113, 38), pt(124, 24) }, .hg = 0.46, .tw = 0.22, .seed = 106, .runs = &.{.{ 0.52, 0 }} },
        .{ .pts = &.{ pt(108, 128), pt(93, 121), pt(78, 116), pt(71, 109), pt(63, 119), pt(51, 126), pt(34, 130) }, .hg = 0.46, .tw = 0.22, .seed = 107, .runs = &.{.{ 0.58, 0 }} },
        .{ .pts = &.{ pt(92, 102), pt(79, 95), pt(70, 102), pt(59, 103), pt(51, 110), pt(40, 118) }, .hg = 0.46, .tw = 0.22, .seed = 108, .runs = &.{.{ 0.52, 0 }} },
    };
    for (groups) |g| for (g.runs, 0..) |r, ri| try appendTrackSegments(gpa, &segs, .{ .pts = g.pts, .half_gauge = g.hg, .tire_w = g.tw, .strength = r[0], .parallel_off = r[1], .seed = g.seed + @as(u32, @intCast(ri)) });
    return segs.toOwnedSlice(gpa);
}

const BakeCtx = struct { craters: []const Crater, tracks: []const TrackSeg, outer_wid: *const [1024]bool, norm_h: []f32, l0: []u8, l1: []u8, sun2_x: f32, sun2_y: f32, scratch: []f32, next_strip: *std.atomic.Value(usize) };
const Strip = struct { disp: []f32, alb: []f32, track: []f32, ao: []f32, ejecta: []f32, cbowl: []f32 };

fn evalBasePass(ctx: *const BakeCtx, s: Strip, row_lo: usize, row_hi: usize) void {
    const img_w: usize = size;
    for (row_lo..row_hi) |iy| {
        const py = world_min + (@as(f32, @floatFromInt(iy)) + 0.5) * texel_m;
        const row_s = (iy - row_lo) * img_w;
        const row_g = iy * img_w;
        for (0..img_w) |ix| {
            const px = world_min + (@as(f32, @floatFromInt(ix)) + 0.5) * texel_m;
            const out_d = outsideArenaDist(px, py);
            const outer_rock = smooth(1.5, 7.5, out_d);
            const n_dune = valNoise(px * 0.025, py * 0.025, 17) - 0.5;
            const n_meso = valNoise(px * 0.22, py * 0.22, 89) - 0.5;
            const n_grit = valNoise(px * 0.95, py * 0.95, 151) - 0.5;
            const n_fine = valNoise(px * 2.15, py * 2.15, 233) - 0.5;
            var dune_h: f32 = 0.0;
            var rocky_h = n_meso * 0.14 + n_grit * 0.044 + n_fine * 0.022;
            var alb = 1.0 + n_dune * 0.10 + n_meso * 0.10 + n_grit * 0.075 + n_fine * 0.04;
            var ao: f32 = 1.0;
            var ejecta = 0.14 + n_meso * 0.14 + n_grit * 0.22 + @max(0.0, n_fine) * 0.24;
            if (outer_rock > 0.001) {
                const r_scarp = ridgedNoise(px * 0.068 + 5.1, py * 0.068 - 2.7, 43) - 0.42;
                const w_x = px * 0.155 + n_dune * 1.4;
                const w_y = py * 0.155 - n_dune * 1.2;
                const n_humm = (valNoise(w_x, w_y, 67) - 0.5) * 0.65 + (ridgedNoise(w_x * 1.15 + 3.3, w_y * 1.15 - 1.9, 113) - 0.40) * 0.65;
                const n_crag = valNoise(px * 0.36 - 4.2, py * 0.36 + 8.7, 197) - 0.5;
                dune_h = (n_dune * 1.18 + r_scarp * 0.72 + n_humm * 0.28) * smooth(3.5, 10.0, out_d);
                rocky_h = dune_h + mix(rocky_h, n_humm * 0.44 + n_crag * 0.24 + n_grit * 0.095 + n_fine * 0.044, outer_rock);
                alb += outer_rock * (r_scarp * 0.14 + n_humm * 0.12 + n_crag * 0.075);
                ao *= 1.0 - outer_rock * smooth(-0.06, -0.44, n_humm) * 0.15;
                ejecta += outer_rock * (@max(0.0, r_scarp) * 0.26 + @max(0.0, n_humm) * 0.20 + @max(0.0, n_crag) * 0.14);
            }
            const li = row_s + ix;
            s.disp[li] = dune_h;
            ctx.norm_h[row_g + ix] = rocky_h;
            s.alb[li] = alb;
            s.track[li] = 0.0;
            s.ao[li] = ao;
            s.ejecta[li] = std.math.clamp(ejecta, 0.0, 1.0);
            s.cbowl[li] = 0.0;
        }
    }
}

fn evalCraterPass(ctx: *const BakeCtx, s: Strip, row_lo: usize, row_hi: usize) void {
    const img_w: usize = size;
    for (ctx.craters) |cr| {
        if (cr.y1 < row_lo or cr.y0 >= row_hi) continue;
        const d_k = std.math.clamp(cr.depth / 2.2, 0.20, 1.12);
        const size_sc = @min(cr.r / 9.5, 1.35);
        const has_rock = (cr.r >= 3.0);
        for (@max(cr.y0, row_lo)..@min(cr.y1 + 1, row_hi)) |iy| {
            const py = world_min + (@as(f32, @floatFromInt(iy)) + 0.5) * texel_m;
            const dy = py - cr.y;
            if (dy * dy >= cr.ext_r2) continue;
            const row_s = (iy - row_lo) * img_w;
            const row_g = iy * img_w;
            for (cr.x0..cr.x1 + 1) |ix| {
                const px = world_min + (@as(f32, @floatFromInt(ix)) + 0.5) * texel_m;
                const dx = px - cr.x;
                const dist2 = dx * dx + dy * dy;
                if (dist2 >= cr.ext_r2) continue;
                const dist = @sqrt(dist2);
                const inv_d = if (dist > 1e-4) 1.0 / dist else 0.0;
                const c1 = [2]f32{ dx * inv_d, dy * inv_d };
                const c2 = cmul(c1, c1);
                const c3 = cmul(c2, c1);
                const c5 = cmul(c2, c3);
                const c7 = cmul(c3, cmul(c2, c2));
                const cr_lo = if (has_rock) valNoise(px * cr.noise_freq_lo, py * cr.noise_freq_lo, cr.seed) else 0.5;
                const cr_hi = if (has_rock) valNoise(px * cr.noise_freq_hi, py * cr.noise_freq_hi, cr.seed +% 71) else 0.5;
                const warp = 1.0 + 0.068 * cdot(cr.p[0], c2) + 0.052 * cdot(cr.p[1], c3) + 0.036 * cdot(cr.p[2], c5) + 0.024 * cdot(cr.p[3], c7) + (cr_lo - 0.5) * 0.145 + (cr_hi - 0.5) * 0.072;
                const rw = (dist * cr.inv_r) / warp;
                if (rw >= 2.25) continue;
                const vp = pt(px, py);
                const mask: f32 = if (cr.outer_only) smooth(1.0, 6.0, outsideArenaDist(px, py)) else (1.0 - smooth(0.05, 0.16, T.pave(vp))) * (1.0 - smooth(0.10, 0.26, T.laneAt(vp))) * smooth(0.85, 1.85, T.water(vp)) * smooth(0.05, 0.55, T.wall(vp));
                if (mask <= 0.002) continue;

                const q = (rw - 1.0) * (if (rw < 1.0) cr.w_in_inv else cr.w_out_inv);
                const rim_norm = @exp(-q * q);
                const rim = cr.rim_h * rim_norm * smooth(2.05, 1.48, rw) * (1.0 + (cr_lo - 0.5) * 0.28 + (cr_hi - 0.5) * 0.18);
                var bowl: f32 = 0.0;
                var in_bowl: f32 = 0.0;
                if (rw < 1.0) {
                    const ub = 1.0 - rw * rw;
                    var bf = 0.72 * ub + 0.28 * ub * ub;
                    if (cr.hero_t > 0.001) {
                        const floor_dish = if (rw < 0.55) 0.08 * (1.0 - (rw * rw) * (1.0 / (0.55 * 0.55))) else 0.0;
                        const wd = if (cr.r >= 18.0) blk: {
                            const b1 = 0.62 + (cr_lo - 0.5) * 0.075 + 0.020 * cdot(cr.p[1], c3);
                            const b2 = 0.82 + (cr_lo - 0.5) * 0.055 + 0.016 * cdot(cr.p[2], c5);
                            break :blk 1.0 - (smooth(0.42, b1, rw) * 0.30 + smooth(b1 + 0.040, b2, rw) * 0.36 + smooth(b2 + 0.035, 0.99, rw) * 0.34);
                        } else blk: {
                            const br = 0.71 + (cr_lo - 0.5) * 0.085 + 0.024 * cdot(cr.p[1], c3);
                            break :blk 1.0 - (smooth(0.44, br, rw) * 0.40 + smooth(br + 0.045, 0.99, rw) * 0.60);
                        };
                        bf = mix(bf, wd * 0.92 + floor_dish, cr.hero_t);
                    }
                    bowl = cr.depth * bf;
                    in_bowl = smooth(1.0, 0.48, rw);
                }
                const h_macro = (rim - bowl) * mask;
                var h_meso: f32 = 0.0;
                var rubble_mottle: f32 = 0.0;
                var blk_h: f32 = 0.0;
                if (has_rock and rw < 1.72) {
                    const cr_fine = valNoise(px * 1.15, py * 1.15, cr.seed +% 193) - 0.5;
                    const wb = smooth(0.44, 0.66, rw) * smooth(1.02, 0.86, rw);
                    const fb = smooth(0.62, 0.36, rw) * cr.hero_t;
                    if (cr.hero_t > 0.25 and rw > 0.86) {
                        const blk_n = ridgedNoise(px * 0.58 + cr.p[0][0] * 3.1, py * 0.58 + cr.p[0][1] * 3.1, cr.seed +% 311);
                        blk_h = smooth(0.46, 0.92, blk_n) * smooth(0.86, 1.02, rw) * smooth(1.72, 1.08, rw) * cr.hero_t;
                    }
                    const scree = (cdot(cr.p[3], c7) + 0.65 * (c5[0] * cr.p[2][1] - c5[1] * cr.p[2][0])) * 0.105 * wb;
                    const crag = ((cr_hi - 0.5) * 0.30 + cr_fine * 0.15) * wb + ((cr_hi - 0.5) * 0.36 + (cr_lo - 0.5) * 0.22 + cr_fine * 0.14) * rim_norm * cr.sharp + ((cr_hi - 0.5) * 0.36 + cr_fine * 0.24) * fb + blk_h * 0.26;
                    h_meso = (scree + crag) * size_sc * mask;
                    rubble_mottle = ((cr_hi - 0.5) * 0.19 + cr_fine * 0.15) * (fb + wb * 0.7) * mask;
                }
                const li = row_s + ix;
                const gi = row_g + ix;
                if (cr.r >= 3.6 and rw < 0.98) s.cbowl[li] = @max(s.cbowl[li], smooth(0.98, 0.76, rw) * mask);
                if (cr.outer_only) {
                    const sup = 1.0 - 0.68 * in_bowl * mask;
                    s.disp[li] = s.disp[li] * sup + h_macro;
                    ctx.norm_h[gi] = ctx.norm_h[gi] * sup + h_macro + h_meso;
                } else ctx.norm_h[gi] += h_macro + h_meso;

                const ray_v = if (cr.rays > 0.02 and rw > 0.88) @max(0.0, 0.46 * cdot(cr.p[1], c3) + 0.36 * cdot(cr.p[2], c5) + 0.42 * cdot(cr.p[3], c7)) * smooth(0.88, 1.06, rw) * smooth(2.22, 1.12, rw) * cr.rays * (0.75 + 0.5 * cr_hi) else 0.0;
                const rim_crest = rim_norm * rim_norm;
                s.alb[li] += (rim_norm * (0.18 + 0.16 * cr.sharp) * (0.70 + 0.60 * cr_hi) + rim_crest * 0.11 * cr.hero_t + ray_v * 0.19 + blk_h * 0.08 - smooth(0.56, 0.08, rw) * 0.075 * d_k) * mask + rubble_mottle;
                s.ejecta[li] = std.math.clamp(@max(s.ejecta[li], s.ejecta[li] * 0.42 + (rim_norm * (0.58 + 0.40 * cr.sharp) + rim_crest * 0.24 * cr.hero_t + ray_v * 0.60 + blk_h * 0.30 + @max(0.0, rubble_mottle) * 1.4) * mask), 0.0, 1.0);

                const sun_dot = c1[0] * ctx.sun2_x + c1[1] * ctx.sun2_y;
                var crater_ao: f32 = 1.0;
                if (rw < 1.03) {
                    const up_c = smooth(-0.14, 0.58, sun_dot) * smooth(1.01, 0.84, rw) * smooth(0.46, 0.74, rw);
                    const fl_s = smooth(0.02, 0.66, sun_dot) * smooth(0.76, 0.20, rw);
                    crater_ao = 1.0 - (d_k * (0.12 * in_bowl + 0.58 * up_c + 0.24 * fl_s) * mask + @max(0.0, -rubble_mottle) * 0.9);
                } else if (cr.outer_only and rw < 1.62 and sun_dot < -0.14) {
                    crater_ao = 1.0 - d_k * 0.24 * smooth(-0.14, -0.78, sun_dot) * smooth(1.00, 1.12, rw) * smooth(1.60, 1.16, rw) * mask;
                }
                s.ao[li] = @min(s.ao[li], std.math.clamp(crater_ao, 0.20, 1.0));
            }
        }
    }
}

fn evalTrackPass(ctx: *const BakeCtx, s_track: []f32, row_lo: usize, row_hi: usize) void {
    const img_w: usize = size;
    for (ctx.tracks) |seg| {
        if (seg.y1 < row_lo or seg.y0 >= row_hi) continue;
        for (@max(seg.y0, row_lo)..@min(seg.y1 + 1, row_hi)) |iy| {
            const py = world_min + (@as(f32, @floatFromInt(iy)) + 0.5) * texel_m;
            const dya = py - seg.ay;
            const row_s = (iy - row_lo) * img_w;
            for (seg.x0..seg.x1 + 1) |ix| {
                const px = world_min + (@as(f32, @floatFromInt(ix)) + 0.5) * texel_m;
                const dxa = px - seg.ax;
                const proj = dxa * seg.tx + dya * seg.ty;
                if (proj < -0.12 or proj > seg.len + 0.12) continue;
                const d_perp = @abs(-dxa * seg.ty + dya * seg.tx);
                if (d_perp * d_perp >= seg.r_max2) continue;
                const s_arc = seg.s0 + std.math.clamp(proj, 0.0, seg.len);
                const dw = @abs(d_perp - seg.half_gauge);
                const rut = @exp(-(dw * dw) * seg.hw_inv2);
                const dust_var = 0.86 + 0.14 * valNoise(px * 0.52, py * 0.52, seg.noise_seed);
                const d_out = d_perp - seg.outer_off;
                const berm_v = 0.42 * @exp(-(d_out * d_out) * seg.berm_inv2) * (0.84 + 0.16 * dust_var);
                var fade = 0.84 + 0.16 * @sin(s_arc * 0.13 + seg.fade_phase);
                if (!seg.closed) fade *= smooth(0.0, 3.2, s_arc) * smooth(seg.total_len, seg.total_len - 3.2, s_arc);
                const prof = (-rut * dust_var + berm_v * (1.0 - 0.88 * rut)) * fade * seg.strength;
                const cur = s_track[row_s + ix];
                if ((prof < 0.0 and prof < cur) or (prof >= 0.0 and cur >= 0.0 and prof > cur)) s_track[row_s + ix] = prof;
            }
        }
    }
}

inline fn bankAO(d: f32, lo_v: f32, mid_w: f32, mid_a: f32, mid_b: f32, hi_w: f32, hi_a: f32, hi_b: f32) f32 {
    return lo_v + mid_w * smooth(mid_a, mid_b, d) + hi_w * smooth(hi_a, hi_b, d);
}
inline fn addMound(nh: *f32, alb: *f32, ej: *f32, w: f32, kh: f32, ka: f32, ke: f32) void {
    nh.* += w * kh;
    alb.* += w * ka;
    ej.* = std.math.clamp(ej.* + w * ke, 0.0, 1.0);
}

fn evalComposePass(ctx: *const BakeCtx, s: Strip, row_lo: usize, row_hi: usize) void {
    const img_w: usize = size;
    for (row_lo..row_hi) |iy| {
        const py = world_min + (@as(f32, @floatFromInt(iy)) + 0.5) * texel_m;
        const near_y = py >= -18.0 and py <= T.size + 18.0;
        const row_s = (iy - row_lo) * img_w;
        const row_g = iy * img_w;
        for (0..img_w) |ix| {
            const px = world_min + (@as(f32, @floatFromInt(ix)) + 0.5) * texel_m;
            var disp_mask = smooth(3.5, 10.0, outsideArenaDist(px, py));
            const li = row_s + ix;
            const gi = row_g + ix;
            var ao = s.ao[li];
            var alb = s.alb[li];
            var ejecta = s.ejecta[li];
            var track = s.track[li];
            var wet: f32 = 0.0;
            const vp = pt(px, py);
            const near_arena = near_y and px >= -18.0 and px <= T.size + 18.0;
            if (near_arena) for (bastions) |b| {
                const bd = vp.dist(b);
                if (bd < 9.2) disp_mask *= smooth(4.6, 8.8, bd);
            };
            const disp_val = s.disp[li] * disp_mask;
            track *= 1.0 - s.cbowl[li] * 0.97;
            if (disp_val < -0.75) track *= smooth(-1.60, -0.75, disp_val);

            if (near_arena) {
                const in_map = px >= 0.0 and px < T.size and py >= 0.0 and py < T.size;
                const d_wall = T.wall(vp);
                const d_water = T.water(vp);
                const pave_v = if (in_map) T.pave(vp) else 0.0;
                const wid = if (in_map) T.wallIdAt(vp) else 0;
                const is_outer = !in_map or (wid > 0 and wid < ctx.outer_wid.len and ctx.outer_wid[wid]);
                if (d_water < 3.75) wet = 1.0 - smooth(0.15, 3.35, d_water + (valNoise(px * 0.45, py * 0.45, 313) - 0.5) * 0.44 * smooth(0.15, 0.85, d_water));
                const d_bfnt = vp.dist(blue_fnt);
                const d_rfnt = vp.dist(red_fnt);
                var track_ok: f32 = 1.0;

                if (in_map and !is_outer) {
                    if (d_wall >= -0.35) {
                        ao = @min(ao, bankAO(d_wall, 0.42, 0.36, -0.15, 0.72, 0.22, 0.25, 2.55));
                        if (d_wall < 1.75 and pave_v < 0.45) addMound(&ctx.norm_h[gi], &alb, &ejecta, smooth(1.65, 0.05, d_wall) * smooth(-0.20, 0.08, d_wall) * (1.0 - smooth(0.15, 0.45, pave_v)), 0.14, 0.06, 0.22);
                    } else ao = @min(ao, 0.38);
                    track_ok = smooth(0.15, 0.55, d_wall);
                } else {
                    const dof = (-d_wall) - 2.15;
                    if (d_bfnt > 9.4 and d_rfnt > 10.4) {
                        if (dof >= -0.35 and dof < 4.2) {
                            ao = @min(ao, bankAO(dof, 0.40, 0.36, -0.20, 0.95, 0.24, 0.40, 3.75));
                            if (dof > -0.22 and dof < 4.0) {
                                const wn = valNoise(px * 0.14, py * 0.14, 347);
                                addMound(&ctx.norm_h[gi], &alb, &ejecta, smooth(2.85 + wn * 1.15, 0.05, dof) * smooth(-0.22, 0.12, dof) * (0.72 + 0.45 * wn), 0.23, 0.065, 0.34);
                            }
                        } else if (dof < -0.35) ao = @min(ao, 0.38);
                    }
                    track_ok = smooth(0.25, 0.80, dof);
                }

                const lane_keep = 1.0 - smooth(0.32, 0.72, if (in_map) T.laneAt(vp) else 0.0) * 0.85;
                for (breaches) |br| {
                    const shift: f32 = if (br.major) 0.8 else 2.0;
                    const dx_b = px - (br.x + br.ox * shift);
                    const dy_b = py - (br.y + br.oy * shift);
                    if (@abs(dx_b) >= br.r + 1.6 or @abs(dy_b) >= br.r + 1.6) continue;
                    const rn = std.math.hypot((dx_b * (-br.oy) + dy_b * br.ox) / br.r, (dx_b * br.ox + dy_b * br.oy) / (br.r * 0.78));
                    if (rn >= 1.25) continue;
                    const rub_n = valNoise(px * 0.78, py * 0.78, 577);
                    const rub_hi = valNoise(px * 2.10, py * 2.10, 619);
                    const out_b = smooth(if (br.major) -4.2 else -2.4, if (br.major) -0.6 else 0.8, (px - br.x) * br.ox + (py - br.y) * br.oy) * lane_keep;
                    const w_br = smooth(1.06, 0.14, rn + (rub_n - 0.5) * 0.28) * out_b * br.strength;
                    if (w_br > 0.002) {
                        ao = @min(ao, 1.0 - w_br * (0.38 + 0.16 * (1.0 - rub_hi)));
                        alb -= w_br * (0.09 + 0.05 * (1.0 - rub_n));
                        ctx.norm_h[gi] += (if (br.major) -0.095 * smooth(0.88, 0.18, rn) * out_b * br.strength else 0.0) + w_br * (rub_hi - 0.38) * 0.20;
                        ejecta = std.math.clamp(ejecta + w_br * 0.34, 0.0, 1.0);
                        track_ok *= 1.0 - smooth(0.55, 0.12, rn) * out_b * 0.85;
                    }
                }
                for (overpasses) |op| if (@abs(px - op.x) < 7.5 and @abs(py - op.y) < 7.5) {
                    track_ok = @max(track_ok, smooth(4.8, 3.6, @abs((px - op.x) + (py - op.y)) * 0.70710678) * smooth(6.4, 4.4, @abs(-(px - op.x) + (py - op.y)) * 0.70710678));
                };
                for (bastions) |b| {
                    const db = vp.dist(b) - 4.60;
                    if (db < 3.6) {
                        ao = @min(ao, bankAO(db, 0.40, 0.38, -0.30, 0.95, 0.22, 0.40, 3.40));
                        if (db > -0.25 and db < 2.5) addMound(&ctx.norm_h[gi], &alb, &ejecta, smooth(2.45, 0.05, db) * smooth(-0.25, 0.12, db), 0.17, 0.05, 0.24);
                        track_ok *= smooth(0.25, 1.05, db);
                    }
                }
                for ([_]struct { d: f32, r_lo: f32, r_hi: f32, r_k: f32, a0: f32, b0: f32, a1: f32 }{
                    .{ .d = d_bfnt, .r_lo = 7.1, .r_hi = 11.2, .r_k = 7.65, .a0 = 0.44, .b0 = 0.36, .a1 = 3.20 },
                    .{ .d = d_rfnt, .r_lo = 8.1, .r_hi = 12.6, .r_k = 8.65, .a0 = 0.42, .b0 = 0.38, .a1 = 3.50 },
                }) |fnt| {
                    if (fnt.d <= fnt.r_lo) {
                        track_ok = 0.0;
                    } else if (fnt.d < fnt.r_hi) {
                        const df = fnt.d - fnt.r_k;
                        ao = @min(ao, bankAO(df, fnt.a0, fnt.b0, -0.25, 1.00 + (fnt.a1 - 3.20) * 0.33, 0.20, 0.40 + (fnt.a1 - 3.20) * 0.16, fnt.a1));
                        track_ok *= smooth(0.20, 0.90, df);
                    }
                }
                track *= track_ok * smooth(0.22, 0.72, d_water) * (1.0 - smooth(0.18, 0.38, pave_v));
                const reg = (1.0 - smooth(0.16, 0.56, pave_v)) * smooth(-0.35, 0.45, d_water);
                ctx.norm_h[gi] *= reg;
                alb = mix(1.0, alb, 0.15 + 0.85 * reg);
                ejecta *= reg;
            }
            if (@abs(track) > 0.002) {
                ctx.norm_h[gi] += track * 0.13;
                ao *= 1.0 + @min(track, 0.0) * 0.34;
                alb += track * 0.085;
                ejecta = std.math.clamp(ejecta + @max(track, 0.0) * 0.26, 0.0, 1.0);
            }
            const o = gi * 4;
            ctx.l0[o..][0..4].* = .{ u8f((alb - 0.60) * (1.0 / 0.80)), u8f(track * 0.5 + 0.5), u8f(ao), u8f(wet) };
            ctx.l1[o + 2] = u8f((disp_val + 4.0) * (1.0 / 8.0));
            ctx.l1[o + 3] = u8f(ejecta);
        }
    }
}

fn stripWorker(ctx: *const BakeCtx, tid: usize) void {
    @setRuntimeSafety(false);
    const sn = strip_rows * @as(usize, size);
    const b = ctx.scratch[tid * 6 * sn ..];
    const s: Strip = .{ .disp = b[0..sn], .alb = b[sn .. 2 * sn], .track = b[2 * sn .. 3 * sn], .ao = b[3 * sn .. 4 * sn], .ejecta = b[4 * sn .. 5 * sn], .cbowl = b[5 * sn .. 6 * sn] };
    while (true) {
        const st = ctx.next_strip.fetchAdd(1, .monotonic);
        if (st >= strip_count) return;
        const r0 = st * strip_rows;
        const r1 = r0 + strip_rows;
        evalBasePass(ctx, s, r0, r1);
        evalCraterPass(ctx, s, r0, r1);
        evalTrackPass(ctx, s.track, r0, r1);
        evalComposePass(ctx, s, r0, r1);
    }
}

const SobelCtx = struct { norm_h: []const f32, l1: []u8, next_strip: *std.atomic.Value(usize) };
fn sobelWorker(ctx: *const SobelCtx) void {
    @setRuntimeSafety(false);
    const img_w: usize = size;
    const nh = ctx.norm_h;
    const inv_8_dx: f32 = 1.0 / (8.0 * texel_m);
    while (true) {
        const st = ctx.next_strip.fetchAdd(1, .monotonic);
        if (st >= strip_count) return;
        const r0 = st * strip_rows;
        for (r0..r0 + strip_rows) |y| {
            const rm = (if (y > 0) y - 1 else 0) * img_w;
            const rc = y * img_w;
            const rp = (if (y + 1 < img_w) y + 1 else img_w - 1) * img_w;
            for (0..img_w) |x| {
                const xm = if (x > 0) x - 1 else 0;
                const xp = if (x + 1 < img_w) x + 1 else img_w - 1;
                const dx = ((nh[rm + xp] + 2.0 * nh[rc + xp] + nh[rp + xp]) - (nh[rm + xm] + 2.0 * nh[rc + xm] + nh[rp + xm])) * inv_8_dx;
                const dy = ((nh[rp + xm] + 2.0 * nh[rp + x] + nh[rp + xp]) - (nh[rm + xm] + 2.0 * nh[rm + x] + nh[rm + xp])) * inv_8_dx;
                const inv = 1.0 / @sqrt(dx * dx + dy * dy + 1.0);
                ctx.l1[(rc + x) * 4 + 0] = u8f(-dx * inv * 0.5 + 0.5);
                ctx.l1[(rc + x) * 4 + 1] = u8f(-dy * inv * 0.5 + 0.5);
            }
        }
    }
}

const MipCtx = struct { src0: []const u8, dst0: []u8, src1: []const u8, dst1: []u8, ps: usize, cs: usize };
fn downsampleRows(ctx: *const MipCtx, y0: usize, y1: usize) void {
    @setRuntimeSafety(false);
    for (y0..y1) |y| for (0..ctx.cs) |x| {
        const p00 = (y * 2 * ctx.ps + x * 2) * 4;
        const p10 = p00 + 4;
        const p01 = ((y * 2 + 1) * ctx.ps + x * 2) * 4;
        const p11 = p01 + 4;
        const d = (y * ctx.cs + x) * 4;
        for (0..4) |ch| ctx.dst0[d + ch] = trim.avg4(ctx.src0, p00, p10, p01, p11, ch);
        var sx: f32 = 0.0;
        var sy: f32 = 0.0;
        var sz: f32 = 0.0;
        for ([4]usize{ p00, p10, p01, p11 }) |p| {
            const nx = @as(f32, @floatFromInt(ctx.src1[p + 0])) * (2.0 / 255.0) - 1.0;
            const ny = @as(f32, @floatFromInt(ctx.src1[p + 1])) * (2.0 / 255.0) - 1.0;
            sx += nx;
            sy += ny;
            sz += @sqrt(@max(1.0 - nx * nx - ny * ny, 0.01));
        }
        const inv = 1.0 / @sqrt(sx * sx + sy * sy + sz * sz + 1e-8);
        ctx.dst1[d..][0..4].* = .{ u8f(sx * inv * 0.5 + 0.5), u8f(sy * inv * 0.5 + 0.5), trim.avg4(ctx.src1, p00, p10, p01, p11, 2), trim.avg4(ctx.src1, p00, p10, p01, p11, 3) };
    };
}

pub fn build(gpa: std.mem.Allocator) !Atlas {
    T.ensure();
    var outer_wid: [1024]bool = @splat(false);
    for (0..592) |i| {
        const t = (@as(f32, @floatFromInt(i)) + 0.5) * (T.size / 592.0);
        for ([4]Vec2{ pt(0.125, t), pt(T.size - 0.125, t), pt(t, 0.125), pt(t, T.size - 0.125) }) |bp| {
            const wid = T.wallIdAt(bp);
            if (wid > 0 and wid < outer_wid.len) outer_wid[wid] = true;
        }
    }
    const craters = try buildCraterList(gpa);
    defer gpa.free(craters);
    const tracks = try buildTrackList(gpa);
    defer gpa.free(tracks);

    var offsets: [mips]usize = undefined;
    const data = try trim.allocAtlas(gpa, size, layers, &offsets);
    errdefer gpa.free(data);
    const img_w: usize = size;
    const norm_h = try gpa.alloc(f32, img_w * img_w);
    defer gpa.free(norm_h);
    const nt: usize = @max(1, @min(std.Thread.getCpuCount() catch 4, max_threads));
    const scratch = try gpa.alloc(f32, nt * 6 * strip_rows * img_w);
    defer gpa.free(scratch);
    const lb = img_w * img_w * 4;
    const sx = style.sun_dir[0];
    const sy = -style.sun_dir[2];
    const s_inv = 1.0 / @sqrt(sx * sx + sy * sy + 1e-8);

    var next_strip = std.atomic.Value(usize).init(0);
    const bctx: BakeCtx = .{ .craters = craters, .tracks = tracks, .outer_wid = &outer_wid, .norm_h = norm_h, .l0 = data[0..lb], .l1 = data[lb .. 2 * lb], .sun2_x = sx * s_inv, .sun2_y = sy * s_inv, .scratch = scratch, .next_strip = &next_strip };
    trim.runPool(max_threads, nt, &bctx, stripWorker, true);

    var next_sobel = std.atomic.Value(usize).init(0);
    const sctx: SobelCtx = .{ .norm_h = norm_h, .l1 = data[lb .. 2 * lb], .next_strip = &next_sobel };
    trim.runPool(max_threads, nt, &sctx, sobelWorker, false);

    for (1..mips) |m| {
        const ps: usize = size >> @intCast(m - 1);
        const cs: usize = size >> @intCast(m);
        const ps_b = ps * ps * 4;
        const cs_b = cs * cs * 4;
        const mctx: MipCtx = .{ .src0 = data[offsets[m - 1]..][0..ps_b], .dst0 = data[offsets[m]..][0..cs_b], .src1 = data[offsets[m - 1] + ps_b ..][0..ps_b], .dst1 = data[offsets[m] + cs_b ..][0..cs_b], .ps = ps, .cs = cs };
        trim.mipRows(max_threads, nt, cs, &mctx, downsampleRows);
    }
    return .{ .data = data, .offsets = offsets };
}
