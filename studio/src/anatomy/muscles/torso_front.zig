//! L2 Myology Module 2: Anterior Torso Musculature (`muscle_torso_front.zig`).
//! First-principles museum-grade écorché sculpture covering:
//!   1. Pectoralis Major: Seamless Clavicular + Sternocostal/Abdominal Heads w/ 180-deg axillary fold twist,
//!      refined deltopectoral groove, bold square lower male pec border & soft planar female base
//!   2. Pectoralis Minor: Deep sub-clavicular / coracoid rib support (tucked cleanly beneath Pec Major)
//!   3. Serratus Anterior: 6 broad rib-hugging digitations (Ribs 4..9 -> medial scapular border & inf. angle)
//!      forming sculpted "shark gill" interdigitations with the External Oblique digitations
//!   4. Rectus Abdominis: High-relief segmented abdominal column w/ 3 oblique asymmetric tendinous intersections,
//!      broad 5th-7th costal origin & graceful tapered pubic insertion
//!   5. Linea Alba + Lower Anterior Rectus Sheath + Recessed Arcuate Linea Semilunaris + Inguinal Ligament
//!   6. External Oblique: 4 interlocking upper rib digitations (Ribs 5..8) + Full Anterior Sheet w/ crescentic
//!      semilunar aponeurosis -> shared Inguinal Ligament arc + Sculpted Iliac Crest Flank Pad (Apollo belt)
const std = @import("std");
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = ms.Vec3;

