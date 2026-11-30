//! L2 Myology Module 3: Posterior Torso Musculature (`muscle_torso_back.zig`).
//! Museum-grade écorché posterior trunk calibrated against `ref_01`, `ref_04`, `ref_05`, `ref_06`
//! with true 3-pass BVH layer-over-layer draping (`captureLayerSurface()`):
//!   Pass 1 (Deep): Ligamentum Nuchae, Erector Spinae twin columns (Longissimus, Iliocostalis, Spinalis),
//!      Rhomboid Minor & Major, Serratus Posterior Inferior, Rotator Cuff (Supraspinatus, full fossa-filling
//!      Infraspinatus, Teres Minor, proud sculpted Teres Major pillow).
//!   Pass 2 (Mid — draped over Pass 1 BVH): Thin sacral fascia backing + ONE continuous sweeping
//!      Latissimus Dorsi & Thoracolumbar Fascia fan (`mtj0_u_curve` sculpts the pearlescent lower-back diamond
//!      transitioning seamlessly via fibrous bristles into crimson lateral wings, zero seam or erector breakthrough!).
//!   Pass 3 (Superficial — draped over Pass 2 BVH): ONE continuous seamless Kite Trapezius mantle
//!      (`mtj0_u_curve` sculpts the C7-T1 Speculum Rhomboideum diamond; `mtj1_u_curve` sculpts the triangular
//!      medial scapular spine root aponeurosis; zero horizontal seams between Upper / Mid / Lower!).
const std = @import("std");
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = ms.Vec3;
const lerpV = ms.lerpV;
const safeNorm = ms.safeNorm;

