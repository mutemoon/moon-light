const std = @import("std");

pub const size: u32 = 2048;
pub const mips: u32 = 12;
pub const layers: u32 = 3;
pub const band_count: u32 = 8;

pub const Band = enum(u8) {
    concrete_panel = 0,
    concrete_curb = 1,
    ruin_concrete = 2,
    fluted_steel = 3,
    structural_steel = 4,
    industrial_pipe = 5,
    tech_panel = 6,
    glass_cove = 7,
    pub fn vRange(b: Band) [2]f32 {
        const bi: f32 = @floatFromInt(@backingInt(b));
        const pad: f32 = 4.0 / @as(f32, @floatFromInt(size));
        return .{ bi / 8.0 + pad, (bi + 1.0) / 8.0 - pad };
    }
};

pub const Atlas = struct {
    data: []u8,
    offsets: [mips]usize,
    pub fn deinit(a: *Atlas, gpa: std.mem.Allocator) void {
        gpa.free(a.data);
    }
};

pub inline fn u8f(x: f32) u8 {
    return @intFromFloat(@round(std.math.clamp(x, 0.0, 1.0) * 255.0));
}
pub inline fn smooth(a: f32, b: f32, x: f32) f32 {
    const t = std.math.clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}
pub inline fn mix(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * std.math.clamp(t, 0.0, 1.0);
}
inline fn fract(x: f32) f32 {
    return x - @floor(x);
}
pub inline fn hash2(ix: i32, iy: i32, seed: u32) f32 {
    var h: u32 = @bitCast(ix *% 374761393 +% iy *% 668265263);
    h ^= seed *% 2246822519;
    h = (h ^ (h >> 13)) *% 1274126177;
    return @as(f32, @floatFromInt((h ^ (h >> 16)) & 0xFFFF)) / 65535.0;
}
pub inline fn avg4(s: []const u8, p00: usize, p10: usize, p01: usize, p11: usize, ch: usize) u8 {
    return @intCast((@as(u32, s[p00 + ch]) + s[p10 + ch] + s[p01 + ch] + s[p11 + ch] + 2) >> 2);
}

pub fn allocAtlas(gpa: std.mem.Allocator, sz: u32, n_layers: u32, offsets: *[mips]usize) ![]u8 {
    var total: usize = 0;
    for (0..mips) |m| {
        offsets[m] = total;
        const s = sz >> @intCast(m);
        total += @as(usize, s) * @as(usize, s) * n_layers * 4;
    }
    return gpa.alloc(u8, total);
}

pub fn runPool(comptime max_t: usize, nt: usize, ctx: anytype, comptime workerFn: anytype, comptime with_tid: bool) void {
    var threads: [max_t]?std.Thread = @splat(null);
    for (1..nt) |ti| threads[ti] = std.Thread.spawn(.{}, workerFn, if (with_tid) .{ ctx, ti } else .{ctx}) catch null;
    if (with_tid) workerFn(ctx, 0) else workerFn(ctx);
    for (threads[1..nt]) |h| if (h) |th| th.join();
}
pub fn mipRows(comptime max_t: usize, nt: usize, cs: usize, inner: anytype, comptime rowFn: anytype) void {
    if (cs < 256 or nt <= 1) {
        rowFn(inner, 0, cs);
        return;
    }
    const Ctx = struct { inner: @TypeOf(inner), cs: usize, next_row: std.atomic.Value(usize) };
    var c: Ctx = .{ .inner = inner, .cs = cs, .next_row = std.atomic.Value(usize).init(0) };
    const W = struct {
        fn run(p: *Ctx) void {
            while (true) {
                const y0 = p.next_row.fetchAdd(32, .monotonic);
                if (y0 >= p.cs) return;
                rowFn(p.inner, y0, @min(y0 + 32, p.cs));
            }
        }
    };
    runPool(max_t, nt, &c, W.run, false);
}

