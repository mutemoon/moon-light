//! L2 Myology Module 1: Head & Neck Musculature (`muscle_head_neck.zig`).
//! First-principles écorché myology anchored 100% onto L1 cortical bone geometry (`OsteoAnchors`):
//!   1. Temporalis (fan-shaped pennate sheet hugging temporal fossa cortex -> gliding MEDIAL to
//!      fully exposed zygomatic arch into coronoid process) + delicate Temporal Fascia upper rim
//!   2. Masseter (Superficial oblique rectangular sheet w/ upper silver aponeurosis -> full gonial
//!      tuberosity + Deep vertical belly cleanly tucked behind superficial posterior margin)
//!   3. Sternocleidomastoid (Iconic 2-Head V-Architecture: corded Sternal head w/ sharp silver tendon
//!      + broad flat Clavicular strap seated cleanly ON TOP of medial 1/3 superior clavicular crest!)
//!   4. Layered Posterior Neck: Paired deep Semispinalis Capitis columns framing median nuchal furrow
//!      -> Superficial oblique Splenius Capitis bandage (C6-T3 continuous -> lateral nuchal & mastoid)
//!      -> Flat oblique strap Levator Scapulae (C1-C4 transverse -> superior angle of scapula)
//!   5. Anterior & Lateral Neck: Parallel Sternohyoid ribbons, scalene-hugging 2-belly Omohyoid,
//!      Suprahyoid / Mylohyoid floor closing submental hollow, and sculpted Sheet-based Scalenus Medius
//!      + flat Scalenus Anterior / Posterior forming a tight, seamless lateral cervical triangle!
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = math.Vec3;

