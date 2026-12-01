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

        // 1A. Gluteus Medius (sleek contoured lateral fan seated FLUSH along the S-curved iliac crest -> greater trochanter;
        //     ZERO "shoulder-pad / ear" lateral bulge & ZERO bare posterior iliac wing gap!)
        {
            const gmed_orig = [_]Vec3{
                ms.lerpV(anc.iliac_crest[si][0], anc.iliac_crest[si][1], 0.35).add(down.mul(0.002 * k)),
                anc.iliac_crest[si][1].add(down.mul(0.002 * k)),
                anc.iliac_crest[si][2].add(down.mul(0.0015 * k)),
                anc.iliac_crest[si][3].add(down.mul(0.0015 * k)),
                anc.iliac_crest[si][4].add(down.mul(0.0015 * k)),
                anc.iliac_crest[si][5].add(down.mul(0.0015 * k)),
                anc.iliac_crest[si][6].add(down.mul(0.0015 * k)),
                anc.iliac_crest[si][7].add(down.mul(0.002 * k)),
                anc.iliac_crest[si][8].add(down.mul(0.0025 * k)),
            };
            const gmed_mid = [_]Vec3{
                anc.gluteal_ilium_arc[si][0].add(lat.mul(0.0050 * k)).add(ant.mul(0.0025 * k)),
                anc.gluteal_ilium_arc[si][1].add(lat.mul(0.0068 * k)).add(ant.mul(0.001 * k)),
                anc.gluteal_ilium_arc[si][2].add(lat.mul(0.0072 * k)).add(post.mul(0.002 * k)),
                anc.gluteal_ilium_arc[si][3].add(lat.mul(0.0058 * k)).add(post.mul(0.006 * k)),
                anc.gluteal_ilium_arc[si][4].add(lat.mul(0.0038 * k)).add(post.mul(0.009 * k)),
            };
            const gmed_ins = [_]Vec3{
                gt.add(up.mul(0.006 * k)).add(ant.mul(0.009 * k)),
                gt.add(up.mul(0.009 * k)).add(lat.mul(0.001 * k)),
                gt.add(up.mul(0.004 * k)).add(post.mul(0.009 * k)),
            };
            const gmed_thick_u = [_]f32{ 0.72, 0.90, 1.00, 0.96, 0.84 };
            try mb.addMuscleSheet(.{
                .name = "gluteus_medius",
                .origin_curve = &gmed_orig,
                .mid_curve = &gmed_mid,
                .insert_curve = &gmed_ins,
                .outward_hint = Vec3.init(side * 0.86, 0.14, -0.32).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.2,
                .thickness_out = 0.0114,
                .thickness_in = 0.0058,
                .edge_thick = 0.0014,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.86,
                .mtj_feather = 0.10,
                .thick_u_curve = &gmed_thick_u,
                .peak_v = 0.44,
                .fascicle_grooves = 4,
                .nu = 16,
                .nv = 16,
                .color_tone = 0.54,
                .epimysium = 0.20,
                .shader_pennation = 0.33,
                .bio = .{
                    .pcsa_gain = 0.92,
                    .sex_gain = 0.08,
                    .concave_factor = 0.20,
                    .anime_soften = 0.12,
                },
            });
        }

        // 1B. Gluteus Maximus Deep Cushion & Inferior Gluteal Fold Foundation
        //     Restrained sculpted foundation beneath superficial Gluteus Maximus (prevents double-stack side bump!).
        {
            const gdeep_orig = [_]Vec3{
                anc.sacrum_crest[0].add(lat.mul(0.014 * k)),
                anc.sacrum_crest[1].add(lat.mul(0.011 * k)),
                anc.sacrum_crest[2].add(lat.mul(0.010 * k)),
                anc.sacrum_crest[3].add(lat.mul(0.009 * k)),
                isch.add(med.mul(0.003 * k)).add(post.mul(0.003 * k)),
            };
            const gdeep_ins = [_]Vec3{
                gtub.add(up.mul(0.010 * k)).add(lat.mul(0.002 * k)),
                gtub.add(lat.mul(0.001 * k)),
                anc.linea_aspera[si][0].add(lat.mul(0.003 * k)),
                anc.linea_aspera[si][1].add(lat.mul(0.003 * k)),
            };
            const gdeep_mid = [_]Vec3{
                ms.lerpV(gdeep_orig[0], gdeep_ins[0], 0.50).add(post.mul(0.015 * k)).add(lat.mul(0.003 * k)),
                ms.lerpV(gdeep_orig[1], gdeep_ins[1], 0.50).add(post.mul(0.018 * k)).add(down.mul(0.003 * k)),
                ms.lerpV(gdeep_orig[2], gdeep_ins[2], 0.50).add(post.mul(0.019 * k)).add(down.mul(0.008 * k)),
                isch.add(post.mul(0.018 * k)).add(down.mul(0.012 * k)).add(lat.mul(0.010 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "gluteus_maximus_deep",
                .origin_curve = &gdeep_orig,
                .mid_curve = &gdeep_mid,
                .insert_curve = &gdeep_ins,
                .outward_hint = Vec3.init(side * 0.22, -0.20, -0.95).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.5,
                .thickness_out = 0.0135,
                .thickness_in = 0.0075,
                .edge_thick = 0.0016,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.87,
                .mtj_feather = 0.10,
                .peak_v = 0.46,
                .fascicle_grooves = 3,
                .nu = 12,
                .nv = 14,
                .color_tone = 0.34,
                .epimysium = 0.14,
                .bio = .{
                    .pcsa_gain = 1.00,
                    .sex_gain = 0.04,
                    .ptosis_gain = 0.55,
                    .anime_soften = 0.14,
                },
            });
        }

        // 1E. Vastus Lateralis (largest quadriceps head: iconic HIGH lateral sweeping bow vs lower VMO teardrop!)
        {
            const vl_orig = [_]Vec3{
                gt.add(down.mul(0.014 * k)).add(ant.mul(0.007 * k)),
                anc.linea_aspera[si][0].add(lat.mul(0.007 * k)),
                anc.linea_aspera[si][1].add(lat.mul(0.007 * k)),
                anc.linea_aspera[si][2].add(lat.mul(0.007 * k)),
                anc.linea_aspera[si][3].add(lat.mul(0.007 * k)),
                anc.linea_aspera[si][4].add(lat.mul(0.008 * k)),
                anc.linea_aspera[si][5].add(lat.mul(0.009 * k)),
            };
            const vl_ins = [_]Vec3{
                ms.lerpV(anc.fem_shaft[si][3], pat_sup, 0.66).add(lat.mul(0.011 * k)),
                pat_sup.add(lat.mul(0.011 * k)),
                pat_lat.add(up.mul(0.007 * k)),
                pat_lat.add(down.mul(0.002 * k)),
            };
            const vl_mid = [_]Vec3{
                anc.fem_shaft[si][0].add(lat.mul(0.022 * k)).add(ant.mul(0.006 * k)),
                anc.fem_shaft[si][1].add(lat.mul(0.027 * k)).add(ant.mul(0.007 * k)),
                anc.fem_shaft[si][2].add(lat.mul(0.026 * k)).add(ant.mul(0.006 * k)),
                anc.fem_shaft[si][3].add(lat.mul(0.022 * k)).add(ant.mul(0.007 * k)),
                anc.fem_shaft[si][4].add(lat.mul(0.018 * k)).add(ant.mul(0.007 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "vastus_lateralis",
                .origin_curve = &vl_orig,
                .mid_curve = &vl_mid,
                .insert_curve = &vl_ins,
                .outward_hint = Vec3.init(side * 0.80, 0.0, 0.60).norm(),
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.5,
                .thickness_out = 0.0225,
                .thickness_in = 0.0105,
                .edge_thick = 0.0016,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.86,
                .mtj_feather = 0.11,
                .peak_v = 0.39,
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
                .tendon_r1 = 0.015,
                .tendon_flat0 = 0.45,
                .tendon_flat1 = 0.28,
                .belly_w = 0.025,
                .belly_h_out = 0.012,
                .belly_h_in = 0.007,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.78,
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

        // 2B. Rectus Femoris (iconic bipennate anterior strap: AIIS -> sleek flat quadriceps tendon -> patella_sup)
        {
            const rf_wp = [_]Vec3{
                anc.fem_shaft[si][1].add(ant.mul(0.018 * k)).add(lat.mul(0.002 * k)),
                anc.fem_shaft[si][2].add(ant.mul(0.021 * k)),
                anc.fem_shaft[si][4].add(ant.mul(0.013 * k)),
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
                .origin_outward_mm = 0.22,
                .insert_outward_mm = 0.22,
                .bone_clearance_mm = 1.8,
                .tendon_r0 = 0.0078,
                .tendon_r1 = 0.0138, // tapered smooth quadriceps tendon seating onto rounded shield patella
                .tendon_flat0 = 0.62,
                .tendon_flat1 = 0.25,
                .belly_w = 0.0285,
                .belly_h_out = 0.0205,
                .belly_h_in = 0.0120,
                .t_mtj0 = 0.11,
                .t_mtj1 = 0.74,
                .mtj_feather = 0.13,
                .mtj_v_skew = 0.04,
                .peak_t = 0.40,
                .pennation = .bipennate,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.66,
                .epimysium = 0.14,
                .bio = rf_bio,
            });
        }

        // 2C. Vastus Medialis / VMO (iconic full low distal oblique teardrop hugging medial patellar rim!)
        {
            const vmo_orig = anc.linea_aspera[si][0].add(med.mul(0.006 * k)).add(down.mul(0.014 * k));
            const vmo_wp = [_]Vec3{
                clampMedial(anc.fem_shaft[si][2].add(med.mul(0.013 * k)).add(ant.mul(0.008 * k)), side, 0.036 * k),
                clampMedial(anc.fem_shaft[si][4].add(med.mul(0.016 * k)).add(ant.mul(0.011 * k)), side, 0.033 * k),
                clampMedial(ms.lerpV(anc.fem_shaft[si][5], pat_med, 0.62).add(med.mul(0.012 * k)).add(ant.mul(0.011 * k)), side, 0.028 * k),
                clampMedial(pat_med.add(up.mul(0.015 * k)).add(med.mul(0.007 * k)).add(ant.mul(0.005 * k)), side, 0.026 * k),
            };
            try mb.addSculptedMuscle(.{
                .name = "vastus_medialis_vmo",
                .origin = vmo_orig,
                .insert = pat_med.add(up.mul(0.002 * k)),
                .waypoints = &vmo_wp,
                .outward_hint = Vec3.init(-side * 0.44, 0.0, 0.90).norm(),
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .origin_outward_mm = 0.22,
                .insert_outward_mm = 0.22,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0085,
                .tendon_r1 = 0.0118,
                .tendon_flat0 = 0.48,
                .tendon_flat1 = 0.34,
                .belly_w = 0.0258,
                .belly_h_out = 0.0205,
                .belly_h_in = 0.0115,
                .t_mtj0 = 0.12,
                .t_mtj1 = 0.92, // lush crimson oblique teardrop reaches right down to medial patellar border!
                .mtj_feather = 0.08,
                .peak_t = 0.78,
                .pennation = .unipennate,
                .flatten_left = if (side > 0.0) 0.16 else 0.0,
                .flatten_right = if (side < 0.0) 0.16 else 0.0,
                .n_stations = 26,
                .n_radial = 16,
                .color_tone = 0.60,
                .epimysium = 0.12,
                .bio = .{
                    .pcsa_gain = 1.20,
                    .sex_gain = 0.15,
                    .concave_factor = 0.22,
                    .anime_soften = 0.12,
                },
            });
        }

        // =====================================================================
        // 3. MEDIAL THIGH & FEMORAL TRIANGLE (Iliopsoas, Pectineus, Adductor Brevis/Longus/Magnus, Gracilis)
        // =====================================================================

        // 3A-1. Iliopsoas (lateral floor of femoral triangle: iliac fossa/iliopubic eminence -> lesser trochanter!)
        {
            const ilio_orig = ms.lerpV(aiis, anc.acetabulum_sup[si], 0.56).add(med.mul(0.012 * k)).add(up.mul(0.006 * k));
            const ilio_wp = [_]Vec3{
                ms.lerpV(ilio_orig, ltroch, 0.42).add(ant.mul(0.014 * k)).add(med.mul(0.003 * k)),
                ms.lerpV(ilio_orig, ltroch, 0.76).add(ant.mul(0.009 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "iliopsoas",
                .origin = ilio_orig,
                .insert = ltroch,
                .waypoints = &ilio_wp,
                .outward_hint = Vec3.init(-side * 0.12, 0.0, 0.99).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0130,
                .tendon_r1 = 0.0085,
                .tendon_flat0 = 0.46,
                .tendon_flat1 = 0.54,
                .belly_w = 0.0235,
                .belly_h_out = 0.0145,
                .belly_h_in = 0.0085,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.80,
                .peak_t = 0.42,
                .n_stations = 16,
                .n_radial = 12,
                .color_tone = 0.48,
                .epimysium = 0.14,
                .bio = .{
                    .pcsa_gain = 0.94,
                    .sex_gain = 0.12,
                    .anime_soften = 0.12,
                },
            });
        }

        // 3A-2. Pectineus (broad flat quadrilateral sheet spanning superior pubic ramus -> pectineal line below lesser trochanter,
        //       sealing the upper-medial femoral triangle gap cleanly in BOTH male & wide female pelvis!)
        {
            const pect_orig = [_]Vec3{
                clampMedial(pub_c.add(lat.mul(0.004 * k)).add(up.mul(0.001 * k)), side, 0.016 * k),
                ms.lerpV(pub_c, anc.acetabulum_sup[si], 0.36).add(ant.mul(0.004 * k)),
                ms.lerpV(pub_c, anc.acetabulum_sup[si], 0.68).add(ant.mul(0.003 * k)),
            };
            const pect_ins = [_]Vec3{
                anc.linea_aspera[si][0].add(med.mul(0.005 * k)).add(up.mul(0.008 * k)),
                ms.lerpV(ltroch, anc.linea_aspera[si][0], 0.45).add(med.mul(0.004 * k)),
                ltroch.add(down.mul(0.006 * k)).add(ant.mul(0.002 * k)),
            };
            const pect_mid = [_]Vec3{
                clampMedial(ms.lerpV(pect_orig[0], pect_ins[0], 0.48).add(ant.mul(0.014 * k)), side, 0.022 * k),
                ms.lerpV(pect_orig[1], pect_ins[1], 0.48).add(ant.mul(0.015 * k)),
                ms.lerpV(pect_orig[2], pect_ins[2], 0.48).add(ant.mul(0.014 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "pectineus",
                .origin_curve = &pect_orig,
                .mid_curve = &pect_mid,
                .insert_curve = &pect_ins,
                .outward_hint = Vec3.init(-side * 0.24, 0.0, 0.97).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.4,
                .thickness_out = 0.0125,
                .thickness_in = 0.0085,
                .edge_thick = 0.0016,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.86,
                .peak_v = 0.46,
                .fascicle_grooves = 2,
                .nu = 10,
                .nv = 12,
                .color_tone = 0.56,
                .epimysium = 0.14,
                .bio = .{
                    .pcsa_gain = 0.96,
                    .sex_gain = 0.12,
                    .anime_soften = 0.12,
                },
            });
        }

        // 3A-3. Adductor Brevis (deep triangular fan beneath Pectineus & Adductor Longus -> seals upper medial thigh gap!)
        {
            const ab_orig = [_]Vec3{
                clampMedial(pub_c.add(down.mul(0.006 * k)), side, 0.015 * k),
                clampMedial(ms.lerpV(pub_c, pub_r, 0.55), side, 0.015 * k),
                clampMedial(pub_r.add(ant.mul(0.003 * k)), side, 0.016 * k),
            };
            const ab_ins = [_]Vec3{
                anc.linea_aspera[si][0].add(med.mul(0.005 * k)),
                anc.linea_aspera[si][1].add(med.mul(0.005 * k)),
                anc.linea_aspera[si][2].add(med.mul(0.005 * k)),
            };
            const ab_mid = [_]Vec3{
                clampMedial(ms.lerpV(ab_orig[0], ab_ins[0], 0.46).add(ant.mul(0.011 * k)).add(med.mul(0.008 * k)), side, 0.022 * k),
                clampMedial(ms.lerpV(ab_orig[1], ab_ins[1], 0.48).add(ant.mul(0.008 * k)).add(med.mul(0.012 * k)), side, 0.023 * k),
                clampMedial(ms.lerpV(ab_orig[2], ab_ins[2], 0.48).add(ant.mul(0.004 * k)).add(med.mul(0.014 * k)), side, 0.025 * k),
            };
            try mb.addMuscleSheet(.{
                .name = "adductor_brevis",
                .origin_curve = &ab_orig,
                .mid_curve = &ab_mid,
                .insert_curve = &ab_ins,
                .outward_hint = Vec3.init(-side * 0.54, 0.0, 0.84).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.4,
                .thickness_out = 0.0140,
                .thickness_in = 0.0095,
                .edge_thick = 0.0016,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.84,
                .peak_v = 0.46,
                .fascicle_grooves = 2,
                .nu = 10,
                .nv = 12,
                .color_tone = 0.42,
                .epimysium = 0.14,
                .bio = .{
                    .pcsa_gain = 1.00,
                    .sex_gain = 0.12,
                    .anime_soften = 0.12,
                },
            });
        }

        // 3B. Adductor Magnus (broad deep medial-posterior fan filling medial thigh compartment safely away from x=0)
        {
            const am_orig = [_]Vec3{
                clampMedial(pub_r.add(down.mul(0.001 * k)), side, 0.015 * k),
                clampMedial(ms.lerpV(pub_r, isch, 0.50), side, 0.019 * k),
                clampMedial(isch.add(ant.mul(0.005 * k)), side, 0.023 * k),
            };
            const am_ins = [_]Vec3{
                anc.linea_aspera[si][0].add(med.mul(0.005 * k)),
                anc.linea_aspera[si][2].add(med.mul(0.005 * k)),
                anc.linea_aspera[si][4].add(med.mul(0.006 * k)),
                anc.linea_aspera[si][5].add(med.mul(0.006 * k)),
            };
            const am_mid = [_]Vec3{
                clampMedial(ms.lerpV(am_orig[0], am_ins[0], 0.46).add(med.mul(0.016 * k)).add(ant.mul(0.005 * k)), side, 0.023 * k),
                clampMedial(ms.lerpV(am_orig[1], am_ins[1], 0.48).add(med.mul(0.018 * k)).add(post.mul(0.002 * k)), side, 0.026 * k),
                clampMedial(ms.lerpV(am_orig[2], am_ins[2], 0.48).add(med.mul(0.015 * k)).add(post.mul(0.009 * k)), side, 0.030 * k),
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
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.5,
                .thickness_out = 0.0190,
                .thickness_in = 0.0115,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.84,
                .peak_v = 0.42,
                .fascicle_grooves = 3,
                .nu = 14,
                .nv = 16,
                .bio = .{
                    .pcsa_gain = 1.08,
                    .sex_gain = 0.12,
                    .concave_factor = 0.18,
                    .anime_soften = 0.12,
                },
            });
        }

        // 3C. Adductor Longus (full anterior-medial thigh triangle from pubic_crest -> mid linea_aspera)
        {
            const al_orig = clampMedial(pub_c.add(lat.mul(0.002 * k)).add(down.mul(0.003 * k)), side, 0.015 * k);
            const al_ins = anc.linea_aspera[si][2].add(med.mul(0.005 * k));
            const al_wp = [_]Vec3{
                clampMedial(ms.lerpV(al_orig, al_ins, 0.34).add(ant.mul(0.017 * k)).add(med.mul(0.005 * k)), side, 0.022 * k),
                clampMedial(ms.lerpV(al_orig, al_ins, 0.70).add(ant.mul(0.014 * k)).add(med.mul(0.006 * k)), side, 0.030 * k),
            };
            try mb.addSculptedMuscle(.{
                .name = "adductor_longus",
                .origin = al_orig,
                .insert = al_ins,
                .waypoints = &al_wp,
                .outward_hint = Vec3.init(-side * 0.44, 0.0, 0.90).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0102,
                .tendon_r1 = 0.0150,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.42,
                .belly_w = 0.0245,
                .belly_h_out = 0.0160,
                .belly_h_in = 0.0100,
                .t_mtj0 = 0.11,
                .t_mtj1 = 0.85,
                .peak_t = 0.50,
                .n_stations = 18,
                .n_radial = 14,
                .bio = .{
                    .pcsa_gain = 1.06,
                    .sex_gain = 0.14,
                    .concave_factor = 0.18,
                    .anime_soften = 0.12,
                },
            });
        }

        // 3D. Gracilis (slender flat innermost strap: pubic_ramus_inf -> Pes Anserinus, snug at knee & clear of x=0!)
        {
            const grac_orig = clampMedial(pub_r.add(down.mul(0.002 * k)), side, 0.016 * k);
            const grac_ins = pes.add(down.mul(0.004 * k));
            const grac_wp = [_]Vec3{
                clampMedial(anc.fem_shaft[si][0].add(med.mul(0.044 * k)).add(ant.mul(0.002 * k)), side, 0.020 * k),
                clampMedial(anc.fem_shaft[si][2].add(med.mul(0.040 * k)).add(post.mul(0.004 * k)), side, 0.025 * k),
                clampMedial(anc.fem_shaft[si][4].add(med.mul(0.032 * k)).add(post.mul(0.008 * k)), side, 0.028 * k),
                clampMedial(fem_me.add(med.mul(0.004 * k)).add(post.mul(0.012 * k)), side, 0.024 * k),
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
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.2,
                .tendon_r0 = 0.0080,
                .tendon_r1 = 0.0038,
                .tendon_flat0 = 0.42,
                .tendon_flat1 = 0.60,
                .belly_w = 0.0170,
                .belly_h_out = 0.0076,
                .belly_h_in = 0.0056,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.74,
                .mtj_feather = 0.10,
                .peak_t = 0.34,
                .n_stations = 24,
                .n_radial = 12,
                .flatten_left = 0.16,
                .flatten_right = 0.16,
                .color_tone = 0.58,
                .epimysium = 0.14,
                .bio = .{
                    .pcsa_gain = 0.86,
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

        // 4D. Semitendinosus (superficial medial hamstring: high belly + crisp slender cord tendon -> snug Pes Anserinus!)
        {
            const st_orig = isch.add(med.mul(0.004 * k));
            const st_ins = pes.add(down.mul(0.009 * k));
            const st_wp = [_]Vec3{
                clampMedial(anc.linea_aspera[si][1].add(post.mul(0.027 * k)).add(med.mul(0.016 * k)), side, 0.028 * k),
                clampMedial(anc.linea_aspera[si][3].add(post.mul(0.024 * k)).add(med.mul(0.024 * k)), side, 0.028 * k),
                fem_mc.add(med.mul(0.010 * k)).add(post.mul(0.008 * k)).add(up.mul(0.004 * k)),
                tib_mp.add(med.mul(0.008 * k)).add(ant.mul(0.005 * k)),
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
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.2,
                .tendon_r0 = 0.0080,
                .tendon_r1 = 0.0038,
                .tendon_flat0 = 0.72,
                .tendon_flat1 = 0.76, // crisp slender cord tendon hugging medial tibial condyle!
                .belly_w = 0.0185,
                .belly_h_out = 0.0145,
                .belly_h_in = 0.0095,
                .t_mtj0 = 0.10,
                .t_mtj1 = 0.66, // iconic long distal cord tendon!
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
        // 5. POSTERIOR CRURAL COMPARTMENT (Popliteus + Flush Deep Flexors -> Bedded Soleus -> Concave Achilles -> Asymmetric Gastrocnemius!)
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
        // Sculpted C2 anteriorly-concave Achilles waist (`02_muscles/leg_foot/calf_foot_lateral_profile.jpg` match!):
        // Gently dips anteriorly above the ankle (eliminating floating vertical cable gap) before flaring smoothly onto Calcaneus!
        const ach_waist = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.76),
            ank_mid.y + 0.032 * k,
            ms.lerp(ank_mid.z, calc.z, 0.46),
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
                .tendon_r1 = 0.0021,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.62,
                .belly_w = 0.0145,
                .belly_h_out = 0.0086,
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
                anc.soleal_line[si][2].add(med.mul(0.004 * k)).add(post.mul(0.0020 * k)),
                ms.lerpV(anc.soleal_line[si][2], mal_sulc, 0.54).add(post.mul(0.0034 * k)).add(med.mul(0.0025 * k)),
                mal_sulc.add(up.mul(0.024 * k)).add(post.mul(0.0034 * k)).add(med.mul(0.0014 * k)),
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
                .tendon_r1 = 0.0019,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.66,
                .belly_w = 0.0132,
                .belly_h_out = 0.0082,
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
                .tendon_r1 = 0.0020,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.70,
                .belly_w = 0.0172,
                .belly_h_out = 0.0118,
                .belly_h_in = 0.0088,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.75,
                .mtj_feather = 0.08,
                .peak_t = 0.52,
                .pennation = .bipennate,
                .n_stations = 28,
                .n_radial = 12,
                .bio = .{ .pcsa_gain = 0.88, .sex_gain = 0.12, .anime_soften = 0.14 },
            });
        }

        // 5D. Soleus Broad Deep Belly & Sheet (robust peeking medial & lateral shoulders tapering seamlessly into concave Achilles!)
        {
            const sol_low = ach_waist.add(up.mul(0.005 * k)).add(ant.mul(0.0028 * k));
            const sol_orig = [_]Vec3{
                fib_h.add(post.mul(0.002 * k)),
                anc.fibula_shaft[si][0].add(post.mul(0.002 * k)),
                anc.soleal_line[si][0],
                anc.soleal_line[si][1],
                anc.soleal_line[si][2].add(med.mul(0.007 * k)),
            };
            const sol_ins = [_]Vec3{
                sol_low.add(lat.mul(0.0100 * k)).add(ant.mul(0.0026 * k)),
                sol_low,
                sol_low.add(med.mul(0.0132 * k)).add(ant.mul(0.0038 * k)),
            };
            const sol_mid = [_]Vec3{
                anc.fibula_shaft[si][2].add(post.mul(0.0105 * k)).add(lat.mul(0.0105 * k)),
                ms.lerpV(anc.soleal_line[si][1], sol_low, 0.52).add(post.mul(0.0080 * k)),
                ms.lerpV(anc.soleal_line[si][2], mal_sulc, 0.48).add(post.mul(0.0135 * k)).add(med.mul(0.0130 * k)),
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
                .thickness_out = 0.0142,
                .thickness_in = 0.0148,
                .edge_thick = 0.0024,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.91, // deep crimson Soleus fibers flow smoothly down right into the concave Achilles waist!
                .mtj_feather = 0.11,
                .mtj1_center_boost = 0.06,
                .peak_v = 0.56,
                .fascicle_grooves = 5,
                .nu = 18,
                .nv = 22,
                .color_tone = 0.38,
                .epimysium = 0.24,
                .shader_pennation = 0.66, // bipennate broad Soleus bed matching `ref_07`!
                .bio = .{
                    .pcsa_gain = 1.10,
                    .sex_gain = 0.14,
                    .concave_factor = 0.18,
                    .anime_soften = 0.14,
                },
            });
        }

        // (Achilles Spiral Core, Gastrocnemius Twin Heads & Ankle Retinacula moved to Pass 2 to drape cleanly over `leg_deep`!)

        // =====================================================================
        // 6. ANTERIOR & LATERAL CRURAL COMPARTMENTS (TA + EHL + Clean 4-Slip EDL + Parallel Fibularis Longus/Brevis!)
        // =====================================================================

        // 6A. Tibialis Anterior (hugs lateral tibial face flush leaving sharp S-curved shin crest subcutaneous -> medial cuneiform!)
        {
            const ta_orig = ms.lerpV(gerdy, anc.tibia_lat_face[si][0], 0.52);
            const ta_wp = [_]Vec3{
                anc.tibia_lat_face[si][1].add(lat.mul(0.0045 * k)).add(ant.mul(0.0068 * k)),
                anc.tibia_lat_face[si][3].add(lat.mul(0.0022 * k)).add(ant.mul(0.0056 * k)),
                ank_a.add(up.mul(0.036 * k)).add(med.mul(0.0050 * k)).add(ant.mul(0.0032 * k)),
                ank_a.add(med.mul(0.0088 * k)).add(ant.mul(0.0024 * k)),
                nav.add(up.mul(0.0075 * k)).add(ant.mul(0.0045 * k)).add(med.mul(0.0012 * k)),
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
                .bone_clearance_mm = 0.7,
                .tendon_r0 = 0.0078,
                .tendon_r1 = 0.0029,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.54,
                .belly_w = 0.0150,
                .belly_h_out = 0.0126,
                .belly_h_in = 0.0094,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.67,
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

        // 6B. Extensor Hallucis Longus (EHL: mid-anterior fibula -> retinaculum middle pulley -> glides cleanly ABOVE EHB along MT1 to Hallux!)
        {
            const ehl_orig = ms.lerpV(anc.fibula_shaft[si][1], anc.tibia_lat_face[si][1], 0.38).add(ant.mul(0.003 * k));
            const ehl_ins = anc.toe_distal_dorsal[si][0];
            const ehl_wp = [_]Vec3{
                ms.lerpV(anc.fibula_shaft[si][2], anc.tibia_lat_face[si][2], 0.50).add(ant.mul(0.0068 * k)),
                ank_a.add(med.mul(0.0020 * k)).add(ant.mul(0.0025 * k)),
                anc.mt_base_dorsal[si][0].add(up.mul(0.0036 * k)),
                anc.mt_head_dorsal[si][0].add(up.mul(0.0020 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "extensor_hallucis_longus",
                .origin = ehl_orig,
                .insert = ehl_ins,
                .waypoints = &ehl_wp,
                .outward_hint = Vec3.init(side * 0.14, 0.68, 0.72).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.8,
                .tendon_r0 = 0.0044,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.54,
                .tendon_flat1 = 0.54,
                .belly_w = 0.0098,
                .belly_h_out = 0.0072,
                .belly_h_in = 0.0064,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.44,
                .mtj_feather = 0.08,
                .peak_t = 0.26,
                .pennation = .unipennate,
                .n_stations = 26,
                .n_radial = 10,
                .bio = .{ .pcsa_gain = 0.82, .sex_gain = 0.12, .anime_soften = 0.14 },
            });
        }

        // 6C. Extensor Digitorum Longus (EDL anterolateral belly + 4 crisp parallel fanning dorsal tendons gliding ABOVE EDB!)
        const edl_pulley = ank_a.add(lat.mul(0.0048 * k)).add(ant.mul(0.0024 * k));
        {
            const edl_orig = ms.lerpV(fib_h, gerdy, 0.44).add(down.mul(0.006 * k));
            const edl_wp = [_]Vec3{
                anc.fibula_shaft[si][1].add(ant.mul(0.0102 * k)).add(med.mul(0.0025 * k)),
                anc.fibula_shaft[si][3].add(ant.mul(0.0086 * k)).add(med.mul(0.0048 * k)),
                edl_pulley,
                anc.mt_base_dorsal[si][1].add(up.mul(0.0050 * k)),
                anc.mt_head_dorsal[si][1].add(up.mul(0.0022 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "extensor_digitorum_longus",
                .origin = edl_orig,
                .insert = anc.toe_distal_dorsal[si][1],
                .waypoints = &edl_wp,
                .outward_hint = Vec3.init(side * 0.46, 0.48, 0.74).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.8,
                .tendon_r0 = 0.0062,
                .tendon_r1 = 0.0014,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.52,
                .belly_w = 0.0124,
                .belly_h_out = 0.0090,
                .belly_h_in = 0.0076,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.49,
                .mtj_feather = 0.09,
                .peak_t = 0.29,
                .pennation = .unipennate,
                .n_stations = 28,
                .n_radial = 10,
                .bio = .{ .pcsa_gain = 0.86, .sex_gain = 0.12, .anime_soften = 0.14 },
            });

            // EDL fanning dorsal tendon slips to Digits 3, 4, and 5 (pure pearlescent parallel cords emerging cleanly from EDL pulley ABOVE EDB!)
            const slip_names = [3][]const u8{ "edl_slip_digit3", "edl_slip_digit4", "edl_slip_digit5" };
            for (0..3) |si_slip| {
                const di = si_slip + 2; // digits 3, 4, 5 -> indices 2, 3, 4
                const lat_off = (@as(f32, @floatFromInt(si_slip)) + 1.0) * 0.0018 * k;
                const sl_orig = edl_pulley.add(up.mul(0.022 * k)).add(lat.mul(lat_off * 0.45)).add(ant.mul(0.0014 * k));
                const sl_mid_arch = ms.lerpV(edl_pulley.add(lat.mul(lat_off)), anc.mt_base_dorsal[si][di], 0.52).add(up.mul(0.0052 * k));
                const sl_wp = [_]Vec3{
                    edl_pulley.add(lat.mul(lat_off)).add(up.mul(0.0006 * k)),
                    sl_mid_arch,
                    anc.mt_base_dorsal[si][di].add(up.mul(0.0050 * k)),
                    anc.mt_head_dorsal[si][di].add(up.mul(0.0021 * k)),
                };
                try mb.addSculptedMuscle(.{
                    .name = slip_names[si_slip],
                    .origin = sl_orig,
                    .insert = anc.toe_distal_dorsal[si][di],
                    .waypoints = &sl_wp,
                    .outward_hint = Vec3.init(side * 0.26, 0.92, 0.28).norm(),
                    .origin_part = leg_m,
                    .insert_part = foot_m,
                    .wrap_part = leg_m | foot_m,
                    .part0 = leg_p,
                    .part1 = foot_p,
                    .snap_origin = false,
                    .snap_insert = true,
                    .bone_clearance_mm = 1.0,
                    .tendon_r0 = 0.0014,
                    .tendon_r1 = 0.0012,
                    .tendon_flat0 = 0.52,
                    .tendon_flat1 = 0.52,
                    .belly_w = 0.0015,
                    .belly_h_out = 0.0009,
                    .belly_h_in = 0.0008,
                    .t_mtj0 = 0.03,
                    .t_mtj1 = 0.04, // pure pearlescent collagen tendons from pulley -> toes (zero extra red muscle fragments!)
                    .mtj_feather = 0.02,
                    .peak_t = 0.15,
                    .n_stations = 22,
                    .n_radial = 8,
                    .bio = .{ .pcsa_gain = 0.06, .tendon_mass_gain = 0.03, .sex_gain = 0.08, .anime_soften = 0.08 },
                });
            }

            // Fibularis Tertius (slender lateral slip emerging beneath EDL -> smooth pure tendon to dorsal base of 5th Metatarsal!)
            const ft_orig = ms.lerpV(anc.fibula_shaft[si][2], anc.fibula_shaft[si][3], 0.55).add(ant.mul(0.005 * k));
            const ft_ins = anc.mt_base_dorsal[si][4];
            const ft_wp = [_]Vec3{
                edl_pulley.add(lat.mul(0.0068 * k)),
                ms.lerpV(edl_pulley.add(lat.mul(0.0068 * k)), ft_ins, 0.55).add(up.mul(0.0036 * k)).add(lat.mul(0.0015 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fibularis_tertius",
                .origin = ft_orig,
                .insert = ft_ins,
                .waypoints = &ft_wp,
                .outward_hint = Vec3.init(side * 0.56, 0.68, 0.48).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.9,
                .tendon_r0 = 0.0030,
                .tendon_r1 = 0.0015,
                .tendon_flat0 = 0.52,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0056,
                .belly_h_out = 0.0040,
                .belly_h_in = 0.0032,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.38,
                .peak_t = 0.22,
                .n_stations = 18,
                .n_radial = 8,
                .bio = .{ .pcsa_gain = 0.60, .sex_gain = 0.10, .anime_soften = 0.12 },
            });
        }

        // 6D. Fibularis (Peroneus) Longus (full lateral column hugging fibula -> sleek inferior tendon below Brevis around lateral malleolus -> MT1!)
        {
            const fl_orig = fib_h.add(lat.mul(0.002 * k)).add(up.mul(0.002 * k));
            const fl_wp = [_]Vec3{
                anc.fibula_shaft[si][1].add(lat.mul(0.0044 * k)).add(post.mul(0.0012 * k)),
                anc.fibula_shaft[si][3].add(lat.mul(0.0022 * k)).add(post.mul(0.0022 * k)),
                retro_lat.add(post.mul(0.0026 * k)).add(lat.mul(0.0012 * k)).add(down.mul(0.0020 * k)),
                ms.lerpV(retro_lat, mt5, 0.46).add(down.mul(0.0095 * k)).add(lat.mul(0.0016 * k)),
                mt5.add(post.mul(0.010 * k)).add(down.mul(0.0065 * k)).add(med.mul(0.0035 * k)),
                ms.lerpV(mt5, mt1_pl, 0.52).add(down.mul(0.0030 * k)),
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
                .bone_clearance_mm = 0.7,
                .tendon_r0 = 0.0064,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.54,
                .belly_w = 0.0140,
                .belly_h_out = 0.0096,
                .belly_h_in = 0.0080,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.53,
                .mtj_feather = 0.09,
                .peak_t = 0.29,
                .pennation = .bipennate,
                .n_stations = 30,
                .n_radial = 12,
                .bio = .{
                    .pcsa_gain = 0.88,
                    .sex_gain = 0.14,
                    .anime_soften = 0.16,
                },
            });
        }

        // 6E. Fibularis (Peroneus) Brevis (snug lower-lateral fibular belly tucked flush under Longus -> clean upper parallel tendon to MT5 styloid!)
        {
            const fb_orig = ms.lerpV(anc.fibula_shaft[si][0], anc.fibula_shaft[si][1], 0.55);
            const fb_wp = [_]Vec3{
                anc.fibula_shaft[si][2].add(lat.mul(0.0020 * k)).add(ant.mul(0.0005 * k)),
                anc.fibula_shaft[si][3].add(lat.mul(0.0014 * k)).add(post.mul(0.0004 * k)),
                retro_lat.add(lat.mul(0.0008 * k)).add(up.mul(0.0008 * k)),
                ms.lerpV(retro_lat, mt5, 0.48).add(lat.mul(0.0012 * k)).add(down.mul(0.0028 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fibularis_brevis",
                .origin = fb_orig,
                .insert = mt5,
                .waypoints = &fb_wp,
                .outward_hint = Vec3.init(side * 0.94, 0.22, 0.16).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .bone_clearance_mm = 0.6,
                .tendon_r0 = 0.0052,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.52,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0110,
                .belly_h_out = 0.0066,
                .belly_h_in = 0.0060,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.56, // smooth clean tendon transition ABOVE lateral malleolus (no jarring low red triangle!)
                .mtj_feather = 0.10,
                .peak_t = 0.36,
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
        // 7. DEEP ANKLE LIGAMENTS (Medial Deltoid & Lateral Collateral Ligaments;
        //    Superficial Extensor / Fibular / Flexor Retinacula moved to Pass 2 so they drape FLUSH over all tendons!)
        // =====================================================================
        {
            // 7E. Medial Deltoid & Plantar Calcaneonavicular (Spring) Ligament Fan (deep to flexor tendons!)
            const delt_orig = [_]Vec3{
                mmal.add(ant.mul(0.0040 * k)).add(up.mul(0.0012 * k)),
                mmal,
                mmal.add(post.mul(0.0045 * k)).add(up.mul(0.0012 * k)),
            };
            const delt_ins = [_]Vec3{
                nav.add(up.mul(0.0042 * k)).add(post.mul(0.0030 * k)),
                sust_inf.add(up.mul(0.0052 * k)),
                sust_inf.add(up.mul(0.0070 * k)).add(post.mul(0.012 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "deltoid_ligament",
                .origin_curve = &delt_orig,
                .insert_curve = &delt_ins,
                .mid_bias = med.mul(0.0014 * k),
                .outward_hint = Vec3.init(-side * 0.96, 0.10, 0.22).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 0.7,
                .thickness = 0.0015,
                .nu = 8,
                .nv = 8,
            });
        }

        // =====================================================================
        // 8. INTRINSIC MUSCULATURE OF THE FOOT (Flat Bone-Hugging EHB/EDB Deep to EDL Tendons,
        //    Medial Arch Abductor/Flexor Hallucis, Lateral ADM, 4 Dorsal Interossei, FDB & Plantar Aponeurosis!)
        // =====================================================================

        // 8A. Extensor Hallucis Brevis & Extensor Digitorum Brevis (low-profile oblique crimson dorsal bellies seated DEEP to EHL/EDL!)
        {
            const ehb_orig = sin_tar.add(ant.mul(0.004 * k)).add(down.mul(0.0018 * k));
            const ehb_ins = ms.lerpV(anc.mt_head_dorsal[si][0], anc.toe_distal_dorsal[si][0], 0.30);
            const ehb_wp = [_]Vec3{
                ms.lerpV(ehb_orig, anc.mt_base_dorsal[si][1], 0.55).add(up.mul(0.0008 * k)),
                ms.lerpV(anc.mt_base_dorsal[si][0], anc.mt_head_dorsal[si][0], 0.55).add(up.mul(0.0005 * k)).add(lat.mul(0.0022 * k)),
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
                .bone_clearance_mm = 0.55,
                .tendon_r0 = 0.0032,
                .tendon_r1 = 0.0011,
                .tendon_flat0 = 0.42,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0074,
                .belly_h_out = 0.0032,
                .belly_h_in = 0.0022,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.66,
                .peak_t = 0.36,
                .pennation = .unipennate,
                .n_stations = 18,
                .n_radial = 10,
                .bio = bio_foot_intr,
            });

            // Extensor Digitorum Brevis fan (3 low-profile oblique crimson bellies across dorsolateral midfoot DEEP to EDL tendons!)
            const edb_orig = [_]Vec3{
                sin_tar.add(ant.mul(0.006 * k)),
                sin_tar.add(lat.mul(0.005 * k)).add(ant.mul(0.004 * k)).add(down.mul(0.002 * k)),
                sin_tar.add(lat.mul(0.009 * k)).add(ant.mul(0.002 * k)).add(down.mul(0.004 * k)),
            };
            const edb_ins = [_]Vec3{
                anc.mt_head_dorsal[si][1].add(lat.mul(0.0018 * k)),
                anc.mt_head_dorsal[si][2].add(lat.mul(0.0018 * k)),
                anc.mt_head_dorsal[si][3].add(lat.mul(0.0018 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "extensor_digitorum_brevis",
                .origin_curve = &edb_orig,
                .insert_curve = &edb_ins,
                .mid_bias = Vec3.init(side * 0.0012 * k, 0.0008 * k, 0.0),
                .outward_hint = Vec3.init(side * 0.34, 0.90, 0.26).norm(),
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = foot_m,
                .part0 = foot_p,
                .bone_clearance_mm = 0.50,
                .thickness_out = 0.0029,
                .thickness_in = 0.0018,
                .edge_thick = 0.0008,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.72,
                .mtj_feather = 0.12,
                .peak_v = 0.38,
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
    // PASS 2 (SUPERFICIAL DRAPED MUSCLES & ANKLE RETINACULA — DRAPED OVER `leg_deep` BVH!):
    //   Gluteus Maximus, Sleek TFL, Sartorius Ribbon, Concave Spiral Achilles Tendon,
    //   Asymmetric Inverted-Heart Gastrocnemius Heads, and True Surface-Draped Ankle Retinacula!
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
        const ank_a = anc.ankle_ant[si];
        const sin_tar = anc.sinus_tarsi[si];
        const calc = anc.calcaneal_tub[si];
        const calc_med = anc.calcaneal_med_proc[si];
        const calc_lat = anc.calcaneal_lat_proc[si];
        const nav = anc.navicular_arch[si];
        const cun1_med = anc.cuneiform1_med[si];
        const mt5 = anc.metatarsal5_base[si];
        const ank_mid = ms.lerpV(mmal, lmal, 0.48);

        // Authentic anteriorly-concave Achilles profile (`02_muscles/leg_foot/calf_foot_lateral_profile.jpg`):
        // Tapered from Soleus -> gentle anterior sweep into Kager's waist -> flared wrap onto posterior calcaneus!
        const ach_high = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.56),
            ank_mid.y + 0.125 * k,
            ms.lerp(ank_mid.z, calc.z, 0.72),
        );
        const ach_upper = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.68),
            ank_mid.y + 0.072 * k,
            ms.lerp(ank_mid.z, calc.z, 0.55),
        );
        const ach_waist = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.76),
            ank_mid.y + 0.032 * k,
            ms.lerp(ank_mid.z, calc.z, 0.46),
        );
        const ach_flare = Vec3.init(
            ms.lerp(ank_mid.x, calc.x, 0.88),
            ank_mid.y + 0.008 * k,
            ms.lerp(ank_mid.z, calc.z, 0.74),
        );
        const ach_ins = calc.add(up.mul(0.003 * k)).add(ant.mul(0.0015 * k));

        // 2A. Gluteus Maximus (sculpted 45-deg oblique dome seating cleanly onto posterior iliac crest & sacrum -> IT Band;
        //     ZERO posterior crest hole, ZERO double-stacked side shelf!)
        {
            const fem_glute_bias: f32 = 1.0 + 0.08 * (1.0 - sp.sex); // gentle rounded female fullness vs compact athletic male
            const gmax_orig = [_]Vec3{
                anc.iliac_crest[si][4].add(post.mul(0.002 * k)).add(down.mul(0.0015 * k)),
                anc.iliac_crest[si][5].add(post.mul(0.002 * k)).add(down.mul(0.001 * k)),
                anc.iliac_crest[si][6].add(post.mul(0.002 * k)),
                anc.iliac_crest[si][7].add(post.mul(0.002 * k)),
                anc.iliac_crest[si][8].add(post.mul(0.002 * k)),
                anc.sacrum_crest[0].add(lat.mul(0.011 * k)),
                anc.sacrum_crest[1].add(lat.mul(0.010 * k)),
                anc.sacrum_crest[2].add(lat.mul(0.009 * k)),
                anc.sacrum_crest[3].add(lat.mul(0.009 * k)),
                isch.add(med.mul(0.005 * k)).add(up.mul(0.004 * k)),
            };
            const gmax_ins = [_]Vec3{
                gt.add(up.mul(0.002 * k)).add(post.mul(0.004 * k)).add(lat.mul(0.004 * k)),
                gt.add(down.mul(0.024 * k)).add(post.mul(0.003 * k)).add(lat.mul(0.006 * k)),
                gtub.add(up.mul(0.005 * k)).add(lat.mul(0.008 * k)),
                anc.linea_aspera[si][0].add(lat.mul(0.007 * k)),
                anc.linea_aspera[si][1].add(lat.mul(0.006 * k)),
            };
            const gmax_mid = [_]Vec3{
                ms.lerpV(gmax_orig[0], gmax_ins[0], 0.45).add(post.mul(0.023 * k * fem_glute_bias)).add(up.mul(0.011 * k)).add(lat.mul(0.005 * k)),
                ms.lerpV(gmax_orig[3], gmax_ins[1], 0.46).add(post.mul(0.032 * k * fem_glute_bias)).add(up.mul(0.010 * k)).add(lat.mul(0.008 * k)),
                ms.lerpV(gmax_orig[5], gmax_ins[2], 0.50).add(post.mul(0.034 * k * fem_glute_bias)).add(lat.mul(0.007 * k)).add(down.mul(0.004 * k)),
                ms.lerpV(gmax_orig[7], gmax_ins[3], 0.50).add(post.mul(0.033 * k * fem_glute_bias)).add(down.mul(0.012 * k)).add(lat.mul(0.005 * k)),
                isch.add(post.mul(0.026 * k * fem_glute_bias)).add(down.mul(0.015 * k)).add(lat.mul(0.011 * k)),
            };
            const gmax_thick_u = [_]f32{ 0.72, 0.94, 1.00, 0.98, 0.84 };
            try mb.addMuscleSheet(.{
                .name = "gluteus_maximus",
                .origin_curve = &gmax_orig,
                .mid_curve = &gmax_mid,
                .insert_curve = &gmax_ins,
                .outward_hint = Vec3.init(side * 0.30, -0.14, -0.94).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.8,
                .thickness_out = 0.0225 * fem_glute_bias,
                .thickness_in = 0.0095,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.84,
                .mtj_feather = 0.14,
                .thick_u_curve = &gmax_thick_u,
                .peak_v = 0.45,
                .fascicle_grooves = 6,
                .nu = 18,
                .nv = 20,
                .color_tone = 0.56,
                .epimysium = 0.18,
                .shader_pennation = 0.33,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.70,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .bio = .{
                    .pcsa_gain = 1.08,
                    .sex_gain = 0.04,
                    .concave_factor = 0.16,
                    .ptosis_gain = 0.60,
                    .anime_soften = 0.14,
                },
            });
        }

        // 2B. Tensor Fasciae Latae (TFL: sleek streamlined fusiform strap flowing from ASIS seamlessly into anterior IT Band;
        //     ZERO protruding "ear/ball" bulge!)
        {
            const tfl_orig = asis.add(post.mul(0.007 * k)).add(down.mul(0.004 * k)).add(lat.mul(0.001 * k));
            const tfl_ins = gt.add(down.mul(0.056 * k)).add(ant.mul(0.014 * k)).add(lat.mul(0.009 * k));
            const tfl_wp = [_]Vec3{
                ms.lerpV(tfl_orig, tfl_ins, 0.46).add(lat.mul(0.0045 * k)).add(ant.mul(0.007 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "tensor_fasciae_latae",
                .origin = tfl_orig,
                .insert = tfl_ins,
                .waypoints = &tfl_wp,
                .outward_hint = Vec3.init(side * 0.72, 0.04, 0.69).norm(),
                .origin_part = torso_m,
                .insert_part = leg_m,
                .wrap_part = torso_m | leg_m,
                .part0 = .torso,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = false,
                .origin_outward_mm = 0.20,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0072,
                .tendon_r1 = 0.0110,
                .tendon_flat0 = 0.44,
                .tendon_flat1 = 0.28,
                .belly_w = 0.0175,
                .belly_h_out = 0.0086,
                .belly_h_in = 0.0055,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.72,
                .mtj_feather = 0.14,
                .peak_t = 0.40,
                .n_stations = 18,
                .n_radial = 12,
                .color_tone = 0.64,
                .epimysium = 0.14,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.55,
                .bio = .{
                    .pcsa_gain = 0.92,
                    .sex_gain = 0.10,
                    .concave_factor = 0.14,
                    .anime_soften = 0.12,
                },
            });
        }

        // 2C. Sartorius (graceful flat S-curve silk ribbon gliding flush across thigh -> snug Pes Anserinus!)
        {
            const st_sart = 1.0 - 0.52 * sp.stylize_anime;
            const sart_wp = [_]Vec3{
                ms.lerpV(asis, anc.fem_shaft[si][1], 0.52).add(ant.mul(0.018 * k * st_sart)).add(lat.mul(0.002 * k)),
                clampMedial(anc.fem_shaft[si][2].add(med.mul(0.030 * k)).add(ant.mul(0.014 * k * st_sart)), side, 0.034 * k),
                clampMedial(anc.fem_shaft[si][4].add(med.mul(0.035 * k)).add(ant.mul(0.004 * k)), side, 0.030 * k),
                clampMedial(fem_me.add(med.mul(0.006 * k)).add(post.mul(0.009 * k)), side, 0.024 * k),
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
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.2,
                .tendon_r0 = 0.0060,
                .tendon_r1 = 0.0052,
                .tendon_flat0 = 0.44,
                .tendon_flat1 = 0.32, // sleek flat ribbon insertion at Pes Anserinus
                .belly_w = 0.0156,
                .belly_h_out = 0.0064 * (0.68 + 0.32 * st_sart),
                .belly_h_in = 0.0042,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.85,
                .mtj_feather = 0.10,
                .peak_t = 0.44,
                .n_stations = 30,
                .n_radial = 14,
                .color_tone = 0.66,
                .epimysium = 0.10,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.72 * (0.55 + 0.45 * st_sart),
                .bio = .{
                    .pcsa_gain = 0.82,
                    .sex_gain = 0.12,
                    .anime_soften = 0.14,
                },
            });
        }

        // 2D. Soleus Central Core & Helically Spiraled Concave Achilles Tendon (`calf_foot_lateral_profile.jpg`, `record_tendon = .achilles`!)
        {
            const ach_orig = ms.lerpV(anc.soleal_line[si][0], anc.soleal_line[si][1], 0.50);
            const ach_wp = [_]Vec3{
                ms.lerpV(ach_orig, ach_high, 0.52).add(post.mul(0.0075 * k)),
                ach_high,
                ach_upper,
                ach_waist,
                ach_flare,
            };
            try mb.addSculptedMuscle(.{
                .name = "soleus_achilles",
                .origin = ach_orig,
                .insert = ach_ins,
                .waypoints = &ach_wp,
                .outward_hint = post,
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0072,
                .tendon_r1 = 0.0074, // subtle calcaneal flare anchoring cleanly onto posterior tuberosity!
                .tendon_flat0 = 0.42,
                .tendon_flat1 = 0.56,
                .belly_w = 0.0200,
                .belly_h_out = 0.0114,
                .belly_h_in = 0.0102,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.44,
                .mtj_feather = 0.13,
                .mtj_v_skew = 0.08,
                .peak_t = 0.28,
                .twist_deg = side * 62.0, // iconic flat-to-twisted physiological Achilles spiral!
                .n_stations = 34,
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

        // 2E. Gastrocnemius Medial & Lateral Heads (distinct textbook asymmetry: LOWER, FULLER Medial Head vs HIGHER, COMPACT Lateral Head,
        //     blending smoothly into a single unified Achilles cord with ZERO triple-bar splitting!)
        {
            const gastro_flat: f32 = 0.34;
            const gm_ins = ach_ins.add(up.mul(0.002 * k)).add(med.mul(0.0002 * k));
            const gm_wp = [_]Vec3{
                ms.lerpV(fem_mc, ach_high, 0.36).add(post.mul(0.0115 * k)).add(med.mul(0.0042 * k)),
                ms.lerpV(fem_mc, ach_high, 0.76).add(post.mul(0.0095 * k)).add(med.mul(0.0024 * k)),
                ach_high.add(post.mul(0.0005 * k)).add(med.mul(0.0004 * k)),
                ach_upper.add(post.mul(0.0003 * k)).add(med.mul(0.0002 * k)),
                ach_waist.add(post.mul(0.0002 * k)),
                ach_flare.add(post.mul(0.0002 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "gastrocnemius_medial",
                .origin = fem_mc,
                .insert = gm_ins,
                .waypoints = &gm_wp,
                .outward_hint = Vec3.init(-side * 0.24, 0.0, -0.97).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0088,
                .tendon_r1 = 0.0038, // tapers cleanly INTO the unified Achilles tendon core!
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.36,
                .belly_w = 0.0278,
                .belly_h_out = 0.0205,
                .belly_h_in = 0.0135,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.57, // lower, fuller medial gastrocnemius drop!
                .mtj_feather = 0.14,
                .mtj_v_skew = 0.09,
                .peak_t = 0.39,
                .pennation = .unipennate,
                .flatten_left = if (side < 0.0) gastro_flat else 0.0,
                .flatten_right = if (side > 0.0) gastro_flat else 0.0,
                .n_stations = 34,
                .n_radial = 16,
                .color_tone = 0.62,
                .epimysium = 0.16,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.85,
                .bio = .{
                    .pcsa_gain = 1.14,
                    .sex_gain = 0.15,
                    .concave_factor = 0.22,
                    .anime_soften = 0.16,
                },
            });

            const gl_ins = ach_ins.add(up.mul(0.002 * k)).add(lat.mul(0.0002 * k));
            const gl_wp = [_]Vec3{
                ms.lerpV(fem_lc, ach_high, 0.28).add(post.mul(0.0098 * k)).add(lat.mul(0.0036 * k)),
                ms.lerpV(fem_lc, ach_high, 0.66).add(post.mul(0.0068 * k)).add(lat.mul(0.0018 * k)),
                ach_high.add(post.mul(0.0005 * k)).add(lat.mul(0.0004 * k)),
                ach_upper.add(post.mul(0.0003 * k)).add(lat.mul(0.0002 * k)),
                ach_waist.add(post.mul(0.0002 * k)),
                ach_flare.add(post.mul(0.0002 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "gastrocnemius_lateral",
                .origin = fem_lc,
                .insert = gl_ins,
                .waypoints = &gl_wp,
                .outward_hint = Vec3.init(side * 0.26, 0.0, -0.965).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0080,
                .tendon_r1 = 0.0036,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.36,
                .belly_w = 0.0218,
                .belly_h_out = 0.0168,
                .belly_h_in = 0.0124,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.43, // higher, tighter lateral gastrocnemius!
                .mtj_feather = 0.14,
                .mtj_v_skew = 0.08,
                .peak_t = 0.25,
                .pennation = .unipennate,
                .flatten_left = if (side > 0.0) gastro_flat else 0.0,
                .flatten_right = if (side < 0.0) gastro_flat else 0.0,
                .n_stations = 34,
                .n_radial = 16,
                .color_tone = 0.54,
                .epimysium = 0.16,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.85,
                .bio = .{
                    .pcsa_gain = 1.08,
                    .sex_gain = 0.15,
                    .concave_factor = 0.22,
                    .anime_soften = 0.16,
                },
            });
        }

        // 2F. True Surface-Draped Taut Ankle Retinacula Complex (`ankle_foot_retinacula_tendons.png` 1:1 match!):
        //     `drape_shrinkwrap = false` keeps each strap TAUT & SMOOTH like a stretched silk bridge over parallel tendons
        //     (ZERO valley wrinkling, ZERO tendon breakthrough)!
        {
            // 2F-1. Superior Extensor Retinaculum (crisp broad ~19mm transverse band spanning distal tibia -> distal fibula!)
            const rsup_orig = [_]Vec3{
                ank_a.add(up.mul(0.056 * k)).add(med.mul(0.015 * k)).add(ant.mul(0.001 * k)),
                ank_a.add(up.mul(0.047 * k)).add(med.mul(0.015 * k)).add(ant.mul(0.001 * k)),
                ank_a.add(up.mul(0.038 * k)).add(med.mul(0.015 * k)).add(ant.mul(0.001 * k)),
            };
            const rsup_ins = [_]Vec3{
                lmal.add(up.mul(0.060 * k)).add(ant.mul(0.007 * k)),
                lmal.add(up.mul(0.051 * k)).add(ant.mul(0.007 * k)),
                lmal.add(up.mul(0.042 * k)).add(ant.mul(0.007 * k)),
            };
            const rsup_mid = [_]Vec3{
                ank_a.add(up.mul(0.058 * k)).add(ant.mul(0.007 * k)),
                ank_a.add(up.mul(0.049 * k)).add(ant.mul(0.008 * k)),
                ank_a.add(up.mul(0.040 * k)).add(ant.mul(0.007 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "ankle_extensor_retinaculum_sup",
                .origin_curve = &rsup_orig,
                .mid_curve = &rsup_mid,
                .insert_curve = &rsup_ins,
                .outward_hint = Vec3.init(side * 0.14, 0.10, 0.98).norm(),
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m | foot_m,
                .part0 = leg_p,
                .part1 = foot_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.2,
                .thickness = 0.0014,
                .nu = 6,
                .nv = 14,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.95,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false,
            });

            // 2F-2. Inferior Extensor Retinaculum — Classic Y-Shaped Stem + Superior Oblique Band (Sinus Tarsi -> Medial Malleolus!)
            const rinf_up_orig = [_]Vec3{
                sin_tar.add(lat.mul(0.004 * k)).add(up.mul(0.005 * k)).add(post.mul(0.002 * k)),
                sin_tar.add(lat.mul(0.004 * k)),
                sin_tar.add(lat.mul(0.003 * k)).add(down.mul(0.005 * k)).add(ant.mul(0.003 * k)),
            };
            const rinf_up_ins = [_]Vec3{
                mmal.add(ant.mul(0.007 * k)).add(up.mul(0.016 * k)),
                mmal.add(ant.mul(0.007 * k)).add(up.mul(0.010 * k)),
                mmal.add(ant.mul(0.007 * k)).add(up.mul(0.004 * k)),
            };
            const rinf_up_mid = [_]Vec3{
                ank_a.add(ant.mul(0.007 * k)).add(up.mul(0.009 * k)),
                ank_a.add(ant.mul(0.008 * k)).add(up.mul(0.003 * k)),
                ank_a.add(ant.mul(0.007 * k)).add(down.mul(0.003 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "ankle_extensor_retinaculum_inf_sup",
                .origin_curve = &rinf_up_orig,
                .mid_curve = &rinf_up_mid,
                .insert_curve = &rinf_up_ins,
                .outward_hint = Vec3.init(-side * 0.06, 0.44, 0.89).norm(),
                .origin_part = foot_m,
                .insert_part = leg_m,
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.2,
                .thickness = 0.0014,
                .nu = 6,
                .nv = 16,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 1.00,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false,
            });

            // 2F-3. Inferior Extensor Retinaculum — Inferior Oblique Crus (Sinus Tarsi Stem -> Navicular / 1st Cuneiform Arch!)
            const rinf_lo_orig = [_]Vec3{
                sin_tar.add(lat.mul(0.003 * k)).add(post.mul(0.001 * k)).add(up.mul(0.002 * k)),
                sin_tar.add(lat.mul(0.003 * k)).add(ant.mul(0.004 * k)),
                sin_tar.add(lat.mul(0.002 * k)).add(ant.mul(0.009 * k)).add(down.mul(0.002 * k)),
            };
            const rinf_lo_ins = [_]Vec3{
                nav.add(up.mul(0.002 * k)),
                ms.lerpV(nav, cun1_med, 0.50).add(up.mul(0.002 * k)),
                cun1_med.add(up.mul(0.002 * k)),
            };
            const rinf_lo_c = ms.lerpV(sin_tar, ms.lerpV(nav, cun1_med, 0.50), 0.50).add(up.mul(0.009 * k)).add(ant.mul(0.004 * k));
            const rinf_lo_mid = [_]Vec3{
                rinf_lo_c.add(post.mul(0.0045 * k)).add(up.mul(0.0015 * k)),
                rinf_lo_c,
                rinf_lo_c.add(ant.mul(0.0045 * k)).add(down.mul(0.0015 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "ankle_extensor_retinaculum_inf_low",
                .origin_curve = &rinf_lo_orig,
                .mid_curve = &rinf_lo_mid,
                .insert_curve = &rinf_lo_ins,
                .outward_hint = Vec3.init(-side * 0.14, 0.78, 0.61).norm(),
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.2,
                .thickness = 0.0013,
                .nu = 6,
                .nv = 14,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 1.00,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false,
            });

            // 2F-4. Superior Fibular (Peroneal) Retinaculum (anchored cleanly on POSTERIOR lateral malleolus rim -> calcaneus;
            //       ZERO anterior malleolar crease!)
            const fib_sup_orig = [_]Vec3{
                lmal.add(post.mul(0.0055 * k)).add(up.mul(0.007 * k)),
                lmal.add(post.mul(0.0055 * k)).add(up.mul(0.002 * k)),
                lmal.add(post.mul(0.0050 * k)).add(down.mul(0.003 * k)),
            };
            const fib_sup_ins = [_]Vec3{
                calc_lat.add(up.mul(0.017 * k)).add(post.mul(0.005 * k)),
                calc_lat.add(up.mul(0.011 * k)).add(post.mul(0.001 * k)),
                calc_lat.add(up.mul(0.005 * k)).add(ant.mul(0.003 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "ankle_fibular_retinaculum_sup",
                .origin_curve = &fib_sup_orig,
                .insert_curve = &fib_sup_ins,
                .mid_bias = lat.mul(0.0035 * k).add(post.mul(0.0028 * k)),
                .outward_hint = Vec3.init(side * 0.86, -0.10, -0.50).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.1,
                .thickness = 0.0013,
                .nu = 6,
                .nv = 10,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.90,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false,
            });

            // 2F-5. Inferior Fibular (Peroneal) Retinaculum (short oblique bridge over lateral calcaneal peroneal trochlea!)
            const fib_inf_orig = [_]Vec3{
                sin_tar.add(down.mul(0.002 * k)).add(post.mul(0.004 * k)).add(lat.mul(0.003 * k)),
                sin_tar.add(down.mul(0.003 * k)).add(lat.mul(0.003 * k)),
                sin_tar.add(down.mul(0.004 * k)).add(ant.mul(0.003 * k)).add(lat.mul(0.003 * k)),
            };
            const fib_inf_base = ms.lerpV(calc_lat, mt5, 0.36).add(up.mul(0.004 * k));
            const fib_inf_ins = [_]Vec3{
                fib_inf_base.add(post.mul(0.004 * k)),
                fib_inf_base,
                fib_inf_base.add(ant.mul(0.004 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "ankle_fibular_retinaculum_inf",
                .origin_curve = &fib_inf_orig,
                .insert_curve = &fib_inf_ins,
                .mid_bias = lat.mul(0.0030 * k),
                .outward_hint = Vec3.init(side * 0.95, -0.18, 0.22).norm(),
                .origin_part = foot_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.0,
                .thickness = 0.0012,
                .nu = 6,
                .nv = 8,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.90,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false,
            });

            // 2F-6. Medial Flexor Retinaculum (Laciniate Ligament: smooth fibrous strap over TP/FDL/FHL behind Medial Malleolus!)
            const flex_orig = [_]Vec3{
                mmal.add(post.mul(0.004 * k)).add(up.mul(0.007 * k)),
                mmal.add(post.mul(0.004 * k)).add(up.mul(0.001 * k)),
                mmal.add(post.mul(0.004 * k)).add(down.mul(0.004 * k)),
            };
            const flex_ins = [_]Vec3{
                calc_med.add(up.mul(0.015 * k)).add(post.mul(0.005 * k)),
                calc_med.add(up.mul(0.009 * k)),
                calc_med.add(up.mul(0.003 * k)).add(ant.mul(0.004 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "ankle_flexor_retinaculum",
                .origin_curve = &flex_orig,
                .insert_curve = &flex_ins,
                .mid_bias = med.mul(0.0032 * k).add(post.mul(0.0020 * k)),
                .outward_hint = Vec3.init(-side * 0.88, -0.14, -0.45).norm(),
                .origin_part = leg_m,
                .insert_part = foot_m,
                .wrap_part = leg_m | foot_m,
                .part0 = foot_p,
                .part1 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .bone_clearance_mm = 1.1,
                .thickness = 0.0013,
                .nu = 6,
                .nv = 10,
                .drape_surface = &leg_deep,
                .drape_clearance_mm = 0.90,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false,
            });
        }
    }

    // Snapshot all leg muscles into fast BVH (~1.8ms) so IT Band & Knee Tendons drape 100% FLUSH!
    var leg_mid = try mb.captureLayerSurface();
    defer leg_mid.deinit();

    // =========================================================================
    // PASS 3 (SUPERFICIAL FASCIAL BANDS — DRAPED OVER `leg_mid` BVH!):
    //   Broad Pearlescent Iliotibial (IT) Band (`leg_itband_sartorius_lat_med.jpg`) + Sculpted Shield-Patella Tendons!
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const leg_p = ba.legPart(side);
        const leg_m = ba.legMask(side);
        const lat = Vec3.init(side, 0, 0);
        const med = Vec3.init(-side, 0, 0);

        const gt = anc.greater_troch[si];
        const gerdy = anc.gerdy_tub[si];
        const pat_c = anc.patella_center[si];
        const pat_sup = anc.patella_sup[si];
        const pat_inf = anc.patella_inf[si];
        const pat_med = anc.patella_med[si];
        const pat_lat = anc.patella_lat[si];
        const tib_tub = anc.tibial_tub[si];

        // 3A. Broad Taut Pearlescent Iliotibial (IT) Band (`leg_itband_sartorius_lat_med.jpg` signature!):
        //     Pre-curved to wrap the lateral thigh arc cleanly (`drape_shrinkwrap = false` prevents grid column
        //     inversion / backface folding over the lateral femoral condyle while maintaining ZERO breakthrough!).
        {
            const it_w_s: f32 = 1.0 - 0.26 * sp.stylize_anime;
            const it_lat_m: f32 = std.math.clamp(0.55 + 0.45 * sp.muscle_mass, 0.74, 1.15);
            const it_orig_c = gt.add(up.mul(0.012 * k * it_w_s)).add(lat.mul(0.0045 * k * it_lat_m));
            const it_orig = [_]Vec3{
                it_orig_c.add(up.mul(0.008 * k * it_w_s)).add(ant.mul(0.023 * k * it_w_s)).add(med.mul(0.005 * k)),
                it_orig_c.add(up.mul(0.004 * k * it_w_s)).add(ant.mul(0.012 * k * it_w_s)).add(med.mul(0.001 * k)),
                it_orig_c.add(lat.mul(0.001 * k)),
                it_orig_c.add(down.mul(0.004 * k * it_w_s)).add(post.mul(0.012 * k * it_w_s)).add(med.mul(0.001 * k)),
                it_orig_c.add(down.mul(0.008 * k * it_w_s)).add(post.mul(0.024 * k * it_w_s)).add(med.mul(0.005 * k)),
            };
            const it_mid_c = anc.fem_shaft[si][2].add(lat.mul(0.0295 * k * it_lat_m * (0.86 + 0.14 * it_w_s))).add(ant.mul(0.001 * k));
            const it_mid = [_]Vec3{
                it_mid_c.add(ant.mul(0.019 * k * it_w_s)).add(med.mul(0.005 * k)),
                it_mid_c.add(ant.mul(0.010 * k * it_w_s)).add(med.mul(0.0008 * k)),
                it_mid_c.add(lat.mul(0.0020 * k)),
                it_mid_c.add(post.mul(0.010 * k * it_w_s)).add(med.mul(0.0008 * k)),
                it_mid_c.add(post.mul(0.019 * k * it_w_s)).add(med.mul(0.005 * k)),
            };
            const it_ins = [_]Vec3{
                gerdy.add(ant.mul(0.0068 * k)).add(up.mul(0.002 * k)),
                gerdy.add(ant.mul(0.0034 * k)).add(up.mul(0.001 * k)),
                gerdy,
                gerdy.add(post.mul(0.0034 * k)).add(up.mul(0.001 * k)),
                gerdy.add(post.mul(0.0068 * k)).add(up.mul(0.0015 * k)),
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
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.6,
                .thickness = 0.0024 * (0.78 + 0.22 * it_w_s),
                .nu = 16,
                .nv = 26,
                .drape_surface = &leg_mid,
                .drape_clearance_mm = 2.25 * (0.68 + 0.32 * it_w_s),
                .pin_drape_v0 = false,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false,
            });
        }

        // 3B. Flush Arched Common Quadriceps Tendon Aponeurosis (smoothly bridges distal RF/VL/VMO onto superior shield Patella;
        //     ZERO forward duck-bill flap, ZERO red belly bleed-through!)
        {
            const qt_top_c = ms.lerpV(anc.fem_shaft[si][5], pat_sup, 0.46).add(ant.mul(0.0125 * k));
            const qt_orig = [_]Vec3{
                qt_top_c.add(med.mul(0.0125 * k)).add(down.mul(0.008 * k)).add(post.mul(0.004 * k)),
                qt_top_c.add(med.mul(0.0065 * k)).add(down.mul(0.0020 * k)).add(post.mul(0.0005 * k)),
                qt_top_c,
                qt_top_c.add(lat.mul(0.0065 * k)).add(down.mul(0.0020 * k)).add(post.mul(0.0005 * k)),
                qt_top_c.add(lat.mul(0.0125 * k)).add(down.mul(0.008 * k)).add(post.mul(0.004 * k)),
            };
            const pat_upper_dome = ms.lerpV(pat_sup, pat_c, 0.20);
            const qt_ins = [_]Vec3{
                ms.lerpV(pat_med, pat_sup, 0.42).add(up.mul(0.001 * k)),
                ms.lerpV(pat_med, pat_upper_dome, 0.56).add(up.mul(0.003 * k)),
                pat_upper_dome,
                ms.lerpV(pat_lat, pat_upper_dome, 0.56).add(up.mul(0.003 * k)),
                ms.lerpV(pat_lat, pat_sup, 0.42).add(up.mul(0.001 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "quadriceps_tendon_aponeurosis",
                .origin_curve = &qt_orig,
                .insert_curve = &qt_ins,
                .mid_bias = ant.mul(0.0024 * k),
                .outward_hint = ant,
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .snap_origin = false,
                .snap_insert = true,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 0.9,
                .thickness = 0.0017,
                .nu = 10,
                .nv = 8,
                .drape_surface = &leg_mid,
                .drape_clearance_mm = 1.25,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false,
            });
        }

        // 3C. Sculpted Tapered Patellar Ligament (hugs lower rounded shield Patella smoothly -> tibial_tub, `record_tendon = .patellar`)
        {
            const pat_low_dome = ms.lerpV(pat_inf, pat_c, 0.24);
            const pat_hw_top = 0.0098 * k;
            const pat_hw_bot = 0.0086 * k;
            const pat_o = [_]Vec3{
                pat_low_dome.add(up.mul(0.0032 * k)).add(med.mul(pat_hw_top)),
                pat_low_dome.add(up.mul(0.0014 * k)).add(med.mul(pat_hw_top * 0.50)),
                pat_low_dome,
                pat_low_dome.add(up.mul(0.0014 * k)).add(lat.mul(pat_hw_top * 0.50)),
                pat_low_dome.add(up.mul(0.0032 * k)).add(lat.mul(pat_hw_top)),
            };
            const pat_i = [_]Vec3{
                tib_tub.add(med.mul(pat_hw_bot)),
                tib_tub.add(med.mul(pat_hw_bot * 0.50)),
                tib_tub,
                tib_tub.add(lat.mul(pat_hw_bot * 0.50)),
                tib_tub.add(lat.mul(pat_hw_bot)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "patellar_ligament",
                .origin_curve = &pat_o,
                .insert_curve = &pat_i,
                .mid_bias = ant.mul(0.0009 * k),
                .outward_hint = ant,
                .origin_part = leg_m,
                .insert_part = leg_m,
                .wrap_part = leg_m,
                .part0 = leg_p,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 0.9,
                .thickness = 0.0026,
                .nu = 10,
                .nv = 12,
                .record_tendon = .patellar,
            });
        }
    }
}
