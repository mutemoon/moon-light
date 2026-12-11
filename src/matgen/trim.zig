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
        const bi: f32 = @floatFromInt(@intFromEnum(b));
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

fn hash2(ix: i32, iy: i32, seed: u32) f32 {
    var h: u32 = @bitCast(ix *% 374761393 +% iy *% 668265263);
    h ^= seed *% 2246822519;
    h = (h ^ (h >> 13)) *% 1274126177;
    return @as(f32, @floatFromInt((h ^ (h >> 16)) & 0xFFFF)) / 65535.0;
}

fn smooth(a: f32, b: f32, x: f32) f32 {
    const t = std.math.clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn mix(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * std.math.clamp(t, 0.0, 1.0);
}

fn fract(x: f32) f32 {
    return x - @floor(x);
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
    const a = mix(hash2(ix0, iy0, seed), hash2(ix1, iy0, seed), tx);
    const b = mix(hash2(ix0, iy1, seed), hash2(ix1, iy1, seed), tx);
    return mix(a, b, ty);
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

const CrackOut = struct { edge: f32, cell: f32 };
fn tileCrack(u: f32, v: f32, px: i32, py: i32, seed: u32) CrackOut {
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
            } else if (d < d2) {
                d2 = d;
            }
        }
    }
    return .{ .edge = d2 - d1, .cell = cid };
}

const Sample = struct {
    height: f32,
    anx: f32 = 0.0,
    any: f32 = 0.0,
    alb_r: f32,
    alb_g: f32,
    alb_b: f32,
    ao: f32,
    rough: f32,
    metal: f32,
    wear: f32,
    emit: f32,

    fn mono(height: f32, alb: f32, ao: f32, rough: f32, metal: f32, wear: f32, emit: f32, anx: f32, any: f32) Sample {
        return .{
            .height = height,
            .anx = anx,
            .any = any,
            .alb_r = alb,
            .alb_g = alb,
            .alb_b = alb,
            .ao = ao,
            .rough = rough,
            .metal = metal,
            .wear = wear,
            .emit = emit,
        };
    }
};

fn bandSobelStrength(b: Band) f32 {
    return switch (b) {
        .concrete_panel => 2.65,
        .concrete_curb => 3.55,
        .ruin_concrete => 3.85,
        .fluted_steel => 3.55,
        .structural_steel => 3.60,
        .industrial_pipe => 3.65,
        .tech_panel => 3.45,
        .glass_cove => 2.90,
    };
}

