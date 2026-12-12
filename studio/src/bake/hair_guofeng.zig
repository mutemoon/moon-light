const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const hair_extra = @import("hair_extra.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;
const v3 = mu.v3;

fn addDome(out: *BakeMesh, head_c: Vec3, rx: f32, ry: f32, rz: f32, n_theta: usize, phi0: f32, front_thr: f32, front_span: f32, min_y0: f32, min_y_k: f32, r_base: f32, y_scale: f32, is_helm: bool, st: mu.PartStyle) !void {
    const N_PHI: usize = 6;
    var rings: [N_PHI + 1][16]u32 = undefined;
    for (0..N_PHI + 1) |pi| {
        const fp = @as(f32, @floatFromInt(pi)) / @as(f32, N_PHI);
        const phi = phi0 + fp * (std.math.pi * 0.5 - phi0);
        const cp = @cos(phi);
        const sp_a = @sin(phi);
        for (0..n_theta) |ti| {
            const theta = @as(f32, @floatFromInt(ti)) * std.math.tau / @as(f32, @floatFromInt(n_theta));
            const ct = @cos(theta);
            const st_a = @sin(theta);
            const lift = std.math.clamp((ct - front_thr) / front_span, 0.0, 1.0);
            const y_frac = @max(sp_a, min_y0 + lift * min_y_k);
            const r_scale = r_base + 0.04 * (1.0 - fp);
            const back_ext: f32 = if (!is_helm) 1.0 else if (ct < 0) 1.0 + (-ct) * 0.24 else 1.08;
            const side_flare: f32 = if (!is_helm) 1.0 else 1.0 + @abs(st_a) * (1.0 - fp) * 0.14;
            const p = head_c.add(v3(ct * cp * rx * r_scale * back_ext, y_frac * ry * y_scale, st_a * cp * rz * r_scale * side_flare));
            rings[pi][ti] = try out.addVert(mu.makeVertex(p, p.sub(head_c).norm(), st, .head, 1.0, .head));
        }
    }
    for (0..N_PHI) |pi| for (0..n_theta) |ti| try out.addQuad(rings[pi][ti], rings[pi][(ti + 1) % n_theta], rings[pi + 1][(ti + 1) % n_theta], rings[pi + 1][ti]);
}

pub fn addHeadBand(out: *BakeMesh, head_c: Vec3, rx: f32, ry: f32, rz: f32, y0: f32, y1: f32, r0: [2]f32, r1: [2]f32, st0: mu.PartStyle, st1: mu.PartStyle, segs: usize) !void {
    try mu.addLoftedTube(out, &.{
        .{ .center = head_c.add(v3(0, ry * y0, 0)), .rx = rx * r0[0], .rz = rz * r0[1], .st = st0, .b0 = .head },
        .{ .center = head_c.add(v3(0, ry * y1, 0)), .rx = rx * r1[0], .rz = rz * r1[1], .st = st1, .b0 = .head },
    }, segs, false, false);
}

pub fn addHornPair(out: *BakeMesh, head_c: Vec3, rx: f32, ry: f32, rz: f32, p0k: [3]f32, d1: [3]f32, d2: [3]f32, dy_asym: f32, asym_neg: bool, bump_p2: bool, rad: [3][2]f32, sts: [3]mu.PartStyle) !void {
    for ([2]f32{ -1.0, 1.0 }) |sd| {
        const bump = if ((sd < 0) == asym_neg) dy_asym else 0.0;
        const p0 = head_c.add(v3(rx * p0k[0], ry * p0k[1], sd * rz * p0k[2]));
        const p1 = p0.add(v3(d1[0], d1[1] + (if (!bump_p2) bump else 0.0), sd * d1[2]));
        const p2 = p1.add(v3(d2[0], d2[1] + (if (bump_p2) bump else 0.0), sd * d2[2]));
        try mu.addLoftedTube(out, &.{
            .{ .center = p0, .rx = rad[0][0], .rz = rad[0][1], .st = sts[0], .b0 = .head },
            .{ .center = p1, .rx = rad[1][0], .rz = rad[1][1], .st = sts[1], .b0 = .head },
            .{ .center = p2, .rx = rad[2][0], .rz = rad[2][1], .st = sts[2], .b0 = .head },
        }, 6, true, true);
    }
}

pub fn buildHair(out: *BakeMesh, prof: hs.HeroProfile, sp: spec.CharSpec, hr: hs.HangRig) !void {
    const pal = prof.pal;
    const head_c = hr.toGame(v3(0, sp.headCenterY(), 0.004));
    const rx = sp.head_d * 0.5 * hr.scale;
    const ry = sp.head_h * 0.5 * hr.scale;
    const rz = sp.head_w * 0.5 * hr.scale;

    const root_st: mu.PartStyle = .{ .col = pal.hair, .rough = 0.42, .ao = 0.88, .edge = 0.55, .mat_id = hs.MatId.anime_hair, .fam_id = hs.Fam.anime_hair };
    const tip_st: mu.PartStyle = .{ .col = pal.hair_tip, .rough = 0.36, .ao = 0.96, .edge = 0.62, .mat_id = hs.MatId.anime_hair, .fam_id = hs.Fam.anime_hair };
    const trim_st: mu.PartStyle = .{ .col = pal.trim, .metal = 0.85, .rough = 0.28, .ao = 0.95, .edge = 0.68, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
    const band_st: mu.PartStyle = .{ .col = pal.accent, .rough = 0.50, .ao = 0.95, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
    const shell_st: mu.PartStyle = .{ .col = pal.metal, .metal = 0.44, .rough = 0.38, .ao = 0.90, .edge = 0.68, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
    const glow_st: mu.PartStyle = .{ .col = pal.accent, .emissive = 0.28, .rough = 0.22, .ao = 0.98, .mat_id = hs.MatId.anime_glow, .fam_id = hs.Fam.glow };

    if (prof.hair == .martial_topknot or prof.hair == .swordsman_ponytail) {
        try addTacticalVisorHelmet(out, head_c, rx, ry, rz, shell_st, trim_st, glow_st, prof.hair == .martial_topknot);
        return;
    }

    try addDome(out, head_c, rx, ry, rz, 16, -0.35, 0.18, 0.82, -0.35, 0.88, 1.07, 1.08, false, root_st);

    for (0..7) |bi| {
        const f = @as(f32, @floatFromInt(bi)) / 6.0 * 2.0 - 1.0;
        const yaw = f * 0.72 + (if (bi % 2 == 0) @as(f32, 0.05) else -0.04);
        const fib: f32 = @floatFromInt(bi);
        const len_k: f32 = switch (prof.hair) {
            .martial_topknot, .swept_war_mane, .horned_obsidian_crown => 0.52 + 0.14 * @abs(f) + 0.08 * @sin(fib * 1.9),
            .swordsman_ponytail, .noble_chignon, .ribbon_twin_long => 0.62 + 0.18 * @max(0.0, f) + 0.10 * @cos(fib * 2.3),
            .shattered_bob, .silver_asym_cut => 0.58 + 0.24 * @max(0.0, -f) + 0.08 * @sin(fib * 2.1),
            .wild_long, .volibear_wild_mane, .sett_crest => 0.68 + 0.20 * @abs(f) + 0.12 * @sin(fib * 2.7),
        };
        const dir = v3(@cos(yaw), 0, @sin(yaw)).norm();
        const right = v3(-dir.z, 0, dir.x);
        const hw = 0.022 + 0.008 * @abs(f);
        try mu.addThickRibbon(out, &.{
            .{ .p = head_c.add(v3(dir.x * rx * 0.96, ry * 0.86, dir.z * rz * 0.96)), .right = right, .half_w = hw, .thick = 0.014, .st = root_st, .b0 = .head },
            .{ .p = head_c.add(v3(dir.x * rx * 1.15, ry * (0.62 - 0.25 * len_k), dir.z * rz * 1.15)), .right = right, .half_w = hw * 0.78, .thick = 0.011, .st = root_st, .b0 = .head },
            .{ .p = head_c.add(v3(dir.x * rx * 1.10, ry * (0.45 - 0.65 * len_k), dir.z * rz * 1.12)), .right = right, .half_w = hw * 0.18, .thick = 0.005, .st = tip_st, .b0 = .head },
        });
    }

    for ([2][2]f32{ .{ -1.0, 0.95 }, .{ 1.0, 1.15 } }) |sl| {
        try mu.addThickRibbon(out, &.{
            .{ .p = head_c.add(v3(rx * 0.30, ry * 0.55, sl[0] * rz * 1.06)), .right = v3(1, 0, 0), .half_w = 0.026, .thick = 0.016, .st = root_st, .b0 = .head },
            .{ .p = head_c.add(v3(rx * 0.45, ry * 0.05, sl[0] * rz * 1.12)), .right = v3(1, 0, 0), .half_w = 0.022, .thick = 0.012, .st = root_st, .b0 = .head },
            .{ .p = head_c.add(v3(rx * 0.55, -ry * (0.65 * sl[1]), sl[0] * rz * 0.94)), .right = v3(1, 0, 0), .half_w = 0.006, .thick = 0.005, .st = tip_st, .b0 = .head },
        });
    }

    if (prof.hair == .wild_long) {
        try addTailStrands(out, head_c.add(v3(-rx * 0.72, ry * 0.25, 0)), 8, 0.56, 0.056, root_st, tip_st, -0.18);
        try addHornPair(out, head_c, rx, ry, rz, .{ 0.62, 0.70, 0.55 }, .{ 0.03, 0.09, 0.045 }, .{ -0.04, 0.11, 0.05 }, 0.025, false, false, .{ .{ 0.020, 0.016 }, .{ 0.014, 0.011 }, .{ 0.004, 0.004 } }, .{ trim_st, trim_st, band_st });
    } else {
        try hair_extra.buildExtraHair(out, prof, head_c, rx, ry, rz, root_st, tip_st, trim_st, band_st);
    }
}

pub fn addTailStrands(out: *BakeMesh, origin: Vec3, count: usize, length: f32, width: f32, st_root: mu.PartStyle, st_tip: mu.PartStyle, back_sweep: f32) !void {
    for (0..count) |i| {
        const f = if (count <= 1) 0.0 else @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(count - 1)) * 2.0 - 1.0;
        const spread_z = f * width * 1.35;
        const drop = length * (0.85 + 0.25 * (1.0 - @abs(f)));
        const r = v3(-spread_z * 0.3, 0, 1).norm();
        try mu.addThickRibbon(out, &.{
            .{ .p = origin.add(v3(0, 0, spread_z * 0.3)), .right = r, .half_w = width * 0.65, .thick = 0.022, .st = st_root, .b0 = .head },
            .{ .p = origin.add(v3(back_sweep * 0.55 - 0.05, -drop * 0.38, spread_z * 0.85)), .right = r, .half_w = width * 0.55, .thick = 0.016, .st = st_root, .b0 = .head },
            .{ .p = origin.add(v3(back_sweep * 0.75 - 0.08, -drop, spread_z * 1.05)), .right = r, .half_w = width * 0.14, .thick = 0.006, .st = st_tip, .b0 = .head },
        });
    }
}

pub fn addRibbonTail(out: *BakeMesh, origin: Vec3, length: f32, half_w: f32, st: mu.PartStyle) !void {
    try mu.addThickRibbon(out, &.{
        .{ .p = origin, .right = v3(0, 0, 1), .half_w = half_w, .thick = 0.007, .st = st, .b0 = .head },
        .{ .p = origin.add(v3(-0.14, -length * 0.45, 0.03)), .right = v3(0, 0, 1), .half_w = half_w * 0.9, .thick = 0.006, .st = st, .b0 = .head },
        .{ .p = origin.add(v3(-0.24, -length, -0.02)), .right = v3(0, 0, 1), .half_w = half_w * 1.1, .thick = 0.005, .st = st, .b0 = .head },
    });
}

fn addTacticalVisorHelmet(out: *BakeMesh, head_c: Vec3, rx: f32, ry: f32, rz: f32, shell_st: mu.PartStyle, trim_st: mu.PartStyle, glow_st: mu.PartStyle, heavy_crest: bool) !void {
    try addDome(out, head_c, rx, ry, rz, 12, -0.58, 0.20, 0.80, -0.58, 0.96, 1.20, 1.18, true, shell_st);

    const brow_y = head_c.y + ry * 0.42;
    for (0..6) |vi| {
        const a0 = -1.02 + (@as(f32, @floatFromInt(vi)) / 6.0) * 2.04;
        const a1 = -1.02 + (@as(f32, @floatFromInt(vi + 1)) / 6.0) * 2.04;
        const p0 = v3(head_c.x + @cos(a0) * rx * 1.28, brow_y - @abs(a0) * ry * 0.16, head_c.z + @sin(a0) * rz * 1.22);
        const p1 = v3(head_c.x + @cos(a1) * rx * 1.28, brow_y - @abs(a1) * ry * 0.16, head_c.z + @sin(a1) * rz * 1.22);
        try mu.addOrientedPrism(out, p0, p1, v3(0, 1, 0), .{ 0.020, 0.014 }, .{ 0.020, 0.014 }, 4, trim_st, .head);
        if (vi >= 1 and vi < 5) {
            try mu.addOrientedPrism(out, p0.add(v3(-0.005, -0.012, 0)), p1.add(v3(-0.005, -0.012, 0)), v3(0, 1, 0), .{ 0.008, 0.006 }, .{ 0.008, 0.006 }, 4, glow_st, .head);
        }
    }

    const sts = [3]mu.PartStyle{ shell_st, trim_st, glow_st };
    const p_op = mu.sOpri;
    const b_op = mu.sBox;
    const cp = .{ rx * 1.18, ry * 0.56, 0 };
    const base_ops = [_]mu.ShapeOp{
        mu.mZ(p_op(.{ rx * 0.24, ry * 0.14, rz * 1.26 }, .{ rx * 0.72, -ry * 0.44, rz * 1.04 }, .{ 1, 0, 0 }, .{ 0.036, 0.024 }, .{ 0.028, 0.020 }, 4, 0)),
        mu.mZ(p_op(.{ rx * 0.72, -ry * 0.44, rz * 1.04 }, .{ rx * 0.80, -ry * 0.82, rz * 0.48 }, .{ 1, 0, 0 }, .{ 0.028, 0.018 }, .{ 0.018, 0.016 }, 4, 0)),
        mu.mZ(b_op(.{ -rx * 0.04, ry * 0.04, rz * 1.26 }, .{ 0, 0, 1 }, .{ 0, 1, 0 }, .{ 0.026, 0.046, 0.042 }, 1)),
        mu.mZ(b_op(.{ rx * 0.08, ry * 0.10, rz * 1.38 }, .{ 0, 0, 1 }, .{ 0, 1, 0 }, .{ 0.008, 0.012, 0.010 }, 2)),
        p_op(.{ rx * 0.80, -ry * 0.82, -rz * 0.48 }, .{ rx * 0.80, -ry * 0.82, rz * 0.48 }, .{ 0, 1, 0 }, .{ 0.018, 0.016 }, .{ 0.018, 0.016 }, 4, 1),
        b_op(cp, .{ 0.9806, 0.1961, 0 }, .{ 0, 1, 0 }, .{ 0.022, 0.036, 0.022 }, 1),
        b_op(.{ cp[0] + 0.016, cp[1] + 0.004, 0 }, .{ 0.9806, 0.1961, 0 }, .{ 0, 1, 0 }, .{ 0.010, 0.020, 0.012 }, 2),
    };
    try mu.emitShapesAt(out, &base_ops, &sts, head_c, 4, .head);
    try mu.addLoftedTube(out, &.{
        .{ .center = head_c.add(v3(-rx * 0.06, -ry * 1.48, 0)), .rx = rx * 0.84, .rz = rz * 0.92, .st = trim_st, .b0 = .neck, .w0 = 0.55, .b1 = .chest },
        .{ .center = head_c.add(v3(-rx * 0.10, -ry * 1.04, 0)), .rx = rx * 0.78, .rz = rz * 0.82, .st = trim_st, .b0 = .neck, .w0 = 0.80, .b1 = .head },
        .{ .center = head_c.add(v3(-rx * 0.12, -ry * 0.68, 0)), .rx = rx * 0.72, .rz = rz * 0.76, .st = trim_st, .b0 = .head, .w0 = 0.85, .b1 = .neck },
    }, 8, false, false);

    const crest_ops = if (heavy_crest) &[_]mu.ShapeOp{
        mu.mZ(p_op(.{ cp[0] + 0.010, cp[1] - 0.008, 0.012 }, .{ cp[0] - 0.045, cp[1] + 0.095, 0.145 }, .{ 1, 0, 0 }, .{ 0.016, 0.008 }, .{ 0.014, 0.006 }, 4, 0)),
        mu.mZ(p_op(.{ cp[0] - 0.045, cp[1] + 0.095, 0.145 }, .{ cp[0] - 0.085, cp[1] + 0.155, 0.215 }, .{ 1, 0, 0 }, .{ 0.014, 0.006 }, .{ 0.004, 0.003 }, 4, 0)),
        p_op(.{ rx * 0.85, ry * 1.12, 0 }, .{ -rx * 1.05, ry * 1.26, 0 }, .{ 0, 1, 0 }, .{ 0.028, 0.018 }, .{ 0.044, 0.014 }, 4, 1),
        p_op(.{ rx * 0.55, ry * 1.18, 0 }, .{ -rx * 0.72, ry * 1.29, 0 }, .{ 0, 1, 0 }, .{ 0.008, 0.006 }, .{ 0.009, 0.006 }, 4, 2),
    } else &[_]mu.ShapeOp{
        mu.mZ(p_op(.{ cp[0] + 0.010, cp[1] - 0.006, 0.010 }, .{ cp[0] - 0.075, cp[1] + 0.115, 0.140 }, .{ 1, 0, 0 }, .{ 0.013, 0.006 }, .{ 0.004, 0.003 }, 4, 0)),
        mu.mZ(p_op(.{ -rx * 0.35, ry * 0.64, rz * 0.78 }, .{ -rx * 1.38, ry * 1.12, rz * 1.08 }, .{ 1, 0, 0 }, .{ 0.022, 0.009 }, .{ 0.005, 0.004 }, 4, 1)),
        p_op(.{ rx * 0.55, ry * 1.08, 0 }, .{ -rx * 1.02, ry * 1.18, 0 }, .{ 0, 1, 0 }, .{ 0.020, 0.012 }, .{ 0.030, 0.008 }, 4, 1),
        p_op(.{ -rx * 0.10, ry * 1.15, 0 }, .{ -rx * 0.85, ry * 1.22, 0 }, .{ 0, 1, 0 }, .{ 0.006, 0.005 }, .{ 0.006, 0.005 }, 4, 2),
    };
    try mu.emitShapesAt(out, crest_ops, &sts, head_c, 4, .head);
}
