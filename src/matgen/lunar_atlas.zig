const std = @import("std");
const Vec2 = @import("math").Vec2;
const T = @import("../sim/terrain.zig");
const style = @import("../style.zig");

pub const size: u32 = 2048;
pub const mips: u32 = 12;
pub const layers: u32 = 2;

pub const world_min: f32 = -84.0;
pub const world_span: f32 = 316.0;
pub const texel_m: f32 = world_span / @as(f32, @floatFromInt(size));
const inv_texel_m: f32 = @as(f32, @floatFromInt(size)) / world_span;

const strip_rows: usize = 32;
const strip_count: usize = @as(usize, size) / strip_rows;
const max_threads: usize = 16;

const outer_wall_thick: f32 = 2.15;
const blue_fnt = Vec2{ .x = 6.22, .y = 6.22 };
const red_fnt = Vec2{ .x = 141.78, .y = 141.78 };
const bastions = [4]Vec2{
    .{ .x = -4.5, .y = 47.0 },
    .{ .x = 47.0, .y = -4.5 },
    .{ .x = 101.0, .y = 152.5 },
    .{ .x = 152.5, .y = 101.0 },
};
const overpasses = [2]Vec2{
    .{ .x = 13.5, .y = 134.5 },
    .{ .x = 134.5, .y = 13.5 },
};
const BreachZone = struct { x: f32, y: f32, r: f32, ox: f32, oy: f32, strength: f32, major: bool };
const breaches = [10]BreachZone{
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

pub const Atlas = struct {
    data: []u8,
    offsets: [mips]usize,

    pub fn deinit(a: *Atlas, gpa: std.mem.Allocator) void {
        gpa.free(a.data);
    }
};

inline fn u8f(x: f32) u8 {
    return @intFromFloat(std.math.clamp(x, 0.0, 1.0) * 255.0 + 0.5);
}

inline fn smooth(a: f32, b: f32, x: f32) f32 {
    const t = std.math.clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

inline fn mix(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

inline fn hash2i(ix: i32, iy: i32, seed: u32) f32 {
    var h: u32 = @bitCast(ix *% 374761393 +% iy *% 668265263);
    h ^= seed *% 2246822519;
    h = (h ^ (h >> 13)) *% 1274126177;
    return @as(f32, @floatFromInt((h ^ (h >> 16)) & 0xFFFF)) * (1.0 / 65535.0);
}

inline fn hash1u(n: u32, seed: u32) f32 {
    var h: u32 = n *% 747796405 +% seed *% 2891336453 +% 277803737;
    h ^= h >> 16;
    h *%= 0x7feb352d;
    h ^= h >> 15;
    h *%= 0x846ca68b;
    h ^= h >> 16;
    return @as(f32, @floatFromInt(h & 0xFFFF)) * (1.0 / 65535.0);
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
    const a = mix(hash2i(ix, iy, seed), hash2i(ix + 1, iy, seed), tx);
    const b = mix(hash2i(ix, iy + 1, seed), hash2i(ix + 1, iy + 1, seed), tx);
    return mix(a, b, ty);
}

inline fn ridgedNoise(x: f32, y: f32, seed: u32) f32 {
    const v = 1.0 - @abs(valNoise(x, y, seed) * 2.0 - 1.0);
    return v * v;
}

inline fn simToTexelLo(v: f32) usize {
    const f = @floor((v - world_min) * inv_texel_m - 0.5);
    if (f <= 0.0) return 0;
    const max_i: f32 = @floatFromInt(size - 1);
    if (f >= max_i) return @as(usize, size - 1);
    return @intFromFloat(f);
}

inline fn simToTexelHi(v: f32) usize {
    const f = @ceil((v - world_min) * inv_texel_m - 0.5);
    if (f <= 0.0) return 0;
    const max_i: f32 = @floatFromInt(size - 1);
    if (f >= max_i) return @as(usize, size - 1);
    return @intFromFloat(f);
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
    ext_r: f32,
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
    p2a: f32,
    p2b: f32,
    p3a: f32,
    p3b: f32,
    p5a: f32,
    p5b: f32,
    p7a: f32,
    p7b: f32,
    x0: usize,
    y0: usize,
    x1: usize,
    y1: usize,
};

fn makeCrater(x: f32, y: f32, r: f32, depth: f32, rim_h: f32, sharp: f32, rays: f32, seed: u32, outer_only: bool) Crater {
    const ext_mult: f32 = if (!outer_only) 1.55 else (1.76 + 0.54 * rays);
    const ext_r = r * ext_mult;
    const w_in = mix(0.20, 0.11, sharp);
    const w_out = mix(0.44, 0.28, sharp);
    const a2 = hash1u(seed, 11) * std.math.tau;
    const a3 = hash1u(seed, 23) * std.math.tau;
    const a5 = hash1u(seed, 37) * std.math.tau;
    const a7 = hash1u(seed, 53) * std.math.tau;
    return .{
        .x = x,
        .y = y,
        .r = r,
        .inv_r = 1.0 / r,
        .ext_r = ext_r,
        .ext_r2 = ext_r * ext_r,
        .depth = depth,
        .rim_h = rim_h,
        .sharp = sharp,
        .rays = rays,
        .hero_t = smooth(3.6, 8.0, r),
        .w_in_inv = 1.0 / w_in,
        .w_out_inv = 1.0 / w_out,
        .noise_freq_lo = 1.85 / @max(r, 2.2),
        .noise_freq_hi = 4.90 / @max(r, 2.2),
        .seed = seed,
        .outer_only = outer_only,
        .p2a = @cos(a2),
        .p2b = @sin(a2),
        .p3a = @cos(a3),
        .p3b = @sin(a3),
        .p5a = @cos(a5),
        .p5b = @sin(a5),
        .p7a = @cos(a7),
        .p7b = @sin(a7),
        .x0 = simToTexelLo(x - ext_r),
        .y0 = simToTexelLo(y - ext_r),
        .x1 = simToTexelHi(x + ext_r),
        .y1 = simToTexelHi(y + ext_r),
    };
}

const HeroCraterSpec = struct { x: f32, y: f32, r: f32, depth: f32, rim_h: f32, sharp: f32, rays: f32 };

const hero_craters = [_]HeroCraterSpec{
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

    for (hero_craters, 0..) |hc, i| {
        try list.append(gpa, makeCrater(hc.x, hc.y, hc.r, hc.depth, hc.rim_h, hc.sharp, hc.rays, @intCast(101 + i * 17), true));
    }

    var placed_outer: usize = 0;
    var attempt: u32 = 0;
    while (placed_outer < 38 and attempt < 900) : (attempt += 1) {
        const u_x = @mod(@as(f32, @floatFromInt(attempt)) * 0.61803399 + hash1u(attempt, 307) * 0.18, 1.0);
        const u_y = @mod(@as(f32, @floatFromInt(attempt)) * 0.38196601 + hash1u(attempt, 419) * 0.18, 1.0);
        const cx = world_min + 8.0 + u_x * (world_span - 16.0);
        const cy = world_min + 8.0 + u_y * (world_span - 16.0);
        const size_u = hash1u(attempt, 521);
        const r = 1.8 + size_u * size_u * 3.0;

        const out_d = outsideArenaDist(cx, cy);
        if (out_d < 16.5 + r * 1.1) continue;

        var clash = false;
        for (list.items, 0..) |other, oi| {
            const dx = cx - other.x;
            const dy = cy - other.y;
            const d2 = dx * dx + dy * dy;
            const min_sep = if (oi < hero_craters.len)
                (other.r * 1.24 + r * 1.15)
            else
                (other.r + r) * 1.65;
            if (d2 < min_sep * min_sep) {
                clash = true;
                break;
            }
        }
        if (clash) continue;

        const sharp = 0.34 + 0.56 * hash1u(attempt, 631);
        const depth = r * (0.11 + 0.045 * sharp);
        const rim_h = depth * (0.34 + 0.10 * sharp);
        const rays = if (sharp > 0.72 and r > 3.2) (sharp - 0.66) * 1.2 else 0.0;
        try list.append(gpa, makeCrater(cx, cy, r, depth, rim_h, sharp, rays, 2000 + attempt * 13, true));
        placed_outer += 1;
    }

    var placed_pits: usize = 0;
    attempt = 0;
    while (placed_pits < 36 and attempt < 600) : (attempt += 1) {
        const hc = hero_craters[@as(usize, attempt % hero_craters.len)];
        const ang = hash1u(attempt, 1301) * std.math.tau;
        const rad = hc.r * (1.26 + hash1u(attempt, 1423) * 0.92);
        const cx = hc.x + @cos(ang) * rad;
        const cy = hc.y + @sin(ang) * rad;
        if (cx < world_min + 5.0 or cx > world_min + world_span - 5.0 or cy < world_min + 5.0 or cy > world_min + world_span - 5.0) continue;
        const r = 0.9 + hash1u(attempt, 1783) * 1.3;
        if (outsideArenaDist(cx, cy) < 18.0 + r) continue;

        var clash = false;
        for (hero_craters) |other| {
            const dx = cx - other.x;
            const dy = cy - other.y;
            if (dx * dx + dy * dy < (other.r * 1.08 + r) * (other.r * 1.08 + r)) {
                clash = true;
                break;
            }
        }
        if (clash) continue;

        const sharp = 0.45 + 0.45 * hash1u(attempt, 1901);
        const depth = r * (0.12 + 0.04 * sharp);
        const rim_h = depth * 0.34;
        try list.append(gpa, makeCrater(cx, cy, r, depth, rim_h, sharp, 0.0, 5000 + attempt * 23, true));
        placed_pits += 1;
    }

    var interior_centers: [32]Vec2 = undefined;
    var placed_int: usize = 0;
    attempt = 0;
    while (placed_int < 24 and attempt < 1200) : (attempt += 1) {
        const cx = 10.0 + hash1u(attempt, 733) * 128.0;
        const cy = 10.0 + hash1u(attempt, 857) * 128.0;
        const p = Vec2{ .x = cx, .y = cy };
        const r = 0.9 + hash1u(attempt, 971) * 1.4;

        if (T.pave(p) > 0.08) continue;
        if (T.laneAt(p) > 0.15) continue;
        if (T.water(p) < 2.2 + r) continue;
        if (T.wall(p) < 0.75 + r * 0.55) continue;

        var too_close = false;
        for (interior_centers[0..placed_int]) |ic| {
            const dx = cx - ic.x;
            const dy = cy - ic.y;
            if (dx * dx + dy * dy < 10.5 * 10.5) {
                too_close = true;
                break;
            }
        }
        if (too_close) continue;

        interior_centers[placed_int] = p;
        placed_int += 1;
        const sharp = 0.40 + 0.45 * hash1u(attempt, 1087);
        const depth = 0.10 + 0.10 * hash1u(attempt, 1193);
        const rim_h = depth * 0.34;
        try list.append(gpa, makeCrater(cx, cy, r, depth, rim_h, sharp, 0.0, 9000 + attempt * 19, false));
    }

    return list.toOwnedSlice(gpa);
}

const TrackSeg = struct {
    ax: f32,
    ay: f32,
    tx: f32,
    ty: f32,
    len: f32,
    inv_len: f32,
    s0: f32,
    total_len: f32,
    half_gauge: f32,
    hw_inv2: f32,
    outer_off: f32,
    berm_inv2: f32,
    r_max2: f32,
    strength: f32,
    closed: bool,
    fade_phase: f32,
    noise_seed: u32,
    x0: usize,
    y0: usize,
    x1: usize,
    y1: usize,
};

const TrackSpec = struct {
    pts: []const Vec2,
    half_gauge: f32 = 0.56,
    tire_w: f32 = 0.28,
    strength: f32 = 0.92,
    closed: bool = false,
    parallel_off: f32 = 0.0,
    seed: u32 = 1,
};

fn catmullRom(p0: Vec2, p1: Vec2, p2: Vec2, p3: Vec2, t: f32) Vec2 {
    const t2 = t * t;
    const t3 = t2 * t;
    const x = 0.5 * ((2.0 * p1.x) + (-p0.x + p2.x) * t +
        (2.0 * p0.x - 5.0 * p1.x + 4.0 * p2.x - p3.x) * t2 +
        (-p0.x + 3.0 * p1.x - 3.0 * p2.x + p3.x) * t3);
    const y = 0.5 * ((2.0 * p1.y) + (-p0.y + p2.y) * t +
        (2.0 * p0.y - 5.0 * p1.y + 4.0 * p2.y - p3.y) * t2 +
        (-p0.y + 3.0 * p1.y - 3.0 * p2.y + p3.y) * t3);
    return .{ .x = x, .y = y };
}

fn appendTrackSegments(gpa: std.mem.Allocator, out: *std.ArrayList(TrackSeg), spec: TrackSpec) !void {
    const pts = spec.pts;
    if (pts.len < 2) return;

    var poly: std.ArrayList(Vec2) = .empty;
    defer poly.deinit(gpa);

    const n = pts.len;
    const span_count = if (spec.closed) n else n - 1;
    for (0..span_count) |i| {
        const p0 = if (spec.closed) pts[(i + n - 1) % n] else (if (i == 0) pts[0].add(pts[0].sub(pts[1])) else pts[i - 1]);
        const p1 = pts[i];
        const p2 = pts[(i + 1) % n];
        const p3 = if (spec.closed) pts[(i + 2) % n] else (if (i + 2 >= n) pts[n - 1].add(pts[n - 1].sub(pts[n - 2])) else pts[i + 2]);

        const chord = p1.dist(p2);
        const steps: usize = @max(2, @as(usize, @intFromFloat(@ceil(chord / 1.15))));
        for (0..steps) |k| {
            const t = @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(steps));
            try poly.append(gpa, catmullRom(p0, p1, p2, p3, t));
        }
    }
    if (!spec.closed) try poly.append(gpa, pts[n - 1]);

    if (@abs(spec.parallel_off) > 1e-4) {
        const m = poly.items.len;
        var shifted = try gpa.alloc(Vec2, m);
        defer gpa.free(shifted);
        for (0..m) |i| {
            const prev = if (spec.closed) poly.items[(i + m - 1) % m] else poly.items[if (i > 0) i - 1 else 0];
            const next = if (spec.closed) poly.items[(i + 1) % m] else poly.items[if (i + 1 < m) i + 1 else m - 1];
            const tan = next.sub(prev).norm();
            const nrm = Vec2{ .x = -tan.y, .y = tan.x };
            const weave = @sin(@as(f32, @floatFromInt(i)) * 0.19 + @as(f32, @floatFromInt(spec.seed)) * 1.7) * 0.42;
            shifted[i] = poly.items[i].add(nrm.mul(spec.parallel_off + weave));
        }
        @memcpy(poly.items, shifted);
    }

    const m = poly.items.len;
    const seg_count = if (spec.closed) m else m - 1;
    var total_len: f32 = 0.0;
    for (0..seg_count) |i| {
        total_len += poly.items[i].dist(poly.items[(i + 1) % m]);
    }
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
        if (max_x < world_min or min_x > world_min + world_span or max_y < world_min or min_y > world_min + world_span) {
            s_acc += len;
            continue;
        }
        try out.append(gpa, .{
            .ax = a.x,
            .ay = a.y,
            .tx = dx / len,
            .ty = dy / len,
            .len = len,
            .inv_len = 1.0 / len,
            .s0 = s_acc,
            .total_len = total_len,
            .half_gauge = spec.half_gauge,
            .hw_inv2 = 1.0 / (hw * hw),
            .outer_off = outer_off,
            .berm_inv2 = 1.0 / (berm_sigma * berm_sigma),
            .r_max2 = r_max * r_max,
            .strength = spec.strength,
            .closed = spec.closed,
            .fade_phase = fade_phase,
            .noise_seed = 409 +% spec.seed *% 31,
            .x0 = simToTexelLo(min_x),
            .y0 = simToTexelLo(min_y),
            .x1 = simToTexelHi(max_x),
            .y1 = simToTexelHi(max_y),
        });
        s_acc += len;
    }
}

const track_west_nw_main = [_]Vec2{
    .{ .x = -54, .y = -16 },  .{ .x = -34, .y = -8 },    .{ .x = -17, .y = 6 },     .{ .x = -13.5, .y = 26 },
    .{ .x = -14.5, .y = 47 }, .{ .x = -14.5, .y = 64 },  .{ .x = -13.5, .y = 82 },  .{ .x = -9.5, .y = 98 },
    .{ .x = -4.0, .y = 112 }, .{ .x = -3.0, .y = 128 },  .{ .x = 2.5, .y = 142.0 }, .{ .x = 8.5, .y = 139.5 },
    .{ .x = 13.5, .y = 134.5 }, .{ .x = 19.0, .y = 129.0 }, .{ .x = 24.0, .y = 126.0 },
};
const track_west_bastion_pass = [_]Vec2{
    .{ .x = -13.5, .y = 22 }, .{ .x = -6.0, .y = 31 }, .{ .x = 1.6, .y = 41 }, .{ .x = 2.2, .y = 48 },
    .{ .x = 1.6, .y = 56 },   .{ .x = -4.5, .y = 66 }, .{ .x = -13.5, .y = 78 },
};
const track_south_bastion_pass = [_]Vec2{
    .{ .x = 76, .y = -14.0 }, .{ .x = 62, .y = -6.0 }, .{ .x = 54, .y = 1.6 }, .{ .x = 47, .y = 2.2 },
    .{ .x = 40, .y = 1.6 },   .{ .x = 30, .y = -6.0 }, .{ .x = 18, .y = -13.5 },
};
const track_nw_crater_outer = [_]Vec2{
    .{ .x = -16, .y = 92 },  .{ .x = -34, .y = 98 },    .{ .x = -51, .y = 112 },   .{ .x = -54, .y = 132 },
    .{ .x = -46, .y = 150 }, .{ .x = -26, .y = 156 },   .{ .x = -6, .y = 154 },    .{ .x = 4.0, .y = 145.0 },
    .{ .x = 13.5, .y = 134.5 }, .{ .x = 18.5, .y = 129.5 },
};
const track_west_plain_arc = [_]Vec2{
    .{ .x = -72, .y = 32 },   .{ .x = -48, .y = 35 },  .{ .x = -26, .y = 37 },  .{ .x = -16.5, .y = 46 },
    .{ .x = -16.5, .y = 66 }, .{ .x = -17.0, .y = 86 }, .{ .x = -36, .y = 95 }, .{ .x = -53, .y = 114 },
    .{ .x = -56, .y = 138 },  .{ .x = -40, .y = 160 }, .{ .x = -14, .y = 163 },
};
const track_west_spur = [_]Vec2{
    .{ .x = -72, .y = 34 }, .{ .x = -48, .y = 36 }, .{ .x = -26, .y = 37 }, .{ .x = -15.0, .y = 42 },
    .{ .x = -14.0, .y = 62 },
};
const track_north_patrol = [_]Vec2{
    .{ .x = -18, .y = 156 },  .{ .x = 8, .y = 156 },    .{ .x = 34, .y = 158.5 },  .{ .x = 66, .y = 159.0 },
    .{ .x = 101, .y = 162.0 }, .{ .x = 124, .y = 161.5 }, .{ .x = 148, .y = 160.5 }, .{ .x = 161, .y = 151.0 },
    .{ .x = 162, .y = 132.0 },
};
const track_ne_haul_out = [_]Vec2{
    .{ .x = 144, .y = 160 }, .{ .x = 166, .y = 158 }, .{ .x = 188, .y = 150 }, .{ .x = 214, .y = 168 },
};
const track_east_se_main = [_]Vec2{
    .{ .x = 124, .y = 24 },   .{ .x = 129.5, .y = 18.5 }, .{ .x = 134.5, .y = 13.5 }, .{ .x = 141.0, .y = 7.0 },
    .{ .x = 150, .y = 0 },    .{ .x = 158, .y = 8 },      .{ .x = 161, .y = 24 },     .{ .x = 160, .y = 44 },
    .{ .x = 162, .y = 66 },   .{ .x = 163, .y = 86 },     .{ .x = 163.5, .y = 102 },  .{ .x = 162.5, .y = 120 },
    .{ .x = 161.5, .y = 140 }, .{ .x = 161.5, .y = 154 },
};
const track_east_crater_weave = [_]Vec2{
    .{ .x = 150, .y = 0 },   .{ .x = 164, .y = -6 },  .{ .x = 184, .y = -4 },  .{ .x = 202, .y = 10 },
    .{ .x = 208, .y = 30 },  .{ .x = 198, .y = 44 },  .{ .x = 178, .y = 45 },  .{ .x = 164, .y = 52 },
};
const track_east_inner_bypass = [_]Vec2{
    .{ .x = 164, .y = 92 },  .{ .x = 178, .y = 93 },  .{ .x = 191, .y = 96 },  .{ .x = 204, .y = 112 },
    .{ .x = 206, .y = 132 }, .{ .x = 192, .y = 146 }, .{ .x = 168, .y = 154 },
};
const track_se_foreground = [_]Vec2{
    .{ .x = 125, .y = 23 }, .{ .x = 134.5, .y = 13.5 }, .{ .x = 146, .y = 2 }, .{ .x = 155, .y = -14 },
    .{ .x = 164, .y = -34 }, .{ .x = 178, .y = -58 },
};
const track_south_patrol = [_]Vec2{
    .{ .x = 146, .y = 2 },    .{ .x = 134, .y = -9.5 },  .{ .x = 112, .y = -13.5 }, .{ .x = 82, .y = -14.0 },
    .{ .x = 47, .y = -14.5 }, .{ .x = 24, .y = -13.5 },  .{ .x = 2, .y = -13.0 },   .{ .x = -12, .y = -4.0 },
    .{ .x = -13.5, .y = 16 },
};
const track_south_outer_loop = [_]Vec2{
    .{ .x = 156, .y = -18 }, .{ .x = 138, .y = -38 }, .{ .x = 116, .y = -52 }, .{ .x = 82, .y = -44 },
    .{ .x = 56, .y = -24 },  .{ .x = 30, .y = -49 },  .{ .x = 2, .y = -44 },   .{ .x = -22, .y = -22 },
    .{ .x = -46, .y = -4 },  .{ .x = -48, .y = 26 },
};

const track_blue_top_jg = [_]Vec2{
    .{ .x = 20, .y = 40 }, .{ .x = 29, .y = 52 }, .{ .x = 37, .y = 65 }, .{ .x = 43, .y = 73 },
    .{ .x = 38, .y = 80 }, .{ .x = 28, .y = 85 }, .{ .x = 20, .y = 88 }, .{ .x = 16, .y = 104 },
};
const track_blue_baron_trail = [_]Vec2{
    .{ .x = 37, .y = 65 }, .{ .x = 45, .y = 80 }, .{ .x = 44, .y = 96 }, .{ .x = 35, .y = 110 },
    .{ .x = 24, .y = 124 },
};
const track_blue_bot_jg = [_]Vec2{
    .{ .x = 40, .y = 20 }, .{ .x = 55, .y = 27 }, .{ .x = 70, .y = 32 }, .{ .x = 77, .y = 39 },
    .{ .x = 85, .y = 29 }, .{ .x = 97, .y = 22 }, .{ .x = 114, .y = 18 },
};
const track_blue_dragon_trail = [_]Vec2{
    .{ .x = 56, .y = 46 }, .{ .x = 69, .y = 53 }, .{ .x = 78, .y = 46 }, .{ .x = 89, .y = 45 },
    .{ .x = 97, .y = 38 }, .{ .x = 108, .y = 30 },
};
const track_red_bot_jg = [_]Vec2{
    .{ .x = 128, .y = 108 }, .{ .x = 119, .y = 96 }, .{ .x = 111, .y = 83 }, .{ .x = 105, .y = 75 },
    .{ .x = 110, .y = 68 },  .{ .x = 120, .y = 63 }, .{ .x = 128, .y = 60 }, .{ .x = 132, .y = 44 },
};
const track_red_dragon_trail = [_]Vec2{
    .{ .x = 111, .y = 83 }, .{ .x = 103, .y = 68 }, .{ .x = 104, .y = 52 }, .{ .x = 113, .y = 38 },
    .{ .x = 124, .y = 24 },
};
const track_red_top_jg = [_]Vec2{
    .{ .x = 108, .y = 128 }, .{ .x = 93, .y = 121 }, .{ .x = 78, .y = 116 }, .{ .x = 71, .y = 109 },
    .{ .x = 63, .y = 119 },  .{ .x = 51, .y = 126 }, .{ .x = 34, .y = 130 },
};
const track_red_baron_trail = [_]Vec2{
    .{ .x = 92, .y = 102 }, .{ .x = 79, .y = 95 }, .{ .x = 70, .y = 102 }, .{ .x = 59, .y = 103 },
    .{ .x = 51, .y = 110 }, .{ .x = 40, .y = 118 },
};

fn buildTrackList(gpa: std.mem.Allocator) ![]TrackSeg {
    var segs: std.ArrayList(TrackSeg) = .empty;
    errdefer segs.deinit(gpa);

    const specs = [_]TrackSpec{
        .{ .pts = &track_west_nw_main, .strength = 0.96, .seed = 11 },
        .{ .pts = &track_west_nw_main, .strength = 0.76, .parallel_off = 1.95, .seed = 12 },
        .{ .pts = &track_west_bastion_pass, .half_gauge = 0.48, .tire_w = 0.24, .strength = 0.76, .seed = 15 },
        .{ .pts = &track_south_bastion_pass, .half_gauge = 0.48, .tire_w = 0.24, .strength = 0.76, .seed = 16 },
        .{ .pts = &track_nw_crater_outer, .strength = 0.92, .seed = 21 },
        .{ .pts = &track_nw_crater_outer, .strength = 0.72, .parallel_off = 2.05, .seed = 22 },
        .{ .pts = &track_west_plain_arc, .strength = 0.86, .seed = 27 },
        .{ .pts = &track_west_plain_arc, .strength = 0.68, .parallel_off = 2.20, .seed = 28 },
        .{ .pts = &track_west_plain_arc, .strength = 0.54, .parallel_off = 4.40, .seed = 29 },
        .{ .pts = &track_west_spur, .strength = 0.82, .seed = 31 },
        .{ .pts = &track_west_spur, .strength = 0.60, .parallel_off = 2.10, .seed = 32 },
        .{ .pts = &track_north_patrol, .strength = 0.88, .seed = 41 },
        .{ .pts = &track_north_patrol, .strength = 0.68, .parallel_off = 2.15, .seed = 42 },
        .{ .pts = &track_ne_haul_out, .strength = 0.80, .seed = 47 },
        .{ .pts = &track_ne_haul_out, .strength = 0.58, .parallel_off = 2.15, .seed = 48 },
        .{ .pts = &track_east_se_main, .strength = 0.96, .seed = 51 },
        .{ .pts = &track_east_se_main, .strength = 0.76, .parallel_off = -2.05, .seed = 52 },
        .{ .pts = &track_east_crater_weave, .strength = 0.88, .seed = 61 },
        .{ .pts = &track_east_crater_weave, .strength = 0.68, .parallel_off = -2.15, .seed = 62 },
        .{ .pts = &track_east_inner_bypass, .strength = 0.82, .seed = 65 },
        .{ .pts = &track_east_inner_bypass, .strength = 0.60, .parallel_off = -2.10, .seed = 66 },
        .{ .pts = &track_se_foreground, .strength = 0.96, .seed = 71 },
        .{ .pts = &track_se_foreground, .strength = 0.76, .parallel_off = 2.05, .seed = 72 },
        .{ .pts = &track_se_foreground, .strength = 0.64, .parallel_off = -2.05, .seed = 73 },
        .{ .pts = &track_south_patrol, .strength = 0.88, .seed = 81 },
        .{ .pts = &track_south_patrol, .strength = 0.68, .parallel_off = 2.15, .seed = 82 },
        .{ .pts = &track_south_outer_loop, .strength = 0.82, .seed = 87 },
        .{ .pts = &track_south_outer_loop, .strength = 0.60, .parallel_off = 2.20, .seed = 88 },

        .{ .pts = &track_blue_top_jg, .half_gauge = 0.46, .tire_w = 0.22, .strength = 0.58, .seed = 101 },
        .{ .pts = &track_blue_baron_trail, .half_gauge = 0.46, .tire_w = 0.22, .strength = 0.52, .seed = 102 },
        .{ .pts = &track_blue_bot_jg, .half_gauge = 0.46, .tire_w = 0.22, .strength = 0.58, .seed = 103 },
        .{ .pts = &track_blue_dragon_trail, .half_gauge = 0.46, .tire_w = 0.22, .strength = 0.52, .seed = 104 },
        .{ .pts = &track_red_bot_jg, .half_gauge = 0.46, .tire_w = 0.22, .strength = 0.58, .seed = 105 },
        .{ .pts = &track_red_dragon_trail, .half_gauge = 0.46, .tire_w = 0.22, .strength = 0.52, .seed = 106 },
        .{ .pts = &track_red_top_jg, .half_gauge = 0.46, .tire_w = 0.22, .strength = 0.58, .seed = 107 },
        .{ .pts = &track_red_baron_trail, .half_gauge = 0.46, .tire_w = 0.22, .strength = 0.52, .seed = 108 },
    };

    for (specs) |sp| try appendTrackSegments(gpa, &segs, sp);
    return segs.toOwnedSlice(gpa);
}

const BakeCtx = struct {
    craters: []const Crater,
    tracks: []const TrackSeg,
    outer_wid: *const [1024]bool,
    norm_h: []f32,
    l0: []u8,
    l1: []u8,
    sun2_x: f32,
    sun2_y: f32,
    scratch: []f32,
    next_strip: *std.atomic.Value(usize),
};

const StripWorker = struct {
    ctx: *const BakeCtx,
    tid: usize,

    fn run(w: StripWorker) void {
        @setRuntimeSafety(false);
        const ctx = w.ctx;
        const img_w: usize = size;
        const strip_n = strip_rows * img_w;
        const base = ctx.scratch[w.tid * 6 * strip_n ..];
        const s_disp = base[0..strip_n];
        const s_alb = base[strip_n .. 2 * strip_n];
        const s_track = base[2 * strip_n .. 3 * strip_n];
        const s_ao = base[3 * strip_n .. 4 * strip_n];
        const s_ejecta = base[4 * strip_n .. 5 * strip_n];
        const s_cbowl = base[5 * strip_n .. 6 * strip_n];

        while (true) {
            const st = ctx.next_strip.fetchAdd(1, .monotonic);
            if (st >= strip_count) return;
            const row_lo = st * strip_rows;
            const row_hi = row_lo + strip_rows;

            for (row_lo..row_hi) |iy| {
                const py = world_min + (@as(f32, @floatFromInt(iy)) + 0.5) * texel_m;
                const ly = iy - row_lo;
                const row_s = ly * img_w;
                const row_g = iy * img_w;
                const oy = @max(0.0, @max(-py, py - T.size));
                const oy2 = oy * oy;

                for (0..img_w) |ix| {
                    const px = world_min + (@as(f32, @floatFromInt(ix)) + 0.5) * texel_m;
                    const ox = @max(0.0, @max(-px, px - T.size));
                    const out_d = @sqrt(ox * ox + oy2);
                    const disp_mask = smooth(3.5, 10.0, out_d);
                    const outer_rock = smooth(1.5, 7.5, out_d);

                    const n_dune = valNoise(px * 0.025, py * 0.025, 17) - 0.5;
                    const n_meso = valNoise(px * 0.22, py * 0.22, 89) - 0.5;
                    const n_grit = valNoise(px * 0.95, py * 0.95, 151) - 0.5;
                    const n_fine = valNoise(px * 2.15, py * 2.15, 233) - 0.5;

                    var dune_h: f32 = 0.0;
                    var rocky_h: f32 = n_meso * 0.14 + n_grit * 0.044 + n_fine * 0.022;
                    var alb = 1.0 + n_dune * 0.10 + n_meso * 0.10 + n_grit * 0.075 + n_fine * 0.04;
                    var ao: f32 = 1.0;
                    var ejecta = 0.14 + n_meso * 0.14 + n_grit * 0.22 + @max(0.0, n_fine) * 0.24;

                    if (outer_rock > 0.001) {
                        const r_scarp = ridgedNoise(px * 0.068 + 5.1, py * 0.068 - 2.7, 43) - 0.42;
                        const w_x = px * 0.155 + n_dune * 1.4;
                        const w_y = py * 0.155 - n_dune * 1.2;
                        const n_humm = (valNoise(w_x, w_y, 67) - 0.5) * 0.65 + (ridgedNoise(w_x * 1.15 + 3.3, w_y * 1.15 - 1.9, 113) - 0.40) * 0.65;
                        const n_crag = valNoise(px * 0.36 - 4.2, py * 0.36 + 8.7, 197) - 0.5;

                        dune_h = (n_dune * 1.18 + r_scarp * 0.72 + n_humm * 0.28) * disp_mask;
                        const outer_meso = n_humm * 0.44 + n_crag * 0.24 + n_grit * 0.095 + n_fine * 0.044;
                        rocky_h = dune_h + mix(rocky_h, outer_meso, outer_rock);
                        alb += outer_rock * (r_scarp * 0.14 + n_humm * 0.12 + n_crag * 0.075);
                        ao *= 1.0 - outer_rock * smooth(-0.06, -0.44, n_humm) * 0.15;
                        ejecta += outer_rock * (@max(0.0, r_scarp) * 0.26 + @max(0.0, n_humm) * 0.20 + @max(0.0, n_crag) * 0.14);
                    }

                    const li = row_s + ix;
                    s_disp[li] = dune_h;
                    ctx.norm_h[row_g + ix] = rocky_h;
                    s_alb[li] = alb;
                    s_track[li] = 0.0;
                    s_ao[li] = ao;
                    s_ejecta[li] = std.math.clamp(ejecta, 0.0, 1.0);
                    s_cbowl[li] = 0.0;
                }
            }

            for (ctx.craters) |cr| {
                if (cr.y1 < row_lo or cr.y0 >= row_hi) continue;
                const y_lo = @max(cr.y0, row_lo);
                const y_hi = @min(cr.y1 + 1, row_hi);
                const d_k = std.math.clamp(cr.depth / 2.2, 0.20, 1.12);
                const size_sc = @min(cr.r / 9.5, 1.35);
                const has_rock = (cr.r >= 3.0);

                for (y_lo..y_hi) |iy| {
                    const py = world_min + (@as(f32, @floatFromInt(iy)) + 0.5) * texel_m;
                    const dy = py - cr.y;
                    const dy2 = dy * dy;
                    if (dy2 >= cr.ext_r2) continue;
                    const ly = iy - row_lo;
                    const row_s = ly * img_w;
                    const row_g = iy * img_w;

                    for (cr.x0..cr.x1 + 1) |ix| {
                        const px = world_min + (@as(f32, @floatFromInt(ix)) + 0.5) * texel_m;
                        const dx = px - cr.x;
                        const dist2 = dx * dx + dy2;
                        if (dist2 >= cr.ext_r2) continue;

                        const dist = @sqrt(dist2);
                        const inv_d = if (dist > 1e-4) 1.0 / dist else 0.0;
                        const ux = dx * inv_d;
                        const uy = dy * inv_d;

                        const c2 = 2.0 * ux * ux - 1.0;
                        const s2 = 2.0 * uy * ux;
                        const c3 = 4.0 * ux * ux * ux - 3.0 * ux;
                        const s3 = 3.0 * uy - 4.0 * uy * uy * uy;
                        const c4 = 2.0 * c2 * c2 - 1.0;
                        const s4 = 2.0 * s2 * c2;
                        const c5 = c2 * c3 - s2 * s3;
                        const s5 = s2 * c3 + c2 * s3;
                        const c7 = c3 * c4 - s3 * s4;
                        const s7 = s3 * c4 + c3 * s4;

                        var cr_lo: f32 = 0.5;
                        var cr_hi: f32 = 0.5;
                        if (has_rock) {
                            cr_lo = valNoise(px * cr.noise_freq_lo, py * cr.noise_freq_lo, cr.seed);
                            cr_hi = valNoise(px * cr.noise_freq_hi, py * cr.noise_freq_hi, cr.seed +% 71);
                        }
                        const warp = 1.0 +
                            0.068 * (cr.p2a * c2 + cr.p2b * s2) +
                            0.052 * (cr.p3a * c3 + cr.p3b * s3) +
                            0.036 * (cr.p5a * c5 + cr.p5b * s5) +
                            0.024 * (cr.p7a * c7 + cr.p7b * s7) +
                            (cr_lo - 0.5) * 0.145 + (cr_hi - 0.5) * 0.072;
                        const rw = (dist * cr.inv_r) / warp;
                        if (rw >= 2.25) continue;

                        var mask: f32 = 1.0;
                        if (cr.outer_only) {
                            const out_cr = outsideArenaDist(px, py);
                            if (out_cr < 6.0) {
                                mask = smooth(1.0, 6.0, out_cr);
                                if (mask <= 0.002) continue;
                            }
                        } else {
                            const vp = Vec2{ .x = px, .y = py };
                            mask = (1.0 - smooth(0.05, 0.16, T.pave(vp))) *
                                (1.0 - smooth(0.10, 0.26, T.laneAt(vp))) *
                                smooth(0.85, 1.85, T.water(vp)) *
                                smooth(0.05, 0.55, T.wall(vp));
                            if (mask <= 0.002) continue;
                        }

                        const dr = rw - 1.0;
                        const w_inv = if (dr < 0.0) cr.w_in_inv else cr.w_out_inv;
                        const q = dr * w_inv;
                        const rim_norm = @exp(-q * q);
                        const env = smooth(2.05, 1.48, rw);
                        const rim_rough = 1.0 + (cr_lo - 0.5) * 0.28 + (cr_hi - 0.5) * 0.18;
                        const rim = cr.rim_h * rim_norm * env * rim_rough;

                        var bowl: f32 = 0.0;
                        var in_bowl: f32 = 0.0;
                        if (rw < 1.0) {
                            const u_bowl = 1.0 - rw * rw;
                            const bowl_simple = 0.72 * u_bowl + 0.28 * u_bowl * u_bowl;
                            var bowl_frac = bowl_simple;
                            if (cr.hero_t > 0.001) {
                                const floor_dish = if (rw < 0.55) 0.08 * (1.0 - (rw * rw) * (1.0 / (0.55 * 0.55))) else 0.0;
                                var wall_depth: f32 = undefined;
                                if (cr.r >= 18.0) {
                                    const b1 = 0.62 + (cr_lo - 0.5) * 0.075 + 0.020 * (cr.p3a * c3 + cr.p3b * s3);
                                    const b2 = 0.82 + (cr_lo - 0.5) * 0.055 + 0.016 * (cr.p5a * c5 + cr.p5b * s5);
                                    const t1 = smooth(0.42, b1, rw) * 0.30;
                                    const t2 = smooth(b1 + 0.040, b2, rw) * 0.36;
                                    const t3 = smooth(b2 + 0.035, 0.99, rw) * 0.34;
                                    wall_depth = 1.0 - (t1 + t2 + t3);
                                } else {
                                    const bench_r = 0.71 + (cr_lo - 0.5) * 0.085 + 0.024 * (cr.p3a * c3 + cr.p3b * s3);
                                    const t_low = smooth(0.44, bench_r, rw) * 0.40;
                                    const t_high = smooth(bench_r + 0.045, 0.99, rw) * 0.60;
                                    wall_depth = 1.0 - (t_low + t_high);
                                }
                                const bowl_hero = wall_depth * 0.92 + floor_dish;
                                bowl_frac = mix(bowl_simple, bowl_hero, cr.hero_t);
                            }
                            bowl = cr.depth * bowl_frac;
                            in_bowl = smooth(1.0, 0.48, rw);
                        }
                        const h_macro = (rim - bowl) * mask;

                        var h_meso: f32 = 0.0;
                        var rubble_mottle: f32 = 0.0;
                        var blk_h: f32 = 0.0;
                        if (has_rock and rw < 1.72) {
                            const cr_fine = valNoise(px * 1.15, py * 1.15, cr.seed +% 193) - 0.5;
                            const wall_band = smooth(0.44, 0.66, rw) * smooth(1.02, 0.86, rw);
                            const scree = (c7 * cr.p7a + s7 * cr.p7b + 0.65 * (c5 * cr.p5b - s5 * cr.p5a)) * 0.105 * wall_band * size_sc;
                            const wall_crag = ((cr_hi - 0.5) * 0.30 + cr_fine * 0.15) * wall_band * size_sc;
                            const rim_crag = ((cr_hi - 0.5) * 0.36 + (cr_lo - 0.5) * 0.22 + cr_fine * 0.14) * rim_norm * cr.sharp * size_sc;
                            const floor_band = smooth(0.62, 0.36, rw) * cr.hero_t;
                            const floor_rubble = ((cr_hi - 0.5) * 0.36 + cr_fine * 0.24) * floor_band * size_sc;
                            if (cr.hero_t > 0.25 and rw > 0.86) {
                                const blk_n = ridgedNoise(px * 0.58 + cr.p2a * 3.1, py * 0.58 + cr.p2b * 3.1, cr.seed +% 311);
                                const blk_env = smooth(0.86, 1.02, rw) * smooth(1.72, 1.08, rw) * cr.hero_t;
                                blk_h = smooth(0.46, 0.92, blk_n) * blk_env;
                            }
                            h_meso = (scree + wall_crag + rim_crag + floor_rubble + blk_h * 0.26 * size_sc) * mask;
                            rubble_mottle = ((cr_hi - 0.5) * 0.19 + cr_fine * 0.15) * (floor_band + wall_band * 0.7) * mask;
                        }

                        const li = row_s + ix;
                        const gi = row_g + ix;
                        if (cr.r >= 3.6 and rw < 0.98) {
                            s_cbowl[li] = @max(s_cbowl[li], smooth(0.98, 0.76, rw) * mask);
                        }
                        if (cr.outer_only) {
                            const suppress = 1.0 - 0.68 * in_bowl * mask;
                            s_disp[li] = s_disp[li] * suppress + h_macro;
                            ctx.norm_h[gi] = ctx.norm_h[gi] * suppress + h_macro + h_meso;
                        } else {
                            ctx.norm_h[gi] += h_macro + h_meso;
                        }

                        var ray_v: f32 = 0.0;
                        if (cr.rays > 0.02 and rw > 0.88) {
                            const ray_ang = @max(0.0, 0.46 * (cr.p3a * c3 + cr.p3b * s3) +
                                0.36 * (cr.p5a * c5 + cr.p5b * s5) +
                                0.42 * (cr.p7a * c7 + cr.p7b * s7));
                            ray_v = ray_ang * smooth(0.88, 1.06, rw) * smooth(2.22, 1.12, rw) * cr.rays * (0.75 + 0.5 * cr_hi);
                        }
                        const floor_dark = smooth(0.56, 0.08, rw) * 0.075 * d_k;
                        const rim_crest = rim_norm * rim_norm;
                        const rim_bright = (rim_norm * (0.18 + 0.16 * cr.sharp) * (0.70 + 0.60 * cr_hi) + rim_crest * 0.11 * cr.hero_t + ray_v * 0.19 + blk_h * 0.08) * mask;
                        s_alb[li] += rim_bright - floor_dark * mask + rubble_mottle;

                        const ej_add = (rim_norm * (0.58 + 0.40 * cr.sharp) + rim_crest * 0.24 * cr.hero_t + ray_v * 0.60 + blk_h * 0.30 + @max(0.0, rubble_mottle) * 1.4) * mask;
                        s_ejecta[li] = std.math.clamp(@max(s_ejecta[li], s_ejecta[li] * 0.42 + ej_add), 0.0, 1.0);

                        const sun_dot = ux * ctx.sun2_x + uy * ctx.sun2_y;
                        var crater_ao: f32 = 1.0;
                        if (rw < 1.03) {
                            const upper_cliff = smooth(-0.14, 0.58, sun_dot) * smooth(1.01, 0.84, rw) * smooth(0.46, 0.74, rw);
                            const floor_sh = smooth(0.02, 0.66, sun_dot) * smooth(0.76, 0.20, rw);
                            const rubble_ao = @max(0.0, -rubble_mottle) * 0.9;
                            crater_ao = 1.0 - (d_k * (0.12 * in_bowl + 0.58 * upper_cliff + 0.24 * floor_sh) * mask + rubble_ao);
                        } else if (cr.outer_only and rw < 1.62 and sun_dot < -0.14) {
                            const outer_sh = smooth(-0.14, -0.78, sun_dot) * smooth(1.00, 1.12, rw) * smooth(1.60, 1.16, rw);
                            crater_ao = 1.0 - d_k * 0.24 * outer_sh * mask;
                        }
                        s_ao[li] = @min(s_ao[li], std.math.clamp(crater_ao, 0.20, 1.0));
                    }
                }
            }

            for (ctx.tracks) |seg| {
                if (seg.y1 < row_lo or seg.y0 >= row_hi) continue;
                const y_lo = @max(seg.y0, row_lo);
                const y_hi = @min(seg.y1 + 1, row_hi);

                for (y_lo..y_hi) |iy| {
                    const py = world_min + (@as(f32, @floatFromInt(iy)) + 0.5) * texel_m;
                    const ly = iy - row_lo;
                    const row_s = ly * img_w;
                    const dya = py - seg.ay;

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
                        const rut_v = -rut * dust_var;

                        const d_out = d_perp - seg.outer_off;
                        const berm_v = 0.42 * @exp(-(d_out * d_out) * seg.berm_inv2) * (0.84 + 0.16 * dust_var);

                        var fade = 0.84 + 0.16 * @sin(s_arc * 0.13 + seg.fade_phase);
                        if (!seg.closed) {
                            fade *= smooth(0.0, 3.2, s_arc) * smooth(seg.total_len, seg.total_len - 3.2, s_arc);
                        }
                        const prof = (rut_v + berm_v * (1.0 - 0.88 * rut)) * fade * seg.strength;

                        const li = row_s + ix;
                        const cur = s_track[li];
                        if (prof < 0.0) {
                            if (prof < cur) s_track[li] = prof;
                        } else if (cur >= 0.0 and prof > cur) {
                            s_track[li] = prof;
                        }
                    }
                }
            }

            for (row_lo..row_hi) |iy| {
                const py = world_min + (@as(f32, @floatFromInt(iy)) + 0.5) * texel_m;
                const ly = iy - row_lo;
                const row_s = ly * img_w;
                const row_g = iy * img_w;
                const oy = @max(0.0, @max(-py, py - T.size));
                const oy2 = oy * oy;
                const near_arena_y = (py >= -18.0 and py <= T.size + 18.0);

                for (0..img_w) |ix| {
                    const px = world_min + (@as(f32, @floatFromInt(ix)) + 0.5) * texel_m;
                    const ox = @max(0.0, @max(-px, px - T.size));
                    const out_d = @sqrt(ox * ox + oy2);
                    var disp_mask = smooth(3.5, 10.0, out_d);

                    const li = row_s + ix;
                    const gi = row_g + ix;

                    var ao = s_ao[li];
                    var alb = s_alb[li];
                    var ejecta = s_ejecta[li];
                    var track = s_track[li];
                    var wet: f32 = 0.0;
                    const near_arena = near_arena_y and px >= -18.0 and px <= T.size + 18.0;

                    if (near_arena) {
                        const vp = Vec2{ .x = px, .y = py };
                        for (bastions) |b| {
                            const bd = vp.dist(b);
                            if (bd < 9.2) disp_mask *= smooth(4.6, 8.8, bd);
                        }
                    }

                    const disp_val = s_disp[li] * disp_mask;

                    track *= (1.0 - s_cbowl[li] * 0.97);
                    if (disp_val < -0.75) {
                        track *= smooth(-1.60, -0.75, disp_val);
                    }

                    if (near_arena) {
                        const vp = Vec2{ .x = px, .y = py };
                        const in_map = (px >= 0.0 and px < T.size and py >= 0.0 and py < T.size);
                        const d_wall = T.wall(vp);
                        const d_water = T.water(vp);
                        const pave_v = if (in_map) T.pave(vp) else 0.0;
                        const wid = if (in_map) T.wallIdAt(vp) else 0;
                        const is_outer = (!in_map) or (wid > 0 and wid < ctx.outer_wid.len and ctx.outer_wid[wid]);

                        if (d_water < 3.75) {
                            const wobble = (valNoise(px * 0.45, py * 0.45, 313) - 0.5) * 0.44;
                            wet = 1.0 - smooth(0.15, 3.35, d_water + wobble * smooth(0.15, 0.85, d_water));
                        }

                        const d_bfnt = vp.dist(blue_fnt);
                        const d_rfnt = vp.dist(red_fnt);
                        var track_wall_ok: f32 = 1.0;

                        if (in_map and !is_outer) {
                            if (d_wall >= -0.35) {
                                const w_ao = 0.42 + 0.36 * smooth(-0.15, 0.72, d_wall) + 0.22 * smooth(0.25, 2.55, d_wall);
                                ao = @min(ao, w_ao);
                                if (d_wall < 1.75 and pave_v < 0.45) {
                                    const drift = smooth(1.65, 0.05, d_wall) * smooth(-0.20, 0.08, d_wall) * (1.0 - smooth(0.15, 0.45, pave_v));
                                    ctx.norm_h[gi] += drift * 0.14;
                                    alb += drift * 0.06;
                                    ejecta = std.math.clamp(ejecta + drift * 0.22, 0.0, 1.0);
                                }
                            } else {
                                ao = @min(ao, 0.38);
                            }
                            track_wall_ok = smooth(0.15, 0.55, d_wall);
                        } else {
                            const d_out_face = (-d_wall) - outer_wall_thick;
                            if (d_bfnt > 9.4 and d_rfnt > 10.4) {
                                if (d_out_face >= -0.35 and d_out_face < 4.2) {
                                    const out_ao = 0.40 + 0.36 * smooth(-0.20, 0.95, d_out_face) + 0.24 * smooth(0.40, 3.75, d_out_face);
                                    ao = @min(ao, out_ao);
                                    if (d_out_face > -0.22 and d_out_face < 4.0) {
                                        const wind_n = valNoise(px * 0.14, py * 0.14, 347);
                                        const drift_reach = 2.85 + wind_n * 1.15;
                                        const drift_o = smooth(drift_reach, 0.05, d_out_face) * smooth(-0.22, 0.12, d_out_face) * (0.72 + 0.45 * wind_n);
                                        ctx.norm_h[gi] += drift_o * 0.23;
                                        alb += drift_o * 0.065;
                                        ejecta = std.math.clamp(ejecta + drift_o * 0.34, 0.0, 1.0);
                                    }
                                } else if (d_out_face < -0.35) {
                                    ao = @min(ao, 0.38);
                                }
                            }
                            track_wall_ok = smooth(0.25, 0.80, d_out_face);
                        }

                        const lane_v = if (in_map) T.laneAt(vp) else 0.0;
                        const lane_keep = 1.0 - smooth(0.32, 0.72, lane_v) * 0.85;
                        for (breaches) |br| {
                            const shift: f32 = if (br.major) 0.8 else 2.0;
                            const cx = br.x + br.ox * shift;
                            const cy = br.y + br.oy * shift;
                            const dx_b = px - cx;
                            const dy_b = py - cy;
                            if (@abs(dx_b) < br.r + 1.6 and @abs(dy_b) < br.r + 1.6) {
                                const d_along = dx_b * (-br.oy) + dy_b * br.ox;
                                const d_out = dx_b * br.ox + dy_b * br.oy;
                                const ra = d_along / br.r;
                                const ro = d_out / (br.r * 0.78);
                                const rn = @sqrt(ra * ra + ro * ro);
                                if (rn < 1.25) {
                                    const rub_n = valNoise(px * 0.78, py * 0.78, 577);
                                    const rub_hi = valNoise(px * 2.10, py * 2.10, 619);
                                    const out_bias = if (br.major)
                                        smooth(-4.2, -0.6, (px - br.x) * br.ox + (py - br.y) * br.oy) * lane_keep
                                    else
                                        smooth(-2.4, 0.8, (px - br.x) * br.ox + (py - br.y) * br.oy) * lane_keep;
                                    const w_br = smooth(1.06, 0.14, rn + (rub_n - 0.5) * 0.28) * out_bias * br.strength;
                                    if (w_br > 0.002) {
                                        ao = @min(ao, 1.0 - w_br * (0.38 + 0.16 * (1.0 - rub_hi)));
                                        alb -= w_br * (0.09 + 0.05 * (1.0 - rub_n));
                                        const dip = if (br.major) -0.095 * smooth(0.88, 0.18, rn) * out_bias * br.strength else 0.0;
                                        ctx.norm_h[gi] += dip + w_br * (rub_hi - 0.38) * 0.20;
                                        ejecta = std.math.clamp(ejecta + w_br * 0.34, 0.0, 1.0);
                                        track_wall_ok *= 1.0 - smooth(0.55, 0.12, rn) * out_bias * 0.85;
                                    }
                                }
                            }
                        }

                        for (overpasses) |op| {
                            const dx_o = px - op.x;
                            const dy_o = py - op.y;
                            if (@abs(dx_o) < 7.5 and @abs(dy_o) < 7.5) {
                                const along_deck = @abs(dx_o + dy_o) * 0.70710678;
                                const thru_portal = @abs(-dx_o + dy_o) * 0.70710678;
                                const portal_open = smooth(4.8, 3.6, along_deck) * smooth(6.4, 4.4, thru_portal);
                                track_wall_ok = @max(track_wall_ok, portal_open);
                            }
                        }

                        for (bastions) |b| {
                            const db = vp.dist(b) - 4.60;
                            if (db < 3.6) {
                                const b_ao = 0.40 + 0.38 * smooth(-0.30, 0.95, db) + 0.22 * smooth(0.40, 3.40, db);
                                ao = @min(ao, b_ao);
                                if (db > -0.25 and db < 2.5) {
                                    const b_drift = smooth(2.45, 0.05, db) * smooth(-0.25, 0.12, db);
                                    ctx.norm_h[gi] += b_drift * 0.17;
                                    alb += b_drift * 0.05;
                                    ejecta = std.math.clamp(ejecta + b_drift * 0.24, 0.0, 1.0);
                                }
                                track_wall_ok *= smooth(0.25, 1.05, db);
                            }
                        }
                        if (d_bfnt > 7.1 and d_bfnt < 11.2) {
                            const db = d_bfnt - 7.65;
                            ao = @min(ao, 0.44 + 0.36 * smooth(-0.25, 1.00, db) + 0.20 * smooth(0.40, 3.20, db));
                            track_wall_ok *= smooth(0.20, 0.90, db);
                        } else if (d_bfnt <= 7.1) {
                            track_wall_ok = 0.0;
                        }
                        if (d_rfnt > 8.1 and d_rfnt < 12.6) {
                            const dr = d_rfnt - 8.65;
                            ao = @min(ao, 0.42 + 0.38 * smooth(-0.25, 1.10, dr) + 0.20 * smooth(0.45, 3.50, dr));
                            track_wall_ok *= smooth(0.20, 0.90, dr);
                        } else if (d_rfnt <= 8.1) {
                            track_wall_ok = 0.0;
                        }

                        const track_water_ok = smooth(0.22, 0.72, d_water);
                        const track_pave_ok = 1.0 - smooth(0.18, 0.38, pave_v);
                        track *= track_wall_ok * track_water_ok * track_pave_ok;

                        const flat_base = smooth(0.16, 0.56, pave_v);
                        const dry_bed = smooth(-0.35, 0.45, d_water);
                        const regolith_keep = (1.0 - flat_base) * dry_bed;
                        ctx.norm_h[gi] *= regolith_keep;
                        alb = mix(1.0, alb, 0.15 + 0.85 * regolith_keep);
                        ejecta *= regolith_keep;
                    }

                    if (@abs(track) > 0.002) {
                        ctx.norm_h[gi] += track * 0.13;
                        ao *= 1.0 + @min(track, 0.0) * 0.34;
                        alb += track * 0.085;
                        ejecta = std.math.clamp(ejecta + @max(track, 0.0) * 0.26, 0.0, 1.0);
                    }

                    const o = gi * 4;
                    ctx.l0[o + 0] = u8f((alb - 0.60) * (1.0 / 0.80));
                    ctx.l0[o + 1] = u8f(track * 0.5 + 0.5);
                    ctx.l0[o + 2] = u8f(ao);
                    ctx.l0[o + 3] = u8f(wet);
                    ctx.l1[o + 2] = u8f((disp_val + 4.0) * (1.0 / 8.0));
                    ctx.l1[o + 3] = u8f(ejecta);
                }
            }
        }
    }
};