fn evalBand(b: Band, u: f32, v: f32) Sample {
    const n_lo = tileFbm(u, v, 8, 2, 11);
    const n_md = tileFbm(u, v, 24, 6, 29);
    const n_hi = tileNoise(u, v, 64, 16, 47);
    const micro = tileNoise(u, v, 256, 64, 137);
    const fine = tileNoise(u, v, 512, 128, 199);
    const grain = tileNoise(u, v, 1024, 256, 263);

    switch (b) {
        .concrete_panel => {
            const su = fract(u * 2.0);
            const slab_id: i32 = @intFromFloat(@floor(u * 2.0));
            const du_edge = @min(su, 1.0 - su);
            const dv_edge = @min(v, 1.0 - v);

            const seam_v = smooth(0.0085, 0.0020, du_edge);
            const seam_h = smooth(0.034, 0.008, dv_edge);
            const bev_v = smooth(0.022, 0.0085, du_edge) * (1.0 - seam_v);
            const bev_h = smooth(0.088, 0.034, dv_edge) * (1.0 - seam_h);
            const bev_sign_x: f32 = if (su < 0.5) 1.0 else -1.0;
            const bev_sign_y: f32 = if (v < 0.5) 1.0 else -1.0;

            const board_v = fract(v * 3.0);
            const board_id: i32 = @intFromFloat(@floor(v * 3.0));
            const board_seam = smooth(0.024, 0.006, @min(board_v, 1.0 - board_v)) * 0.24;
            const board_grain = (tileNoise(u, v, 24, 72, 173) - 0.5) * 0.050 + (hash2(slab_id, board_id, 19) - 0.5) * 0.042;

            const tx = @abs(su - 0.5) - 0.26;
            const ty = @abs(v - 0.5) - 0.35;
            const d_tie = @sqrt(tx * tx * 4.0 + ty * ty);
            const tie_hole = smooth(0.019, 0.007, d_tie);
            const tie_cone = smooth(0.034, 0.016, d_tie) * (1.0 - tie_hole);
            const tie_ring = smooth(0.046, 0.032, d_tie) * smooth(0.022, 0.032, d_tie);
            const drip = smooth(0.028, 0.005, @abs(tx) * 2.0) * smooth(0.14, 0.72, v) * smooth(0.96, 0.56, v) * (0.024 + 0.016 * n_md);

            const dust_start = 0.83 + (n_lo - 0.5) * 0.06 + (n_md - 0.5) * 0.030;
            const dust_grad = smooth(dust_start, 0.99, v);
            const dust_veil = dust_grad * (0.64 + 0.36 * n_hi + 0.16 * (fine - 0.5));
            const dust_lip = smooth(dust_start - 0.035, dust_start + 0.045, v) * (1.0 - smooth(dust_start + 0.045, 0.96, v)) * (0.55 + 0.45 * n_hi);
            const ground_ao = smooth(0.87, 1.0, v) * 0.22;

            const mineral = (fine - 0.5) * 0.062 + (grain - 0.5) * 0.046 + (micro - 0.5) * 0.028;
            const pit = smooth(0.88, 0.99, fine) * smooth(0.62, 0.95, grain);
            const cloud = (n_lo - 0.5) * 0.12 + (n_md - 0.5) * 0.06 + (n_hi - 0.5) * 0.03 + board_grain + mineral;
            const slab_var = (hash2(slab_id, 0, 5) - 0.5) * 0.080;
            const edge_wear = std.math.clamp(bev_v * 0.72 + bev_h * 0.68 + tie_ring * 0.18 + dust_lip * 0.28 + smooth(0.76, 0.96, fine) * 0.12, 0.0, 1.0);

            const h = std.math.clamp(
                0.64 + (n_lo - 0.5) * 0.14 + (n_md - 0.5) * 0.07 + mineral * 0.85 - seam_v * 0.54 - seam_h * 0.46 - board_seam * 0.15 - tie_hole * 0.24 - tie_cone * 0.09 - pit * 0.09 + (bev_v + bev_h) * 0.08 + dust_veil * (fine - 0.44) * 0.07,
                0.0,
                1.0,
            );
            const alb_raw = (0.96 + slab_var + cloud) * (1.0 - seam_v * 0.46 - seam_h * 0.38 - board_seam * 0.18 - tie_hole * 0.24 - tie_cone * 0.09 - pit * 0.11 - drip) + edge_wear * 0.085;
            const alb = std.math.clamp(mix(alb_raw, 0.86 + (fine - 0.5) * 0.10, dust_veil * 0.34) * (1.0 - ground_ao * 0.45), 0.26, 1.22);
            const ao = std.math.clamp(1.0 - seam_v * 0.70 - seam_h * 0.58 - board_seam * 0.22 - tie_hole * 0.34 - tie_cone * 0.14 - pit * 0.16 - drip * 0.40 - ground_ao, 0.18, 1.0);
            const rough = std.math.clamp(0.80 - cloud * 0.24 + @max(seam_v, seam_h) * 0.12 + pit * 0.10 - edge_wear * 0.08 + dust_veil * 0.12 + (fine - 0.5) * 0.08, 0.62, 0.95);
            return Sample.mono(h, alb, ao, rough, 0.03, edge_wear, 0.0, bev_v * bev_sign_x * 0.52, bev_h * bev_sign_y * 0.42);
        },

        .concrete_curb => {
            const su = fract(u * 4.0);
            const blk_id: i32 = @intFromFloat(@floor(u * 4.0));
            const du = @min(su, 1.0 - su);
            const joint = smooth(0.013, 0.003, du);
            const joint_bev = smooth(0.036, 0.012, du) * (1.0 - joint);
            const j_sign: f32 = if (su < 0.5) 1.0 else -1.0;

            const top_chamfer = smooth(0.020, 0.068, v) * smooth(0.165, 0.098, v);
            const lip_crest = smooth(0.062, 0.102, v) * smooth(0.155, 0.102, v);
            const tread_lip = smooth(0.048, 0.118, v) * smooth(0.225, 0.130, v);
            const tread_grooves = smooth(0.18, 0.22, v) * smooth(0.36, 0.32, v) * (0.5 + 0.5 * @sin(v * std.math.tau * 22.0));
            const shadow_gap = smooth(0.75, 0.82, v) * smooth(0.95, 0.88, v);
            const bot_dust = smooth(0.60, 0.82, v) * (1.0 - shadow_gap) * (0.35 + 0.65 * n_md);
            const top_dust = smooth(0.24, 0.04, v) * (0.28 + 0.72 * n_hi);

            const blk_var = (hash2(blk_id, 7, 53) - 0.5) * 0.072;
            const honed = (n_lo - 0.5) * 0.09 + (n_md - 0.5) * 0.05 + (fine - 0.5) * 0.055 + (grain - 0.5) * 0.038;
            const pit = smooth(0.88, 0.99, fine) * smooth(0.62, 0.96, grain) * 0.10;
            const wear = std.math.clamp(lip_crest * 0.94 + tread_lip * 0.44 + joint_bev * 0.62 + top_dust * 0.20 + bot_dust * 0.16, 0.0, 1.0);

            const h = std.math.clamp(
                0.60 + tread_lip * 0.22 + top_chamfer * 0.11 - tread_grooves * 0.05 - shadow_gap * 0.50 - joint * 0.40 - pit + honed * 0.30,
                0.0,
                1.0,
            );
            const alb = std.math.clamp(
                (0.97 + blk_var + honed + lip_crest * 0.12 + tread_lip * 0.06 + top_dust * 0.04) * (1.0 - shadow_gap * 0.50 - joint * 0.37 - pit * 0.55) - bot_dust * 0.05,
                0.30,
                1.23,
            );
            const ao = std.math.clamp(1.0 - shadow_gap * 0.66 - joint * 0.58 - tread_grooves * 0.12 - bot_dust * 0.14, 0.20, 1.0);
            const rough = std.math.clamp(0.84 - lip_crest * 0.08 - tread_lip * 0.04 + shadow_gap * 0.06 + bot_dust * 0.05 + (fine - 0.5) * 0.07, 0.74, 0.92);
            return Sample.mono(h, alb, ao, rough, 0.03, wear, 0.0, joint_bev * j_sign * 0.48, top_chamfer * 0.76 - smooth(0.74, 0.80, v) * smooth(0.86, 0.80, v) * 0.44);
        },

        .ruin_concrete => {
            const warp_v = (n_md - 0.5) * 0.072 + (n_hi - 0.5) * 0.024 + (fine - 0.5) * 0.008;
            const warp_u = warp_v * 0.25 + (n_lo - 0.5) * 0.018;
            const c_main = tileCrack(u + warp_u, v + warp_v, 12, 3, 211);
            const c_sub = tileCrack(u - warp_u * 0.7, v + warp_v * 0.8, 28, 7, 353);
            const c_agg = tileCrack(u, v, 64, 16, 467);

            const stress = smooth(0.26, 0.70, tileFbm(u + 0.19, v + 0.33, 8, 2, 191));
            const crack_main = smooth(0.030, 0.0055, c_main.edge) * (0.26 + 0.74 * stress);
            const branch_mask = smooth(0.28, 0.04, c_main.edge) * 0.80 + smooth(0.46, 0.78, n_lo) * 0.44;
            const crack_sub = smooth(0.024, 0.0045, c_sub.edge) * std.math.clamp(branch_mask, 0.0, 1.0) * (0.30 + 0.70 * stress);
            const crack_lip = (smooth(0.072, 0.026, c_main.edge) * (1.0 - crack_main) * (0.26 + 0.74 * stress) + smooth(0.056, 0.022, c_sub.edge) * (1.0 - crack_sub) * 0.55 * branch_mask * (0.30 + 0.70 * stress));

            const spall_field = tileFbm(u, v, 16, 4, 307) + (n_md - 0.5) * 0.24 + (fine - 0.5) * 0.10 + smooth(0.16, 0.02, c_main.edge) * 0.18;
            const spall = smooth(0.59, 0.74, spall_field);
            const spall_rim = smooth(0.52, 0.61, spall_field) * (1.0 - spall);
            const agg_stone = smooth(0.05, 0.20, c_agg.edge) * (0.45 + 0.55 * c_agg.cell);
            const agg_pit = (1.0 - smooth(0.03, 0.13, c_agg.edge)) * spall;

            const edge_chip = smooth(0.20, 0.025, @min(v, 1.0 - v)) * (0.45 + 0.55 * fine);
            const old_seam = smooth(0.0085, 0.0020, @min(fract(u * 2.0), 1.0 - fract(u * 2.0))) * (1.0 - spall) * 0.48;
            const low_dust = smooth(0.83 + (n_lo - 0.5) * 0.06, 0.99, v) * (0.64 + 0.36 * fine);

            const tooth = (fine - 0.5) * 0.11 + (grain - 0.5) * 0.075 + (micro - 0.5) * 0.04;

            const streak_col = tileNoise(u, v * 0.5, 24, 3, 577);
            const rust_streak = smooth(0.66, 0.88, streak_col) * smooth(0.14, 0.72, v) * smooth(0.98, 0.68, v) * (0.4 + 0.6 * n_md) * 0.13;
            const soot_stain = smooth(0.62, 0.88, tileFbm(u + 0.3, v, 16, 4, 643)) * smooth(0.0, 0.55, 1.0 - v) * 0.24;

            const h = std.math.clamp(
                0.72 + (n_lo - 0.5) * 0.18 - crack_main * 0.48 - crack_sub * 0.28 - old_seam * 0.28 - spall * (0.34 - agg_stone * 0.22 + agg_pit * 0.24) + (edge_chip + spall_rim) * 0.16 + crack_lip * 0.10 + tooth * 0.72,
                0.0,
                1.0,
            );
            const base_alb_raw = (0.93 + (n_lo - 0.5) * 0.18 + (n_md - 0.5) * 0.09 + tooth * 0.65 + edge_chip * 0.16 + spall_rim * 0.15 + crack_lip * 0.11) *
                (1.0 - crack_main * 0.44 - crack_sub * 0.28 - old_seam * 0.32 - spall * (0.28 - agg_stone * 0.15 + agg_pit * 0.28) - soot_stain * 0.48);
            const base_alb = mix(base_alb_raw, 0.84 + (fine - 0.5) * 0.11, low_dust * 0.28);
            const alb_r = std.math.clamp(base_alb * (1.0 + rust_streak * 0.30), 0.18, 1.22);
            const alb_g = std.math.clamp(base_alb * (1.0 - rust_streak * 0.16), 0.16, 1.22);
            const alb_b = std.math.clamp(base_alb * (1.0 - rust_streak * 0.44), 0.15, 1.22);
            const ao = std.math.clamp(1.0 - crack_main * 0.60 - crack_sub * 0.38 - spall * 0.34 - agg_pit * 0.42 - old_seam * 0.36 - soot_stain * 0.26 - low_dust * 0.18, 0.14, 1.0);
            const rough = std.math.clamp(0.86 + spall * 0.08 + soot_stain * 0.08 + low_dust * 0.06 - edge_chip * 0.08 + (fine - 0.5) * 0.09 + (grain - 0.5) * 0.06, 0.64, 0.96);
            const wear = std.math.clamp(edge_chip * 0.78 + spall_rim * 0.80 + crack_lip * 0.64, 0.0, 1.0);
            return .{
                .height = h,
                .alb_r = alb_r,
                .alb_g = alb_g,
                .alb_b = alb_b,
                .ao = ao,
                .rough = rough,
                .metal = 0.02,
                .wear = wear,
                .emit = 0.0,
            };
        },

        .fluted_steel => {
            const ribs: f32 = 16.0;
            const ru = fract(u * ribs);
            const rib_id: i32 = @intFromFloat(@floor(u * ribs));

            const ramp_l = smooth(0.13, 0.28, ru);
            const ramp_r = smooth(0.87, 0.72, ru);
            const fin = ramp_l * ramp_r;
            const slope_l = smooth(0.11, 0.18, ru) * smooth(0.30, 0.23, ru);
            const slope_r = smooth(0.70, 0.77, ru) * smooth(0.89, 0.82, ru);
            const arris = smooth(0.22, 0.28, ru) * smooth(0.35, 0.28, ru) + smooth(0.65, 0.72, ru) * smooth(0.78, 0.72, ru);

            const lock_h = smooth(0.052, 0.016, @min(v, 1.0 - v));
            const brush = (tileNoise(u, v, 256, 8, 521) - 0.5) * 0.070 + (tileNoise(u, v, 1024, 32, 547) - 0.5) * 0.048;
            const rib_hash = hash2(rib_id, 3, 601);
            const rib_tint = hash2(rib_id, 9, 617) - 0.5;
            const rib_var = 0.90 + 0.19 * rib_hash;

            const h = std.math.clamp(0.12 + 0.80 * fin - lock_h * 0.34 + brush * 0.12, 0.0, 1.0);
            const base_alb = (0.34 + 0.82 * fin) * rib_var * (1.0 - lock_h * 0.36) + brush * (0.4 + 0.6 * fin);
            const alb_r = std.math.clamp(base_alb * (1.0 + rib_tint * 0.045), 0.20, 1.22);
            const alb_g = std.math.clamp(base_alb * (1.0 + rib_tint * 0.015), 0.20, 1.22);
            const alb_b = std.math.clamp(base_alb * (1.0 - rib_tint * 0.035), 0.20, 1.22);
            const ao = std.math.clamp(mix(0.30, 0.99, fin) - lock_h * 0.34, 0.26, 1.0);
            const rough = std.math.clamp(mix(0.58, 0.27, fin) + brush * 0.35 + (rib_hash - 0.5) * 0.05 + lock_h * 0.20, 0.22, 0.72);
            const metal = std.math.clamp(mix(0.46, 0.78, fin) + (rib_hash - 0.5) * 0.06 - lock_h * 0.24, 0.38, 0.84);
            const wear = std.math.clamp(arris * 0.82 + fin * smooth(0.70, 0.95, n_hi) * 0.12, 0.0, 1.0);
            const anx = (slope_l - slope_r) * 0.74;
            return .{
                .height = h,
                .anx = anx,
                .any = 0.0,
                .alb_r = alb_r,
                .alb_g = alb_g,
                .alb_b = alb_b,
                .ao = ao,
                .rough = rough,
                .metal = metal,
                .wear = wear,
                .emit = 0.0,
            };
        },

        .structural_steel => {
            const su = fract(u * 2.0);
            const du = @min(su, 1.0 - su);
            const dv = @min(v, 1.0 - v);

            const web = smooth(0.09, 0.19, dv);
            const flange = 1.0 - web;
            const flange_fillet = smooth(0.08, 0.14, dv) * smooth(0.22, 0.14, dv);
            const fl_sign: f32 = if (v < 0.5) -1.0 else 1.0;

            const plate = smooth(0.115, 0.098, du);
            const plate_edge = smooth(0.126, 0.105, du) * (1.0 - plate);
            const seam = smooth(0.011, 0.003, du);
            const stiffener = smooth(0.024, 0.012, @abs(su - 0.5)) * web;

            const rx1 = (@abs(du - 0.056)) * 4.0;
            const ry_row = @min(@abs(v - 0.24), @min(@abs(v - 0.50), @abs(v - 0.76)));
            const d_rivet = @sqrt(rx1 * rx1 + ry_row * ry_row);
            const rivet = smooth(0.058, 0.022, d_rivet) * plate;
            const rivet_halo = smooth(0.082, 0.052, d_rivet) * (1.0 - rivet) * plate;

            const fu_riv = fract(u * 12.0) - 0.5;
            const fv_riv = @min(@abs(v - 0.075), @abs(v - 0.925));
            const d_friv = @sqrt(fu_riv * fu_riv * 0.44 + fv_riv * fv_riv);
            const f_rivet = smooth(0.042, 0.016, d_friv) * flange;

            const roll_streak = (tileNoise(u, v, 8, 96, 709) - 0.5) * 0.12 + (tileNoise(u, v, 32, 224, 733) - 0.5) * 0.065 + (fine - 0.5) * 0.045;
            const bolt_all = @max(rivet, f_rivet);

            const h = std.math.clamp(
                0.48 + flange * 0.24 + plate * 0.12 + stiffener * 0.16 + bolt_all * 0.26 - seam * 0.40 + roll_streak * 0.16,
                0.0,
                1.0,
            );
            const alb = std.math.clamp(
                (0.92 + roll_streak + flange * 0.09 + plate * 0.05 + bolt_all * 0.16 + stiffener * 0.06) * (1.0 - seam * 0.50 - plate_edge * 0.22 - rivet_halo * 0.24),
                0.28,
                1.24,
            );
            const ao = std.math.clamp(1.0 - seam * 0.62 - plate_edge * 0.34 - rivet_halo * 0.32 - flange_fillet * 0.16, 0.22, 1.0);
            const rough = std.math.clamp(0.43 + roll_streak * 0.36 - flange * 0.05 - bolt_all * 0.09 + seam * 0.14, 0.34, 0.56);
            const metal = std.math.clamp(0.80 + bolt_all * 0.08 + flange * 0.04 - seam * 0.28 - (n_lo - 0.5) * 0.08, 0.62, 0.90);
            const wear = std.math.clamp(flange_fillet * 0.55 + flange * 0.28 + bolt_all * 0.72 + plate_edge * 0.32 + stiffener * 0.38, 0.0, 1.0);
            return Sample.mono(h, alb, ao, rough, metal, wear, 0.0, 0.0, flange_fillet * fl_sign * 0.42);
        },

        .industrial_pipe => {
            const su = fract(u * 2.0);
            const ring_d = @min(@abs(su - 0.12), @abs(su - 0.88));
            const flange = smooth(0.054, 0.032, ring_d);
            const flange_gasket = smooth(0.008, 0.002, ring_d);
            const flange_grime = smooth(0.110, 0.050, ring_d) * (1.0 - flange);

            const bolt_v = fract(v * 8.0) - 0.5;
            const bolt_u = (@abs(ring_d - 0.022)) * 4.0;
            const bolt = smooth(0.18, 0.06, @sqrt(bolt_u * bolt_u * 4.5 + bolt_v * bolt_v)) * flange;

            const bellows_mask = smooth(0.23, 0.27, su) * smooth(0.48, 0.44, su);
            const b_phase = su * std.math.tau * 20.0;
            const corrug = 0.5 + 0.5 * @sin(b_phase);
            const corrug_slope = @cos(b_phase) * bellows_mask * 0.55;

            const weld_d = @abs(su - 0.68);
            const weld = smooth(0.016, 0.005, weld_d) * (0.75 + 0.25 * @sin(v * std.math.tau * 28.0));

            const axial_brush = (tileNoise(u, v, 16, 160, 797) - 0.5) * 0.11 + (fine - 0.5) * 0.05;
            const grime = (n_lo - 0.5) * 0.12 + flange_grime * 0.36;

            const h = std.math.clamp(
                0.46 + flange * 0.34 - flange_gasket * 0.26 + bolt * 0.18 + weld * 0.15 + bellows_mask * (corrug * 0.28 - 0.10) + axial_brush * 0.14,
                0.0,
                1.0,
            );
            const alb = std.math.clamp(
                (0.92 + axial_brush + flange * 0.14 + bolt * 0.12 + weld * 0.08) * (1.0 - flange_gasket * 0.45 - flange_grime * 0.36 - bellows_mask * (1.0 - corrug) * 0.38 - (n_lo - 0.5) * 0.10),
                0.24,
                1.22,
            );
            const ao = std.math.clamp(1.0 - flange_grime * 0.52 - flange_gasket * 0.56 - bellows_mask * (1.0 - corrug) * 0.50, 0.22, 1.0);
            const rough = std.math.clamp(0.38 - flange * 0.10 - bolt * 0.06 + grime * 0.34 + bellows_mask * (1.0 - corrug) * 0.18 + axial_brush * 0.30, 0.20, 0.78);
            const metal = std.math.clamp(0.72 + flange * 0.14 + bolt * 0.08 - flange_grime * 0.28 - bellows_mask * (1.0 - corrug) * 0.18, 0.34, 0.90);
            const wear = std.math.clamp(flange * 0.48 + bolt * 0.70 + bellows_mask * smooth(0.68, 0.96, corrug) * 0.45 + weld * 0.35, 0.0, 1.0);
            return Sample.mono(h, alb, ao, rough, metal, wear, 0.0, corrug_slope, 0.0);
        },

        .tech_panel => {
            const su = fract(u * 2.0);
            const du = @min(su, 1.0 - su);
            const dv = @min(v, 1.0 - v);

            const outer_seam = @max(smooth(0.012, 0.003, du), smooth(0.048, 0.014, dv));
            const outer_bev = @max(smooth(0.032, 0.012, du), smooth(0.10, 0.045, dv)) * (1.0 - outer_seam);

            const h_dx = @abs(su - 0.28);
            const h_dy = @abs(v - 0.50);
            const hatch_in = smooth(0.185, 0.172, h_dx) * smooth(0.34, 0.30, h_dy);
            const hatch_gasket = smooth(0.200, 0.184, h_dx) * smooth(0.37, 0.33, h_dy) * (1.0 - hatch_in);
            const hatch_bev = smooth(0.220, 0.196, h_dx) * smooth(0.41, 0.36, h_dy) * (1.0 - hatch_in) * (1.0 - hatch_gasket);
            const latch = smooth(0.038, 0.026, @abs(su - 0.41)) * smooth(0.09, 0.05, h_dy) * hatch_in;

            const fx_h = (@abs(h_dx - 0.155)) * 4.0;
            const fy_h = @abs(h_dy - 0.255);
            const d_fast_h = @sqrt(fx_h * fx_h + fy_h * fy_h);
            const l_dx = @abs(su - 0.72);
            const fx_l = (@abs(l_dx - 0.185)) * 4.0;
            const fy_l = @abs(h_dy - 0.34);
            const d_fast_l = @sqrt(fx_l * fx_l + fy_l * fy_l);
            const d_fast = @min(d_fast_h, d_fast_l);
            const fast_dimple = smooth(0.036, 0.014, d_fast);
            const fast_rim = smooth(0.056, 0.034, d_fast) * (1.0 - fast_dimple);

            const vent_frame = smooth(0.175, 0.158, l_dx) * smooth(0.35, 0.31, h_dy);
            const vent_zone = smooth(0.155, 0.142, l_dx) * smooth(0.30, 0.26, h_dy);
            const lv = fract(v * 16.0);
            const louver_slat = smooth(0.20, 0.38, lv) * smooth(0.95, 0.80, lv);
            const louver_slot = vent_zone * (1.0 - louver_slat);
            const louver_slope = vent_zone * louver_slat * 0.56;

            const anoz = (n_lo - 0.5) * 0.065 + (fine - 0.5) * 0.042 + (grain - 0.5) * 0.030;
            const h = std.math.clamp(
                0.72 - outer_seam * 0.42 - hatch_in * 0.14 - hatch_gasket * 0.34 - latch * 0.22 - fast_dimple * 0.26 - louver_slot * 0.44 + louver_slat * vent_zone * 0.08 + (vent_frame - vent_zone) * 0.06 + anoz * 0.20,
                0.0,
                1.0,
            );
            const alb = std.math.clamp(
                (0.96 + anoz - hatch_in * 0.10 + fast_rim * 0.14 + louver_slat * vent_zone * 0.08) * (1.0 - outer_seam * 0.48 - hatch_gasket * 0.52 - latch * 0.45 - fast_dimple * 0.46 - louver_slot * 0.62),
                0.20,
                1.20,
            );
            const ao = std.math.clamp(1.0 - outer_seam * 0.60 - hatch_gasket * 0.64 - latch * 0.54 - fast_dimple * 0.52 - louver_slot * 0.72 - hatch_in * 0.08, 0.18, 1.0);
            const rough = std.math.clamp(0.52 + hatch_in * 0.08 + hatch_gasket * 0.30 + louver_slot * 0.28 - fast_rim * 0.24 - louver_slat * vent_zone * 0.18 - outer_bev * 0.10, 0.22, 0.86);
            const metal = std.math.clamp(0.48 + fast_rim * 0.34 + louver_slat * vent_zone * 0.28 + outer_bev * 0.16 - hatch_gasket * 0.42 - louver_slot * 0.32, 0.08, 0.86);
            const wear = std.math.clamp(outer_bev * 0.54 + hatch_bev * 0.52 + fast_rim * 0.72 + (vent_frame - vent_zone) * 0.48 + louver_slat * vent_zone * smooth(0.68, 0.86, lv) * 0.45, 0.0, 1.0);
            return Sample.mono(h, alb, ao, rough, metal, wear, 0.0, 0.0, louver_slope);
        },

        .glass_cove => {
            const su = fract(u * 2.0);
            const is_cove = smooth(0.69, 0.73, v);
            const m_outer = smooth(0.032, 0.011, @min(su, 1.0 - su));
            const m_mid = smooth(0.018, 0.006, @abs(su - 0.5));
            const m_top = smooth(0.048, 0.018, v);
            const m_sill = smooth(0.042, 0.014, @abs(v - 0.69));
            const frame = std.math.clamp(@max(@max(m_outer, m_mid), @max(m_top, m_sill)), 0.0, 1.0) * (1.0 - is_cove);
            const pane_bevel = std.math.clamp(smooth(0.054, 0.028, @min(su, 1.0 - su)) + smooth(0.034, 0.016, @abs(su - 0.5)), 0.0, 1.0) * (1.0 - frame) * (1.0 - is_cove);

            const led_d = @abs(v - 0.845);
            const led = smooth(0.052, 0.015, led_d);
            const led_halo = smooth(0.115, 0.042, led_d) * (1.0 - led) * is_cove;
            const trough = is_cove * (1.0 - led);

            const glass_var = (n_lo - 0.5) * 0.06 + (n_hi - 0.5) * 0.02;
            const h = std.math.clamp(0.54 + frame * 0.34 - trough * 0.42 + led * 0.10, 0.0, 1.0);
            const glass_alb = 0.38 + glass_var + pane_bevel * 0.14;
            const frame_alb = 0.96 + (tileNoise(u, v, 128, 16, 863) - 0.5) * 0.08;
            const cove_alb = 0.26 + 0.94 * led + 0.28 * led_halo;
            const alb = std.math.clamp(mix(mix(glass_alb, frame_alb, frame), cove_alb, is_cove), 0.20, 1.24);
            const ao = std.math.clamp(1.0 - trough * 0.66 - pane_bevel * 0.16, 0.24, 1.0);
            const rough = mix(mix(0.055, 0.26, frame), mix(0.42, 0.14, led), is_cove);
            const metal = mix(mix(0.18, 0.80, frame), mix(0.22, 0.06, led), is_cove);
            const wear = std.math.clamp(frame * 0.62 + pane_bevel * 0.38, 0.0, 1.0);
            return Sample.mono(h, alb, ao, rough, metal, wear, led, 0.0, (m_sill * 0.35 - led_halo * 0.25));
        },
    }
}