fn tileNoise(u: f32, v: f32, px: i32, py: i32, seed: u32) f32 {
    const fx = u * @as(f32, @floatFromInt(px));
    const fy = v * @as(f32, @floatFromInt(py));
    const x0: i32 = @intFromFloat(@floor(fx));
    const y0: i32 = @intFromFloat(@floor(fy));
    var tx = fx - @floor(fx);
    var ty = fy - @floor(fy);
    tx = tx * tx * (3.0 - 2.0 * tx);
    ty = ty * ty * (3.0 - 2.0 * ty);
    const ix0 = @mod(x0, px);
    const ix1 = @mod(x0 + 1, px);
    const iy0 = @mod(y0, py);
    const iy1 = @mod(y0 + 1, py);
    return mix(mix(hash2(ix0, iy0, seed), hash2(ix1, iy0, seed), tx), mix(hash2(ix0, iy1, seed), hash2(ix1, iy1, seed), tx), ty);
}
fn tileFbm(u: f32, v: f32, px: i32, py: i32, seed: u32) f32 {
    var sum: f32 = 0.0;
    var amp: f32 = 0.52;
    var pxx = px;
    var pyy = py;
    for (0..4) |oct| {
        sum += tileNoise(u, v, pxx, pyy, seed + @as(u32, @intCast(oct)) * 31) * amp;
        pxx *= 2;
        pyy *= 2;
        amp *= 0.5;
    }
    return sum;
}
fn edgeMin(x: f32) f32 {
    return @min(x, 1.0 - x);
}
fn seamPair(d: f32, s0: f32, s1: f32, b0: f32, b1: f32) struct { f32, f32 } {
    const seam = smooth(s0, s1, d);
    return .{ seam, smooth(b0, b1, d) * (1.0 - seam) };
}
fn tileCrack(u: f32, v: f32, px: i32, py: i32, seed: u32) struct { edge: f32, cell: f32 } {
    const fx = u * @as(f32, @floatFromInt(px));
    const fy = v * @as(f32, @floatFromInt(py));
    const ix: i32 = @intFromFloat(@floor(fx));
    const iy: i32 = @intFromFloat(@floor(fy));
    const rx = fx - @floor(fx);
    const ry = fy - @floor(fy);
    var d1: f32 = 9.0;
    var d2: f32 = 9.0;
    var cid: f32 = 0.5;
    var dy: i32 = -1;
    while (dy <= 1) : (dy += 1) {
        var dx: i32 = -1;
        while (dx <= 1) : (dx += 1) {
            const cx = @mod(ix + dx, px);
            const cy = @mod(iy + dy, py);
            const ox = @as(f32, @floatFromInt(dx)) + 0.14 + 0.72 * hash2(cx, cy, seed);
            const oy = @as(f32, @floatFromInt(dy)) + 0.14 + 0.72 * hash2(cx, cy, seed + 79);
            const d = @sqrt((ox - rx) * (ox - rx) + (oy - ry) * (oy - ry));
            if (d < d1) {
                d2 = d1;
                d1 = d;
                cid = hash2(cx, cy, seed + 163);
            } else if (d < d2) d2 = d;
        }
    }
    return .{ .edge = d2 - d1, .cell = cid };
}

const Sample = struct {
    height: f32,
    anx: f32 = 0.0,
    any: f32 = 0.0,
    alb: [3]f32,
    ao: f32,
    rough: f32,
    metal: f32,
    wear: f32,
    emit: f32 = 0.0,
    fn mono(h: f32, a: f32, ao: f32, r: f32, mt: f32, wr: f32, em: f32, ax: f32, ay: f32) Sample {
        return .{ .height = h, .anx = ax, .any = ay, .alb = .{ a, a, a }, .ao = ao, .rough = r, .metal = mt, .wear = wr, .emit = em };
    }
};
const Noise6 = struct { lo: f32, md: f32, hi: f32, micro: f32, fine: f32, grain: f32 };
const sobel_strengths = [band_count]f32{ 2.65, 3.55, 3.85, 3.55, 3.60, 3.65, 3.45, 2.90 };

fn bandConcretePanel(u: f32, v: f32, n: Noise6) Sample {
    const su = fract(u * 2.0);
    const slab_id: i32 = @intFromFloat(@floor(u * 2.0));
    const sv = seamPair(edgeMin(su), 0.0085, 0.0020, 0.022, 0.0085);
    const sh = seamPair(edgeMin(v), 0.034, 0.008, 0.088, 0.034);
    const board_seam = smooth(0.024, 0.006, edgeMin(fract(v * 3.0))) * 0.24;
    const tx = @abs(su - 0.5) - 0.26;
    const ty = @abs(v - 0.5) - 0.35;
    const d_tie = @sqrt(tx * tx * 4.0 + ty * ty);
    const tie_hole = smooth(0.019, 0.007, d_tie);
    const tie_cone = smooth(0.034, 0.016, d_tie) * (1.0 - tie_hole);
    const drip = smooth(0.028, 0.005, @abs(tx) * 2.0) * smooth(0.14, 0.72, v) * smooth(0.96, 0.56, v) * (0.024 + 0.016 * n.md);
    const dust_start = 0.83 + (n.lo - 0.5) * 0.06 + (n.md - 0.5) * 0.030;
    const dust_veil = smooth(dust_start, 0.99, v) * (0.64 + 0.36 * n.hi + 0.16 * (n.fine - 0.5));
    const ground_ao = smooth(0.87, 1.0, v) * 0.22;
    const mineral = (n.fine - 0.5) * 0.062 + (n.grain - 0.5) * 0.046 + (n.micro - 0.5) * 0.028;
    const pit = smooth(0.88, 0.99, n.fine) * smooth(0.62, 0.95, n.grain);
    const cloud = (n.lo - 0.5) * 0.12 + (n.md - 0.5) * 0.06 + (n.hi - 0.5) * 0.03 + ((tileNoise(u, v, 24, 72, 173) - 0.5) * 0.050 + (hash2(slab_id, @intFromFloat(@floor(v * 3.0)), 19) - 0.5) * 0.042) + mineral;
    const wear = std.math.clamp(sv[1] * 0.72 + sh[1] * 0.68 + smooth(0.046, 0.032, d_tie) * smooth(0.022, 0.032, d_tie) * 0.18 + smooth(dust_start - 0.035, dust_start + 0.045, v) * (1.0 - smooth(dust_start + 0.045, 0.96, v)) * (0.55 + 0.45 * n.hi) * 0.28 + smooth(0.76, 0.96, n.fine) * 0.12, 0.0, 1.0);
    const h = std.math.clamp(0.64 + (n.lo - 0.5) * 0.14 + (n.md - 0.5) * 0.07 + mineral * 0.85 - sv[0] * 0.54 - sh[0] * 0.46 - board_seam * 0.15 - tie_hole * 0.24 - tie_cone * 0.09 - pit * 0.09 + (sv[1] + sh[1]) * 0.08 + dust_veil * (n.fine - 0.44) * 0.07, 0.0, 1.0);
    const alb_raw = (0.96 + (hash2(slab_id, 0, 5) - 0.5) * 0.080 + cloud) * (1.0 - sv[0] * 0.46 - sh[0] * 0.38 - board_seam * 0.18 - tie_hole * 0.24 - tie_cone * 0.09 - pit * 0.11 - drip) + wear * 0.085;
    return Sample.mono(h, std.math.clamp(mix(alb_raw, 0.86 + (n.fine - 0.5) * 0.10, dust_veil * 0.34) * (1.0 - ground_ao * 0.45), 0.26, 1.22), std.math.clamp(1.0 - sv[0] * 0.70 - sh[0] * 0.58 - board_seam * 0.22 - tie_hole * 0.34 - tie_cone * 0.14 - pit * 0.16 - drip * 0.40 - ground_ao, 0.18, 1.0), std.math.clamp(0.80 - cloud * 0.24 + @max(sv[0], sh[0]) * 0.12 + pit * 0.10 - wear * 0.08 + dust_veil * 0.12 + (n.fine - 0.5) * 0.08, 0.62, 0.95), 0.03, wear, 0.0, sv[1] * (if (su < 0.5) @as(f32, 1.0) else -1.0) * 0.52, sh[1] * (if (v < 0.5) @as(f32, 1.0) else -1.0) * 0.42);
}

