const std = @import("std");
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = ms.Vec3;
const v3 = ms.v3;
const dir3 = ms.dir3;
const offK = ms.offK;
const lerpV = ms.lerpV;
const wp = ms.wp;
const crv = ms.crv;

const AbdomenWall = struct {
    k: f32,
    male_t: f32,
    y_top: f32,
    y_bot: f32,
    z_top: f32,
    z_bot: f32,
    z_mid_target: f32,
    waist_rx: f32,
    rectus_w_top: f32,
    rectus_w_mid: f32,
    rectus_w_bot: f32,
    alba_half_top: f32,
    alba_half_bot: f32,

    fn init(anc: *const ba.OsteoAnchors, sp: spec.CharSpec) AbdomenWall {
        const k = sp.height / 1.629;
        const male_t = ms.clamp01(sp.sex);
        const p_xiph = anc.sternum_line[4].mul(0.45).add(anc.sternum_line[5].mul(0.55));
        const p_sym = anc.pubic_symphysis;

        const z_top = p_xiph.z + (0.0055 + 0.0020 * male_t) * k;
        const z_bot = p_sym.z + 0.0065 * k;
        const z_mid_raw = 0.5 * (z_top + z_bot) + (0.0065 + 0.0045 * male_t) * k;
        const z_mid_target = @min(z_mid_raw, sp.waist_rz * (0.76 + 0.05 * male_t));

        const waist_rx = @max(sp.waist_rx, 0.080 * k);
        const rectus_w_mid = @min(waist_rx * (0.52 + 0.05 * male_t), (0.058 + 0.010 * male_t) * k);
        return .{
            .k = k,
            .male_t = male_t,
            .y_top = p_xiph.y + 0.005 * k,
            .y_bot = p_sym.y + 0.007 * k,
            .z_top = z_top,
            .z_bot = z_bot,
            .z_mid_target = z_mid_target,
            .waist_rx = waist_rx,
            .rectus_w_top = rectus_w_mid * (1.20 + 0.05 * male_t),
            .rectus_w_mid = rectus_w_mid,
            .rectus_w_bot = @max(0.022 * k, @abs(anc.pubic_crest[0].x) * 1.12),
            .alba_half_top = (0.0030 + 0.0006 * male_t) * k,
            .alba_half_bot = 0.0017 * k,
        };
    }

    fn evalSurface(self: AbdomenWall, vf: f32, x: f32) Vec3 {
        const v = ms.clamp01(vf);
        const y = ms.lerp(self.y_top, self.y_bot, v);
        const z_ctrl = 2.0 * self.z_mid_target - 0.5 * (self.z_top + self.z_bot);
        const om = 1.0 - v;
        const z_center = om * om * self.z_top + 2.0 * om * v * z_ctrl + v * v * self.z_bot;
        const lat_t = @min(@abs(x) / @max(self.waist_rx, 0.06), 1.32);
        return v3(x, y, z_center - 0.027 * self.k * lat_t * lat_t * (1.0 - 0.22 * v));
    }

    fn rectusOuterX(self: AbdomenWall, vf: f32) f32 {
        const v = ms.clamp01(vf);
        const upper = ms.lerp(self.rectus_w_top, self.rectus_w_mid, ms.smoothstep(0.0, 0.44, v));
        const mid_bow = (0.0022 * self.k) * @sin(ms.clamp01((v - 0.20) / 0.50) * std.math.pi);
        const lower_t = ms.smoothstep(0.54, 1.0, v);
        return ms.lerp(upper + mid_bow, self.rectus_w_bot, lower_t * lower_t * 0.78 + lower_t * 0.22);
    }

    fn rectusInnerX(self: AbdomenWall, vf: f32) f32 {
        return ms.lerp(self.alba_half_top, self.alba_half_bot, ms.smoothstep(0.18, 0.88, ms.clamp01(vf)));
    }

    fn evalInguinalArc(pcr: Vec3, asis: Vec3, t_in: f32, k: f32) Vec3 {
        const t = ms.clamp01(t_in);
        const sag = @sin(t * std.math.pi);
        return offK(lerpV(pcr, asis, t), k, 0.0, -0.0075 * sag, 0.0068 * sag);
    }
};

