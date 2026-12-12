const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const weapons_extra = @import("weapons_extra.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;

const o = mu.sOct;
const p = mu.sOpri;
const b = mu.sBox;
const g = mu.sGem;

const hammer_base = [_]mu.ShapeOp{
    o(.{ 0, -0.34, 0 }, .{ 0, 0.74, 0 }, .{ 0.022, 0.022 }, .{ 0.026, 0.026 }, 8, 0),
    o(.{ 0, -0.36, 0 }, .{ 0, -0.31, 0 }, .{ 0.032, 0.032 }, .{ 0.028, 0.028 }, 8, 2),
    o(.{ 0, -0.47, 0 }, .{ 0, -0.36, 0 }, .{ 0.004, 0.004 }, .{ 0.034, 0.034 }, 4, 2),
    o(.{ 0, 0.50, 0 }, .{ 0, 0.57, 0 }, .{ 0.036, 0.036 }, .{ 0.046, 0.046 }, 8, 2),
    p(.{ -0.26, 0.77, 0 }, .{ 0.26, 0.77, 0 }, .{ 0, 1, 0 }, .{ 0.168, 0.142 }, .{ 0.168, 0.142 }, 8, 4),
    p(.{ -0.112, 0.77, 0 }, .{ 0.112, 0.77, 0 }, .{ 0, 1, 0 }, .{ 0.176, 0.150 }, .{ 0.176, 0.150 }, 8, 2),
    o(.{ 0, 0.92, 0 }, .{ 0, 1.02, 0 }, .{ 0.058, 0.042 }, .{ 0.008, 0.008 }, 4, 5),
    o(.{ 0, 0.55, 0 }, .{ 0, 0.63, 0 }, .{ 0.032, 0.032 }, .{ 0.068, 0.052 }, 4, 2),
};

const tang_ops = [_]mu.ShapeOp{
    o(.{ 0, -0.24, 0 }, .{ 0, 0.06, 0 }, .{ 0.016, 0.013 }, .{ 0.018, 0.015 }, 6, 0),
    b(.{ 0, 0.07, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0.044, 0.012, 0.034 }, 2),
    o(.{ 0, 0.08, 0 }, .{ 0, 0.96, 0 }, .{ 0.030, 0.008 }, .{ 0.022, 0.006 }, 4, 6),
    o(.{ 0, 0.96, 0 }, .{ 0.006, 1.14, 0 }, .{ 0.022, 0.006 }, .{ 0.003, 0.002 }, 4, 6),
    o(.{ -0.020, 0.10, 0 }, .{ -0.016, 0.88, 0 }, .{ 0.005, 0.007 }, .{ 0.004, 0.005 }, 4, 3),
};

const demon_ops = [_]mu.ShapeOp{
    o(.{ 0, -0.32, 0 }, .{ 0, 0.04, 0 }, .{ 0.020, 0.016 }, .{ 0.023, 0.018 }, 6, 0),
    o(.{ 0, -0.38, 0 }, .{ 0, -0.31, 0 }, .{ 0.030, 0.030 }, .{ 0.020, 0.020 }, 6, 2),
    b(.{ 0, 0.06, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0.13, 0.026, 0.034 }, 2),
    mu.mX(o(.{ 0.11, 0.07, 0 }, .{ 0.19, 0.18, 0 }, .{ 0.022, 0.016 }, .{ 0.006, 0.006 }, 4, 2)),
    o(.{ 0, 0.08, 0 }, .{ 0, 0.98, 0 }, .{ 0.095, 0.016 }, .{ 0.075, 0.012 }, 6, 1),
    o(.{ 0, 0.98, 0 }, .{ 0, 1.26, 0 }, .{ 0.075, 0.012 }, .{ 0.005, 0.003 }, 4, 1),
    o(.{ 0, 0.12, 0 }, .{ 0, 1.04, 0 }, .{ 0.016, 0.018 }, .{ 0.008, 0.012 }, 4, 3),
};

pub fn buildWeapon(out: *BakeMesh, prof: hs.HeroProfile, pivots: [hs.game_bone_count][3]f32) !void {
    const wp = pivots[@backingInt(hs.GameBone.weapon)];
    const op = pivots[@backingInt(hs.GameBone.offhand)];
    const origin = Vec3.init(wp[0], wp[1], wp[2]);
    const offhand = Vec3.init(op[0], op[1], op[2]);
    const pal = prof.pal;
    const styles = [_]mu.PartStyle{
        .{ .col = pal.cloth_pri, .rough = 0.75, .ao = 0.90, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth },
        .{ .col = pal.metal, .metal = 0.82, .rough = 0.30, .ao = 0.92, .edge = 0.72, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal },
        .{ .col = pal.trim, .metal = 0.88, .rough = 0.26, .ao = 0.96, .edge = 0.76, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal },
        .{ .col = pal.accent, .emissive = 0.24, .metal = 0.2, .rough = 0.20, .ao = 1.0, .edge = 0.82, .mat_id = hs.MatId.anime_glow, .fam_id = hs.Fam.glow },
        .{ .col = pal.cloth_pri, .metal = 0.56, .rough = 0.34, .ao = 0.90, .edge = 0.74, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_metal },
        .{ .col = pal.metal, .metal = 0.54, .rough = 0.34, .ao = 0.94, .edge = 0.78, .mat_id = hs.MatId.anime_accent, .fam_id = hs.Fam.anime_metal },
        .{ .col = .{ 0.48, 0.52, 0.58 }, .metal = 0.88, .rough = 0.22, .ao = 0.96, .edge = 0.85, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal },
        .{ .col = pal.cloth_sec, .metal = 0.25, .rough = 0.26, .ao = 0.96, .edge = 0.72, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_metal },
        .{ .col = .{ 0.66, 0.70, 0.78 }, .metal = 0.90, .rough = 0.20, .ao = 0.98, .edge = 0.85, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal },
        .{ .col = pal.accent, .emissive = 0.15, .metal = 0.2, .rough = 0.25, .ao = 1.0, .edge = 0.80, .mat_id = hs.MatId.anime_glow, .fam_id = hs.Fam.glow },
    };

    switch (prof.weapon) {
        .great_hammer => {
            try mu.emitShapesAt(out, &hammer_base, &styles, origin, 8, .weapon);
            const hc = origin.add(Vec3.init(0, 0.77, 0));
            const head_ops = [_]mu.ShapeOp{
                mu.mX(p(.{ 0.26, 0, 0 }, .{ 0.305, 0, 0 }, .{ 0, 1, 0 }, .{ 0.168, 0.142 }, .{ 0.130, 0.108 }, 8, 4)),
                mu.mZ(g(.{ 0, 0, 0.132 }, .{ 0, 0, 1 }, .{ 0, 1, 0 }, 0.095, 0.118, 0.022, 5)),
                mu.mZ(g(.{ 0, 0, 0.144 }, .{ 0, 0, 1 }, .{ 0, 1, 0 }, 0.062, 0.082, 0.032, 3)),
            };
            try mu.emitShapesAt(out, &head_ops, &styles, hc, 8, .weapon);
            for ([2]f32{ -1.0, 1.0 }) |sy| {
                const prongs = [_]mu.ShapeOp{
                    mu.mX(p(.{ 0.07, sy * 0.05, 0 }, .{ 0.22, sy * 0.245, 0 }, .{ 0, 0, 1 }, .{ 0.095, 0.052 }, .{ 0.012, 0.008 }, 4, 5)),
                    mu.mX(p(.{ 0.11, sy * 0.02, 0 }, .{ 0.255, sy * 0.135, 0 }, .{ 0, 0, 1 }, .{ 0.078, 0.036 }, .{ 0.010, 0.008 }, 4, 2)),
                };
                try mu.emitShapesAt(out, &prongs, &styles, hc, 4, .weapon);
            }
        },
        .tang_blade => try mu.emitShapesAt(out, &tang_ops, &styles, origin, 8, .weapon),
        .demon_greatsword => try mu.emitShapesAt(out, &demon_ops, &styles, origin, 8, .weapon),
        else => try weapons_extra.buildExtraWeapon(out, prof.weapon, origin, offhand, &styles),
    }
}