fn bandConcreteCurb(u: f32, v: f32, n: Noise6) Sample {
    const su = fract(u * 4.0);
    const sj = seamPair(edgeMin(su), 0.013, 0.003, 0.036, 0.012);
    const top_chamfer = smooth(0.020, 0.068, v) * smooth(0.165, 0.098, v);
    const lip_crest = smooth(0.062, 0.102, v) * smooth(0.155, 0.102, v);
    const tread_lip = smooth(0.048, 0.118, v) * smooth(0.225, 0.130, v);
    const tread_grooves = smooth(0.18, 0.22, v) * smooth(0.36, 0.32, v) * (0.5 + 0.5 * @sin(v * std.math.tau * 22.0));
    const shadow_gap = smooth(0.75, 0.82, v) * smooth(0.95, 0.88, v);
    const bot_dust = smooth(0.60, 0.82, v) * (1.0 - shadow_gap) * (0.35 + 0.65 * n.md);
    const top_dust = smooth(0.24, 0.04, v) * (0.28 + 0.72 * n.hi);
    const honed = (n.lo - 0.5) * 0.09 + (n.md - 0.5) * 0.05 + (n.fine - 0.5) * 0.055 + (n.grain - 0.5) * 0.038;
    const pit = smooth(0.88, 0.99, n.fine) * smooth(0.62, 0.96, n.grain) * 0.10;
    return Sample.mono(std.math.clamp(0.60 + tread_lip * 0.22 + top_chamfer * 0.11 - tread_grooves * 0.05 - shadow_gap * 0.50 - sj[0] * 0.40 - pit + honed * 0.30, 0.0, 1.0), std.math.clamp((0.97 + (hash2(@intFromFloat(@floor(u * 4.0)), 7, 53) - 0.5) * 0.072 + honed + lip_crest * 0.12 + tread_lip * 0.06 + top_dust * 0.04) * (1.0 - shadow_gap * 0.50 - sj[0] * 0.37 - pit * 0.55) - bot_dust * 0.05, 0.30, 1.23), std.math.clamp(1.0 - shadow_gap * 0.66 - sj[0] * 0.58 - tread_grooves * 0.12 - bot_dust * 0.14, 0.20, 1.0), std.math.clamp(0.84 - lip_crest * 0.08 - tread_lip * 0.04 + shadow_gap * 0.06 + bot_dust * 0.05 + (n.fine - 0.5) * 0.07, 0.74, 0.92), 0.03, std.math.clamp(lip_crest * 0.94 + tread_lip * 0.44 + sj[1] * 0.62 + top_dust * 0.20 + bot_dust * 0.16, 0.0, 1.0), 0.0, sj[1] * (if (su < 0.5) @as(f32, 1.0) else -1.0) * 0.48, top_chamfer * 0.76 - smooth(0.74, 0.80, v) * smooth(0.86, 0.80, v) * 0.44);
}