pub fn build(mb: *ms.MuscleBuilder) !void {
    const atlas = mb.atlas;
    const anc = mb.anchors;
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const male_t = ms.clamp01(sp.sex);
    const torso_mask = spec.partBit(.torso);
    const wall = AbdomenWall.init(anc, sp);
    const s_torso = mb.scope(.{ .origin_part = torso_mask, .insert_part = torso_mask, .wrap_part = torso_mask, .part0 = .torso }).withOutward(0.18, 0.18);

    {
        const xiph = anc.sternum_line[4].mul(0.28).add(anc.sternum_line[5].mul(0.72));
        const p_sym = anc.pubic_symphysis;
        const w_top = wall.alba_half_top * 1.15;
        const w_mid = (wall.alba_half_top * 0.78 + wall.alba_half_bot * 0.22) * 1.08;
        const w_bot = wall.alba_half_bot * 1.18;
        const orig = [3]Vec3{ xiph.add(v3(-w_top, 0.006 * k, 0.002 * k)), xiph.add(v3(0.0, 0.006 * k, 0.002 * k)), xiph.add(v3(w_top, 0.006 * k, 0.002 * k)) };
        const ins = [3]Vec3{ p_sym.add(v3(-w_bot, 0.006 * k, 0.003 * k)), p_sym.add(v3(0.0, 0.006 * k, 0.003 * k)), p_sym.add(v3(w_bot, 0.006 * k, 0.003 * k)) };
        const mid = [3]Vec3{
            ms.bezierMidCtrl(orig[0], offK(wall.evalSurface(0.50, -w_mid), k, 0, 0, -0.0014), ins[0]),
            ms.bezierMidCtrl(orig[1], offK(wall.evalSurface(0.50, 0.0), k, 0, 0, -0.0026), ins[1]),
            ms.bezierMidCtrl(orig[2], offK(wall.evalSurface(0.50, w_mid), k, 0, 0, -0.0014), ins[2]),
        };
        try s_torso.addApo(.{ .name = "linea_alba", .origin_curve = crv(&orig), .insert_curve = crv(&ins), .mid_curve = crv(&mid), .outward_hint = v3(0.0, 0.0, 1.0), .bone_clearance_mm = 1.6, .thickness = 0.0018, .nu = 8, .nv = 24 });
    }

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const arm_mask = ba.armMask(side);
        const s_arm = mb.scope(.{ .origin_part = torso_mask, .insert_part = arm_mask, .wrap_part = torso_mask | arm_mask, .part0 = .torso, .part1 = ba.armPart(side) }).withOutward(0.18, 0.18);

        const hum_down = ms.safeNorm(anc.hum_shaft[si][1].sub(anc.hum_shaft[si][0]), v3(side * 0.25, -0.96, 0.0));
        const groove = anc.bicipital_groove[si];
        const vol_pec_clav = ms.computeVolRatio(atlas.lmBind(.clavicle_med, side), atlas.lmBind(.bicipital_groove, side), anc.clavicle_curve[si][1], groove);
        const vol_pec_stern = ms.computeVolRatio(atlas.lmBind(.sternal_mid, side), atlas.lmBind(.bicipital_groove, side), anc.sternum_edge[si][3], groove);

        {
            const cor = anc.coracoid[si];
            try s_torso.withVol(vol_pec_clav).addSheet(.{
                .name = "pectoralis_minor",
                .origin_curve = crv(.{ lerpV(anc.rib_ant_mid[si][2], anc.rib_lat[si][1], 0.34), lerpV(anc.rib_ant_mid[si][3], anc.rib_lat[si][2], 0.36), lerpV(anc.rib_ant_mid[si][4], anc.rib_lat[si][3], 0.36) }),
                .insert_curve = crv(.{ offK(cor, k, -side * 0.006, -0.003, -0.005), offK(cor, k, -side * 0.003, -0.005, -0.005), offK(cor, k, side * 0.001, -0.007, -0.005) }),
                .mid_bias = v3(side * 0.002 * k, -0.002 * k, 0.0005 * k),
                .outward_hint = dir3(side * 0.36, 0.14, 0.92),
                .bone_clearance_mm = 1.1,
                .thickness_out = 0.0044,
                .thickness_in = 0.0018,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.84,
                .peak_v = 0.44,
                .fascicle_grooves = 2,
                .nu = 10,
                .nv = 14,
                .color_tone = 0.25,
                .epimysium = 0.14,
                .bio = .{ .pcsa_gain = 0.78, .sex_gain = 0.14, .concave_factor = 0.25, .anime_soften = 0.16 },
                .emit_proxy = false,
            });
        }

        {
            const cl0 = anc.clavicle_curve[si][0];
            const cl1 = anc.clavicle_curve[si][1];
            const cl2 = anc.clavicle_curve[si][2];
            const cl3 = anc.clavicle_curve[si][3];
            const clav_orig = [4]Vec3{
                offK(lerpV(anc.sternum_edge[si][0], cl0, 0.36), k, -side * 0.003, -0.005, 0.005),
                offK(cl1, k, 0.0, -0.004, 0.006),
                offK(cl2, k, 0.0, -0.004, 0.005),
                offK(lerpV(cl2, cl3, 0.74), k, 0.0, -0.004, 0.004),
            };
            const clav_ins = [3]Vec3{
                offK(groove.add(hum_down.mul(0.016 * k)), k, side * 0.002, 0.0, 0.0035),
                offK(groove.add(hum_down.mul(0.007 * k)), k, side * 0.002, 0.0, 0.0030),
                offK(groove.sub(hum_down.mul(0.002 * k)), k, side * 0.002, 0.0, 0.0025),
            };
            const z_clav_boost = ms.lerp(0.025, 0.031, male_t);
            const clav_mid = [4]Vec3{
                offK(lerpV(clav_orig[0], clav_ins[0], 0.44), k, side * 0.005, -0.006, z_clav_boost + 0.005),
                offK(lerpV(clav_orig[1], clav_ins[1], 0.46), k, side * 0.005, -0.004, z_clav_boost + 0.003),
                offK(lerpV(clav_orig[2], clav_ins[1], 0.48), k, side * 0.005, -0.002, z_clav_boost),
                offK(lerpV(clav_orig[3], clav_ins[2], 0.50), k, side * 0.004, -0.002, z_clav_boost - 0.004),
            };
            try s_arm.withVol(vol_pec_clav).addSheet(.{
                .name = "pectoralis_major_clavicular",
                .origin_curve = crv(&clav_orig),
                .insert_curve = crv(&clav_ins),
                .mid_curve = crv(&clav_mid),
                .outward_hint = dir3(side * 0.22, 0.14, 0.96),
                .bone_clearance_mm = 4.6,
                .thickness_out = ms.lerp(0.0116, 0.0154, male_t),
                .thickness_in = 0.0022,
                .edge_thick = 0.0020,
                .t_mtj0 = 0.020,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.050,
                .thick_u_curve = &.{ 0.96, 1.06, 1.04, 0.94, 0.80 },
                .peak_v = 0.44,
                .fascicle_grooves = 2,
                .nu = 16,
                .nv = 18,
                .color_tone = 0.55,
                .epimysium = 0.13,
                .shader_pennation = 0.33,
                .bio = .{ .pcsa_gain = 1.22, .sex_gain = 0.16, .concave_factor = 0.26, .ptosis_gain = 0.16, .anime_soften = 0.16 },
            });
        }

        {
            const st5 = lerpV(anc.sternum_edge[si][4], anc.sternum_edge[si][5], 0.68);
            const r5_ant = anc.rib_ant_mid[si][4];
            const r6_ant = anc.rib_ant_mid[si][5];
            const r6_abd = offK(lerpV(r5_ant, anc.costal_arch[si][0], 0.64), k, side * 0.010, -0.005, 0.014);
            const cleft_frac = ms.lerp(0.18, 0.12, male_t);
            const stPt = struct {
                fn run(p: Vec3, frac: f32, scale_k: f32) Vec3 {
                    return v3(p.x * frac, p.y, p.z + 0.0065 * scale_k);
                }
            }.run;

            const pec_orig = [8]Vec3{
                stPt(lerpV(anc.sternum_edge[si][0], anc.sternum_edge[si][1], 0.15), cleft_frac * 1.15, k),
                stPt(anc.sternum_edge[si][1], cleft_frac, k),
                stPt(anc.sternum_edge[si][2], cleft_frac, k),
                stPt(anc.sternum_edge[si][3], cleft_frac, k),
                stPt(anc.sternum_edge[si][4], cleft_frac * 1.05, k),
                offK(stPt(st5, cleft_frac * 1.25, k), k, side * 0.003, -0.003, 0.008),
                offK(lerpV(st5, r5_ant, 0.48), k, side * 0.003, -0.005, 0.015),
                r6_abd,
            };
            const pec_ins = [3]Vec3{
                offK(groove.add(hum_down.mul(0.004 * k)), k, side * 0.002, 0.0, 0.003),
                offK(groove.add(hum_down.mul(0.016 * k)), k, side * 0.002, 0.0, 0.003),
                offK(groove.add(hum_down.mul(0.028 * k)), k, side * 0.002, 0.0, 0.002),
            };
            const z_up = ms.lerp(0.032, 0.035, male_t);
            const z_mid_dome = ms.lerp(0.041, 0.044, male_t);
            const z_low_shelf = ms.lerp(0.037, 0.042, male_t);
            const lat_sq = ms.lerp(0.010, 0.028, male_t);
            const low_drop = ms.lerp(0.001, -0.013, male_t);
            const pec_mid = [6]Vec3{
                offK(lerpV(anc.rib_ant_mid[si][1], pec_ins[0], 0.28), k, side * 0.009, 0.002, z_up),
                offK(lerpV(anc.rib_ant_mid[si][2], pec_ins[0], 0.31), k, side * (0.013 + 0.006 * male_t), 0.001, z_mid_dome),
                offK(lerpV(anc.rib_ant_mid[si][3], pec_ins[1], 0.34), k, side * (0.015 + 0.010 * male_t), -0.002, z_mid_dome + 0.002),
                offK(lerpV(r5_ant, anc.rib_lat[si][3], 0.42 + 0.14 * male_t), k, side * lat_sq, low_drop, z_low_shelf),
                offK(lerpV(r6_ant, anc.rib_lat[si][4], 0.44 + 0.13 * male_t), k, side * (lat_sq * 0.94), low_drop + 0.004, z_low_shelf - 0.002),
                offK(lerpV(r6_abd, pec_ins[1], 0.40), k, side * (0.014 + 0.010 * male_t), low_drop + 0.006, z_low_shelf - 0.005),
            };
            const pec_thick_u: []const f32 = if (male_t >= 0.5) &.{ 0.90, 1.00, 1.08, 1.16, 1.24, 1.12, 0.78 } else &.{ 0.88, 0.96, 1.02, 1.02, 0.98, 0.90, 0.74 };
            try s_arm.withOutward(0.19, 0.19).withVol(vol_pec_stern).addSheet(.{
                .name = "pectoralis_major_sternocostal",
                .origin_curve = crv(&pec_orig),
                .insert_curve = crv(&pec_ins),
                .mid_curve = crv(&pec_mid),
                .outward_hint = dir3(side * 0.24, -0.07, 0.97),
                .bone_clearance_mm = ms.lerp(7.6, 6.6, male_t),
                .thickness_out = ms.lerp(0.0148, 0.0200, male_t),
                .thickness_in = 0.0022,
                .edge_thick = 0.0024,
                .t_mtj0 = 0.012,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.040,
                .thick_u_curve = pec_thick_u,
                .twist_180_insert = true,
                .peak_v = 0.40,
                .fascicle_grooves = 4,
                .nu = 26,
                .nv = 24,
                .color_tone = 0.54,
                .epimysium = 0.13,
                .shader_pennation = 0.33,
                .bio = .{ .pcsa_gain = 1.28, .sex_gain = 0.16, .concave_factor = 0.18, .ptosis_gain = 0.40, .anime_soften = 0.16 },
            });
        }

        {
            const ser_slips = [_]struct { name: []const u8, fwd: f32, w: f32, h: f32 }{
                .{ .name = "serratus_ant_r4", .fwd = 0.46, .w = 0.0156, .h = 0.0074 },
                .{ .name = "serratus_ant_r5", .fwd = 0.62, .w = 0.0176, .h = 0.0090 },
                .{ .name = "serratus_ant_r6", .fwd = 0.68, .w = 0.0184, .h = 0.0096 },
                .{ .name = "serratus_ant_r7", .fwd = 0.62, .w = 0.0180, .h = 0.0092 },
                .{ .name = "serratus_ant_r8", .fwd = 0.50, .w = 0.0170, .h = 0.0084 },
                .{ .name = "serratus_ant_r9", .fwd = 0.36, .w = 0.0150, .h = 0.0072 },
            };
            const ser_w_scale = ms.lerp(0.90, 1.05, male_t);
            const ser_h_scale = ms.lerp(0.78, 1.06, male_t);
            const ser_bio: ms.MuscleBioProfile = .{ .pcsa_gain = 0.94, .sex_gain = 0.12, .concave_factor = 0.14, .anime_soften = 0.14 };
            for (ser_slips, 0..) |sl, di| {
                const p_lat = anc.rib_lat[si][2 + di];
                const p_ant_ref = if (di == 0) anc.rib_ant_mid[si][3] else anc.costal_arch[si][di - 1];
                const p_post = anc.rib_post_angle[si][3 + di];
                const p_orig = offK(lerpV(p_lat, p_ant_ref, sl.fwd), k, side * 0.003, 0.0, 0.004);
                const p_ins = switch (di) {
                    0 => lerpV(anc.scapula_medial[si][1], anc.scapula_medial[si][2], 0.45),
                    1 => anc.scapula_medial[si][2],
                    2 => lerpV(anc.scapula_medial[si][2], anc.scapula_medial[si][3], 0.65),
                    3 => anc.scapula_medial[si][3],
                    4 => lerpV(anc.scapula_medial[si][3], anc.scapula_medial[si][4], 0.65),
                    else => anc.scapula_medial[si][4],
                };
                try s_torso.withBio(ser_bio).addSculpted(.{
                    .name = sl.name,
                    .origin = p_orig,
                    .insert = p_ins,
                    .waypoints = wp(.{ offK(lerpV(p_orig, p_lat, 0.28), k, side * 0.0075, 0.001, 0.0065), offK(p_lat, k, side * 0.0075, 0.002, 0.0030), offK(lerpV(p_lat, p_post, 0.56), k, side * 0.0055, 0.006, -0.0030) }),
                    .outward_hint = dir3(side * 0.84, -0.04, 0.54),
                    .bone_clearance_mm = 3.6,
                    .tendon_r0 = 0.0094 * ser_w_scale,
                    .tendon_r1 = 0.0062,
                    .tendon_flat0 = 0.46,
                    .tendon_flat1 = 0.34,
                    .belly_w = sl.w * ser_w_scale,
                    .belly_h_out = sl.h * ser_h_scale,
                    .belly_h_in = 0.0028,
                    .t_mtj0 = 0.020,
                    .t_mtj1 = 0.86,
                    .mtj_feather = 0.040,
                    .mtj_v_skew = 0.015,
                    .peak_t = 0.20,
                    .n_stations = 24,
                    .n_radial = 14,
                    .color_tone = 0.64,
                    .epimysium = 0.12,
                    .emit_proxy = false,
                });
            }
        }

        {
            const xiph_side = offK(lerpV(anc.sternum_line[4], anc.sternum_line[5], 0.25), k, side * wall.alba_half_top, 0.013, 0.011);
            const r5_ant = offK(anc.rib_ant_mid[si][4], k, 0.0, 0.013, 0.013);
            const r6_ant = offK(anc.rib_ant_mid[si][5], k, 0.0, 0.011, 0.013);
            const ca0 = offK(anc.costal_arch[si][0], k, 0.0, 0.011, 0.012);
            const ca1 = offK(anc.costal_arch[si][1], k, 0.0, 0.009, 0.011);
            const max_top_x = wall.rectus_w_top * 1.12;
            const clampX = struct {
                fn run(p: Vec3, s: f32, max_ax: f32) Vec3 {
                    return v3(s * @min(@abs(p.x), max_ax), p.y, p.z);
                }
            }.run;

            const rect_orig = [5]Vec3{
                xiph_side,
                clampX(lerpV(xiph_side, r5_ant, 0.62), side, max_top_x * 0.44),
                clampX(lerpV(r5_ant, r6_ant, 0.50), side, max_top_x * 0.72),
                clampX(lerpV(ca0, ca1, 0.34), side, max_top_x * 0.92),
                clampX(lerpV(ca0, ca1, 0.68), side, max_top_x),
            };
            const p_sym = anc.pubic_symphysis;
            const pcr = anc.pubic_crest[si];
            const rect_ins = [3]Vec3{
                offK(p_sym, k, side * wall.alba_half_bot, 0.007, 0.005),
                offK(lerpV(p_sym, pcr, 0.54), k, 0.0, 0.005, 0.004),
                offK(pcr, k, side * 0.002, 0.004, 0.003),
            };
            var rect_mid: [5]Vec3 = undefined;
            const x_in_mid = wall.rectusInnerX(0.48);
            const x_out_mid = wall.rectusOuterX(0.48);
            for (0..5) |iu| {
                const uf = @as(f32, @floatFromInt(iu)) / 4.0;
                rect_mid[iu] = ms.bezierMidCtrl(rect_orig[iu], wall.evalSurface(0.48, side * ms.lerp(x_in_mid, x_out_mid, uf)), ms.evalPolylineCatmull(&rect_ins, uf));
            }
            try s_torso.addSegmented(.{
                .name = "rectus_abdominis",
                .origin_curve = crv(&rect_orig),
                .insert_curve = crv(&rect_ins),
                .mid_curve = crv(&rect_mid),
                .outward_hint = dir3(side * 0.14, 0.0, 0.99),
                .bone_clearance_mm = 5.0,
                .thickness_out = ms.lerp(0.0118, 0.0172, male_t),
                .thickness_in = 0.0042,
                .edge_thick = 0.0018,
                .band_vs = if (side > 0.0) .{ 0.178, 0.408, 0.638 } else .{ 0.196, 0.426, 0.654 },
                .band_tilt = if (side > 0.0) -0.038 else -0.030,
                .band_half_w = 0.033,
                .t_mtj0 = 0.020,
                .t_mtj1 = 0.87,
                .nu = 16,
                .nv = 28,
                .color_tone = 0.48,
                .epimysium = 0.22,
                .bio = .{ .pcsa_gain = 0.90, .sex_gain = 0.14, .concave_factor = 0.24, .anime_soften = 0.18 },
            });
        }

        {
            const p_sym = anc.pubic_symphysis;
            const pcr = anc.pubic_crest[si];
            const asis = anc.asis[si];
            const sh_z_lift = ms.lerp(0.0042, 0.0056, male_t);
            const sh_orig = [3]Vec3{
                offK(wall.evalSurface(0.84, side * wall.rectusInnerX(0.84)), k, 0, 0, sh_z_lift * 0.72),
                offK(wall.evalSurface(0.84, side * 0.5 * (wall.rectusInnerX(0.84) + wall.rectusOuterX(0.84))), k, 0, 0, sh_z_lift),
                offK(wall.evalSurface(0.84, side * wall.rectusOuterX(0.84)), k, 0, 0, sh_z_lift * 0.65),
            };
            const sh_ins = [3]Vec3{
                offK(p_sym, k, side * wall.alba_half_bot * 0.75, 0.004, 0.004),
                offK(lerpV(p_sym, pcr, 0.52), k, 0.0, 0.003, 0.004),
                offK(pcr, k, side * 0.003, 0.002, 0.003),
            };
            const sh_mid = [3]Vec3{
                ms.bezierMidCtrl(sh_orig[0], offK(wall.evalSurface(0.92, side * wall.rectusInnerX(0.92)), k, 0, 0, sh_z_lift * 0.58), sh_ins[0]),
                ms.bezierMidCtrl(sh_orig[1], offK(wall.evalSurface(0.92, side * 0.5 * (wall.rectusInnerX(0.92) + wall.rectusOuterX(0.92))), k, 0, 0, sh_z_lift * 0.78), sh_ins[1]),
                ms.bezierMidCtrl(sh_orig[2], offK(wall.evalSurface(0.92, side * wall.rectusOuterX(0.92)), k, 0, 0, sh_z_lift * 0.50), sh_ins[2]),
            };

            const semi_orig = [3]Vec3{ offK(anc.costal_arch[si][1], k, 0, 0.002, 0.001), offK(lerpV(anc.costal_arch[si][1], anc.costal_arch[si][2], 0.50), k, 0, 0.001, 0.001), offK(anc.costal_arch[si][2], k, 0, 0.0, 0.001) };
            const semi_ins = [3]Vec3{ offK(pcr, k, -side * 0.002, 0.003, 0.002), offK(pcr, k, side * 0.003, 0.002, 0.002), AbdomenWall.evalInguinalArc(pcr, asis, 0.14, k) };
            const x_semi_c = wall.rectusOuterX(0.50);
            const semi_mid = [3]Vec3{
                ms.bezierMidCtrl(semi_orig[0], offK(wall.evalSurface(0.50, side * (x_semi_c - 0.005 * k)), k, 0, 0, -0.0038), semi_ins[0]),
                ms.bezierMidCtrl(semi_orig[1], offK(wall.evalSurface(0.50, side * x_semi_c), k, 0, 0, -0.0038), semi_ins[1]),
                ms.bezierMidCtrl(semi_orig[2], offK(wall.evalSurface(0.50, side * (x_semi_c + 0.005 * k)), k, 0, 0, -0.0038), semi_ins[2]),
            };

            const ing_dir = ms.safeNorm(pcr.sub(asis), v3(-side * 0.72, -0.64, 0.25));
            const ing_up = ms.safeNorm(v3(0, 1, 0).sub(ing_dir.mul(ing_dir.y)), v3(0, 1, 0));
            const ing_hw = 0.0050 * k;
            const ing_orig = [3]Vec3{ asis.add(ing_up.mul(ing_hw)), asis, asis.sub(ing_up.mul(ing_hw)) };
            const ing_ins = [3]Vec3{ pcr.add(ing_up.mul(ing_hw * 0.85)), pcr, pcr.sub(ing_up.mul(ing_hw * 0.85)) };
            const ing_arc_mid = AbdomenWall.evalInguinalArc(pcr, asis, 0.50, k);
            const ing_mid = [3]Vec3{
                ms.bezierMidCtrl(ing_orig[0], ing_arc_mid.add(ing_up.mul(ing_hw * 0.92)), ing_ins[0]),
                ms.bezierMidCtrl(ing_orig[1], ing_arc_mid, ing_ins[1]),
                ms.bezierMidCtrl(ing_orig[2], ing_arc_mid.sub(ing_up.mul(ing_hw * 0.92)), ing_ins[2]),
            };

            const abd_apos = [_]ms.ApoSpec{
                .{ .name = "rectus_sheath_lower", .origin_curve = crv(&sh_orig), .insert_curve = crv(&sh_ins), .mid_curve = crv(&sh_mid), .outward_hint = dir3(side * 0.14, -0.06, 0.99), .snap_origin = false, .bone_clearance_mm = 1.6, .thickness = 0.0018, .nu = 10, .nv = 12 },
                .{ .name = "linea_semilunaris", .origin_curve = crv(&semi_orig), .insert_curve = crv(&semi_ins), .mid_curve = crv(&semi_mid), .outward_hint = dir3(side * 0.42, 0.0, 0.91), .bone_clearance_mm = 1.6, .thickness = 0.0016, .nu = 6, .nv = 18 },
                .{ .name = "inguinal_ligament", .origin_curve = crv(&ing_orig), .insert_curve = crv(&ing_ins), .mid_curve = crv(&ing_mid), .outward_hint = dir3(side * 0.28, -0.22, 0.93), .bone_clearance_mm = 1.6, .thickness = 0.0024, .nu = 8, .nv = 14 },
            };
            try s_torso.addApoList(&abd_apos);
        }

        {
            const eo_digs = [_]struct { name: []const u8, fwd: f32, v: f32, w: f32, h: f32 }{
                .{ .name = "external_oblique_dig_r5", .fwd = 0.56, .v = 0.20, .w = 0.0126, .h = 0.0066 },
                .{ .name = "external_oblique_dig_r6", .fwd = 0.60, .v = 0.33, .w = 0.0138, .h = 0.0076 },
                .{ .name = "external_oblique_dig_r7", .fwd = 0.52, .v = 0.46, .w = 0.0140, .h = 0.0078 },
                .{ .name = "external_oblique_dig_r8", .fwd = 0.38, .v = 0.59, .w = 0.0138, .h = 0.0076 },
                .{ .name = "external_oblique_dig_r9", .fwd = 0.16, .v = 0.72, .w = 0.0144, .h = 0.0072 },
            };
            const dig_h_scale = ms.lerp(0.78, 1.08, male_t);
            const eo_bio: ms.MuscleBioProfile = .{ .pcsa_gain = 0.90, .sex_gain = 0.14, .concave_factor = 0.20, .anime_soften = 0.16 };
            for (eo_digs, 0..) |dg, di| {
                const p_orig = offK(lerpV(anc.rib_lat[si][3 + di], anc.costal_arch[si][di], dg.fwd), k, side * 0.004, if (di == 4) -0.001 else -0.006, 0.006);
                const x_edge = wall.rectusOuterX(dg.v) + (0.018 + 0.004 * @as(f32, @floatFromInt(di))) * k;
                const p_ins = offK(wall.evalSurface(dg.v, side * x_edge), k, 0.0, 0.0, 0.002);
                try s_torso.withBio(eo_bio).addSculpted(.{
                    .name = dg.name,
                    .origin = p_orig,
                    .insert = p_ins,
                    .waypoints = wp(.{ offK(lerpV(p_orig, p_ins, 0.22), k, side * 0.0105, 0.000, 0.0100), offK(lerpV(p_orig, p_ins, 0.56), k, side * 0.0075, -0.002, 0.0075) }),
                    .outward_hint = dir3(side * 0.72, -0.05, 0.69),
                    .snap_insert = false,
                    .bone_clearance_mm = 4.6,
                    .tendon_r0 = 0.0096,
                    .tendon_r1 = 0.0072,
                    .tendon_flat0 = 0.52,
                    .tendon_flat1 = 0.30,
                    .belly_w = dg.w * ms.lerp(0.88, 1.04, male_t),
                    .belly_h_out = dg.h * dig_h_scale,
                    .belly_h_in = 0.0028,
                    .t_mtj0 = 0.020,
                    .t_mtj1 = 0.94,
                    .mtj_feather = 0.040,
                    .mtj_v_skew = 0.0,
                    .peak_t = 0.26,
                    .n_stations = 18,
                    .n_radial = 12,
                    .color_tone = 0.43,
                    .epimysium = 0.16,
                    .emit_proxy = false,
                });
            }
        }

        {
            const asis = anc.asis[si];
            const pcr = anc.pubic_crest[si];
            const eo_ant_orig = [8]Vec3{
                offK(lerpV(anc.rib_lat[si][3], anc.costal_arch[si][0], 0.90), k, 0, 0.009, 0.011),
                offK(lerpV(anc.rib_lat[si][4], anc.costal_arch[si][1], 0.58), k, 0, 0.004, 0.008),
                offK(lerpV(anc.rib_lat[si][5], anc.costal_arch[si][2], 0.44), k, 0, 0.003, 0.006),
                offK(lerpV(anc.rib_lat[si][6], anc.costal_arch[si][3], 0.26), k, 0, 0.004, 0.006),
                offK(lerpV(anc.rib_lat[si][7], anc.costal_arch[si][4], 0.04), k, side * 0.003, 0.006, 0.006),
                offK(lerpV(anc.rib_10_12_tip[si][0], anc.rib_lat[si][7], 0.32), k, side * 0.004, 0.003, 0.004),
                offK(anc.rib_10_12_tip[si][0], k, side * 0.002, 0.002, 0.002),
                anc.rib_10_12_tip[si][1],
            };
            const eo_ant_ins = [8]Vec3{
                offK(wall.evalSurface(0.05, side * (wall.rectusOuterX(0.05) - 0.007 * k)), k, 0, 0, 0.0030),
                offK(wall.evalSurface(0.28, side * (wall.rectusOuterX(0.28) - 0.004 * k)), k, 0, 0, 0.0015),
                offK(wall.evalSurface(0.52, side * (wall.rectusOuterX(0.52) - 0.004 * k)), k, 0, 0, 0.0015),
                offK(wall.evalSurface(0.75, side * (wall.rectusOuterX(0.75) - 0.003 * k)), k, 0, 0, 0.0020),
                offK(pcr, k, side * 0.003, 0.003, 0.0035),
                AbdomenWall.evalInguinalArc(pcr, asis, 0.42, k),
                AbdomenWall.evalInguinalArc(pcr, asis, 0.88, k),
                offK(anc.iliac_crest[si][1], k, side * 0.002, 0.001, 0.002),
            };
            var eo_ant_mid: [8]Vec3 = undefined;
            for (0..8) |iu| {
                const uf = @as(f32, @floatFromInt(iu)) / 7.0;
                const p0 = eo_ant_orig[iu];
                const p1 = eo_ant_ins[iu];
                const pm_lin = lerpV(p0, p1, 0.44);
                const vf_est = ms.clamp01((wall.y_top - pm_lin.y) / @max(wall.y_top - wall.y_bot, 0.05));
                const surf_ref = wall.evalSurface(vf_est, pm_lin.x);
                const pad_x = ms.lerp(0.007, 0.012, male_t);
                const target = v3(
                    pm_lin.x + side * (pad_x + 0.007 * @sin(uf * std.math.pi)) * k,
                    pm_lin.y - 0.002 * k,
                    ms.lerp(@max(pm_lin.z + 0.015 * k, surf_ref.z + (0.007 - 0.001 * uf) * k), pm_lin.z + 0.007 * k, ms.smoothstep(0.68, 1.0, uf)),
                );
                eo_ant_mid[iu] = ms.bezierMidCtrl(p0, target, p1);
            }
            try s_torso.addSheet(.{
                .name = "external_oblique_anterior",
                .origin_curve = crv(&eo_ant_orig),
                .insert_curve = crv(&eo_ant_ins),
                .mid_curve = crv(&eo_ant_mid),
                .outward_hint = dir3(side * 0.68, -0.04, 0.73),
                .snap_insert = false,
                .bone_clearance_mm = 5.4,
                .thickness_out = ms.lerp(0.0102, 0.0132, male_t),
                .thickness_in = 0.0032,
                .edge_thick = 0.0020,
                .t_mtj0 = 0.022,
                .t_mtj1 = 0.76,
                .mtj_feather = 0.16,
                .mtj1_u_curve = &.{ 0.78, 0.83, 0.85, 0.84, 0.77, 0.65, 0.60, 0.82 },
                .thick_u_curve = &.{ 0.88, 0.98, 1.04, 1.08, 1.10, 1.06, 0.98, 0.88 },
                .peak_v = 0.36,
                .fascicle_grooves = 5,
                .nu = 24,
                .nv = 24,
                .color_tone = 0.40,
                .epimysium = 0.20,
                .shader_pennation = 0.33,
                .bio = .{ .pcsa_gain = 0.90, .sex_gain = 0.14, .concave_factor = 0.26, .anime_soften = 0.18 },
            });
        }

        {
            const eo_lat_orig = [5]Vec3{ lerpV(anc.rib_lat[si][6], anc.costal_arch[si][3], 0.14), anc.rib_lat[si][7], anc.rib_10_12_tip[si][0], anc.rib_10_12_tip[si][1], anc.rib_10_12_tip[si][2] };
            const eo_lat_ins = [6]Vec3{
                offK(anc.iliac_crest[si][0], k, side * 0.001, 0.001, 0.001),
                offK(anc.iliac_crest[si][1], k, side * 0.003, 0.001, 0.002),
                offK(anc.iliac_crest[si][2], k, side * 0.003, 0.001, 0.001),
                offK(anc.iliac_crest[si][3], k, side * 0.003, 0.001, 0.0),
                offK(anc.iliac_crest[si][5], k, side * 0.002, 0.001, -0.001),
                anc.iliac_crest[si][7],
            };
            const pad_bulge = ms.lerp(0.0082, 0.0152, male_t);
            const eo_lat_mid = [5]Vec3{
                ms.bezierMidCtrl(eo_lat_orig[0], offK(lerpV(eo_lat_orig[0], eo_lat_ins[0], 0.54), k, side * (pad_bulge * 0.42), -0.003, 0.004), eo_lat_ins[0]),
                ms.bezierMidCtrl(eo_lat_orig[1], offK(lerpV(eo_lat_orig[1], eo_lat_ins[1], 0.58), k, side * (pad_bulge * 0.90), -0.004, 0.004), eo_lat_ins[1]),
                ms.bezierMidCtrl(eo_lat_orig[2], offK(lerpV(eo_lat_orig[2], eo_lat_ins[3], 0.58), k, side * (pad_bulge * 1.06), -0.004, 0.000), eo_lat_ins[3]),
                ms.bezierMidCtrl(eo_lat_orig[3], offK(lerpV(eo_lat_orig[3], eo_lat_ins[4], 0.56), k, side * (pad_bulge * 0.92), -0.003, -0.005), eo_lat_ins[4]),
                ms.bezierMidCtrl(eo_lat_orig[4], offK(lerpV(eo_lat_orig[4], eo_lat_ins[5], 0.54), k, side * (pad_bulge * 0.68), -0.002, -0.008), eo_lat_ins[5]),
            };
            try s_torso.addSheet(.{
                .name = "external_oblique_iliac",
                .origin_curve = crv(&eo_lat_orig),
                .insert_curve = crv(&eo_lat_ins),
                .mid_curve = crv(&eo_lat_mid),
                .outward_hint = dir3(side * 0.94, 0.02, 0.34),
                .bone_clearance_mm = 3.2,
                .thickness_out = ms.lerp(0.0102, 0.0156, male_t),
                .thickness_in = 0.0036,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.032,
                .t_mtj1 = 0.91,
                .mtj_feather = 0.075,
                .thick_u_curve = &.{ 0.66, 1.02, 1.14, 1.02, 0.78 },
                .peak_v = ms.lerp(0.60, 0.68, male_t),
                .fascicle_grooves = 4,
                .nu = 18,
                .nv = 18,
                .color_tone = 0.43,
                .epimysium = 0.16,
                .bio = .{ .pcsa_gain = 0.92, .sex_gain = 0.14, .concave_factor = 0.26, .anime_soften = 0.16 },
            });
        }
    }
}
