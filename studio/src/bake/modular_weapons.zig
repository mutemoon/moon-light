//! 32 bone-local modular weapons baked around grip origin (0,0,0) along +Y (or vertical shield plane).
//! Uses GPU `pal_slot`: 6=cloth_drk/leather, 7=metal/main, 8=trim/gold, 9=accent (hero hue/emissive).
const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const baker = @import("baker.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;

pub const WeaponAsset = enum(u8) {
    wpn_anchor,
    wpn_axe_hand,
    wpn_barrel,
    wpn_blowdart,
    wpn_bow,
    wpn_brush,
    wpn_cannon,
    wpn_chakram,
    wpn_claw,
    wpn_crossbow,
    wpn_dagger,
    wpn_gauntlet,
    wpn_greataxe,
    wpn_greatsword,
    wpn_hammer,
    wpn_harp,
    wpn_katana,
    wpn_lantern,
    wpn_mace,
    wpn_orb,
    wpn_pistol,
    wpn_rifle,
    wpn_scissors,
    wpn_scythe,
    wpn_shield_kite,
    wpn_shield_tower,
    wpn_spear,
    wpn_staff_crescent,
    wpn_staff_orb,
    wpn_sword_short,
    wpn_tome,
    wpn_trident,
};

fn shade(k: f32) [3]f32 {
    const lin = std.math.pow(f32, k, 2.2);
    return .{ lin, lin, lin };
}

fn slot(s: u8, mul: f32, metal: f32, rough: f32, edge: f32, em: f32) mu.PartStyle {
    return .{
        .col = shade(mul),
        .emissive = em,
        .metal = metal,
        .rough = rough,
        .ao = 0.94,
        .edge = edge,
        .mat_id = if (em > 0.05) hs.MatId.anime_glow else if (metal > 0.4) hs.MatId.anime_metal else hs.MatId.anime_cloth,
        .fam_id = if (em > 0.05) hs.Fam.glow else if (metal > 0.4) hs.Fam.anime_metal else hs.Fam.anime_cloth,
        .pal_slot = s,
    };
}

fn buildWpn(out: *BakeMesh, kind: WeaponAsset, lod_level: u8) !void {
    const s6: usize = if (lod_level == 0) 8 else 6;
    const grip = slot(6, 0.85, 0.08, 0.72, 0.42, 0.0);
    const body = slot(7, 1.0, 0.82, 0.30, 0.68, 0.0);
    const blade = slot(7, 1.0, 0.90, 0.20, 0.82, 0.0);
    const trim = slot(8, 1.0, 0.88, 0.24, 0.76, 0.0);
    const glow = slot(9, 1.0, 0.10, 0.28, 0.65, 0.55);
    const bone: hs.GameBone = .hips; // index 0 in single-bone world draw

    switch (kind) {
        .wpn_sword_short => {
            try mu.addOctPrism(out, Vec3.init(0, -0.18, 0), Vec3.init(0, 0.05, 0), .{ 0.016, 0.014 }, .{ 0.018, 0.015 }, 6, grip, bone);
            try mu.addOctPrism(out, Vec3.init(0, -0.22, 0), Vec3.init(0, -0.17, 0), .{ 0.028, 0.024 }, .{ 0.018, 0.016 }, 6, trim, bone);
            try mu.addBox(out, Vec3.init(0, 0.06, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.075, 0.018, 0.026 }, trim, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.08, 0), Vec3.init(0, 0.72, 0), .{ 0.042, 0.010 }, .{ 0.028, 0.008 }, 4, blade, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.72, 0), Vec3.init(0, 0.92, 0), .{ 0.028, 0.008 }, .{ 0.003, 0.002 }, 4, blade, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.12, 0), Vec3.init(0, 0.68, 0), .{ 0.010, 0.012 }, .{ 0.006, 0.008 }, 4, glow, bone);
        },
        .wpn_greatsword => {
            try mu.addOctPrism(out, Vec3.init(0, -0.32, 0), Vec3.init(0, 0.05, 0), .{ 0.020, 0.016 }, .{ 0.024, 0.018 }, 6, grip, bone);
            try mu.addOctPrism(out, Vec3.init(0, -0.39, 0), Vec3.init(0, -0.31, 0), .{ 0.034, 0.030 }, .{ 0.022, 0.020 }, 6, trim, bone);
            try mu.addBox(out, Vec3.init(0, 0.07, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.145, 0.028, 0.036 }, trim, bone);
            for ([2]f32{ -1, 1 }) |sx| {
                try mu.addOctPrism(out, Vec3.init(sx * 0.12, 0.07, 0), Vec3.init(sx * 0.21, 0.20, 0), .{ 0.024, 0.016 }, .{ 0.006, 0.006 }, 4, trim, bone);
            }
            try mu.addOctPrism(out, Vec3.init(0, 0.09, 0), Vec3.init(0, 1.04, 0), .{ 0.102, 0.016 }, .{ 0.082, 0.012 }, 6, blade, bone);
            try mu.addOctPrism(out, Vec3.init(0, 1.04, 0), Vec3.init(0, 1.32, 0), .{ 0.082, 0.012 }, .{ 0.005, 0.003 }, 4, blade, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.14, 0), Vec3.init(0, 1.06, 0), .{ 0.018, 0.019 }, .{ 0.010, 0.014 }, 4, glow, bone);
        },
        .wpn_katana => {
            try mu.addOctPrism(out, Vec3.init(0, -0.26, 0), Vec3.init(0, 0.06, 0), .{ 0.015, 0.013 }, .{ 0.017, 0.014 }, 6, grip, bone);
            try mu.addCylinderLimb(out, Vec3.init(0, 0.06, 0), Vec3.init(0, 0.08, 0), .{ 0.046, 0.046 }, .{ 0.046, 0.046 }, 8, trim, bone);
            // Gently curved single-edged blade curving toward +X at the tip
            const segs = [_][2]f32{ .{ 0.08, 0.0 }, .{ 0.45, 0.014 }, .{ 0.85, 0.042 }, .{ 1.15, 0.072 } };
            for (0..segs.len - 1) |i| {
                const w0: f32 = if (i == 2) 0.022 else 0.026;
                const w1: f32 = if (i == 2) 0.004 else 0.024;
                try mu.addOrientedPrism(out, Vec3.init(segs[i][1], segs[i][0], 0), Vec3.init(segs[i + 1][1], segs[i + 1][0], 0), Vec3.init(1, 0, 0), .{ w0, 0.006 }, .{ w1, 0.005 }, 4, blade, bone);
            }
            try mu.addOrientedPrism(out, Vec3.init(-0.016, 0.10, 0), Vec3.init(0.024, 0.85, 0), Vec3.init(1, 0, 0), .{ 0.005, 0.008 }, .{ 0.004, 0.006 }, 4, glow, bone);
        },
        .wpn_dagger => {
            try mu.addOctPrism(out, Vec3.init(0, -0.14, 0), Vec3.init(0, 0.04, 0), .{ 0.014, 0.012 }, .{ 0.016, 0.014 }, 6, grip, bone);
            try mu.addBox(out, Vec3.init(0, 0.05, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.052, 0.014, 0.020 }, trim, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.06, 0), Vec3.init(0, 0.46, 0), .{ 0.036, 0.008 }, .{ 0.003, 0.002 }, 4, blade, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.08, 0), Vec3.init(0, 0.34, 0), .{ 0.008, 0.010 }, .{ 0.004, 0.006 }, 4, glow, bone);
        },
        .wpn_greataxe => {
            try mu.addOctPrism(out, Vec3.init(0, -0.45, 0), Vec3.init(0, 0.92, 0), .{ 0.024, 0.024 }, .{ 0.028, 0.028 }, 6, grip, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.72, 0), Vec3.init(0, 0.98, 0), .{ 0.044, 0.044 }, .{ 0.048, 0.048 }, 6, trim, bone);
            for ([2]f32{ -1, 1 }) |sx| {
                try mu.addOrientedPrism(out, Vec3.init(sx * 0.03, 0.84, 0), Vec3.init(sx * 0.34, 0.96, 0), Vec3.init(0, 1, 0), .{ 0.11, 0.018 }, .{ 0.25, 0.008 }, 4, blade, bone);
                try mu.addOrientedPrism(out, Vec3.init(sx * 0.31, 0.96, 0), Vec3.init(sx * 0.38, 0.98, 0), Vec3.init(0, 1, 0), .{ 0.25, 0.008 }, .{ 0.28, 0.003 }, 4, trim, bone);
                try mu.addFacetedGem(out, Vec3.init(sx * 0.14, 0.88, 0.025), Vec3.init(0, 0, 1), Vec3.init(0, 1, 0), 0.036, 0.048, 0.016, glow, bone);
            }
            try mu.addOctPrism(out, Vec3.init(0, 0.98, 0), Vec3.init(0, 1.18, 0), .{ 0.034, 0.024 }, .{ 0.004, 0.004 }, 4, blade, bone);
        },
        .wpn_axe_hand => {
            try mu.addOctPrism(out, Vec3.init(0, -0.22, 0), Vec3.init(0, 0.48, 0), .{ 0.020, 0.020 }, .{ 0.024, 0.024 }, 6, grip, bone);
            try mu.addOrientedPrism(out, Vec3.init(0.02, 0.38, 0), Vec3.init(0.24, 0.44, 0), Vec3.init(0, 1, 0), .{ 0.07, 0.014 }, .{ 0.16, 0.006 }, 4, blade, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.48, 0), Vec3.init(0, 0.62, 0), .{ 0.024, 0.016 }, .{ 0.004, 0.004 }, 4, trim, bone);
            try mu.addFacetedGem(out, Vec3.init(0.10, 0.40, 0.020), Vec3.init(0, 0, 1), Vec3.init(0, 1, 0), 0.026, 0.034, 0.014, glow, bone);
        },
        .wpn_hammer => {
            try mu.addOctPrism(out, Vec3.init(0, -0.45, 0), Vec3.init(0, 0.88, 0), .{ 0.024, 0.024 }, .{ 0.028, 0.028 }, 6, grip, bone);
            const hc = Vec3.init(0, 0.84, 0);
            try mu.addOrientedPrism(out, hc.add(Vec3.init(-0.27, 0, 0)), hc.add(Vec3.init(0.27, 0, 0)), Vec3.init(0, 1, 0), .{ 0.14, 0.13 }, .{ 0.14, 0.13 }, 8, body, bone);
            try mu.addOrientedPrism(out, hc.add(Vec3.init(-0.10, 0, 0)), hc.add(Vec3.init(0.10, 0, 0)), Vec3.init(0, 1, 0), .{ 0.15, 0.14 }, .{ 0.15, 0.14 }, 8, trim, bone);
            for ([2]f32{ -1, 1 }) |sz| {
                try mu.addFacetedGem(out, hc.add(Vec3.init(0, 0, sz * 0.135)), Vec3.init(0, 0, sz), Vec3.init(0, 1, 0), 0.06, 0.08, 0.025, glow, bone);
            }
        },
        .wpn_mace => {
            try mu.addOctPrism(out, Vec3.init(0, -0.26, 0), Vec3.init(0, 0.62, 0), .{ 0.020, 0.020 }, .{ 0.024, 0.024 }, 6, grip, bone);
            try mu.addSphere(out, Vec3.init(0, 0.70, 0), 0.125, s6, body, bone);
            for (0..6) |i| {
                const a = @as(f32, @floatFromInt(i)) * std.math.tau / 6.0;
                const d = Vec3.init(@cos(a), 0, @sin(a));
                try mu.addOrientedPrism(out, Vec3.init(0, 0.70, 0).add(d.mul(0.08)), Vec3.init(0, 0.70, 0).add(d.mul(0.24)), Vec3.init(0, 1, 0), .{ 0.052, 0.024 }, .{ 0.008, 0.006 }, 4, trim, bone);
            }
            try mu.addOctPrism(out, Vec3.init(0, 0.78, 0), Vec3.init(0, 1.02, 0), .{ 0.042, 0.042 }, .{ 0.004, 0.004 }, 4, glow, bone);
        },
        .wpn_spear => {
            try mu.addOctPrism(out, Vec3.init(0, -0.68, 0), Vec3.init(0, 1.12, 0), .{ 0.017, 0.017 }, .{ 0.019, 0.019 }, 6, grip, bone);
            try mu.addOctPrism(out, Vec3.init(0, 1.08, 0), Vec3.init(0, 1.18, 0), .{ 0.034, 0.026 }, .{ 0.028, 0.022 }, 6, trim, bone);
            try mu.addOctPrism(out, Vec3.init(0, 1.18, 0), Vec3.init(0, 1.56, 0), .{ 0.048, 0.012 }, .{ 0.003, 0.002 }, 4, blade, bone);
            try mu.addOctPrism(out, Vec3.init(0, 1.16, 0), Vec3.init(0, 1.44, 0), .{ 0.012, 0.014 }, .{ 0.004, 0.006 }, 4, glow, bone);
        },
        .wpn_trident => {
            try mu.addOctPrism(out, Vec3.init(0, -0.64, 0), Vec3.init(0, 1.04, 0), .{ 0.018, 0.018 }, .{ 0.020, 0.020 }, 6, grip, bone);
            try mu.addBox(out, Vec3.init(0, 1.06, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.14, 0.025, 0.024 }, trim, bone);
            try mu.addOctPrism(out, Vec3.init(0, 1.08, 0), Vec3.init(0, 1.50, 0), .{ 0.028, 0.010 }, .{ 0.003, 0.002 }, 4, blade, bone);
            for ([2]f32{ -1, 1 }) |sx| {
                try mu.addOctPrism(out, Vec3.init(sx * 0.11, 1.06, 0), Vec3.init(sx * 0.13, 1.42, 0), .{ 0.020, 0.008 }, .{ 0.003, 0.002 }, 4, blade, bone);
            }
            try mu.addSphere(out, Vec3.init(0, 1.06, 0), 0.042, s6, glow, bone);
        },
        .wpn_scythe => {
            try mu.addOctPrism(out, Vec3.init(0, -0.62, 0), Vec3.init(0, 1.14, 0), .{ 0.020, 0.020 }, .{ 0.022, 0.022 }, 6, grip, bone);
            try mu.addSphere(out, Vec3.init(0, 1.14, 0), 0.055, s6, trim, bone);
            try mu.addOrientedPrism(out, Vec3.init(-0.04, 1.14, 0), Vec3.init(0.46, 1.06, 0), Vec3.init(0, 1, 0), .{ 0.09, 0.012 }, .{ 0.06, 0.008 }, 4, body, bone);
            try mu.addOrientedPrism(out, Vec3.init(0.46, 1.06, 0), Vec3.init(0.76, 0.72, 0), Vec3.init(1, 0, 0), .{ 0.06, 0.008 }, .{ 0.004, 0.003 }, 4, blade, bone);
            try mu.addOrientedPrism(out, Vec3.init(0.06, 1.11, 0), Vec3.init(0.68, 0.78, 0), Vec3.init(0, 1, 0), .{ 0.014, 0.012 }, .{ 0.004, 0.004 }, 4, glow, bone);
        },
        .wpn_anchor => {
            try mu.addOctPrism(out, Vec3.init(0, -0.35, 0), Vec3.init(0, 0.92, 0), .{ 0.042, 0.042 }, .{ 0.038, 0.038 }, 6, body, bone);
            try mu.addOrientedPrism(out, Vec3.init(-0.24, 0.14, 0), Vec3.init(0.24, 0.14, 0), Vec3.init(0, 1, 0), .{ 0.036, 0.036 }, .{ 0.036, 0.036 }, 6, trim, bone);
            for ([2]f32{ -1, 1 }) |sx| {
                try mu.addOrientedPrism(out, Vec3.init(0, 0.84, 0), Vec3.init(sx * 0.34, 0.68, 0), Vec3.init(0, 1, 0), .{ 0.056, 0.036 }, .{ 0.038, 0.024 }, 6, body, bone);
                try mu.addOrientedPrism(out, Vec3.init(sx * 0.34, 0.68, 0), Vec3.init(sx * 0.44, 0.48, 0), Vec3.init(1, 0, 0), .{ 0.042, 0.022 }, .{ 0.006, 0.006 }, 4, trim, bone);
            }
            try mu.addSphere(out, Vec3.init(0, 0.88, 0), 0.065, s6, glow, bone);
        },
        .wpn_scissors => {
            try mu.addOctPrism(out, Vec3.init(0, -0.24, 0), Vec3.init(0, 0.08, 0), .{ 0.022, 0.018 }, .{ 0.026, 0.020 }, 6, trim, bone);
            try mu.addSphere(out, Vec3.init(0, 0.12, 0), 0.045, s6, glow, bone);
            for ([2]f32{ -1, 1 }) |sx| {
                try mu.addOrientedPrism(out, Vec3.init(sx * 0.02, 0.14, 0), Vec3.init(sx * 0.16, 1.05, 0), Vec3.init(0, 0, 1), .{ 0.055, 0.012 }, .{ 0.005, 0.004 }, 4, blade, bone);
                try mu.addSphere(out, Vec3.init(sx * 0.05, -0.22, 0), 0.042, 6, trim, bone);
            }
        },
        .wpn_claw => {
            // Fist-mounted 3-blade tiger claw (around forearm/hand extending along +Y)
            try mu.addCylinderLimb(out, Vec3.init(0, -0.05, 0), Vec3.init(0, 0.08, 0), .{ 0.052, 0.052 }, .{ 0.056, 0.056 }, 6, body, bone);
            for ([3]f32{ -0.042, 0.0, 0.042 }) |ox| {
                const len: f32 = if (ox == 0.0) 0.36 else 0.30;
                try mu.addOctPrism(out, Vec3.init(ox, 0.07, 0.02), Vec3.init(ox, 0.07 + len, 0.0), .{ 0.014, 0.006 }, .{ 0.002, 0.002 }, 4, blade, bone);
                try mu.addOctPrism(out, Vec3.init(ox, 0.07, 0.024), Vec3.init(ox, 0.07 + len * 0.55, 0.014), .{ 0.005, 0.005 }, .{ 0.002, 0.002 }, 4, glow, bone);
            }
        },
        .wpn_gauntlet => {
            try mu.addCylinderLimb(out, Vec3.init(0, -0.10, 0), Vec3.init(0, 0.12, 0), .{ 0.085, 0.085 }, .{ 0.115, 0.115 }, s6, body, bone);
            try mu.addBox(out, Vec3.init(0, 0.06, 0.06), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.105, 0.095, 0.055 }, trim, bone);
            try mu.addFacetedGem(out, Vec3.init(0, 0.06, 0.115), Vec3.init(0, 0, 1), Vec3.init(0, 1, 0), 0.048, 0.056, 0.024, glow, bone);
        },
        .wpn_bow => {
            // Vertical bow held along Y, string on -X, limbs arching forward +X
            const pts = [_][2]f32{ .{ -0.60, -0.14 }, .{ -0.34, 0.04 }, .{ 0.0, 0.14 }, .{ 0.34, 0.04 }, .{ 0.60, -0.14 } };
            for (0..pts.len - 1) |i| {
                const r0: f32 = if (i == 1 or i == 2) 0.022 else 0.016;
                const r1: f32 = if (i == 0 or i == 3) 0.010 else 0.022;
                try mu.addOrientedPrism(out, Vec3.init(pts[i][1], pts[i][0], 0), Vec3.init(pts[i + 1][1], pts[i + 1][0], 0), Vec3.init(0, 0, 1), .{ r0, 0.014 }, .{ r1, 0.014 }, 6, body, bone);
            }
            try mu.addOrientedPrism(out, Vec3.init(0.11, -0.11, 0), Vec3.init(0.11, 0.11, 0), Vec3.init(1, 0, 0), .{ 0.024, 0.022 }, .{ 0.024, 0.022 }, 6, trim, bone);
            try mu.addOrientedPrism(out, Vec3.init(-0.14, -0.58, 0), Vec3.init(-0.14, 0.58, 0), Vec3.init(1, 0, 0), .{ 0.005, 0.005 }, .{ 0.005, 0.005 }, 4, glow, bone);
            for ([2]f32{ -0.58, 0.58 }) |yy| try mu.addSphere(out, Vec3.init(-0.14, yy, 0), 0.024, 6, glow, bone);
        },
        .wpn_crossbow => {
            try mu.addOctPrism(out, Vec3.init(0, -0.12, 0), Vec3.init(0, 0.48, 0), .{ 0.026, 0.022 }, .{ 0.022, 0.018 }, 6, body, bone);
            for ([2]f32{ -1, 1 }) |sz| {
                try mu.addOrientedPrism(out, Vec3.init(0, 0.42, 0), Vec3.init(0, 0.34, sz * 0.28), Vec3.init(1, 0, 0), .{ 0.020, 0.014 }, .{ 0.008, 0.008 }, 4, trim, bone);
            }
            try mu.addOctPrism(out, Vec3.init(0, 0.48, 0), Vec3.init(0, 0.56, 0), .{ 0.012, 0.012 }, .{ 0.002, 0.002 }, 4, glow, bone);
        },
        .wpn_rifle => {
            try mu.addOctPrism(out, Vec3.init(0, -0.24, 0), Vec3.init(0, 0.28, 0), .{ 0.036, 0.024 }, .{ 0.030, 0.020 }, 6, grip, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.24, 0), Vec3.init(0, 1.02, 0), .{ 0.016, 0.016 }, .{ 0.014, 0.014 }, 6, body, bone);
            try mu.addOctPrism(out, Vec3.init(0.04, 0.08, 0), Vec3.init(0.04, 0.26, 0), .{ 0.016, 0.016 }, .{ 0.016, 0.016 }, 6, trim, bone);
            try mu.addSphere(out, Vec3.init(0, 1.03, 0), 0.024, 6, glow, bone);
        },
        .wpn_pistol => {
            try mu.addOctPrism(out, Vec3.init(0, -0.10, 0), Vec3.init(0, 0.06, 0), .{ 0.020, 0.015 }, .{ 0.022, 0.016 }, 6, grip, bone);
            try mu.addOrientedPrism(out, Vec3.init(0.02, 0.04, 0), Vec3.init(0.02, 0.38, 0), Vec3.init(1, 0, 0), .{ 0.032, 0.018 }, .{ 0.022, 0.015 }, 6, body, bone);
            try mu.addSphere(out, Vec3.init(0.02, 0.39, 0), 0.018, 6, glow, bone);
        },
        .wpn_cannon => {
            try mu.addOctPrism(out, Vec3.init(0, -0.28, 0), Vec3.init(0, 0.22, 0), .{ 0.068, 0.068 }, .{ 0.095, 0.095 }, s6, body, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.22, 0), Vec3.init(0, 0.78, 0), .{ 0.082, 0.082 }, .{ 0.110, 0.110 }, s6, trim, bone);
            try mu.addSphere(out, Vec3.init(0, 0.76, 0), 0.068, s6, glow, bone);
        },
        .wpn_blowdart => {
            try mu.addOctPrism(out, Vec3.init(0, -0.18, 0), Vec3.init(0, 0.66, 0), .{ 0.016, 0.016 }, .{ 0.019, 0.019 }, 6, grip, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.58, 0), Vec3.init(0, 0.70, 0), .{ 0.024, 0.024 }, .{ 0.026, 0.026 }, 6, trim, bone);
            try mu.addSphere(out, Vec3.init(0, 0.68, 0), 0.022, 6, glow, bone);
        },
        .wpn_staff_orb => {
            try mu.addOctPrism(out, Vec3.init(0, -0.58, 0), Vec3.init(0, 1.06, 0), .{ 0.017, 0.017 }, .{ 0.020, 0.020 }, 6, grip, bone);
            for ([2]f32{ -1, 1 }) |sx| {
                try mu.addOrientedPrism(out, Vec3.init(0, 1.04, 0), Vec3.init(sx * 0.10, 1.24, 0), Vec3.init(0, 0, 1), .{ 0.022, 0.016 }, .{ 0.008, 0.008 }, 4, trim, bone);
            }
            try mu.addSphere(out, Vec3.init(0, 1.24, 0), 0.085, s6, glow, bone);
        },
        .wpn_staff_crescent => {
            try mu.addOctPrism(out, Vec3.init(0, -0.58, 0), Vec3.init(0, 1.04, 0), .{ 0.017, 0.017 }, .{ 0.020, 0.020 }, 6, grip, bone);
            const cpts = [_][2]f32{ .{ -0.16, 1.28 }, .{ -0.11, 1.10 }, .{ 0.0, 1.04 }, .{ 0.11, 1.10 }, .{ 0.16, 1.28 } };
            for (0..cpts.len - 1) |i| {
                try mu.addOrientedPrism(out, Vec3.init(cpts[i][0], cpts[i][1], 0), Vec3.init(cpts[i + 1][0], cpts[i + 1][1], 0), Vec3.init(0, 0, 1), .{ 0.022, 0.014 }, .{ 0.018, 0.012 }, 4, trim, bone);
            }
            try mu.addSphere(out, Vec3.init(0, 1.22, 0), 0.056, s6, glow, bone);
        },
        .wpn_orb => {
            const orb_glow = slot(9, 1.0, 0.10, 0.28, 0.65, 0.28);
            try mu.addSphere(out, Vec3.init(0, 0.12, 0), 0.125, s6, orb_glow, bone);
            try mu.addOctPrism(out, Vec3.init(-0.15, 0.12, 0), Vec3.init(0.15, 0.12, 0), .{ 0.015, 0.015 }, .{ 0.015, 0.015 }, 6, trim, bone);
        },
        .wpn_tome => {
            try mu.addBox(out, Vec3.init(0.02, 0.08, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.11, 0.15, 0.042 }, body, bone);
            try mu.addBox(out, Vec3.init(0.02, 0.08, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.095, 0.135, 0.048 }, trim, bone);
            try mu.addFacetedGem(out, Vec3.init(0.02, 0.08, 0.036), Vec3.init(0, 0, 1), Vec3.init(0, 1, 0), 0.038, 0.048, 0.016, glow, bone);
        },
        .wpn_lantern => {
            try mu.addOctPrism(out, Vec3.init(0, -0.25, 0), Vec3.init(0, 0.72, 0), .{ 0.016, 0.016 }, .{ 0.018, 0.018 }, 6, grip, bone);
            try mu.addOrientedPrism(out, Vec3.init(0, 0.70, 0), Vec3.init(0.18, 0.68, 0), Vec3.init(0, 1, 0), .{ 0.016, 0.016 }, .{ 0.014, 0.014 }, 4, trim, bone);
            try mu.addOctPrism(out, Vec3.init(0.18, 0.36, 0), Vec3.init(0.18, 0.60, 0), .{ 0.072, 0.072 }, .{ 0.056, 0.056 }, 6, glow, bone);
            try mu.addOctPrism(out, Vec3.init(0.18, 0.58, 0), Vec3.init(0.18, 0.67, 0), .{ 0.084, 0.084 }, .{ 0.020, 0.020 }, 6, body, bone);
        },
        .wpn_brush => {
            try mu.addOctPrism(out, Vec3.init(0, -0.52, 0), Vec3.init(0, 0.96, 0), .{ 0.022, 0.022 }, .{ 0.028, 0.028 }, 6, grip, bone);
            try mu.addOctPrism(out, Vec3.init(0, 0.94, 0), Vec3.init(0, 1.04, 0), .{ 0.038, 0.038 }, .{ 0.042, 0.042 }, 6, trim, bone);
            try mu.addOctPrism(out, Vec3.init(0, 1.04, 0), Vec3.init(0, 1.38, 0), .{ 0.046, 0.046 }, .{ 0.005, 0.005 }, 6, glow, bone);
        },
        .wpn_harp => {
            try mu.addOrientedPrism(out, Vec3.init(-0.12, -0.10, 0), Vec3.init(0.12, -0.10, 0), Vec3.init(0, 1, 0), .{ 0.024, 0.024 }, .{ 0.024, 0.024 }, 6, trim, bone);
            try mu.addOrientedPrism(out, Vec3.init(-0.12, -0.10, 0), Vec3.init(-0.20, 0.42, 0), Vec3.init(0, 0, 1), .{ 0.024, 0.018 }, .{ 0.018, 0.014 }, 4, trim, bone);
            try mu.addOrientedPrism(out, Vec3.init(0.12, -0.10, 0), Vec3.init(0.24, 0.36, 0), Vec3.init(0, 0, 1), .{ 0.024, 0.018 }, .{ 0.018, 0.014 }, 4, trim, bone);
            try mu.addOrientedPrism(out, Vec3.init(-0.20, 0.42, 0), Vec3.init(0.24, 0.36, 0), Vec3.init(0, 1, 0), .{ 0.022, 0.016 }, .{ 0.022, 0.016 }, 4, glow, bone);
        },
        .wpn_chakram => {
            const r: f32 = 0.24;
            for (0..8) |i| {
                const a0 = @as(f32, @floatFromInt(i)) * std.math.tau / 8.0;
                const a1 = @as(f32, @floatFromInt(i + 1)) * std.math.tau / 8.0;
                const p0 = Vec3.init(@cos(a0) * r, 0.20 + @sin(a0) * r, 0);
                const p1 = Vec3.init(@cos(a1) * r, 0.20 + @sin(a1) * r, 0);
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 0, 1), .{ 0.028, 0.008 }, .{ 0.028, 0.008 }, 4, if (i % 2 == 0) blade else trim, bone);
            }
            try mu.addOctPrism(out, Vec3.init(-0.08, 0.20, 0), Vec3.init(0.08, 0.20, 0), .{ 0.016, 0.014 }, .{ 0.016, 0.014 }, 4, glow, bone);
        },
        .wpn_barrel => {
            try mu.addCylinderLimb(out, Vec3.init(0, -0.04, 0), Vec3.init(0, 0.46, 0), .{ 0.19, 0.19 }, .{ 0.22, 0.22 }, s6, grip, bone);
            try mu.addCylinderLimb(out, Vec3.init(0, 0.08, 0), Vec3.init(0, 0.14, 0), .{ 0.22, 0.22 }, .{ 0.22, 0.22 }, s6, trim, bone);
            try mu.addCylinderLimb(out, Vec3.init(0, 0.34, 0), Vec3.init(0, 0.40, 0), .{ 0.22, 0.22 }, .{ 0.22, 0.22 }, s6, trim, bone);
        },
        .wpn_shield_kite => {
            // Left-hand (-Z outer facing) kite heater shield
            try mu.addBox(out, Vec3.init(0, 0.14, -0.06), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.19, 0.26, 0.026 }, body, bone);
            try mu.addBox(out, Vec3.init(0, 0.14, -0.072), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.21, 0.28, 0.012 }, trim, bone);
            try mu.addOctPrism(out, Vec3.init(0, -0.12, -0.06), Vec3.init(0, -0.34, -0.06), .{ 0.17, 0.022 }, .{ 0.015, 0.010 }, 4, body, bone);
            try mu.addFacetedGem(out, Vec3.init(0, 0.18, -0.085), Vec3.init(0, 0, -1), Vec3.init(0, 1, 0), 0.055, 0.075, 0.022, glow, bone);
        },
        .wpn_shield_tower => {
            // Narrower beveled fortress vault shield mounted cleanly at offhand forearm
            const shield_glow = slot(9, 1.0, 0.10, 0.28, 0.65, 0.25);
            try mu.addOctPrism(out, Vec3.init(0, -0.32, -0.075), Vec3.init(0, 0.36, -0.075), .{ 0.15, 0.026 }, .{ 0.15, 0.026 }, 6, body, bone);
            try mu.addOctPrism(out, Vec3.init(0, -0.34, -0.088), Vec3.init(0, 0.38, -0.088), .{ 0.165, 0.014 }, .{ 0.165, 0.014 }, 6, trim, bone);
            try mu.addFacetedGem(out, Vec3.init(0, 0.04, -0.105), Vec3.init(0, 0, -1), Vec3.init(0, 1, 0), 0.055, 0.095, 0.024, shield_glow, bone);
        },
    }
}

pub fn bakeWeapon(gpa: std.mem.Allocator, kind: WeaponAsset) ![2]baker.BakedOutput {
    var pair: [2]baker.BakedOutput = undefined;
    for (0..2) |li| {
        var out = BakeMesh.init(gpa);
        errdefer out.deinit();
        try buildWpn(&out, kind, @intCast(li));
        pair[li] = .{
            .verts = try out.verts.toOwnedSlice(gpa),
            .indices = try out.indices.toOwnedSlice(gpa),
        };
    }
    return pair;
}