fn bandRuinConcrete(u: f32, v: f32, n: Noise6) Sample {
    const warp_v = (n.md - 0.5) * 0.072 + (n.hi - 0.5) * 0.024 + (n.fine - 0.5) * 0.008;
    const warp_u = warp_v * 0.25 + (n.lo - 0.5) * 0.018;
    const c_main = tileCrack(u + warp_u, v + warp_v, 12, 3, 211);
    const c_sub = tileCrack(u - warp_u * 0.7, v + warp_v * 0.8, 28, 7, 353);
    const c_agg = tileCrack(u, v, 64, 16, 467);
    const stress = smooth(0.26, 0.70, tileFbm(u + 0.19, v + 0.33, 8, 2, 191));
    const crack_main = smooth(0.030, 0.0055, c_main.edge) * (0.26 + 0.74 * stress);
    const branch_mask = smooth(0.28, 0.04, c_main.edge) * 0.80 + smooth(0.46, 0.78, n.lo) * 0.44;
    const crack_sub = smooth(0.024, 0.0045, c_sub.edge) * std.math.clamp(branch_mask, 0.0, 1.0) * (0.30 + 0.70 * stress);
    const crack_lip = smooth(0.072, 0.026, c_main.edge) * (1.0 - crack_main) * (0.26 + 0.74 * stress) + smooth(0.056, 0.022, c_sub.edge) * (1.0 - crack_sub) * 0.55 * branch_mask * (0.30 + 0.70 * stress);
    const spall_field = tileFbm(u, v, 16, 4, 307) + (n.md - 0.5) * 0.24 + (n.fine - 0.5) * 0.10 + smooth(0.16, 0.02, c_main.edge) * 0.18;
    const spall = smooth(0.59, 0.74, spall_field);
    const spall_rim = smooth(0.52, 0.61, spall_field) * (1.0 - spall);
    const agg_stone = smooth(0.05, 0.20, c_agg.edge) * (0.45 + 0.55 * c_agg.cell);
    const agg_pit = (1.0 - smooth(0.03, 0.13, c_agg.edge)) * spall;
    const edge_chip = smooth(0.20, 0.025, edgeMin(v)) * (0.45 + 0.55 * n.fine);
    const old_seam = smooth(0.0085, 0.0020, edgeMin(fract(u * 2.0))) * (1.0 - spall) * 0.48;
    const low_dust = smooth(0.83 + (n.lo - 0.5) * 0.06, 0.99, v) * (0.64 + 0.36 * n.fine);
    const tooth = (n.fine - 0.5) * 0.11 + (n.grain - 0.5) * 0.075 + (n.micro - 0.5) * 0.04;
    const rust_streak = smooth(0.66, 0.88, tileNoise(u, v * 0.5, 24, 3, 577)) * smooth(0.14, 0.72, v) * smooth(0.98, 0.68, v) * (0.4 + 0.6 * n.md) * 0.13;
    const soot_stain = smooth(0.62, 0.88, tileFbm(u + 0.3, v, 16, 4, 643)) * smooth(0.0, 0.55, 1.0 - v) * 0.24;
    const h = std.math.clamp(0.72 + (n.lo - 0.5) * 0.18 - crack_main * 0.48 - crack_sub * 0.28 - old_seam * 0.28 - spall * (0.34 - agg_stone * 0.22 + agg_pit * 0.24) + (edge_chip + spall_rim) * 0.16 + crack_lip * 0.10 + tooth * 0.72, 0.0, 1.0);
    const base_alb = mix((0.93 + (n.lo - 0.5) * 0.18 + (n.md - 0.5) * 0.09 + tooth * 0.65 + edge_chip * 0.16 + spall_rim * 0.15 + crack_lip * 0.11) * (1.0 - crack_main * 0.44 - crack_sub * 0.28 - old_seam * 0.32 - spall * (0.28 - agg_stone * 0.15 + agg_pit * 0.28) - soot_stain * 0.48), 0.84 + (n.fine - 0.5) * 0.11, low_dust * 0.28);
    return .{ .height = h, .alb = .{ std.math.clamp(base_alb * (1.0 + rust_streak * 0.30), 0.18, 1.22), std.math.clamp(base_alb * (1.0 - rust_streak * 0.16), 0.16, 1.22), std.math.clamp(base_alb * (1.0 - rust_streak * 0.44), 0.15, 1.22) }, .ao = std.math.clamp(1.0 - crack_main * 0.60 - crack_sub * 0.38 - spall * 0.34 - agg_pit * 0.42 - old_seam * 0.36 - soot_stain * 0.26 - low_dust * 0.18, 0.14, 1.0), .rough = std.math.clamp(0.86 + spall * 0.08 + soot_stain * 0.08 + low_dust * 0.06 - edge_chip * 0.08 + (n.fine - 0.5) * 0.09 + (n.grain - 0.5) * 0.06, 0.64, 0.96), .metal = 0.02, .wear = std.math.clamp(edge_chip * 0.78 + spall_rim * 0.80 + crack_lip * 0.64, 0.0, 1.0) };
}

fn bandFlutedSteel(u: f32, v: f32, n: Noise6) Sample {
    const ru = fract(u * 16.0);
    const rib_id: i32 = @intFromFloat(@floor(u * 16.0));
    const fin = smooth(0.13, 0.28, ru) * smooth(0.87, 0.72, ru);
    const slope = smooth(0.11, 0.18, ru) * smooth(0.30, 0.23, ru) - smooth(0.70, 0.77, ru) * smooth(0.89, 0.82, ru);
    const arris = smooth(0.22, 0.28, ru) * smooth(0.35, 0.28, ru) + smooth(0.65, 0.72, ru) * smooth(0.78, 0.72, ru);
    const lock_h = smooth(0.052, 0.016, edgeMin(v));
    const brush = (tileNoise(u, v, 256, 8, 521) - 0.5) * 0.070 + (tileNoise(u, v, 1024, 32, 547) - 0.5) * 0.048;
    const rib_hash = hash2(rib_id, 3, 601);
    const rib_tint = hash2(rib_id, 9, 617) - 0.5;
    const base_alb = (0.34 + 0.82 * fin) * (0.90 + 0.19 * rib_hash) * (1.0 - lock_h * 0.36) + brush * (0.4 + 0.6 * fin);
    return .{ .height = std.math.clamp(0.12 + 0.80 * fin - lock_h * 0.34 + brush * 0.12, 0.0, 1.0), .anx = slope * 0.74, .alb = .{ std.math.clamp(base_alb * (1.0 + rib_tint * 0.045), 0.20, 1.22), std.math.clamp(base_alb * (1.0 + rib_tint * 0.015), 0.20, 1.22), std.math.clamp(base_alb * (1.0 - rib_tint * 0.035), 0.20, 1.22) }, .ao = std.math.clamp(mix(0.30, 0.99, fin) - lock_h * 0.34, 0.26, 1.0), .rough = std.math.clamp(mix(0.58, 0.27, fin) + brush * 0.35 + (rib_hash - 0.5) * 0.05 + lock_h * 0.20, 0.22, 0.72), .metal = std.math.clamp(mix(0.46, 0.78, fin) + (rib_hash - 0.5) * 0.06 - lock_h * 0.24, 0.38, 0.84), .wear = std.math.clamp(arris * 0.82 + fin * smooth(0.70, 0.95, n.hi) * 0.12, 0.0, 1.0) };
}