pub fn build(mb: *ms.MuscleBuilder) !void {
    const sp = mb.atlas.sp;
    const anc = mb.anchors;
    const k = sp.height / 1.629;

    const torso_mask = spec.partBit(.torso);
    const head_neck_mask = spec.partBit(.head_neck);
    const axis_mask = torso_mask | head_neck_mask;

    const erector_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 0.88,
        .sex_gain = 0.14,
        .concave_factor = 0.12,
        .anime_soften = 0.16,
    };
    const rhomb_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 0.82,
        .sex_gain = 0.14,
        .concave_factor = 0.12,
        .anime_soften = 0.16,
    };
    const lat_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.24,
        .sex_gain = 0.18,
        .concave_factor = 0.28,
        .anime_soften = 0.16,
    };
    const trap_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.15,
        .sex_gain = 0.18,
        .concave_factor = 0.24,
        .anime_soften = 0.22,
    };

    // =========================================================================
    // PASS 1 (DEEP LAYER): LIGAMENTUM NUCHAE, ERECTORS, RHOMBOIDS & ROTATOR CUFF
    // =========================================================================
    {
        const nuch_orig = [_]Vec3{
            anc.inion.add(Vec3.init(0.0016 * k, 0.0, 0.0)),
            anc.spinous[1].add(Vec3.init(0.0016 * k, 0.0, -0.0014 * k)),
            anc.spinous[3].add(Vec3.init(0.0016 * k, 0.0, -0.0014 * k)),
            anc.spinous[5].add(Vec3.init(0.0018 * k, 0.0, -0.0010 * k)),
            anc.spinous[6].add(Vec3.init(0.0018 * k, 0.0, 0.0)),
        };
        const nuch_ins = [_]Vec3{
            anc.inion.add(Vec3.init(-0.0016 * k, 0.0, 0.0)),
            anc.spinous[1].add(Vec3.init(-0.0016 * k, 0.0, -0.0014 * k)),
            anc.spinous[3].add(Vec3.init(-0.0016 * k, 0.0, -0.0014 * k)),
            anc.spinous[5].add(Vec3.init(-0.0018 * k, 0.0, -0.0010 * k)),
            anc.spinous[6].add(Vec3.init(-0.0018 * k, 0.0, 0.0)),
        };
        try mb.addAponeurosisSheet(.{
            .name = "ligamentum_nuchae",
            .origin_curve = &nuch_orig,
            .insert_curve = &nuch_ins,
            .outward_hint = Vec3.init(0.0, 0.05, -1.0),
            .origin_part = head_neck_mask,
            .insert_part = head_neck_mask,
            .wrap_part = axis_mask,
            .part0 = .head_neck,
            .part1 = .torso,
            .snap_origin = true,
            .snap_insert = true,
            .wrap_bone = true,
            .origin_outward_mm = 0.25,
            .insert_outward_mm = 0.25,
            .bone_clearance_mm = 1.4,
            .thickness = 0.0018,
            .nu = 12,
            .nv = 4,
        });
    }

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const arm_mask = ba.armMask(side);
        const arm_part = ba.armPart(side);
        const torso_arm_mask = torso_mask | arm_mask;

        const hum_down = safeNorm(anc.hum_shaft[si][1].sub(anc.hum_shaft[si][0]), Vec3.init(0, -1, 0));
        const hum_med = safeNorm(anc.hum_head[si].sub(anc.hum_greater_tub[si]), Vec3.init(-side, 0, 0));

        // 1a. Longissimus Thoracis & Lumborum (primary paravertebral pillar sculpting lumbar furrow!)
        {
            const orig_raw = lerpV(anc.sacrum_crest[2], anc.sacrum_lat[si][2], 0.52);
            const ins_raw = anc.transverse[si][8]; // T2
            const wp = [_]Vec3{
                lerpV(anc.sacrum_crest[0], anc.psis[si], 0.45).add(Vec3.init(0, 0, -0.001 * k)),
                anc.transverse[si][22].add(Vec3.init(-side * 0.007 * k, 0, -0.002 * k)), // L4
                anc.transverse[si][20].add(Vec3.init(-side * 0.007 * k, 0, -0.003 * k)), // L2
                anc.transverse[si][17].add(Vec3.init(-side * 0.002 * k, 0, 0.001 * k)), // T11
                anc.transverse[si][14].add(Vec3.init(0, 0, 0.003 * k)), // T8
                anc.transverse[si][11].add(Vec3.init(0, 0, 0.004 * k)), // T5
            };
            try mb.addSculptedMuscle(.{
                .name = "erector_longissimus",
                .origin = orig_raw,
                .insert = ins_raw,
                .waypoints = &wp,
                .outward_hint = Vec3.init(side * 0.14, 0.0, -0.99),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0135,
                .tendon_r1 = 0.0046,
                .tendon_flat0 = 0.36,
                .tendon_flat1 = 0.46,
                .belly_w = 0.0195,
                .belly_h_out = 0.0108,
                .belly_h_in = 0.0050,
                .t_mtj0 = 0.34,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.12,
                .mtj_v_skew = 0.03,
                .peak_t = 0.28,
                .pennation = .multipennate,
                .lobe_grooves = 1,
                .n_stations = 28,
                .n_radial = 16,
                .color_tone = 0.22,
                .epimysium = 0.20,
                .bio = erector_bio,
            });
        }

        // 1b. Iliocostalis Lumborum & Thoracis
        {
            const orig_raw = lerpV(anc.psis[si], anc.iliac_crest[si][6], 0.45);
            const ins_raw = anc.rib_post_angle[si][2];
            const wp = [_]Vec3{
                anc.transverse[si][22].add(Vec3.init(side * 0.007 * k, 0, -0.001 * k)),
                anc.transverse[si][20].add(Vec3.init(side * 0.008 * k, 0, 0.0)),
                anc.rib_post_angle[si][11].add(Vec3.init(-side * 0.004 * k, 0, 0.005 * k)),
                anc.rib_post_angle[si][8].add(Vec3.init(-side * 0.004 * k, 0, 0.006 * k)),
                anc.rib_post_angle[si][5].add(Vec3.init(-side * 0.004 * k, 0, 0.006 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "erector_iliocostalis",
                .origin = orig_raw,
                .insert = ins_raw,
                .waypoints = &wp,
                .outward_hint = Vec3.init(side * 0.28, 0.0, -0.96),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 0.8,
                .tendon_r0 = 0.0120,
                .tendon_r1 = 0.0042,
                .tendon_flat0 = 0.36,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0158,
                .belly_h_out = 0.0072,
                .belly_h_in = 0.0042,
                .t_mtj0 = 0.32,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.11,
                .peak_t = 0.22,
                .pennation = .unipennate,
                .n_stations = 26,
                .n_radial = 14,
                .color_tone = 0.26,
                .epimysium = 0.18,
                .bio = erector_bio,
            });
        }

        // 1c. Spinalis Thoracis (deep spinous sulcus support)
        {
            const orig_raw = anc.spinous[20].add(Vec3.init(side * 0.008 * k, 0, 0.005 * k));
            const ins_raw = anc.spinous[10].add(Vec3.init(side * 0.007 * k, 0, 0.005 * k));
            const wp = [_]Vec3{
                lerpV(anc.spinous[18], anc.transverse[si][18], 0.44).add(Vec3.init(0, 0, 0.004 * k)),
                lerpV(anc.spinous[15], anc.transverse[si][15], 0.44).add(Vec3.init(0, 0, 0.004 * k)),
                lerpV(anc.spinous[12], anc.transverse[si][12], 0.44).add(Vec3.init(0, 0, 0.004 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "erector_spinalis",
                .origin = orig_raw,
                .insert = ins_raw,
                .waypoints = &wp,
                .outward_hint = Vec3.init(side * 0.10, 0.0, -0.99),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0050,
                .tendon_r1 = 0.0042,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0092,
                .belly_h_out = 0.0056,
                .belly_h_in = 0.0038,
                .t_mtj0 = 0.20,
                .t_mtj1 = 0.86,
                .peak_t = 0.46,
                .n_stations = 20,
                .n_radial = 12,
                .color_tone = 0.20,
                .epimysium = 0.16,
                .bio = .{ .pcsa_gain = 0.70, .sex_gain = 0.12, .anime_soften = 0.18 },
            });
        }

        // 2a. Rhomboid Minor (deep under C7-T1 Speculum Rhomboideum)
        {
            const rmin_orig = [_]Vec3{
                anc.spinous[6].add(Vec3.init(side * 0.005 * k, 0, 0.006 * k)),
                anc.spinous[7].add(Vec3.init(side * 0.005 * k, 0, 0.006 * k)),
            };
            const rmin_ins = [_]Vec3{
                lerpV(anc.scapula_medial[si][0], anc.scapula_medial[si][1], 0.55),
                anc.scapula_medial[si][1],
            };
            try mb.addMuscleSheet(.{
                .name = "rhomboid_minor",
                .origin_curve = &rmin_orig,
                .insert_curve = &rmin_ins,
                .mid_bias = Vec3.init(0.0, 0.0, 0.004 * k),
                .outward_hint = Vec3.init(side * 0.12, 0.05, -0.99),
                .origin_part = axis_mask,
                .insert_part = torso_mask,
                .wrap_part = axis_mask,
                .part0 = .torso,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 0.7,
                .thickness_out = 0.0036,
                .thickness_in = 0.0018,
                .edge_thick = 0.0008,
                .t_mtj0 = 0.30,
                .t_mtj1 = 0.88,
                .peak_v = 0.58,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 10,
                .color_tone = 0.28,
                .epimysium = 0.16,
                .bio = rhomb_bio,
            });
        }

        // 2b. Rhomboid Major (forms rich deep crimson floor of the Triangle of Auscultation!)
        {
            const rmaj_orig = [_]Vec3{
                anc.spinous[8].add(Vec3.init(side * 0.003 * k, 0, 0.004 * k)),
                anc.spinous[9].add(Vec3.init(side * 0.003 * k, 0, 0.004 * k)),
                anc.spinous[10].add(Vec3.init(side * 0.003 * k, 0, 0.004 * k)),
                anc.spinous[11].add(Vec3.init(side * 0.003 * k, 0, 0.004 * k)),
            };
            const rmaj_ins = [_]Vec3{
                anc.scapula_medial[si][1],
                anc.scapula_medial[si][2],
                anc.scapula_medial[si][3],
                anc.scapula_medial[si][4],
            };
            try mb.addMuscleSheet(.{
                .name = "rhomboid_major",
                .origin_curve = &rmaj_orig,
                .insert_curve = &rmaj_ins,
                .mid_bias = Vec3.init(0.0, 0.0, 0.002 * k),
                .outward_hint = Vec3.init(side * 0.16, 0.0, -0.98),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 1.2,
                .thickness_out = 0.0054,
                .thickness_in = 0.0022,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.18,
                .t_mtj1 = 0.88,
                .peak_v = 0.54,
                .fascicle_grooves = 3,
                .nu = 12,
                .nv = 12,
                .color_tone = 0.30,
                .epimysium = 0.18,
                .bio = rhomb_bio,
            });
        }

        // 2c. Serratus Posterior Inferior (flat deep rib-hugging support)
        {
            const spi_orig = [_]Vec3{
                anc.spinous[17],
                anc.spinous[18],
                anc.spinous[19],
                anc.spinous[20],
            };
            const spi_ins = [_]Vec3{
                anc.rib_post_angle[si][8].add(Vec3.init(side * 0.008 * k, -0.002 * k, 0.006 * k)),
                anc.rib_post_angle[si][9].add(Vec3.init(side * 0.008 * k, -0.002 * k, 0.006 * k)),
                anc.rib_post_angle[si][10].add(Vec3.init(side * 0.006 * k, -0.002 * k, 0.005 * k)),
                anc.rib_post_angle[si][11].add(Vec3.init(side * 0.005 * k, -0.001 * k, 0.005 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "serratus_posterior_inf",
                .origin_curve = &spi_orig,
                .insert_curve = &spi_ins,
                .mid_bias = Vec3.init(0.0, 0.0, 0.004 * k),
                .outward_hint = Vec3.init(side * 0.34, 0.0, -0.94),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 0.7,
                .thickness_out = 0.0024,
                .thickness_in = 0.0014,
                .edge_thick = 0.0007,
                .t_mtj0 = 0.38,
                .t_mtj1 = 0.88,
                .peak_v = 0.64,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 10,
                .color_tone = 0.24,
                .epimysium = 0.16,
                .bio = .{ .pcsa_gain = 0.42, .sex_gain = 0.10, .anime_soften = 0.18 },
                .emit_proxy = false,
            });
        }

        // 3a. Supraspinatus (fills supraspinous fossa under Trapezius -> superior greater tubercle, `ref_04`)
        {
            const sup_st = 1.0 - 0.56 * sp.stylize_anime;
            const sup_orig = lerpV(anc.scapula_medial[si][0], anc.scapula_medial[si][1], 0.55)
                .add(Vec3.init(side * 0.006 * k, 0.0, 0.0));
            const sup_ins = anc.hum_greater_tub[si].add(Vec3.init(0, 0.007 * k * sup_st, 0.002 * k));
            const sup_wp = [_]Vec3{
                lerpV(anc.scapula_medial[si][0], anc.scapula_spine[si][2], 0.52).add(Vec3.init(0, 0.007 * k * sup_st, -0.001 * k)),
                anc.scapula_spine[si][2].add(Vec3.init(side * 0.006 * k, 0.006 * k * sup_st, 0.009 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "supraspinatus",
                .origin = sup_orig,
                .insert = sup_ins,
                .waypoints = &sup_wp,
                .outward_hint = Vec3.init(side * 0.10, 0.82, -0.56),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 1.6 * (0.60 + 0.40 * sup_st),
                .tendon_r0 = 0.0086,
                .tendon_r1 = 0.0066,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.46,
                .belly_w = 0.0124 * (0.65 + 0.35 * sup_st),
                .belly_h_out = 0.0092 * (0.45 + 0.55 * sup_st),
                .belly_h_in = 0.0046,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.72,
                .peak_t = 0.36,
                .pennation = .bipennate,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.38,
                .epimysium = 0.20,
                .bio = .{ .pcsa_gain = 0.78, .sex_gain = 0.14, .anime_soften = 0.16 },
            });
        }

        // 3b. Infraspinatus (`ref_04` match: lush bipennate converging fan filling the ENTIRE infraspinous fossa
        //     right up to the crisp lower lip of the scapular spine, w/ delicate translucent silver fascia veil!)
        {
            const infra_orig = [_]Vec3{
                lerpV(anc.scapula_spine[si][2], anc.scapula_spine[si][3], 0.35).add(Vec3.init(0, -0.0045 * k, 0.001 * k)),
                anc.scapula_spine[si][2].add(Vec3.init(0, -0.0048 * k, 0.001 * k)),
                anc.scapula_spine[si][1].add(Vec3.init(0, -0.0050 * k, 0.001 * k)),
                anc.scapula_medial[si][1].add(Vec3.init(side * 0.004 * k, -0.0045 * k, 0.0)),
                anc.scapula_medial[si][2].add(Vec3.init(side * 0.004 * k, 0.0, 0.0)),
                anc.scapula_medial[si][3].add(Vec3.init(side * 0.004 * k, 0.0, 0.0)),
                lerpV(anc.scapula_medial[si][3], anc.scapula_medial[si][4], 0.76).add(Vec3.init(side * 0.006 * k, 0.001 * k, 0.0)),
            };
            const gt_post = anc.hum_greater_tub[si].add(Vec3.init(0, 0.0, -0.004 * k));
            const infra_ins = [_]Vec3{
                gt_post.add(Vec3.init(0, 0.0075 * k, 0.0)),
                gt_post.add(Vec3.init(0, 0.0035 * k, -0.001 * k)),
                gt_post.add(Vec3.init(0, -0.0005 * k, -0.002 * k)),
                gt_post.add(Vec3.init(0, -0.0045 * k, -0.002 * k)),
                gt_post.add(Vec3.init(0, -0.0080 * k, -0.002 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "infraspinatus",
                .origin_curve = &infra_orig,
                .insert_curve = &infra_ins,
                .mid_bias = Vec3.init(side * 0.004 * k, 0.0, -0.0085 * k),
                .outward_hint = Vec3.init(side * 0.30, 0.04, -0.95),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 2.0,
                .thickness_out = 0.0150,
                .thickness_in = 0.0042,
                .edge_thick = 0.0015,
                .t_mtj0 = 0.045,
                .t_mtj1 = 0.77,
                .mtj_feather = 0.12,
                .peak_v = 0.44,
                .fascicle_grooves = 5,
                .nu = 20,
                .nv = 18,
                .color_tone = 0.50,
                .epimysium = 0.24,
                .shader_pennation = 0.66, // bipennate chevron fan matching `ref_04`!
                .bio = .{
                    .pcsa_gain = 1.12,
                    .sex_gain = 0.16,
                    .concave_factor = 0.18,
                    .anime_soften = 0.16,
                },
            });
        }

        // 3c. Teres Minor (snug cylindrical partner directly below Infraspinatus, `ref_04`)
        {
            const tmin_orig = lerpV(anc.scapula_lateral[si][1], anc.scapula_lateral[si][2], 0.44);
            const tmin_ins = anc.hum_greater_tub[si].add(hum_down.mul(0.011 * k)).add(Vec3.init(0, 0, -0.004 * k));
            const tmin_wp = [_]Vec3{
                lerpV(tmin_orig, tmin_ins, 0.48).add(Vec3.init(side * 0.009 * k, -0.001 * k, -0.010 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "teres_minor",
                .origin = tmin_orig,
                .insert = tmin_ins,
                .waypoints = &tmin_wp,
                .outward_hint = Vec3.init(side * 0.44, -0.06, -0.89),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 2.2,
                .tendon_r0 = 0.0072,
                .tendon_r1 = 0.0062,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0118,
                .belly_h_out = 0.0114,
                .belly_h_in = 0.0052,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.78,
                .peak_t = 0.46,
                .pennation = .fusiform,
                .flatten_left = 0.14,
                .flatten_right = 0.14,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.42,
                .epimysium = 0.15,
                .bio = .{ .pcsa_gain = 0.96, .sex_gain = 0.16, .anime_soften = 0.16 },
            });
        }

        // 3d. Teres Major (proud sculpted warm-crimson pillow framing lower scapular triangle above Lat border!)
        {
            const tmaj_orig = lerpV(anc.scapula_inf[si], anc.scapula_lateral[si][2], 0.28)
                .add(Vec3.init(side * 0.003 * k, 0.005 * k, -0.004 * k));
            const tmaj_ins = anc.bicipital_groove[si]
                .add(hum_med.mul(0.006 * k))
                .add(hum_down.mul(0.005 * k));
            const ax_fold = lerpV(anc.scapula_lateral[si][2], anc.hum_shaft[si][0], 0.46)
                .add(Vec3.init(side * 0.015 * k, -0.002 * k, -0.022 * k));
            const ax_entry = anc.hum_shaft[si][0]
                .add(hum_med.mul(0.014 * k))
                .add(hum_down.mul(0.005 * k))
                .add(Vec3.init(0, 0, -0.013 * k));
            const tmaj_wp = [_]Vec3{ ax_fold, ax_entry };
            try mb.addSculptedMuscle(.{
                .name = "teres_major",
                .origin = tmaj_orig,
                .insert = tmaj_ins,
                .waypoints = &tmaj_wp,
                .outward_hint = Vec3.init(side * 0.56, -0.08, -0.82),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 2.8,
                .tendon_r0 = 0.0120,
                .tendon_r1 = 0.0086,
                .tendon_flat0 = 0.54,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0212,
                .belly_h_out = 0.0178,
                .belly_h_in = 0.0076,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.80,
                .mtj_feather = 0.11,
                .peak_t = 0.42,
                .pennation = .fusiform,
                .lobe_grooves = 1,
                .n_stations = 22,
                .n_radial = 16,
                .color_tone = 0.66,
                .epimysium = 0.10,
                .bio = .{
                    .pcsa_gain = 1.24,
                    .sex_gain = 0.18,
                    .concave_factor = 0.10,
                    .anime_soften = 0.16,
                },
            });
        }
    }

    // Snapshot true deep posterior musculature (Erectors + Rhomboids + Rotator Cuff) into fast BVH (~1ms)!
    var deep_surf = try mb.captureLayerSurface();
    defer deep_surf.deinit();

    // =========================================================================
    // PASS 2 (MID LAYER — DRAPED OVER `deep_surf`):
    //   Thin Sacral Fascia Backing + ONE Continuous Sweeping Latissimus Dorsi & Thoracolumbar Fascia Fan!
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const arm_mask = ba.armMask(side);
        const arm_part = ba.armPart(side);
        const torso_arm_mask = torso_mask | arm_mask;
        const hum_down = safeNorm(anc.hum_shaft[si][1].sub(anc.hum_shaft[si][0]), Vec3.init(0, -1, 0));
        const bg = anc.bicipital_groove[si];

        // 4a. Delicate Lower Sacral Aponeurosis Backing (strictly seals the sacral triangle L5..S4 -> PSIS/sacrum_lat
        //     between left & right Gluteus Maximus origins without ever competing with Latissimus above!)
        {
            const out_sac = safeNorm(Vec3.init(side * 0.22, -0.04, -0.97), Vec3.init(0, 0, -1));
            const sac_orig = [_]Vec3{
                anc.spinous[23], // L5
                anc.sacrum_crest[0],
                anc.sacrum_crest[1],
                anc.sacrum_crest[2],
                anc.sacrum_crest[3],
            };
            const sac_ins = [_]Vec3{
                anc.iliac_crest[si][7],
                anc.psis[si],
                anc.sacrum_lat[si][1],
                anc.sacrum_lat[si][2],
                anc.sacrum_lat[si][3],
            };
            try mb.addAponeurosisSheet(.{
                .name = "thoracolumbar_sacral_fascia",
                .origin_curve = &sac_orig,
                .insert_curve = &sac_ins,
                .mid_bias = Vec3.init(0.0, 0.0, -0.004 * k),
                .outward_hint = out_sac,
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 2.0,
                .thickness = 0.0020,
                .nu = 10,
                .nv = 10,
                .drape_surface = &deep_surf,
                .drape_clearance_mm = 0.75,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
            });
        }

        // 4b. ONE Unified Continuous Latissimus Dorsi + Thoracolumbar Fascia Fan (`ref_01` & `ref_05`!)
        //     Spans smoothly T6..L5..PSIS..Iliac Crest[3] -> Bicipital Groove with ZERO separate flank seam,
        //     draped directly onto the true lumbar erector surface via `deep_surf`!
        {
            const lat_orig_raw = [_]Vec3{
                anc.spinous[12], // T6 (aligns horizontally w/ inferior scapular angle, exposing Triangle of Auscultation!)
                anc.spinous[14], // T8
                anc.spinous[16], // T10
                anc.spinous[18], // T12 (upper emergence of pearlescent Thoracolumbar Fascia diamond!)
                anc.spinous[20], // L2
                anc.spinous[22], // L4
                anc.spinous[23], // L5
                anc.psis[si], // bends seamlessly onto posterior iliac crest!
                anc.iliac_crest[si][7],
                anc.iliac_crest[si][6],
                anc.iliac_crest[si][5],
                anc.iliac_crest[si][4],
                anc.iliac_crest[si][3], // lateral flank wing!
            };
            const lat_ins_raw = [_]Vec3{
                bg.sub(hum_down.mul(0.011 * k)),
                bg.sub(hum_down.mul(0.004 * k)),
                bg.add(hum_down.mul(0.003 * k)),
                bg.add(hum_down.mul(0.009 * k)),
                bg.add(hum_down.mul(0.015 * k)),
            };

            const M: usize = 15;
            var orig_eq: [M]Vec3 = undefined;
            var ins_eq: [M]Vec3 = undefined;
            ms.resampleCurve(&lat_orig_raw, &orig_eq);
            ms.resampleCurve(&lat_ins_raw, &ins_eq);

            // Smooth anatomical mid-path hugging inferior scapular angle -> lumbar erector ridge -> lateral rib flank!
            const rib_guide_raw = [_]Vec3{
                anc.scapula_inf[si].add(Vec3.init(side * 0.012 * k, -0.004 * k, -0.012 * k)),
                lerpV(anc.rib_post_angle[si][6], anc.rib_lat[si][5], 0.54).add(Vec3.init(side * 0.010 * k, -0.002 * k, -0.014 * k)),
                lerpV(anc.rib_post_angle[si][8], anc.rib_lat[si][7], 0.60).add(Vec3.init(side * 0.012 * k, -0.001 * k, -0.015 * k)),
                lerpV(anc.rib_post_angle[si][10], anc.rib_10_12_tip[si][0], 0.62).add(Vec3.init(side * 0.013 * k, 0.001 * k, -0.014 * k)),
                anc.rib_10_12_tip[si][0].add(Vec3.init(side * 0.012 * k, 0.010 * k, -0.013 * k)),
                anc.rib_10_12_tip[si][0].add(Vec3.init(side * 0.014 * k, -0.002 * k, -0.010 * k)),
                anc.rib_lat[si][7].add(Vec3.init(side * 0.014 * k, -0.012 * k, -0.007 * k)),
                anc.rib_lat[si][6].add(Vec3.init(side * 0.015 * k, -0.011 * k, -0.003 * k)),
                anc.rib_lat[si][5].add(Vec3.init(side * 0.014 * k, -0.012 * k, 0.004 * k)),
            };
            var guide_eq: [M]Vec3 = undefined;
            ms.resampleCurve(&rib_guide_raw, &guide_eq);

            var lat_mid: [M]Vec3 = undefined;
            for (0..M) |i| {
                const chord = lerpV(orig_eq[i], ins_eq[i], 0.50);
                lat_mid[i] = chord.add(guide_eq[i].sub(chord).mul(1.22));
            }

            // Custom `mtj0_u_curve` carves the authentic silky pearlescent Thoracolumbar Fascia diamond directly
            // into the continuous Latissimus mesh (T6 fleshy -> T12-L5 broad glistening fascia -> iliac crest fleshy)!
            const lat_mtj0_curve = [_]f32{
                0.08, // u=0.00 (T6, beneath Lower Trapezius border)
                0.11, // u=0.125 (T8, rich crimson over inferior scapula)
                0.22, // u=0.25 (T11, TLF diamond apex emerging!)
                0.42, // u=0.375 (L1-L2, full lumbar fascia!)
                0.49, // u=0.50 (L4-L5, widest pearlescent lumbar diamond!)
                0.35, // u=0.625 (PSIS -> posterior iliac crest)
                0.16, // u=0.75 (mid iliac crest -> fleshy lateral flank!)
                0.09, // u=0.875 (lateral iliac wing)
                0.07, // u=1.00 (anterior lateral flank edge)
            };
            const lat_thick_curve = [_]f32{
                1.05, // T6 upper lip
                1.18, // scapular/axillary muscular bulk!
                1.12,
                0.96, // sleeker across lumbar aponeurotic waist
                0.92,
                0.98,
                1.10, // sculpted lateral flank wing!
                1.06,
                0.86,
            };

            try mb.addMuscleSheet(.{
                .name = "latissimus_dorsi_main",
                .origin_curve = &orig_eq,
                .insert_curve = &ins_eq,
                .mid_curve = &lat_mid,
                .outward_hint = Vec3.init(side * 0.58, -0.04, -0.81).norm(),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 3.2,
                .thickness_out = 0.0142,
                .thickness_in = 0.0042,
                .edge_thick = 0.0015,
                .t_mtj0 = 0.16,
                .t_mtj1 = 0.85,
                .mtj_feather = 0.14, // silky fibrous fascia-to-belly transition matching `ref_05`!
                .mtj0_u_curve = &lat_mtj0_curve,
                .thick_u_curve = &lat_thick_curve,
                .peak_v = 0.56,
                .fascicle_grooves = 7,
                .nu = 30,
                .nv = 24,
                .color_tone = 0.44,
                .epimysium = 0.22,
                .shader_pennation = 0.33,
                .drape_surface = &deep_surf,
                .drape_clearance_mm = 1.15,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .bio = lat_bio,
            });
        }
    }

    // Snapshot Deep + Latissimus layer into fast BVH (~1ms) so Trapezius drapes 100% flush over ALL lower muscles!
    var mid_surf = try mb.captureLayerSurface();
    defer mid_surf.deinit();

    // =========================================================================
    // PASS 3 (SUPERFICIAL MANTLE — DRAPED OVER `mid_surf`):
    //   ONE Seamless Single-Mesh Kite Trapezius (`ref_01` & `ref_05` — ZERO Upper/Mid/Lower Seams!)
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const st_drop = 0.84 * sp.stylize_anime;
        const trap_st = 1.0 - 0.68 * sp.stylize_anime;
        const mid_st = 1.0 - 0.42 * sp.stylize_anime;

        // Monotonic 13-point medial origin: Superior Nuchal Line -> C2..C7 -> T1..T12!
        const trap_orig_raw = [_]Vec3{
            lerpV(anc.superior_nuchal_line[si][0], anc.spinous[4], st_drop),
            lerpV(anc.spinous[2], anc.spinous[5], st_drop * 0.88),
            lerpV(anc.spinous[4], anc.spinous[5], st_drop * 0.45),
            anc.spinous[5], // C6
            anc.spinous[6], // C7 (Speculum Rhomboideum upper diamond!)
            anc.spinous[7], // T1 (diamond center!)
            anc.spinous[8], // T2
            anc.spinous[10], // T4
            anc.spinous[12], // T6
            anc.spinous[14], // T8
            anc.spinous[16], // T10
            anc.spinous[17], // T11
            anc.spinous[18], // T12 (crisp lower kite tip!)
        };
        // Monotonic 13-point lateral insertion: Clavicle[4..6] -> Acromion -> Superior Lip of Scapular Spine[3..0]
        // -> Smoothly distributed along the medial 1/3 scapular spine tubercle (ZERO zero-length point collapse!)
        const sp_root = anc.scapula_spine[si][0];
        const sp_m1 = anc.scapula_spine[si][1];
        const sp_m2 = anc.scapula_spine[si][2];
        const sp_m3 = anc.scapula_spine[si][3];
        const trap_ins_raw = [_]Vec3{
            anc.clavicle_curve[si][4].add(Vec3.init(0, 0.0014 * k, -0.0044 * k)),
            anc.clavicle_curve[si][5].add(Vec3.init(0, 0.0018 * k, -0.0038 * k)),
            anc.clavicle_curve[si][6].add(Vec3.init(0, 0.0024 * k, -0.0028 * k)),
            anc.acromion[si].add(Vec3.init(0, 0.0032 * k, -0.0020 * k)),
            sp_m3.add(Vec3.init(0, 0.0042 * k, -0.0012 * k)),
            lerpV(sp_m3, sp_m2, 0.55).add(Vec3.init(0, 0.0044 * k, -0.0012 * k)),
            sp_m2.add(Vec3.init(0, 0.0044 * k, -0.0012 * k)),
            lerpV(sp_m2, sp_m1, 0.55).add(Vec3.init(0, 0.0040 * k, -0.0012 * k)),
            sp_m1.add(Vec3.init(0, 0.0034 * k, -0.0014 * k)),
            lerpV(sp_m1, sp_root, 0.35).add(Vec3.init(0, 0.0022 * k, -0.0018 * k)),
            lerpV(sp_m1, sp_root, 0.65).add(Vec3.init(0, 0.0008 * k, -0.0020 * k)),
            lerpV(sp_m1, sp_root, 0.88).add(Vec3.init(0, -0.0008 * k, -0.0022 * k)),
            sp_root.add(Vec3.init(-side * 0.002 * k, -0.0022 * k, -0.0024 * k)),
        };

        const MT: usize = 15;
        var t_orig: [MT]Vec3 = undefined;
        var t_ins: [MT]Vec3 = undefined;
        ms.resampleCurve(&trap_orig_raw, &t_orig);
        ms.resampleCurve(&trap_ins_raw, &t_ins);

        var t_mid: [MT]Vec3 = undefined;
        const bez_gain: f32 = 1.06 + 0.78 * sp.stylize_anime;
        for (0..MT) |i| {
            const uf = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(MT - 1));
            const chord = lerpV(t_orig[i], t_ins[i], 0.50);
            // Smooth concave collar guide for Upper section (`uf < 0.30`) blending seamlessly into dorsal mantle!
            const upper_w = 1.0 - ms.smoothstep(0.0, 0.30, uf);
            const dorsal_guide = chord.add(Vec3.init(
                side * 0.004 * k * ms.smoothstep(0.50, 1.0, uf),
                0.0035 * k * (1.0 - uf) * mid_st,
                -(0.0155 * k * mid_st + 0.007 * k * @sin(uf * std.math.pi)),
            ));
            const collar_corner = Vec3.init(
                side * (sp.neck_rx * (0.84 + 0.13 * sp.sex) + 0.018 * (uf / 0.30) * k),
                sp.y_clavicle + (0.0040 + 0.018 * (1.0 - sp.stylize_anime) * (0.58 + 0.42 * sp.sex)) * k,
                lerpV(t_orig[i], t_ins[i], 0.40).z - 0.0080 * k * (0.55 + 0.45 * trap_st),
            );
            const guide_pt = lerpV(dorsal_guide, collar_corner, upper_w * upper_w);
            const gain = ms.lerp(1.16, bez_gain, upper_w);
            t_mid[i] = chord.add(guide_pt.sub(chord).mul(gain));
        }

        // Exact `mtj0_u_curve`: razor-thin cervical midline -> refined spotless C7-T1 Speculum Rhomboideum diamond
        // -> delicate thoracic midline -> crisp pearlescent T12 kite tip!
        const trap_mtj0_curve = [_]f32{
            0.04, // u=0.00 (nuchal)
            0.05, // u=0.125 (C4)
            0.09, // u=0.25 (C6)
            0.22, // u=0.375 (C7-T1 Speculum Rhomboideum diamond peak!)
            0.17, // u=0.50 (T2-T3 lower diamond taper)
            0.07, // u=0.625 (T5-T6 crisp midline)
            0.06, // u=0.75 (T8)
            0.08, // u=0.875 (T10)
            0.16, // u=1.00 (T12 kite tip)
        };
        // Exact `mtj1_u_curve`: clean clavicular/acromial edge -> iconic triangular medial scapular spine aponeurosis!
        const trap_mtj1_curve = [_]f32{
            0.89, // u=0.00 (clavicle)
            0.89, // u=0.125
            0.88, // u=0.25 (acromion)
            0.87, // u=0.375 (outer scapular spine)
            0.85, // u=0.50 (mid spine)
            0.78, // u=0.625 (spine root upper)
            0.72, // u=0.75 (triangular medial spine aponeurosis!)
            0.70, // u=0.875 (lower ascending tendon apex!)
            0.75, // u=1.00 (T12 border)
        };
        const up_th = 0.46 + 0.54 * trap_st;
        const trap_thick_curve = [_]f32{
            0.52 * up_th, // delicate upper neck attachment
            0.74 * up_th, // sculpted collar slope
            0.96 * (0.65 + 0.35 * trap_st),
            1.14, // proud mid-upper trap hood!
            1.10,
            0.98,
            0.88, // sleek lower kite wing
            0.76,
            0.54, // crisp tapered T12 apex
        };

        try mb.addMuscleSheet(.{
            .name = "trapezius",
            .origin_curve = &t_orig,
            .insert_curve = &t_ins,
            .mid_curve = &t_mid,
            .outward_hint = Vec3.init(side * 0.22, 0.16, -0.96).norm(),
            .origin_part = axis_mask,
            .insert_part = torso_mask,
            .wrap_part = axis_mask,
            .part0 = .torso,
            .part1 = .head_neck,
            .snap_origin = true,
            .snap_insert = true,
            .wrap_bone = true,
            .origin_outward_mm = 0.25,
            .insert_outward_mm = 0.25,
            .bone_clearance_mm = 6.2 * (1.0 - 0.68 * sp.stylize_anime),
            .thickness_out = 0.0114,
            .thickness_in = 0.0032,
            .edge_thick = 0.0014,
            .t_mtj0 = 0.07,
            .t_mtj1 = 0.86,
            .mtj_feather = 0.085,
            .mtj0_u_curve = &trap_mtj0_curve,
            .mtj1_u_curve = &trap_mtj1_curve,
            .thick_u_curve = &trap_thick_curve,
            .peak_v = 0.50,
            .fascicle_grooves = 8,
            .nu = 32,
            .nv = 22,
            .color_tone = 0.60,
            .epimysium = 0.16,
            .shader_pennation = 0.33,
            .drape_surface = &mid_surf,
            .drape_clearance_mm = 1.90,
            .pin_drape_v0 = true,
            .pin_drape_v1 = true,
            .bio = trap_bio,
        });
    }
}
