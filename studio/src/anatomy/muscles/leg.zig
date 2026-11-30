//! L2 Myology Module 5: Pelvis & Lower Limb Musculature (`muscle_leg.zig`).
//! Covers:
//!   1. Gluteal & Lateral Stabilizers + Pearlescent Iliotibial (IT) Band -> Gerdy's Tubercle:
//!      - Gluteus Medius (broad fan from iliac crest/wing -> greater trochanter)
//!      - Gluteus Maximus (rounded sculptural fan from posterior iliac crest + sacrum -> IT Band & gluteal tuberosity + deep lower slip)
//!      - Tensor Fasciae Latae (TFL -> anterior upper IT Band)
//!      - Iliotibial Band (pearlescent aponeurosis sheet riding dynamically over Vastus Lateralis -> Gerdy's tubercle)
//!   2. Quadriceps Femoris + Patellar Ligament:
//!      - Vastus Lateralis (broad sweeping lateral quadriceps sheet -> patella lat/sup)
//!      - Vastus Intermedius (deep femoral anterior cushion)
//!      - Rectus Femoris (bipennate from AIIS -> broad flat quadriceps tendon -> patella superior)
//!      - Vastus Medialis / VMO (iconic low distal oblique teardrop -> patella medial)
//!      - Patellar Ligament (pearlescent aponeurosis -> tibial tuberosity, `record_tendon = .patellar`)
//!   3. Anterior-Medial Thigh & Femoral Triangle Floor:
//!      - Iliopsoas / Pectineus (fills femoral triangle floor -> lesser trochanter)
//!      - Adductor Magnus (broad deep medial fan -> linea aspera)
//!      - Adductor Longus (pubic crest -> mid linea aspera)
//!      - Gracilis (slender innermost strap -> Pes Anserinus, strictly respecting midline gap)
//!      - Sartorius (graceful S-curve dynamically riding Rectus Femoris -> behind medial knee -> Pes Anserinus)
//!   4. Hamstrings (framing crisp diamond Popliteal Fossa!):
//!      - Biceps Femoris Long Head & Short Head -> Fibular Head
//!      - Semimembranosus (deep broad lower belly -> posteromedial tibial condyle)
//!      - Semitendinosus (high belly + crisp slender cord tendon -> Pes Anserinus)
//!   5. Posterior Calf (Asymmetric Inverted-Heart Gastrocnemius + Broad Soleus -> Clean Unified Achilles Tendon):
//!      - Deep Posterior Flexor / Tibialis Posterior Pad (medial malleolus groove support)
//!      - Soleus Broad Sheet (deep central tendon + medial/lateral peeking bellies)
//!      - Achilles Central Tendon Core (`record_tendon = .achilles` -> calcaneal tuberosity)
//!      - Gastrocnemius Medial Head (larger, lower) & Lateral Head (higher, narrower)
//!   6. Anterior & Lateral Crural Compartment + Ankle Extensor Retinaculum:
//!      - Tibialis Anterior (hugging lateral tibia crest -> navicular arch, leaving sharp shin crest exposed!)
//!      - Extensor Digitorum Longus (fibula -> dorsal midfoot)
//!      - Fibularis (Peroneus) Longus & Brevis (wrapping crisply behind lateral malleolus -> 5th metatarsal base)
//!      - Ankle Extensor Retinaculum (superior transverse + inferior oblique retaining bands)
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = math.Vec3;

inline fn clampMedial(p: Vec3, side: f32, min_abs_x: f32) Vec3 {
    var out = p;
    if (side * out.x < min_abs_x) {
        out.x = side * min_abs_x;
    }
    return out;
}