fn bandStructuralSteel(u: f32, v: f32, n: Noise6) Sample {
    const su = fract(u * 2.0);
    const du = edgeMin(su);
    const dv = edgeMin(v);
    const web = smooth(0.09, 0.19, dv);
    const flange = 1.0 - web;
    const flange_fillet = smooth(0.08, 0.14, dv) * smooth(0.22, 0.14, dv);
    const plate = smooth(0.115, 0.098, du);
    const plate_edge = smooth(0.126, 0.105, du) * (1.0 - plate);
    const seam = smooth(0.011, 0.003, du);
    const stiffener = smooth(0.024, 0.012, @abs(su - 0.5)) * web;
    const rx1 = @abs(du - 0.056) * 4.0;
    const ry_row = @min(@abs(v - 0.24), @min(@abs(v - 0.50), @abs(v - 0.76)));
    const d_rivet = @sqrt(rx1 * rx1 + ry_row * ry_row);
    const rivet = smooth(0.058, 0.022, d_rivet) * plate;
    const rivet_halo = smooth(0.082, 0.052, d_rivet) * (1.0 - rivet) * plate;
    const fu_riv = fract(u * 12.0) - 0.5;
    const fv_riv = @min(@abs(v - 0.075), @abs(v - 0.925));
    const bolt_all = @max(rivet, smooth(0.042, 0.016, @sqrt(fu_riv * fu_riv * 0.44 + fv_riv * fv_riv)) * flange);
    const roll = (tileNoise(u, v, 8, 96, 709) - 0.5) * 0.12 + (tileNoise(u, v, 32, 224, 733) - 0.5) * 0.065 + (n.fine - 0.5) * 0.045;
    return Sample.mono(std.math.clamp(0.48 + flange * 0.24 + plate * 0.12 + stiffener * 0.16 + bolt_all * 0.26 - seam * 0.40 + roll * 0.16, 0.0, 1.0), std.math.clamp((0.92 + roll + flange * 0.09 + plate * 0.05 + bolt_all * 0.16 + stiffener * 0.06) * (1.0 - seam * 0.50 - plate_edge * 0.22 - rivet_halo * 0.24), 0.28, 1.24), std.math.clamp(1.0 - seam * 0.62 - plate_edge * 0.34 - rivet_halo * 0.32 - flange_fillet * 0.16, 0.22, 1.0), std.math.clamp(0.43 + roll * 0.36 - flange * 0.05 - bolt_all * 0.09 + seam * 0.14, 0.34, 0.56), std.math.clamp(0.80 + bolt_all * 0.08 + flange * 0.04 - seam * 0.28 - (n.lo - 0.5) * 0.08, 0.62, 0.90), std.math.clamp(flange_fillet * 0.55 + flange * 0.28 + bolt_all * 0.72 + plate_edge * 0.32 + stiffener * 0.38, 0.0, 1.0), 0.0, 0.0, flange_fillet * (if (v < 0.5) @as(f32, -1.0) else 1.0) * 0.42);
}

fn bandIndustrialPipe(u: f32, v: f32, n: Noise6) Sample {
    const su = fract(u * 2.0);
    const ring_d = @min(@abs(su - 0.12), @abs(su - 0.88));
    const flange = smooth(0.054, 0.032, ring_d);
    const gasket = smooth(0.008, 0.002, ring_d);
    const grime_f = smooth(0.110, 0.050, ring_d) * (1.0 - flange);
    const bolt_v = fract(v * 8.0) - 0.5;
    const bolt_u = @abs(ring_d - 0.022) * 4.0;
    const bolt = smooth(0.18, 0.06, @sqrt(bolt_u * bolt_u * 4.5 + bolt_v * bolt_v)) * flange;
    const bellows = smooth(0.23, 0.27, su) * smooth(0.48, 0.44, su);
    const b_phase = su * std.math.tau * 20.0;
    const corrug = 0.5 + 0.5 * @sin(b_phase);
    const weld = smooth(0.016, 0.005, @abs(su - 0.68)) * (0.75 + 0.25 * @sin(v * std.math.tau * 28.0));
    const brush = (tileNoise(u, v, 16, 160, 797) - 0.5) * 0.11 + (n.fine - 0.5) * 0.05;
    const grime = (n.lo - 0.5) * 0.12 + grime_f * 0.36;
    return Sample.mono(std.math.clamp(0.46 + flange * 0.34 - gasket * 0.26 + bolt * 0.18 + weld * 0.15 + bellows * (corrug * 0.28 - 0.10) + brush * 0.14, 0.0, 1.0), std.math.clamp((0.92 + brush + flange * 0.14 + bolt * 0.12 + weld * 0.08) * (1.0 - gasket * 0.45 - grime_f * 0.36 - bellows * (1.0 - corrug) * 0.38 - (n.lo - 0.5) * 0.10), 0.24, 1.22), std.math.clamp(1.0 - grime_f * 0.52 - gasket * 0.56 - bellows * (1.0 - corrug) * 0.50, 0.22, 1.0), std.math.clamp(0.38 - flange * 0.10 - bolt * 0.06 + grime * 0.34 + bellows * (1.0 - corrug) * 0.18 + brush * 0.30, 0.20, 0.78), std.math.clamp(0.72 + flange * 0.14 + bolt * 0.08 - grime_f * 0.28 - bellows * (1.0 - corrug) * 0.18, 0.34, 0.90), std.math.clamp(flange * 0.48 + bolt * 0.70 + bellows * smooth(0.68, 0.96, corrug) * 0.45 + weld * 0.35, 0.0, 1.0), 0.0, @cos(b_phase) * bellows * 0.55, 0.0);
}

