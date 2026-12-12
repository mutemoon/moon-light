const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const hg = @import("hair_guofeng.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;
const v3 = mu.v3;

pub fn buildExtraHair(out: *BakeMesh, prof: hs.HeroProfile, head_c: Vec3, rx: f32, ry: f32, rz: f32, root_st: mu.PartStyle, tip_st: mu.PartStyle, trim_st: mu.PartStyle, band_st: mu.PartStyle) !void {
    const glow_st: mu.PartStyle = .{ .col = prof.pal.accent, .emissive = 0.22, .rough = 0.24, .ao = 0.98, .mat_id = hs.MatId.anime_glow, .fam_id = hs.Fam.glow };
    const metal_st: mu.PartStyle = .{ .col = prof.pal.metal, .metal = 0.85, .rough = 0.30, .ao = 0.94, .edge = 0.68, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };

    switch (prof.hair) {
        .shattered_bob => {
            try hg.addTailStrands(out, head_c.add(v3(-rx * 0.82, ry * 0.10, -0.01)), 5, 0.24, 0.040, root_st, tip_st, -0.10);
            try hg.addTailStrands(out, head_c.add(v3(0.0, ry * 0.16, -rz * 0.98)), 2, 0.26, 0.024, root_st, tip_st, 0.05);
            try hg.addHeadBand(out, head_c, rx, ry, rz, 0.45, 0.54, .{ 1.07, 1.08 }, .{ 1.05, 1.06 }, band_st, band_st, 12);
            const hp0 = head_c.add(v3(-rx * 0.45, ry * 0.56, -0.04));
            const hp1 = hp0.add(v3(-0.02, 0.055, 0.095));
            try mu.addOctPrism(out, hp0, hp1, .{ 0.008, 0.008 }, .{ 0.006, 0.006 }, 6, trim_st, .head);
            try mu.addBox(out, hp1.add(v3(0, 0.012, 0.016)), v3(1, 0.4, 1).norm(), v3(0, 1, 0), .{ 0.018, 0.012, 0.012 }, glow_st, .head);
        },
        .noble_chignon => {
            const bun = head_c.add(v3(-rx * 0.68, ry * 0.88, -0.028));
            try mu.addLoftedTube(out, &.{
                .{ .center = bun.add(v3(0, -0.02, 0)), .rx = 0.044, .rz = 0.044, .st = root_st, .b0 = .head },
                .{ .center = bun.add(v3(-0.01, 0.04, 0)), .rx = 0.058, .rz = 0.054, .st = root_st, .b0 = .head },
                .{ .center = bun.add(v3(-0.015, 0.08, 0)), .rx = 0.030, .rz = 0.030, .st = tip_st, .b0 = .head },
            }, 10, true, false);
            try mu.addOctPrism(out, bun.add(v3(0, 0.03, -0.09)), bun.add(v3(0.02, 0.07, 0.11)), .{ 0.007, 0.007 }, .{ 0.005, 0.005 }, 6, trim_st, .head);
            try mu.addBox(out, bun.add(v3(0.02, 0.07, 0.115)), v3(1, 0, 0), v3(0, 1, 0), .{ 0.016, 0.016, 0.016 }, glow_st, .head);
            try hg.addTailStrands(out, head_c.add(v3(-rx * 0.88, -ry * 0.06, -0.02)), 4, 0.36, 0.038, root_st, tip_st, -0.22);
        },
        .ribbon_twin_long => {
            try hg.addTailStrands(out, head_c.add(v3(-rx * 0.78, ry * 0.18, 0)), 7, 0.62, 0.048, root_st, tip_st, -0.14);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                const p0 = head_c.add(v3(rx * 0.52, ry * 0.58, sd * rz * 0.68));
                try mu.addOctPrism(out, p0, p0.add(v3(-0.09, 0.055 + (if (sd < 0) @as(f32, 0.022) else 0), sd * 0.085)), .{ 0.018, 0.008 }, .{ 0.004, 0.003 }, 4, glow_st, .head);
                try hg.addRibbonTail(out, head_c.add(v3(-rx * 0.35, ry * 0.35, sd * rz * 1.06)), 0.38 + (if (sd > 0) @as(f32, 0.06) else 0), 0.016, band_st);
            }
            try mu.addBox(out, head_c.add(v3(rx * 0.94, ry * 0.56, 0)), v3(1, 0, 0), v3(0, 1, 0), .{ 0.012, 0.026, 0.018 }, glow_st, .head);
        },
        .silver_asym_cut => {
            try hg.addTailStrands(out, head_c.add(v3(-rx * 0.85, 0.0, 0.02)), 4, 0.22, 0.036, root_st, tip_st, -0.16);
            try hg.addTailStrands(out, head_c.add(v3(rx * 0.28, ry * 0.24, rz * 1.02)), 2, 0.30, 0.025, root_st, tip_st, 0.06);
            try hg.addHeadBand(out, head_c, rx, ry, rz, 0.46, 0.54, .{ 1.07, 1.08 }, .{ 1.06, 1.07 }, metal_st, trim_st, 12);
            try mu.addBox(out, head_c.add(v3(rx * 1.08, ry * 0.50, 0.01)), v3(1, 0, 0), v3(0, 1, 0), .{ 0.012, 0.022, 0.018 }, glow_st, .head);
        },
        .swept_war_mane => {
            try hg.addTailStrands(out, head_c.add(v3(-rx * 0.72, ry * 0.30, 0)), 7, 0.44, 0.052, root_st, tip_st, -0.24);
            try hg.addHeadBand(out, head_c, rx, ry, rz, 0.40, 0.55, .{ 1.08, 1.09 }, .{ 1.07, 1.08 }, trim_st, metal_st, 12);
            try mu.addBox(out, head_c.add(v3(rx * 1.06, ry * 0.48, -0.022)), v3(1, 0, 0), v3(0, 1, 0), .{ 0.014, 0.026, 0.032 }, trim_st, .head);
        },
        .horned_obsidian_crown => {
            try hg.addTailStrands(out, head_c.add(v3(-rx * 0.76, ry * 0.20, 0)), 6, 0.48, 0.050, root_st, tip_st, -0.18);
            try mu.addLoftedTube(out, &.{
                .{ .center = head_c.add(v3(0, ry * 0.48, 0)), .rx = rx * 1.12, .rz = rz * 1.12, .st = metal_st, .b0 = .head },
                .{ .center = head_c.add(v3(-0.01, ry * 0.92, 0)), .rx = rx * 0.92, .rz = rz * 0.92, .st = metal_st, .b0 = .head },
                .{ .center = head_c.add(v3(-0.015, ry * 1.08, 0)), .rx = 0.040, .rz = 0.036, .st = trim_st, .b0 = .head },
            }, 10, true, false);
            try mu.addBox(out, head_c.add(v3(rx * 1.10, ry * 0.58, 0)), v3(1, 0, 0), v3(0, 1, 0), .{ 0.018, 0.038, 0.024 }, glow_st, .head);
            try hg.addHornPair(out, head_c, rx, ry, rz, .{ 0.35, 0.72, 0.85 }, .{ 0.02, 0.14, 0.08 }, .{ -0.05, 0.16, 0.04 }, 0.03, true, false, .{ .{ 0.028, 0.022 }, .{ 0.020, 0.016 }, .{ 0.005, 0.005 } }, .{ metal_st, metal_st, glow_st });
        },
        .volibear_wild_mane => {
            try hg.addTailStrands(out, head_c.add(v3(-rx * 0.65, ry * 0.35, 0)), 9, 0.56, 0.064, root_st, tip_st, -0.28);
            for ([2]f32{ -0.85, 0.85 }) |zs| try hg.addTailStrands(out, head_c.add(v3(-rx * 0.15, ry * 0.58, zs * rz)), 3, 0.36, 0.044, root_st, tip_st, -0.10);
            try hg.addHornPair(out, head_c, rx, ry, rz, .{ 0.45, 0.72, 0.75 }, .{ 0.05, 0.11, 0.08 }, .{ -0.03, 0.12, 0.06 }, 0.03, false, true, .{ .{ 0.024, 0.020 }, .{ 0.018, 0.014 }, .{ 0.005, 0.005 } }, .{ metal_st, trim_st, glow_st });
        },
        .sett_crest => {
            for (0..5) |si| {
                const f = @as(f32, @floatFromInt(si)) / 4.0 * 2.0 - 1.0;
                const p0 = head_c.add(v3(0.01 - @abs(f) * 0.04, ry * 0.86, f * rz * 0.56));
                try mu.addOctPrism(out, p0, p0.add(v3(-0.09 - @abs(f) * 0.03, 0.11 + (1.0 - @abs(f)) * 0.04, f * 0.05)), .{ 0.034, 0.026 }, .{ 0.006, 0.006 }, 4, tip_st, .head);
            }
            try hg.addHeadBand(out, head_c, rx, ry, rz, 0.42, 0.52, .{ 1.08, 1.09 }, .{ 1.06, 1.07 }, trim_st, band_st, 12);
            try mu.emitShapesAt(out, &.{mu.mZ(mu.sOct(.{ 0.02, ry * 0.62, rz * 0.82 }, .{ 0.0, ry * 0.62 + 0.095, rz * 0.82 + 0.055 }, .{ 0.024, 0.012 }, .{ 0.004, 0.004 }, 4, 0))}, &.{band_st}, head_c, 4, .head);
        },
        else => {},
    }
}
