const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;
const GameBone = hs.GameBone;
const v3 = mu.v3;

pub const GarmentCtx = struct {
    chest_rx: f32,
    chest_rz: f32,
    waist_rx: f32,
    waist_rz: f32,
    y_waist: f32,
    y_under: f32,
    y_bust: f32,
    y_clav: f32,
    sh_l: Vec3,
    sh_r: Vec3,
    kn_l: Vec3,
    ak_l: Vec3,
    kn_r: Vec3,
    ak_r: Vec3,
    st: [7]mu.PartStyle,
};

fn addChestArmor(out: *BakeMesh, c: GarmentCtx, cx_k: f32, rx: [2]f32, rz: [2]f32, dy_u: f32, dy_c: f32, st_p: mu.PartStyle, gx_k: f32, g_dy: f32, g_sz: [3]f32) !void {
    try mu.addOctPrism(out, v3(c.chest_rx * cx_k, c.y_under + dy_u, 0), v3(c.chest_rx * (cx_k + 0.08), c.y_clav + dy_c, 0), .{ c.chest_rx * rx[0], c.chest_rz * rz[0] }, .{ c.chest_rx * rx[1], c.chest_rz * rz[1] }, 6, st_p, .chest);
    try mu.addBox(out, v3(c.chest_rx * gx_k, c.y_bust + g_dy, 0), v3(1, 0, 0), v3(0, 1, 0), g_sz, c.st[6], .chest);
}

fn addShSpiked(out: *BakeMesh, sh: Vec3, o0: Vec3, o1: Vec3, r0: [2]f32, r1: [2]f32, st_c: mu.PartStyle, s0: Vec3, s1: Vec3, sr0: [2]f32, sr1: [2]f32, st_s: mu.PartStyle, b: GameBone) !void {
    try mu.addOctPrism(out, sh.add(o0), sh.add(o1), r0, r1, 6, st_c, b);
    try mu.addOctPrism(out, sh.add(s0), sh.add(s1), sr0, sr1, 4, st_s, b);
}