const SobelCtx = struct {
    norm_h: []const f32,
    l1: []u8,
    next_strip: *std.atomic.Value(usize),
};

const SobelWorker = struct {
    ctx: *const SobelCtx,

    fn run(w: SobelWorker) void {
        @setRuntimeSafety(false);
        const ctx = w.ctx;
        const img_w: usize = size;
        const nh = ctx.norm_h;
        const l1 = ctx.l1;
        const inv_8_dx: f32 = 1.0 / (8.0 * texel_m);

        while (true) {
            const st = ctx.next_strip.fetchAdd(1, .monotonic);
            if (st >= strip_count) return;
            const row_lo = st * strip_rows;
            const row_hi = row_lo + strip_rows;

            for (row_lo..row_hi) |y| {
                const ym = if (y > 0) y - 1 else 0;
                const yp = if (y + 1 < img_w) y + 1 else img_w - 1;
                const rm = ym * img_w;
                const rc = y * img_w;
                const rp = yp * img_w;

                for (0..img_w) |x| {
                    const xm = if (x > 0) x - 1 else 0;
                    const xp = if (x + 1 < img_w) x + 1 else img_w - 1;

                    const tl = nh[rm + xm];
                    const tc = nh[rm + x];
                    const tr = nh[rm + xp];
                    const ml = nh[rc + xm];
                    const mr = nh[rc + xp];
                    const bl = nh[rp + xm];
                    const bc = nh[rp + x];
                    const br = nh[rp + xp];

                    const dh_dx = ((tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)) * inv_8_dx;
                    const dh_dy = ((bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)) * inv_8_dx;
                    const inv = 1.0 / @sqrt(dh_dx * dh_dx + dh_dy * dh_dy + 1.0);
                    const nx = -dh_dx * inv;
                    const ny = -dh_dy * inv;

                    const o = (rc + x) * 4;
                    l1[o + 0] = u8f(nx * 0.5 + 0.5);
                    l1[o + 1] = u8f(ny * 0.5 + 0.5);
                }
            }
        }
    }
};

