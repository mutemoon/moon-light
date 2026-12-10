//! Extra 8 Guofeng anime outfit signatures: pauldrons, 6 floating plume blades, leg scissor blades, hip spools, storm crests & fur collar.
const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;
const GameBone = hs.GameBone;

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
    st_pri: mu.PartStyle,
    st_sec: mu.PartStyle,
    st_drk: mu.PartStyle,
    st_armor: mu.PartStyle,
    st_metal: mu.PartStyle,
    st_trim: mu.PartStyle,
    st_accent: mu.PartStyle,
    st_team: mu.PartStyle,
};

pub fn buildExtraOutfit(out: *BakeMesh, outfit: hs.OutfitStyle, c: GarmentCtx) !void {
    switch (outfit) {
        .agile_riven => {
            // Sleek chest sash + asymmetric broken-jade left shoulder plate + back waist sword sheath
            try mu.addBox(out, Vec3.init(c.chest_rx * 0.96, c.y_bust, -0.04), Vec3.init(1, 0, 0), Vec3.init(0, 0.85, 0.52).norm(), .{ 0.014, 0.14, 0.032 }, c.st_trim, .chest);
            try mu.addBox(out, Vec3.init(c.chest_rx * 0.99, c.y_bust + 0.02, 0.02), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.016, 0.032, 0.026 }, c.st_accent, .chest);
            const p_l = Vec3.init(c.sh_l.x, c.sh_l.y + 0.025, c.sh_l.z - 0.025);
            try mu.addOctPrism(out, p_l, p_l.add(Vec3.init(0, 0.055, -0.04)), .{ 0.100, 0.105 }, .{ 0.065, 0.068 }, 6, c.st_armor, .shell_l);
            try mu.addOctPrism(out, p_l.add(Vec3.init(0, 0.045, -0.035)), p_l.add(Vec3.init(-0.02, 0.105, -0.085)), .{ 0.030, 0.016 }, .{ 0.006, 0.006 }, 4, c.st_accent, .shell_l);
            // Diagonal jade sheath back-left
            const s0 = Vec3.init(-c.chest_rx * 1.08, c.y_waist - 0.06, -0.14);
            const s1 = Vec3.init(-c.chest_rx * 1.10, c.y_clav + 0.10, 0.16);
            try mu.addOctPrism(out, s0, s1, .{ 0.024, 0.012 }, .{ 0.020, 0.010 }, 4, c.st_drk, .chest);
            try mu.addBox(out, s1, Vec3.init(-1, 0, 0), Vec3.init(0, 1, 0), .{ 0.012, 0.032, 0.020 }, c.st_trim, .chest);
        },
        .duelist_fiora => {
            // Tailored high-collar duelist bodice + asymmetric left gilded shoulder capelet + slender waist badge
            try mu.addOctPrism(out, Vec3.init(c.chest_rx * 0.72, c.y_under, 0), Vec3.init(c.chest_rx * 0.80, c.y_clav - 0.01, 0), .{ c.chest_rx * 0.20, c.chest_rz * 0.72 }, .{ c.chest_rx * 0.15, c.chest_rz * 0.62 }, 6, c.st_sec, .chest);
            try mu.addBox(out, Vec3.init(c.chest_rx * 0.96, c.y_bust + 0.02, 0.02), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.014, 0.044, 0.018 }, c.st_accent, .chest);
            // Left shoulder gilded duelist mantle (shell_l) + small right lapel pin (shell_r)
            const p_l = Vec3.init(c.sh_l.x, c.sh_l.y + 0.022, c.sh_l.z - 0.02);
            try mu.addOctPrism(out, p_l, p_l.add(Vec3.init(0, 0.045, -0.05)), .{ 0.105, 0.115 }, .{ 0.072, 0.080 }, 6, c.st_trim, .shell_l);
            try mu.addBox(out, Vec3.init(c.sh_r.x, c.sh_r.y + 0.03, c.sh_r.z), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.042, 0.014, 0.042 }, c.st_trim, .shell_r);
        },
        .dancer_irelia => {
            // Cloud-shoulder porcelain collar + 6 fan-shaped floating porcelain feather blades (`shell0..5`)
            const cl_l = Vec3.init(c.sh_l.x + 0.01, c.y_clav + 0.01, c.sh_l.z);
            const cl_r = Vec3.init(c.sh_r.x + 0.01, c.y_clav + 0.01, c.sh_r.z);
            try mu.addOctPrism(out, cl_l, cl_l.add(Vec3.init(0, 0.035, -0.02)), .{ 0.095, 0.090 }, .{ 0.070, 0.065 }, 6, c.st_sec, .shell_l);
            try mu.addOctPrism(out, cl_r, cl_r.add(Vec3.init(0, 0.035, 0.02)), .{ 0.088, 0.085 }, .{ 0.065, 0.060 }, 6, c.st_sec, .shell_r);
            // 6 fan blades arranged behind shoulders/waist on shell0..5 (leave chest/front clear)
            const angles = [6]f32{ 2.15, 2.55, 2.95, 3.35, 3.75, 4.15 };
            for (angles, 0..) |ang, si| {
                const rr: f32 = 0.36;
                const sc = Vec3.init(@cos(ang) * rr - 0.04, c.y_bust + 0.05 + @sin(@as(f32, @floatFromInt(si)) * 1.4) * 0.06, @sin(ang) * rr);
                const out_n = Vec3.init(@cos(ang), 0.25, @sin(ang)).norm();
                const sb: GameBone = @enumFromInt(@intFromEnum(GameBone.shell0) + si);
                try mu.addOctPrism(out, sc.add(Vec3.init(0, -0.14, 0)), sc.add(Vec3.init(-0.04, 0.16, 0)), .{ 0.012, 0.046 }, .{ 0.005, 0.012 }, 4, c.st_armor, sb);
                try mu.addBox(out, sc.add(out_n.mul(0.01)), out_n, Vec3.init(0, 1, 0), .{ 0.006, 0.08, 0.012 }, c.st_accent, sb);
            }
        },
        .wire_camille => {
            // Sleek assassin chest harness + twin hip cable spools (`hips`) + rear-curved leg scissor blades (`shin_l`/`shin_r`)
            try mu.addBox(out, Vec3.init(c.chest_rx * 0.96, c.y_bust + 0.01, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.014, 0.030, 0.022 }, c.st_accent, .chest);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                const sp_c = Vec3.init(0.0, c.y_waist - 0.03, sd * (c.waist_rz + 0.055));
                try mu.addOctPrism(out, sp_c.add(Vec3.init(0, 0, -sd * 0.025)), sp_c.add(Vec3.init(0, 0, sd * 0.025)), .{ 0.058, 0.058 }, .{ 0.048, 0.048 }, 8, c.st_metal, .hips);
                try mu.addBox(out, sp_c.add(Vec3.init(0, 0, sd * 0.028)), Vec3.init(0, 0, sd), Vec3.init(0, 1, 0), .{ 0.010, 0.022, 0.022 }, c.st_accent, .hips);
            }
            // Shin scissor blades sweeping down-back from both calves
            const shins = [_]struct { kn: Vec3, ak: Vec3, b: GameBone, sd: f32 }{
                .{ .kn = c.kn_l, .ak = c.ak_l, .b = .shin_l, .sd = -1.0 },
                .{ .kn = c.kn_r, .ak = c.ak_r, .b = .shin_r, .sd = 1.0 },
            };
            for (shins) |sh| {
                const mid = sh.ak.add(sh.kn.sub(sh.ak).mul(0.55));
                const b_start = mid.add(Vec3.init(-0.02, 0.06, sh.sd * 0.04));
                const b_tip = sh.ak.add(Vec3.init(-0.18, 0.03, sh.sd * 0.06));
                try mu.addOctPrism(out, b_start, b_tip, .{ 0.028, 0.010 }, .{ 0.004, 0.004 }, 4, c.st_trim, sh.b);
                try mu.addOctPrism(out, b_start.add(Vec3.init(0.01, -0.02, 0)), b_tip.add(Vec3.init(-0.01, -0.01, 0)), .{ 0.010, 0.012 }, .{ 0.003, 0.003 }, 4, c.st_accent, sh.b);
            }
        },
        .heavy_darius => {
            // Massive blood-iron breastplate + giant asymmetric spiked left pauldron (`shell_l`) + compact right shoulder
            try mu.addOctPrism(out, Vec3.init(c.chest_rx * 0.72, c.y_under, 0), Vec3.init(c.chest_rx * 0.80, c.y_clav - 0.02, 0), .{ c.chest_rx * 0.24, c.chest_rz * 0.82 }, .{ c.chest_rx * 0.19, c.chest_rz * 0.70 }, 6, c.st_armor, .chest);
            try mu.addBox(out, Vec3.init(c.chest_rx * 1.00, c.y_bust, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.016, 0.040, 0.032 }, c.st_accent, .chest);
            const p_l = Vec3.init(c.sh_l.x, c.sh_l.y + 0.036, c.sh_l.z - 0.045);
            try mu.addOctPrism(out, p_l.add(Vec3.init(0, -0.02, 0.02)), p_l.add(Vec3.init(0, 0.075, -0.05)), .{ 0.145, 0.155 }, .{ 0.095, 0.105 }, 6, c.st_armor, .shell_l);
            for ([3]f32{ -0.07, 0.0, 0.07 }) |dx| {
                const sp0 = p_l.add(Vec3.init(dx, 0.05, -0.06));
                try mu.addOctPrism(out, sp0, sp0.add(Vec3.init(dx * 0.4, 0.12, -0.09)), .{ 0.022, 0.018 }, .{ 0.004, 0.004 }, 4, c.st_trim, .shell_l);
            }
            const p_r = Vec3.init(c.sh_r.x, c.sh_r.y + 0.025, c.sh_r.z + 0.02);
            try mu.addOctPrism(out, p_r, p_r.add(Vec3.init(0, 0.038, 0.02)), .{ 0.080, 0.080 }, .{ 0.055, 0.055 }, 6, c.st_armor, .shell_r);
        },
        .overlord_mordekaiser => {
            // Layered Xuan-iron lamellar breastplate + serrated asymmetric overlord pauldrons + glowing kiln core
            try mu.addOctPrism(out, Vec3.init(c.chest_rx * 0.72, c.y_under - 0.02, 0), Vec3.init(c.chest_rx * 0.80, c.y_clav - 0.01, 0), .{ c.chest_rx * 0.24, c.chest_rz * 0.82 }, .{ c.chest_rx * 0.20, c.chest_rz * 0.74 }, 6, c.st_armor, .chest);
            try mu.addBox(out, Vec3.init(c.chest_rx * 1.00, c.y_bust, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.018, 0.045, 0.028 }, c.st_accent, .chest);
            const l_c = Vec3.init(c.sh_l.x, c.sh_l.y + 0.04, c.sh_l.z - 0.04);
            try mu.addOctPrism(out, l_c, l_c.add(Vec3.init(0, 0.085, -0.055)), .{ 0.135, 0.140 }, .{ 0.085, 0.090 }, 6, c.st_armor, .shell_l);
            try mu.addOctPrism(out, l_c.add(Vec3.init(0, 0.06, -0.05)), l_c.add(Vec3.init(-0.04, 0.19, -0.14)), .{ 0.026, 0.018 }, .{ 0.005, 0.005 }, 4, c.st_trim, .shell_l);
            const r_c = Vec3.init(c.sh_r.x, c.sh_r.y + 0.035, c.sh_r.z + 0.03);
            try mu.addOctPrism(out, r_c, r_c.add(Vec3.init(0, 0.060, 0.04)), .{ 0.105, 0.110 }, .{ 0.068, 0.072 }, 6, c.st_armor, .shell_r);
            try mu.addOctPrism(out, r_c.add(Vec3.init(0, 0.045, 0.04)), r_c.add(Vec3.init(-0.02, 0.135, 0.10)), .{ 0.022, 0.014 }, .{ 0.005, 0.005 }, 4, c.st_trim, .shell_r);
        },
        .beast_volibear => {
            // Broad open-arm storm-beast cuirass + giant jagged lightning-crest pauldrons (`shell_l` larger than `shell_r`)
            try mu.addOctPrism(out, Vec3.init(c.chest_rx * 0.72, c.y_under, 0), Vec3.init(c.chest_rx * 0.80, c.y_clav - 0.02, 0), .{ c.chest_rx * 0.22, c.chest_rz * 0.80 }, .{ c.chest_rx * 0.18, c.chest_rz * 0.68 }, 6, c.st_armor, .chest);
            try mu.addBox(out, Vec3.init(c.chest_rx * 0.99, c.y_bust, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.018, 0.042, 0.042 }, c.st_accent, .chest);
            const totems = [_]struct { sh: Vec3, b: GameBone, sd: f32, k: f32 }{
                .{ .sh = c.sh_l, .b = .shell_l, .sd = -1.0, .k = 1.15 },
                .{ .sh = c.sh_r, .b = .shell_r, .sd = 1.0, .k = 0.82 },
            };
            for (totems) |tt| {
                const p0 = Vec3.init(tt.sh.x, tt.sh.y + 0.03, tt.sh.z + tt.sd * 0.035);
                try mu.addOctPrism(out, p0, p0.add(Vec3.init(0, 0.06 * tt.k, tt.sd * 0.04)), .{ 0.115 * tt.k, 0.120 * tt.k }, .{ 0.075 * tt.k, 0.080 * tt.k }, 6, c.st_armor, tt.b);
                try mu.addOctPrism(out, p0.add(Vec3.init(-0.02, 0.04 * tt.k, tt.sd * 0.04)), p0.add(Vec3.init(-0.06, 0.21 * tt.k, tt.sd * 0.13 * tt.k)), .{ 0.028 * tt.k, 0.018 * tt.k }, .{ 0.005, 0.005 }, 4, c.st_accent, tt.b);
            }
        },
        .sett_coat => {
            // Open-chest vest trim + huge asymmetric furry/padded left shoulder cloak-pad (`shell_l`) + brass championship belt buckle
            try mu.addBox(out, Vec3.init(c.chest_rx * 0.94, c.y_bust - 0.02, -0.055), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.018, 0.14, 0.028 }, c.st_trim, .chest);
            try mu.addBox(out, Vec3.init(c.chest_rx * 0.94, c.y_bust - 0.02, 0.055), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.018, 0.14, 0.028 }, c.st_trim, .chest);
            try mu.addBox(out, Vec3.init(c.waist_rx * 1.15, c.y_waist + 0.01, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.022, 0.048, 0.060 }, c.st_accent, .spine);
            // Giant asymmetrical furry mantle on left shoulder (`shell_l`)
            const f_l = Vec3.init(c.sh_l.x, c.sh_l.y + 0.038, c.sh_l.z - 0.035);
            try mu.addOctPrism(out, f_l.add(Vec3.init(0, -0.025, 0.03)), f_l.add(Vec3.init(-0.02, 0.095, -0.05)), .{ 0.150, 0.160 }, .{ 0.115, 0.125 }, 8, c.st_sec, .shell_l);
            try mu.addOctPrism(out, f_l.add(Vec3.init(0, 0.08, -0.05)), f_l.add(Vec3.init(-0.04, 0.13, -0.08)), .{ 0.105, 0.110 }, .{ 0.075, 0.080 }, 6, c.st_trim, .shell_l);
            // Compact right leather strap (`shell_r`)
            try mu.addBox(out, Vec3.init(c.sh_r.x, c.sh_r.y + 0.028, c.sh_r.z + 0.015), Vec3.init(1, 0, 0), Vec3.init(0, 0.96, 0.28), .{ 0.078, 0.022, 0.068 }, c.st_trim, .shell_r);
        },
        else => {},
    }
}