fn bandTechPanel(u: f32, v: f32, n: Noise6) Sample {
    const su = fract(u * 2.0);
    const du = edgeMin(su);
    const dv = edgeMin(v);
    const outer_seam = @max(smooth(0.012, 0.003, du), smooth(0.048, 0.014, dv));
    const outer_bev = @max(smooth(0.032, 0.012, du), smooth(0.10, 0.045, dv)) * (1.0 - outer_seam);
    const h_dx = @abs(su - 0.28);
    const h_dy = @abs(v - 0.50);
    const hatch_in = smooth(0.185, 0.172, h_dx) * smooth(0.34, 0.30, h_dy);
    const hatch_gasket = smooth(0.200, 0.184, h_dx) * smooth(0.37, 0.33, h_dy) * (1.0 - hatch_in);
    const hatch_bev = smooth(0.220, 0.196, h_dx) * smooth(0.41, 0.36, h_dy) * (1.0 - hatch_in) * (1.0 - hatch_gasket);
    const latch = smooth(0.038, 0.026, @abs(su - 0.41)) * smooth(0.09, 0.05, h_dy) * hatch_in;
    const fx_h = @abs(h_dx - 0.155) * 4.0;
    const fy_h = @abs(h_dy - 0.255);
    const l_dx = @abs(su - 0.72);
    const fx_l = @abs(l_dx - 0.185) * 4.0;
    const fy_l = @abs(h_dy - 0.34);
    const d_fast = @min(@sqrt(fx_h * fx_h + fy_h * fy_h), @sqrt(fx_l * fx_l + fy_l * fy_l));
    const fast_dimple = smooth(0.036, 0.014, d_fast);
    const fast_rim = smooth(0.056, 0.034, d_fast) * (1.0 - fast_dimple);
    const vent_frame = smooth(0.175, 0.158, l_dx) * smooth(0.35, 0.31, h_dy);
    const vent_zone = smooth(0.155, 0.142, l_dx) * smooth(0.30, 0.26, h_dy);
    const lv = fract(v * 16.0);
    const louver_slat = smooth(0.20, 0.38, lv) * smooth(0.95, 0.80, lv);
    const louver_slot = vent_zone * (1.0 - louver_slat);
    const anoz = (n.lo - 0.5) * 0.065 + (n.fine - 0.5) * 0.042 + (n.grain - 0.5) * 0.030;
    return Sample.mono(std.math.clamp(0.72 - outer_seam * 0.42 - hatch_in * 0.14 - hatch_gasket * 0.34 - latch * 0.22 - fast_dimple * 0.26 - louver_slot * 0.44 + louver_slat * vent_zone * 0.08 + (vent_frame - vent_zone) * 0.06 + anoz * 0.20, 0.0, 1.0), std.math.clamp((0.96 + anoz - hatch_in * 0.10 + fast_rim * 0.14 + louver_slat * vent_zone * 0.08) * (1.0 - outer_seam * 0.48 - hatch_gasket * 0.52 - latch * 0.45 - fast_dimple * 0.46 - louver_slot * 0.62), 0.20, 1.20), std.math.clamp(1.0 - outer_seam * 0.60 - hatch_gasket * 0.64 - latch * 0.54 - fast_dimple * 0.52 - louver_slot * 0.72 - hatch_in * 0.08, 0.18, 1.0), std.math.clamp(0.52 + hatch_in * 0.08 + hatch_gasket * 0.30 + louver_slot * 0.28 - fast_rim * 0.24 - louver_slat * vent_zone * 0.18 - outer_bev * 0.10, 0.22, 0.86), std.math.clamp(0.48 + fast_rim * 0.34 + louver_slat * vent_zone * 0.28 + outer_bev * 0.16 - hatch_gasket * 0.42 - louver_slot * 0.32, 0.08, 0.86), std.math.clamp(outer_bev * 0.54 + hatch_bev * 0.52 + fast_rim * 0.72 + (vent_frame - vent_zone) * 0.48 + louver_slat * vent_zone * smooth(0.68, 0.86, lv) * 0.45, 0.0, 1.0), 0.0, 0.0, vent_zone * louver_slat * 0.56);
}