fn u8f(x: f32) u8 {
    return @intFromFloat(@round(std.math.clamp(x, 0.0, 1.0) * 255.0));
}

fn mipOffsets(offsets: *[mips]usize) usize {
    var total: usize = 0;
    for (0..mips) |m| {
        offsets[m] = total;
        const s = size >> @intCast(m);
        total += @as(usize, s) * @as(usize, s) * layers * 4;
    }
    return total;
}

const BandCtx = struct {
    heights: []f32,
    anx_buf: []f32,
    any_buf: []f32,
    nrm_a: [][3]f32,
    l0: []u8,
    l1: []u8,
    l2: []u8,
    next_band: *std.atomic.Value(usize),
};

fn bakeBand(ctx: *const BandCtx, bi: usize) void {
    const w: usize = size;
    const band_h: usize = w / band_count;
    const band: Band = @enumFromInt(bi);
    const y0 = bi * band_h;
    const y1 = y0 + band_h - 1;
    for (0..band_h) |ly| {
        const y = y0 + ly;
        const fv = (@as(f32, @floatFromInt(ly)) + 0.5) / @as(f32, @floatFromInt(band_h));
        for (0..w) |x| {
            const fu = (@as(f32, @floatFromInt(x)) + 0.5) / @as(f32, @floatFromInt(w));
            const sm = evalBand(band, fu, fv);
            const idx = y * w + x;
            ctx.heights[idx] = sm.height;
            ctx.anx_buf[idx] = sm.anx;
            ctx.any_buf[idx] = sm.any;
            const o = idx * 4;
            ctx.l0[o + 0] = u8f(sm.alb_r / 1.25);
            ctx.l0[o + 1] = u8f(sm.alb_g / 1.25);
            ctx.l0[o + 2] = u8f(sm.alb_b / 1.25);
            ctx.l0[o + 3] = u8f(sm.emit);
            ctx.l1[o + 2] = u8f(sm.height);
            ctx.l1[o + 3] = u8f(1.0 - sm.ao);
            ctx.l2[o + 0] = u8f(sm.ao);
            ctx.l2[o + 1] = u8f(sm.rough);
            ctx.l2[o + 2] = u8f(sm.metal);
            ctx.l2[o + 3] = u8f(sm.wear);
        }
    }
    const strength = bandSobelStrength(band);
    for (y0..y1 + 1) |y| {
        const ym = if (y > y0) y - 1 else y0;
        const yp = if (y < y1) y + 1 else y1;
        for (0..w) |x| {
            const xm = (x + w - 1) & (w - 1);
            const xp = (x + 1) & (w - 1);
            const tl = ctx.heights[ym * w + xm];
            const tc = ctx.heights[ym * w + x];
            const tr = ctx.heights[ym * w + xp];
            const ml = ctx.heights[y * w + xm];
            const mr = ctx.heights[y * w + xp];
            const bl = ctx.heights[yp * w + xm];
            const bc = ctx.heights[yp * w + x];
            const br = ctx.heights[yp * w + xp];
            const idx = y * w + x;
            const dx = ((tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)) * 0.25 * strength + ctx.anx_buf[idx];
            const dy = ((bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)) * 0.25 * strength + ctx.any_buf[idx];
            const inv = 1.0 / @sqrt(dx * dx + dy * dy + 1.0);
            const nx = -dx * inv;
            const ny = -dy * inv;
            const nz = inv;
            ctx.nrm_a[idx] = .{ nx, ny, nz };
            const o = idx * 4;
            ctx.l1[o + 0] = u8f(nx * 0.5 + 0.5);
            ctx.l1[o + 1] = u8f(ny * 0.5 + 0.5);
        }
    }
}