pub fn build(mb: *ms.MuscleBuilder) !void {
    const sp = mb.atlas.sp;
    const anc = mb.anchors;
    const k = sp.height / 1.629;

    const head_bit = spec.partBit(.head_neck);
    const torso_bit = spec.partBit(.torso);
    const hn_torso = head_bit | torso_bit;

    // Sleek cervical profile matching cylindrical neck proportions across phenotypes
    // (lean athletic neck on Real Male, slender delicate neck on Anime Female!)
    const st = sp.stylize_anime;
    const jaw_sleek: f32 = 1.0 - 0.36 * st;
    const neck_sleek: f32 = (0.90 + 0.06 * sp.sex) * (1.0 - 0.52 * st);

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);

        // =====================================================================
        // 1A. TEMPORALIS (Broad Fan Sheet: Temporal Line -> Temporal Fossa Cortex
        //     -> Gliding Deep / Medial to Bare Zygomatic Arch -> Coronoid Process!)
        // =====================================================================
        {
            const out_temp = Vec3.init(side * 0.96, 0.20, 0.06).norm();
            const cor = anc.coronoid_mandible[si];

            const cor_ins = [3]Vec3{
                cor.add(Vec3.init(0.0, -0.0020 * k, 0.0046 * k)),
                cor.add(Vec3.init(0.0, 0.0014 * k, 0.0)),
                cor.add(Vec3.init(0.0, -0.0026 * k, -0.0046 * k)),
            };

            var temp_mid: [5]Vec3 = undefined;
            for (0..5) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 4.0;
                const p_orig = anc.temporal_line[si][i];
                const p_ins_u = ms.evalPolylineCatmull(&cor_ins, uf);
                const raw_mid = ms.lerpV(p_orig, p_ins_u, 0.44);
                temp_mid[i] = mb.snapper.snapToCortex(raw_mid, head_bit, 1.8, out_temp);
            }

            try mb.addMuscleSheet(.{
                .name = "m_temporalis",
                .origin_curve = &anc.temporal_line[si],
                .insert_curve = &cor_ins,
                .mid_curve = &temp_mid,
                .outward_hint = out_temp,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = false, // Glides cleanly MEDIAL to exposed zygomatic arch!
                .origin_outward_mm = 0.24,
                .insert_outward_mm = 0.22,
                .thickness_out = 0.0068 * jaw_sleek,
                .thickness_in = 0.0016,
                .edge_thick = 0.0009,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.68,
                .mtj_feather = 0.11,
                .peak_v = 0.38,
                .fascicle_grooves = 5,
                .nu = 14,
                .nv = 14,
                .color_tone = 0.44,
                .epimysium = 0.24,
                .shader_pennation = 1.0,
                .bio = .{
                    .pcsa_gain = 0.35,
                    .sex_gain = 0.14,
                    .concave_factor = 0.55, // Authentic sunken temple on atrophy!
                    .anime_soften = 0.25,
                },
            });

            // 1B. TEMPORAL FASCIA (Delicate Pearlescent Margin along Upper Temporal Line)
            var tf_top: [5]Vec3 = undefined;
            var tf_bot: [5]Vec3 = undefined;
            for (0..5) |i| {
                const p_tl = anc.temporal_line[si][i];
                const p_md = temp_mid[i];
                tf_top[i] = mb.snapper.snapToCortex(p_tl.add(Vec3.init(0.0, 0.0032 * k, 0.0)), head_bit, 0.32, out_temp);
                tf_bot[i] = ms.lerpV(p_tl, p_md, 0.24).add(out_temp.mul(0.0016 * k));
            }
            try mb.addAponeurosisSheet(.{
                .name = "a_temporal_fascia",
                .origin_curve = &tf_top,
                .insert_curve = &tf_bot,
                .outward_hint = out_temp,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = false,
                .origin_outward_mm = 0.24,
                .thickness = 0.0009,
                .nu = 12,
                .nv = 4,
            });
        }

        // =====================================================================
        // 2. MASSETER (Superficial Oblique Rectangular Sheet + Deep Vertical Belly)
        // =====================================================================
        {
            const out_mass = Vec3.init(side * 0.90, -0.08, 0.42).norm();
            const z0 = anc.zygomatic_arch[si][0];
            const z1 = anc.zygomatic_arch[si][1];
            const z2 = anc.zygomatic_arch[si][2];
            const z3 = anc.zygomatic_arch[si][3];

            // Inferior border of anterior 2/3 of zygomatic arch -> keeps ivory bony arch crisp & bare!
            const mass_orig = [3]Vec3{
                z0.add(Vec3.init(-side * 0.0008 * k, -0.0046 * k, 0.0022 * k)),
                z1.add(Vec3.init(-side * 0.0010 * k, -0.0048 * k, 0.0005 * k)),
                z2.add(Vec3.init(-side * 0.0012 * k, -0.0044 * k, -0.0010 * k)),
            };

            const gon = anc.gonial_angle[si];
            const mbody = anc.mandible_body_lat[si];
            // Full anatomical coverage across lateral masseteric tuberosity down to the sculpted gonial corner!
            const mass_ins = [3]Vec3{
                ms.lerpV(mbody, gon, 0.34).add(Vec3.init(0.0, 0.0004 * k, 0.0010 * k)),
                ms.lerpV(mbody, gon, 0.72).add(Vec3.init(0.0, -0.0022 * k, 0.0)),
                gon.add(Vec3.init(0.0, -0.0005 * k, -0.0015 * k)),
            };

            var mass_mid: [3]Vec3 = undefined;
            for (0..3) |i| {
                mass_mid[i] = ms.lerpV(mass_orig[i], mass_ins[i], 0.50).add(out_mass.mul(0.0022 * k * jaw_sleek));
            }

            try mb.addMuscleSheet(.{
                .name = "m_masseter_superficial",
                .origin_curve = &mass_orig,
                .insert_curve = &mass_ins,
                .mid_curve = &mass_mid,
                .outward_hint = out_mass,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.22,
                .insert_outward_mm = 0.22,
                .bone_clearance_mm = 1.0,
                .thickness_out = 0.0068 * jaw_sleek,
                .thickness_in = 0.0020,
                .edge_thick = 0.0011,
                .t_mtj0 = 0.16, // Crisp upper silver aponeurosis band
                .t_mtj1 = 0.93,
                .mtj_feather = 0.10,
                .peak_v = 0.62,
                .fascicle_grooves = 4,
                .nu = 10,
                .nv = 14,
                .color_tone = 0.56,
                .epimysium = 0.18,
                .bio = .{
                    .pcsa_gain = 0.38,
                    .sex_gain = 0.18,
                    .concave_factor = 0.18,
                    .anime_soften = 0.30,
                },
            });

            // 2B. MASSETER — DEEP HEAD (Vertical Belly tucked cleanly deep to posterior superficial edge!)
            const out_deep = Vec3.init(side * 0.96, 0.0, 0.22).norm();
            const deep_orig = ms.lerpV(z2, z3, 0.26).add(Vec3.init(-side * 0.0034 * k, -0.0044 * k, 0.0));
            const deep_ins = ms.lerpV(gon, z3, 0.44).add(Vec3.init(-side * 0.0038 * k, 0.0018 * k, 0.0068 * k));
            const deep_wp = [1]Vec3{
                ms.lerpV(deep_orig, deep_ins, 0.50).add(out_deep.mul(0.0005 * k)),
            };

            try mb.addSculptedMuscle(.{
                .name = "m_masseter_deep",
                .origin = deep_orig,
                .insert = deep_ins,
                .waypoints = &deep_wp,
                .outward_hint = out_deep,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.22,
                .insert_outward_mm = 0.22,
                .bone_clearance_mm = 0.9,
                .tendon_r0 = 0.0044 * jaw_sleek,
                .tendon_r1 = 0.0052 * jaw_sleek,
                .tendon_flat0 = 0.36,
                .tendon_flat1 = 0.36,
                .belly_w = 0.0076 * jaw_sleek,
                .belly_h_out = 0.0038 * jaw_sleek,
                .belly_h_in = 0.0020,
                .t_mtj0 = 0.13,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.09,
                .peak_t = 0.46,
                .pennation = .unipennate,
                .n_stations = 16,
                .n_radial = 12,
                .bio = .{
                    .pcsa_gain = 0.38,
                    .sex_gain = 0.16,
                    .anime_soften = 0.30,
                },
            });
        }

        // =====================================================================
        // 3. STERNOCLEIDOMASTOID (2-Head Iconic V-Architecture!)
        //    3A. Sternal Head: Sleek oblique ribbon w/ razor-crisp silver-white lower tendon!
        //    3B. Clavicular Head: Compact flat strap seated STRICTLY on medial 1/4-1/3 clavicle crest!
        // =====================================================================
        {
            const mast = anc.mastoid[si];
            const nuch4 = anc.superior_nuchal_line[si][4];
            const nuch3 = anc.superior_nuchal_line[si][3];

            // 3A. STERNAL HEAD (Manubrium anterior-superior margin -> Mastoid process)
            const out_scm_s = Vec3.init(side * 0.72, 0.05, 0.69).norm();
            const scm_s_orig = anc.sternum_line[0].add(Vec3.init(side * 0.0052 * k, -0.0032 * k, 0.0030 * k));
            const scm_s_ins = ms.lerpV(mast, nuch4, 0.18).add(Vec3.init(side * 0.0012 * k, 0.0016 * k, -0.0010 * k));

            const scm_in = (0.72 + 0.16 * sp.sex) * (1.0 - 0.80 * st);
            // Curve smoothly around the cylindrical anterolateral neck core (sculpted on male, porcelain-flush on anime!)
            const scm_wp1 = ms.lerpV(scm_s_orig, scm_s_ins, 0.34).add(Vec3.init(side * 0.0044 * k * scm_in, -0.0008 * k, 0.0050 * k * scm_in));
            const scm_wp2 = ms.lerpV(scm_s_orig, scm_s_ins, 0.68).add(Vec3.init(side * 0.0048 * k * scm_in, 0.0008 * k, 0.0038 * k * scm_in));
            const scm_wps = [2]Vec3{ scm_wp1, scm_wp2 };

            try mb.addSculptedMuscle(.{
                .name = "m_scm_sternal",
                .origin = scm_s_orig,
                .insert = scm_s_ins,
                .waypoints = &scm_wps,
                .outward_hint = out_scm_s,
                .origin_part = torso_bit,
                .insert_part = head_bit,
                .wrap_part = torso_bit, // Wrap over clavicle/1st-rib only; never let mandible gonion kick SCM outward!
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.24,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 1.2 * (1.0 - 0.42 * st),
                .tendon_r0 = 0.0034 * (1.0 - 0.42 * st), // Crisp sternal tendon (delicate on stylized anime!)
                .tendon_r1 = 0.0064 * (1.0 - 0.36 * st), // Smooth flat mastoid aponeurosis
                .tendon_flat0 = 0.76,
                .tendon_flat1 = 0.38,
                .belly_w = 0.0124 * neck_sleek,
                .belly_h_out = 0.0056 * neck_sleek * (1.0 - 0.32 * st),
                .belly_h_in = 0.0034,
                .t_mtj0 = 0.16,
                .t_mtj1 = 0.87,
                .mtj_feather = 0.10,
                .mtj_v_skew = 0.04,
                .peak_t = 0.54,
                .pennation = .fusiform,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.64,
                .epimysium = 0.14,
                .bio = .{
                    .pcsa_gain = 0.42,
                    .sex_gain = 0.18,
                    .concave_factor = 0.0,
                    .anime_soften = 0.28,
                },
            });

            // 3B. CLAVICULAR HEAD (Compact Flat Strap seated strictly on MEDIAL 1/4-1/3 clavicle crest,
            //     preserving the concave Greater Supraclavicular Fossa laterally!)
            const out_scm_c = Vec3.init(side * 0.86, 0.28, 0.42).norm();
            const up_post_hint = Vec3.init(0.0, 0.92, -0.39).norm();
            const cl0 = anc.clavicle_curve[si][0];
            const cl1 = anc.clavicle_curve[si][1];
            const cl2 = anc.clavicle_curve[si][2];
            const raw_cl_orig = [3]Vec3{
                ms.lerpV(cl0, cl1, 0.36 - 0.14 * st).add(Vec3.init(0.0, 0.0095 * k, -0.0045 * k)),
                ms.lerpV(cl0, cl1, 0.72 - 0.20 * st).add(Vec3.init(0.0, 0.0095 * k, -0.0050 * k)),
                ms.lerpV(cl1, cl2, 0.08 - 0.06 * st).add(Vec3.init(0.0, 0.0095 * k, -0.0055 * k)),
            };
            var cl_orig: [3]Vec3 = undefined;
            for (0..3) |i| {
                cl_orig[i] = mb.snapper.snapToCortex(raw_cl_orig[i], torso_bit, 0.24, up_post_hint);
            }
            const cl_ins = [3]Vec3{
                mast.add(Vec3.init(side * 0.0006 * k, 0.0020 * k, -0.0025 * k)),
                nuch4.add(Vec3.init(0.0, 0.0005 * k, -0.0012 * k)),
                ms.lerpV(nuch3, nuch4, 0.52),
            };
            var cl_mid: [3]Vec3 = undefined;
            for (0..3) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 2.0;
                cl_mid[i] = ms.lerpV(cl_orig[i], cl_ins[i], 0.50).add(Vec3.init(
                    side * (0.0012 + 0.0008 * uf) * k * scm_in,
                    0.0,
                    (0.0010 - 0.0024 * uf) * k * scm_in,
                ));
            }

            try mb.addMuscleSheet(.{
                .name = "m_scm_clavicular",
                .origin_curve = &cl_orig,
                .insert_curve = &cl_ins,
                .mid_curve = &cl_mid,
                .outward_hint = out_scm_c,
                .origin_part = torso_bit,
                .insert_part = head_bit,
                .wrap_part = torso_bit, // Wrap over clavicle/1st-rib only; never let mandible gonion kick SCM outward!
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.22,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 1.4,
                .thickness_out = 0.0046 * neck_sleek,
                .thickness_in = 0.0018,
                .edge_thick = 0.0008,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.87,
                .mtj_feather = 0.08,
                .peak_v = 0.48,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 18,
                .bio = .{
                    .pcsa_gain = 0.42,
                    .sex_gain = 0.16,
                    .concave_factor = 0.10,
                    .anime_soften = 0.28,
                },
            });
        }

        // =====================================================================
        // 3C. DEEP PREVERTEBRAL CORE: LONGUS COLLI & LONGUS CAPITIS
        //     Clothes the anterior-lateral faces of C1-T1 vertebral bodies & transverse processes
        //     so ZERO naked white cervical vertebrae or inter-muscular air gaps appear laterally!
        // =====================================================================
        {
            const out_longus = Vec3.init(side * 0.48, 0.04, 0.88).norm();
            const lc_orig = [3]Vec3{
                anc.vert_body[7].add(Vec3.init(side * 0.0055 * k, 0.0, 0.0050 * k)),
                ms.lerpV(anc.vert_body[6], anc.transverse[si][6], 0.45).add(Vec3.init(0.0, 0.0, 0.0040 * k)),
                anc.transverse[si][5].add(Vec3.init(-side * 0.0020 * k, 0.0, 0.0020 * k)),
            };
            const lc_ins = [3]Vec3{
                anc.vert_body[0].add(Vec3.init(side * 0.0045 * k, 0.0020 * k, 0.0050 * k)),
                ms.lerpV(anc.vert_body[0], anc.transverse[si][0], 0.48).add(Vec3.init(0.0, 0.0010 * k, 0.0035 * k)),
                anc.transverse[si][1].add(Vec3.init(-side * 0.0020 * k, 0.0, 0.0020 * k)),
            };
            var lc_mid: [3]Vec3 = undefined;
            for (0..3) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 2.0;
                const p_c3 = ms.lerpV(anc.vert_body[3], anc.transverse[si][3], 0.22 + 0.56 * uf);
                lc_mid[i] = p_c3.add(Vec3.init(side * 0.0020 * k, 0.0, (0.0055 - 0.0015 * uf) * k));
            }

            try mb.addMuscleSheet(.{
                .name = "m_longus_colli_capitis",
                .origin_curve = &lc_orig,
                .insert_curve = &lc_ins,
                .mid_curve = &lc_mid,
                .outward_hint = out_longus,
                .origin_part = hn_torso,
                .insert_part = head_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.22,
                .insert_outward_mm = 0.22,
                .bone_clearance_mm = 0.9,
                .thickness_out = 0.0058 * neck_sleek,
                .thickness_in = 0.0032,
                .edge_thick = 0.0014,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.92,
                .mtj_feather = 0.08,
                .peak_v = 0.52,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 14,
                .bio = .{
                    .pcsa_gain = 0.30,
                    .sex_gain = 0.12,
                    .concave_factor = 0.06,
                    .anime_soften = 0.22,
                },
            });
        }

        // =====================================================================
        // 4A. SEMISPINALIS CERVICIS + MULTIFIDUS & SEMISPINALIS CAPITIS
        //     Deep laminar bed (`C1..T2` spinous <-> transverse) + paired nuchal columns -> ZERO posterior gaps!
        // =====================================================================
        {
            const out_scerv = Vec3.init(side * 0.44, 0.06, -0.89).norm();
            const scerv_orig = [4]Vec3{
                anc.transverse[si][4].add(Vec3.init(-side * 0.002 * k, 0.0, -0.0015 * k)),
                anc.transverse[si][5].add(Vec3.init(-side * 0.002 * k, 0.0, -0.0015 * k)),
                anc.transverse[si][6].add(Vec3.init(-side * 0.002 * k, 0.0, -0.0015 * k)),
                anc.transverse[si][7].add(Vec3.init(-side * 0.002 * k, 0.0, -0.0015 * k)),
            };
            const scerv_ins = [4]Vec3{
                anc.spinous[1].add(Vec3.init(side * 0.0032 * k, 0.0, 0.0015 * k)),
                anc.spinous[2].add(Vec3.init(side * 0.0032 * k, 0.0, 0.0015 * k)),
                anc.spinous[3].add(Vec3.init(side * 0.0034 * k, 0.0, 0.0015 * k)),
                anc.spinous[4].add(Vec3.init(side * 0.0034 * k, 0.0, 0.0015 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "m_semispinalis_cervicis",
                .origin_curve = &scerv_orig,
                .insert_curve = &scerv_ins,
                .mid_bias = Vec3.init(side * 0.0022 * k, 0.0, -0.0020 * k),
                .outward_hint = out_scerv,
                .origin_part = hn_torso,
                .insert_part = hn_torso,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.22,
                .insert_outward_mm = 0.22,
                .bone_clearance_mm = 0.9,
                .thickness_out = 0.0052 * neck_sleek,
                .thickness_in = 0.0032,
                .edge_thick = 0.0014,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.08,
                .peak_v = 0.50,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 12,
                .bio = .{
                    .pcsa_gain = 0.36,
                    .sex_gain = 0.14,
                    .concave_factor = 0.08,
                    .anime_soften = 0.24,
                },
            });

            const out_semi = Vec3.init(side * 0.22, 0.08, -0.97).norm();
            const semi_orig = [3]Vec3{
                anc.transverse[si][6].add(Vec3.init(-side * 0.004 * k, 0.0, -0.001 * k)),
                anc.transverse[si][7].add(Vec3.init(-side * 0.002 * k, 0.0, -0.001 * k)),
                anc.transverse[si][8].add(Vec3.init(0.0, 0.0, -0.001 * k)),
            };
            const semi_ins = [3]Vec3{
                anc.superior_nuchal_line[si][0].add(Vec3.init(side * 0.0045 * k, -0.0052 * k, -0.0010 * k)),
                anc.superior_nuchal_line[si][1].add(Vec3.init(side * 0.0012 * k, -0.0054 * k, -0.0010 * k)),
                anc.superior_nuchal_line[si][2].add(Vec3.init(-side * 0.0012 * k, -0.0050 * k, -0.0010 * k)),
            };
            var semi_mid: [3]Vec3 = undefined;
            for (0..3) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 2.0;
                const p_c3_lam = ms.lerpV(anc.spinous[3], anc.transverse[si][3], 0.34 + 0.42 * uf);
                semi_mid[i] = p_c3_lam.add(Vec3.init(side * 0.0032 * k, 0.0, -0.0018 * k));
            }

            try mb.addMuscleSheet(.{
                .name = "m_semispinalis_capitis",
                .origin_curve = &semi_orig,
                .insert_curve = &semi_ins,
                .mid_curve = &semi_mid,
                .outward_hint = out_semi,
                .origin_part = hn_torso,
                .insert_part = head_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.24,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 1.3,
                .thickness_out = 0.0058 * neck_sleek,
                .thickness_in = 0.0024,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.08,
                .peak_v = 0.54,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 14,
                .bio = .{
                    .pcsa_gain = 0.44,
                    .sex_gain = 0.18,
                    .concave_factor = 0.10,
                    .anime_soften = 0.26,
                },
            });
        }

        // =====================================================================
        // 4B. SPLENIUS CAPITIS (Superficial Oblique Cervical Bandage Sheet!)
        //     Wraps snugly around the cylindrical posterior-lateral cervical column!
        // =====================================================================
        {
            const out_spl = Vec3.init(side * 0.64, 0.12, -0.76).norm();

            const spl_orig = [5]Vec3{
                anc.spinous[4].add(Vec3.init(side * 0.0038 * k, 0.0, -0.0012 * k)), // C5
                anc.spinous[5].add(Vec3.init(side * 0.0040 * k, 0.0, -0.0014 * k)), // C6
                anc.spinous[6].add(Vec3.init(side * 0.0040 * k, 0.0, -0.0015 * k)), // C7
                anc.spinous[7].add(Vec3.init(side * 0.0040 * k, 0.0, -0.0015 * k)), // T1
                anc.spinous[8].add(Vec3.init(side * 0.0038 * k, 0.0, -0.0015 * k)), // T2
            };
            const spl_ins = [5]Vec3{
                anc.superior_nuchal_line[si][1].add(Vec3.init(side * 0.0015 * k, -0.0018 * k, -0.0012 * k)),
                anc.superior_nuchal_line[si][2].add(Vec3.init(0.0, -0.0018 * k, -0.0012 * k)),
                anc.superior_nuchal_line[si][3].add(Vec3.init(0.0, -0.0018 * k, -0.0012 * k)),
                anc.superior_nuchal_line[si][4].add(Vec3.init(0.0, -0.0018 * k, -0.0012 * k)),
                anc.mastoid[si].add(Vec3.init(side * 0.0005 * k, 0.0018 * k, -0.0038 * k)),
            };
            var spl_mid: [5]Vec3 = undefined;
            for (0..5) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 4.0;
                const base = ms.lerpV(spl_orig[i], spl_ins[i], 0.50);
                const c_ref = anc.transverse[si][1 + @min(i, 4)];
                const blend_lat = ms.lerpV(base, c_ref, 0.34);
                spl_mid[i] = blend_lat.add(Vec3.init(
                    side * (0.0036 + 0.0018 * uf) * k * neck_sleek,
                    0.0008 * k,
                    -(0.0078 - 0.0022 * uf) * k * neck_sleek,
                ));
            }

            try mb.addMuscleSheet(.{
                .name = "m_splenius_capitis",
                .origin_curve = &spl_orig,
                .insert_curve = &spl_ins,
                .mid_curve = &spl_mid,
                .outward_hint = out_spl,
                .origin_part = hn_torso,
                .insert_part = head_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.24,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 1.6,
                .thickness_out = 0.0058 * neck_sleek,
                .thickness_in = 0.0026,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.07,
                .peak_v = 0.50,
                .fascicle_grooves = 4,
                .nu = 12,
                .nv = 16,
                .color_tone = 0.48,
                .epimysium = 0.16,
                .bio = .{
                    .pcsa_gain = 0.46,
                    .sex_gain = 0.18,
                    .concave_factor = 0.12,
                    .anime_soften = 0.26,
                },
            });
        }

        // =====================================================================
        // 5. LEVATOR SCAPULAE (Continuous 4-Slip Sheet: C1-C4 Transverse -> Superior Angle of Scapula)
        //    Seals the posterolateral cervical wall snugly between Scalenus Medius & Splenius Capitis!
        // =====================================================================
        {
            const out_lev = Vec3.init(side * 0.80, 0.16, -0.58).norm();
            const lev_orig = [4]Vec3{
                anc.transverse[si][0].add(Vec3.init(0.0, 0.0, -0.0012 * k)),
                anc.transverse[si][1].add(Vec3.init(0.0, 0.0, -0.0012 * k)),
                anc.transverse[si][2].add(Vec3.init(0.0, 0.0, -0.0012 * k)),
                anc.transverse[si][3].add(Vec3.init(0.0, 0.0, -0.0015 * k)),
            };
            const sup_ang = anc.scapula_medial[si][0];
            const sp_root = anc.scapula_medial[si][1];
            const lev_ins = [4]Vec3{
                sup_ang.add(Vec3.init(-side * 0.0015 * k, 0.0010 * k, -0.0012 * k)),
                ms.lerpV(sup_ang, sp_root, 0.22).add(Vec3.init(-side * 0.0010 * k, 0.0, -0.0012 * k)),
                ms.lerpV(sup_ang, sp_root, 0.44).add(Vec3.init(-side * 0.0008 * k, 0.0, -0.0012 * k)),
                ms.lerpV(sup_ang, sp_root, 0.66).add(Vec3.init(-side * 0.0008 * k, 0.0, -0.0012 * k)),
            };
            var lev_mid: [4]Vec3 = undefined;
            for (0..4) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 3.0;
                const chord = ms.lerpV(lev_orig[i], lev_ins[i], 0.50);
                // True Bezier tuck (`chord + (guide - chord) * gain`) hugs the C5-C6 transverse column
                // strictly inside `neck_rx` so `levator_scapulae` never tents into a shoulder pyramid!
                const c5_ref = anc.transverse[si][4 + (i / 2)].add(Vec3.init(
                    side * 0.0016 * k * neck_sleek,
                    -0.0025 * st * k,
                    -0.0034 * k * neck_sleek,
                ));
                const hugged = ms.lerpV(chord, c5_ref, (0.52 + 0.28 * st) * (1.0 - 0.20 * uf));
                lev_mid[i] = chord.add(hugged.sub(chord).mul(1.75));
            }

            try mb.addMuscleSheet(.{
                .name = "m_levator_scapulae",
                .origin_curve = &lev_orig,
                .insert_curve = &lev_ins,
                .mid_curve = &lev_mid,
                .outward_hint = out_lev,
                .origin_part = hn_torso,
                .insert_part = torso_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.24,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 1.4 * (1.0 - 0.35 * st),
                .thickness_out = 0.0052 * neck_sleek * (1.0 - 0.32 * st),
                .thickness_in = 0.0026,
                .edge_thick = 0.0011,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.08,
                .peak_v = 0.52,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 16,
                .bio = .{
                    .pcsa_gain = 0.44,
                    .sex_gain = 0.18,
                    .concave_factor = 0.12,
                    .anime_soften = 0.26,
                },
            });
        }

        // =====================================================================
        // 6A. ANTERIOR NECK: DEEP STERNOTHYROID-THYROHYOID LARYNGEAL BED,
        //     STERNOHYOID, OMOHYOID, & CRISP HORIZONTAL SUPRAHYOID SUBMENTAL FLOOR!
        // =====================================================================
        {
            const hyoid_pos = anc.hyoid.add(Vec3.init(0.0, 0.0042 * k, 0.0022 * k));

            // 6A-0. DEEP STERNOTHYROID + THYROHYOID & LARYNGEAL/TRACHEAL BED
            //       Seals the visceral space between sternohyoid, SCM & prevertebral column,
            //       with subtle anatomical thyroid cartilage prominence (smooth female, crisp male)!
            const out_st_th = Vec3.init(side * 0.44, 0.04, 0.90).norm();
            const st_th_orig = [3]Vec3{
                anc.sternum_line[0].add(Vec3.init(side * 0.0028 * k, -0.0032 * k, -0.0022 * k)),
                anc.sternum_line[0].add(Vec3.init(side * 0.0105 * k, -0.0035 * k, -0.0035 * k)),
                ms.lerpV(anc.sternum_line[0], anc.rib_ant_mid[si][0], 0.34).add(Vec3.init(0.0, 0.0020 * k, -0.0030 * k)),
            };
            const st_th_ins = [3]Vec3{
                hyoid_pos.add(Vec3.init(side * 0.0022 * k, 0.0018 * k, 0.0010 * k)),
                hyoid_pos.add(Vec3.init(side * 0.0110 * k, 0.0015 * k, -0.0018 * k)),
                hyoid_pos.add(Vec3.init(side * 0.0185 * k, 0.0020 * k, -0.0075 * k)),
            };
            const larynx_prom = (0.0018 + 0.0032 * sp.sex) * (1.0 - 0.65 * st) * k;
            var st_th_mid: [3]Vec3 = undefined;
            for (0..3) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 2.0;
                const chord = ms.lerpV(st_th_orig[i], st_th_ins[i], 0.58);
                st_th_mid[i] = chord.add(Vec3.init(
                    side * 0.0018 * uf * k,
                    0.0,
                    larynx_prom * (1.0 - 0.70 * uf) + 0.0022 * k,
                ));
            }

            try mb.addMuscleSheet(.{
                .name = "m_sternothyroid_thyrohyoid",
                .origin_curve = &st_th_orig,
                .insert_curve = &st_th_ins,
                .mid_curve = &st_th_mid,
                .outward_hint = out_st_th,
                .origin_part = torso_bit,
                .insert_part = head_bit,
                .wrap_part = torso_bit, // Wrap over clavicle/1st-rib only; never let mandible gonion kick SCM outward!
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = false,
                .origin_outward_mm = 0.22,
                .thickness_out = 0.0042 * neck_sleek,
                .thickness_in = 0.0048,
                .edge_thick = 0.0014,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.08,
                .peak_v = 0.58,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 14,
                .bio = .{
                    .pcsa_gain = 0.24,
                    .sex_gain = 0.14,
                    .anime_soften = 0.28,
                },
            });

            // 6A-1. STERNOHYOID (Compact Parallel Flat Anterior Tracheal Ribbons!)
            const out_sh = Vec3.init(side * 0.20, 0.04, 0.98).norm();
            const sh_orig = anc.sternum_line[0].add(Vec3.init(side * 0.0058 * k, -0.0024 * k, -0.0012 * k));
            const sh_ins = hyoid_pos.add(Vec3.init(side * 0.0062 * k, 0.0016 * k, 0.0022 * k));
            const sh_wp = [1]Vec3{
                ms.lerpV(sh_orig, sh_ins, 0.56).add(Vec3.init(side * 0.0004 * k, 0.0, 0.0028 * k + larynx_prom * 0.65)),
            };

            try mb.addSculptedMuscle(.{
                .name = "m_sternohyoid",
                .origin = sh_orig,
                .insert = sh_ins,
                .waypoints = &sh_wp,
                .outward_hint = out_sh,
                .origin_part = torso_bit,
                .insert_part = head_bit,
                .wrap_part = torso_bit, // Wrap over clavicle/1st-rib only; never let mandible gonion kick SCM outward!
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = false,
                .origin_outward_mm = 0.24,
                .tendon_r0 = 0.0058,
                .tendon_r1 = 0.0054,
                .tendon_flat0 = 0.32,
                .tendon_flat1 = 0.32,
                .belly_w = 0.0086 * neck_sleek,
                .belly_h_out = 0.0025,
                .belly_h_in = 0.0018,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.91,
                .mtj_feather = 0.08,
                .peak_t = 0.52,
                .pennation = .fusiform,
                .n_stations = 16,
                .n_radial = 12,
                .bio = .{
                    .pcsa_gain = 0.22,
                    .sex_gain = 0.12,
                    .anime_soften = 0.28,
                },
            });

            // 6A-2. OMOHYOID (Slender 2-Belly Strap Tucked Snugly Deep to SCM & Posterior to Clavicle!)
            const out_omo = Vec3.init(side * 0.66, 0.20, 0.72).norm();
            const omo_orig = hyoid_pos.add(Vec3.init(side * 0.0145 * k, -0.0015 * k, -0.0015 * k));
            const omo_ins = ms.lerpV(anc.scapula_medial[si][0], anc.coracoid[si], 0.24)
                .add(Vec3.init(0.0, 0.0020 * k, 0.0));
            const cl_sling = ms.lerpV(anc.clavicle_curve[si][1], anc.clavicle_curve[si][2], 0.45);
            const rib1_mid = ms.lerpV(anc.rib_ant_mid[si][0], anc.rib_post_angle[si][0], 0.36);
            const omo_pulley = Vec3.init(
                cl_sling.x * 0.88,
                @min(cl_sling.y - 0.0010 * k, rib1_mid.y + 0.0040 * k),
                cl_sling.z - 0.0075 * k,
            );
            const omo_wps = [1]Vec3{omo_pulley};

            try mb.addSculptedMuscle(.{
                .name = "m_omohyoid",
                .origin = omo_orig,
                .insert = omo_ins,
                .waypoints = &omo_wps,
                .outward_hint = out_omo,
                .origin_part = head_bit,
                .insert_part = torso_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = false,
                .snap_insert = true,
                .wrap_bone = true,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 1.3,
                .tendon_r0 = 0.0030,
                .tendon_r1 = 0.0032,
                .tendon_flat0 = 0.36,
                .tendon_flat1 = 0.36,
                .belly_w = 0.0044 * neck_sleek,
                .belly_h_out = 0.0020,
                .belly_h_in = 0.0014,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.08,
                .peak_t = 0.30,
                .pennation = .fusiform,
                .n_stations = 18,
                .n_radial = 10,
                .bio = .{
                    .pcsa_gain = 0.22,
                    .sex_gain = 0.12,
                    .anime_soften = 0.28,
                },
            });

            // 6A-3. SUPRAHYOID / MYLOHYOID + ANTERIOR DIGASTRIC FLOOR
            //       Strictly confined inside the anterior mandibular horseshoe (`chin -> mandible_body_lat`)
            //       so its `-Y` inferior normal NEVER protrudes past `gonion` into the lateral neck!
            const out_subm = Vec3.init(side * 0.24, -0.90, 0.36).norm();
            const chin = anc.chin_menton;
            const mbody = anc.mandible_body_lat[si];
            const subm_orig = [3]Vec3{
                chin.add(Vec3.init(side * 0.0025 * k, -0.0020 * k, -0.0045 * k)),
                ms.lerpV(chin, mbody, 0.48).add(Vec3.init(-side * 0.0015 * k, -0.0018 * k, -0.0030 * k)),
                ms.lerpV(chin, mbody, 0.88).add(Vec3.init(-side * 0.0035 * k, -0.0015 * k, -0.0025 * k)),
            };
            const subm_ins = [3]Vec3{
                hyoid_pos.add(Vec3.init(side * 0.0020 * k, 0.0012 * k, 0.0025 * k)),
                hyoid_pos.add(Vec3.init(side * 0.0085 * k, 0.0012 * k, 0.0005 * k)),
                hyoid_pos.add(Vec3.init(side * 0.0145 * k, 0.0018 * k, -0.0035 * k)),
            };

            try mb.addMuscleSheet(.{
                .name = "m_suprahyoid_floor",
                .origin_curve = &subm_orig,
                .insert_curve = &subm_ins,
                .mid_bias = Vec3.init(0.0, 0.0020 * k, -0.0015 * k),
                .outward_hint = out_subm,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = false,
                .origin_outward_mm = 0.22,
                .thickness_out = 0.0026 * jaw_sleek,
                .thickness_in = 0.0020,
                .edge_thick = 0.0009,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.08,
                .peak_v = 0.45,
                .fascicle_grooves = 2,
                .nu = 6,
                .nv = 8,
                .bio = .{
                    .pcsa_gain = 0.22,
                    .sex_gain = 0.12,
                    .anime_soften = 0.28,
                },
            });
        }

        // =====================================================================
        // 6B. SCALENUS GROUP (Continuous C1-C6 Shingled Lateral Cervical Wall — ZERO Gaps!)
        // =====================================================================
        {
            const rib1_ant = anc.rib_ant_mid[si][0];
            const rib1_post = anc.rib_post_angle[si][0];
            const rib_up = Vec3.init(side * 0.22, 0.95, 0.20).norm();

            // 6B-1. SCALENUS MEDIUS (Full C1-C6 Transverse Column -> Superior 1st Rib!)
            const out_scm_med = Vec3.init(side * 0.94, 0.20, 0.24).norm();
            const smed_orig = [5]Vec3{
                anc.transverse[si][0].add(Vec3.init(0.0, -0.001 * k, 0.0005 * k)),
                anc.transverse[si][1].add(Vec3.init(0.0, 0.0, 0.0005 * k)),
                anc.transverse[si][2].add(Vec3.init(0.0, 0.0, 0.0)),
                anc.transverse[si][4].add(Vec3.init(0.0, 0.0, -0.0005 * k)),
                anc.transverse[si][5].add(Vec3.init(0.0, 0.0, -0.0010 * k)),
            };
            const smed_ins_raw = [5]Vec3{
                ms.lerpV(rib1_ant, rib1_post, 0.36).add(Vec3.init(0.0, 0.0070 * k, 0.0)),
                ms.lerpV(rib1_ant, rib1_post, 0.48).add(Vec3.init(0.0, 0.0070 * k, 0.0)),
                ms.lerpV(rib1_ant, rib1_post, 0.60).add(Vec3.init(0.0, 0.0070 * k, 0.0)),
                ms.lerpV(rib1_ant, rib1_post, 0.72).add(Vec3.init(0.0, 0.0070 * k, 0.0)),
                ms.lerpV(rib1_ant, rib1_post, 0.84).add(Vec3.init(0.0, 0.0070 * k, 0.0)),
            };
            var smed_ins: [5]Vec3 = undefined;
            var smed_mid: [5]Vec3 = undefined;
            for (0..5) |i| {
                smed_ins[i] = mb.snapper.snapToCortex(smed_ins_raw[i], torso_bit, 0.24, rib_up);
                const chord = ms.lerpV(smed_orig[i], smed_ins[i], 0.50);
                const c5_tuck = anc.transverse[si][5].add(Vec3.init(side * 0.0014 * k * neck_sleek, 0.0, 0.0));
                const hugged = ms.lerpV(chord, c5_tuck, 0.36 + 0.38 * st);
                smed_mid[i] = chord.add(hugged.sub(chord).mul(1.75));
            }

            try mb.addMuscleSheet(.{
                .name = "m_scalenus_medius",
                .origin_curve = &smed_orig,
                .insert_curve = &smed_ins,
                .mid_curve = &smed_mid,
                .outward_hint = out_scm_med,
                .origin_part = hn_torso,
                .insert_part = torso_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.24,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 1.3 * (1.0 - 0.35 * st),
                .thickness_out = 0.0052 * neck_sleek * (1.0 - 0.30 * st),
                .thickness_in = 0.0028,
                .edge_thick = 0.0011,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.08,
                .peak_v = 0.50,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 16,
                .bio = .{
                    .pcsa_gain = 0.38,
                    .sex_gain = 0.16,
                    .concave_factor = 0.12,
                    .anime_soften = 0.26,
                },
            });

            // 6B-2. SCALENUS ANTERIOR (Broad Anterior Sheet: C2-C6 Anterior Tubercles -> 1st Rib Scalene Tubercle)
            const out_sca = Vec3.init(side * 0.76, 0.18, 0.62).norm();
            const sca_orig = [4]Vec3{
                anc.transverse[si][1].add(Vec3.init(0.0, 0.0, 0.0030 * k)),
                anc.transverse[si][2].add(Vec3.init(0.0, 0.0, 0.0035 * k)),
                anc.transverse[si][3].add(Vec3.init(0.0, 0.0, 0.0035 * k)),
                anc.transverse[si][5].add(Vec3.init(0.0, 0.0, 0.0035 * k)),
            };
            const sca_ins_raw = [4]Vec3{
                ms.lerpV(rib1_ant, rib1_post, 0.18).add(Vec3.init(0.0, 0.0070 * k, 0.0)),
                ms.lerpV(rib1_ant, rib1_post, 0.24).add(Vec3.init(0.0, 0.0070 * k, 0.0)),
                ms.lerpV(rib1_ant, rib1_post, 0.30).add(Vec3.init(0.0, 0.0070 * k, 0.0)),
                ms.lerpV(rib1_ant, rib1_post, 0.36).add(Vec3.init(0.0, 0.0070 * k, 0.0)),
            };
            var sca_ins: [4]Vec3 = undefined;
            for (0..4) |i| {
                sca_ins[i] = mb.snapper.snapToCortex(sca_ins_raw[i], torso_bit, 0.24, rib_up);
            }

            try mb.addMuscleSheet(.{
                .name = "m_scalenus_anterior",
                .origin_curve = &sca_orig,
                .insert_curve = &sca_ins,
                .mid_bias = Vec3.init(side * 0.0010 * k, 0.0, 0.0015 * k),
                .outward_hint = out_sca,
                .origin_part = hn_torso,
                .insert_part = torso_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.24,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 1.2,
                .thickness_out = 0.0046 * neck_sleek,
                .thickness_in = 0.0026,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.08,
                .peak_v = 0.48,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 14,
                .bio = .{
                    .pcsa_gain = 0.36,
                    .sex_gain = 0.16,
                    .concave_factor = 0.10,
                    .anime_soften = 0.26,
                },
            });

            // 6B-3. SCALENUS POSTERIOR (Sleek Flat Posterior Slip tucked tight between Medius & Levator!)
            const out_scp = Vec3.init(side * 0.90, 0.22, -0.38).norm();
            const scp_orig = anc.transverse[si][4].mul(0.55).add(anc.transverse[si][5].mul(0.45));
            const scp_ins_raw = ms.lerpV(anc.rib_post_angle[si][1], anc.rib_lat[si][0], 0.34)
                .add(Vec3.init(0.0, 0.0065 * k, 0.0));
            const scp_ins = mb.snapper.snapToCortex(scp_ins_raw, torso_bit, 0.24, rib_up);
            const scp_wp = [1]Vec3{
                ms.lerpV(scp_orig, scp_ins, 0.50).add(Vec3.init(side * 0.0004 * k, 0.0005 * k, -0.0008 * k)),
            };

            try mb.addSculptedMuscle(.{
                .name = "m_scalenus_posterior",
                .origin = scp_orig,
                .insert = scp_ins,
                .waypoints = &scp_wp,
                .outward_hint = out_scp,
                .origin_part = hn_torso,
                .insert_part = torso_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.24,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 1.3,
                .tendon_r0 = 0.0038,
                .tendon_r1 = 0.0048,
                .tendon_flat0 = 0.44,
                .tendon_flat1 = 0.40,
                .belly_w = 0.0068 * neck_sleek,
                .belly_h_out = 0.0035 * neck_sleek,
                .belly_h_in = 0.0024,
                .t_mtj0 = 0.11,
                .t_mtj1 = 0.87,
                .mtj_feather = 0.08,
                .peak_t = 0.50,
                .pennation = .fusiform,
                .n_stations = 16,
                .n_radial = 12,
                .color_tone = 0.34,
                .epimysium = 0.16,
                .bio = .{
                    .pcsa_gain = 0.34,
                    .sex_gain = 0.16,
                    .anime_soften = 0.26,
                },
            });
        }
    }

    // =========================================================================
    // 7. CRANIOFACIAL MUSCULATURE & GALEA APONEUROTICA (`ref_01` & `ref_05`!)
    //    Flat porcelain-thin skull-hugging sheets (`addMuscleSheet`, 1.4-2.4mm thick on real,
    //    0.28x on anime) — zero puffy snout rings or socket plugs, crisp bony orbits & jaw!
    // =========================================================================
    {
        const atlas = mb.atlas;
        const face_s: f32 = 1.0 - 0.72 * st;
        const face_bio: ms.MuscleBioProfile = .{
            .pcsa_gain = 0.16,
            .tendon_mass_gain = 0.03,
            .sex_gain = 0.10,
            .anime_soften = 0.34,
        };
        const skull_z = sp.head_d * 0.50;
        const y_eye = sp.yEye();
        const y_nose = sp.yNose();
        const y_mouth = sp.yMouth();
        const y_crown = sp.yCrown();
        const y_fore_hi = ms.lerp(y_eye, y_crown, 0.50);
        const y_brow = y_eye + sp.eye_half_h * 1.10;
        const y_occ_top = anc.inion.y + 0.036 * k;

        // 7A. Galea Aponeurotica (Epicranial Aponeurosis — broad pearlescent cranial vault skull cap!)
        {
            const galea_w_front = sp.head_w * 0.40;
            const galea_w_mid = sp.head_w * 0.44;
            const galea_w_back = sp.head_w * 0.38;
            const g_orig = [5]Vec3{
                atlas.pt(.head, Vec3.init(-galea_w_front, y_fore_hi, skull_z * 0.86)),
                atlas.pt(.head, Vec3.init(-galea_w_front * 0.50, y_fore_hi + 0.005 * k, skull_z * 0.96)),
                atlas.pt(.head, Vec3.init(0.0, y_fore_hi + 0.007 * k, skull_z * 0.99)),
                atlas.pt(.head, Vec3.init(galea_w_front * 0.50, y_fore_hi + 0.005 * k, skull_z * 0.96)),
                atlas.pt(.head, Vec3.init(galea_w_front, y_fore_hi, skull_z * 0.86)),
            };
            const g_mid = [5]Vec3{
                atlas.pt(.head, Vec3.init(-galea_w_mid, y_crown + 0.001 * k, -0.008 * k)),
                atlas.pt(.head, Vec3.init(-galea_w_mid * 0.50, y_crown + 0.012 * k, -0.006 * k)),
                atlas.pt(.head, Vec3.init(0.0, y_crown + 0.015 * k, -0.005 * k)),
                atlas.pt(.head, Vec3.init(galea_w_mid * 0.50, y_crown + 0.012 * k, -0.006 * k)),
                atlas.pt(.head, Vec3.init(galea_w_mid, y_crown + 0.001 * k, -0.008 * k)),
            };
            const g_ins = [5]Vec3{
                atlas.pt(.head, Vec3.init(-galea_w_back, y_occ_top, -skull_z * 0.86)),
                atlas.pt(.head, Vec3.init(-galea_w_back * 0.50, y_occ_top + 0.004 * k, -skull_z * 0.96)),
                atlas.pt(.head, Vec3.init(0.0, y_occ_top + 0.006 * k, -skull_z * 0.99)),
                atlas.pt(.head, Vec3.init(galea_w_back * 0.50, y_occ_top + 0.004 * k, -skull_z * 0.96)),
                atlas.pt(.head, Vec3.init(galea_w_back, y_occ_top, -skull_z * 0.86)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "a_galea_aponeurotica",
                .origin_curve = &g_orig,
                .mid_curve = &g_mid,
                .insert_curve = &g_ins,
                .outward_hint = Vec3.init(0.0, 1.0, 0.0),
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.24,
                .insert_outward_mm = 0.24,
                .bone_clearance_mm = 0.50 * (0.45 + 0.55 * face_s),
                .thickness = 0.0011 * (0.45 + 0.55 * face_s),
                .nu = 16,
                .nv = 14,
            });
        }

        // 7B. Bilateral Craniofacial Flat Écorché Ribbons (Frontalis, Occipitalis, Periorbital Rim Sheet,
        //     Flat Alveolar Orbicularis Oris, Slim Malar Zygomaticus, Buccinator, Chin Depressor!)
        for ([2]f32{ 1.0, -1.0 }) |side| {
            const si = ba.sideIdx(side);
            const front_w = sp.head_w * 0.36;

            // (i) Occipitofrontalis — Frontalis Belly (Sleek forehead sheet: Supraorbital arch -> Anterior Galea!)
            {
                const out_fr = Vec3.init(side * 0.24, 0.26, 0.93).norm();
                const fr_orig = [4]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.002 * k, y_brow, skull_z * 1.02)),
                    atlas.pt(.head, Vec3.init(side * front_w * 0.35, y_brow + 0.002 * k, skull_z * 0.98)),
                    atlas.pt(.head, Vec3.init(side * front_w * 0.70, y_brow, skull_z * 0.91)),
                    atlas.pt(.head, Vec3.init(side * front_w, y_brow - 0.003 * k, skull_z * 0.82)),
                };
                const fr_ins = [4]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.002 * k, y_fore_hi + 0.007 * k, skull_z * 0.98)),
                    atlas.pt(.head, Vec3.init(side * front_w * 0.35, y_fore_hi + 0.006 * k, skull_z * 0.95)),
                    atlas.pt(.head, Vec3.init(side * front_w * 0.70, y_fore_hi + 0.003 * k, skull_z * 0.88)),
                    atlas.pt(.head, Vec3.init(side * front_w, y_fore_hi - 0.001 * k, skull_z * 0.80)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_frontalis",
                    .origin_curve = &fr_orig,
                    .insert_curve = &fr_ins,
                    .outward_hint = out_fr,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.25,
                    .insert_outward_mm = 0.25,
                    .bone_clearance_mm = 1.25 * (0.45 + 0.55 * face_s),
                    .thickness_out = 0.0022 * face_s,
                    .thickness_in = 0.0005,
                    .edge_thick = 0.0005,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.78,
                    .mtj_feather = 0.16,
                    .peak_v = 0.45,
                    .fascicle_grooves = 3,
                    .nu = 12,
                    .nv = 12,
                    .color_tone = 0.62,
                    .epimysium = 0.16,
                    .bio = face_bio,
                });
            }

            // (ii) Occipitofrontalis — Occipitalis Belly (`ref_01` & `ref_05` posterior skull base!)
            {
                const out_oc = Vec3.init(side * 0.28, 0.12, -0.95).norm();
                const occ_orig = [4]Vec3{
                    anc.superior_nuchal_line[si][0].add(Vec3.init(side * 0.003 * k, 0.002 * k, 0.0)),
                    anc.superior_nuchal_line[si][1].add(Vec3.init(0.0, 0.002 * k, 0.0)),
                    anc.superior_nuchal_line[si][2].add(Vec3.init(0.0, 0.002 * k, 0.0)),
                    anc.superior_nuchal_line[si][3].add(Vec3.init(0.0, 0.002 * k, 0.0)),
                };
                const occ_ins = [4]Vec3{
                    occ_orig[0].add(Vec3.init(0.0, 0.036 * k, -0.004 * k)),
                    occ_orig[1].add(Vec3.init(0.0, 0.036 * k, -0.004 * k)),
                    occ_orig[2].add(Vec3.init(0.0, 0.034 * k, -0.003 * k)),
                    occ_orig[3].add(Vec3.init(0.0, 0.030 * k, -0.002 * k)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_occipitalis",
                    .origin_curve = &occ_orig,
                    .insert_curve = &occ_ins,
                    .outward_hint = out_oc,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.24,
                    .insert_outward_mm = 0.24,
                    .bone_clearance_mm = 1.05 * (0.45 + 0.55 * face_s),
                    .thickness_out = 0.0025 * face_s,
                    .thickness_in = 0.0007,
                    .edge_thick = 0.0005,
                    .t_mtj0 = 0.12,
                    .t_mtj1 = 0.78,
                    .mtj_feather = 0.15,
                    .peak_v = 0.48,
                    .fascicle_grooves = 3,
                    .nu = 10,
                    .nv = 10,
                    .color_tone = 0.48,
                    .epimysium = 0.16,
                    .bio = face_bio,
                });
            }

            // (iii) Orbicularis Oculi — Flat Periorbital Rim Sheet (strictly frames the OUTER bony orbital rim,
            //       leaving the dark recessed eye socket 100% hollow & unobstructed!)
            {
                const out_eye = Vec3.init(side * 0.28, 0.04, 0.96).norm();
                const ex_c = side * sp.eye_x;
                const rx_in = sp.eye_half_w * 0.96;
                const ry_in = sp.eye_half_h * 0.94;
                const rx_out = rx_in + 0.0105 * k;
                const ry_out = ry_in + 0.0092 * k;

                var oo_u_in: [5]Vec3 = undefined;
                var oo_u_out: [5]Vec3 = undefined;
                var oo_l_in: [5]Vec3 = undefined;
                var oo_l_out: [5]Vec3 = undefined;
                for (0..5) |ai| {
                    const f = @as(f32, @floatFromInt(ai)) / 4.0;
                    const ang = ms.lerp(0.06, 0.94, f) * std.math.pi;
                    const ca = @cos(ang);
                    const sa = @sin(ang);
                    oo_u_in[ai] = atlas.pt(.head, Vec3.init(ex_c - side * ca * rx_in, y_eye + sa * ry_in, skull_z * 0.98));
                    oo_u_out[ai] = atlas.pt(.head, Vec3.init(ex_c - side * ca * rx_out, y_eye + sa * ry_out, skull_z * 0.95));
                    oo_l_in[ai] = atlas.pt(.head, Vec3.init(ex_c - side * ca * rx_in, y_eye - sa * ry_in, skull_z * 0.96));
                    oo_l_out[ai] = atlas.pt(.head, Vec3.init(ex_c - side * ca * rx_out, y_eye - sa * ry_out, skull_z * 0.93));
                }
                try mb.addMuscleSheet(.{
                    .name = "m_orbicularis_oculi_sup",
                    .origin_curve = &oo_u_in,
                    .insert_curve = &oo_u_out,
                    .mid_bias = out_eye.mul(0.0005 * k * face_s),
                    .outward_hint = out_eye,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.22,
                    .insert_outward_mm = 0.22,
                    .bone_clearance_mm = 0.65 * (0.45 + 0.55 * face_s),
                    .thickness_out = 0.0012 * face_s,
                    .thickness_in = 0.0004,
                    .edge_thick = 0.0004,
                    .t_mtj0 = 0.04,
                    .t_mtj1 = 0.94,
                    .peak_v = 0.48,
                    .fascicle_grooves = 2,
                    .nu = 12,
                    .nv = 6,
                    .color_tone = 0.66,
                    .epimysium = 0.14,
                    .bio = face_bio,
                });
                try mb.addMuscleSheet(.{
                    .name = "m_orbicularis_oculi_inf",
                    .origin_curve = &oo_l_in,
                    .insert_curve = &oo_l_out,
                    .mid_bias = out_eye.mul(0.0005 * k * face_s),
                    .outward_hint = out_eye,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.22,
                    .insert_outward_mm = 0.22,
                    .bone_clearance_mm = 0.65 * (0.45 + 0.55 * face_s),
                    .thickness_out = 0.0012 * face_s,
                    .thickness_in = 0.0004,
                    .edge_thick = 0.0004,
                    .t_mtj0 = 0.04,
                    .t_mtj1 = 0.94,
                    .peak_v = 0.48,
                    .fascicle_grooves = 2,
                    .nu = 12,
                    .nv = 6,
                    .color_tone = 0.64,
                    .epimysium = 0.14,
                    .bio = face_bio,
                });
            }

            // (iv) Flat Alveolar Orbicularis Oris Sheets (smoothly curving in front of teeth — ZERO dental poke!)
            const mouth_w = @max(sp.mouth_half_w * 1.10, 0.020 * k);
            const modiolus_raw = atlas.pt(.head, Vec3.init(side * mouth_w, y_mouth, skull_z * 0.90));
            const modiolus = mb.snapper.snapToCortex(
                modiolus_raw,
                head_bit,
                0.70 * (0.45 + 0.55 * face_s),
                Vec3.init(side * 0.48, 0.0, 0.88).norm(),
            );
            {
                const out_lip = Vec3.init(side * 0.22, 0.0, 0.97).norm();
                const oo_top_o = [4]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.0005 * k, y_mouth + 0.0016 * k, skull_z * 0.98)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.38, y_mouth + 0.0015 * k, skull_z * 0.96)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.74, y_mouth + 0.0010 * k, skull_z * 0.92)),
                    modiolus,
                };
                const oo_top_i = [4]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.0005 * k, y_nose - 0.0055 * k, skull_z * 0.98)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.38, y_nose - 0.0062 * k, skull_z * 0.96)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.74, y_mouth + 0.0085 * k, skull_z * 0.92)),
                    modiolus.add(Vec3.init(0.0, 0.0045 * k, 0.0)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_orbicularis_oris_sup",
                    .origin_curve = &oo_top_o,
                    .insert_curve = &oo_top_i,
                    .mid_bias = out_lip.mul(0.0020 * k * face_s),
                    .outward_hint = out_lip,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.24,
                    .insert_outward_mm = 0.24,
                    .bone_clearance_mm = 1.40 * (0.45 + 0.55 * face_s),
                    .thickness_out = 0.0020 * face_s,
                    .thickness_in = 0.0004,
                    .edge_thick = 0.0004,
                    .t_mtj0 = 0.04,
                    .t_mtj1 = 0.94,
                    .peak_v = 0.45,
                    .fascicle_grooves = 2,
                    .nu = 12,
                    .nv = 8,
                    .color_tone = 0.70,
                    .epimysium = 0.12,
                    .bio = face_bio,
                });

                const oo_bot_o = [4]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.0005 * k, y_mouth - 0.0016 * k, skull_z * 0.96)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.38, y_mouth - 0.0015 * k, skull_z * 0.94)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.74, y_mouth - 0.0010 * k, skull_z * 0.91)),
                    modiolus,
                };
                const oo_bot_i = [4]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.0005 * k, y_mouth - 0.0115 * k, skull_z * 0.95)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.38, y_mouth - 0.0110 * k, skull_z * 0.93)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.74, y_mouth - 0.0085 * k, skull_z * 0.90)),
                    modiolus.add(Vec3.init(0.0, -0.0045 * k, 0.0)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_orbicularis_oris_inf",
                    .origin_curve = &oo_bot_o,
                    .insert_curve = &oo_bot_i,
                    .mid_bias = out_lip.mul(0.0020 * k * face_s),
                    .outward_hint = out_lip,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.24,
                    .insert_outward_mm = 0.24,
                    .bone_clearance_mm = 1.40 * (0.45 + 0.55 * face_s),
                    .thickness_out = 0.0020 * face_s,
                    .thickness_in = 0.0004,
                    .edge_thick = 0.0004,
                    .t_mtj0 = 0.04,
                    .t_mtj1 = 0.94,
                    .peak_v = 0.45,
                    .fascicle_grooves = 2,
                    .nu = 12,
                    .nv = 8,
                    .color_tone = 0.68,
                    .epimysium = 0.12,
                    .bio = face_bio,
                });
            }

            // (v) Slim Flat Zygomaticus Major Sheet (Malar Cheekbone -> Modiolus — sleek cheek contour!)
            {
                const out_cheek = Vec3.init(side * 0.62, 0.02, 0.78).norm();
                const z0 = anc.zygomatic_arch[si][0];
                const zm_o = [2]Vec3{
                    z0.add(Vec3.init(-side * 0.002 * k, -0.001 * k, 0.003 * k)),
                    z0.add(Vec3.init(side * 0.003 * k, -0.004 * k, 0.001 * k)),
                };
                const zm_i = [2]Vec3{
                    modiolus.add(Vec3.init(0.0, 0.0030 * k, 0.0)),
                    modiolus.add(Vec3.init(0.0, -0.0025 * k, 0.0)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_zygomaticus_major",
                    .origin_curve = &zm_o,
                    .insert_curve = &zm_i,
                    .outward_hint = out_cheek,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = false,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.20,
                    .bone_clearance_mm = 0.45 * (0.45 + 0.55 * face_s),
                    .thickness_out = 0.0016 * face_s,
                    .thickness_in = 0.0006,
                    .edge_thick = 0.0004,
                    .t_mtj0 = 0.08,
                    .t_mtj1 = 0.90,
                    .peak_v = 0.48,
                    .fascicle_grooves = 2,
                    .nu = 5,
                    .nv = 10,
                    .color_tone = 0.60,
                    .epimysium = 0.14,
                    .bio = face_bio,
                });
            }

            // (vi) Buccinator (Deep Flat Cheek Wall tucked cleanly medial to Masseter -> Modiolus!)
            {
                const out_buc = Vec3.init(side * 0.84, 0.0, 0.54).norm();
                const buc_orig = [3]Vec3{
                    anc.mandible_body_lat[si].add(Vec3.init(-side * 0.002 * k, 0.018 * k, -0.004 * k)),
                    anc.mandible_body_lat[si].add(Vec3.init(-side * 0.002 * k, 0.010 * k, -0.003 * k)),
                    anc.mandible_body_lat[si].add(Vec3.init(-side * 0.002 * k, 0.002 * k, -0.002 * k)),
                };
                const buc_ins = [3]Vec3{
                    modiolus.add(Vec3.init(0.0, 0.005 * k, -0.001 * k)),
                    modiolus.add(Vec3.init(0.0, 0.0, -0.001 * k)),
                    modiolus.add(Vec3.init(0.0, -0.005 * k, -0.001 * k)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_buccinator",
                    .origin_curve = &buc_orig,
                    .insert_curve = &buc_ins,
                    .outward_hint = out_buc,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = false,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.20,
                    .bone_clearance_mm = 0.45 * (0.45 + 0.55 * face_s),
                    .thickness_out = 0.0018 * face_s,
                    .thickness_in = 0.0008,
                    .edge_thick = 0.0005,
                    .t_mtj0 = 0.08,
                    .t_mtj1 = 0.92,
                    .peak_v = 0.50,
                    .fascicle_grooves = 2,
                    .nu = 6,
                    .nv = 8,
                    .color_tone = 0.36,
                    .epimysium = 0.14,
                    .bio = face_bio,
                });
            }

            // (vii) Depressor Anguli Oris & Mentalis (Flat Triangular Chin & Lower-Lip Sheets!)
            {
                const out_dao = Vec3.init(side * 0.44, -0.10, 0.89).norm();
                const dao_o = [3]Vec3{
                    ms.lerpV(anc.chin_menton, anc.mandible_body_lat[si], 0.26).add(Vec3.init(0.0, 0.002 * k, 0.001 * k)),
                    ms.lerpV(anc.chin_menton, anc.mandible_body_lat[si], 0.46).add(Vec3.init(0.0, 0.002 * k, 0.001 * k)),
                    ms.lerpV(anc.chin_menton, anc.mandible_body_lat[si], 0.66).add(Vec3.init(0.0, 0.002 * k, 0.001 * k)),
                };
                const dao_i = [2]Vec3{
                    modiolus.add(Vec3.init(-side * 0.003 * k, -0.004 * k, 0.0)),
                    modiolus.add(Vec3.init(0.0, -0.001 * k, 0.0)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_depressor_anguli_oris",
                    .origin_curve = &dao_o,
                    .insert_curve = &dao_i,
                    .outward_hint = out_dao,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = false,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.18,
                    .bone_clearance_mm = 0.40 * (0.45 + 0.55 * face_s),
                    .thickness_out = 0.0015 * face_s,
                    .thickness_in = 0.0005,
                    .edge_thick = 0.0004,
                    .t_mtj0 = 0.08,
                    .t_mtj1 = 0.92,
                    .peak_v = 0.44,
                    .fascicle_grooves = 2,
                    .nu = 6,
                    .nv = 8,
                    .color_tone = 0.56,
                    .epimysium = 0.12,
                    .bio = face_bio,
                });
            }
        }
    }
}