/// Shared parametric anterior & anterolateral abdominal wall frame derived purely from posed L1 OsteoAnchors + CharSpec.
/// Guarantees seamless continuity with zero gaps or z-fighting across Rectus Abdominis, Linea Alba,
/// Linea Semilunaris, Lower Rectus Sheath, Inguinal Ligament, and External Oblique aponeurosis in all presets.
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
        // Upper rectus reaches across 5th-7th costal cartilages right up to lower gladiolus / xiphisternal junction
        const p_xiph = anc.sternum_line[4].mul(0.45).add(anc.sternum_line[5].mul(0.55));
        const p_sym = anc.pubic_symphysis;

        const z_top = p_xiph.z + (0.0055 + 0.0020 * male_t) * k;
        const z_bot = p_sym.z + 0.0065 * k;
        // Mid-abdominal wall follows natural gentle anterior arc between xiphoid & pubic symphysis,
        // bounded strictly inside `sp.waist_rz` so neither male nor female bellies protrude through skin.
        const z_lin = 0.5 * (z_top + z_bot);
        const z_mid_raw = z_lin + (0.0065 + 0.0045 * male_t) * k;
        const z_mid_cap = sp.waist_rz * (0.76 + 0.05 * male_t);
        const z_mid_target = @min(z_mid_raw, z_mid_cap);

        const waist_rx = @max(sp.waist_rx, 0.080 * k);
        // Rectus lateral width scales naturally with ribcage / waist breadth (sleeker in female / anime)
        const rectus_w_mid = @min(waist_rx * (0.52 + 0.05 * male_t), (0.058 + 0.010 * male_t) * k);
        const rectus_w_top = rectus_w_mid * (1.20 + 0.05 * male_t);
        const rectus_w_bot = @max(0.022 * k, @abs(anc.pubic_crest[0].x) * 1.12);

        return .{
            .k = k,
            .male_t = male_t,
            .y_top = p_xiph.y + 0.005 * k,
            .y_bot = p_sym.y + 0.007 * k,
            .z_top = z_top,
            .z_bot = z_bot,
            .z_mid_target = z_mid_target,
            .waist_rx = waist_rx,
            .rectus_w_top = rectus_w_top,
            .rectus_w_mid = rectus_w_mid,
            .rectus_w_bot = rectus_w_bot,
            .alba_half_top = (0.0030 + 0.0006 * male_t) * k,
            .alba_half_bot = 0.0017 * k,
        };
    }

    /// Evaluates anterior abdominal mid-surface position at vertical fraction `vf in [0, 1]`
    /// (0 = 5th costal cartilage/xiphisternal junction -> 1 = pubic crest) and signed lateral offset `x`.
    fn evalSurface(self: AbdomenWall, vf: f32, x: f32) Vec3 {
        const v = ms.clamp01(vf);
        const y = ms.lerp(self.y_top, self.y_bot, v);
        // Smooth quadratic sagittal profile through (0, z_top), (0.5, z_mid_target), (1, z_bot)
        const z_ctrl = 2.0 * self.z_mid_target - 0.5 * (self.z_top + self.z_bot);
        const om = 1.0 - v;
        const z_center = om * om * self.z_top + 2.0 * om * v * z_ctrl + v * v * self.z_bot;
        // Cylindrical anterior abdominal curvature receding posteriorly toward lateral flanks
        const ax = @abs(x);
        const lat_t = @min(ax / @max(self.waist_rx, 0.06), 1.32);
        const z_curve = -0.027 * self.k * lat_t * lat_t * (1.0 - 0.22 * v);
        return Vec3.init(x, y, z_center + z_curve);
    }

    /// Lateral edge X magnitude of the Rectus Abdominis (curved Linea Semilunaris) at vertical fraction `vf`.
    /// Broad across 5th-7th costal arch, subtly sinuous across mid-waist, gracefully tapering below umbilicus to pubis.
    fn rectusOuterX(self: AbdomenWall, vf: f32) f32 {
        const v = ms.clamp01(vf);
        const upper = ms.lerp(self.rectus_w_top, self.rectus_w_mid, ms.smoothstep(0.0, 0.44, v));
        // Subtle organic hourglass/barrel bow around umbilicus before spear-tip taper
        const mid_bow = (0.0022 * self.k) * @sin(ms.clamp01((v - 0.20) / 0.50) * std.math.pi);
        const lower_t = ms.smoothstep(0.54, 1.0, v);
        const taper = lower_t * lower_t * 0.78 + lower_t * 0.22;
        return ms.lerp(upper + mid_bow, self.rectus_w_bot, taper);
    }

    /// Medial edge X magnitude of the Rectus Abdominis (bordering Linea Alba) at vertical fraction `vf`.
    fn rectusInnerX(self: AbdomenWall, vf: f32) f32 {
        const v = ms.clamp01(vf);
        return ms.lerp(self.alba_half_top, self.alba_half_bot, ms.smoothstep(0.18, 0.88, v));
    }

    /// Shared Poupart's Inguinal Ligament sling arc from `pcr` (t = 0) -> `asis` (t = 1).
    /// Used by BOTH `inguinal_ligament` and `external_oblique_anterior` inferior edge for a watertight Apollo belt seam!
    fn evalInguinalArc(pcr: Vec3, asis: Vec3, t_in: f32, k: f32) Vec3 {
        const t = ms.clamp01(t_in);
        const base = ms.lerpV(pcr, asis, t);
        const sag = @sin(t * std.math.pi);
        return base.add(Vec3.init(0.0, -0.0075 * k * sag, 0.0068 * k * sag));
    }

    /// Computes quadratic Bezier midpoint control point `pm` so the curve passes through `p_target` at `v = 0.5`.
    fn bezierMidCtrl(p0: Vec3, p_target: Vec3, p1: Vec3) Vec3 {
        return p_target.mul(2.0).sub(p0.add(p1).mul(0.5));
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

    // =========================================================================
    // 1. LINEA ALBA (Refined Recessed Midline Collagen Seam: Xiphisternal -> Pubic Symphysis)
    // =========================================================================
    {
        const xiph = anc.sternum_line[4].mul(0.28).add(anc.sternum_line[5].mul(0.72));
        const p_sym = anc.pubic_symphysis;
        const w_top = wall.alba_half_top * 1.15;
        const w_mid = (wall.alba_half_top * 0.78 + wall.alba_half_bot * 0.22) * 1.08;
        const w_bot = wall.alba_half_bot * 1.18;

        const orig = [3]Vec3{
            xiph.add(Vec3.init(-w_top, 0.006 * k, 0.002 * k)),
            xiph.add(Vec3.init(0.0, 0.006 * k, 0.002 * k)),
            xiph.add(Vec3.init(w_top, 0.006 * k, 0.002 * k)),
        };
        const ins = [3]Vec3{
            p_sym.add(Vec3.init(-w_bot, 0.006 * k, 0.003 * k)),
            p_sym.add(Vec3.init(0.0, 0.006 * k, 0.003 * k)),
            p_sym.add(Vec3.init(w_bot, 0.006 * k, 0.003 * k)),
        };
        // Gently recessed inside the midline cleft between left & right rectus bellies
        const mid_l = wall.evalSurface(0.50, -w_mid).add(Vec3.init(0, 0, -0.0014 * k));
        const mid_c = wall.evalSurface(0.50, 0.0).add(Vec3.init(0, 0, -0.0026 * k));
        const mid_r = wall.evalSurface(0.50, w_mid).add(Vec3.init(0, 0, -0.0014 * k));
        const mid = [3]Vec3{
            AbdomenWall.bezierMidCtrl(orig[0], mid_l, ins[0]),
            AbdomenWall.bezierMidCtrl(orig[1], mid_c, ins[1]),
            AbdomenWall.bezierMidCtrl(orig[2], mid_r, ins[2]),
        };

        try mb.addAponeurosisSheet(.{
            .name = "linea_alba",
            .origin_curve = &orig,
            .insert_curve = &ins,
            .mid_curve = &mid,
            .outward_hint = Vec3.init(0.0, 0.0, 1.0),
            .origin_part = torso_mask,
            .insert_part = torso_mask,
            .wrap_part = torso_mask,
            .part0 = .torso,
            .snap_origin = true,
            .snap_insert = true,
            .wrap_bone = true,
            .origin_outward_mm = 0.18,
            .insert_outward_mm = 0.18,
            .bone_clearance_mm = 1.6,
            .thickness = 0.0018,
            .nu = 8,
            .nv = 24,
        });
    }

    // =========================================================================
    // 2. BILATERAL ANTERIOR TORSO MUSCULATURE & APONEUROSES
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const arm_mask = ba.armMask(side);
        const arm_part = ba.armPart(side);
        const chest_arm_mask = torso_mask | arm_mask;

        // Pose-exact humeral long axis pointing down the shaft from surgical neck -> midshaft
        const hum_down = ms.safeNorm(
            anc.hum_shaft[si][1].sub(anc.hum_shaft[si][0]),
            Vec3.init(side * 0.25, -0.96, 0.0),
        );
        const groove = anc.bicipital_groove[si];

        // Volume conservation ratios for Pectoralis Major heads
        const vol_pec_clav = ms.computeVolRatio(
            atlas.lmBind(.clavicle_med, side),
            atlas.lmBind(.bicipital_groove, side),
            anc.clavicle_curve[si][1],
            groove,
        );
        const vol_pec_stern = ms.computeVolRatio(
            atlas.lmBind(.sternal_mid, side),
            atlas.lmBind(.bicipital_groove, side),
            anc.sternum_edge[si][3],
            groove,
        );

        // ---------------------------------------------------------------------
        // 2A. PECTORALIS MINOR (Deep rib-to-coracoid fan tucked strictly beneath Pec Major!)
        // ---------------------------------------------------------------------
        {
            const cor = anc.coracoid[si];
            const pm_orig = [3]Vec3{
                ms.lerpV(anc.rib_ant_mid[si][2], anc.rib_lat[si][1], 0.34),
                ms.lerpV(anc.rib_ant_mid[si][3], anc.rib_lat[si][2], 0.36),
                ms.lerpV(anc.rib_ant_mid[si][4], anc.rib_lat[si][3], 0.36),
            };
            // Tuck insertion strictly onto medial-inferior border of coracoid so it NEVER pokes through Pec Major on atrophy
            const pm_ins = [3]Vec3{
                cor.add(Vec3.init(-side * 0.006 * k, -0.003 * k, -0.005 * k)),
                cor.add(Vec3.init(-side * 0.003 * k, -0.005 * k, -0.005 * k)),
                cor.add(Vec3.init(side * 0.001 * k, -0.007 * k, -0.005 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "pectoralis_minor",
                .origin_curve = &pm_orig,
                .insert_curve = &pm_ins,
                .mid_bias = Vec3.init(side * 0.002 * k, -0.002 * k, 0.0005 * k),
                .outward_hint = Vec3.init(side * 0.36, 0.14, 0.92).norm(),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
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
                .bio = .{
                    .pcsa_gain = 0.78,
                    .sex_gain = 0.14,
                    .concave_factor = 0.25,
                    .anime_soften = 0.16,
                },
                .vol_ratio = vol_pec_clav,
                .emit_proxy = false,
            });
        }

        // ---------------------------------------------------------------------
        // 2B. PECTORALIS MAJOR — CLAVICULAR HEAD (Medial 1/2 Clavicle -> Lateral Bicipital Lip)
        // Parallel co-planar anterior-lamina flow seamlessly merging into upper sternocostal head
        // (eliminating crossing shelf ridge!) with a crisp superolateral deltopectoral groove!
        // ---------------------------------------------------------------------
        {
            const cl0 = anc.clavicle_curve[si][0];
            const cl1 = anc.clavicle_curve[si][1];
            const cl2 = anc.clavicle_curve[si][2];
            const cl3 = anc.clavicle_curve[si][3];
            const st_manub = anc.sternum_edge[si][0];
            // Anterior-inferior border of medial ~52% of clavicle (leaves crisp deltopectoral triangle laterally!)
            const clav_orig = [4]Vec3{
                ms.lerpV(st_manub, cl0, 0.36).add(Vec3.init(-side * 0.003 * k, -0.005 * k, 0.005 * k)),
                cl1.add(Vec3.init(0.0, -0.004 * k, 0.006 * k)),
                cl2.add(Vec3.init(0.0, -0.004 * k, 0.005 * k)),
                ms.lerpV(cl2, cl3, 0.74).add(Vec3.init(0.0, -0.004 * k, 0.004 * k)),
            };
            // Co-planar anterior lamina insertion aligned with upper sternocostal head along lateral bicipital lip
            // (u=0 inferior/medial border joins sternocostal u=0 smoothly; u=1 superolateral border frames deltopectoral groove!)
            const clav_ins = [3]Vec3{
                groove.add(hum_down.mul(0.016 * k)).add(Vec3.init(side * 0.002 * k, 0.0, 0.0035 * k)),
                groove.add(hum_down.mul(0.007 * k)).add(Vec3.init(side * 0.002 * k, 0.0, 0.0030 * k)),
                groove.sub(hum_down.mul(0.002 * k)).add(Vec3.init(side * 0.002 * k, 0.0, 0.0025 * k)),
            };
            // Matches upper sternocostal dome Z seamlessly across both male & female (zero ridge & zero rib pierce!)
            const z_clav_boost = ms.lerp(0.025, 0.031, male_t);
            const clav_mid = [4]Vec3{
                ms.lerpV(clav_orig[0], clav_ins[0], 0.44).add(Vec3.init(side * 0.005 * k, -0.006 * k, (z_clav_boost + 0.005) * k)),
                ms.lerpV(clav_orig[1], clav_ins[1], 0.46).add(Vec3.init(side * 0.005 * k, -0.004 * k, (z_clav_boost + 0.003) * k)),
                ms.lerpV(clav_orig[2], clav_ins[1], 0.48).add(Vec3.init(side * 0.005 * k, -0.002 * k, z_clav_boost * k)),
                ms.lerpV(clav_orig[3], clav_ins[2], 0.50).add(Vec3.init(side * 0.004 * k, -0.002 * k, (z_clav_boost - 0.004) * k)),
            };
            // Full medial/inferior transition into sternocostal head, smoothly beveled deltopectoral groove!
            const clav_thick_u = [5]f32{ 0.96, 1.06, 1.04, 0.94, 0.80 };

            try mb.addMuscleSheet(.{
                .name = "pectoralis_major_clavicular",
                .origin_curve = &clav_orig,
                .insert_curve = &clav_ins,
                .mid_curve = &clav_mid,
                .outward_hint = Vec3.init(side * 0.22, 0.14, 0.96).norm(),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = chest_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 4.6,
                .thickness_out = ms.lerp(0.0116, 0.0154, male_t),
                .thickness_in = 0.0022,
                .edge_thick = 0.0020,
                .t_mtj0 = 0.020,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.050,
                .thick_u_curve = &clav_thick_u,
                .peak_v = 0.44,
                .fascicle_grooves = 2,
                .nu = 16,
                .nv = 18,
                .color_tone = 0.55,
                .epimysium = 0.13,
                .shader_pennation = 0.33,
                .bio = .{
                    .pcsa_gain = 1.22,
                    .sex_gain = 0.16,
                    .concave_factor = 0.26,
                    .ptosis_gain = 0.16,
                    .anime_soften = 0.16,
                },
                .vol_ratio = vol_pec_clav,
            });
        }

        // ---------------------------------------------------------------------
        // 2C. PECTORALIS MAJOR — STERNOCOSTAL & ABDOMINAL HEAD (`twist_180_insert = true`!)
        // Tight sternal cleft + full 5th-6th costal/rectus-sheath abdominal sweep (zero exposed rib arch!) +
        // bold square lower pec border & rounded 180-deg axillary fold in male, soft thin planar base in female!
        // ---------------------------------------------------------------------
        {
            const st_top = ms.lerpV(anc.sternum_edge[si][0], anc.sternum_edge[si][1], 0.15);
            const st1 = anc.sternum_edge[si][1];
            const st2 = anc.sternum_edge[si][2];
            const st3 = anc.sternum_edge[si][3];
            const st4 = anc.sternum_edge[si][4];
            const st5 = ms.lerpV(anc.sternum_edge[si][4], anc.sternum_edge[si][5], 0.68);
            // Continuous costal & abdominal origin sweeping cleanly across 5th-6th costal cartilages onto upper rectus sheath!
            const r5_ant = anc.rib_ant_mid[si][4];
            const r6_ant = anc.rib_ant_mid[si][5];
            const ca0 = anc.costal_arch[si][0];
            const r5_med = ms.lerpV(st5, r5_ant, 0.48);
            const r6_abd = ms.lerpV(r5_ant, ca0, 0.64).add(Vec3.init(side * 0.010 * k, -0.005 * k, 0.014 * k));

            // Refined hairline sternal cleft (narrow in male, graceful in female; hides bare sternal plank)
            const cleft_frac = ms.lerp(0.18, 0.12, male_t);
            const stPt = struct {
                fn run(p: Vec3, frac: f32, scale_k: f32) Vec3 {
                    return Vec3.init(p.x * frac, p.y, p.z + 0.0065 * scale_k);
                }
            }.run;

            // 8-point monotonic superior (u=0) -> inferior/abdominal (u=1) origin curve for clean 180-deg twist
            const pec_orig = [8]Vec3{
                stPt(st_top, cleft_frac * 1.15, k),
                stPt(st1, cleft_frac, k),
                stPt(st2, cleft_frac, k),
                stPt(st3, cleft_frac, k),
                stPt(st4, cleft_frac * 1.05, k),
                stPt(st5, cleft_frac * 1.25, k).add(Vec3.init(side * 0.003 * k, -0.003 * k, 0.008 * k)),
                r5_med.add(Vec3.init(side * 0.003 * k, -0.005 * k, 0.015 * k)),
                r6_abd,
            };

            // Insertion aligned with clavicular head so anterior lamina fibers flow smoothly together,
            // while `twist_180_insert = true` curls inferior abdominal fibers deep & superior behind them!
            const pec_ins = [3]Vec3{
                groove.add(hum_down.mul(0.004 * k)).add(Vec3.init(side * 0.002 * k, 0.0, 0.003 * k)),
                groove.add(hum_down.mul(0.016 * k)).add(Vec3.init(side * 0.002 * k, 0.0, 0.003 * k)),
                groove.add(hum_down.mul(0.028 * k)).add(Vec3.init(side * 0.002 * k, 0.0, 0.002 * k)),
            };

            // Dimorphic mid-surface contour:
            // Keeps generous anterior dome clearance over 2nd-6th costal cartilages in BOTH male and female
            // (eliminates all 4th-5th costal cartilage breakthrough on female & 0.55 atrophy!),
            // while differentiating bold horizontal squared lower male chest vs gentle planar female breast base!
            const r2_ant = anc.rib_ant_mid[si][1];
            const r3_ant = anc.rib_ant_mid[si][2];
            const r4_ant = anc.rib_ant_mid[si][3];
            const r5_lat = anc.rib_lat[si][3];
            const r6_lat = anc.rib_lat[si][4];

            const z_up = ms.lerp(0.032, 0.035, male_t);
            const z_mid_dome = ms.lerp(0.041, 0.044, male_t);
            const z_low_shelf = ms.lerp(0.037, 0.042, male_t);
            const lat_sq = ms.lerp(0.010, 0.028, male_t); // bold square inferolateral male pec silhouette!
            const low_drop = ms.lerp(0.001, -0.013, male_t); // horizontal shelf along 5th-6th rib line in male!

            const pec_mid = [6]Vec3{
                // Upper sternocostal: co-planar with clavicular head (eliminates crossing shelf!)
                ms.lerpV(r2_ant, pec_ins[0], 0.28).add(Vec3.init(side * 0.009 * k, 0.002 * k, z_up * k)),
                ms.lerpV(r3_ant, pec_ins[0], 0.31).add(Vec3.init(side * (0.013 + 0.006 * male_t) * k, 0.001 * k, z_mid_dome * k)),
                ms.lerpV(r4_ant, pec_ins[1], 0.34).add(Vec3.init(side * (0.015 + 0.010 * male_t) * k, -0.002 * k, (z_mid_dome + 0.002) * k)),
                // Lower sternocostal plateau (broad horizontal squared lower pec border in male!)
                ms.lerpV(r5_ant, r5_lat, 0.42 + 0.14 * male_t).add(Vec3.init(side * lat_sq * k, low_drop * k, z_low_shelf * k)),
                // Inferolateral corner rolling cleanly up into rounded 180-deg anterior axillary fold
                ms.lerpV(r6_ant, r6_lat, 0.44 + 0.13 * male_t).add(Vec3.init(side * (lat_sq * 0.94) * k, (low_drop + 0.004) * k, (z_low_shelf - 0.002) * k)),
                // Abdominal head sweeping cleanly across 6th costal arch into deep axillary tuck
                ms.lerpV(r6_abd, pec_ins[1], 0.40).add(Vec3.init(side * (0.014 + 0.010 * male_t) * k, (low_drop + 0.006) * k, (z_low_shelf - 0.005) * k)),
            };

            // Sculpted transverse thickness profile: seamless feather at clavicular border, bold square lower male pec plateau,
            // soft uniform planar sheet in female (bio handles female mass reduction without thinning over costal arch)!
            const pec_thick_u_male = [7]f32{ 0.90, 1.00, 1.08, 1.16, 1.24, 1.12, 0.78 };
            const pec_thick_u_fem = [7]f32{ 0.88, 0.96, 1.02, 1.02, 0.98, 0.90, 0.74 };
            const pec_thick_u = if (male_t >= 0.5) &pec_thick_u_male else &pec_thick_u_fem;

            try mb.addMuscleSheet(.{
                .name = "pectoralis_major_sternocostal",
                .origin_curve = &pec_orig,
                .insert_curve = &pec_ins,
                .mid_curve = &pec_mid,
                .outward_hint = Vec3.init(side * 0.24, -0.07, 0.97).norm(),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = chest_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.19,
                .insert_outward_mm = 0.19,
                .bone_clearance_mm = ms.lerp(7.6, 6.6, male_t), // guarantees ZERO costal-cartilage poke-through on female & 0.55 atrophy!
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
                .bio = .{
                    .pcsa_gain = 1.28,
                    .sex_gain = 0.16,
                    .concave_factor = 0.18,
                    .ptosis_gain = 0.40,
                    .anime_soften = 0.16,
                },
                .vol_ratio = vol_pec_stern,
            });
        }

        // ---------------------------------------------------------------------
        // 2D. SERRATUS ANTERIOR — 6 Broad Sculpted Rib-Hugging Digitations (Ribs 4..9!)
        // Wide flat muscular "shark-gill" blades completely sealing lateral thorax (ZERO rib poke-through!)
        // and locking finger-to-finger with the External Oblique digitations!
        // ---------------------------------------------------------------------
        {
            const ser_names = [6][]const u8{
                "serratus_ant_r4",
                "serratus_ant_r5",
                "serratus_ant_r6",
                "serratus_ant_r7",
                "serratus_ant_r8",
                "serratus_ant_r9",
            };
            // Forward stair-step fractions along ribs 4..9 (`lerpV(rib_lat, p_ant_ref, fwd)`):
            // Reaches cleanly anterior so fingers interlace crisply with External Oblique without exposing ribs!
            const fwd_fracs = [6]f32{ 0.46, 0.62, 0.68, 0.62, 0.50, 0.36 };
            const slip_w_base = [6]f32{ 0.0156, 0.0176, 0.0184, 0.0180, 0.0170, 0.0150 };
            const slip_h_base = [6]f32{ 0.0074, 0.0090, 0.0096, 0.0092, 0.0084, 0.0072 };
            const ser_w_scale = ms.lerp(0.90, 1.05, male_t);
            const ser_h_scale = ms.lerp(0.78, 1.06, male_t);

            for (0..6) |di| {
                // rib_lat[si][2..7] corresponds to Ribs 4, 5, 6, 7, 8, 9!
                const p_lat = anc.rib_lat[si][2 + di];
                const p_ant_ref = if (di == 0)
                    anc.rib_ant_mid[si][3] // Rib 4 anterior
                else
                    anc.costal_arch[si][di - 1]; // Ribs 5..9 anterior costal arch!
                const p_post = anc.rib_post_angle[si][3 + di]; // Ribs 4..9 posterior angle

                // Anterolateral rib origin (snaps strictly onto outer rib cortex!)
                const p_orig = ms.lerpV(p_lat, p_ant_ref, fwd_fracs[di]).add(Vec3.init(side * 0.003 * k, 0.0, 0.004 * k));

                // Insertion onto costal (deep) surface of medial scapular border & inferior angle
                const p_ins = switch (di) {
                    0 => ms.lerpV(anc.scapula_medial[si][1], anc.scapula_medial[si][2], 0.45),
                    1 => anc.scapula_medial[si][2],
                    2 => ms.lerpV(anc.scapula_medial[si][2], anc.scapula_medial[si][3], 0.65),
                    3 => anc.scapula_medial[si][3],
                    4 => ms.lerpV(anc.scapula_medial[si][3], anc.scapula_medial[si][4], 0.65),
                    else => anc.scapula_medial[si][4],
                };

                // Immediately lift clear over convex anterolateral rib crest (`wp0` at 0.28!) so zero white rib prongs peek out!
                const wp0 = ms.lerpV(p_orig, p_lat, 0.28).add(Vec3.init(side * 0.0075 * k, 0.001 * k, 0.0065 * k));
                const wp1 = p_lat.add(Vec3.init(side * 0.0075 * k, 0.002 * k, 0.0030 * k));
                const wp2 = ms.lerpV(p_lat, p_post, 0.56).add(Vec3.init(side * 0.0055 * k, 0.006 * k, -0.0030 * k));
                const wps = [3]Vec3{ wp0, wp1, wp2 };

                try mb.addSculptedMuscle(.{
                    .name = ser_names[di],
                    .origin = p_orig,
                    .insert = p_ins,
                    .waypoints = &wps,
                    .outward_hint = Vec3.init(side * 0.84, -0.04, 0.54).norm(),
                    .origin_part = torso_mask,
                    .insert_part = torso_mask,
                    .wrap_part = torso_mask,
                    .part0 = .torso,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.18,
                    .insert_outward_mm = 0.18,
                    .bone_clearance_mm = 3.6,
                    .tendon_r0 = 0.0094 * ser_w_scale, // broad fleshy digit tongue (eliminates thin white origin spikes!)
                    .tendon_r1 = 0.0062,
                    .tendon_flat0 = 0.46,
                    .tendon_flat1 = 0.34,
                    .belly_w = slip_w_base[di] * ser_w_scale,
                    .belly_h_out = slip_h_base[di] * ser_h_scale,
                    .belly_h_in = 0.0028,
                    .t_mtj0 = 0.020,
                    .t_mtj1 = 0.86,
                    .mtj_feather = 0.040,
                    .mtj_v_skew = 0.015,
                    .peak_t = 0.20, // fullest "shark-gill" relief right on anterolateral rib flank!
                    .pennation = .fusiform,
                    .n_stations = 24,
                    .n_radial = 14,
                    .color_tone = 0.64,
                    .epimysium = 0.12,
                    .bio = .{
                        .pcsa_gain = 0.94,
                        .sex_gain = 0.12,
                        .concave_factor = 0.14,
                        .anime_soften = 0.14,
                    },
                });
            }
        }

        // ---------------------------------------------------------------------
        // 2E. RECTUS ABDOMINIS (`addSegmentedMuscle` w/ 3 Crisp Sculpted Asymmetric Intersections!)
        // Broad 5th-7th costal origin sealing costal arch smoothly beneath Pec Major,
        // `nv = 28` + `band_half_w = 0.033` for crisp volumetric 6-pack clay relief!
        // ---------------------------------------------------------------------
        {
            const st_low = ms.lerpV(anc.sternum_line[4], anc.sternum_line[5], 0.25);
            const xiph_side = st_low.add(Vec3.init(side * wall.alba_half_top, 0.013 * k, 0.011 * k));
            const r5_ant = anc.rib_ant_mid[si][4].add(Vec3.init(0.0, 0.013 * k, 0.013 * k)); // 5th costal cartilage anterior face
            const r6_ant = anc.rib_ant_mid[si][5].add(Vec3.init(0.0, 0.011 * k, 0.013 * k)); // 6th costal cartilage anterior face
            const ca0 = anc.costal_arch[si][0].add(Vec3.init(0.0, 0.011 * k, 0.012 * k));
            const ca1 = anc.costal_arch[si][1].add(Vec3.init(0.0, 0.009 * k, 0.011 * k));
            const max_top_x = wall.rectus_w_top * 1.12;

            const clampX = struct {
                fn run(p: Vec3, s: f32, max_ax: f32) Vec3 {
                    const ax = @min(@abs(p.x), max_ax);
                    return Vec3.init(s * ax, p.y, p.z);
                }
            }.run;

            const rect_orig = [5]Vec3{
                xiph_side,
                clampX(ms.lerpV(xiph_side, r5_ant, 0.62), side, max_top_x * 0.44),
                clampX(ms.lerpV(r5_ant, r6_ant, 0.50), side, max_top_x * 0.72),
                clampX(ms.lerpV(ca0, ca1, 0.34), side, max_top_x * 0.92),
                clampX(ms.lerpV(ca0, ca1, 0.68), side, max_top_x),
            };

            // Insertion curve medial (u=0) -> lateral (u=1) along pubic symphysis & pubic crest/tubercle
            const p_sym = anc.pubic_symphysis;
            const pcr = anc.pubic_crest[si];
            const rect_ins = [3]Vec3{
                p_sym.add(Vec3.init(side * wall.alba_half_bot, 0.007 * k, 0.005 * k)),
                ms.lerpV(p_sym, pcr, 0.54).add(Vec3.init(0.0, 0.005 * k, 0.004 * k)),
                pcr.add(Vec3.init(side * 0.002 * k, 0.004 * k, 0.003 * k)),
            };

            // Mid-abdominal Bezier control curve locked to the shared AbdomenWall surface!
            var rect_mid: [5]Vec3 = undefined;
            const x_in_mid = wall.rectusInnerX(0.48);
            const x_out_mid = wall.rectusOuterX(0.48);
            for (0..5) |iu| {
                const uf = @as(f32, @floatFromInt(iu)) / 4.0;
                const xm = side * ms.lerp(x_in_mid, x_out_mid, uf);
                const p_surf = wall.evalSurface(0.48, xm);
                const ins_u = ms.evalPolylineCatmull(&rect_ins, uf);
                rect_mid[iu] = AbdomenWall.bezierMidCtrl(rect_orig[iu], p_surf, ins_u);
            }

            // Natural non-mechanical left/right stagger & organic oblique tilt (Non-Uniformity Principle!)
            const band_vs: [3]f32 = if (side > 0.0)
                .{ 0.178, 0.408, 0.638 }
            else
                .{ 0.196, 0.426, 0.654 };
            const band_tilt: f32 = if (side > 0.0) -0.038 else -0.030;

            try mb.addSegmentedMuscle(.{
                .name = "rectus_abdominis",
                .origin_curve = &rect_orig,
                .insert_curve = &rect_ins,
                .mid_curve = &rect_mid,
                .outward_hint = Vec3.init(side * 0.14, 0.0, 0.99).norm(),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .bone_clearance_mm = 5.0, // cleanly covers 5th-6th costal cartilages in male, female & 0.55 atrophy!
                .thickness_out = ms.lerp(0.0118, 0.0172, male_t),
                .thickness_in = 0.0042,
                .edge_thick = 0.0018,
                .band_vs = band_vs,
                .band_tilt = band_tilt,
                .band_half_w = 0.033, // matches nv=28 station pitch so every tendinous intersection carves crisp clay relief!
                .t_mtj0 = 0.020,
                .t_mtj1 = 0.87,
                .nu = 16,
                .nv = 28,
                .color_tone = 0.48,
                .epimysium = 0.22,
                .bio = .{
                    .pcsa_gain = 0.90,
                    .sex_gain = 0.14,
                    .concave_factor = 0.24,
                    .anime_soften = 0.18,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 2F. LOWER ANTERIOR RECTUS SHEATH, RECESSED LINEA SEMILUNARIS & INGUINAL LIGAMENT
        // Clean pelvic/pubic closure with shared inguinal arc (ZERO ragged groin scraps or gaps!)
        // ---------------------------------------------------------------------
        {
            const p_sym = anc.pubic_symphysis;
            const pcr = anc.pubic_crest[si];
            const asis = anc.asis[si];

            // (i) Lower Pubic Rectus Sheath (tapered pearlescent collagen cap blending rectus into pubic symphysis)
            const v_sh0: f32 = 0.84;
            const v_shm: f32 = 0.92;
            const sh_z_lift = ms.lerp(0.0042, 0.0056, male_t);
            const sh_orig = [3]Vec3{
                wall.evalSurface(v_sh0, side * wall.rectusInnerX(v_sh0)).add(Vec3.init(0, 0, sh_z_lift * 0.72 * k)),
                wall.evalSurface(v_sh0, side * 0.5 * (wall.rectusInnerX(v_sh0) + wall.rectusOuterX(v_sh0))).add(Vec3.init(0, 0, sh_z_lift * k)),
                wall.evalSurface(v_sh0, side * wall.rectusOuterX(v_sh0)).add(Vec3.init(0, 0, sh_z_lift * 0.65 * k)),
            };
            const sh_ins = [3]Vec3{
                p_sym.add(Vec3.init(side * wall.alba_half_bot * 0.75, 0.004 * k, 0.004 * k)),
                ms.lerpV(p_sym, pcr, 0.52).add(Vec3.init(0.0, 0.003 * k, 0.004 * k)),
                pcr.add(Vec3.init(side * 0.003 * k, 0.002 * k, 0.003 * k)),
            };
            const sh_mid = [3]Vec3{
                AbdomenWall.bezierMidCtrl(sh_orig[0], wall.evalSurface(v_shm, side * wall.rectusInnerX(v_shm)).add(Vec3.init(0, 0, sh_z_lift * 0.58 * k)), sh_ins[0]),
                AbdomenWall.bezierMidCtrl(sh_orig[1], wall.evalSurface(v_shm, side * 0.5 * (wall.rectusInnerX(v_shm) + wall.rectusOuterX(v_shm))).add(Vec3.init(0, 0, sh_z_lift * 0.78 * k)), sh_ins[1]),
                AbdomenWall.bezierMidCtrl(sh_orig[2], wall.evalSurface(v_shm, side * wall.rectusOuterX(v_shm)).add(Vec3.init(0, 0, sh_z_lift * 0.50 * k)), sh_ins[2]),
            };

            try mb.addAponeurosisSheet(.{
                .name = "rectus_sheath_lower",
                .origin_curve = &sh_orig,
                .insert_curve = &sh_ins,
                .mid_curve = &sh_mid,
                .outward_hint = Vec3.init(side * 0.14, -0.06, 0.99).norm(),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = false,
                .snap_insert = true,
                .wrap_bone = true,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.6,
                .thickness = 0.0018,
                .nu = 10,
                .nv = 12,
            });

            // (ii) Deep Recessed Arcuate Linea Semilunaris Backing (seals lateral rectus sulcus with crisp shadow!)
            const semi_orig = [3]Vec3{
                anc.costal_arch[si][1].add(Vec3.init(0, 0.002 * k, 0.001 * k)),
                ms.lerpV(anc.costal_arch[si][1], anc.costal_arch[si][2], 0.50).add(Vec3.init(0, 0.001 * k, 0.001 * k)),
                anc.costal_arch[si][2].add(Vec3.init(0, 0.0, 0.001 * k)),
            };
            const semi_ins = [3]Vec3{
                pcr.add(Vec3.init(-side * 0.002 * k, 0.003 * k, 0.002 * k)),
                pcr.add(Vec3.init(side * 0.003 * k, 0.002 * k, 0.002 * k)),
                AbdomenWall.evalInguinalArc(pcr, asis, 0.14, k),
            };
            const x_semi_c = wall.rectusOuterX(0.50);
            const semi_mid = [3]Vec3{
                AbdomenWall.bezierMidCtrl(semi_orig[0], wall.evalSurface(0.50, side * (x_semi_c - 0.005 * k)).add(Vec3.init(0, 0, -0.0038 * k)), semi_ins[0]),
                AbdomenWall.bezierMidCtrl(semi_orig[1], wall.evalSurface(0.50, side * (x_semi_c + 0.000 * k)).add(Vec3.init(0, 0, -0.0038 * k)), semi_ins[1]),
                AbdomenWall.bezierMidCtrl(semi_orig[2], wall.evalSurface(0.50, side * (x_semi_c + 0.005 * k)).add(Vec3.init(0, 0, -0.0038 * k)), semi_ins[2]),
            };

            try mb.addAponeurosisSheet(.{
                .name = "linea_semilunaris",
                .origin_curve = &semi_orig,
                .insert_curve = &semi_ins,
                .mid_curve = &semi_mid,
                .outward_hint = Vec3.init(side * 0.42, 0.0, 0.91).norm(),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.6,
                .thickness = 0.0016,
                .nu = 6,
                .nv = 18,
            });

            // (iii) Inguinal Ligament (Poupart's Ligament: ASIS -> Pubic Tubercle along shared `evalInguinalArc`!)
            const ing_dir = ms.safeNorm(pcr.sub(asis), Vec3.init(-side * 0.72, -0.64, 0.25));
            const ing_up = ms.safeNorm(Vec3.init(0, 1, 0).sub(ing_dir.mul(ing_dir.y)), Vec3.init(0, 1, 0));
            const ing_hw = 0.0050 * k;
            const ing_orig = [3]Vec3{
                asis.add(ing_up.mul(ing_hw)),
                asis,
                asis.sub(ing_up.mul(ing_hw)),
            };
            const ing_ins = [3]Vec3{
                pcr.add(ing_up.mul(ing_hw * 0.85)),
                pcr,
                pcr.sub(ing_up.mul(ing_hw * 0.85)),
            };
            const ing_arc_mid = AbdomenWall.evalInguinalArc(pcr, asis, 0.50, k);
            const ing_mid = [3]Vec3{
                AbdomenWall.bezierMidCtrl(ing_orig[0], ing_arc_mid.add(ing_up.mul(ing_hw * 0.92)), ing_ins[0]),
                AbdomenWall.bezierMidCtrl(ing_orig[1], ing_arc_mid, ing_ins[1]),
                AbdomenWall.bezierMidCtrl(ing_orig[2], ing_arc_mid.sub(ing_up.mul(ing_hw * 0.92)), ing_ins[2]),
            };

            try mb.addAponeurosisSheet(.{
                .name = "inguinal_ligament",
                .origin_curve = &ing_orig,
                .insert_curve = &ing_ins,
                .mid_curve = &ing_mid,
                .outward_hint = Vec3.init(side * 0.28, -0.22, 0.93).norm(),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.6,
                .thickness = 0.0024,
                .nu = 8,
                .nv = 14,
            });
        }

        // ---------------------------------------------------------------------
        // 2G. EXTERNAL OBLIQUE — 5 INTERLOCKING COSTAL DIGITATIONS (Ribs 5..9!)
        // True sculptural zig-zag finger-to-finger interdigitation tucked cleanly between
        // Serratus Anterior blades r4..r9, blending smoothly inferomedially into the EO belly!
        // ---------------------------------------------------------------------
        {
            const eo_dig_names = [5][]const u8{
                "external_oblique_dig_r5",
                "external_oblique_dig_r6",
                "external_oblique_dig_r7",
                "external_oblique_dig_r8",
                "external_oblique_dig_r9",
            };
            // Staggered directly in the interspaces between Serratus r4..r9 tips (`fwd = 0.46, 0.62, 0.68, 0.62, 0.50, 0.36`)!
            const dig_fwd = [5]f32{ 0.56, 0.60, 0.52, 0.38, 0.16 };
            const dig_v_target = [5]f32{ 0.20, 0.33, 0.46, 0.59, 0.72 };
            const dig_w = [5]f32{ 0.0126, 0.0138, 0.0140, 0.0138, 0.0144 };
            const dig_h = [5]f32{ 0.0066, 0.0076, 0.0078, 0.0076, 0.0072 };
            const dig_h_scale = ms.lerp(0.78, 1.08, male_t);

            for (0..5) |di| {
                // Ribs 5, 6, 7, 8, 9 -> rib_lat[3..7], costal_arch[0..4]
                const p_lat = anc.rib_lat[si][3 + di];
                const p_ca = anc.costal_arch[si][di];
                // Origin anchored on inferior-anterior border of each rib, right between Serratus digitations!
                const y_off: f32 = if (di == 4) -0.001 * k else -0.006 * k;
                const p_orig = ms.lerpV(p_lat, p_ca, dig_fwd[di]).add(Vec3.init(side * 0.004 * k, y_off, 0.006 * k));

                // Runs obliquely inferomedially ("hands-in-pockets") and feathers seamlessly into the main EO belly!
                const vt = dig_v_target[di];
                const x_edge = wall.rectusOuterX(vt) + (0.018 + 0.004 * @as(f32, @floatFromInt(di))) * k;
                const p_ins = wall.evalSurface(vt, side * x_edge).add(Vec3.init(0.0, 0.0, 0.002 * k));
                // Lift immediately off convex costal surface (`wp0` at 0.22) so ZERO white rib arcs ever poke through!
                const wp0 = ms.lerpV(p_orig, p_ins, 0.22).add(Vec3.init(side * 0.0105 * k, 0.000 * k, 0.0100 * k));
                const wp1 = ms.lerpV(p_orig, p_ins, 0.56).add(Vec3.init(side * 0.0075 * k, -0.002 * k, 0.0075 * k));
                const wps = [2]Vec3{ wp0, wp1 };

                try mb.addSculptedMuscle(.{
                    .name = eo_dig_names[di],
                    .origin = p_orig,
                    .insert = p_ins,
                    .waypoints = &wps,
                    .outward_hint = Vec3.init(side * 0.72, -0.05, 0.69).norm(),
                    .origin_part = torso_mask,
                    .insert_part = torso_mask,
                    .wrap_part = torso_mask,
                    .part0 = .torso,
                    .snap_origin = true,
                    .snap_insert = false, // blends flush into EO main sheet surface!
                    .wrap_bone = true,
                    .origin_outward_mm = 0.18,
                    .bone_clearance_mm = 4.6,
                    .tendon_r0 = 0.0096, // broad fleshy tooth root (no needle-sharp white spike!)
                    .tendon_r1 = 0.0072,
                    .tendon_flat0 = 0.52,
                    .tendon_flat1 = 0.30,
                    .belly_w = dig_w[di] * ms.lerp(0.88, 1.04, male_t),
                    .belly_h_out = dig_h[di] * dig_h_scale,
                    .belly_h_in = 0.0028,
                    .t_mtj0 = 0.020,
                    .t_mtj1 = 0.94,
                    .mtj_feather = 0.040,
                    .mtj_v_skew = 0.0,
                    .peak_t = 0.26,
                    .pennation = .fusiform,
                    .n_stations = 18,
                    .n_radial = 12,
                    .color_tone = 0.43,
                    .epimysium = 0.16,
                    .bio = .{
                        .pcsa_gain = 0.90,
                        .sex_gain = 0.14,
                        .concave_factor = 0.20,
                        .anime_soften = 0.16,
                    },
                    .emit_proxy = false,
                });
            }
        }

        // ---------------------------------------------------------------------
        // 2H. EXTERNAL OBLIQUE — FULL ANTEROLATERAL SHEET & CRESCENTIC APONEUROSIS!
        // Origin tucks cleanly behind Serratus tips (no rib-arch gaps!), custom `mtj1_u_curve`
        // shapes authentic fleshy-to-aponeurotic semilunar line & tight shared Inguinal Ligament closure!
        // ---------------------------------------------------------------------
        {
            const asis = anc.asis[si];
            const pcr = anc.pubic_crest[si];

            // 8-point costal origin: upper point locks right beside upper rectus on 5th costal arch (sealing sub-pec
            // triangle!), middle points tuck 10-15% posterior behind Serratus r5..r9 tips to form a watertight backing
            // under the interdigitation zone so ZERO white ribs can ever poke through!
            const eo_ant_orig = [8]Vec3{
                ms.lerpV(anc.rib_lat[si][3], anc.costal_arch[si][0], 0.90).add(Vec3.init(0, 0.009 * k, 0.011 * k)), // Rib 5 medial lock!
                ms.lerpV(anc.rib_lat[si][4], anc.costal_arch[si][1], 0.58).add(Vec3.init(0, 0.004 * k, 0.008 * k)), // Rib 6 backing
                ms.lerpV(anc.rib_lat[si][5], anc.costal_arch[si][2], 0.44).add(Vec3.init(0, 0.003 * k, 0.006 * k)), // Rib 7 backing
                ms.lerpV(anc.rib_lat[si][6], anc.costal_arch[si][3], 0.26).add(Vec3.init(0, 0.004 * k, 0.006 * k)), // Rib 8 backing
                ms.lerpV(anc.rib_lat[si][7], anc.costal_arch[si][4], 0.04).add(Vec3.init(side * 0.003 * k, 0.006 * k, 0.006 * k)), // Rib 9 seals under serratus r9!
                ms.lerpV(anc.rib_10_12_tip[si][0], anc.rib_lat[si][7], 0.32).add(Vec3.init(side * 0.004 * k, 0.003 * k, 0.004 * k)), // Rib 9-10 lateral bridge
                anc.rib_10_12_tip[si][0].add(Vec3.init(side * 0.002 * k, 0.002 * k, 0.002 * k)), // Rib 10 lateral tip
                anc.rib_10_12_tip[si][1], // Rib 11 lateral tip
            };

            // 8-point monotonic anteromedial insertion:
            // Upper 4 trace curved Linea Semilunaris; lower 4 lock directly onto Pubic Crest -> shared
            // Inguinal Ligament arc -> ASIS -> anterior iliac crest (zero groin gaps or vertical flank split!)
            const eo_ant_ins = [8]Vec3{
                wall.evalSurface(0.05, side * (wall.rectusOuterX(0.05) - 0.007 * k)).add(Vec3.init(0, 0, 0.0030 * k)),
                wall.evalSurface(0.28, side * (wall.rectusOuterX(0.28) - 0.004 * k)).add(Vec3.init(0, 0, 0.0015 * k)),
                wall.evalSurface(0.52, side * (wall.rectusOuterX(0.52) - 0.004 * k)).add(Vec3.init(0, 0, 0.0015 * k)),
                wall.evalSurface(0.75, side * (wall.rectusOuterX(0.75) - 0.003 * k)).add(Vec3.init(0, 0, 0.0020 * k)),
                pcr.add(Vec3.init(side * 0.003 * k, 0.003 * k, 0.0035 * k)),
                AbdomenWall.evalInguinalArc(pcr, asis, 0.42, k),
                AbdomenWall.evalInguinalArc(pcr, asis, 0.88, k),
                anc.iliac_crest[si][1].add(Vec3.init(side * 0.002 * k, 0.001 * k, 0.002 * k)),
            };

            // Smooth barrel-shaped flank/costal mid-surface targets bridging lower ribcage seamlessly into waist & iliac pad!
            var eo_ant_mid: [8]Vec3 = undefined;
            for (0..8) |iu| {
                const uf = @as(f32, @floatFromInt(iu)) / 7.0;
                const p0 = eo_ant_orig[iu];
                const p1 = eo_ant_ins[iu];
                const pm_lin = ms.lerpV(p0, p1, 0.44);
                const vf_est = ms.clamp01((wall.y_top - pm_lin.y) / @max(wall.y_top - wall.y_bot, 0.05));
                const surf_ref = wall.evalSurface(vf_est, pm_lin.x);
                const arch_lift = @sin(uf * std.math.pi);
                const lat_blend = ms.smoothstep(0.68, 1.0, uf);
                const pad_x = ms.lerp(0.007, 0.012, male_t);
                const target = Vec3.init(
                    pm_lin.x + side * (pad_x + 0.007 * arch_lift) * k,
                    pm_lin.y - 0.002 * k,
                    ms.lerp(@max(pm_lin.z + 0.015 * k, surf_ref.z + (0.007 - 0.001 * uf) * k), pm_lin.z + 0.007 * k, lat_blend),
                );
                eo_ant_mid[iu] = AbdomenWall.bezierMidCtrl(p0, target, p1);
            }

            // Authentic crescentic fleshy-to-aponeurotic contour:
            // Broad crimson muscular sheet along upper/mid costal flanks -> silvery pearlescent triangular inguinal aponeurosis below!
            const eo_mtj1_curve = [8]f32{ 0.78, 0.83, 0.85, 0.84, 0.77, 0.65, 0.60, 0.82 };
            const eo_thick_u = [8]f32{ 0.88, 0.98, 1.04, 1.08, 1.10, 1.06, 0.98, 0.88 };

            try mb.addMuscleSheet(.{
                .name = "external_oblique_anterior",
                .origin_curve = &eo_ant_orig,
                .insert_curve = &eo_ant_ins,
                .mid_curve = &eo_ant_mid,
                .outward_hint = Vec3.init(side * 0.68, -0.04, 0.73).norm(),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = true,
                .origin_outward_mm = 0.18,
                .bone_clearance_mm = 5.4, // cleanly sheaths ribs 5..10 costal arch with zero white rib pierce!
                .thickness_out = ms.lerp(0.0102, 0.0132, male_t),
                .thickness_in = 0.0032,
                .edge_thick = 0.0020,
                .t_mtj0 = 0.022,
                .t_mtj1 = 0.76,
                .mtj_feather = 0.16,
                .mtj1_u_curve = &eo_mtj1_curve,
                .thick_u_curve = &eo_thick_u,
                .peak_v = 0.36,
                .fascicle_grooves = 5,
                .nu = 24,
                .nv = 24,
                .color_tone = 0.40,
                .epimysium = 0.20,
                .shader_pennation = 0.33,
                .bio = .{
                    .pcsa_gain = 0.90,
                    .sex_gain = 0.14,
                    .concave_factor = 0.26,
                    .anime_soften = 0.18,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 2I. EXTERNAL OBLIQUE — LATERAL ILIAC CREST FLANK PAD (Ribs 8..12 -> S-Shaped Iliac Crest!)
        // Anterior edge tucks cleanly beneath anterior sheet's lateral flank (eliminating mid-flank
        // diamond slit!), then swells into the bold overhanging "Apollo belt" pillow along the iliac crest!
        // ---------------------------------------------------------------------
        {
            const eo_lat_orig = [5]Vec3{
                ms.lerpV(anc.rib_lat[si][6], anc.costal_arch[si][3], 0.14), // Rib 8 lateral overlap
                anc.rib_lat[si][7], // Rib 9 lateral
                anc.rib_10_12_tip[si][0], // Rib 10 lateral
                anc.rib_10_12_tip[si][1], // Rib 11 tip
                anc.rib_10_12_tip[si][2], // Rib 12 tip
            };
            // S-shaped anterior-lateral iliac crest outer lip: ASIS -> anterior lip -> tubercle -> apex -> post-lat crest!
            const eo_lat_ins = [6]Vec3{
                anc.iliac_crest[si][0].add(Vec3.init(side * 0.001 * k, 0.001 * k, 0.001 * k)), // ASIS
                anc.iliac_crest[si][1].add(Vec3.init(side * 0.003 * k, 0.001 * k, 0.002 * k)),
                anc.iliac_crest[si][2].add(Vec3.init(side * 0.003 * k, 0.001 * k, 0.001 * k)), // iliac tubercle
                anc.iliac_crest[si][3].add(Vec3.init(side * 0.003 * k, 0.001 * k, 0.0)),
                anc.iliac_crest[si][5].add(Vec3.init(side * 0.002 * k, 0.001 * k, -0.001 * k)), // iliac apex / post-lat
                anc.iliac_crest[si][7], // posterior-lateral iliac crest
            };

            const pad_bulge = ms.lerp(0.0082, 0.0152, male_t);
            // Notice u=0 sits slightly deeper (`0.42 * pad_bulge`) to tuck seamlessly UNDER `eo_ant` without intersecting!
            const eo_lat_mid = [5]Vec3{
                AbdomenWall.bezierMidCtrl(eo_lat_orig[0], ms.lerpV(eo_lat_orig[0], eo_lat_ins[0], 0.54).add(Vec3.init(side * (pad_bulge * 0.42) * k, -0.003 * k, 0.004 * k)), eo_lat_ins[0]),
                AbdomenWall.bezierMidCtrl(eo_lat_orig[1], ms.lerpV(eo_lat_orig[1], eo_lat_ins[1], 0.58).add(Vec3.init(side * (pad_bulge * 0.90) * k, -0.004 * k, 0.004 * k)), eo_lat_ins[1]),
                AbdomenWall.bezierMidCtrl(eo_lat_orig[2], ms.lerpV(eo_lat_orig[2], eo_lat_ins[3], 0.58).add(Vec3.init(side * (pad_bulge * 1.06) * k, -0.004 * k, 0.000 * k)), eo_lat_ins[3]),
                AbdomenWall.bezierMidCtrl(eo_lat_orig[3], ms.lerpV(eo_lat_orig[3], eo_lat_ins[4], 0.56).add(Vec3.init(side * (pad_bulge * 0.92) * k, -0.003 * k, -0.005 * k)), eo_lat_ins[4]),
                AbdomenWall.bezierMidCtrl(eo_lat_orig[4], ms.lerpV(eo_lat_orig[4], eo_lat_ins[5], 0.54).add(Vec3.init(side * (pad_bulge * 0.68) * k, -0.002 * k, -0.008 * k)), eo_lat_ins[5]),
            };
            const eo_lat_thick = [5]f32{ 0.66, 1.02, 1.14, 1.02, 0.78 };

            try mb.addMuscleSheet(.{
                .name = "external_oblique_iliac",
                .origin_curve = &eo_lat_orig,
                .insert_curve = &eo_lat_ins,
                .mid_curve = &eo_lat_mid,
                .outward_hint = Vec3.init(side * 0.94, 0.02, 0.34).norm(),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 3.2,
                .thickness_out = ms.lerp(0.0102, 0.0156, male_t),
                .thickness_in = 0.0036,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.032,
                .t_mtj1 = 0.91,
                .mtj_feather = 0.075,
                .thick_u_curve = &eo_lat_thick,
                .peak_v = ms.lerp(0.60, 0.68, male_t), // bold muscular flank pillow overhanging iliac crest in male!
                .fascicle_grooves = 4,
                .nu = 18,
                .nv = 18,
                .color_tone = 0.43,
                .epimysium = 0.16,
                .bio = .{
                    .pcsa_gain = 0.92,
                    .sex_gain = 0.14,
                    .concave_factor = 0.26,
                    .anime_soften = 0.16,
                },
            });
        }
    }
}