const MipCtx = struct {
    src0: []const u8,
    dst0: []u8,
    src1: []const u8,
    dst1: []u8,
    ps: usize,
    cs: usize,
    next_row: *std.atomic.Value(usize),
};

fn downsampleRows(ctx: *const MipCtx, y0: usize, y1: usize) void {
    @setRuntimeSafety(false);
    const ps = ctx.ps;
    const cs = ctx.cs;
    const s0 = ctx.src0;
    const d0 = ctx.dst0;
    const s1 = ctx.src1;
    const d1 = ctx.dst1;

    for (y0..y1) |y| {
        const py0 = (y * 2) * ps;
        const py1 = (y * 2 + 1) * ps;
        const dy = y * cs;
        for (0..cs) |x| {
            const p00 = (py0 + x * 2) * 4;
            const p10 = p00 + 4;
            const p01 = (py1 + x * 2) * 4;
            const p11 = p01 + 4;
            const d = (dy + x) * 4;

            for (0..4) |ch| {
                d0[d + ch] = @intCast((@as(u32, s0[p00 + ch]) + s0[p10 + ch] + s0[p01 + ch] + s0[p11 + ch] + 2) >> 2);
            }

            var sx: f32 = 0.0;
            var sy: f32 = 0.0;
            var sz: f32 = 0.0;
            for ([4]usize{ p00, p10, p01, p11 }) |p| {
                const nx = @as(f32, @floatFromInt(s1[p + 0])) * (2.0 / 255.0) - 1.0;
                const ny = @as(f32, @floatFromInt(s1[p + 1])) * (2.0 / 255.0) - 1.0;
                const nz = @sqrt(@max(1.0 - nx * nx - ny * ny, 0.01));
                sx += nx;
                sy += ny;
                sz += nz;
            }
            const inv = 1.0 / @sqrt(sx * sx + sy * sy + sz * sz + 1e-8);
            d1[d + 0] = u8f(sx * inv * 0.5 + 0.5);
            d1[d + 1] = u8f(sy * inv * 0.5 + 0.5);
            d1[d + 2] = @intCast((@as(u32, s1[p00 + 2]) + s1[p10 + 2] + s1[p01 + 2] + s1[p11 + 2] + 2) >> 2);
            d1[d + 3] = @intCast((@as(u32, s1[p00 + 3]) + s1[p10 + 3] + s1[p01 + 3] + s1[p11 + 3] + 2) >> 2);
        }
    }
}

