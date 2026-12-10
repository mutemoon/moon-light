//! Extra 8 Guofeng anime hairstyles & crowns for Milestone 3 heroes.
const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const hg = @import("hair_guofeng.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;

pub fn buildExtraHair(
    out: *BakeMesh,
    prof: hs.HeroProfile,
    head_c: Vec3,
    rx: f32,
    ry: f32,
    rz: f32,
    root_st: mu.PartStyle,
    tip_st: mu.PartStyle,
    trim_st: mu.PartStyle,
    band_st: mu.PartStyle,
) !void {
    const glow_st: mu.PartStyle = .{
        .col = prof.pal.accent,
        .emissive = 0.22,
        .rough = 0.24,
        .ao = 0.98,
        .mat_id = hs.MatId.anime_glow,
        .fam_id = hs.Fam.glow,
    };
    const metal_st: mu.PartStyle = .{
        .col = prof.pal.metal,
        .metal = 0.85,
        .rough = 0.30,
        .ao = 0.94,
        .edge = 0.68,
        .mat_id = hs.MatId.anime_metal,
        .fam_id = hs.Fam.anime_metal,
    };

    switch (prof.hair) {
        .shattered_bob => {
            // Asymmetric bob framing cheeks (longer left strand, tucked right) + diagonal broken jade hairpin & headband
            try hg.addTailStrands(out, head_c.add(Vec3.init(-rx * 0.82, ry * 0.10, -0.01)), 5, 0.24, 0.040, root_st, tip_st, -0.10);
            try hg.addTailStrands(out, head_c.add(Vec3.init(0.0, ry * 0.16, -rz * 0.98)), 2, 0.26, 0.024, root_st, tip_st, 0.05);
            const band_rings = [_]mu.RingSpec{
                .{ .center = head_c.add(Vec3.init(0, ry * 0.45, 0)), .rx = rx * 1.07, .rz = rz * 1.08, .st = band_st, .b0 = .head },
                .{ .center = head_c.add(Vec3.init(0, ry * 0.54, 0)), .rx = rx * 1.05, .rz = rz * 1.06, .st = band_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &band_rings, 12, false, false);
            // Slanted broken jade hairpin piercing right crown
            const hp0 = head_c.add(Vec3.init(-rx * 0.45, ry * 0.56, -0.04));
            const hp1 = hp0.add(Vec3.init(-0.02, 0.055, 0.095));
            try mu.addOctPrism(out, hp0, hp1, .{ 0.008, 0.008 }, .{ 0.006, 0.006 }, 6, trim_st, .head);
            try mu.addBox(out, hp1.add(Vec3.init(0, 0.012, 0.016)), Vec3.init(1, 0.4, 1).norm(), Vec3.init(0, 1, 0), .{ 0.018, 0.012, 0.012 }, glow_st, .head);
        },
        .noble_chignon => {
            // Off-center high chignon bun + sculpted golden phoenix hairpin + asymmetrical left cheek drop lock
            const bun = head_c.add(Vec3.init(-rx * 0.68, ry * 0.88, -0.028));
            const bun_rings = [_]mu.RingSpec{
                .{ .center = bun.add(Vec3.init(0, -0.02, 0)), .rx = 0.044, .rz = 0.044, .st = root_st, .b0 = .head },
                .{ .center = bun.add(Vec3.init(-0.01, 0.04, 0)), .rx = 0.058, .rz = 0.054, .st = root_st, .b0 = .head },
                .{ .center = bun.add(Vec3.init(-0.015, 0.08, 0)), .rx = 0.030, .rz = 0.030, .st = tip_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &bun_rings, 10, true, false);
            try mu.addOctPrism(out, bun.add(Vec3.init(0, 0.03, -0.09)), bun.add(Vec3.init(0.02, 0.07, 0.11)), .{ 0.007, 0.007 }, .{ 0.005, 0.005 }, 6, trim_st, .head);
            try mu.addBox(out, bun.add(Vec3.init(0.02, 0.07, 0.115)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.016, 0.016, 0.016 }, glow_st, .head);
            try hg.addTailStrands(out, head_c.add(Vec3.init(-rx * 0.88, -ry * 0.06, -0.02)), 4, 0.36, 0.038, root_st, tip_st, -0.22);
        },
        .ribbon_twin_long => {
            // Waist-length ink waterfall strands + sweeping twin side-loops + porcelain plume crown
            try hg.addTailStrands(out, head_c.add(Vec3.init(-rx * 0.78, ry * 0.18, 0)), 7, 0.62, 0.048, root_st, tip_st, -0.14);
            // Delicate swept crane-wing feather pins over temples
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                const p0 = head_c.add(Vec3.init(rx * 0.52, ry * 0.58, sd * rz * 0.68));
                const p1 = p0.add(Vec3.init(-0.09, 0.055 + (if (sd < 0) @as(f32, 0.022) else 0), sd * 0.085));
                try mu.addOctPrism(out, p0, p1, .{ 0.018, 0.008 }, .{ 0.004, 0.003 }, 4, glow_st, .head);
                try hg.addRibbonTail(out, head_c.add(Vec3.init(-rx * 0.35, ry * 0.35, sd * rz * 1.06)), 0.38 + (if (sd > 0) @as(f32, 0.06) else 0), 0.016, band_st);
            }
            try mu.addBox(out, head_c.add(Vec3.init(rx * 0.94, ry * 0.56, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.012, 0.026, 0.018 }, glow_st, .head);
        },
        .silver_asym_cut => {
            // Sharp asymmetric silver-grey crop + cold-iron forehead circlet + sweeping right cheek veil
            try hg.addTailStrands(out, head_c.add(Vec3.init(-rx * 0.85, 0.0, 0.02)), 4, 0.22, 0.036, root_st, tip_st, -0.16);
            try hg.addTailStrands(out, head_c.add(Vec3.init(rx * 0.28, ry * 0.24, rz * 1.02)), 2, 0.30, 0.025, root_st, tip_st, 0.06);
            const circlet = [_]mu.RingSpec{
                .{ .center = head_c.add(Vec3.init(0, ry * 0.46, 0)), .rx = rx * 1.07, .rz = rz * 1.08, .st = metal_st, .b0 = .head },
                .{ .center = head_c.add(Vec3.init(0, ry * 0.54, 0)), .rx = rx * 1.06, .rz = rz * 1.07, .st = trim_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &circlet, 12, false, false);
            try mu.addBox(out, head_c.add(Vec3.init(rx * 1.08, ry * 0.50, 0.01)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.012, 0.022, 0.018 }, glow_st, .head);
        },
        .swept_war_mane => {
            // Rugged wolf-tail swept mane + notched bronze battle headband
            try hg.addTailStrands(out, head_c.add(Vec3.init(-rx * 0.72, ry * 0.30, 0)), 7, 0.44, 0.052, root_st, tip_st, -0.24);
            const brow_band = [_]mu.RingSpec{
                .{ .center = head_c.add(Vec3.init(0, ry * 0.40, 0)), .rx = rx * 1.08, .rz = rz * 1.09, .st = trim_st, .b0 = .head },
                .{ .center = head_c.add(Vec3.init(0, ry * 0.55, 0)), .rx = rx * 1.07, .rz = rz * 1.08, .st = metal_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &brow_band, 12, false, false);
            try mu.addBox(out, head_c.add(Vec3.init(rx * 1.06, ry * 0.48, -0.022)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.014, 0.026, 0.032 }, trim_st, .head);
        },
        .horned_kiln_crown => {
            // Sweeping dark ink back hair + towering Xuan-iron horned overlord crown + indigo spirit jewel
            try hg.addTailStrands(out, head_c.add(Vec3.init(-rx * 0.76, ry * 0.20, 0)), 6, 0.48, 0.050, root_st, tip_st, -0.18);
            const helm_rings = [_]mu.RingSpec{
                .{ .center = head_c.add(Vec3.init(0, ry * 0.48, 0)), .rx = rx * 1.12, .rz = rz * 1.12, .st = metal_st, .b0 = .head },
                .{ .center = head_c.add(Vec3.init(-0.01, ry * 0.92, 0)), .rx = rx * 0.92, .rz = rz * 0.92, .st = metal_st, .b0 = .head },
                .{ .center = head_c.add(Vec3.init(-0.015, ry * 1.08, 0)), .rx = 0.040, .rz = 0.036, .st = trim_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &helm_rings, 10, true, false);
            try mu.addBox(out, head_c.add(Vec3.init(rx * 1.10, ry * 0.58, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.018, 0.038, 0.024 }, glow_st, .head);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                const p0 = head_c.add(Vec3.init(rx * 0.35, ry * 0.72, sd * rz * 0.85));
                const p1 = p0.add(Vec3.init(0.02, 0.14 + (if (sd < 0) @as(f32, 0.03) else 0), sd * 0.08));
                const p2 = p1.add(Vec3.init(-0.05, 0.16, sd * 0.04));
                const horn_r = [_]mu.RingSpec{
                    .{ .center = p0, .rx = 0.028, .rz = 0.022, .st = metal_st, .b0 = .head },
                    .{ .center = p1, .rx = 0.020, .rz = 0.016, .st = metal_st, .b0 = .head },
                    .{ .center = p2, .rx = 0.005, .rz = 0.005, .st = glow_st, .b0 = .head },
                };
                try mu.addLoftedTube(out, &horn_r, 6, true, true);
            }
        },
        .volibear_wild_mane => {
            // Thick wild lion-mane cascading down shoulders + jagged storm-cyan battle horns
            try hg.addTailStrands(out, head_c.add(Vec3.init(-rx * 0.65, ry * 0.35, 0)), 9, 0.56, 0.064, root_st, tip_st, -0.28);
            try hg.addTailStrands(out, head_c.add(Vec3.init(-rx * 0.15, ry * 0.58, -rz * 0.85)), 3, 0.36, 0.044, root_st, tip_st, -0.10);
            try hg.addTailStrands(out, head_c.add(Vec3.init(-rx * 0.15, ry * 0.58, rz * 0.85)), 3, 0.36, 0.044, root_st, tip_st, -0.10);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                const p0 = head_c.add(Vec3.init(rx * 0.45, ry * 0.72, sd * rz * 0.75));
                const p1 = p0.add(Vec3.init(0.05, 0.11, sd * 0.08));
                const p2 = p1.add(Vec3.init(-0.03, 0.12 + (if (sd > 0) @as(f32, 0.03) else 0), sd * 0.06));
                const horn_r = [_]mu.RingSpec{
                    .{ .center = p0, .rx = 0.024, .rz = 0.020, .st = metal_st, .b0 = .head },
                    .{ .center = p1, .rx = 0.018, .rz = 0.014, .st = trim_st, .b0 = .head },
                    .{ .center = p2, .rx = 0.005, .rz = 0.005, .st = glow_st, .b0 = .head },
                };
                try mu.addLoftedTube(out, &horn_r, 6, true, true);
            }
        },
        .sett_crest => {
            // Swept blazing copper-red brawler spikes + twin beast-ear headband knots
            for (0..5) |si| {
                const f = @as(f32, @floatFromInt(si)) / 4.0 * 2.0 - 1.0;
                const p0 = head_c.add(Vec3.init(0.01 - @abs(f) * 0.04, ry * 0.86, f * rz * 0.56));
                const p1 = p0.add(Vec3.init(-0.09 - @abs(f) * 0.03, 0.11 + (1.0 - @abs(f)) * 0.04, f * 0.05));
                try mu.addOctPrism(out, p0, p1, .{ 0.034, 0.026 }, .{ 0.006, 0.006 }, 4, tip_st, .head);
            }
            const band_r = [_]mu.RingSpec{
                .{ .center = head_c.add(Vec3.init(0, ry * 0.42, 0)), .rx = rx * 1.08, .rz = rz * 1.09, .st = trim_st, .b0 = .head },
                .{ .center = head_c.add(Vec3.init(0, ry * 0.52, 0)), .rx = rx * 1.06, .rz = rz * 1.07, .st = band_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &band_r, 12, false, false);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                const e0 = head_c.add(Vec3.init(0.02, ry * 0.62, sd * rz * 0.82));
                const e1 = e0.add(Vec3.init(-0.02, 0.095, sd * 0.055));
                try mu.addOctPrism(out, e0, e1, .{ 0.024, 0.012 }, .{ 0.004, 0.004 }, 4, band_st, .head);
            }
        },
        else => {},
    }
}
