//! Hero weapons bound to `sk.Bone.weapon` (grip origin at weapon pivot, blade/head pointing +Y).
const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const weapons_extra = @import("weapons_extra.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;

pub fn buildWeapon(out: *BakeMesh, prof: hs.HeroProfile, pivots: [hs.game_bone_count][3]f32) !void {
    const wp = pivots[@intFromEnum(hs.GameBone.weapon)];
    const op = pivots[@intFromEnum(hs.GameBone.offhand)];
    const origin = Vec3.init(wp[0], wp[1], wp[2]);
    const offhand = Vec3.init(op[0], op[1], op[2]);
    const pal = prof.pal;

    const st_metal: mu.PartStyle = .{ .col = pal.metal, .metal = 0.82, .rough = 0.30, .ao = 0.92, .edge = 0.72, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
    const st_trim: mu.PartStyle = .{ .col = pal.trim, .metal = 0.88, .rough = 0.26, .ao = 0.96, .edge = 0.76, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
    const st_shaft: mu.PartStyle = .{ .col = pal.cloth_pri, .rough = 0.75, .ao = 0.90, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
    const st_glow: mu.PartStyle = .{ .col = pal.accent, .emissive = 0.24, .metal = 0.2, .rough = 0.20, .ao = 1.0, .edge = 0.82, .mat_id = hs.MatId.anime_glow, .fam_id = hs.Fam.glow };

    switch (prof.weapon) {
        .great_hammer => {
            // V3 Sculptural Mountain-Quelling Warhammer (warden_v3_sheet.jpg):
            // Octagonal chamfered obsidian head + flared champagne-bronze mountain-crest wings + faceted diamond amber core + spear pommel.
            const st_obs: mu.PartStyle = .{ .col = pal.metal, .metal = 0.48, .rough = 0.42, .ao = 0.90, .edge = 0.70, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_metal };
            const st_acc_bronze: mu.PartStyle = .{ .col = pal.trim, .metal = 0.88, .rough = 0.26, .ao = 0.96, .edge = 0.78, .mat_id = hs.MatId.anime_accent, .fam_id = hs.Fam.anime_metal };

            // Long octagonal obsidian shaft (-0.34 .. +0.76) + stepped bronze collars + faceted spear pommel (-0.46)
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.34, 0)), origin.add(Vec3.init(0, 0.74, 0)), .{ 0.022, 0.022 }, .{ 0.026, 0.026 }, 8, st_shaft, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.36, 0)), origin.add(Vec3.init(0, -0.31, 0)), .{ 0.032, 0.032 }, .{ 0.028, 0.028 }, 8, st_trim, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.47, 0)), origin.add(Vec3.init(0, -0.36, 0)), .{ 0.004, 0.004 }, .{ 0.034, 0.034 }, 4, st_trim, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.50, 0)), origin.add(Vec3.init(0, 0.57, 0)), .{ 0.036, 0.036 }, .{ 0.046, 0.046 }, 8, st_trim, .weapon);

            const hc = origin.add(Vec3.init(0, 0.77, 0));
            // Chamfered horizontal octagonal dark-obsidian hammer block along X (-0.31 .. +0.31)
            try mu.addOrientedPrism(out, hc.add(Vec3.init(-0.26, 0, 0)), hc.add(Vec3.init(0.26, 0, 0)), Vec3.init(0, 1, 0), .{ 0.168, 0.142 }, .{ 0.168, 0.142 }, 8, st_obs, .weapon);
            for ([2]f32{ -1.0, 1.0 }) |sx| {
                try mu.addOrientedPrism(out, hc.add(Vec3.init(sx * 0.26, 0, 0)), hc.add(Vec3.init(sx * 0.305, 0, 0)), Vec3.init(0, 1, 0), .{ 0.168, 0.142 }, .{ 0.130, 0.108 }, 8, st_obs, .weapon);
            }
            // Sculpted bronze center collar band wrapping the middle of the hammerhead
            try mu.addOrientedPrism(out, hc.add(Vec3.init(-0.112, 0, 0)), hc.add(Vec3.init(0.112, 0, 0)), Vec3.init(0, 1, 0), .{ 0.176, 0.150 }, .{ 0.176, 0.150 }, 8, st_trim, .weapon);
            // Four swept Gothic-Eastern champagne-bronze mountain-crest wing blades flaring cleanly at (+/-X, +/-Y)
            for ([2]f32{ -1.0, 1.0 }) |sx| {
                for ([2]f32{ -1.0, 1.0 }) |sy| {
                    const p0 = hc.add(Vec3.init(sx * 0.07, sy * 0.05, 0));
                    const p1 = hc.add(Vec3.init(sx * 0.22, sy * 0.245, 0));
                    try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 0, 1), .{ 0.095, 0.052 }, .{ 0.012, 0.008 }, 4, st_acc_bronze, .weapon);
                    // Secondary outer ridge fang framing the striking block
                    const q0 = hc.add(Vec3.init(sx * 0.11, sy * 0.02, 0));
                    const q1 = hc.add(Vec3.init(sx * 0.255, sy * 0.135, 0));
                    try mu.addOrientedPrism(out, q0, q1, Vec3.init(0, 0, 1), .{ 0.078, 0.036 }, .{ 0.010, 0.008 }, 4, st_trim, .weapon);
                }
            }
            // Crowning bronze peak ridge on top (+Y) & under-bracket (-Y) of the hammerhead
            try mu.addOctPrism(out, hc.add(Vec3.init(0, 0.15, 0)), hc.add(Vec3.init(0, 0.25, 0)), .{ 0.058, 0.042 }, .{ 0.008, 0.008 }, 4, st_acc_bronze, .weapon);
            try mu.addOctPrism(out, hc.add(Vec3.init(0, -0.22, 0)), hc.add(Vec3.init(0, -0.14, 0)), .{ 0.032, 0.032 }, .{ 0.068, 0.052 }, 4, st_trim, .weapon);

            // Double-sided sculpted bronze diamond bezel + glowing faceted amber diamond spirit core on +/-Z faces
            for ([2]f32{ -1.0, 1.0 }) |sz| {
                const n = Vec3.init(0, 0, sz);
                try mu.addFacetedGem(out, hc.add(n.mul(0.132)), n, Vec3.init(0, 1, 0), 0.095, 0.118, 0.022, st_acc_bronze, .weapon);
                try mu.addFacetedGem(out, hc.add(n.mul(0.144)), n, Vec3.init(0, 1, 0), 0.062, 0.082, 0.032, st_glow, .weapon);
            }
        },
        .tang_blade => {
            // Long straight Tang Hengdao: bamboo hilt + gold tsuba + cold-steel razor blade + wisteria fuller
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.24, 0)), origin.add(Vec3.init(0, 0.06, 0)), .{ 0.016, 0.013 }, .{ 0.018, 0.015 }, 6, st_shaft, .weapon);
            try mu.addBox(out, origin.add(Vec3.init(0, 0.07, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.044, 0.012, 0.034 }, st_trim, .weapon);
            const blade_col = mu.PartStyle{ .col = .{ 0.48, 0.52, 0.58 }, .metal = 0.88, .rough = 0.22, .ao = 0.96, .edge = 0.85, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.08, 0)), origin.add(Vec3.init(0, 0.96, 0)), .{ 0.030, 0.008 }, .{ 0.022, 0.006 }, 4, blade_col, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.96, 0)), origin.add(Vec3.init(0.006, 1.14, 0)), .{ 0.022, 0.006 }, .{ 0.003, 0.002 }, 4, blade_col, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(-0.020, 0.10, 0)), origin.add(Vec3.init(-0.016, 0.88, 0)), .{ 0.005, 0.007 }, .{ 0.004, 0.005 }, 4, st_glow, .weapon);
        },
        .demon_greatsword => {
            // Monumental dark-iron greatsword: centered grip (-0.28..+0.02) + horned guard + wide fullered blade
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.32, 0)), origin.add(Vec3.init(0, 0.04, 0)), .{ 0.020, 0.016 }, .{ 0.023, 0.018 }, 6, st_shaft, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.38, 0)), origin.add(Vec3.init(0, -0.31, 0)), .{ 0.030, 0.030 }, .{ 0.020, 0.020 }, 6, st_trim, .weapon);

            try mu.addBox(out, origin.add(Vec3.init(0, 0.06, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.13, 0.026, 0.034 }, st_trim, .weapon);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                try mu.addOctPrism(out, origin.add(Vec3.init(sd * 0.11, 0.07, 0)), origin.add(Vec3.init(sd * 0.19, 0.18, 0)), .{ 0.022, 0.016 }, .{ 0.006, 0.006 }, 4, st_trim, .weapon);
            }

            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.08, 0)), origin.add(Vec3.init(0, 0.98, 0)), .{ 0.095, 0.016 }, .{ 0.075, 0.012 }, 6, st_metal, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.98, 0)), origin.add(Vec3.init(0, 1.26, 0)), .{ 0.075, 0.012 }, .{ 0.005, 0.003 }, 4, st_metal, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.12, 0)), origin.add(Vec3.init(0, 1.04, 0)), .{ 0.016, 0.018 }, .{ 0.008, 0.012 }, 4, st_glow, .weapon);
        },
        else => try weapons_extra.buildExtraWeapon(out, prof, origin, offhand, st_metal, st_trim, st_shaft, st_glow),
    }
}