const MipWorker = struct {
    ctx: *const MipCtx,

    fn run(w: MipWorker) void {
        const ctx = w.ctx;
        while (true) {
            const y0 = ctx.next_row.fetchAdd(32, .monotonic);
            if (y0 >= ctx.cs) return;
            downsampleRows(ctx, y0, @min(y0 + 32, ctx.cs));
        }
    }
};

fn mipOffsets(offsets: *[mips]usize) usize {
    var total: usize = 0;
    for (0..mips) |m| {
        offsets[m] = total;
        const s = size >> @intCast(m);
        total += @as(usize, s) * @as(usize, s) * layers * 4;
    }
    return total;
}

pub fn build(gpa: std.mem.Allocator) !Atlas {
    T.ensure();

    var outer_wid: [1024]bool = @splat(false);
    const edge_step: f32 = T.size / 592.0;
    for (0..592) |i| {
        const t = (@as(f32, @floatFromInt(i)) + 0.5) * edge_step;
        for ([4]Vec2{
            .{ .x = 0.125, .y = t },
            .{ .x = T.size - 0.125, .y = t },
            .{ .x = t, .y = 0.125 },
            .{ .x = t, .y = T.size - 0.125 },
        }) |bp| {
            const wid = T.wallIdAt(bp);
            if (wid > 0 and wid < outer_wid.len) outer_wid[wid] = true;
        }
    }

    const craters = try buildCraterList(gpa);
    defer gpa.free(craters);
    const tracks = try buildTrackList(gpa);
    defer gpa.free(tracks);

    var offsets: [mips]usize = undefined;
    const total = mipOffsets(&offsets);
    const data = try gpa.alloc(u8, total);
    errdefer gpa.free(data);

    const img_w: usize = size;
    const norm_h = try gpa.alloc(f32, img_w * img_w);
    defer gpa.free(norm_h);

    const cpu_n = std.Thread.getCpuCount() catch 4;
    const nt: usize = @max(1, @min(cpu_n, max_threads));
    const strip_n = strip_rows * img_w;
    const scratch = try gpa.alloc(f32, nt * 6 * strip_n);
    defer gpa.free(scratch);

    const layer_bytes = img_w * img_w * 4;
    const l0 = data[0..layer_bytes];
    const l1 = data[layer_bytes .. 2 * layer_bytes];

    const sx_raw = style.sun_dir[0];
    const sy_raw = -style.sun_dir[2];
    const s_inv = 1.0 / @sqrt(sx_raw * sx_raw + sy_raw * sy_raw + 1e-8);

    var next_strip = std.atomic.Value(usize).init(0);
    const bctx: BakeCtx = .{
        .craters = craters,
        .tracks = tracks,
        .outer_wid = &outer_wid,
        .norm_h = norm_h,
        .l0 = l0,
        .l1 = l1,
        .sun2_x = sx_raw * s_inv,
        .sun2_y = sy_raw * s_inv,
        .scratch = scratch,
        .next_strip = &next_strip,
    };
    {
        var threads: [max_threads]?std.Thread = @splat(null);
        for (1..nt) |ti| {
            threads[ti] = std.Thread.spawn(.{}, StripWorker.run, .{StripWorker{ .ctx = &bctx, .tid = ti }}) catch null;
        }
        StripWorker.run(.{ .ctx = &bctx, .tid = 0 });
        for (threads[1..nt]) |h| if (h) |th| th.join();
    }

    var next_sobel = std.atomic.Value(usize).init(0);
    const sctx: SobelCtx = .{
        .norm_h = norm_h,
        .l1 = l1,
        .next_strip = &next_sobel,
    };
    {
        var threads: [max_threads]?std.Thread = @splat(null);
        for (1..nt) |ti| {
            threads[ti] = std.Thread.spawn(.{}, SobelWorker.run, .{SobelWorker{ .ctx = &sctx }}) catch null;
        }
        SobelWorker.run(.{ .ctx = &sctx });
        for (threads[1..nt]) |h| if (h) |th| th.join();
    }

    for (1..mips) |m| {
        const ps: usize = size >> @intCast(m - 1);
        const cs: usize = size >> @intCast(m);
        const p_stride = ps * ps * 4;
        const c_stride = cs * cs * 4;
        var next_row = std.atomic.Value(usize).init(0);
        const mctx: MipCtx = .{
            .src0 = data[offsets[m - 1] ..][0..p_stride],
            .dst0 = data[offsets[m] ..][0..c_stride],
            .src1 = data[offsets[m - 1] + p_stride ..][0..p_stride],
            .dst1 = data[offsets[m] + c_stride ..][0..c_stride],
            .ps = ps,
            .cs = cs,
            .next_row = &next_row,
        };
        if (cs >= 256 and nt > 1) {
            var threads: [max_threads]?std.Thread = @splat(null);
            for (1..nt) |ti| {
                threads[ti] = std.Thread.spawn(.{}, MipWorker.run, .{MipWorker{ .ctx = &mctx }}) catch null;
            }
            MipWorker.run(.{ .ctx = &mctx });
            for (threads[1..nt]) |h| if (h) |th| th.join();
        } else {
            downsampleRows(&mctx, 0, cs);
        }
    }

    return .{ .data = data, .offsets = offsets };
}