const BandWorker = struct {
    ctx: *const BandCtx,
    fn run(self: BandWorker) void {
        while (true) {
            const bi = self.ctx.next_band.fetchAdd(1, .monotonic);
            if (bi >= band_count) return;
            bakeBand(self.ctx, bi);
        }
    }
};

const MipCtx = struct {
    src0: []const u8,
    src1: []const u8,
    src2: []const u8,
    dst0: []u8,
    dst1: []u8,
    dst2: []u8,
    cur_nrm: []const [3]f32,
    nxt_nrm: [][3]f32,
    ps: usize,
    cs: usize,
    next_row: *std.atomic.Value(usize),
};

fn downsampleRows(ctx: *const MipCtx, y_lo: usize, y_hi: usize) void {
    const ps = ctx.ps;
    const cs = ctx.cs;
    for (y_lo..y_hi) |y| for (0..cs) |x| {
        const idx00 = (y * 2) * ps + x * 2;
        const idx10 = idx00 + 1;
        const idx01 = (y * 2 + 1) * ps + x * 2;
        const idx11 = idx01 + 1;
        const p00 = idx00 * 4;
        const p10 = idx10 * 4;
        const p01 = idx01 * 4;
        const p11 = idx11 * 4;
        const d_idx = y * cs + x;
        const d = d_idx * 4;

        for (0..4) |ch| {
            ctx.dst0[d + ch] = @intCast((@as(u32, ctx.src0[p00 + ch]) + ctx.src0[p10 + ch] + ctx.src0[p01 + ch] + ctx.src0[p11 + ch] + 2) >> 2);
        }

        const n00 = ctx.cur_nrm[idx00];
        const n10 = ctx.cur_nrm[idx10];
        const n01 = ctx.cur_nrm[idx01];
        const n11 = ctx.cur_nrm[idx11];
        const ax = (n00[0] + n10[0] + n01[0] + n11[0]) * 0.25;
        const ay = (n00[1] + n10[1] + n01[1] + n11[1]) * 0.25;
        const az = (n00[2] + n10[2] + n01[2] + n11[2]) * 0.25;
        const avg_len = @sqrt(ax * ax + ay * ay + az * az);
        var rx: f32 = 0.0;
        var ry: f32 = 0.0;
        var rz: f32 = 1.0;
        if (avg_len > 1e-5) {
            const inv = 1.0 / avg_len;
            rx = ax * inv;
            ry = ay * inv;
            rz = @max(az * inv, 0.05);
            const r_inv = 1.0 / @sqrt(rx * rx + ry * ry + rz * rz);
            rx *= r_inv;
            ry *= r_inv;
            rz *= r_inv;
        }
        ctx.nxt_nrm[d_idx] = .{ rx, ry, rz };
        ctx.dst1[d + 0] = u8f(rx * 0.5 + 0.5);
        ctx.dst1[d + 1] = u8f(ry * 0.5 + 0.5);
        ctx.dst1[d + 2] = @intCast((@as(u32, ctx.src1[p00 + 2]) + ctx.src1[p10 + 2] + ctx.src1[p01 + 2] + ctx.src1[p11 + 2] + 2) >> 2);
        ctx.dst1[d + 3] = @intCast((@as(u32, ctx.src1[p00 + 3]) + ctx.src1[p10 + 3] + ctx.src1[p01 + 3] + ctx.src1[p11 + 3] + 2) >> 2);

        ctx.dst2[d + 0] = @intCast((@as(u32, ctx.src2[p00 + 0]) + ctx.src2[p10 + 0] + ctx.src2[p01 + 0] + ctx.src2[p11 + 0] + 2) >> 2);
        const r_avg = @as(f32, @floatFromInt(@as(u32, ctx.src2[p00 + 1]) + ctx.src2[p10 + 1] + ctx.src2[p01 + 1] + ctx.src2[p11 + 1])) / (4.0 * 255.0);
        const toksvig = std.math.clamp((1.0 - avg_len) * 0.42, 0.0, 0.24);
        ctx.dst2[d + 1] = u8f(@sqrt(r_avg * r_avg + toksvig));
        ctx.dst2[d + 2] = @intCast((@as(u32, ctx.src2[p00 + 2]) + ctx.src2[p10 + 2] + ctx.src2[p01 + 2] + ctx.src2[p11 + 2] + 2) >> 2);
        ctx.dst2[d + 3] = @intCast((@as(u32, ctx.src2[p00 + 3]) + ctx.src2[p10 + 3] + ctx.src2[p01 + 3] + ctx.src2[p11 + 3] + 2) >> 2);
    };
}

