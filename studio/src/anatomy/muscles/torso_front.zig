//! L2 Myology Module 2: Anterior Torso Musculature (`muscle_torso_front.zig`).
//! First-principles museum-grade écorché sculpture covering:
//!   1. Pectoralis Major: Clavicular Head + Sternocostal/Abdominal Head w/ 180-deg axillary fold twist
//!   2. Pectoralis Minor: Deep sub-clavicular / coracoid rib support (tucked cleanly beneath Pec Major)
//!   3. Serratus Anterior: 5 flat rib-hugging digitations (Ribs 4..8 -> medial scapular border & inf. angle)
//!      forming unmistakable "shark gill" interdigitations with the External Oblique!
//!   4. Rectus Abdominis: Segmented abdominal column w/ 3 crisp oblique non-mechanical tendinous intersections
//!   5. Linea Alba + Lower Anterior Rectus Sheath + Recessed Linea Semilunaris + Inguinal Ligament
//!   6. External Oblique: Full-width Anterior Rib-to-Aponeurosis Fan (Ribs 5..11 -> Linea Semilunaris /
//!      Pubic Crest / ASIS) + Sculpted Lateral Iliac-Crest Flank Ridge (Ribs 8..12 -> Iliac Crest)
const std = @import("std");
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = ms.Vec3;