pub fn buildExtraOutfit(out: *BakeMesh, outfit: hs.OutfitStyle, c: GarmentCtx) !void {
    const s = c.st;
    switch (outfit) {
        .agile_riven => {
            try mu.addBox(out, v3(c.chest_rx * 0.96, c.y_bust, -0.04), v3(1, 0, 0), v3(0, 0.85, 0.52).norm(), .{ 0.014, 0.14, 0.032 }, s[5], .chest);
            try mu.addBox(out, v3(c.chest_rx * 0.99, c.y_bust + 0.02, 0.02), v3(1, 0, 0), v3(0, 1, 0), .{ 0.016, 0.032, 0.026 }, s[6], .chest);
            try addShSpiked(out, v3(c.sh_l.x, c.sh_l.y + 0.025, c.sh_l.z - 0.025), v3(0, 0, 0), v3(0, 0.055, -0.04), .{ 0.100, 0.105 }, .{ 0.065, 0.068 }, s[3], v3(0, 0.045, -0.035), v3(-0.02, 0.105, -0.085), .{ 0.030, 0.016 }, .{ 0.006, 0.006 }, s[6], .shell_l);
            const s1 = v3(-c.chest_rx * 1.10, c.y_clav + 0.10, 0.16);
            try mu.addOctPrism(out, v3(-c.chest_rx * 1.08, c.y_waist - 0.06, -0.14), s1, .{ 0.024, 0.012 }, .{ 0.020, 0.010 }, 4, s[2], .chest);
            try mu.addBox(out, s1, v3(-1, 0, 0), v3(0, 1, 0), .{ 0.012, 0.032, 0.020 }, s[5], .chest);
        },
        .duelist_fiora => {
            try addChestArmor(out, c, 0.72, .{ 0.20, 0.15 }, .{ 0.72, 0.62 }, 0.0, -0.01, s[1], 0.96, 0.02, .{ 0.014, 0.044, 0.018 });
            const p_l = v3(c.sh_l.x, c.sh_l.y + 0.022, c.sh_l.z - 0.02);
            try mu.addOctPrism(out, p_l, p_l.add(v3(0, 0.045, -0.05)), .{ 0.105, 0.115 }, .{ 0.072, 0.080 }, 6, s[5], .shell_l);
            try mu.addBox(out, v3(c.sh_r.x, c.sh_r.y + 0.03, c.sh_r.z), v3(1, 0, 0), v3(0, 1, 0), .{ 0.042, 0.014, 0.042 }, s[5], .shell_r);
        },
        .dancer_irelia => {
            try mu.addOctPrism(out, v3(c.sh_l.x + 0.01, c.y_clav + 0.01, c.sh_l.z), v3(c.sh_l.x + 0.01, c.y_clav + 0.045, c.sh_l.z - 0.02), .{ 0.095, 0.090 }, .{ 0.070, 0.065 }, 6, s[1], .shell_l);
            try mu.addOctPrism(out, v3(c.sh_r.x + 0.01, c.y_clav + 0.01, c.sh_r.z), v3(c.sh_r.x + 0.01, c.y_clav + 0.045, c.sh_r.z + 0.02), .{ 0.088, 0.085 }, .{ 0.065, 0.060 }, 6, s[1], .shell_r);
            for ([6]f32{ 2.15, 2.55, 2.95, 3.35, 3.75, 4.15 }, 0..) |ang, si| {
                const sc = v3(@cos(ang) * 0.36 - 0.04, c.y_bust + 0.05 + @sin(@as(f32, @floatFromInt(si)) * 1.4) * 0.06, @sin(ang) * 0.36);
                const out_n = v3(@cos(ang), 0.25, @sin(ang)).norm();
                const sb: GameBone = @fromBackingInt(@intCast(@backingInt(GameBone.shell0) + si));
                try mu.addOctPrism(out, sc.add(v3(0, -0.14, 0)), sc.add(v3(-0.04, 0.16, 0)), .{ 0.012, 0.046 }, .{ 0.005, 0.012 }, 4, s[3], sb);
                try mu.addBox(out, sc.add(out_n.mul(0.01)), out_n, v3(0, 1, 0), .{ 0.006, 0.08, 0.012 }, s[6], sb);
            }
        },
        .wire_camille => {
            try mu.addBox(out, v3(c.chest_rx * 0.96, c.y_bust + 0.01, 0), v3(1, 0, 0), v3(0, 1, 0), .{ 0.014, 0.030, 0.022 }, s[6], .chest);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                const sp_c = v3(0.0, c.y_waist - 0.03, sd * (c.waist_rz + 0.055));
                try mu.addOctPrism(out, sp_c.add(v3(0, 0, -sd * 0.025)), sp_c.add(v3(0, 0, sd * 0.025)), .{ 0.058, 0.058 }, .{ 0.048, 0.048 }, 8, s[4], .hips);
                try mu.addBox(out, sp_c.add(v3(0, 0, sd * 0.028)), v3(0, 0, sd), v3(0, 1, 0), .{ 0.010, 0.022, 0.022 }, s[6], .hips);
            }
            for ([2]struct { kn: Vec3, ak: Vec3, b: GameBone, sd: f32 }{ .{ .kn = c.kn_l, .ak = c.ak_l, .b = .shin_l, .sd = -1 }, .{ .kn = c.kn_r, .ak = c.ak_r, .b = .shin_r, .sd = 1 } }) |sh| {
                const bs = sh.ak.add(sh.kn.sub(sh.ak).mul(0.55)).add(v3(-0.02, 0.06, sh.sd * 0.04));
                const bt = sh.ak.add(v3(-0.18, 0.03, sh.sd * 0.06));
                try mu.addOctPrism(out, bs, bt, .{ 0.028, 0.010 }, .{ 0.004, 0.004 }, 4, s[5], sh.b);
                try mu.addOctPrism(out, bs.add(v3(0.01, -0.02, 0)), bt.add(v3(-0.01, -0.01, 0)), .{ 0.010, 0.012 }, .{ 0.003, 0.003 }, 4, s[6], sh.b);
            }
        },
        .warlord_aatrox => {
            try addChestArmor(out, c, 0.74, .{ 0.22, 0.17 }, .{ 0.72, 0.58 }, 0.0, -0.02, s[3], 0.99, 0.01, .{ 0.016, 0.042, 0.028 });
            try addShSpiked(out, v3(c.sh_l.x, c.sh_l.y + 0.032, c.sh_l.z - 0.035), v3(0, -0.02, 0.02), v3(0, 0.055, -0.04), .{ 0.125, 0.135 }, .{ 0.082, 0.092 }, s[3], v3(0, 0.04, -0.06), v3(-0.04, 0.21, -0.17), .{ 0.028, 0.016 }, .{ 0.005, 0.005 }, s[5], .shell_l);
            const sc_r = v3(c.sh_r.x, c.sh_r.y + 0.025, c.sh_r.z + 0.02);
            try mu.addOctPrism(out, sc_r.add(v3(0, -0.01, -0.01)), sc_r.add(v3(0, 0.032, 0.02)), .{ 0.072, 0.072 }, .{ 0.050, 0.050 }, 6, s[3], .shell_r);
        },
        .heavy_darius => {
            try addChestArmor(out, c, 0.72, .{ 0.24, 0.19 }, .{ 0.82, 0.70 }, 0.0, -0.02, s[3], 1.00, 0.0, .{ 0.016, 0.040, 0.032 });
            const p_l = v3(c.sh_l.x, c.sh_l.y + 0.036, c.sh_l.z - 0.045);
            try mu.addOctPrism(out, p_l.add(v3(0, -0.02, 0.02)), p_l.add(v3(0, 0.075, -0.05)), .{ 0.145, 0.155 }, .{ 0.095, 0.105 }, 6, s[3], .shell_l);
            for ([3]f32{ -0.07, 0.0, 0.07 }) |dx| {
                const sp0 = p_l.add(v3(dx, 0.05, -0.06));
                try mu.addOctPrism(out, sp0, sp0.add(v3(dx * 0.4, 0.12, -0.09)), .{ 0.022, 0.018 }, .{ 0.004, 0.004 }, 4, s[5], .shell_l);
            }
            const p_r = v3(c.sh_r.x, c.sh_r.y + 0.025, c.sh_r.z + 0.02);
            try mu.addOctPrism(out, p_r, p_r.add(v3(0, 0.038, 0.02)), .{ 0.080, 0.080 }, .{ 0.055, 0.055 }, 6, s[3], .shell_r);
        },
        .overlord_mordekaiser => {
            try addChestArmor(out, c, 0.72, .{ 0.24, 0.20 }, .{ 0.82, 0.74 }, -0.02, -0.01, s[3], 1.00, 0.0, .{ 0.018, 0.045, 0.028 });
            try addShSpiked(out, v3(c.sh_l.x, c.sh_l.y + 0.04, c.sh_l.z - 0.04), v3(0, 0, 0), v3(0, 0.085, -0.055), .{ 0.135, 0.140 }, .{ 0.085, 0.090 }, s[3], v3(0, 0.06, -0.05), v3(-0.04, 0.19, -0.14), .{ 0.026, 0.018 }, .{ 0.005, 0.005 }, s[5], .shell_l);
            try addShSpiked(out, v3(c.sh_r.x, c.sh_r.y + 0.035, c.sh_r.z + 0.03), v3(0, 0, 0), v3(0, 0.060, 0.04), .{ 0.105, 0.110 }, .{ 0.068, 0.072 }, s[3], v3(0, 0.045, 0.04), v3(-0.02, 0.135, 0.10), .{ 0.022, 0.014 }, .{ 0.005, 0.005 }, s[5], .shell_r);
        },
        .beast_volibear => {
            try addChestArmor(out, c, 0.72, .{ 0.22, 0.18 }, .{ 0.80, 0.68 }, 0.0, -0.02, s[3], 0.99, 0.0, .{ 0.018, 0.042, 0.042 });
            for ([2]struct { sh: Vec3, b: GameBone, sd: f32, k: f32 }{ .{ .sh = c.sh_l, .b = .shell_l, .sd = -1, .k = 1.15 }, .{ .sh = c.sh_r, .b = .shell_r, .sd = 1, .k = 0.82 } }) |tt| {
                try addShSpiked(out, v3(tt.sh.x, tt.sh.y + 0.03, tt.sh.z + tt.sd * 0.035), v3(0, 0, 0), v3(0, 0.06 * tt.k, tt.sd * 0.04), .{ 0.115 * tt.k, 0.120 * tt.k }, .{ 0.075 * tt.k, 0.080 * tt.k }, s[3], v3(-0.02, 0.04 * tt.k, tt.sd * 0.04), v3(-0.06, 0.21 * tt.k, tt.sd * 0.13 * tt.k), .{ 0.028 * tt.k, 0.018 * tt.k }, .{ 0.005, 0.005 }, s[6], tt.b);
            }
        },
        .sett_coat => {
            for ([2]f32{ -0.055, 0.055 }) |dz| try mu.addBox(out, v3(c.chest_rx * 0.94, c.y_bust - 0.02, dz), v3(1, 0, 0), v3(0, 1, 0), .{ 0.018, 0.14, 0.028 }, s[5], .chest);
            try mu.addBox(out, v3(c.waist_rx * 1.15, c.y_waist + 0.01, 0), v3(1, 0, 0), v3(0, 1, 0), .{ 0.022, 0.048, 0.060 }, s[6], .spine);
            const f_l = v3(c.sh_l.x, c.sh_l.y + 0.038, c.sh_l.z - 0.035);
            try mu.addOctPrism(out, f_l.add(v3(0, -0.025, 0.03)), f_l.add(v3(-0.02, 0.095, -0.05)), .{ 0.150, 0.160 }, .{ 0.115, 0.125 }, 8, s[1], .shell_l);
            try mu.addOctPrism(out, f_l.add(v3(0, 0.08, -0.05)), f_l.add(v3(-0.04, 0.13, -0.08)), .{ 0.105, 0.110 }, .{ 0.075, 0.080 }, 6, s[5], .shell_l);
            try mu.addBox(out, v3(c.sh_r.x, c.sh_r.y + 0.028, c.sh_r.z + 0.015), v3(1, 0, 0), v3(0, 0.96, 0.28), .{ 0.078, 0.022, 0.068 }, s[5], .shell_r);
        },
        else => {},
    }
}