fn bandGlassCove(u: f32, v: f32, n: Noise6) Sample {
    const su = fract(u * 2.0);
    const is_cove = smooth(0.69, 0.73, v);
    const m_sill = smooth(0.042, 0.014, @abs(v - 0.69));
    const frame = std.math.clamp(@max(@max(smooth(0.032, 0.011, edgeMin(su)), smooth(0.018, 0.006, @abs(su - 0.5))), @max(smooth(0.048, 0.018, v), m_sill)), 0.0, 1.0) * (1.0 - is_cove);
    const pane_bevel = std.math.clamp(smooth(0.054, 0.028, edgeMin(su)) + smooth(0.034, 0.016, @abs(su - 0.5)), 0.0, 1.0) * (1.0 - frame) * (1.0 - is_cove);
    const led_d = @abs(v - 0.845);
    const led = smooth(0.052, 0.015, led_d);
    const led_halo = smooth(0.115, 0.042, led_d) * (1.0 - led) * is_cove;
    const alb = std.math.clamp(mix(mix(0.38 + (n.lo - 0.5) * 0.06 + (n.hi - 0.5) * 0.02 + pane_bevel * 0.14, 0.96 + (tileNoise(u, v, 128, 16, 863) - 0.5) * 0.08, frame), 0.26 + 0.94 * led + 0.28 * led_halo, is_cove), 0.20, 1.24);
    return Sample.mono(std.math.clamp(0.54 + frame * 0.34 - is_cove * (1.0 - led) * 0.42 + led * 0.10, 0.0, 1.0), alb, std.math.clamp(1.0 - is_cove * (1.0 - led) * 0.66 - pane_bevel * 0.16, 0.24, 1.0), mix(mix(0.055, 0.26, frame), mix(0.42, 0.14, led), is_cove), mix(mix(0.18, 0.80, frame), mix(0.22, 0.06, led), is_cove), std.math.clamp(frame * 0.62 + pane_bevel * 0.38, 0.0, 1.0), led, 0.0, m_sill * 0.35 - led_halo * 0.25);
}

fn evalBand(b: Band, u: f32, v: f32) Sample {
    const n: Noise6 = .{ .lo = tileFbm(u, v, 8, 2, 11), .md = tileFbm(u, v, 24, 6, 29), .hi = tileNoise(u, v, 64, 16, 47), .micro = tileNoise(u, v, 256, 64, 137), .fine = tileNoise(u, v, 512, 128, 199), .grain = tileNoise(u, v, 1024, 256, 263) };
    return switch (b) {
        .concrete_panel => bandConcretePanel(u, v, n),
        .concrete_curb => bandConcreteCurb(u, v, n),
        .ruin_concrete => bandRuinConcrete(u, v, n),
        .fluted_steel => bandFlutedSteel(u, v, n),
        .structural_steel => bandStructuralSteel(u, v, n),
        .industrial_pipe => bandIndustrialPipe(u, v, n),
        .tech_panel => bandTechPanel(u, v, n),
        .glass_cove => bandGlassCove(u, v, n),
    };
}

const BandCtx = struct { heights: []f32, ani: [][2]f32, nrm_a: [][3]f32, l0: []u8, l1: []u8, l2: []u8, next_band: *std.atomic.Value(usize) };
fn bakeBand(ctx: *const BandCtx, bi: usize) void {
    const w: usize = size;
    const band_h: usize = w / band_count;
    const band: Band = @fromBackingInt(@intCast(bi));
    const y0 = bi * band_h;
    const y1 = y0 + band_h - 1;
    for (0..band_h) |ly| {
        const y = y0 + ly;
        const fv = (@as(f32, @floatFromInt(ly)) + 0.5) / @as(f32, @floatFromInt(band_h));
        for (0..w) |x| {
            const sm = evalBand(band, (@as(f32, @floatFromInt(x)) + 0.5) / @as(f32, @floatFromInt(w)), fv);
            const idx = y * w + x;
            ctx.heights[idx] = sm.height;
            ctx.ani[idx] = .{ sm.anx, sm.any };
            const o = idx * 4;
            for (0..3) |c| ctx.l0[o + c] = u8f(sm.alb[c] / 1.25);
            ctx.l0[o + 3] = u8f(sm.emit);
            ctx.l1[o + 2] = u8f(sm.height);
            ctx.l1[o + 3] = u8f(1.0 - sm.ao);
            ctx.l2[o..][0..4].* = .{ u8f(sm.ao), u8f(sm.rough), u8f(sm.metal), u8f(sm.wear) };
        }
    }
    const str = sobel_strengths[bi];
    const h = ctx.heights;
    for (y0..y1 + 1) |y| {
        const ym = if (y > y0) y - 1 else y0;
        const yp = if (y < y1) y + 1 else y1;
        for (0..w) |x| {
            const xm = (x + w - 1) & (w - 1);
            const xp = (x + 1) & (w - 1);
            const idx = y * w + x;
            const dx = ((h[ym * w + xp] + 2.0 * h[y * w + xp] + h[yp * w + xp]) - (h[ym * w + xm] + 2.0 * h[y * w + xm] + h[yp * w + xm])) * 0.25 * str + ctx.ani[idx][0];
            const dy = ((h[yp * w + xm] + 2.0 * h[yp * w + x] + h[yp * w + xp]) - (h[ym * w + xm] + 2.0 * h[ym * w + x] + h[ym * w + xp])) * 0.25 * str + ctx.ani[idx][1];
            const inv = 1.0 / @sqrt(dx * dx + dy * dy + 1.0);
            ctx.nrm_a[idx] = .{ -dx * inv, -dy * inv, inv };
            ctx.l1[idx * 4 + 0] = u8f(-dx * inv * 0.5 + 0.5);
            ctx.l1[idx * 4 + 1] = u8f(-dy * inv * 0.5 + 0.5);
        }
    }
}