pub fn build(mb: *ms.MuscleBuilder) !void {
    const sp = mb.atlas.sp;
    const anc = mb.anchors;
    const k = sp.height / 1.629;

    const torso_m: u16 = spec.partBit(.torso);
    const ant = Vec3.init(0, 0, 1);
    const post = Vec3.init(0, 0, -1);
    const up = Vec3.init(0, 1, 0);
    const down = Vec3.init(0, -1, 0);

    const vl_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.24,
        .sex_gain = 0.16,
        .concave_factor = 0.20,
        .anime_soften = 0.12,
    };

    const rf_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.20,
        .sex_gain = 0.18,
        .concave_factor = 0.35,
        .anime_soften = 0.12,
    };

    // =========================================================================
    // PASS 1 (DEEP & MID CORE — BOTH SIDES):
    //   Gluteus Medius, Deep Glute Max, Vastus Lat/Int/Med, Rectus Femoris, Adductors,
    //   Hamstrings, Popliteus, Deep Posterior Flexors, Soleus Sheet, Anterior/Lateral Shin,
    //   Ankle Retinacula & Foot Intrinsics!
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const leg_p = ba.legPart(side);
        const foot_p = ba.footPart(side);
        const leg_m = ba.legMask(side);
        const foot_m = ba.footMask(side);

        const lat = Vec3.init(side, 0, 0);
        const med = Vec3.init(-side, 0, 0);

        const gt = anc.greater_troch[si];
        const ltroch = anc.lesser_troch[si];
        const gtub = anc.gluteal_tub[si];
        const aiis = anc.aiis[si];
        const isch = anc.ischial_tub[si];
        const pub_c = anc.pubic_crest[si];
        const pub_r = anc.pubic_ramus_inf[si];
        const pat_sup = anc.patella_sup[si];
        const pat_med = anc.patella_med[si];
        const pat_lat = anc.patella_lat[si];
        const gerdy = anc.gerdy_tub[si];
        const pes = anc.pes_anserinus[si];
        const tib_mp = anc.tibial_med_condyle_post[si];
        const fib_h = anc.fibular_head[si];
        const fem_mc = anc.fem_med_condyle[si];
        const fem_lc = anc.fem_lat_condyle[si];
        const fem_me = anc.fem_med_epi[si];
        const mmal = anc.med_malleolus[si];
        const lmal = anc.lat_malleolus[si];
        const ank_a = anc.ankle_ant[si];
        const calc = anc.calcaneal_tub[si];
        const nav = anc.navicular_arch[si];
        const mt5 = anc.metatarsal5_base[si];
        const foot_d = anc.dorsal_foot_mid[si];

        // =====================================================================
        // 1. GLUTEAL & LATERAL STABILIZERS + ILIOTIBIAL (IT) BAND
        // =====================================================================

        // 1A. Gluteus Medius (full upper-lateral fan from iliac crest/wing -> greater trochanter)
        {
            const gmed_orig = [_]Vec3{
                ms.lerpV(anc.iliac_crest[si][0], anc.iliac_crest[si][1], 0.45).add(down.mul(0.004 * k)).add(lat.mul(0.002 * k)),
                anc.iliac_crest[si][1].add(down.mul(0.004 * k)).add(lat.mul(0.002 * k)),
                anc.iliac_crest[si][2].add(down.mul(0.004 * k)).add(lat.mul(0.003 * k)),
                anc.iliac_crest[si][3].add(down.mul(0.004 * k)).add(lat.mul(0.003 * k)),
                anc.iliac_crest[si][4].add(down.mul(0.004 * k)).add(lat.mul(0.002 * k)),
                anc.iliac_crest[si][5].add(down.mul(0.005 * k)),
                anc.iliac_crest[si][6].add(down.mul(0.005 * k)),
                anc.iliac_crest[si][7].add(down.mul(0.006 * k)),
            };
            const gmed_mid = [_]Vec3{
                anc.gluteal_ilium_arc[si][0].add(lat.mul(0.014 * k)).add(ant.mul(0.006 * k)),
                anc.gluteal_ilium_arc[si][1].add(lat.mul(0.017 * k)).add(ant.mul(0.002 * k)),
                anc.gluteal_ilium_arc[si][2].add(lat.mul(0.017 * k)).add(post.mul(0.003 * k)),
                anc.gluteal_ilium_arc[si][3].add(lat.mul(0.014 * k)).add(post.mul(0.008 * k)),
                anc.gluteal_ilium_arc[si][4].add(lat.mul(0.010 * k)).add(post.mul(0.012 * k)),
            };
            const gmed_ins = [_]Vec3{
                gt.add(up.mul(0.007 * k)).add(ant.mul(0.011 * k)),
                gt.add(up.mul(0.010 * k)).add(lat.mul(0.003 * k)),
                gt.add(up.mul(0.005 * k)).add(post.mul(0.011 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "gluteus_medius",
                .origin_curve = &gmed_orig,
                .mid_curve = &gmed_mid,
                .insert_curve = &gmed_ins,
                .outward_hint = Vec3.init(side * 0.90, 0.16, -0.20).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.6,
                .thickness_out = 0.0175,
                .thickness_in = 0.0075,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.84,
                .mtj_feather = 0.11,
                .peak_v = 0.45,
                .fascicle_grooves = 4,
                .nu = 14,
                .nv = 16,
                .color_tone = 0.54,
                .epimysium = 0.22,
                .shader_pennation = 0.33,
                .bio = .{
                    .pcsa_gain = 1.08,
                    .sex_gain = 0.12,
                    .concave_factor = 0.24,
                    .anime_soften = 0.12,
                },
            });
        }

        // 1B. Gluteus Maximus Deep & Inferior Gluteal Fold Cushion
        //     Anchors from lower sacrum & sacrotuberous border across ischial tuberosity -> gluteal tuberosity & upper linea aspera,
        //     sculpting the lush rounded inferior gluteal hemisphere without any hollow wedge or ragged edge!
        {
            const gdeep_orig = [_]Vec3{
                anc.sacrum_crest[1].add(lat.mul(0.010 * k)),
                anc.sacrum_crest[2].add(lat.mul(0.009 * k)),
                anc.sacrum_crest[3].add(lat.mul(0.009 * k)),
                isch.add(med.mul(0.004 * k)).add(post.mul(0.004 * k)),
            };
            const gdeep_ins = [_]Vec3{
                gtub.add(up.mul(0.008 * k)).add(lat.mul(0.003 * k)),
                gtub.add(lat.mul(0.002 * k)),
                anc.linea_aspera[si][0].add(lat.mul(0.004 * k)),
                anc.linea_aspera[si][1].add(lat.mul(0.004 * k)),
            };
            const gdeep_mid = [_]Vec3{
                ms.lerpV(gdeep_orig[0], gdeep_ins[0], 0.50).add(post.mul(0.025 * k)).add(lat.mul(0.005 * k)),
                ms.lerpV(gdeep_orig[1], gdeep_ins[1], 0.50).add(post.mul(0.029 * k)).add(down.mul(0.005 * k)),
                ms.lerpV(gdeep_orig[2], gdeep_ins[2], 0.50).add(post.mul(0.031 * k)).add(down.mul(0.014 * k)),
                isch.add(post.mul(0.030 * k)).add(down.mul(0.021 * k)).add(lat.mul(0.012 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "gluteus_maximus_deep",
                .origin_curve = &gdeep_orig,
                .mid_curve = &gdeep_mid,
                .insert_curve = &gdeep_ins,
                .outward_hint = Vec3.init(side * 0.20, -0.24, -0.95).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.8,
                .thickness_out = 0.021,
                .thickness_in = 0.009,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.87,
                .mtj_feather = 0.10,
                .peak_v = 0.48,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 14,
                .color_tone = 0.34,
                .epimysium = 0.14,
                .bio = .{
                    .pcsa_gain = 1.15,
                    .sex_gain = 0.08,
                    .ptosis_gain = 0.70,
                    .anime_soften = 0.14,
                },
            });
        }

        // 1E. Vastus Lateralis (largest quadriceps head: broad sweeping curve from trochanter & linea aspera -> patella)
        {
            const vl_orig = [_]Vec3{
                gt.add(down.mul(0.012 * k)).add(ant.mul(0.008 * k)),
                anc.linea_aspera[si][0].add(lat.mul(0.008 * k)),
                anc.linea_aspera[si][1].add(lat.mul(0.008 * k)),
                anc.linea_aspera[si][2].add(lat.mul(0.008 * k)),
                anc.linea_aspera[si][3].add(lat.mul(0.008 * k)),
                anc.linea_aspera[si][4].add(lat.mul(0.009 * k)),
                anc.linea_aspera[si][5].add(lat.mul(0.010 * k)),
            };
            const vl_ins = [_]Vec3{
                ms.lerpV(anc.fem_shaft[si][3], pat_sup, 0.62).add(lat.mul(0.013 * k)),
                pat_sup.add(lat.mul(0.012 * k)),
                pat_lat.add(up.mul(0.008 * k)),
                pat_lat.add(down.mul(0.003 * k)),
            };
            const vl_mid = [_]Vec3{
                anc.fem_shaft[si][0].add(lat.mul(0.023 * k)).add(ant.mul(0.005 * k)),
                anc.fem_shaft[si][1].add(lat.mul(0.028 * k)).add(ant.mul(0.005 * k)),
                anc.fem_shaft[si][2].add(lat.mul(0.029 * k)).add(ant.mul(0.005 * k)),
                anc.fem_shaft[si][3].add(lat.mul(0.026 * k)).add(ant.mul(0.006 * k)),
                anc.fem_shaft[si][4].add(lat.mul(0.023 * k)).add(ant.mul(0.006 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "vastus_lateralis",
                .origin_curve = &vl_orig,
                .mid_curve = &vl_mid,
                .insert_curve = &vl_ins,
                .outward_hint = Vec3.init(side * 0.85, 0.0, 0.52).norm(),
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .bone_clearance_mm = 1.6,
                .thickness_out = 0.0245,
                .thickness_in = 0.0110,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.82,
                .mtj_feather = 0.11,
                .peak_v = 0.44,
                .fascicle_grooves = 5,
                .nu = 18,
                .nv = 20,
                .color_tone = 0.46,
                .epimysium = 0.20,
                .shader_pennation = 0.33,
                .bio = vl_bio,
            });
        }

        // =====================================================================
        // 2. QUADRICEPS FEMORIS COMPLEX + PATELLAR LIGAMENT
        // =====================================================================

        // 2A. Vastus Intermedius (deep femoral anterior cushion beneath Rectus Femoris & common quad tendon)
        {
            const vi_wp = [_]Vec3{
                anc.fem_shaft[si][1].add(ant.mul(0.006 * k)),
                anc.fem_shaft[si][3].add(ant.mul(0.007 * k)),
                anc.fem_shaft[si][5].add(ant.mul(0.006 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "vastus_intermedius",
                .origin = anc.fem_shaft[si][0],
                .insert = pat_sup.add(post.mul(0.002 * k)),
                .waypoints = &vi_wp,
                .outward_hint = ant,
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.011,
                .tendon_r1 = 0.016,
                .tendon_flat0 = 0.45,
                .tendon_flat1 = 0.30,
                .belly_w = 0.025,
                .belly_h_out = 0.012,
                .belly_h_in = 0.007,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.76,
                .peak_t = 0.44,
                .n_stations = 18,
                .n_radial = 12,
                .bio = .{
                    .pcsa_gain = 0.90,
                    .sex_gain = 0.14,
                    .anime_soften = 0.12,
                },
            });
        }

        // 2B. Rectus Femoris (iconic bipennate anterior strap: AIIS -> wide flat quadriceps tendon -> patella_sup)
        {
            const rf_wp = [_]Vec3{
                anc.fem_shaft[si][1].add(ant.mul(0.018 * k)).add(lat.mul(0.002 * k)),
                anc.fem_shaft[si][2].add(ant.mul(0.021 * k)),
                anc.fem_shaft[si][4].add(ant.mul(0.014 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "rectus_femoris",
                .origin = aiis,
                .insert = pat_sup,
                .waypoints = &rf_wp,
                .outward_hint = Vec3.init(side * 0.05, 0.0, 0.998).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.8,
                .tendon_r0 = 0.0075,
                .tendon_r1 = 0.0155, // crisp quadriceps tendon capping superior patella (`ref_02`)
                .tendon_flat0 = 0.65,
                .tendon_flat1 = 0.28,
                .belly_w = 0.0285,
                .belly_h_out = 0.0210,
                .belly_h_in = 0.0120,
                .t_mtj0 = 0.12,
                .t_mtj1 = 0.79,
                .mtj_feather = 0.12,
                .mtj_v_skew = 0.04,
                .peak_t = 0.42,
                .pennation = .bipennate,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.66,
                .epimysium = 0.14,
                .bio = rf_bio,
            });
        }

        // 2C. Vastus Medialis / VMO (sculpted low distal oblique teardrop hugging patella_med!)
        {
            const vmo_orig = anc.linea_aspera[si][1].add(med.mul(0.008 * k));
            const vmo_wp = [_]Vec3{
                clampMedial(anc.fem_shaft[si][2].add(med.mul(0.016 * k)).add(ant.mul(0.008 * k)), side, 0.036 * k),
                clampMedial(anc.fem_shaft[si][4].add(med.mul(0.020 * k)).add(ant.mul(0.010 * k)), side, 0.033 * k),
                clampMedial(ms.lerpV(anc.fem_shaft[si][5], pat_med, 0.56).add(med.mul(0.014 * k)).add(ant.mul(0.009 * k)), side, 0.029 * k),
            };
            try mb.addSculptedMuscle(.{
                .name = "vastus_medialis_vmo",
                .origin = vmo_orig,
                .insert = pat_med,
                .waypoints = &vmo_wp,
                .outward_hint = Vec3.init(-side * 0.48, 0.0, 0.88).norm(),
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0090,
                .tendon_r1 = 0.0128,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.36,
                .belly_w = 0.0245,
                .belly_h_out = 0.0180,
                .belly_h_in = 0.0110,
                .t_mtj0 = 0.10,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.09,
                .peak_t = 0.77,
                .pennation = .unipennate,
                .flatten_left = if (side > 0.0) 0.22 else 0.0,
                .flatten_right = if (side < 0.0) 0.22 else 0.0,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.60,
                .epimysium = 0.12,
                .bio = .{
                    .pcsa_gain = 1.18,
                    .sex_gain = 0.15,
                    .concave_factor = 0.24,
                    .anime_soften = 0.12,
                },
            });
        }

        // =====================================================================
        // 3. MEDIAL THIGH & OBLIQUE STRAP (Iliopsoas/Pectineus, Adductors, Gracilis, Sartorius)
        // =====================================================================

        // 3A. Pectineus / Iliopsoas Floor (broad femoral triangle floor -> lesser trochanter, closes anterior hip gap!)
        {
            const ilio_orig = ms.lerpV(pub_c, anc.acetabulum_sup[si], 0.46);
            const ilio_wp = [_]Vec3{
                ms.lerpV(ilio_orig, ltroch, 0.50).add(ant.mul(0.012 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "iliopsoas_pectineus",
                .origin = ilio_orig,
                .insert = ltroch,
                .waypoints = &ilio_wp,
                .outward_hint = Vec3.init(-side * 0.16, 0.0, 0.98).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0135,
                .tendon_r1 = 0.0092,
                .tendon_flat0 = 0.48,
                .tendon_flat1 = 0.58,
                .belly_w = 0.0265,
                .belly_h_out = 0.0140,
                .belly_h_in = 0.0085,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.80,
                .peak_t = 0.44,
                .n_stations = 16,
                .n_radial = 12,
                .bio = .{
                    .pcsa_gain = 0.92,
                    .sex_gain = 0.12,
                    .anime_soften = 0.12,
                },
            });
        }

        // 3B. Adductor Magnus (broad deep medial-posterior fan filling medial thigh compartment safely away from x=0)
        {
            const am_orig = [_]Vec3{
                clampMedial(pub_r, side, 0.016 * k),
                clampMedial(ms.lerpV(pub_r, isch, 0.52), side, 0.020 * k),
                clampMedial(isch.add(ant.mul(0.006 * k)), side, 0.024 * k),
            };
            const am_ins = [_]Vec3{
                anc.linea_aspera[si][1].add(med.mul(0.004 * k)),
                anc.linea_aspera[si][3].add(med.mul(0.004 * k)),
                anc.linea_aspera[si][5].add(med.mul(0.006 * k)),
            };
            const am_mid = [_]Vec3{
                clampMedial(ms.lerpV(am_orig[0], am_ins[0], 0.48).add(med.mul(0.014 * k)).add(ant.mul(0.004 * k)), side, 0.026 * k),
                clampMedial(ms.lerpV(am_orig[1], am_ins[1], 0.48).add(med.mul(0.016 * k)).add(post.mul(0.004 * k)), side, 0.028 * k),
                clampMedial(ms.lerpV(am_orig[2], am_ins[2], 0.48).add(med.mul(0.012 * k)).add(post.mul(0.010 * k)), side, 0.032 * k),
            };
            try mb.addMuscleSheet(.{
                .name = "adductor_magnus",
                .origin_curve = &am_orig,
                .mid_curve = &am_mid,
                .insert_curve = &am_ins,
                .outward_hint = Vec3.init(-side * 0.88, 0.0, -0.47).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.6,
                .thickness_out = 0.0160,
                .thickness_in = 0.0110,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.10,
                .t_mtj1 = 0.82,
                .peak_v = 0.44,
                .fascicle_grooves = 3,
                .nu = 12,
                .nv = 16,
                .bio = .{
                    .pcsa_gain = 1.05,
                    .sex_gain = 0.12,
                    .concave_factor = 0.18,
                    .anime_soften = 0.12,
                },
            });
        }

        // 3C. Adductor Longus (anterior-medial thigh triangle from pubic_crest -> mid linea_aspera)
        {
            const al_orig = clampMedial(pub_c.add(lat.mul(0.003 * k)).add(down.mul(0.003 * k)), side, 0.016 * k);
            const al_ins = anc.linea_aspera[si][2].add(med.mul(0.005 * k));
            const al_wp = [_]Vec3{
                clampMedial(ms.lerpV(al_orig, al_ins, 0.36).add(ant.mul(0.015 * k)).add(med.mul(0.002 * k)), side, 0.025 * k),
                clampMedial(ms.lerpV(al_orig, al_ins, 0.72).add(ant.mul(0.012 * k)).add(med.mul(0.005 * k)), side, 0.032 * k),
            };
            try mb.addSculptedMuscle(.{
                .name = "adductor_longus",
                .origin = al_orig,
                .insert = al_ins,
                .waypoints = &al_wp,
                .outward_hint = Vec3.init(-side * 0.42, 0.0, 0.91).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0085,
                .tendon_r1 = 0.0140,
                .tendon_flat0 = 0.62,
                .tendon_flat1 = 0.42,
                .belly_w = 0.0215,
                .belly_h_out = 0.0140,
                .belly_h_in = 0.0095,
                .t_mtj0 = 0.13,
                .t_mtj1 = 0.84,
                .peak_t = 0.54,
                .n_stations = 18,
                .n_radial = 12,
                .bio = .{
                    .pcsa_gain = 1.04,
                    .sex_gain = 0.14,
                    .concave_factor = 0.20,
                    .anime_soften = 0.12,
                },
            });
        }

        // 3D. Gracilis (slender flat innermost strap: pubic_ramus_inf -> Pes Anserinus, strictly clear of x=0!)
        {
            const grac_orig = clampMedial(pub_r.add(down.mul(0.002 * k)), side, 0.017 * k);
            const grac_ins = pes.add(down.mul(0.006 * k));
            const grac_wp = [_]Vec3{
                clampMedial(anc.fem_shaft[si][1].add(med.mul(0.043 * k)).add(post.mul(0.004 * k)), side, 0.024 * k),
                clampMedial(anc.fem_shaft[si][3].add(med.mul(0.039 * k)).add(post.mul(0.008 * k)), side, 0.028 * k),
                clampMedial(fem_me.add(med.mul(0.008 * k)).add(post.mul(0.018 * k)), side, 0.024 * k),
            };
            try mb.addSculptedMuscle(.{
                .name = "gracilis",
                .origin = grac_orig,
                .insert = grac_ins,
                .waypoints = &grac_wp,
                .outward_hint = Vec3.init(-side * 0.98, 0.0, -0.18).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0068,
                .tendon_r1 = 0.0044,
                .tendon_flat0 = 0.42,
                .tendon_flat1 = 0.80,
                .belly_w = 0.0155,
                .belly_h_out = 0.0072,
                .belly_h_in = 0.0055,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.72,
                .mtj_feather = 0.10,
                .peak_t = 0.36,
                .n_stations = 24,
                .n_radial = 12,
                .flatten_left = 0.16,
                .flatten_right = 0.16,
                .color_tone = 0.58,
                .epimysium = 0.14,
                .bio = .{
                    .pcsa_gain = 0.82,
                    .sex_gain = 0.12,
                    .anime_soften = 0.14,
                },
            });
        }

        // (Sartorius moved to Pass 2 so it drapes directly onto `leg_deep` BVH over Rectus Femoris!)

        // =====================================================================
        // 4. HAMSTRINGS (Framing Crisp Diamond Popliteal Fossa!)
        // =====================================================================

        // 4A. Biceps Femoris Long Head (ischial_tub -> posterolateral thigh -> crisp lateral tendon -> fibular_head)
        {
            const bfl_orig = isch.add(lat.mul(0.005 * k));
            const bfl_ins = fib_h.add(up.mul(0.004 * k));
            const bfl_wp = [_]Vec3{
                anc.linea_aspera[si][1].add(post.mul(0.025 * k)).add(lat.mul(0.007 * k)),
                anc.linea_aspera[si][3].add(post.mul(0.022 * k)).add(lat.mul(0.020 * k)),
                fem_lc.add(lat.mul(0.018 * k)).add(post.mul(0.008 * k)).add(up.mul(0.014 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "biceps_femoris_long",
                .origin = bfl_orig,
                .insert = bfl_ins,
                .waypoints = &bfl_wp,
                .outward_hint = Vec3.init(side * 0.36, 0.0, -0.93).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.8,
                .tendon_r0 = 0.0090,
                .tendon_r1 = 0.0066,
                .tendon_flat0 = 0.70,
                .tendon_flat1 = 0.78,
                .belly_w = 0.0235,
                .belly_h_out = 0.0185,
                .belly_h_in = 0.0125,
                .t_mtj0 = 0.12,
                .t_mtj1 = 0.76,
                .mtj_feather = 0.10,
                .mtj_v_skew = 0.06,
                .peak_t = 0.44,
                .n_stations = 24,
                .n_radial = 14,
                .bio = .{
                    .pcsa_gain = 1.15,
                    .sex_gain = 0.16,
                    .concave_factor = 0.24,
                    .anime_soften = 0.12,
                },
            });
        }

        // 4B. Biceps Femoris Short Head (distal lateral linea aspera -> merges deep into main biceps tendon -> fibular_head)
        {
            const bfs_orig = anc.linea_aspera[si][2].add(lat.mul(0.006 * k));
            const bfs_ins = fib_h.add(up.mul(0.003 * k)).add(ant.mul(0.002 * k));
            const bfs_wp = [_]Vec3{
                anc.linea_aspera[si][4].add(lat.mul(0.018 * k)).add(post.mul(0.010 * k)),
                fem_lc.add(lat.mul(0.016 * k)).add(post.mul(0.005 * k)).add(up.mul(0.012 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "biceps_femoris_short",
                .origin = bfs_orig,
                .insert = bfs_ins,
                .waypoints = &bfs_wp,
                .outward_hint = Vec3.init(side * 0.74, 0.0, -0.67).norm(),
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0072,
                .tendon_r1 = 0.0050,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.68,
                .belly_w = 0.0155,
                .belly_h_out = 0.0110,
                .belly_h_in = 0.0080,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.84, // stays muscular deep into the long-head tendon without spawning a split double cord!
                .peak_t = 0.48,
                .n_stations = 18,
                .n_radial = 12,
                .bio = .{
                    .pcsa_gain = 1.02,
                    .sex_gain = 0.14,
                    .anime_soften = 0.12,
                },
            });
        }

        // 4C. Semimembranosus (deep broad lower medial hamstring: ischial_tub -> tibial_med_condyle_post)
        {
            const sm_orig = isch.add(med.mul(0.002 * k)).add(ant.mul(0.004 * k));
            const sm_wp = [_]Vec3{
                clampMedial(anc.linea_aspera[si][2].add(post.mul(0.015 * k)).add(med.mul(0.016 * k)), side, 0.028 * k),
                clampMedial(anc.linea_aspera[si][4].add(post.mul(0.016 * k)).add(med.mul(0.022 * k)), side, 0.028 * k),
                fem_mc.add(med.mul(0.010 * k)).add(post.mul(0.005 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "semimembranosus",
                .origin = sm_orig,
                .insert = tib_mp,
                .waypoints = &sm_wp,
                .outward_hint = Vec3.init(-side * 0.42, 0.0, -0.91).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0095,
                .tendon_r1 = 0.0086,
                .tendon_flat0 = 0.42,
                .tendon_flat1 = 0.64,
                .belly_w = 0.0220,
                .belly_h_out = 0.0155,
                .belly_h_in = 0.0110,
                .t_mtj0 = 0.26, // long proximal membranous tendon
                .t_mtj1 = 0.88, // broad crimson lower belly framing medial popliteal fossa!
                .mtj_feather = 0.09,
                .peak_t = 0.58,
                .n_stations = 22,
                .n_radial = 14,
                .bio = .{
                    .pcsa_gain = 1.12,
                    .sex_gain = 0.15,
                    .concave_factor = 0.20,
                    .anime_soften = 0.12,
                },
            });
        }

        // 4D. Semitendinosus (superficial medial hamstring: high belly + long slender silver cord tendon -> Pes Anserinus!)
        {
            const st_orig = isch.add(med.mul(0.004 * k));
            const st_ins = pes.add(down.mul(0.011 * k));
            const st_wp = [_]Vec3{
                clampMedial(anc.linea_aspera[si][1].add(post.mul(0.027 * k)).add(med.mul(0.016 * k)), side, 0.028 * k),
                clampMedial(anc.linea_aspera[si][3].add(post.mul(0.024 * k)).add(med.mul(0.024 * k)), side, 0.028 * k),
                fem_mc.add(med.mul(0.014 * k)).add(post.mul(0.010 * k)).add(up.mul(0.006 * k)),
                tib_mp.add(med.mul(0.012 * k)).add(ant.mul(0.006 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "semitendinosus",
                .origin = st_orig,
                .insert = st_ins,
                .waypoints = &st_wp,
                .outward_hint = Vec3.init(-side * 0.34, 0.0, -0.94).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.8,
                .tendon_r0 = 0.0080,
                .tendon_r1 = 0.0044,
                .tendon_flat0 = 0.72,
                .tendon_flat1 = 0.90, // crisp slender cord tendon!
                .belly_w = 0.0185,
                .belly_h_out = 0.0145,
                .belly_h_in = 0.0095,
                .t_mtj0 = 0.10,
                .t_mtj1 = 0.65, // iconic long distal cord tendon!
                .mtj_feather = 0.09,
                .peak_t = 0.36,
                .n_stations = 24,
                .n_radial = 14,
                .bio = .{
                    .pcsa_gain = 1.08,
                    .sex_gain = 0.15,
                    .anime_soften = 0.12,
                },
            });
        }

        // =====================================================================
        // 5. POSTERIOR CRURAL COMPARTMENT (Popliteus + Flush Deep Flexors -> Bedded Soleus -> Curved Concave Achilles -> Flush Gastrocnemius!)
        // =====================================================================
        const mal_sulc = anc.malleolar_sulcus_med[si];
        const sust_inf = anc.sustentaculum_inf[si];
        const retro_lat = anc.retromalleolar_lat[si];
        const sin_tar = anc.sinus_tarsi[si];
        const calc_med = anc.calcaneal_med_proc[si];
        const calc_lat = anc.calcaneal_lat_proc[si];
        const cun1_med = anc.cuneiform1_med[si];
        const mt1_pl = anc.mt1_base_plantar[si];
        const ank_mid = ms.lerpV(mmal, lmal, 0.48);
        // Restrained, anatomically natural C2 anteriorly-concave Achilles arc (`02_muscles/leg_foot/calf_foot_lateral_profile.jpg` match!):
        // Gently bows inward (~10-12mm sagitta, never an exaggerated banana hook!) above the ankle and
        // curves smoothly onto the superior-posterior dome of the Calcaneus!
        const ach_waist = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.82),
            ank_mid.y + 0.026 * k,
            ms.lerp(ank_mid.z, calc.z, 0.72),
        );
        _ = foot_d;

        const bio_foot_intr: ms.MuscleBioProfile = .{
            .pcsa_gain = 0.68,
            .tendon_mass_gain = 0.04,
            .sex_gain = 0.10,
            .anime_soften = 0.12,
        };

        // 5A-0. Popliteus (deep triangular posterior knee floor: lateral femoral condyle -> proximal posteromedial tibia above soleal line!)
        {
            const pop_orig = [_]Vec3{
                fem_lc.add(lat.mul(0.004 * k)).add(down.mul(0.006 * k)),
                fem_lc.add(med.mul(0.004 * k)).add(down.mul(0.012 * k)),
            };
            const pop_ins = [_]Vec3{
                tib_mp.add(down.mul(0.016 * k)),
                anc.soleal_line[si][1].add(up.mul(0.016 * k)).add(med.mul(0.006 * k)),
                anc.soleal_line[si][2].add(up.mul(0.018 * k)).add(med.mul(0.004 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "popliteus",
                .origin_curve = &pop_orig,
                .insert_curve = &pop_ins,
                .mid_bias = post.mul(0.0025 * k),
                .outward_hint = post,
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .bone_clearance_mm = 0.7,
                .thickness_out = 0.0058,
                .thickness_in = 0.0048,
                .edge_thick = 0.0012,
                .t_mtj0 = 0.16,
                .t_mtj1 = 0.90,
                .peak_v = 0.56,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 10,
                .bio = .{ .pcsa_gain = 0.72, .sex_gain = 0.10, .anime_soften = 0.12 },
            });
        }

        // 5A. Tibialis Posterior (deepest crural cushion: fills interosseous space flush behind tibia/fibula -> medial malleolus groove -> navicular!)
        {
            const tp_orig = ms.lerpV(anc.tibia_lat_face[si][0], fib_h, 0.42).add(post.mul(0.005 * k));
            const tp_wp = [_]Vec3{
                anc.soleal_line[si][1].add(lat.mul(0.006 * k)).add(post.mul(0.0012 * k)),
                ms.lerpV(anc.soleal_line[si][2], mal_sulc, 0.46).add(lat.mul(0.0035 * k)).add(post.mul(0.0012 * k)),
                mal_sulc.add(up.mul(0.028 * k)).add(lat.mul(0.0020 * k)).add(post.mul(0.0010 * k)),
                mal_sulc.add(ant.mul(0.0015 * k)).add(med.mul(0.0008 * k)),
                ms.lerpV(mal_sulc, nav, 0.52).add(med.mul(0.0016 * k)).add(down.mul(0.0010 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "tibialis_posterior",
                .origin = tp_orig,
                .insert = nav,
                .waypoints = &tp_wp,
                .outward_hint = Vec3.init(-side * 0.42, -0.08, -0.90).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.6,
                .tendon_r0 = 0.0062,
                .tendon_r1 = 0.0022,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.64,
                .belly_w = 0.0145,
                .belly_h_out = 0.0084,
                .belly_h_in = 0.0080,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.68,
                .mtj_feather = 0.08,
                .peak_t = 0.38,
                .n_stations = 26,
                .n_radial = 12,
                .bio = .{ .pcsa_gain = 0.82, .sex_gain = 0.12, .anime_soften = 0.14 },
            });
        }

        // 5B. Flexor Digitorum Longus (FDL: hugs posteromedial tibial cortex with zero gap -> second pulley cord behind medial malleolus -> plantar midfoot!)
        {
            const fdl_orig = anc.soleal_line[si][1].add(med.mul(0.006 * k)).add(down.mul(0.006 * k));
            const fdl_ins = ms.lerpV(anc.mt_head_plantar[si][1], anc.mt_head_plantar[si][2], 0.5);
            const fdl_wp = [_]Vec3{
                anc.soleal_line[si][2].add(med.mul(0.004 * k)).add(post.mul(0.0015 * k)),
                ms.lerpV(anc.soleal_line[si][2], mal_sulc, 0.54).add(post.mul(0.0018 * k)).add(med.mul(0.0015 * k)),
                mal_sulc.add(up.mul(0.024 * k)).add(post.mul(0.0022 * k)),
                mal_sulc.add(post.mul(0.0022 * k)).add(med.mul(0.0012 * k)),
                sust_inf.add(med.mul(0.0020 * k)).add(down.mul(0.0012 * k)),
                ms.lerpV(sust_inf, fdl_ins, 0.48).add(down.mul(0.0022 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "flexor_digitorum_longus",
                .origin = fdl_orig,
                .insert = fdl_ins,
                .waypoints = &fdl_wp,
                .outward_hint = Vec3.init(-side * 0.52, -0.18, -0.83).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.5,
                .tendon_r0 = 0.0056,
                .tendon_r1 = 0.0020,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.68,
                .belly_w = 0.0130,
                .belly_h_out = 0.0080,
                .belly_h_in = 0.0076,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.66,
                .mtj_feather = 0.08,
                .peak_t = 0.38,
                .pennation = .unipennate,
                .n_stations = 26,
                .n_radial = 12,
                .bio = .{ .pcsa_gain = 0.82, .sex_gain = 0.12, .anime_soften = 0.14 },
            });
        }

        // 5C. Flexor Hallucis Longus (FHL: full lower-posterior fibular bipennate belly -> posterior talus groove -> Sustentaculum Tali -> distal Hallux!)
        {
            const fhl_orig = ms.lerpV(fib_h, anc.fibula_shaft[si][1], 0.48).add(post.mul(0.002 * k)).add(med.mul(0.004 * k));
            const fhl_ins = anc.hallux_distal_plantar[si];
            const fhl_wp = [_]Vec3{
                ms.lerpV(anc.fibula_shaft[si][1], anc.fibula_shaft[si][2], 0.55).add(post.mul(0.0040 * k)).add(med.mul(0.006 * k)),
                ms.lerpV(anc.fibula_shaft[si][3], mal_sulc, 0.44).add(up.mul(0.020 * k)).add(post.mul(0.0055 * k)),
                sust_inf.add(post.mul(0.0055 * k)).add(up.mul(0.0055 * k)),
                sust_inf.add(down.mul(0.0020 * k)),
                anc.mt_head_plantar[si][0].add(down.mul(0.0018 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "flexor_hallucis_longus",
                .origin = fhl_orig,
                .insert = fhl_ins,
                .waypoints = &fhl_wp,
                .outward_hint = Vec3.init(-side * 0.24, -0.34, -0.91).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.6,
                .tendon_r0 = 0.0060,
                .tendon_r1 = 0.0021,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.72,
                .belly_w = 0.0162,
                .belly_h_out = 0.0110,
                .belly_h_in = 0.0086,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.74,
                .mtj_feather = 0.08,
                .peak_t = 0.50,
                .pennation = .bipennate,
                .n_stations = 28,
                .n_radial = 12,
                .bio = .{ .pcsa_gain = 0.88, .sex_gain = 0.12, .anime_soften = 0.14 },
            });
        }

        // 5D. Soleus Broad Deep Belly & Sheet (crimson fibers fill space between FHL/Fibularis and Achilles with zero air gap!)
        {
            const sol_low = ach_waist.add(up.mul(0.014 * k)).add(ant.mul(0.0045 * k));
            const sol_orig = [_]Vec3{
                fib_h.add(post.mul(0.002 * k)),
                anc.fibula_shaft[si][0].add(post.mul(0.002 * k)),
                anc.soleal_line[si][0],
                anc.soleal_line[si][1],
                anc.soleal_line[si][2].add(med.mul(0.007 * k)),
            };
            const sol_ins = [_]Vec3{
                sol_low.add(lat.mul(0.0058 * k)).add(ant.mul(0.0025 * k)),
                sol_low,
                sol_low.add(med.mul(0.0058 * k)).add(ant.mul(0.0025 * k)),
            };
            const sol_mid = [_]Vec3{
                anc.fibula_shaft[si][2].add(post.mul(0.0110 * k)).add(lat.mul(0.0068 * k)),
                ms.lerpV(anc.soleal_line[si][1], sol_low, 0.50).add(post.mul(0.0055 * k)),
                ms.lerpV(anc.soleal_line[si][2], mal_sulc, 0.44).add(post.mul(0.0100 * k)).add(med.mul(0.0068 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "soleus_sheet",
                .origin_curve = &sol_orig,
                .mid_curve = &sol_mid,
                .insert_curve = &sol_ins,
                .outward_hint = post,
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .snap_origin = true,
                .snap_insert = false, // merges seamlessly onto deep face of curved `soleus_achilles`!
                .bone_clearance_mm = 0.7,
                .thickness_out = 0.0128,
                .thickness_in = 0.0138,
                .edge_thick = 0.0022,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.88, // deep crimson Soleus fibers reach lower third right above Kager's triangle!
                .mtj_feather = 0.11,
                .mtj1_center_boost = 0.05,
                .peak_v = 0.54,
                .fascicle_grooves = 5,
                .nu = 18,
                .nv = 22,
                .color_tone = 0.38,
                .epimysium = 0.24,
                .shader_pennation = 0.66, // bipennate broad Soleus bed matching `ref_07`!
                .bio = .{
                    .pcsa_gain = 1.08,
                    .sex_gain = 0.14,
                    .concave_factor = 0.18,
                    .anime_soften = 0.14,
                },
            });
        }

        // (Achilles Spiral Core & Gastrocnemius Medial/Lateral Heads moved to Pass 2 to drape cleanly over `leg_deep`!)

        // =====================================================================
        // 6. ANTERIOR & LATERAL CRURAL COMPARTMENTS (TA + EHL + 4-Slip EDL + Snug Full Fibularis Longus/Brevis!)
        // =====================================================================

        // 6A. Tibialis Anterior (hugs lateral tibial face flush leaving sharp S-curved shin crest subcutaneous -> medial cuneiform!)
        {
            const ta_orig = ms.lerpV(gerdy, anc.tibia_lat_face[si][0], 0.52);
            const ta_wp = [_]Vec3{
                anc.tibia_lat_face[si][1].add(lat.mul(0.0045 * k)).add(ant.mul(0.0068 * k)),
                anc.tibia_lat_face[si][3].add(lat.mul(0.0022 * k)).add(ant.mul(0.0058 * k)),
                ank_a.add(up.mul(0.036 * k)).add(med.mul(0.0045 * k)).add(ant.mul(0.0040 * k)),
                ank_a.add(med.mul(0.0085 * k)).add(ant.mul(0.0028 * k)),
                nav.add(up.mul(0.008 * k)).add(ant.mul(0.005 * k)).add(med.mul(0.001 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "tibialis_anterior",
                .origin = ta_orig,
                .insert = cun1_med,
                .waypoints = &ta_wp,
                .outward_hint = Vec3.init(side * 0.42, 0.12, 0.90).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.8,
                .tendon_r0 = 0.0080,
                .tendon_r1 = 0.0032,
                .tendon_flat0 = 0.58,
                .tendon_flat1 = 0.56,
                .belly_w = 0.0150,
                .belly_h_out = 0.0126,
                .belly_h_in = 0.0096,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.68,
                .mtj_feather = 0.09,
                .mtj_v_skew = 0.05,
                .peak_t = 0.36,
                .pennation = .unipennate,
                .n_stations = 28,
                .n_radial = 14,
                .bio = .{
                    .pcsa_gain = 1.00,
                    .sex_gain = 0.14,
                    .concave_factor = 0.20,
                    .anime_soften = 0.14,
                },
            });
        }

        // 6B. Extensor Hallucis Longus (EHL: mid-anterior fibula -> retinaculum middle pulley -> straight along MT1 ridge to distal Hallux!)
        {
            const ehl_orig = ms.lerpV(anc.fibula_shaft[si][1], anc.tibia_lat_face[si][1], 0.38).add(ant.mul(0.003 * k));
            const ehl_ins = anc.toe_distal_dorsal[si][0];
            const ehl_wp = [_]Vec3{
                ms.lerpV(anc.fibula_shaft[si][2], anc.tibia_lat_face[si][2], 0.50).add(ant.mul(0.0075 * k)),
                ank_a.add(med.mul(0.0022 * k)).add(ant.mul(0.0028 * k)),
                anc.mt_base_dorsal[si][0].add(up.mul(0.0018 * k)),
                anc.mt_head_dorsal[si][0].add(up.mul(0.0016 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "extensor_hallucis_longus",
                .origin = ehl_orig,
                .insert = ehl_ins,
                .waypoints = &ehl_wp,
                .outward_hint = Vec3.init(side * 0.18, 0.62, 0.76).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.8,
                .tendon_r0 = 0.0046,
                .tendon_r1 = 0.0018,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.58,
                .belly_w = 0.0100,
                .belly_h_out = 0.0076,
                .belly_h_in = 0.0068,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.46,
                .mtj_feather = 0.09,
                .peak_t = 0.28,
                .pennation = .unipennate,
                .n_stations = 26,
                .n_radial = 10,
                .bio = .{ .pcsa_gain = 0.82, .sex_gain = 0.12, .anime_soften = 0.14 },
            });
        }

        // 6C. Extensor Digitorum Longus (EDL anterolateral belly bridging TA & Fibularis cleanly + 4 dorsal toe slips!)
        const edl_pulley = ank_a.add(lat.mul(0.0058 * k)).add(ant.mul(0.0026 * k));
        {
            const edl_orig = ms.lerpV(fib_h, gerdy, 0.44).add(down.mul(0.006 * k));
            const edl_wp = [_]Vec3{
                anc.fibula_shaft[si][1].add(ant.mul(0.0105 * k)).add(med.mul(0.0025 * k)),
                anc.fibula_shaft[si][3].add(ant.mul(0.0092 * k)).add(med.mul(0.0050 * k)),
                edl_pulley,
                anc.mt_base_dorsal[si][1].add(up.mul(0.0018 * k)),
                anc.mt_head_dorsal[si][1].add(up.mul(0.0014 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "extensor_digitorum_longus",
                .origin = edl_orig,
                .insert = anc.toe_distal_dorsal[si][1],
                .waypoints = &edl_wp,
                .outward_hint = Vec3.init(side * 0.56, 0.36, 0.74).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.8,
                .tendon_r0 = 0.0062,
                .tendon_r1 = 0.0014,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.55,
                .belly_w = 0.0122,
                .belly_h_out = 0.0090,
                .belly_h_in = 0.0078,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.52,
                .mtj_feather = 0.09,
                .peak_t = 0.30,
                .pennation = .unipennate,
                .n_stations = 28,
                .n_radial = 10,
                .bio = .{ .pcsa_gain = 0.86, .sex_gain = 0.12, .anime_soften = 0.14 },
            });

            // EDL fanning dorsal tendon slips to Digits 3, 4, and 5 (delicate pearlescent strings across the instep!)
            const slip_names = [3][]const u8{ "edl_slip_digit3", "edl_slip_digit4", "edl_slip_digit5" };
            for (0..3) |si_slip| {
                const di = si_slip + 2; // digits 3, 4, 5 -> indices 2, 3, 4
                const lat_off = (@as(f32, @floatFromInt(si_slip)) + 1.0) * 0.0014 * k;
                const sl_orig = anc.fibula_shaft[si][3].add(ant.mul(0.008 * k)).add(med.mul(0.003 * k));
                const sl_wp = [_]Vec3{
                    edl_pulley.add(lat.mul(lat_off)),
                    anc.mt_base_dorsal[si][di].add(up.mul(0.0018 * k)),
                    anc.mt_head_dorsal[si][di].add(up.mul(0.0014 * k)),
                };
                try mb.addSculptedMuscle(.{
                    .name = slip_names[si_slip],
                    .origin = sl_orig,
                    .insert = anc.toe_distal_dorsal[si][di],
                    .waypoints = &sl_wp,
                    .outward_hint = Vec3.init(side * 0.32, 0.88, 0.34).norm(),
                    .origin_part = leg_m,
                    .insert_part = foot_m,
                    .wrap_part = leg_m | foot_m,
                    .part0 = leg_p,
                    .part1 = foot_p,
                    .snap_origin = false,
                    .snap_insert = true,
                    .bone_clearance_mm = 1.1,
                    .tendon_r0 = 0.0018,
                    .tendon_r1 = 0.0013,
                    .tendon_flat0 = 0.58,
                    .tendon_flat1 = 0.54,
                    .belly_w = 0.0022,
                    .belly_h_out = 0.0016,
                    .belly_h_in = 0.0012,
                    .t_mtj0 = 0.03,
                    .t_mtj1 = 0.19,
                    .mtj_feather = 0.05,
                    .peak_t = 0.15,
                    .n_stations = 20,
                    .n_radial = 8,
                    .bio = .{ .pcsa_gain = 0.15, .tendon_mass_gain = 0.03, .sex_gain = 0.08, .anime_soften = 0.08 },
                });
            }

            // Fibularis Tertius (slender lateral slip of anterior compartment -> dorsal base of 5th Metatarsal!)
            const ft_orig = anc.fibula_shaft[si][3].add(ant.mul(0.005 * k));
            const ft_ins = anc.mt_base_dorsal[si][4];
            const ft_wp = [_]Vec3{
                edl_pulley.add(lat.mul(0.0052 * k)),
                ms.lerpV(edl_pulley, ft_ins, 0.55).add(up.mul(0.0020 * k)).add(lat.mul(0.0025 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fibularis_tertius",
                .origin = ft_orig,
                .insert = ft_ins,
                .waypoints = &ft_wp,
                .outward_hint = Vec3.init(side * 0.58, 0.64, 0.50).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0032,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0062,
                .belly_h_out = 0.0046,
                .belly_h_in = 0.0036,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.44,
                .peak_t = 0.24,
                .n_stations = 18,
                .n_radial = 8,
                .bio = .{ .pcsa_gain = 0.65, .sex_gain = 0.10, .anime_soften = 0.12 },
            });
        }

        // 6D. Fibularis (Peroneus) Longus (full lateral column hugging fibula, touching Tibia/EDL & Soleus -> sleek tendon behind lateral malleolus -> MT1!)
        {
            const fl_orig = fib_h.add(lat.mul(0.002 * k)).add(up.mul(0.002 * k));
            const fl_wp = [_]Vec3{
                anc.fibula_shaft[si][1].add(lat.mul(0.0042 * k)).add(post.mul(0.0010 * k)),
                anc.fibula_shaft[si][3].add(lat.mul(0.0018 * k)).add(post.mul(0.0018 * k)),
                retro_lat.add(post.mul(0.0020 * k)).add(lat.mul(0.0008 * k)),
                mt5.add(post.mul(0.011 * k)).add(down.mul(0.0040 * k)).add(med.mul(0.0040 * k)),
                ms.lerpV(mt5, mt1_pl, 0.52).add(down.mul(0.0032 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fibularis_longus",
                .origin = fl_orig,
                .insert = mt1_pl,
                .waypoints = &fl_wp,
                .outward_hint = Vec3.init(side * 0.94, -0.18, -0.18).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.6,
                .tendon_r0 = 0.0064,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0138,
                .belly_h_out = 0.0094,
                .belly_h_in = 0.0080,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.55,
                .mtj_feather = 0.09,
                .peak_t = 0.30,
                .pennation = .bipennate,
                .n_stations = 28,
                .n_radial = 12,
                .bio = .{
                    .pcsa_gain = 0.88,
                    .sex_gain = 0.14,
                    .anime_soften = 0.16,
                },
            });
        }

        // 6E. Fibularis (Peroneus) Brevis (snug lower-lateral fibular belly bridging down to lateral malleolus -> dorsolateral MT5 styloid!)
        {
            const fb_orig = ms.lerpV(anc.fibula_shaft[si][0], anc.fibula_shaft[si][1], 0.65);
            const fb_wp = [_]Vec3{
                anc.fibula_shaft[si][2].add(lat.mul(0.0024 * k)).add(ant.mul(0.0006 * k)),
                anc.fibula_shaft[si][3].add(lat.mul(0.0016 * k)).add(ant.mul(0.0006 * k)),
                retro_lat.add(lat.mul(0.0008 * k)),
                ms.lerpV(retro_lat, mt5, 0.52).add(lat.mul(0.0006 * k)).add(down.mul(0.0010 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fibularis_brevis",
                .origin = fb_orig,
                .insert = mt5,
                .waypoints = &fb_wp,
                .outward_hint = Vec3.init(side * 0.92, 0.30, 0.20).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.6,
                .tendon_r0 = 0.0052,
                .tendon_r1 = 0.0016,
                .tendon_flat0 = 0.52,
                .tendon_flat1 = 0.45,
                .belly_w = 0.0112,
                .belly_h_out = 0.0070,
                .belly_h_in = 0.0062,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.65,
                .mtj_feather = 0.09,
                .peak_t = 0.42,
                .pennation = .unipennate,
                .n_stations = 24,
                .n_radial = 12,
                .bio = .{
                    .pcsa_gain = 0.80,
                    .sex_gain = 0.12,
                    .anime_soften = 0.16,
                },
            });
        }

        // =====================================================================
        // 7. ANKLE RETINACULA & MEDIAL DELTOID LIGAMENT COMPLEX (1:1 Match to Medical Reference!)
        // =====================================================================
        {
            // 7A. Superior Extensor Retinaculum (smooth transverse band from anterior tibial border -> anterior distal fibula!)
            const ret_sup = [_]Vec3{
                ank_a.add(up.mul(0.027 * k)).add(med.mul(0.0058 * k)).add(ant.mul(0.0068 * k)),
                ank_a.add(up.mul(0.028 * k)).add(med.mul(0.0020 * k)).add(ant.mul(0.0074 * k)),
                ank_a.add(up.mul(0.028 * k)).add(lat.mul(0.0025 * k)).add(ant.mul(0.0074 * k)),
                ank_a.add(up.mul(0.029 * k)).add(lat.mul(0.0075 * k)).add(ant.mul(0.0062 * k)),
                lmal.add(up.mul(0.033 * k)).add(ant.mul(0.0092 * k)).add(med.mul(0.0035 * k)),
            };
            try mb.addRetinaculum(.{
                .name = "ankle_extensor_retinaculum_sup",
                .arc_curve = &ret_sup,
                .axis_dir = up,
                .outward_hint = Vec3.init(0.0, 0.14, 0.99).norm(),
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .band_width = 0.0140,
                .thickness = 0.00085,
                .clearance_mm = 1.45,
                .nu = 14,
                .nv = 4,
            });

            // 7B. Inferior Extensor Retinaculum — Classic Y/X-Shaped Stem + Upper & Lower Oblique Crura!
            const ret_inf_up = [_]Vec3{
                sin_tar.add(lat.mul(0.0015 * k)).add(down.mul(0.0010 * k)),
                ms.lerpV(sin_tar, ank_a, 0.50).add(ant.mul(0.0036 * k)).add(up.mul(0.0015 * k)),
                ank_a.add(ant.mul(0.0046 * k)).add(up.mul(0.0020 * k)),
                ms.lerpV(ank_a, mmal, 0.58).add(ant.mul(0.0050 * k)).add(up.mul(0.0038 * k)),
                mmal.add(up.mul(0.0070 * k)).add(ant.mul(0.0078 * k)),
            };
            try mb.addRetinaculum(.{
                .name = "ankle_extensor_retinaculum_inf_sup",
                .arc_curve = &ret_inf_up,
                .axis_dir = Vec3.init(-side * 0.22, 0.88, 0.42).norm(),
                .outward_hint = Vec3.init(0.0, 0.42, 0.91).norm(),
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .band_width = 0.0100,
                .thickness = 0.0010,
                .clearance_mm = 1.85,
                .nu = 14,
                .nv = 4,
            });

            const ret_inf_low = [_]Vec3{
                sin_tar.add(lat.mul(0.0015 * k)),
                ms.lerpV(sin_tar, ank_a, 0.45).add(ant.mul(0.0050 * k)).add(down.mul(0.0015 * k)),
                ms.lerpV(ank_a, cun1_med, 0.48).add(up.mul(0.0050 * k)).add(ant.mul(0.0028 * k)),
                ms.lerpV(nav, cun1_med, 0.48).add(med.mul(0.0016 * k)).add(up.mul(0.0020 * k)),
            };
            try mb.addRetinaculum(.{
                .name = "ankle_extensor_retinaculum_inf_low",
                .arc_curve = &ret_inf_low,
                .axis_dir = Vec3.init(side * 0.22, 0.56, 0.80).norm(),
                .outward_hint = Vec3.init(-side * 0.28, 0.68, 0.68).norm(),
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .band_width = 0.0092,
                .thickness = 0.0010,
                .clearance_mm = 1.80,
                .nu = 12,
                .nv = 4,
            });

            // 7C. Medial Flexor Retinaculum (Laciniate Ligament: flush fibrous sheet from medial malleolus -> medial calcaneus!)
            const flex_orig = [_]Vec3{
                mmal.add(post.mul(0.002 * k)).add(up.mul(0.004 * k)),
                mmal.add(post.mul(0.003 * k)).add(down.mul(0.003 * k)),
            };
            const flex_ins = [_]Vec3{
                calc_med.add(up.mul(0.012 * k)).add(post.mul(0.006 * k)),
                calc_med.add(up.mul(0.003 * k)).add(ant.mul(0.003 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "ankle_flexor_retinaculum",
                .origin_curve = &flex_orig,
                .insert_curve = &flex_ins,
                .mid_bias = med.mul(0.0010 * k),
                .outward_hint = Vec3.init(-side * 0.92, -0.18, -0.34).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.3,
                .thickness = 0.0009,
                .nu = 6,
                .nv = 8,
            });

            // 7D. Lateral Fibular (Peroneal) Retinaculum (flush fibrous band from lateral malleolus -> lateral calcaneal wall!)
            const fib_ret_orig = [_]Vec3{
                lmal.add(post.mul(0.002 * k)).add(up.mul(0.004 * k)),
                lmal.add(post.mul(0.003 * k)).add(down.mul(0.003 * k)),
            };
            const fib_ret_ins = [_]Vec3{
                calc_lat.add(up.mul(0.012 * k)).add(post.mul(0.006 * k)),
                calc_lat.add(up.mul(0.003 * k)).add(ant.mul(0.002 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "ankle_fibular_retinaculum",
                .origin_curve = &fib_ret_orig,
                .insert_curve = &fib_ret_ins,
                .mid_bias = lat.mul(0.0010 * k),
                .outward_hint = Vec3.init(side * 0.94, -0.16, -0.30).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.3,
                .thickness = 0.0009,
                .nu = 6,
                .nv = 8,
            });

            // 7E. Medial Deltoid & Plantar Calcaneonavicular (Spring) Ligament Fan (radiating from medial malleolus -> navicular, sustentaculum & talus!)
            const delt_orig = [_]Vec3{
                mmal.add(ant.mul(0.0045 * k)).add(up.mul(0.0015 * k)),
                mmal,
                mmal.add(post.mul(0.0050 * k)).add(up.mul(0.0015 * k)),
            };
            const delt_ins = [_]Vec3{
                nav.add(up.mul(0.0045 * k)).add(post.mul(0.0035 * k)),
                sust_inf.add(up.mul(0.0055 * k)),
                sust_inf.add(up.mul(0.0075 * k)).add(post.mul(0.014 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "deltoid_ligament",
                .origin_curve = &delt_orig,
                .insert_curve = &delt_ins,
                .mid_bias = med.mul(0.0018 * k),
                .outward_hint = Vec3.init(-side * 0.96, 0.10, 0.22).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 0.9,
                .thickness = 0.0018,
                .nu = 8,
                .nv = 8,
            });
        }

        // =====================================================================
        // 8. INTRINSIC MUSCULATURE OF THE FOOT (Dorsal EHB/EDB, Medial Arch Abductor/Flexor Hallucis,
        //    Lateral Abductor Digiti Minimi, 4 Dorsal Interossei, FDB & Plantar Aponeurosis!)
        // =====================================================================

        // 8A. Extensor Hallucis Brevis & Extensor Digitorum Brevis (oblique crimson dorsal foot bellies from Sinus Tarsi deep to EDL tendons!)
        {
            const ehb_orig = sin_tar.add(ant.mul(0.004 * k)).add(down.mul(0.0015 * k));
            const ehb_ins = ms.lerpV(anc.mt_head_dorsal[si][0], anc.toe_distal_dorsal[si][0], 0.35);
            const ehb_wp = [_]Vec3{
                ms.lerpV(ehb_orig, anc.mt_base_dorsal[si][1], 0.55).add(up.mul(0.0022 * k)),
                ms.lerpV(anc.mt_base_dorsal[si][0], anc.mt_head_dorsal[si][0], 0.55).add(up.mul(0.0015 * k)).add(lat.mul(0.0020 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "extensor_hallucis_brevis",
                .origin = ehb_orig,
                .insert = ehb_ins,
                .waypoints = &ehb_wp,
                .outward_hint = Vec3.init(-side * 0.15, 0.94, 0.30).norm(),
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = foot_m,
                .part0 = foot_p,
                .bone_clearance_mm = 0.9,
                .tendon_r0 = 0.0036,
                .tendon_r1 = 0.0013,
                .tendon_flat0 = 0.48,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0080,
                .belly_h_out = 0.0046,
                .belly_h_in = 0.0028,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.68,
                .peak_t = 0.38,
                .pennation = .unipennate,
                .n_stations = 18,
                .n_radial = 10,
                .bio = bio_foot_intr,
            });

            // Extensor Digitorum Brevis fan (3 oblique crimson bellies across dorsolateral midfoot -> Digits 2, 3, 4!)
            const edb_orig = [_]Vec3{
                sin_tar.add(ant.mul(0.006 * k)),
                sin_tar.add(lat.mul(0.005 * k)).add(ant.mul(0.004 * k)).add(down.mul(0.002 * k)),
                sin_tar.add(lat.mul(0.009 * k)).add(ant.mul(0.002 * k)).add(down.mul(0.004 * k)),
            };
            const edb_ins = [_]Vec3{
                anc.mt_head_dorsal[si][1].add(lat.mul(0.0015 * k)),
                anc.mt_head_dorsal[si][2].add(lat.mul(0.0015 * k)),
                anc.mt_head_dorsal[si][3].add(lat.mul(0.0015 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "extensor_digitorum_brevis",
                .origin_curve = &edb_orig,
                .insert_curve = &edb_ins,
                .mid_bias = Vec3.init(side * 0.0015 * k, 0.0024 * k, 0.0),
                .outward_hint = Vec3.init(side * 0.34, 0.90, 0.26).norm(),
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = foot_m,
                .part0 = foot_p,
                .bone_clearance_mm = 0.9,
                .thickness_out = 0.0048,
                .thickness_in = 0.0026,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.74,
                .mtj_feather = 0.12,
                .peak_v = 0.40,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 12,
                .bio = bio_foot_intr,
            });
        }

        // 8B. Abductor Hallucis (tucked cleanly beneath plantar-medial arch under navicular/cuneiform/MT1 -> medial Hallux base!)
        {
            const abh_ins = anc.toe_prox_med_hallux[si];
            const abh_wp = [_]Vec3{
                ms.lerpV(calc_med, nav, 0.48).add(down.mul(0.0042 * k)).add(lat.mul(0.0022 * k)),
                cun1_med.add(down.mul(0.0048 * k)).add(lat.mul(0.0024 * k)),
                ms.lerpV(cun1_med, abh_ins, 0.60).add(down.mul(0.0032 * k)).add(lat.mul(0.0012 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "abductor_hallucis",
                .origin = calc_med,
                .insert = abh_ins,
                .waypoints = &abh_wp,
                .outward_hint = Vec3.init(-side * 0.52, -0.84, 0.14).norm(),
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = foot_m,
                .part0 = foot_p,
                .bone_clearance_mm = 0.8,
                .tendon_r0 = 0.0042,
                .tendon_r1 = 0.0016,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.52,
                .belly_w = 0.0056,
                .belly_h_out = 0.0040,
                .belly_h_in = 0.0032,
                .t_mtj0 = 0.12,
                .t_mtj1 = 0.64,
                .mtj_feather = 0.09,
                .peak_t = 0.36,
                .pennation = .unipennate,
                .n_stations = 22,
                .n_radial = 12,
                .bio = bio_foot_intr,
            });
        }

        // 8C. Flexor Hallucis Brevis (plantar cushion beneath 1st Metatarsal shaft -> Hallux sesamoids!)
        {
            const fhb_orig = mt1_pl.add(post.mul(0.012 * k));
            const fhb_ins = anc.mt_head_plantar[si][0];
            const fhb_wp = [_]Vec3{
                ms.lerpV(fhb_orig, fhb_ins, 0.52).add(down.mul(0.0028 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "flexor_hallucis_brevis",
                .origin = fhb_orig,
                .insert = fhb_ins,
                .waypoints = &fhb_wp,
                .outward_hint = Vec3.init(-side * 0.20, -0.98, 0.0).norm(),
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = foot_m,
                .part0 = foot_p,
                .bone_clearance_mm = 0.9,
                .tendon_r0 = 0.0040,
                .tendon_r1 = 0.0038,
                .tendon_flat0 = 0.52,
                .tendon_flat1 = 0.52,
                .belly_w = 0.0076,
                .belly_h_out = 0.0046,
                .belly_h_in = 0.0032,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.84,
                .peak_t = 0.52,
                .pennation = .bipennate,
                .n_stations = 14,
                .n_radial = 10,
                .bio = bio_foot_intr,
            });
        }

        // 8D. Abductor Digiti Minimi (tucked cleanly beneath plantar-lateral border of foot -> lateral 5th toe base!)
        {
            const abm_ins = anc.toe_prox_lat_minimi[si];
            const abm_wp = [_]Vec3{
                mt5.add(down.mul(0.0040 * k)).add(med.mul(0.0035 * k)),
                ms.lerpV(mt5, abm_ins, 0.55).add(down.mul(0.0028 * k)).add(med.mul(0.0020 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "abductor_digiti_minimi",
                .origin = calc_lat,
                .insert = abm_ins,
                .waypoints = &abm_wp,
                .outward_hint = Vec3.init(side * 0.42, -0.90, 0.06).norm(),
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = foot_m,
                .part0 = foot_p,
                .bone_clearance_mm = 0.8,
                .tendon_r0 = 0.0034,
                .tendon_r1 = 0.0014,
                .tendon_flat0 = 0.52,
                .tendon_flat1 = 0.52,
                .belly_w = 0.0046,
                .belly_h_out = 0.0032,
                .belly_h_in = 0.0026,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.72,
                .mtj_feather = 0.10,
                .peak_t = 0.40,
                .n_stations = 18,
                .n_radial = 10,
                .bio = bio_foot_intr,
            });
        }

        // 8E. Four Dorsal Interossei (filling the 4 intermetatarsal spaces cleanly for smooth sculpted instep planes!)
        {
            const dio_names = [4][]const u8{
                "foot_dorsal_interosseous_1",
                "foot_dorsal_interosseous_2",
                "foot_dorsal_interosseous_3",
                "foot_dorsal_interosseous_4",
            };
            for (0..4) |ii| {
                const b_a = anc.mt_base_dorsal[si][ii];
                const b_b = anc.mt_base_dorsal[si][ii + 1];
                const h_a = anc.mt_head_dorsal[si][ii];
                const h_b = anc.mt_head_dorsal[si][ii + 1];
                const dio_o = ms.lerpV(b_a, b_b, 0.50).add(down.mul(0.0030 * k));
                const dio_i = ms.lerpV(h_a, h_b, 0.50).add(down.mul(0.0025 * k));
                const dio_wp = [_]Vec3{
                    ms.lerpV(dio_o, dio_i, 0.50).add(up.mul(0.0008 * k)),
                };
                try mb.addSculptedMuscle(.{
                    .name = dio_names[ii],
                    .origin = dio_o,
                    .insert = dio_i,
                    .waypoints = &dio_wp,
                    .outward_hint = Vec3.init(side * 0.16, 0.96, 0.22).norm(),
                    .origin_part = foot_m,
                    .insert_part = foot_m,
                    .wrap_part = foot_m,
                    .part0 = foot_p,
                    .snap_origin = false,
                    .snap_insert = false,
                    .wrap_bone = false,
                    .tendon_r0 = 0.0024,
                    .tendon_r1 = 0.0018,
                    .tendon_flat0 = 0.55,
                    .tendon_flat1 = 0.55,
                    .belly_w = if (ii == 0) 0.0054 else 0.0042,
                    .belly_h_out = 0.0038,
                    .belly_h_in = 0.0032,
                    .t_mtj0 = 0.08,
                    .t_mtj1 = 0.86,
                    .peak_t = 0.48,
                    .pennation = .bipennate,
                    .n_stations = 12,
                    .n_radial = 8,
                    .bio = bio_foot_intr,
                });
            }
        }

        // 8F. Flexor Digitorum Brevis & Pearlescent Plantar Aponeurosis (supporting central plantar arch!)
        {
            const fdb_orig = [_]Vec3{
                calc_med.add(lat.mul(0.003 * k)),
                ms.lerpV(calc_med, calc_lat, 0.50).add(down.mul(0.001 * k)),
                calc_lat.add(med.mul(0.003 * k)),
            };
            const fdb_ins = [_]Vec3{
                anc.mt_head_plantar[si][1],
                anc.mt_head_plantar[si][2],
                anc.mt_head_plantar[si][3],
                anc.mt_head_plantar[si][4],
            };
            try mb.addMuscleSheet(.{
                .name = "flexor_digitorum_brevis",
                .origin_curve = &fdb_orig,
                .insert_curve = &fdb_ins,
                .mid_bias = down.mul(0.0025 * k),
                .outward_hint = down,
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = foot_m,
                .part0 = foot_p,
                .bone_clearance_mm = 1.0,
                .thickness_out = 0.0046,
                .thickness_in = 0.0028,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.72,
                .peak_v = 0.44,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 12,
                .bio = bio_foot_intr,
            });

            const pa_orig = [_]Vec3{
                calc_med.add(down.mul(0.0010 * k)),
                ms.lerpV(calc_med, calc_lat, 0.50).add(down.mul(0.0012 * k)),
                calc_lat.add(down.mul(0.0010 * k)),
            };
            const pa_ins = [_]Vec3{
                anc.mt_head_plantar[si][0].add(up.mul(0.0005 * k)),
                anc.mt_head_plantar[si][1].add(up.mul(0.0005 * k)),
                anc.mt_head_plantar[si][2].add(up.mul(0.0005 * k)),
                anc.mt_head_plantar[si][3].add(up.mul(0.0005 * k)),
                anc.mt_head_plantar[si][4].add(up.mul(0.0005 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "plantar_aponeurosis",
                .origin_curve = &pa_orig,
                .insert_curve = &pa_ins,
                .mid_bias = down.mul(0.0014 * k),
                .outward_hint = down,
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = foot_m,
                .part0 = foot_p,
                .snap_origin = false,
                .snap_insert = false,
                .wrap_bone = true,
                .bone_clearance_mm = 1.4,
                .thickness = 0.0011,
                .nu = 8,
                .nv = 10,
            });
        }
    }

    // Snapshot deep & mid leg musculature into fast BVH (~1.5ms)!
    var leg_deep = try mb.captureLayerSurface();
    defer leg_deep.deinit();

    // =========================================================================
    // PASS 2 (SUPERFICIAL DRAPED MUSCLES — DRAPED OVER `leg_deep` BVH!):
    //   Gluteus Maximus, TFL, Sartorius Ribbon, Spiral Achilles Tendon, Twin Gastrocnemius Heads!
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const leg_p = ba.legPart(side);
        const foot_p = ba.footPart(side);
        const leg_m = ba.legMask(side);
        const foot_m = ba.footMask(side);

        const lat = Vec3.init(side, 0, 0);
        const med = Vec3.init(-side, 0, 0);

        const gt = anc.greater_troch[si];
        const gtub = anc.gluteal_tub[si];
        const asis = anc.asis[si];
        const isch = anc.ischial_tub[si];
        const pes = anc.pes_anserinus[si];
        const fem_mc = anc.fem_med_condyle[si];
        const fem_lc = anc.fem_lat_condyle[si];
        const fem_me = anc.fem_med_epi[si];
        const mmal = anc.med_malleolus[si];
        const lmal = anc.lat_malleolus[si];
        const calc = anc.calcaneal_tub[si];
        const ank_mid = ms.lerpV(mmal, lmal, 0.48);

        const ach_high = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.58),
            ank_mid.y + 0.120 * k,
            ms.lerp(ank_mid.z, calc.z, 0.73),
        );
        const ach_upper = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.70),
            ank_mid.y + 0.068 * k,
            ms.lerp(ank_mid.z, calc.z, 0.69),
        );
        const ach_waist = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.82),
            ank_mid.y + 0.026 * k,
            ms.lerp(ank_mid.z, calc.z, 0.72),
        );
        const ach_flare = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.92),
            ank_mid.y + 0.002 * k,
            ms.lerp(ank_mid.z, calc.z, 0.84),
        );

        // 2A. Gluteus Maximus (rich 45-deg oblique classical dome smoothly feeding posterior IT Band, `ref_02`/`ref_05`!)
        {
            const gmax_orig = [_]Vec3{
                anc.iliac_crest[si][6].add(post.mul(0.002 * k)),
                anc.iliac_crest[si][7].add(post.mul(0.002 * k)),
                anc.iliac_crest[si][8].add(post.mul(0.002 * k)),
                anc.sacrum_crest[0].add(lat.mul(0.010 * k)),
                anc.sacrum_crest[1].add(lat.mul(0.009 * k)),
                anc.sacrum_crest[2].add(lat.mul(0.008 * k)),
                anc.sacrum_crest[3].add(lat.mul(0.008 * k)),
                isch.add(med.mul(0.006 * k)).add(up.mul(0.004 * k)),
            };
            const gmax_ins = [_]Vec3{
                gt.add(up.mul(0.004 * k)).add(post.mul(0.004 * k)).add(lat.mul(0.005 * k)),
                gt.add(down.mul(0.024 * k)).add(post.mul(0.003 * k)).add(lat.mul(0.007 * k)),
                gtub.add(up.mul(0.005 * k)).add(lat.mul(0.009 * k)),
                anc.linea_aspera[si][0].add(lat.mul(0.008 * k)),
                anc.linea_aspera[si][1].add(lat.mul(0.007 * k)),
            };
            const gmax_mid = [_]Vec3{
                ms.lerpV(gmax_orig[0], gmax_ins[0], 0.50).add(post.mul(0.031 * k)).add(lat.mul(0.016 * k)),
                ms.lerpV(gmax_orig[2], gmax_ins[1], 0.50).add(post.mul(0.045 * k)).add(lat.mul(0.016 * k)),
                ms.lerpV(gmax_orig[4], gmax_ins[2], 0.50).add(post.mul(0.053 * k)).add(lat.mul(0.012 * k)).add(down.mul(0.007 * k)),
                ms.lerpV(gmax_orig[6], gmax_ins[3], 0.50).add(post.mul(0.051 * k)).add(down.mul(0.021 * k)).add(lat.mul(0.008 * k)),
                isch.add(post.mul(0.043 * k)).add(down.mul(0.027 * k)).add(lat.mul(0.015 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "gluteus_maximus",
                .origin_curve = &gmax_orig,
                .mid_curve = &gmax_mid,
                .insert_curve = &gmax_ins,
                .outward_hint = Vec3.init(side * 0.34, -0.15, -0.93).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 2.2,
                .thickness_out = 0.0305,
                .thickness_in = 0.0110,
                .edge_thick = 0.0020,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.85,
                .mtj_feather = 0.14,
                .peak_v = 0.47,
                .fascicle_grooves = 6,
                .nu = 18,
                .nv = 20,
                .color_tone = 0.56,
                .epimysium = 0.18,
                .shader_pennation = 0.33,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.90,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .bio = .{
                    .pcsa_gain = 1.18,
                    .sex_gain = 0.08,
                    .concave_factor = 0.18,
                    .ptosis_gain = 0.70,
                    .anime_soften = 0.14,
                },
            });
        }

        // 2B. Tensor Fasciae Latae (TFL: plump teardrop feeding directly into upper anterior IT Band!)
        {
            const tfl_orig = asis.add(lat.mul(0.004 * k)).add(post.mul(0.007 * k));
            const tfl_ins = gt.add(down.mul(0.046 * k)).add(ant.mul(0.014 * k)).add(lat.mul(0.012 * k));
            const tfl_wp = [_]Vec3{
                ms.lerpV(tfl_orig, tfl_ins, 0.48).add(lat.mul(0.014 * k)).add(ant.mul(0.010 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "tensor_fasciae_latae",
                .origin = tfl_orig,
                .insert = tfl_ins,
                .waypoints = &tfl_wp,
                .outward_hint = Vec3.init(side * 0.78, 0.06, 0.62).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = false,
                .bone_clearance_mm = 2.0,
                .tendon_r0 = 0.0085,
                .tendon_r1 = 0.0115,
                .tendon_flat0 = 0.48,
                .tendon_flat1 = 0.34,
                .belly_w = 0.0225,
                .belly_h_out = 0.0144,
                .belly_h_in = 0.0080,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.74,
                .mtj_feather = 0.13,
                .peak_t = 0.42,
                .n_stations = 18,
                .n_radial = 12,
                .color_tone = 0.64,
                .epimysium = 0.14,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.85,
                .bio = .{
                    .pcsa_gain = 1.05,
                    .sex_gain = 0.14,
                    .concave_factor = 0.15,
                    .anime_soften = 0.12,
                },
            });
        }

        // 2C. Sartorius (graceful S-curve ribbon draped 100% FLUSH over Rectus Femoris & medial thigh, `ref_02`!)
        {
            const st_sart = 1.0 - 0.52 * sp.stylize_anime;
            const sart_wp = [_]Vec3{
                ms.lerpV(asis, anc.fem_shaft[si][1], 0.54).add(ant.mul(0.020 * k * st_sart)).add(lat.mul(0.004 * k)),
                clampMedial(anc.fem_shaft[si][2].add(med.mul(0.032 * k)).add(ant.mul(0.015 * k * st_sart)), side, 0.036 * k),
                clampMedial(anc.fem_shaft[si][4].add(med.mul(0.038 * k)).add(ant.mul(0.004 * k)), side, 0.032 * k),
                clampMedial(fem_me.add(med.mul(0.010 * k)).add(post.mul(0.012 * k)), side, 0.026 * k),
            };
            try mb.addSculptedMuscle(.{
                .name = "sartorius",
                .origin = asis.add(down.mul(0.003 * k)).add(ant.mul(0.002 * k)),
                .insert = pes.add(up.mul(0.004 * k)),
                .waypoints = &sart_wp,
                .outward_hint = Vec3.init(-side * 0.56, 0.0, 0.83).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .bone_clearance_mm = 1.8,
                .tendon_r0 = 0.0065,
                .tendon_r1 = 0.0058,
                .tendon_flat0 = 0.48,
                .tendon_flat1 = 0.42,
                .belly_w = 0.0164,
                .belly_h_out = 0.0078 * (0.68 + 0.32 * st_sart),
                .belly_h_in = 0.0050,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.85,
                .mtj_feather = 0.10,
                .peak_t = 0.44,
                .n_stations = 30,
                .n_radial = 14,
                .color_tone = 0.66,
                .epimysium = 0.10,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.85 * (0.55 + 0.45 * st_sart),
                .bio = .{
                    .pcsa_gain = 0.82,
                    .sex_gain = 0.12,
                    .anime_soften = 0.14,
                },
            });
        }

        // 2D. Soleus Central Core & Helically Spiraled Achilles Tendon (`ref_07` match, `record_tendon = .achilles`!)
        {
            const ach_orig = ms.lerpV(anc.soleal_line[si][0], anc.soleal_line[si][1], 0.50);
            const ach_wp = [_]Vec3{
                ms.lerpV(ach_orig, ach_high, 0.52).add(post.mul(0.0068 * k)),
                ach_high,
                ach_upper,
                ach_waist,
                ach_flare,
            };
            try mb.addSculptedMuscle(.{
                .name = "soleus_achilles",
                .origin = ach_orig,
                .insert = calc,
                .waypoints = &ach_wp,
                .outward_hint = post,
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0072,
                .tendon_r1 = 0.0066,
                .tendon_flat0 = 0.40,
                .tendon_flat1 = 0.58,
                .belly_w = 0.0190,
                .belly_h_out = 0.0108,
                .belly_h_in = 0.0100,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.46,
                .mtj_feather = 0.12,
                .mtj_v_skew = 0.08,
                .peak_t = 0.30,
                .twist_deg = side * 62.0, // iconic flat-to-twisted physiological Achilles spiral (`ref_07`)!
                .n_stations = 32,
                .n_radial = 16,
                .color_tone = 0.40,
                .epimysium = 0.22,
                .bio = .{
                    .pcsa_gain = 1.08,
                    .sex_gain = 0.14,
                    .anime_soften = 0.14,
                },
                .record_tendon = .achilles,
            });
        }

        // 2E. Gastrocnemius Medial & Lateral Heads (`ref_07` inverted-heart twin heads draped flush over Soleus!)
        {
            const gastro_flat: f32 = 0.30;
            const gm_ins = calc.add(med.mul(0.0004 * k)).add(up.mul(0.0018 * k));
            const gm_wp = [_]Vec3{
                ms.lerpV(fem_mc, ach_high, 0.34).add(post.mul(0.0105 * k)).add(med.mul(0.0035 * k)),
                ms.lerpV(fem_mc, ach_high, 0.72).add(post.mul(0.0085 * k)).add(med.mul(0.0020 * k)),
                ach_high.add(post.mul(0.0010 * k)).add(med.mul(0.0005 * k)),
                ach_upper.add(post.mul(0.0009 * k)).add(med.mul(0.0004 * k)),
                ach_waist.add(post.mul(0.0008 * k)).add(med.mul(0.0004 * k)),
                ach_flare.add(post.mul(0.0006 * k)).add(med.mul(0.0003 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "gastrocnemius_medial",
                .origin = fem_mc,
                .insert = gm_ins,
                .waypoints = &gm_wp,
                .outward_hint = Vec3.init(-side * 0.22, 0.0, -0.975).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0088,
                .tendon_r1 = 0.0056,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0262,
                .belly_h_out = 0.0190,
                .belly_h_in = 0.0135,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.53,
                .mtj_feather = 0.16,
                .mtj_v_skew = 0.08,
                .peak_t = 0.35,
                .pennation = .unipennate,
                .flatten_left = if (side < 0.0) gastro_flat else 0.0,
                .flatten_right = if (side > 0.0) gastro_flat else 0.0,
                .n_stations = 32,
                .n_radial = 16,
                .color_tone = 0.62,
                .epimysium = 0.16,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.85,
                .bio = .{
                    .pcsa_gain = 1.12,
                    .sex_gain = 0.15,
                    .concave_factor = 0.22,
                    .anime_soften = 0.16,
                },
            });

            const gl_ins = calc.add(lat.mul(0.0004 * k)).add(up.mul(0.0018 * k));
            const gl_wp = [_]Vec3{
                ms.lerpV(fem_lc, ach_high, 0.30).add(post.mul(0.0098 * k)).add(lat.mul(0.0035 * k)),
                ms.lerpV(fem_lc, ach_high, 0.68).add(post.mul(0.0075 * k)).add(lat.mul(0.0020 * k)),
                ach_high.add(post.mul(0.0010 * k)).add(lat.mul(0.0005 * k)),
                ach_upper.add(post.mul(0.0009 * k)).add(lat.mul(0.0004 * k)),
                ach_waist.add(post.mul(0.0008 * k)).add(lat.mul(0.0004 * k)),
                ach_flare.add(post.mul(0.0006 * k)).add(lat.mul(0.0003 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "gastrocnemius_lateral",
                .origin = fem_lc,
                .insert = gl_ins,
                .waypoints = &gl_wp,
                .outward_hint = Vec3.init(side * 0.25, 0.0, -0.968).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0082,
                .tendon_r1 = 0.0056,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0230,
                .belly_h_out = 0.0170,
                .belly_h_in = 0.0128,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.45,
                .mtj_feather = 0.16,
                .mtj_v_skew = 0.08,
                .peak_t = 0.26,
                .pennation = .unipennate,
                .flatten_left = if (side > 0.0) gastro_flat else 0.0,
                .flatten_right = if (side < 0.0) gastro_flat else 0.0,
                .n_stations = 32,
                .n_radial = 16,
                .color_tone = 0.54,
                .epimysium = 0.16,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.85,
                .bio = .{
                    .pcsa_gain = 1.10,
                    .sex_gain = 0.15,
                    .concave_factor = 0.22,
                    .anime_soften = 0.16,
                },
            });
        }
    }

    // Snapshot all leg muscles into fast BVH (~1.8ms) so IT Band & Knee Tendons drape 100% FLUSH!
    var leg_mid = try mb.captureLayerSurface();
    defer leg_mid.deinit();

    // =========================================================================
    // PASS 3 (SUPERFICIAL FASCIAL BANDS — DRAPED OVER `leg_mid` BVH!):
    //   Broad Pearlescent Iliotibial (IT) Band (`ref_02` signature!) + Clean Patella Knee Hierarchy!
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const leg_p = ba.legPart(side);
        const leg_m = ba.legMask(side);
        const lat = Vec3.init(side, 0, 0);
        const med = Vec3.init(-side, 0, 0);

        const gt = anc.greater_troch[si];
        const gerdy = anc.gerdy_tub[si];
        const pat_sup = anc.patella_sup[si];
        const pat_inf = anc.patella_inf[si];
        const pat_med = anc.patella_med[si];
        const pat_lat = anc.patella_lat[si];
        const tib_tub = anc.tibial_tub[si];

        // 3A. Broad Pearlescent Iliotibial (IT) Band (`ref_02` masterpiece!)
        //     Flared superior fan (~42mm) seamlessly uniting TFL anteriorly & Gluteus Maximus posteriorly,
        //     shrinkwrap-draped 100% flush onto Vastus Lateralis across atrophy (0.55) .. hypertrophy (1.55)!
        {
            const it_w_s: f32 = 1.0 - 0.28 * sp.stylize_anime;
            const it_orig_c = gt.add(up.mul(0.010 * k * it_w_s)).add(lat.mul(0.005 * k));
            const it_orig = [_]Vec3{
                it_orig_c.add(up.mul(0.007 * k * it_w_s)).add(ant.mul(0.020 * k * it_w_s)),
                it_orig_c.add(up.mul(0.004 * k * it_w_s)).add(ant.mul(0.010 * k * it_w_s)),
                it_orig_c.add(lat.mul(0.001 * k)),
                it_orig_c.add(down.mul(0.004 * k * it_w_s)).add(post.mul(0.011 * k * it_w_s)),
                it_orig_c.add(down.mul(0.008 * k * it_w_s)).add(post.mul(0.021 * k * it_w_s)),
            };
            const it_mid_c = anc.fem_shaft[si][2].add(lat.mul(0.026 * k * (0.85 + 0.15 * it_w_s))).add(ant.mul(0.001 * k));
            const it_mid = [_]Vec3{
                it_mid_c.add(ant.mul(0.016 * k * it_w_s)),
                it_mid_c.add(ant.mul(0.008 * k * it_w_s)).add(lat.mul(0.0015 * k)),
                it_mid_c.add(lat.mul(0.002 * k)),
                it_mid_c.add(post.mul(0.008 * k * it_w_s)).add(lat.mul(0.0015 * k)),
                it_mid_c.add(post.mul(0.016 * k * it_w_s)),
            };
            const it_ins = [_]Vec3{
                gerdy.add(ant.mul(0.0085 * k)).add(up.mul(0.003 * k)),
                gerdy.add(ant.mul(0.0042 * k)).add(up.mul(0.002 * k)),
                gerdy,
                gerdy.add(post.mul(0.0042 * k)).add(up.mul(0.001 * k)),
                gerdy.add(post.mul(0.0085 * k)).add(up.mul(0.002 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "iliotibial_band",
                .origin_curve = &it_orig,
                .mid_curve = &it_mid,
                .insert_curve = &it_ins,
                .outward_hint = Vec3.init(side * 0.98, 0.0, 0.14).norm(),
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .snap_origin = false,
                .snap_insert = true,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 1.6,
                .thickness = 0.0023 * (0.75 + 0.25 * it_w_s),
                .nu = 16,
                .nv = 26,
                .drape_surface = &leg_mid,
                .drape_clearance_mm = 1.95 * (0.55 + 0.45 * it_w_s),
                .pin_drape_v0 = false,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = true,
            });
        }

        // 3B. Refined Common Quadriceps Tendon Aponeurosis (stops crisply at superior patella rim, `ref_02`!)
        {
            const qt_top_c = ms.lerpV(anc.fem_shaft[si][4], pat_sup, 0.60).add(ant.mul(0.013 * k));
            const qt_orig = [_]Vec3{
                qt_top_c.add(med.mul(0.014 * k)).add(post.mul(0.003 * k)),
                qt_top_c.add(ant.mul(0.0015 * k)),
                qt_top_c.add(lat.mul(0.014 * k)).add(post.mul(0.003 * k)),
            };
            const qt_ins = [_]Vec3{
                pat_med.add(up.mul(0.008 * k)),
                pat_sup.add(up.mul(0.002 * k)),
                pat_lat.add(up.mul(0.008 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "quadriceps_tendon_aponeurosis",
                .origin_curve = &qt_orig,
                .insert_curve = &qt_ins,
                .mid_bias = ant.mul(0.0020 * k),
                .outward_hint = ant,
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .snap_origin = false,
                .snap_insert = true,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 1.3,
                .thickness = 0.0020,
                .nu = 8,
                .nv = 8,
                .drape_surface = &leg_mid,
                .drape_clearance_mm = 0.60,
                .pin_drape_v0 = false,
                .pin_drape_v1 = true,
            });
        }

        // 3C. Clean Sculpted Patellar Ligament (leaves ivory Patella clearly visible above -> tibial_tub, `record_tendon = .patellar`)
        {
            const pat_hw = 0.0112 * k;
            const pat_o = [_]Vec3{
                pat_inf.add(up.mul(0.002 * k)).add(med.mul(pat_hw)),
                pat_inf.add(up.mul(0.001 * k)),
                pat_inf.add(up.mul(0.002 * k)).add(lat.mul(pat_hw)),
            };
            const pat_i = [_]Vec3{
                tib_tub.add(med.mul(pat_hw * 0.92)),
                tib_tub,
                tib_tub.add(lat.mul(pat_hw * 0.92)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "patellar_ligament",
                .origin_curve = &pat_o,
                .insert_curve = &pat_i,
                .mid_bias = ant.mul(0.0022 * k),
                .outward_hint = ant,
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.25,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 1.2,
                .thickness = 0.0038,
                .nu = 8,
                .nv = 10,
                .record_tendon = .patellar,
            });
        }
    }
}