/// Shared parametric anterior & anterolateral abdominal wall frame derived purely from posed L1 OsteoAnchors + CharSpec.
/// Guarantees seamless continuity with zero gaps or z-fighting across Rectus Abdominis, Linea Alba,
/// Linea Semilunaris, Lower Rectus Sheath, and External Oblique aponeurosis in all body presets!
const AbdomenWall = struct {
    k: f32,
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
        // Upper rectus reaches across 5th-6th costal cartilages just lateral to lower gladiolus/xiphoid
        const p_xiph = anc.sternum_line[4].mul(0.35).add(anc.sternum_line[5].mul(0.65));
        const p_sym = anc.pubic_symphysis;

        const z_top = p_xiph.z + 0.004 * k;
        const z_bot = p_sym.z + 0.006 * k;
        // Mid-abdominal wall follows natural gentle anterior arc between xiphoid & pubic symphysis,
        // bounded strictly inside `sp.waist_rz` so neither male nor female bellies protrude through skin!
        const z_lin = 0.5 * (z_top + z_bot);
        const z_mid_raw = z_lin + (0.006 + 0.004 * sp.sex) * k;
        const z_mid_cap = sp.waist_rz * (0.76 + 0.04 * sp.sex);
        const z_mid_target = @min(z_mid_raw, z_mid_cap);

        const waist_rx = @max(sp.waist_rx, 0.080 * k);
        // Rectus lateral width scales naturally with ribcage / waist breadth (sleeker in female / anime)
        const rectus_w_mid = @min(waist_rx * (0.55 + 0.04 * sp.sex), (0.062 + 0.007 * sp.sex) * k);
        const rectus_w_top = rectus_w_mid * 1.14;
        const rectus_w_bot = @max(0.024 * k, @abs(anc.pubic_crest[0].x) * 1.16);

        return .{
            .k = k,
            .y_top = p_xiph.y,
            .y_bot = p_sym.y + 0.008 * k,
            .z_top = z_top,
            .z_bot = z_bot,
            .z_mid_target = z_mid_target,
            .waist_rx = waist_rx,
            .rectus_w_top = rectus_w_top,
            .rectus_w_mid = rectus_w_mid,
            .rectus_w_bot = rectus_w_bot,
            .alba_half_top = 0.0036 * k,
            .alba_half_bot = 0.0022 * k,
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
        const lat_t = @min(ax / @max(self.waist_rx, 0.06), 1.30);
        const z_curve = -0.028 * self.k * lat_t * lat_t * (1.0 - 0.22 * v);
        return Vec3.init(x, y, z_center + z_curve);
    }

    /// Lateral edge X magnitude of the Rectus Abdominis (Linea Semilunaris) at vertical fraction `vf`.
    fn rectusOuterX(self: AbdomenWall, vf: f32) f32 {
        const v = ms.clamp01(vf);
        const upper = ms.lerp(self.rectus_w_top, self.rectus_w_mid, ms.smoothstep(0.0, 0.54, v));
        const lower_t = ms.smoothstep(0.50, 1.0, v);
        return ms.lerp(upper, self.rectus_w_bot, lower_t * lower_t * 0.84 + lower_t * 0.16);
    }

    /// Medial edge X magnitude of the Rectus Abdominis (bordering Linea Alba) at vertical fraction `vf`.
    fn rectusInnerX(self: AbdomenWall, vf: f32) f32 {
        const v = ms.clamp01(vf);
        return ms.lerp(self.alba_half_top, self.alba_half_bot, ms.smoothstep(0.15, 0.90, v));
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
    const torso_mask = spec.partBit(.torso);

    const wall = AbdomenWall.init(anc, sp);

    // =========================================================================
    // 1. LINEA ALBA (Crisp Pearlescent Midline Tendon: Xiphisternal -> Pubic Symphysis)
    // =========================================================================
    {
        const xiph = anc.sternum_line[5];
        const p_sym = anc.pubic_symphysis;
        const w_top = wall.alba_half_top * 1.25;
        const w_mid = (wall.alba_half_top * 0.85 + wall.alba_half_bot * 0.15) * 1.10;
        const w_bot = wall.alba_half_bot * 1.25;

        const orig = [3]Vec3{
            xiph.add(Vec3.init(-w_top, 0.008 * k, 0.003 * k)),
            xiph.add(Vec3.init(0.0, 0.008 * k, 0.003 * k)),
            xiph.add(Vec3.init(w_top, 0.008 * k, 0.003 * k)),
        };
        const ins = [3]Vec3{
            p_sym.add(Vec3.init(-w_bot, 0.008 * k, 0.004 * k)),
            p_sym.add(Vec3.init(0.0, 0.008 * k, 0.004 * k)),
            p_sym.add(Vec3.init(w_bot, 0.008 * k, 0.004 * k)),
        };
        const mid_l = wall.evalSurface(0.50, -w_mid).add(Vec3.init(0, 0, 0.0018 * k));
        const mid_c = wall.evalSurface(0.50, 0.0).add(Vec3.init(0, 0, 0.0006 * k)); // subtle central sulcus
        const mid_r = wall.evalSurface(0.50, w_mid).add(Vec3.init(0, 0, 0.0018 * k));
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
            .bone_clearance_mm = 1.8,
            .thickness = 0.0020,
            .nu = 8,
            .nv = 22,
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
                ms.lerpV(anc.rib_ant_mid[si][2], anc.rib_lat[si][1], 0.32),
                ms.lerpV(anc.rib_ant_mid[si][3], anc.rib_lat[si][2], 0.36),
                ms.lerpV(anc.rib_ant_mid[si][4], anc.rib_lat[si][3], 0.36),
            };
            // Tuck insertion strictly onto medial-inferior border of coracoid so it NEVER pokes through Pec Major on atrophy!
            const pm_ins = [3]Vec3{
                cor.add(Vec3.init(-side * 0.006 * k, -0.002 * k, -0.004 * k)),
                cor.add(Vec3.init(-side * 0.003 * k, -0.004 * k, -0.004 * k)),
                cor.add(Vec3.init(side * 0.001 * k, -0.006 * k, -0.004 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "pectoralis_minor",
                .origin_curve = &pm_orig,
                .insert_curve = &pm_ins,
                .mid_bias = Vec3.init(side * 0.002 * k, -0.002 * k, 0.001 * k),
                .outward_hint = Vec3.init(side * 0.36, 0.14, 0.92).norm(),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .bone_clearance_mm = 1.1,
                .thickness_out = 0.0048,
                .thickness_in = 0.0020,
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
        // Seamless collar beneath clavicle, crisp deltopectoral groove superolaterally!
        // ---------------------------------------------------------------------
        {
            const cl0 = anc.clavicle_curve[si][0];
            const cl1 = anc.clavicle_curve[si][1];
            const cl2 = anc.clavicle_curve[si][2];
            const cl3 = anc.clavicle_curve[si][3];
            // Anterior-inferior border of medial 1/2 of clavicle
            const clav_orig = [4]Vec3{
                cl0.add(Vec3.init(-side * 0.002 * k, -0.005 * k, 0.005 * k)),
                cl1.add(Vec3.init(0.0, -0.004 * k, 0.006 * k)),
                cl2.add(Vec3.init(0.0, -0.004 * k, 0.005 * k)),
                ms.lerpV(cl2, cl3, 0.78).add(Vec3.init(0.0, -0.004 * k, 0.004 * k)),
            };
            // Converges laterally & inferiorly onto distal half of lateral lip of bicipital groove!
            const clav_ins = [3]Vec3{
                groove.add(hum_down.mul(0.028 * k)).add(Vec3.init(side * 0.001 * k, 0.0, 0.003 * k)),
                groove.add(hum_down.mul(0.017 * k)).add(Vec3.init(side * 0.001 * k, 0.0, 0.003 * k)),
                groove.add(hum_down.mul(0.006 * k)).add(Vec3.init(side * 0.001 * k, 0.0, 0.002 * k)),
            };
            // Sweeps cleanly anterior to Rib 1-2 & Coracoid (ZERO bone poke-through even on atrophy!)
            const clav_mid = [4]Vec3{
                ms.lerpV(clav_orig[0], clav_ins[0], 0.42).add(Vec3.init(side * 0.004 * k, -0.003 * k, 0.020 * k)),
                ms.lerpV(clav_orig[1], clav_ins[1], 0.45).add(Vec3.init(side * 0.005 * k, -0.002 * k, 0.020 * k)),
                ms.lerpV(clav_orig[2], clav_ins[1], 0.48).add(Vec3.init(side * 0.005 * k, -0.002 * k, 0.018 * k)),
                ms.lerpV(clav_orig[3], clav_ins[2], 0.50).add(Vec3.init(side * 0.004 * k, -0.002 * k, 0.015 * k)),
            };

            try mb.addMuscleSheet(.{
                .name = "pectoralis_major_clavicular",
                .origin_curve = &clav_orig,
                .insert_curve = &clav_ins,
                .mid_curve = &clav_mid,
                .outward_hint = Vec3.init(side * 0.24, 0.24, 0.94).norm(),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = chest_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.30,
                .bone_clearance_mm = 3.4,
                .thickness_out = 0.0144,
                .thickness_in = 0.0024,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.028,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.07,
                .peak_v = 0.42,
                .fascicle_grooves = 2,
                .nu = 14,
                .nv = 18,
                .color_tone = 0.58,
                .epimysium = 0.14,
                .shader_pennation = 0.33,
                .bio = .{
                    .pcsa_gain = 1.24,
                    .sex_gain = 0.22,
                    .concave_factor = 0.32,
                    .ptosis_gain = 0.18,
                    .anime_soften = 0.16,
                },
                .vol_ratio = vol_pec_clav,
            });
        }

        // ---------------------------------------------------------------------
        // 2C. PECTORALIS MAJOR — STERNOCOSTAL & ABDOMINAL HEAD (`twist_180_insert = true`!)
        // Continuous sternal-to-5th-costal origin (zero intercostal gap hops!) + generous anterior rib dome
        // clearance -> silky classical lower pec border & ZERO costal-cartilage poke-through on female/atrophy!
        // ---------------------------------------------------------------------
        {
            const st_top = ms.lerpV(anc.sternum_edge[si][0], anc.sternum_edge[si][1], 0.26);
            const st1 = anc.sternum_edge[si][1];
            const st2 = anc.sternum_edge[si][2];
            const st3 = anc.sternum_edge[si][3];
            const st4 = anc.sternum_edge[si][4];
            const st5 = ms.lerpV(anc.sternum_edge[si][4], anc.sternum_edge[si][5], 0.55);
            // 5th costal cartilage joins directly to lower gladiolus without crossing an empty intercostal slot!
            const r5_med = ms.lerpV(st5, anc.rib_ant_mid[si][4], 0.58);
            const r6_ant = anc.rib_ant_mid[si][5];

            // Bring sternal origin right alongside midline (~32% sternal edge -> refined ~5-6mm sternal cleft
            // matching `ref_01`/`ref_05`, avoiding a stark wide bare bone plank down the center chest!)
            const stPt = struct {
                fn run(p: Vec3, scale_k: f32) Vec3 {
                    return Vec3.init(p.x * 0.32, p.y, p.z + 0.0055 * scale_k);
                }
            }.run;

            // Smooth continuous origin strictly superior (u=0) -> inferior (u=1) for 180-deg axillary fold twist!
            const pec_orig = [7]Vec3{
                stPt(st_top, k),
                stPt(st1, k),
                stPt(st2, k),
                stPt(st3, k),
                stPt(st4, k),
                stPt(st5, k).add(Vec3.init(side * 0.003 * k, -0.004 * k, 0.003 * k)),
                r5_med.add(Vec3.init(side * 0.004 * k, -0.009 * k, 0.007 * k)),
            };

            // Insertion strictly superior (u=0) -> inferior (u=1) along bicipital groove lateral lip!
            const pec_ins = [3]Vec3{
                groove.sub(hum_down.mul(0.010 * k)).add(Vec3.init(side * 0.002 * k, 0.0, 0.003 * k)),
                groove.add(hum_down.mul(0.008 * k)).add(Vec3.init(side * 0.002 * k, 0.0, 0.003 * k)),
                groove.add(hum_down.mul(0.026 * k)).add(Vec3.init(side * 0.002 * k, 0.0, 0.002 * k)),
            };

            // Anterior-convex mid-surface dome arched cleanly ahead of 2nd-6th costal cartilages
            // so even at 0.55 atrophy or slender female proportions, zero cartilage prongs ever pierce through!
            const r2_ant = anc.rib_ant_mid[si][1];
            const r3_ant = anc.rib_ant_mid[si][2];
            const r4_ant = anc.rib_ant_mid[si][3];
            const r5_ant = anc.rib_ant_mid[si][4];
            const r5_lat = anc.rib_lat[si][3];
            const r6_lat = anc.rib_lat[si][4];
            const pec_mid = [5]Vec3{
                ms.lerpV(r2_ant, pec_ins[0], 0.28).add(Vec3.init(side * 0.010 * k, 0.005 * k, 0.034 * k)),
                ms.lerpV(r3_ant, pec_ins[0], 0.32).add(Vec3.init(side * 0.014 * k, 0.003 * k, 0.040 * k)),
                ms.lerpV(r4_ant, pec_ins[1], 0.36).add(Vec3.init(side * 0.018 * k, -0.001 * k, 0.041 * k)),
                ms.lerpV(r5_ant, r5_lat, 0.42).add(Vec3.init(side * 0.008 * k, 0.002 * k, 0.036 * k)),
                ms.lerpV(r6_ant, r6_lat, 0.44).add(Vec3.init(side * 0.012 * k, 0.012 * k, 0.030 * k)),
            };

            try mb.addMuscleSheet(.{
                .name = "pectoralis_major_sternocostal",
                .origin_curve = &pec_orig,
                .insert_curve = &pec_ins,
                .mid_curve = &pec_mid,
                .outward_hint = Vec3.init(side * 0.26, -0.06, 0.96).norm(),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = chest_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.32,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 5.2, // clears 2nd-5th costal cartilage domes cleanly even at 0.55 atrophy!
                .thickness_out = 0.0192,
                .thickness_in = 0.0018,
                .edge_thick = 0.0024,
                .t_mtj0 = 0.015, // hairline delicate sternal aponeurosis seam (no thick white chest plank!)
                .t_mtj1 = 0.89, // lush muscular belly sweeping into anterior axillary fold
                .mtj_feather = 0.045,
                .twist_180_insert = true,
                .peak_v = 0.40,
                .fascicle_grooves = 4,
                .nu = 24,
                .nv = 24,
                .color_tone = 0.54,
                .epimysium = 0.14,
                .shader_pennation = 0.33,
                .bio = .{
                    .pcsa_gain = 1.30,
                    .sex_gain = 0.24,
                    .concave_factor = 0.32,
                    .ptosis_gain = 0.45,
                    .anime_soften = 0.16,
                },
                .vol_ratio = vol_pec_stern,
            });
        }

        // ---------------------------------------------------------------------
        // 2D. SERRATUS ANTERIOR — 5 Crisp Rib-Hugging Digitations ("Shark Gills" on Ribs 4..8!)
        // Reach anterolaterally to interdigitate directly with External Oblique slips,
        // wrapping tightly around lateral ribs to medial scapular border & inferior angle!
        // ---------------------------------------------------------------------
        {
            const ser_names = [5][]const u8{
                "serratus_ant_r4",
                "serratus_ant_r5",
                "serratus_ant_r6",
                "serratus_ant_r7",
                "serratus_ant_r8",
            };
            // Forward stair-step fractions along ribs 4..8 (`lerpV(rib_lat, p_ant, fwd)`):
            // Extends far enough anterolaterally to interlock finger-to-finger with External Oblique!
            const fwd_fracs = [5]f32{ 0.44, 0.58, 0.64, 0.56, 0.42 };
            // Broad flat rib-hugging blades sealing lateral thorax with sharp shark-gill sulci!
            const slip_w = [5]f32{ 0.0136, 0.0150, 0.0154, 0.0148, 0.0132 };
            const slip_h = [5]f32{ 0.0064, 0.0074, 0.0078, 0.0074, 0.0062 };

            for (0..5) |di| {
                // rib_lat[si][2..7] corresponds to Ribs 4, 5, 6, 7, 8!
                const p_lat = anc.rib_lat[si][2 + di];
                const p_ant_ref = if (di == 0)
                    anc.rib_ant_mid[si][3] // Rib 4 anterior
                else
                    anc.costal_arch[si][di - 1]; // Ribs 5..8 anterior costal arch!
                const p_post = anc.rib_post_angle[si][3 + di]; // Ribs 4..8 posterior angle

                // Anterolateral rib origin (snaps strictly onto rib cortex!)
                const p_orig = ms.lerpV(p_lat, p_ant_ref, fwd_fracs[di]);

                // Insertion onto costal (deep) surface of medial scapular border & inferior angle
                const p_ins = switch (di) {
                    0 => ms.lerpV(anc.scapula_medial[si][1], anc.scapula_medial[si][2], 0.55),
                    1 => anc.scapula_medial[si][2],
                    2 => anc.scapula_medial[si][3],
                    3 => ms.lerpV(anc.scapula_medial[si][3], anc.scapula_medial[si][4], 0.65),
                    else => anc.scapula_medial[si][4],
                };

                // Wrap cleanly around lateral flank of its own rib then sweep upward-posteriorly beneath scapula
                const wp1 = p_lat.add(Vec3.init(side * 0.003 * k, 0.002 * k, 0.002 * k));
                const wp2 = ms.lerpV(p_lat, p_post, 0.58).add(Vec3.init(side * 0.004 * k, 0.006 * k, -0.003 * k));
                const wps = [2]Vec3{ wp1, wp2 };

                try mb.addSculptedMuscle(.{
                    .name = ser_names[di],
                    .origin = p_orig,
                    .insert = p_ins,
                    .waypoints = &wps,
                    .outward_hint = Vec3.init(side * 0.86, -0.05, 0.50).norm(),
                    .origin_part = torso_mask,
                    .insert_part = torso_mask,
                    .wrap_part = torso_mask,
                    .part0 = .torso,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .bone_clearance_mm = 1.6,
                    .tendon_r0 = 0.0052,
                    .tendon_r1 = 0.0054,
                    .tendon_flat0 = 0.34,
                    .tendon_flat1 = 0.34,
                    .belly_w = slip_w[di],
                    .belly_h_out = slip_h[di],
                    .belly_h_in = 0.0022,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.85,
                    .mtj_feather = 0.08,
                    .mtj_v_skew = 0.03,
                    .peak_t = 0.26,
                    .pennation = .fusiform,
                    .n_stations = 24,
                    .n_radial = 14,
                    .color_tone = 0.66,
                    .epimysium = 0.12,
                    .bio = .{
                        .pcsa_gain = 0.90,
                        .sex_gain = 0.16,
                        .concave_factor = 0.15,
                        .anime_soften = 0.14,
                    },
                });
            }
        }

        // ---------------------------------------------------------------------
        // 2E. RECTUS ABDOMINIS (`addSegmentedMuscle` w/ 3 Crisp Oblique Intersections!)
        // Rises right up onto 5th-7th costal cartilages to kiss Pec Major's inferior border!
        // ---------------------------------------------------------------------
        {
            const st_low = ms.lerpV(anc.sternum_line[4], anc.sternum_line[5], 0.45);
            const xiph_side = st_low.add(Vec3.init(side * wall.alba_half_top, 0.007 * k, 0.004 * k));
            const r5_ant = anc.rib_ant_mid[si][4].add(Vec3.init(0, 0.005 * k, 0.002 * k)); // 5th costal cartilage (high, meets Pec Major!)
            const ca0 = anc.costal_arch[si][0].add(Vec3.init(0, 0.005 * k, 0.002 * k)); // 5th costal arch
            const ca1 = anc.costal_arch[si][1].add(Vec3.init(0, 0.004 * k, 0.002 * k)); // 6th costal arch
            const max_top_x = wall.rectus_w_top;

            const clampX = struct {
                fn run(p: Vec3, s: f32, max_ax: f32) Vec3 {
                    const ax = @min(@abs(p.x), max_ax);
                    return Vec3.init(s * ax, p.y, p.z);
                }
            }.run;

            const rect_orig = [4]Vec3{
                xiph_side,
                clampX(ms.lerpV(xiph_side, r5_ant, 0.65), side, max_top_x * 0.52),
                clampX(ms.lerpV(r5_ant, ca0, 0.55), side, max_top_x * 0.82),
                clampX(ms.lerpV(ca0, ca1, 0.45), side, max_top_x),
            };

            // Insertion curve medial (u=0) -> lateral (u=1) along pubic symphysis & pubic crest/tubercle!
            const p_sym = anc.pubic_symphysis;
            const pcr = anc.pubic_crest[si];
            const rect_ins = [3]Vec3{
                p_sym.add(Vec3.init(side * wall.alba_half_bot, 0.008 * k, 0.004 * k)),
                ms.lerpV(p_sym, pcr, 0.54).add(Vec3.init(0.0, 0.006 * k, 0.003 * k)),
                pcr.add(Vec3.init(side * 0.003 * k, 0.004 * k, 0.002 * k)),
            };

            // Mid-abdominal Bezier control curve locked to the shared AbdomenWall surface!
            var rect_mid: [4]Vec3 = undefined;
            const x_in_mid = wall.rectusInnerX(0.50);
            const x_out_mid = wall.rectusOuterX(0.50);
            for (0..4) |iu| {
                const uf = @as(f32, @floatFromInt(iu)) / 3.0;
                const xm = side * ms.lerp(x_in_mid, x_out_mid, uf);
                const p_surf = wall.evalSurface(0.50, xm);
                const ins_u = ms.evalPolylineCatmull(&rect_ins, uf);
                rect_mid[iu] = AbdomenWall.bezierMidCtrl(rect_orig[iu], p_surf, ins_u);
            }

            // Subtle organic left/right stagger (Non-Uniformity Art Principle: never mechanical mirror!)
            const band_vs: [3]f32 = if (side > 0.0)
                .{ 0.195, 0.425, 0.655 }
            else
                .{ 0.210, 0.438, 0.667 };
            // Refined oblique upward-lateral intersection slant
            const band_tilt: f32 = if (side > 0.0) -0.032 else -0.028;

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
                .bone_clearance_mm = 2.0,
                .thickness_out = 0.0132,
                .thickness_in = 0.0040,
                .edge_thick = 0.0015,
                .band_vs = band_vs,
                .band_tilt = band_tilt,
                .band_half_w = 0.021, // crisp delicate classical tendinous intersections
                .t_mtj0 = 0.028, // crisp muscular origin over costal cartilages
                .t_mtj1 = 0.87,
                .nu = 14,
                .nv = 26,
                .color_tone = 0.48,
                .epimysium = 0.24,
                .bio = .{
                    .pcsa_gain = 0.85,
                    .sex_gain = 0.18,
                    .concave_factor = 0.25,
                    .anime_soften = 0.18,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 2F. LOWER ANTERIOR RECTUS SHEATH & RECESSED LINEA SEMILUNARIS + INGUINAL LIGAMENT
        // Seals lower pubic wall & lateral rectus sulcus cleanly without masking abdominal muscle relief!
        // ---------------------------------------------------------------------
        {
            const p_sym = anc.pubic_symphysis;
            const pcr = anc.pubic_crest[si];
            const asis = anc.asis[si];

            // (i) Lower Pubic Rectus Sheath (compact triangular collagen cap over lowest pubis transition)
            const v_sh0: f32 = 0.83;
            const v_shm: f32 = 0.915;
            const sh_orig = [3]Vec3{
                wall.evalSurface(v_sh0, side * wall.rectusInnerX(v_sh0)).add(Vec3.init(0, 0, 0.003 * k)),
                wall.evalSurface(v_sh0, side * 0.5 * (wall.rectusInnerX(v_sh0) + wall.rectusOuterX(v_sh0))).add(Vec3.init(0, 0, 0.0045 * k)),
                wall.evalSurface(v_sh0, side * wall.rectusOuterX(v_sh0)).add(Vec3.init(0, 0, 0.0025 * k)),
            };
            const sh_ins = [3]Vec3{
                p_sym.add(Vec3.init(side * wall.alba_half_bot * 0.8, 0.005 * k, 0.005 * k)),
                ms.lerpV(p_sym, pcr, 0.52).add(Vec3.init(0.0, 0.004 * k, 0.005 * k)),
                pcr.add(Vec3.init(side * 0.005 * k, 0.002 * k, 0.004 * k)),
            };
            const sh_mid = [3]Vec3{
                AbdomenWall.bezierMidCtrl(sh_orig[0], wall.evalSurface(v_shm, side * wall.rectusInnerX(v_shm)).add(Vec3.init(0, 0, 0.003 * k)), sh_ins[0]),
                AbdomenWall.bezierMidCtrl(sh_orig[1], wall.evalSurface(v_shm, side * 0.5 * (wall.rectusInnerX(v_shm) + wall.rectusOuterX(v_shm))).add(Vec3.init(0, 0, 0.004 * k)), sh_ins[1]),
                AbdomenWall.bezierMidCtrl(sh_orig[2], wall.evalSurface(v_shm, side * wall.rectusOuterX(v_shm)).add(Vec3.init(0, 0, 0.002 * k)), sh_ins[2]),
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
                .bone_clearance_mm = 1.5,
                .thickness = 0.0018,
                .nu = 10,
                .nv = 12,
            });

            // (ii) Deep Recessed Linea Semilunaris Backing (sits 4.5mm deep behind the rectus-oblique
            // seam so it seals any gap cleanly without slicing across the External Oblique belly!)
            const semi_orig = [3]Vec3{
                anc.costal_arch[si][1].add(Vec3.init(0, 0, -0.002 * k)),
                ms.lerpV(anc.costal_arch[si][1], anc.costal_arch[si][2], 0.50).add(Vec3.init(0, 0, -0.002 * k)),
                anc.costal_arch[si][2].add(Vec3.init(0, 0, -0.002 * k)),
            };
            const semi_ins = [3]Vec3{
                pcr.add(Vec3.init(-side * 0.002 * k, 0.003 * k, 0.001 * k)),
                pcr.add(Vec3.init(side * 0.003 * k, 0.003 * k, 0.001 * k)),
                ms.lerpV(pcr, asis, 0.12),
            };
            const x_semi_c = wall.rectusOuterX(0.50);
            const semi_mid = [3]Vec3{
                AbdomenWall.bezierMidCtrl(semi_orig[0], wall.evalSurface(0.50, side * (x_semi_c - 0.005 * k)).add(Vec3.init(0, 0, -0.0045 * k)), semi_ins[0]),
                AbdomenWall.bezierMidCtrl(semi_orig[1], wall.evalSurface(0.50, side * (x_semi_c + 0.000 * k)).add(Vec3.init(0, 0, -0.0045 * k)), semi_ins[1]),
                AbdomenWall.bezierMidCtrl(semi_orig[2], wall.evalSurface(0.50, side * (x_semi_c + 0.005 * k)).add(Vec3.init(0, 0, -0.0045 * k)), semi_ins[2]),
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
                .bone_clearance_mm = 1.4,
                .thickness = 0.0016,
                .nu = 6,
                .nv = 18,
            });

            // (iii) Inguinal Ligament (Poupart's Ligament: ASIS -> Pubic Tubercle, crisp Apollo's belt base!)
            const ing_dir = ms.safeNorm(pcr.sub(asis), Vec3.init(-side * 0.72, -0.64, 0.25));
            const ing_up = ms.safeNorm(Vec3.init(0, 1, 0).sub(ing_dir.mul(ing_dir.y)), Vec3.init(0, 1, 0));
            const ing_hw = 0.0052 * k;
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
            const ing_sling = Vec3.init(0.0, -0.008 * k, 0.007 * k);
            const ing_mid = [3]Vec3{
                ms.lerpV(ing_orig[0], ing_ins[0], 0.5).add(ing_sling),
                ms.lerpV(ing_orig[1], ing_ins[1], 0.5).add(ing_sling),
                ms.lerpV(ing_orig[2], ing_ins[2], 0.5).add(ing_sling),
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
                .bone_clearance_mm = 1.5,
                .thickness = 0.0022,
                .nu = 8,
                .nv = 14,
            });
        }

        // ---------------------------------------------------------------------
        // 2G. EXTERNAL OBLIQUE — FULL ANTEROLATERAL SHEET + PEARLESCENT INGUINAL APONEUROSIS!
        // Classic "hands-in-pockets" oblique fiber flow: EVERY fiber descends anteromedially from
        // Ribs 5..11 (exact `lerpV(rib_lat, costal_arch, f)` interlocking directly behind Serratus tips!)
        // cleanly into Linea Semilunaris -> Pubic Crest -> Inguinal Ligament with ZERO exposed costal gap!
        // ---------------------------------------------------------------------
        {
            const asis = anc.asis[si];
            const pcr = anc.pubic_crest[si];

            // 7-point origin using unified `lerpV(rib_lat, costal_arch, f)` frame (same frame as Serratus!):
            // Directly interlocks 8-10% posterior to Serratus Anterior r5..r8 tips (0.58, 0.64, 0.56, 0.42)
            // so the two muscle groups weave finger-to-finger with ZERO exposed white rib gap!
            const eo_ant_orig = [7]Vec3{
                ms.lerpV(anc.rib_lat[si][3], anc.costal_arch[si][0], 0.48), // Rib 5 slip (interlocks w/ serratus r5!)
                ms.lerpV(anc.rib_lat[si][4], anc.costal_arch[si][1], 0.52), // Rib 6 slip (interlocks w/ serratus r6!)
                ms.lerpV(anc.rib_lat[si][5], anc.costal_arch[si][2], 0.44), // Rib 7 slip (interlocks w/ serratus r7!)
                ms.lerpV(anc.rib_lat[si][6], anc.costal_arch[si][3], 0.30), // Rib 8 slip (interlocks w/ serratus r8!)
                anc.rib_lat[si][7], // Rib 9 lateral
                anc.rib_10_12_tip[si][0], // Rib 10 lateral tip
                anc.rib_10_12_tip[si][1], // Rib 11 lateral tip
            };

            // 7-point monotonic anteromedial insertion ("hands-in-pockets" descent -> ZERO kink or crease!):
            // Upper 4 trace full Linea Semilunaris (v=0.14..0.76); lower 3 sweep smoothly across Pubic Crest
            // -> Inguinal Ligament -> ASIS/iliac crest overlap so anterior & lateral sheets merge invisibly!
            const eo_ant_ins = [7]Vec3{
                wall.evalSurface(0.14, side * (wall.rectusOuterX(0.14) - 0.005 * k)).add(Vec3.init(0, 0, 0.001 * k)),
                wall.evalSurface(0.35, side * (wall.rectusOuterX(0.35) - 0.005 * k)).add(Vec3.init(0, 0, 0.001 * k)),
                wall.evalSurface(0.56, side * (wall.rectusOuterX(0.56) - 0.004 * k)).add(Vec3.init(0, 0, 0.001 * k)),
                wall.evalSurface(0.76, side * (wall.rectusOuterX(0.76) - 0.003 * k)).add(Vec3.init(0, 0, 0.002 * k)),
                pcr.add(Vec3.init(side * 0.004 * k, 0.004 * k, 0.004 * k)),
                ms.lerpV(pcr, asis, 0.48).add(Vec3.init(0, -0.005 * k, 0.005 * k)),
                anc.iliac_crest[si][1].add(Vec3.init(side * 0.001 * k, 0.001 * k, 0.002 * k)),
            };

            // Smooth barrel-shaped flank/costal mid-surface targets bridging lower ribcage seamlessly into waist!
            var eo_ant_mid: [7]Vec3 = undefined;
            for (0..7) |iu| {
                const uf = @as(f32, @floatFromInt(iu)) / 6.0;
                const p0 = eo_ant_orig[iu];
                const p1 = eo_ant_ins[iu];
                const pm_lin = ms.lerpV(p0, p1, 0.46);
                const vf_est = ms.clamp01((wall.y_top - pm_lin.y) / @max(wall.y_top - wall.y_bot, 0.05));
                const surf_ref = wall.evalSurface(vf_est, pm_lin.x);
                const arch_lift = @sin(uf * std.math.pi);
                // Gently taper z-offset on lateral tail (uf -> 1) so it blends flush onto the iliac flank sheet!
                const lat_blend = ms.smoothstep(0.72, 1.0, uf);
                const target = Vec3.init(
                    pm_lin.x + side * (0.008 + 0.007 * arch_lift) * k,
                    pm_lin.y - 0.003 * k,
                    ms.lerp(@max(pm_lin.z + 0.010 * k, surf_ref.z + (0.006 - 0.001 * uf) * k), pm_lin.z + 0.005 * k, lat_blend),
                );
                eo_ant_mid[iu] = AbdomenWall.bezierMidCtrl(p0, target, p1);
            }

            try mb.addMuscleSheet(.{
                .name = "external_oblique_anterior",
                .origin_curve = &eo_ant_orig,
                .insert_curve = &eo_ant_ins,
                .mid_curve = &eo_ant_mid,
                .outward_hint = Vec3.init(side * 0.64, -0.04, 0.77).norm(),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = true,
                .bone_clearance_mm = 2.8,
                .thickness_out = 0.0112,
                .thickness_in = 0.0028,
                .edge_thick = 0.0015,
                .t_mtj0 = 0.038,
                .t_mtj1 = 0.70, // silky crescentic pearlescent external oblique & inguinal aponeurosis!
                .mtj_feather = 0.22,
                .mtj1_center_boost = 0.08, // organic crescentic MTJ contour along lateral abdomen!
                .peak_v = 0.36,
                .fascicle_grooves = 5,
                .nu = 22,
                .nv = 24,
                .color_tone = 0.40,
                .epimysium = 0.24,
                .shader_pennation = 0.33,
                .bio = .{
                    .pcsa_gain = 0.88,
                    .sex_gain = 0.16,
                    .concave_factor = 0.30,
                    .anime_soften = 0.18,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 2H. EXTERNAL OBLIQUE — LATERAL ILIAC FLANK RIDGE (Ribs 9..12 -> Iliac Crest Lip!)
        // Merges seamlessly under anterior sheet's lateral tail (ASIS -> crest[1]) eliminating
        // any vertical split crease while sculpting a bold muscular iliac crest flank pad!
        // ---------------------------------------------------------------------
        {
            const eo_lat_orig = [4]Vec3{
                anc.rib_lat[si][7], // Rib 9 lateral
                anc.rib_10_12_tip[si][0], // Rib 10 lateral
                anc.rib_10_12_tip[si][1], // Rib 11 tip
                anc.rib_10_12_tip[si][2], // Rib 12 tip
            };
            // Anterior-lateral iliac crest outer lip: ASIS -> tubercle -> apex -> posterior-lateral crest!
            const eo_lat_ins = [5]Vec3{
                anc.iliac_crest[si][0], // ASIS
                anc.iliac_crest[si][1],
                anc.iliac_crest[si][2], // iliac tubercle
                anc.iliac_crest[si][4], // iliac apex
                anc.iliac_crest[si][6], // posterior-lateral iliac crest
            };

            const eo_lat_mid = [4]Vec3{
                AbdomenWall.bezierMidCtrl(eo_lat_orig[0], ms.lerpV(eo_lat_orig[0], eo_lat_ins[0], 0.54).add(Vec3.init(side * 0.008 * k, -0.002 * k, 0.007 * k)), eo_lat_ins[0]),
                AbdomenWall.bezierMidCtrl(eo_lat_orig[1], ms.lerpV(eo_lat_orig[1], eo_lat_ins[2], 0.54).add(Vec3.init(side * 0.012 * k, -0.003 * k, 0.004 * k)), eo_lat_ins[2]),
                AbdomenWall.bezierMidCtrl(eo_lat_orig[2], ms.lerpV(eo_lat_orig[2], eo_lat_ins[3], 0.54).add(Vec3.init(side * 0.011 * k, -0.002 * k, -0.001 * k)), eo_lat_ins[3]),
                AbdomenWall.bezierMidCtrl(eo_lat_orig[3], ms.lerpV(eo_lat_orig[3], eo_lat_ins[4], 0.54).add(Vec3.init(side * 0.008 * k, -0.002 * k, -0.006 * k)), eo_lat_ins[4]),
            };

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
                .bone_clearance_mm = 2.0,
                .thickness_out = 0.0136,
                .thickness_in = 0.0036,
                .edge_thick = 0.0016,
                .t_mtj0 = 0.055,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.08,
                .peak_v = 0.68, // bold muscular flank pad overhanging iliac crest!
                .fascicle_grooves = 4,
                .nu = 16,
                .nv = 18,
                .color_tone = 0.45,
                .epimysium = 0.16,
                .bio = .{
                    .pcsa_gain = 0.90,
                    .sex_gain = 0.16,
                    .concave_factor = 0.28,
                    .anime_soften = 0.16,
                },
            });
        }
    }
}