fn bandWorker(ctx: *const BandCtx) void {
    while (true) {
        const bi = ctx.next_band.fetchAdd(1, .monotonic);
        if (bi >= band_count) return;
        bakeBand(ctx, bi);
    }
}

const MipCtx = struct { src0: []const u8, src1: []const u8, src2: []const u8, dst0: []u8, dst1: []u8, dst2: []u8, cur_nrm: []const [3]f32, nxt_nrm: [][3]f32, ps: usize, cs: usize };
fn downsampleRows(ctx: *const MipCtx, y_lo: usize, y_hi: usize) void {
    for (y_lo..y_hi) |y| for (0..ctx.cs) |x| {
        const idx00 = y * 2 * ctx.ps + x * 2;
        const idx01 = (y * 2 + 1) * ctx.ps + x * 2;
        const p00 = idx00 * 4;
        const p10 = p00 + 4;
        const p01 = idx01 * 4;
        const p11 = p01 + 4;
        const d_idx = y * ctx.cs + x;
        const d = d_idx * 4;
        for (0..4) |ch| ctx.dst0[d + ch] = avg4(ctx.src0, p00, p10, p01, p11, ch);
        var a: [3]f32 = .{ 0, 0, 0 };
        for ([4]usize{ idx00, idx00 + 1, idx01, idx01 + 1 }) |ni| for (0..3) |k| {
            a[k] += ctx.cur_nrm[ni][k] * 0.25;
        };
        const avg_len = @sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]);
        var nrm: [3]f32 = .{ 0.0, 0.0, 1.0 };
        if (avg_len > 1e-5) {
            nrm = .{ a[0] / avg_len, a[1] / avg_len, @max(a[2] / avg_len, 0.05) };
            const r_inv = 1.0 / @sqrt(nrm[0] * nrm[0] + nrm[1] * nrm[1] + nrm[2] * nrm[2]);
            for (&nrm) |*c| c.* *= r_inv;
        }
        ctx.nxt_nrm[d_idx] = nrm;
        ctx.dst1[d..][0..4].* = .{ u8f(nrm[0] * 0.5 + 0.5), u8f(nrm[1] * 0.5 + 0.5), avg4(ctx.src1, p00, p10, p01, p11, 2), avg4(ctx.src1, p00, p10, p01, p11, 3) };
        const r_avg = @as(f32, @floatFromInt(@as(u32, ctx.src2[p00 + 1]) + ctx.src2[p10 + 1] + ctx.src2[p01 + 1] + ctx.src2[p11 + 1])) / (4.0 * 255.0);
        ctx.dst2[d..][0..4].* = .{ avg4(ctx.src2, p00, p10, p01, p11, 0), u8f(@sqrt(r_avg * r_avg + std.math.clamp((1.0 - avg_len) * 0.42, 0.0, 0.24))), avg4(ctx.src2, p00, p10, p01, p11, 2), avg4(ctx.src2, p00, p10, p01, p11, 3) };
    };
}

pub fn build(gpa: std.mem.Allocator) !Atlas {
    var offsets: [mips]usize = undefined;
    const data = try allocAtlas(gpa, size, layers, &offsets);
    errdefer gpa.free(data);
    const w: usize = size;
    const heights = try gpa.alloc(f32, w * w);
    defer gpa.free(heights);
    const ani = try gpa.alloc([2]f32, w * w);
    defer gpa.free(ani);
    const nrm_a = try gpa.alloc([3]f32, w * w);
    defer gpa.free(nrm_a);
    const nrm_b = try gpa.alloc([3]f32, (w / 2) * (w / 2));
    defer gpa.free(nrm_b);
    const layer_bytes = w * w * 4;
    const nt: usize = @max(1, @min(std.Thread.getCpuCount() catch 4, band_count));

    var next_band = std.atomic.Value(usize).init(0);
    const bctx: BandCtx = .{ .heights = heights, .ani = ani, .nrm_a = nrm_a, .l0 = data[0..layer_bytes], .l1 = data[layer_bytes .. 2 * layer_bytes], .l2 = data[2 * layer_bytes .. 3 * layer_bytes], .next_band = &next_band };
    runPool(band_count, nt, &bctx, bandWorker, false);

    var cur_nrm: [][3]f32 = nrm_a;
    var nxt_nrm: [][3]f32 = nrm_b;
    for (1..mips) |m| {
        const ps: usize = size >> @intCast(m - 1);
        const cs: usize = size >> @intCast(m);
        const p_s = ps * ps * 4;
        const c_s = cs * cs * 4;
        const mctx: MipCtx = .{ .src0 = data[offsets[m - 1]..][0..p_s], .src1 = data[offsets[m - 1] + p_s ..][0..p_s], .src2 = data[offsets[m - 1] + 2 * p_s ..][0..p_s], .dst0 = data[offsets[m]..][0..c_s], .dst1 = data[offsets[m] + c_s ..][0..c_s], .dst2 = data[offsets[m] + 2 * c_s ..][0..c_s], .cur_nrm = cur_nrm, .nxt_nrm = nxt_nrm, .ps = ps, .cs = cs };
        mipRows(band_count, nt, cs, &mctx, downsampleRows);
        const swap = cur_nrm;
        cur_nrm = nxt_nrm;
        nxt_nrm = swap;
    }
    return .{ .data = data, .offsets = offsets };
}