const MipWorker = struct {
    ctx: *const MipCtx,
    fn run(self: MipWorker) void {
        while (true) {
            const y0 = self.ctx.next_row.fetchAdd(32, .monotonic);
            if (y0 >= self.ctx.cs) return;
            downsampleRows(self.ctx, y0, @min(y0 + 32, self.ctx.cs));
        }
    }
};

pub fn build(gpa: std.mem.Allocator) !Atlas {
    var offsets: [mips]usize = undefined;
    const total = mipOffsets(&offsets);
    const data = try gpa.alloc(u8, total);
    errdefer gpa.free(data);

    const w: usize = size;
    const heights = try gpa.alloc(f32, w * w);
    defer gpa.free(heights);
    const anx_buf = try gpa.alloc(f32, w * w);
    defer gpa.free(anx_buf);
    const any_buf = try gpa.alloc(f32, w * w);
    defer gpa.free(any_buf);

    const nrm_a = try gpa.alloc([3]f32, w * w);
    defer gpa.free(nrm_a);
    const nrm_b = try gpa.alloc([3]f32, (w / 2) * (w / 2));
    defer gpa.free(nrm_b);

    const layer_bytes = w * w * 4;
    const l0 = data[0..layer_bytes];
    const l1 = data[layer_bytes .. 2 * layer_bytes];
    const l2 = data[2 * layer_bytes .. 3 * layer_bytes];

    const cpu_n = std.Thread.getCpuCount() catch 4;
    const nt: usize = @max(1, @min(cpu_n, band_count));

    var next_band = std.atomic.Value(usize).init(0);
    const bctx: BandCtx = .{
        .heights = heights,
        .anx_buf = anx_buf,
        .any_buf = any_buf,
        .nrm_a = nrm_a,
        .l0 = l0,
        .l1 = l1,
        .l2 = l2,
        .next_band = &next_band,
    };
    {
        var threads: [band_count]?std.Thread = @splat(null);
        for (1..nt) |ti| {
            threads[ti] = std.Thread.spawn(.{}, BandWorker.run, .{BandWorker{ .ctx = &bctx }}) catch null;
        }
        BandWorker.run(.{ .ctx = &bctx });
        for (threads[1..nt]) |h| if (h) |th| th.join();
    }

    var cur_nrm: [][3]f32 = nrm_a;
    var nxt_nrm: [][3]f32 = nrm_b;
    for (1..mips) |m| {
        const ps: usize = size >> @intCast(m - 1);
        const cs: usize = size >> @intCast(m);
        const p_stride = ps * ps * 4;
        const c_stride = cs * cs * 4;
        var next_row = std.atomic.Value(usize).init(0);
        const mctx: MipCtx = .{
            .src0 = data[offsets[m - 1] + 0 * p_stride ..][0..p_stride],
            .src1 = data[offsets[m - 1] + 1 * p_stride ..][0..p_stride],
            .src2 = data[offsets[m - 1] + 2 * p_stride ..][0..p_stride],
            .dst0 = data[offsets[m] + 0 * c_stride ..][0..c_stride],
            .dst1 = data[offsets[m] + 1 * c_stride ..][0..c_stride],
            .dst2 = data[offsets[m] + 2 * c_stride ..][0..c_stride],
            .cur_nrm = cur_nrm,
            .nxt_nrm = nxt_nrm,
            .ps = ps,
            .cs = cs,
            .next_row = &next_row,
        };
        if (cs >= 256 and nt > 1) {
            var threads: [band_count]?std.Thread = @splat(null);
            for (1..nt) |ti| {
                threads[ti] = std.Thread.spawn(.{}, MipWorker.run, .{MipWorker{ .ctx = &mctx }}) catch null;
            }
            MipWorker.run(.{ .ctx = &mctx });
            for (threads[1..nt]) |h| if (h) |th| th.join();
        } else {
            downsampleRows(&mctx, 0, cs);
        }
        const swap = cur_nrm;
        cur_nrm = nxt_nrm;
        nxt_nrm = swap;
    }

    return .{ .data = data, .offsets = offsets };
}
