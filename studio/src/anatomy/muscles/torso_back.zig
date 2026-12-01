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
        .pcsa_gain = 0.94,
        .sex_gain = 0.18,
        .concave_factor = 0.10,
        .anime_soften = 0.16,
    };
    const rhomb_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 0.86,
        .sex_gain = 0.14,
        .concave_factor = 0.10,
        .anime_soften = 0.16,
    };
    const lat_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.20,
        .sex_gain = 0.18,
        .concave_factor = 0.22,
        .anime_soften = 0.16,
    };
    const trap_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.12,
        .sex_gain = 0.18,
        .concave_factor = 0.14,
        .anime_soften = 0.22,
    };

    // =========================================================================
    // PASS 1 (DEEP LAYER): LIGAMENTUM NUCHAE / SUPRASPINOUS RAPHE, ERECTORS, RHOMBOIDS & ROTATOR CUFF
    // =========================================================================
    {
        // Continuous slender median fibrous raphe (Ligamentum Nuchae -> Supraspinous Ligament C7..S2)
        // recessed cleanly inside the spinal furrow so clay shading reads as an authentic concave median sulcus!
        const nuch_orig = [_]Vec3{
            anc.inion.add(Vec3.init(0.0016 * k, 0.0, 0.0)),
            anc.spinous[2].add(Vec3.init(0.0016 * k, 0.0, -0.0006 * k)),
            anc.spinous[5].add(Vec3.init(0.0018 * k, 0.0, -0.0005 * k)),
            anc.spinous[6].add(Vec3.init(0.0018 * k, 0.0, -0.0005 * k)), // C7
            anc.spinous[8].add(Vec3.init(0.0016 * k, 0.0, -0.0005 * k)), // T2
            anc.spinous[11].add(Vec3.init(0.0015 * k, 0.0, -0.0005 * k)), // T5
            anc.spinous[14].add(Vec3.init(0.0015 * k, 0.0, -0.0005 * k)), // T8
            anc.spinous[17].add(Vec3.init(0.0015 * k, 0.0, -0.0005 * k)), // T11
            anc.spinous[20].add(Vec3.init(0.0015 * k, 0.0, -0.0004 * k)), // L2
            anc.spinous[23].add(Vec3.init(0.0015 * k, 0.0, -0.0004 * k)), // L5
            anc.sacrum_crest[1].add(Vec3.init(0.0015 * k, 0.0, -0.0004 * k)), // S2
        };
        const nuch_ins = [_]Vec3{
            anc.inion.add(Vec3.init(-0.0016 * k, 0.0, 0.0)),
            anc.spinous[2].add(Vec3.init(-0.0016 * k, 0.0, -0.0006 * k)),
            anc.spinous[5].add(Vec3.init(-0.0018 * k, 0.0, -0.0005 * k)),
            anc.spinous[6].add(Vec3.init(-0.0018 * k, 0.0, -0.0005 * k)),
            anc.spinous[8].add(Vec3.init(-0.0016 * k, 0.0, -0.0005 * k)),
            anc.spinous[11].add(Vec3.init(-0.0015 * k, 0.0, -0.0005 * k)),
            anc.spinous[14].add(Vec3.init(-0.0015 * k, 0.0, -0.0005 * k)),
            anc.spinous[17].add(Vec3.init(-0.0015 * k, 0.0, -0.0005 * k)),
            anc.spinous[20].add(Vec3.init(-0.0015 * k, 0.0, -0.0004 * k)),
            anc.spinous[23].add(Vec3.init(-0.0015 * k, 0.0, -0.0004 * k)),
            anc.sacrum_crest[1].add(Vec3.init(-0.0015 * k, 0.0, -0.0004 * k)),
        };
        try mb.addAponeurosisSheet(.{
            .name = "ligamentum_nuchae",
            .origin_curve = &nuch_orig,
            .insert_curve = &nuch_ins,
            .outward_hint = Vec3.init(0.0, 0.02, -1.0),
            .origin_part = axis_mask,
            .insert_part = axis_mask,
            .wrap_part = axis_mask,
            .part0 = .head_neck,
            .part1 = .torso,
            .snap_origin = true,
            .snap_insert = true,
            .wrap_bone = true,
            .origin_outward_mm = 0.21,
            .insert_outward_mm = 0.21,
            .bone_clearance_mm = 1.2,
            .thickness = 0.0016,
            .nu = 26,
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

        // 1a. Longissimus Thoracis & Lumborum (bold cylindrical paravertebral pillar carving deep lumbar spinal furrow!)
        {
            const orig_raw = lerpV(anc.sacrum_crest[2], anc.sacrum_lat[si][2], 0.56);
            const ins_raw = anc.transverse[si][8]; // T2
            const wp = [_]Vec3{
                lerpV(anc.sacrum_crest[0], anc.psis[si], 0.46).add(Vec3.init(0, 0, -0.0070 * k)),
                anc.transverse[si][22].add(Vec3.init(-side * 0.0025 * k, 0, -0.0115 * k)), // L4 bold lumbar cylinder
                anc.transverse[si][20].add(Vec3.init(-side * 0.0025 * k, 0, -0.0128 * k)), // L2 peak lumbar pillar
                anc.transverse[si][17].add(Vec3.init(-side * 0.0015 * k, 0, -0.0075 * k)), // T11 thoracolumbar swell
                anc.transverse[si][14].add(Vec3.init(0, 0, -0.0020 * k)), // T8
                anc.transverse[si][11].add(Vec3.init(0, 0, 0.0020 * k)), // T5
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
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0165,
                .tendon_r1 = 0.0048,
                .tendon_flat0 = 0.45,
                .tendon_flat1 = 0.46,
                .belly_w = 0.0238,
                .belly_h_out = 0.0180,
                .belly_h_in = 0.0062,
                .t_mtj0 = 0.24,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.12,
                .mtj_v_skew = 0.03,
                .peak_t = 0.26,
                .pennation = .multipennate,
                .lobe_grooves = 1,
                .n_stations = 30,
                .n_radial = 16,
                .color_tone = 0.22,
                .epimysium = 0.20,
                .bio = erector_bio,
            });
        }

        // 1b. Iliocostalis Lumborum & Thoracis (lateral cylindrical companion supporting wide lumbar TLF fullness!)
        {
            const orig_raw = lerpV(anc.psis[si], anc.iliac_crest[si][6], 0.48);
            const ins_raw = anc.rib_post_angle[si][2];
            const wp = [_]Vec3{
                anc.transverse[si][22].add(Vec3.init(side * 0.010 * k, 0, -0.0085 * k)),
                anc.transverse[si][20].add(Vec3.init(side * 0.011 * k, 0, -0.0090 * k)),
                anc.rib_post_angle[si][11].add(Vec3.init(-side * 0.002 * k, 0, -0.0032 * k)),
                anc.rib_post_angle[si][8].add(Vec3.init(-side * 0.003 * k, 0, 0.0020 * k)),
                anc.rib_post_angle[si][5].add(Vec3.init(-side * 0.003 * k, 0, 0.0045 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "erector_iliocostalis",
                .origin = orig_raw,
                .insert = ins_raw,
                .waypoints = &wp,
                .outward_hint = Vec3.init(side * 0.26, 0.0, -0.965),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0140,
                .tendon_r1 = 0.0044,
                .tendon_flat0 = 0.42,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0190,
                .belly_h_out = 0.0124,
                .belly_h_in = 0.0048,
                .t_mtj0 = 0.30,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.11,
                .peak_t = 0.24,
                .pennation = .unipennate,
                .n_stations = 28,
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
                lerpV(anc.spinous[18], anc.transverse[si][18], 0.44).add(Vec3.init(0, 0, 0.003 * k)),
                lerpV(anc.spinous[15], anc.transverse[si][15], 0.44).add(Vec3.init(0, 0, 0.003 * k)),
                lerpV(anc.spinous[12], anc.transverse[si][12], 0.44).add(Vec3.init(0, 0, 0.003 * k)),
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
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0052,
                .tendon_r1 = 0.0042,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0096,
                .belly_h_out = 0.0062,
                .belly_h_in = 0.0038,
                .t_mtj0 = 0.20,
                .t_mtj1 = 0.86,
                .peak_t = 0.46,
                .n_stations = 20,
                .n_radial = 12,
                .color_tone = 0.20,
                .epimysium = 0.16,
                .bio = .{ .pcsa_gain = 0.72, .sex_gain = 0.12, .anime_soften = 0.18 },
            });
        }

        // 2a. Rhomboid Minor (deep under C7-T1 Speculum Rhomboideum, tucked snugly beneath trapezius aponeurosis)
        {
            const rmin_orig = [_]Vec3{
                anc.spinous[6].add(Vec3.init(side * 0.006 * k, 0, 0.008 * k)),
                anc.spinous[7].add(Vec3.init(side * 0.006 * k, 0, 0.008 * k)),
            };
            const rmin_ins = [_]Vec3{
                lerpV(anc.scapula_medial[si][0], anc.scapula_medial[si][1], 0.55),
                anc.scapula_medial[si][1],
            };
            try mb.addMuscleSheet(.{
                .name = "rhomboid_minor",
                .origin_curve = &rmin_orig,
                .insert_curve = &rmin_ins,
                .mid_bias = Vec3.init(0.0, 0.0, 0.005 * k),
                .outward_hint = Vec3.init(side * 0.12, 0.05, -0.99),
                .origin_part = axis_mask,
                .insert_part = torso_mask,
                .wrap_part = axis_mask,
                .part0 = .torso,
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 0.7,
                .thickness_out = 0.0030,
                .thickness_in = 0.0016,
                .edge_thick = 0.0008,
                .t_mtj0 = 0.34,
                .t_mtj1 = 0.92,
                .mtj_feather = 0.06,
                .peak_v = 0.60,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 10,
                .color_tone = 0.28,
                .epimysium = 0.16,
                .bio = rhomb_bio,
            });
        }

        // 2b. Rhomboid Major (deep rich crimson floor of Triangle of Auscultation — zero pale flash along medial rim!)
        {
            const rmaj_orig = [_]Vec3{
                anc.spinous[8].add(Vec3.init(side * 0.004 * k, 0, 0.005 * k)),
                anc.spinous[9].add(Vec3.init(side * 0.004 * k, 0, 0.005 * k)),
                anc.spinous[10].add(Vec3.init(side * 0.004 * k, 0, 0.005 * k)),
                anc.spinous[11].add(Vec3.init(side * 0.004 * k, 0, 0.005 * k)),
            };
            // Follow L1 sculpted medial scapular border bow (`v_med_bow`) cleanly into the inferior angle
            const rmaj_ins = [_]Vec3{
                anc.scapula_medial[si][1].add(Vec3.init(-side * 0.002 * k, 0.0, 0.0)),
                anc.scapula_medial[si][2].add(Vec3.init(-side * 0.0055 * k, 0.0, -0.002 * k)),
                anc.scapula_medial[si][3].add(Vec3.init(-side * 0.0045 * k, 0.0, -0.002 * k)),
                anc.scapula_medial[si][4].add(Vec3.init(-side * 0.0015 * k, 0.003 * k, -0.001 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "rhomboid_major",
                .origin_curve = &rmaj_orig,
                .insert_curve = &rmaj_ins,
                .mid_bias = Vec3.init(0.0, 0.0, -0.0018 * k),
                .outward_hint = Vec3.init(side * 0.14, 0.0, -0.99),
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 1.8,
                .thickness_out = 0.0066,
                .thickness_in = 0.0024,
                .edge_thick = 0.0012,
                .t_mtj0 = 0.14,
                .t_mtj1 = 0.96,
                .mtj_feather = 0.05,
                .peak_v = 0.54,
                .fascicle_grooves = 3,
                .nu = 14,
                .nv = 14,
                .color_tone = 0.34,
                .epimysium = 0.14,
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
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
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

        // 3a. Supraspinatus (snugly fills sculpted supraspinous fossa directly above scapular spine -> superior greater tubercle!)
        {
            const sup_st = 1.0 - 0.56 * sp.stylize_anime;
            const sup_orig = lerpV(anc.scapula_medial[si][0], anc.scapula_medial[si][1], 0.48)
                .add(Vec3.init(side * 0.003 * k, 0.001 * k, -0.001 * k));
            const sup_ins = anc.hum_greater_tub[si].add(Vec3.init(0, 0.0075 * k * sup_st, 0.0015 * k));
            const sup_wp = [_]Vec3{
                lerpV(anc.scapula_medial[si][0], anc.scapula_spine[si][2], 0.46).add(Vec3.init(0, 0.0065 * k * sup_st, -0.003 * k)),
                lerpV(anc.scapula_spine[si][1], anc.scapula_spine[si][2], 0.78).add(Vec3.init(side * 0.004 * k, 0.0055 * k * sup_st, 0.008 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "supraspinatus",
                .origin = sup_orig,
                .insert = sup_ins,
                .waypoints = &sup_wp,
                .outward_hint = Vec3.init(side * 0.08, 0.80, -0.59),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 1.8 * (0.60 + 0.40 * sup_st),
                .tendon_r0 = 0.0092,
                .tendon_r1 = 0.0068,
                .tendon_flat0 = 0.48,
                .tendon_flat1 = 0.46,
                .belly_w = 0.0132 * (0.65 + 0.35 * sup_st),
                .belly_h_out = 0.0096 * (0.45 + 0.55 * sup_st),
                .belly_h_in = 0.0048,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.72,
                .peak_t = 0.36,
                .pennation = .bipennate,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.38,
                .epimysium = 0.20,
                .bio = .{ .pcsa_gain = 0.80, .sex_gain = 0.14, .anime_soften = 0.16 },
            });
        }

        // 3b. Infraspinatus (`scapula_rotator_cuff_closeup.jpg` match: lush bipennate fan filling 100% of the sculpted
        //     infraspinous fossa from crisp lower lip of scapular spine along the bowed medial rim right down to teres major!)
        {
            const infra_orig = [_]Vec3{
                lerpV(anc.scapula_spine[si][1], anc.scapula_spine[si][2], 0.94).add(Vec3.init(0, -0.0052 * k, 0.0010 * k)),
                lerpV(anc.scapula_spine[si][1], anc.scapula_spine[si][2], 0.44).add(Vec3.init(0, -0.0048 * k, 0.0005 * k)),
                anc.scapula_spine[si][1].add(Vec3.init(0, -0.0048 * k, 0.0)),
                lerpV(anc.scapula_spine[si][0], anc.scapula_spine[si][1], 0.44).add(Vec3.init(0, -0.0042 * k, -0.0005 * k)),
                // Hug the medial spine root & curved L1 medial border bow (`v_med_bow`) with zero bone poke-through!
                anc.scapula_medial[si][1].add(Vec3.init(-side * 0.0022 * k, -0.0024 * k, -0.0022 * k)),
                anc.scapula_medial[si][2].add(Vec3.init(-side * 0.0056 * k, 0.0, -0.0032 * k)),
                anc.scapula_medial[si][3].add(Vec3.init(-side * 0.0046 * k, 0.0, -0.0030 * k)),
                lerpV(anc.scapula_medial[si][3], anc.scapula_medial[si][4], 0.90).add(Vec3.init(-side * 0.0012 * k, 0.0020 * k, -0.0026 * k)),
            };
            const gt_post = anc.hum_greater_tub[si].add(Vec3.init(0, 0.0, -0.0042 * k));
            const infra_ins = [_]Vec3{
                gt_post.add(Vec3.init(0, 0.0072 * k, 0.0)),
                gt_post.add(Vec3.init(0, 0.0032 * k, -0.001 * k)),
                gt_post.add(Vec3.init(0, -0.0008 * k, -0.0018 * k)),
                gt_post.add(Vec3.init(0, -0.0046 * k, -0.0020 * k)),
                gt_post.add(Vec3.init(0, -0.0080 * k, -0.0020 * k)),
            };
            // Crisp crimson right up to the medial periosteal lip (only a hairline white margin -> no pale patch in triangle!)
            const infra_mtj0_curve = [_]f32{ 0.025, 0.025, 0.030, 0.035, 0.038, 0.038, 0.032, 0.028 };
            const infra_thick_curve = [_]f32{ 0.86, 1.04, 1.12, 1.15, 1.14, 1.06, 0.96, 0.80 };
            try mb.addMuscleSheet(.{
                .name = "infraspinatus",
                .origin_curve = &infra_orig,
                .insert_curve = &infra_ins,
                .mid_bias = Vec3.init(side * 0.002 * k, 0.0, -0.0102 * k),
                .outward_hint = Vec3.init(side * 0.25, 0.02, -0.968),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 2.8,
                .thickness_out = 0.0158,
                .thickness_in = 0.0052,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.032,
                .t_mtj1 = 0.78,
                .mtj_feather = 0.065,
                .mtj0_u_curve = &infra_mtj0_curve,
                .thick_u_curve = &infra_thick_curve,
                .peak_v = 0.42,
                .fascicle_grooves = 5,
                .nu = 24,
                .nv = 20,
                .color_tone = 0.48,
                .epimysium = 0.18,
                .shader_pennation = 0.66, // bipennate chevron fan matching closeup ref!
                .bio = .{
                    .pcsa_gain = 1.06,
                    .sex_gain = 0.12,
                    .concave_factor = 0.12,
                    .anime_soften = 0.14,
                },
            });
        }

        // 3c. Teres Minor (sleek cylindrical partner tucked flush between Infraspinatus & Teres Major!)
        {
            const tmin_orig = lerpV(anc.scapula_lateral[si][1], anc.scapula_lateral[si][2], 0.36)
                .add(Vec3.init(-side * 0.002 * k, 0.002 * k, -0.0025 * k));
            const tmin_ins = anc.hum_greater_tub[si].add(hum_down.mul(0.011 * k)).add(Vec3.init(0, 0, -0.004 * k));
            const tmin_wp = [_]Vec3{
                lerpV(tmin_orig, tmin_ins, 0.48).add(Vec3.init(side * 0.006 * k, 0.0, -0.0075 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "teres_minor",
                .origin = tmin_orig,
                .insert = tmin_ins,
                .waypoints = &tmin_wp,
                .outward_hint = Vec3.init(side * 0.42, -0.04, -0.905),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 2.4,
                .tendon_r0 = 0.0072,
                .tendon_r1 = 0.0060,
                .tendon_flat0 = 0.54,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0112,
                .belly_h_out = 0.0102,
                .belly_h_in = 0.0052,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.78,
                .mtj_feather = 0.08,
                .peak_t = 0.44,
                .pennation = .fusiform,
                .flatten_left = 0.24,
                .flatten_right = 0.24,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.42,
                .epimysium = 0.14,
                .bio = .{ .pcsa_gain = 0.92, .sex_gain = 0.14, .anime_soften = 0.16 },
            });
        }

        // 3d. Teres Major (smooth oval posterior axillary fold cushion seated snugly over inferior scapular angle —
        //     flows seamlessly into the superior Latissimus Dorsi border with ZERO harsh posterior shelf!)
        {
            const tmaj_orig = lerpV(anc.scapula_inf[si], anc.scapula_lateral[si][2], 0.22)
                .add(Vec3.init(-side * 0.001 * k, 0.0065 * k, -0.003 * k));
            const tmaj_ins = anc.bicipital_groove[si]
                .add(hum_med.mul(0.006 * k))
                .add(hum_down.mul(0.006 * k));
            const ax_fold = lerpV(anc.scapula_lateral[si][2], anc.hum_shaft[si][0], 0.44)
                .add(Vec3.init(side * 0.012 * k, 0.0020 * k, -0.0102 * k));
            const ax_entry = anc.hum_shaft[si][0]
                .add(hum_med.mul(0.012 * k))
                .add(hum_down.mul(0.006 * k))
                .add(Vec3.init(0, 0, -0.0070 * k));
            const tmaj_wp = [_]Vec3{ ax_fold, ax_entry };
            try mb.addSculptedMuscle(.{
                .name = "teres_major",
                .origin = tmaj_orig,
                .insert = tmaj_ins,
                .waypoints = &tmaj_wp,
                .outward_hint = Vec3.init(side * 0.54, -0.06, -0.84),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 2.8,
                .tendon_r0 = 0.0116,
                .tendon_r1 = 0.0080,
                .tendon_flat0 = 0.48,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0182,
                .belly_h_out = 0.0128,
                .belly_h_in = 0.0068,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.80,
                .mtj_feather = 0.08,
                .peak_t = 0.38,
                .pennation = .fusiform,
                .flatten_left = 0.18,
                .flatten_right = 0.18,
                .lobe_grooves = 1,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.54,
                .epimysium = 0.14,
                .bio = .{
                    .pcsa_gain = 1.02,
                    .sex_gain = 0.14,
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
    //   Clean Sacral Triangle Fascia + ONE Unified Latissimus Dorsi & Pearlescent Thoracolumbar Fascia Fan!
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const arm_mask = ba.armMask(side);
        const arm_part = ba.armPart(side);
        const torso_arm_mask = torso_mask | arm_mask;
        const hum_down = safeNorm(anc.hum_shaft[si][1].sub(anc.hum_shaft[si][0]), Vec3.init(0, -1, 0));
        const bg = anc.bicipital_groove[si];

        // 4a. Clean Lower Sacral Fascia Seal (compact S1..S2.5 median crest -> PSIS/sacrum_lat, tucked seamlessly
        //     beneath the Latissimus TLF lower margin so zero double-layer seam or sharp tail appears!)
        {
            const out_sac = safeNorm(Vec3.init(side * 0.14, -0.02, -0.99), Vec3.init(0, 0, -1));
            const sac_orig = [_]Vec3{
                anc.sacrum_crest[0].add(Vec3.init(0, 0, -0.0010 * k)), // S1
                anc.sacrum_crest[1].add(Vec3.init(0, 0, -0.0010 * k)), // S2
                lerpV(anc.sacrum_crest[1], anc.sacrum_crest[2], 0.55).add(Vec3.init(0, 0, -0.0008 * k)), // S2-S3 compact base
            };
            const sac_ins = [_]Vec3{
                anc.psis[si],
                anc.sacrum_lat[si][1],
                lerpV(anc.sacrum_lat[si][1], anc.sacrum_lat[si][2], 0.55),
            };
            try mb.addAponeurosisSheet(.{
                .name = "thoracolumbar_sacral_fascia",
                .origin_curve = &sac_orig,
                .insert_curve = &sac_ins,
                .mid_bias = Vec3.init(0.0, 0.0, -0.0018 * k),
                .outward_hint = out_sac,
                .origin_part = torso_mask,
                .insert_part = torso_mask,
                .wrap_part = torso_mask,
                .part0 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 1.6,
                .thickness = 0.0016,
                .nu = 10,
                .nv = 10,
                .drape_surface = &deep_surf,
                .drape_clearance_mm = 0.45,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
            });
        }

        // 4b. ONE Unified Continuous Latissimus Dorsi + Pearlescent Thoracolumbar Fascia Fan (`ref_01`!)
        //     Spans smoothly T5/T6..L5..S1-S2 -> rounded sacral/PSIS curve -> S-curved Iliac Crest[7..4],
        //     sweeping high and flush across the inferior scapular angle to join Teres Major in the posterior axillary fold!
        {
            const lat_orig_raw = [_]Vec3{
                lerpV(anc.spinous[12], anc.spinous[11], 0.35).add(Vec3.init(0, 0, -0.0018 * k)), // T5/T6 high smooth lip
                anc.spinous[13].add(Vec3.init(0, 0, -0.0018 * k)), // T7
                anc.spinous[15].add(Vec3.init(0, 0, -0.0018 * k)), // T9
                anc.spinous[17].add(Vec3.init(0, 0, -0.0018 * k)), // T11 (TLF apex transition)
                anc.spinous[19].add(Vec3.init(0, 0, -0.0018 * k)), // L1
                anc.spinous[21].add(Vec3.init(0, 0, -0.0018 * k)), // L3
                anc.spinous[23].add(Vec3.init(0, 0, -0.0018 * k)), // L5
                anc.sacrum_crest[0].add(Vec3.init(0, 0, -0.0018 * k)), // S1
                lerpV(anc.sacrum_crest[1], anc.sacrum_lat[si][1], 0.56), // silky sacral-iliac curve (zero corner kink!)
                anc.psis[si], // PSIS (iliac_crest[8])
                anc.iliac_crest[si][7],
                anc.iliac_crest[si][6],
                anc.iliac_crest[si][5],
                anc.iliac_crest[si][4], // clean lateral iliac apex termination (zero frayed flank lip!)
            };
            const lat_ins_raw = [_]Vec3{
                bg.sub(hum_down.mul(0.008 * k)),
                bg.sub(hum_down.mul(0.002 * k)),
                bg.add(hum_down.mul(0.004 * k)),
                bg.add(hum_down.mul(0.010 * k)),
                bg.add(hum_down.mul(0.016 * k)),
            };

            const M: usize = 17;
            var orig_eq: [M]Vec3 = undefined;
            var ins_eq: [M]Vec3 = undefined;
            ms.resampleCurve(&lat_orig_raw, &orig_eq);
            ms.resampleCurve(&lat_ins_raw, &ins_eq);

            // Smooth anatomical mid-path: superior border wraps gracefully over inferior scapular angle
            // right alongside Teres Major into posterior axillary fold -> sweeps over lateral thoracic wall!
            const rib_guide_raw = [_]Vec3{
                lerpV(anc.scapula_inf[si], anc.hum_shaft[si][0], 0.30).add(Vec3.init(side * 0.010 * k, 0.005 * k, -0.0115 * k)),
                lerpV(anc.scapula_inf[si], anc.rib_lat[si][5], 0.44).add(Vec3.init(side * 0.012 * k, -0.002 * k, -0.0120 * k)),
                lerpV(anc.rib_post_angle[si][7], anc.rib_lat[si][6], 0.52).add(Vec3.init(side * 0.012 * k, -0.001 * k, -0.0125 * k)),
                lerpV(anc.rib_post_angle[si][9], anc.rib_lat[si][7], 0.56).add(Vec3.init(side * 0.012 * k, 0.0, -0.0120 * k)),
                lerpV(anc.rib_post_angle[si][11], anc.rib_10_12_tip[si][0], 0.58).add(Vec3.init(side * 0.012 * k, 0.002 * k, -0.0115 * k)),
                anc.rib_10_12_tip[si][0].add(Vec3.init(side * 0.011 * k, -0.004 * k, -0.0105 * k)),
                anc.rib_10_12_tip[si][0].add(Vec3.init(side * 0.014 * k, -0.011 * k, -0.0070 * k)),
                anc.rib_lat[si][7].add(Vec3.init(side * 0.014 * k, -0.012 * k, -0.0015 * k)),
                anc.rib_lat[si][6].add(Vec3.init(side * 0.013 * k, -0.010 * k, 0.0038 * k)),
            };
            var guide_eq: [M]Vec3 = undefined;
            ms.resampleCurve(&rib_guide_raw, &guide_eq);

            var lat_mid: [M]Vec3 = undefined;
            for (0..M) |i| {
                const uf = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(M - 1));
                const chord = lerpV(orig_eq[i], ins_eq[i], 0.50);
                const g_mul = ms.lerp(1.12, 1.07, ms.smoothstep(0.65, 1.0, uf));
                lat_mid[i] = chord.add(guide_eq[i].sub(chord).mul(g_mul));
            }

            // Sculpted `mtj0_u_curve` matching `back_trapezius_latissimus_realism.jpg`:
            // crisp inverted-V fascia apex emerging cleanly beneath T12 trapezius tip -> pearlescent lumbar shield
            // -> smooth sweeping oblique transition into lush crimson lateral flank wings above the iliac crest!
            const lat_mtj0_curve = [_]f32{
                0.04, // u=0.00 (T5/T6 superior lip hugging inferior scapular angle)
                0.045, // u=0.125 (T8 full crimson wing)
                0.09, // u=0.25 (T11 crisp inverted-V fascia apex tucked neatly beneath T12 trap!)
                0.24, // u=0.375 (T12-L1 broadening pearlescent lumbar aponeurosis)
                0.44, // u=0.50 (L3-L5 lush lumbar diamond over twin erector columns!)
                0.49, // u=0.625 (S1-PSIS smooth sacral-iliac fascia!)
                0.25, // u=0.75 (posterior iliac crest -> oblique sweep into rich crimson waist wing!)
                0.10, // u=0.875 (iliac flank wing)
                0.06, // u=1.00 (anterior free axillary flank margin)
            };
            const lat_thick_curve = [_]f32{
                1.10, // T5/T6 upper lip wrapping flush beneath teres major
                1.18, // full sweeping mid-latissimus bulk
                1.14,
                1.00, // smooth transition over lumbar erector columns
                0.92,
                0.94,
                1.12, // sculpted lateral flank wing
                1.08,
                0.86,
            };

            try mb.addMuscleSheet(.{
                .name = "latissimus_dorsi_main",
                .origin_curve = &orig_eq,
                .insert_curve = &ins_eq,
                .mid_curve = &lat_mid,
                .outward_hint = Vec3.init(side * 0.44, -0.02, -0.898).norm(),
                .origin_part = torso_mask,
                .insert_part = arm_mask,
                .wrap_part = torso_arm_mask,
                .part0 = .torso,
                .part1 = arm_part,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.21,
                .insert_outward_mm = 0.21,
                .bone_clearance_mm = 3.0,
                .thickness_out = 0.0138,
                .thickness_in = 0.0042,
                .edge_thick = 0.0019,
                .t_mtj0 = 0.16,
                .t_mtj1 = 0.85,
                .mtj_feather = 0.14, // silky fibrous fascia-to-belly transition matching ref 1!
                .mtj0_u_curve = &lat_mtj0_curve,
                .thick_u_curve = &lat_thick_curve,
                .peak_v = 0.56,
                .fascicle_grooves = 7,
                .nu = 32,
                .nv = 26,
                .color_tone = 0.44,
                .epimysium = 0.22,
                .shader_pennation = 0.33,
                .drape_surface = &deep_surf,
                .drape_clearance_mm = 1.45,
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
    //   ONE Seamless Strictly-Monotonic Kite Trapezius (`back_trapezius_latissimus_realism.jpg`!)
    //   Zero U-turn hairpins along the scapular spine -> silky sculpted mid-back clay planes,
    //   crisp proud scapular spine landmark, and taut diamond lower-kite silhouette!
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const st_drop = 0.84 * sp.stylize_anime;
        const trap_st = 1.0 - 0.68 * sp.stylize_anime;
        const mid_st = 1.0 - 0.42 * sp.stylize_anime;

        // Monotonic medial origin: medial 1/3 Superior Nuchal Line -> Inion -> C2..C7 -> T1..T12!
        const nuch_outer = lerpV(anc.superior_nuchal_line[si][0], anc.superior_nuchal_line[si][2], 0.32);
        const nuch_mid = lerpV(anc.superior_nuchal_line[si][0], anc.superior_nuchal_line[si][1], 0.34);
        const trap_orig_raw = [_]Vec3{
            lerpV(nuch_outer, anc.spinous[4], st_drop),
            lerpV(nuch_mid, anc.spinous[4], st_drop),
            lerpV(anc.inion.add(Vec3.init(0, 0, -0.0012 * k)), anc.spinous[4], st_drop),
            lerpV(anc.spinous[2], anc.spinous[5], st_drop * 0.85).add(Vec3.init(0, 0, -0.0018 * k)),
            lerpV(anc.spinous[4], anc.spinous[5], st_drop * 0.42).add(Vec3.init(0, 0, -0.0018 * k)),
            anc.spinous[5].add(Vec3.init(0, 0, -0.0020 * k)), // C6
            anc.spinous[6].add(Vec3.init(0, 0, -0.0022 * k)), // C7 (Speculum Rhomboideum upper diamond!)
            anc.spinous[7].add(Vec3.init(0, 0, -0.0022 * k)), // T1 (diamond center!)
            anc.spinous[8].add(Vec3.init(0, 0, -0.0020 * k)), // T2
            anc.spinous[10].add(Vec3.init(0, 0, -0.0020 * k)), // T4
            anc.spinous[12].add(Vec3.init(0, 0, -0.0020 * k)), // T6
            anc.spinous[14].add(Vec3.init(0, 0, -0.0020 * k)), // T8
            anc.spinous[16].add(Vec3.init(0, 0, -0.0020 * k)), // T10
            anc.spinous[17].add(Vec3.init(0, 0, -0.0020 * k)), // T11
            anc.spinous[18].add(Vec3.init(0, 0, -0.0020 * k)), // T12 (crisp lower kite tip!)
        };

        // STRICTLY MONOTONIC lateral insertion (ZERO U-turn fold-back!):
        // Lateral 1/3 Clavicle[5..6] -> Acromion -> Superior Lip of Scapular Spine[3..1] -> Medial Spine Root (`sp_root`)!
        // Preserves the entire bare scapular spine crest cleanly proud between Trapezius above & Infraspinatus below!
        const sp_root = anc.scapula_spine[si][0];
        const sp_m1 = anc.scapula_spine[si][1];
        const sp_m2 = anc.scapula_spine[si][2];
        const sp_m3 = anc.scapula_spine[si][3];
        const trap_ins_raw = [_]Vec3{
            lerpV(anc.clavicle_curve[si][4], anc.clavicle_curve[si][5], 0.55).add(Vec3.init(0, 0.0018 * k, -0.0038 * k)),
            anc.clavicle_curve[si][5].add(Vec3.init(0, 0.0020 * k, -0.0034 * k)),
            anc.clavicle_curve[si][6].add(Vec3.init(0, 0.0026 * k, -0.0024 * k)),
            anc.acromion[si].add(Vec3.init(0, 0.0030 * k, -0.0018 * k)),
            sp_m3.add(Vec3.init(0, 0.0034 * k, -0.0012 * k)),
            sp_m2.add(Vec3.init(0, 0.0034 * k, -0.0010 * k)),
            lerpV(sp_m2, sp_m1, 0.52).add(Vec3.init(0, 0.0032 * k, -0.0012 * k)),
            sp_m1.add(Vec3.init(0, 0.0026 * k, -0.0014 * k)),
            lerpV(sp_m1, sp_root, 0.35).add(Vec3.init(0, 0.0016 * k, -0.0018 * k)),
            lerpV(sp_m1, sp_root, 0.70).add(Vec3.init(0, 0.0002 * k, -0.0020 * k)),
            sp_root.add(Vec3.init(-side * 0.0012 * k, -0.0016 * k, -0.0022 * k)),
        };

        const MT: usize = 17;
        var t_orig: [MT]Vec3 = undefined;
        var t_ins: [MT]Vec3 = undefined;
        ms.resampleCurve(&trap_orig_raw, &t_orig);
        ms.resampleCurve(&trap_ins_raw, &t_ins);

        var t_mid: [MT]Vec3 = undefined;
        const bez_gain: f32 = 1.05 + 0.70 * sp.stylize_anime;
        for (0..MT) |i| {
            const uf = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(MT - 1));
            const chord = lerpV(t_orig[i], t_ins[i], 0.50);
            // Smooth concave collar guide for Upper section (`uf < 0.30`) blending seamlessly into taut dorsal kite!
            const upper_w = 1.0 - ms.smoothstep(0.0, 0.30, uf);
            const lower_taut = 1.0 - 0.45 * ms.smoothstep(0.55, 1.0, uf);
            const dorsal_guide = chord.add(Vec3.init(
                side * 0.0010 * k * ms.smoothstep(0.60, 1.0, uf),
                0.0024 * k * (1.0 - uf) * mid_st,
                -(0.0088 * k * mid_st * lower_taut + 0.0042 * k * @sin(uf * std.math.pi)),
            ));
            const collar_corner = Vec3.init(
                side * (sp.neck_rx * (0.86 + 0.13 * sp.sex) + 0.019 * (uf / 0.30) * k),
                sp.y_clavicle + (0.0060 + 0.0190 * (1.0 - sp.stylize_anime) * (0.58 + 0.42 * sp.sex)) * k,
                lerpV(t_orig[i], t_ins[i], 0.42).z - 0.0066 * k * (0.55 + 0.45 * trap_st),
            );
            const guide_pt = lerpV(dorsal_guide, collar_corner, upper_w * upper_w);
            const gain = ms.lerp(1.06, bez_gain, upper_w);
            t_mid[i] = chord.add(guide_pt.sub(chord).mul(gain));
        }

        // Refined restrained `mtj0_u_curve` matching `back_trapezius_latissimus_realism.jpg`:
        // delicate cervical seam -> sleek C7-T2 Speculum Rhomboideum diamond -> razor-thin thoracic raphe -> crisp T12 apex!
        const trap_mtj0_curve = [_]f32{
            0.05, // u=0.00 (nuchal)
            0.04, // u=0.125 (C3-C4)
            0.065, // u=0.25 (C6)
            0.145, // u=0.375 (C7-T1 Speculum Rhomboideum diamond peak — sleek & refined!)
            0.095, // u=0.50 (T2-T3 lower diamond taper)
            0.042, // u=0.625 (T5-T6 crisp thoracic raphe)
            0.038, // u=0.75 (T8)
            0.058, // u=0.875 (T10)
            0.18, // u=1.00 (razor-clean tapered pearlescent T12 kite apex!)
        };
        // Refined `mtj1_u_curve`: clean clavicular/acromial attachment -> crisp restrained triangular medial spine aponeurosis!
        const trap_mtj1_curve = [_]f32{
            0.89, // u=0.00 (clavicle)
            0.89, // u=0.125
            0.88, // u=0.25 (acromion)
            0.87, // u=0.375 (outer scapular spine)
            0.86, // u=0.50 (mid spine)
            0.83, // u=0.625 (medial spine root upper)
            0.78, // u=0.75 (triangular medial spine aponeurosis!)
            0.77, // u=0.875 (sleek ascending tendon apex!)
            0.80, // u=1.00 (crisp taut lower kite border)
        };
        const up_th = 0.52 + 0.48 * trap_st;
        const trap_thick_curve = [_]f32{
            0.60 * up_th, // sculpted upper nuchal ribbon
            0.82 * up_th, // smooth athletic collar slope
            0.98 * (0.65 + 0.35 * trap_st),
            1.12, // proud mid-upper trap hood!
            1.08,
            0.96,
            0.84, // sleek taut lower kite wing
            0.66,
            0.36, // crisp feathered T12 apex (zero bifurcation even at maximal hypertrophy!)
        };

        try mb.addMuscleSheet(.{
            .name = "trapezius",
            .origin_curve = &t_orig,
            .insert_curve = &t_ins,
            .mid_curve = &t_mid,
            .outward_hint = Vec3.init(side * 0.14, 0.12, -0.983).norm(),
            .origin_part = axis_mask,
            .insert_part = torso_mask,
            .wrap_part = axis_mask,
            .part0 = .torso,
            .part1 = .head_neck,
            .snap_origin = true,
            .snap_insert = true,
            .wrap_bone = true,
            .origin_outward_mm = 0.21,
            .insert_outward_mm = 0.21,
            .bone_clearance_mm = 5.4 * (1.0 - 0.56 * sp.stylize_anime),
            .thickness_out = 0.0110,
            .thickness_in = 0.0022,
            .edge_thick = 0.0019,
            .t_mtj0 = 0.055,
            .t_mtj1 = 0.86,
            .mtj_feather = 0.075,
            .mtj0_u_curve = &trap_mtj0_curve,
            .mtj1_u_curve = &trap_mtj1_curve,
            .thick_u_curve = &trap_thick_curve,
            .peak_v = 0.50,
            .fascicle_grooves = 8,
            .nu = 32,
            .nv = 26,
            .color_tone = 0.60,
            .epimysium = 0.16,
            .shader_pennation = 0.33,
            .drape_surface = &mid_surf,
            .drape_clearance_mm = 2.05,
            .pin_drape_v0 = true,
            .pin_drape_v1 = true,
            .bio = trap_bio,
        });
    }
}
