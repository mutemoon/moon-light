const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = math.Vec3;
const v3 = ms.v3;
const dir3 = ms.dir3;
const lerpV = ms.lerpV;
const wp = ms.wp;
const crv = ms.crv;

fn clampMedial(p: Vec3, side: f32, min_abs_x: f32) Vec3 {
    var out = p;
    if (side * out.x < min_abs_x) out.x = side * min_abs_x;
    return out;
}

fn lpt(p: Vec3, side: f32, k: f32, dl: f32, du: f32, da: f32) Vec3 {
    return p.add(v3(side * dl * k, du * k, da * k));
}

pub fn build(mb: *ms.MuscleBuilder) !void {
    const sp = mb.atlas.sp;
    const anc = mb.anchors;
    const k = sp.height / 1.629;
    const torso_m: u16 = spec.partBit(.torso);
    const ant = v3(0, 0, 1);
    const down = v3(0, -1, 0);

    const vl_bio: ms.MuscleBioProfile = .{ .pcsa_gain = 1.24, .sex_gain = 0.16, .concave_factor = 0.20, .anime_soften = 0.12 };
    const rf_bio: ms.MuscleBioProfile = .{ .pcsa_gain = 1.20, .sex_gain = 0.18, .concave_factor = 0.35, .anime_soften = 0.12 };
    const bio_foot_intr: ms.MuscleBioProfile = .{ .pcsa_gain = 0.68, .tendon_mass_gain = 0.04, .sex_gain = 0.10, .anime_soften = 0.12 };

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const leg_p = ba.legPart(side);
        const foot_p = ba.footPart(side);
        const leg_m = ba.legMask(side);
        const foot_m = ba.footMask(side);

        const s_leg = mb.scope(.{ .origin_part = leg_m, .insert_part = leg_m, .wrap_part = leg_m, .part0 = leg_p });
        const s_pelvis_leg = mb.scope(.{ .origin_part = torso_m, .insert_part = leg_m, .wrap_part = torso_m | leg_m, .part0 = .torso, .part1 = leg_p });
        const s_leg_foot = mb.scope(.{ .origin_part = leg_m, .insert_part = foot_m, .wrap_part = leg_m | foot_m, .part0 = leg_p, .part1 = foot_p });
        const s_foot = mb.scope(.{ .origin_part = foot_m, .insert_part = foot_m, .wrap_part = foot_m, .part0 = foot_p });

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
        const mal_sulc = anc.malleolar_sulcus_med[si];
        const sust_inf = anc.sustentaculum_inf[si];
        const retro_lat = anc.retromalleolar_lat[si];
        const sin_tar = anc.sinus_tarsi[si];
        const calc_med = anc.calcaneal_med_proc[si];
        const calc_lat = anc.calcaneal_lat_proc[si];
        const cun1_med = anc.cuneiform1_med[si];
        const mt1_pl = anc.mt1_base_plantar[si];
        const ank_mid = lerpV(mmal, lmal, 0.48);
        const ach_waist = v3(ms.lerp(ank_mid.x, calc.x, 0.76), ank_mid.y + 0.032 * k, ms.lerp(ank_mid.z, calc.z, 0.46));

        const gdeep_orig = [5]Vec3{ lpt(anc.sacrum_crest[0], side, k, 0.014, 0, 0), lpt(anc.sacrum_crest[1], side, k, 0.011, 0, 0), lpt(anc.sacrum_crest[2], side, k, 0.010, 0, 0), lpt(anc.sacrum_crest[3], side, k, 0.009, 0, 0), lpt(isch, side, k, -0.003, 0, -0.003) };
        const gdeep_ins = [4]Vec3{ lpt(gtub, side, k, 0.002, 0.010, 0), lpt(gtub, side, k, 0.001, 0, 0), lpt(anc.linea_aspera[si][0], side, k, 0.003, 0, 0), lpt(anc.linea_aspera[si][1], side, k, 0.003, 0, 0) };
        const pect_orig = [3]Vec3{ clampMedial(lpt(pub_c, side, k, 0.004, 0.001, 0), side, 0.016 * k), lpt(lerpV(pub_c, anc.acetabulum_sup[si], 0.36), side, k, 0, 0, 0.004), lpt(lerpV(pub_c, anc.acetabulum_sup[si], 0.68), side, k, 0, 0, 0.003) };
        const pect_ins = [3]Vec3{ lpt(anc.linea_aspera[si][0], side, k, -0.005, 0.008, 0), lpt(lerpV(ltroch, anc.linea_aspera[si][0], 0.45), side, k, -0.004, 0, 0), lpt(ltroch, side, k, 0, -0.006, 0.002) };
        const ab_orig = [3]Vec3{ clampMedial(lpt(pub_c, side, k, 0, -0.006, 0), side, 0.015 * k), clampMedial(lerpV(pub_c, pub_r, 0.55), side, 0.015 * k), clampMedial(lpt(pub_r, side, k, 0, 0, 0.003), side, 0.016 * k) };
        const ab_ins = [3]Vec3{ lpt(anc.linea_aspera[si][0], side, k, -0.005, 0, 0), lpt(anc.linea_aspera[si][1], side, k, -0.005, 0, 0), lpt(anc.linea_aspera[si][2], side, k, -0.005, 0, 0) };
        const am_orig = [3]Vec3{ clampMedial(lpt(pub_r, side, k, 0, -0.001, 0), side, 0.015 * k), clampMedial(lerpV(pub_r, isch, 0.50), side, 0.019 * k), clampMedial(lpt(isch, side, k, 0, 0, 0.005), side, 0.023 * k) };
        const am_ins = [4]Vec3{ lpt(anc.linea_aspera[si][0], side, k, -0.005, 0, 0), lpt(anc.linea_aspera[si][2], side, k, -0.005, 0, 0), lpt(anc.linea_aspera[si][4], side, k, -0.006, 0, 0), lpt(anc.linea_aspera[si][5], side, k, -0.006, 0, 0) };

        try s_pelvis_leg.withOutward(0.20, 0.20).addSheetList(&.{
            .{ .name = "gluteus_medius", .origin_curve = crv(.{ lpt(lerpV(anc.iliac_crest[si][0], anc.iliac_crest[si][1], 0.35), side, k, 0, -0.002, 0), lpt(anc.iliac_crest[si][1], side, k, 0, -0.002, 0), lpt(anc.iliac_crest[si][2], side, k, 0, -0.0015, 0), lpt(anc.iliac_crest[si][3], side, k, 0, -0.0015, 0), lpt(anc.iliac_crest[si][4], side, k, 0, -0.0015, 0), lpt(anc.iliac_crest[si][5], side, k, 0, -0.0015, 0), lpt(anc.iliac_crest[si][6], side, k, 0, -0.0015, 0), lpt(anc.iliac_crest[si][7], side, k, 0, -0.002, 0), lpt(anc.iliac_crest[si][8], side, k, 0, -0.0025, 0) }), .mid_curve = crv(.{ lpt(anc.gluteal_ilium_arc[si][0], side, k, 0.0050, 0, 0.0025), lpt(anc.gluteal_ilium_arc[si][1], side, k, 0.0068, 0, 0.001), lpt(anc.gluteal_ilium_arc[si][2], side, k, 0.0072, 0, -0.002), lpt(anc.gluteal_ilium_arc[si][3], side, k, 0.0058, 0, -0.006), lpt(anc.gluteal_ilium_arc[si][4], side, k, 0.0038, 0, -0.009) }), .insert_curve = crv(.{ lpt(gt, side, k, 0, 0.006, 0.009), lpt(gt, side, k, 0.001, 0.009, 0), lpt(gt, side, k, 0, 0.004, -0.009) }), .outward_hint = dir3(side * 0.86, 0.14, -0.32), .bone_clearance_mm = 1.2, .thickness_out = 0.0114, .thickness_in = 0.0058, .edge_thick = 0.0014, .t_mtj0 = 0.04, .t_mtj1 = 0.86, .thick_u_curve = &.{ 0.72, 0.90, 1.00, 0.96, 0.84 }, .peak_v = 0.44, .fascicle_grooves = 4, .nu = 16, .nv = 16, .color_tone = 0.54, .epimysium = 0.20, .shader_pennation = 0.33, .bio = .{ .pcsa_gain = 0.92, .sex_gain = 0.08, .concave_factor = 0.20, .anime_soften = 0.12 } },
            .{ .name = "gluteus_maximus_deep", .origin_curve = crv(&gdeep_orig), .mid_curve = crv(.{ lpt(lerpV(gdeep_orig[0], gdeep_ins[0], 0.50), side, k, 0.003, 0, -0.015), lpt(lerpV(gdeep_orig[1], gdeep_ins[1], 0.50), side, k, 0, -0.003, -0.018), lpt(lerpV(gdeep_orig[2], gdeep_ins[2], 0.50), side, k, 0, -0.008, -0.019), lpt(isch, side, k, 0.010, -0.012, -0.018) }), .insert_curve = crv(&gdeep_ins), .outward_hint = dir3(side * 0.22, -0.20, -0.95), .bone_clearance_mm = 1.5, .thickness_out = 0.0135, .thickness_in = 0.0075, .edge_thick = 0.0016, .t_mtj0 = 0.06, .t_mtj1 = 0.87, .peak_v = 0.46, .fascicle_grooves = 3, .nu = 12, .nv = 14, .color_tone = 0.34, .epimysium = 0.14, .bio = .{ .pcsa_gain = 1.00, .sex_gain = 0.04, .ptosis_gain = 0.55, .anime_soften = 0.14 } },
            .{ .name = "pectineus", .origin_curve = crv(&pect_orig), .mid_curve = crv(.{ clampMedial(lpt(lerpV(pect_orig[0], pect_ins[0], 0.48), side, k, 0, 0, 0.014), side, 0.022 * k), lpt(lerpV(pect_orig[1], pect_ins[1], 0.48), side, k, 0, 0, 0.015), lpt(lerpV(pect_orig[2], pect_ins[2], 0.48), side, k, 0, 0, 0.014) }), .insert_curve = crv(&pect_ins), .outward_hint = dir3(-side * 0.24, 0.0, 0.97), .bone_clearance_mm = 1.4, .thickness_out = 0.0125, .thickness_in = 0.0085, .edge_thick = 0.0016, .t_mtj0 = 0.07, .t_mtj1 = 0.86, .peak_v = 0.46, .fascicle_grooves = 2, .nu = 10, .nv = 12, .color_tone = 0.56, .epimysium = 0.14, .bio = .{ .pcsa_gain = 0.96, .sex_gain = 0.12, .anime_soften = 0.12 } },
            .{ .name = "adductor_brevis", .origin_curve = crv(&ab_orig), .mid_curve = crv(.{ clampMedial(lpt(lerpV(ab_orig[0], ab_ins[0], 0.46), side, k, -0.008, 0, 0.011), side, 0.022 * k), clampMedial(lpt(lerpV(ab_orig[1], ab_ins[1], 0.48), side, k, -0.012, 0, 0.008), side, 0.023 * k), clampMedial(lpt(lerpV(ab_orig[2], ab_ins[2], 0.48), side, k, -0.014, 0, 0.004), side, 0.025 * k) }), .insert_curve = crv(&ab_ins), .outward_hint = dir3(-side * 0.54, 0.0, 0.84), .bone_clearance_mm = 1.4, .thickness_out = 0.0140, .thickness_in = 0.0095, .edge_thick = 0.0016, .t_mtj0 = 0.08, .t_mtj1 = 0.84, .peak_v = 0.46, .fascicle_grooves = 2, .nu = 10, .nv = 12, .color_tone = 0.42, .epimysium = 0.14, .bio = .{ .pcsa_gain = 1.00, .sex_gain = 0.12, .anime_soften = 0.12 } },
            .{ .name = "adductor_magnus", .origin_curve = crv(&am_orig), .mid_curve = crv(.{ clampMedial(lpt(lerpV(am_orig[0], am_ins[0], 0.46), side, k, -0.016, 0, 0.005), side, 0.023 * k), clampMedial(lpt(lerpV(am_orig[1], am_ins[1], 0.48), side, k, -0.018, 0, -0.002), side, 0.026 * k), clampMedial(lpt(lerpV(am_orig[2], am_ins[2], 0.48), side, k, -0.015, 0, -0.009), side, 0.030 * k) }), .insert_curve = crv(&am_ins), .outward_hint = dir3(-side * 0.88, 0.0, -0.47), .bone_clearance_mm = 1.5, .thickness_out = 0.0190, .thickness_in = 0.0115, .edge_thick = 0.0018, .t_mtj0 = 0.08, .t_mtj1 = 0.84, .peak_v = 0.42, .fascicle_grooves = 3, .nu = 14, .nv = 16, .bio = .{ .pcsa_gain = 1.08, .sex_gain = 0.12, .concave_factor = 0.18, .anime_soften = 0.12 } },
        });

        try s_leg.withOutward(0.20, 0.20).addSheet(.{ .name = "vastus_lateralis", .origin_curve = crv(.{ lpt(gt, side, k, 0, -0.014, 0.007), lpt(anc.linea_aspera[si][0], side, k, 0.007, 0, 0), lpt(anc.linea_aspera[si][1], side, k, 0.007, 0, 0), lpt(anc.linea_aspera[si][2], side, k, 0.007, 0, 0), lpt(anc.linea_aspera[si][3], side, k, 0.007, 0, 0), lpt(anc.linea_aspera[si][4], side, k, 0.008, 0, 0), lpt(anc.linea_aspera[si][5], side, k, 0.009, 0, 0) }), .mid_curve = crv(.{ lpt(anc.fem_shaft[si][0], side, k, 0.022, 0, 0.006), lpt(anc.fem_shaft[si][1], side, k, 0.027, 0, 0.007), lpt(anc.fem_shaft[si][2], side, k, 0.026, 0, 0.006), lpt(anc.fem_shaft[si][3], side, k, 0.022, 0, 0.007), lpt(anc.fem_shaft[si][4], side, k, 0.018, 0, 0.007) }), .insert_curve = crv(.{ lpt(lerpV(anc.fem_shaft[si][3], pat_sup, 0.66), side, k, 0.011, 0, 0), lpt(pat_sup, side, k, 0.011, 0, 0), lpt(pat_lat, side, k, 0, 0.007, 0), lpt(pat_lat, side, k, 0, -0.002, 0) }), .outward_hint = dir3(side * 0.80, 0.0, 0.60), .bone_clearance_mm = 1.5, .thickness_out = 0.0225, .thickness_in = 0.0105, .edge_thick = 0.0016, .t_mtj0 = 0.07, .t_mtj1 = 0.86, .mtj_feather = 0.11, .peak_v = 0.39, .fascicle_grooves = 5, .nu = 18, .nv = 20, .color_tone = 0.46, .epimysium = 0.20, .shader_pennation = 0.33, .bio = vl_bio });

        const ilio_orig = lpt(lerpV(aiis, anc.acetabulum_sup[si], 0.56), side, k, -0.012, 0.006, 0);
        const al_orig = clampMedial(lpt(pub_c, side, k, 0.002, -0.003, 0), side, 0.015 * k);
        const al_ins = lpt(anc.linea_aspera[si][2], side, k, -0.005, 0, 0);

        try mb.scope(.{ .origin_part = leg_m, .insert_part = leg_m, .wrap_part = leg_m, .part0 = leg_p }).addSculptedList(&.{
            .{ .name = "vastus_intermedius", .origin = anc.fem_shaft[si][0], .insert = lpt(pat_sup, side, k, 0, 0, -0.002), .waypoints = wp(.{ lpt(anc.fem_shaft[si][1], side, k, 0, 0, 0.006), lpt(anc.fem_shaft[si][3], side, k, 0, 0, 0.007), lpt(anc.fem_shaft[si][5], side, k, 0, 0, 0.006) }), .outward_hint = ant, .bone_clearance_mm = 1.4, .tendon_r0 = 0.011, .tendon_r1 = 0.015, .tendon_flat0 = 0.45, .tendon_flat1 = 0.28, .belly_w = 0.025, .belly_h_out = 0.012, .belly_h_in = 0.007, .t_mtj0 = 0.08, .t_mtj1 = 0.78, .peak_t = 0.44, .n_stations = 18, .n_radial = 12, .bio = .{ .pcsa_gain = 0.90, .sex_gain = 0.14, .anime_soften = 0.12 } },
            .{ .name = "vastus_medialis_vmo", .origin = lpt(anc.linea_aspera[si][0], side, k, -0.006, -0.014, 0), .insert = lpt(pat_med, side, k, 0, 0.002, 0), .waypoints = wp(.{ clampMedial(lpt(anc.fem_shaft[si][2], side, k, -0.013, 0, 0.008), side, 0.036 * k), clampMedial(lpt(anc.fem_shaft[si][4], side, k, -0.016, 0, 0.011), side, 0.033 * k), clampMedial(lpt(lerpV(anc.fem_shaft[si][5], pat_med, 0.62), side, k, -0.012, 0, 0.011), side, 0.028 * k), clampMedial(lpt(pat_med, side, k, -0.007, 0.015, 0.005), side, 0.026 * k) }), .outward_hint = dir3(-side * 0.44, 0.0, 0.90), .origin_outward_mm = 0.22, .insert_outward_mm = 0.22, .bone_clearance_mm = 1.5, .tendon_r0 = 0.0085, .tendon_r1 = 0.0118, .tendon_flat0 = 0.48, .tendon_flat1 = 0.34, .belly_w = 0.0258, .belly_h_out = 0.0205, .belly_h_in = 0.0115, .t_mtj0 = 0.12, .t_mtj1 = 0.92, .mtj_feather = 0.08, .peak_t = 0.78, .pennation = .unipennate, .flatten_left = if (side > 0.0) 0.16 else 0.0, .flatten_right = if (side < 0.0) 0.16 else 0.0, .n_stations = 26, .n_radial = 16, .color_tone = 0.60, .epimysium = 0.12, .bio = .{ .pcsa_gain = 1.20, .sex_gain = 0.15, .concave_factor = 0.22, .anime_soften = 0.12 } },
            .{ .name = "biceps_femoris_short", .origin = lpt(anc.linea_aspera[si][2], side, k, 0.006, 0, 0), .insert = lpt(fib_h, side, k, 0, 0.003, 0.002), .waypoints = wp(.{ lpt(anc.linea_aspera[si][4], side, k, 0.018, 0, -0.010), lpt(fem_lc, side, k, 0.016, 0.012, -0.005) }), .outward_hint = dir3(side * 0.74, 0.0, -0.67), .bone_clearance_mm = 1.5, .tendon_r0 = 0.0072, .tendon_r1 = 0.0050, .tendon_flat0 = 0.56, .tendon_flat1 = 0.68, .belly_w = 0.0155, .belly_h_out = 0.0110, .belly_h_in = 0.0080, .t_mtj0 = 0.08, .t_mtj1 = 0.84, .peak_t = 0.48, .n_stations = 18, .n_radial = 12, .bio = .{ .pcsa_gain = 1.02, .sex_gain = 0.14, .anime_soften = 0.12 } },
        });

        try s_pelvis_leg.addSculptedList(&.{
            .{ .name = "rectus_femoris", .origin = aiis, .insert = pat_sup, .waypoints = wp(.{ lpt(anc.fem_shaft[si][1], side, k, 0.002, 0, 0.018), lpt(anc.fem_shaft[si][2], side, k, 0, 0, 0.021), lpt(anc.fem_shaft[si][4], side, k, 0, 0, 0.013) }), .outward_hint = dir3(side * 0.05, 0.0, 0.998), .origin_outward_mm = 0.22, .insert_outward_mm = 0.22, .bone_clearance_mm = 1.8, .tendon_r0 = 0.0078, .tendon_r1 = 0.0138, .tendon_flat0 = 0.62, .tendon_flat1 = 0.25, .belly_w = 0.0285, .belly_h_out = 0.0205, .belly_h_in = 0.0120, .t_mtj0 = 0.11, .t_mtj1 = 0.74, .mtj_feather = 0.13, .mtj_v_skew = 0.04, .peak_t = 0.40, .pennation = .bipennate, .n_stations = 24, .n_radial = 16, .color_tone = 0.66, .epimysium = 0.14, .bio = rf_bio },
            .{ .name = "iliopsoas", .origin = ilio_orig, .insert = ltroch, .waypoints = wp(.{ lpt(lerpV(ilio_orig, ltroch, 0.42), side, k, -0.003, 0, 0.014), lpt(lerpV(ilio_orig, ltroch, 0.76), side, k, 0, 0, 0.009) }), .outward_hint = dir3(-side * 0.12, 0.0, 0.99), .origin_outward_mm = 0.20, .insert_outward_mm = 0.20, .bone_clearance_mm = 1.4, .tendon_r0 = 0.0130, .tendon_r1 = 0.0085, .tendon_flat0 = 0.46, .tendon_flat1 = 0.54, .belly_w = 0.0235, .belly_h_out = 0.0145, .belly_h_in = 0.0085, .t_mtj0 = 0.06, .t_mtj1 = 0.80, .peak_t = 0.42, .n_stations = 16, .n_radial = 12, .color_tone = 0.48, .epimysium = 0.14, .bio = .{ .pcsa_gain = 0.94, .sex_gain = 0.12, .anime_soften = 0.12 } },
            .{ .name = "adductor_longus", .origin = al_orig, .insert = al_ins, .waypoints = wp(.{ clampMedial(lpt(lerpV(al_orig, al_ins, 0.34), side, k, -0.005, 0, 0.017), side, 0.022 * k), clampMedial(lpt(lerpV(al_orig, al_ins, 0.70), side, k, -0.006, 0, 0.014), side, 0.030 * k) }), .outward_hint = dir3(-side * 0.44, 0.0, 0.90), .origin_outward_mm = 0.20, .insert_outward_mm = 0.20, .bone_clearance_mm = 1.5, .tendon_r0 = 0.0102, .tendon_r1 = 0.0150, .tendon_flat0 = 0.56, .tendon_flat1 = 0.42, .belly_w = 0.0245, .belly_h_out = 0.0160, .belly_h_in = 0.0100, .t_mtj0 = 0.11, .t_mtj1 = 0.85, .peak_t = 0.50, .n_stations = 18, .n_radial = 14, .bio = .{ .pcsa_gain = 1.06, .sex_gain = 0.14, .concave_factor = 0.18, .anime_soften = 0.12 } },
            .{ .name = "gracilis", .origin = clampMedial(lpt(pub_r, side, k, 0, -0.002, 0), side, 0.016 * k), .insert = lpt(pes, side, k, 0, -0.004, 0), .waypoints = wp(.{ clampMedial(lpt(anc.fem_shaft[si][0], side, k, -0.044, 0, 0.002), side, 0.020 * k), clampMedial(lpt(anc.fem_shaft[si][2], side, k, -0.040, 0, -0.004), side, 0.025 * k), clampMedial(lpt(anc.fem_shaft[si][4], side, k, -0.032, 0, -0.008), side, 0.028 * k), clampMedial(lpt(fem_me, side, k, -0.004, 0, -0.012), side, 0.024 * k) }), .outward_hint = dir3(-side * 0.98, 0.0, -0.18), .origin_outward_mm = 0.20, .insert_outward_mm = 0.20, .bone_clearance_mm = 1.2, .tendon_r0 = 0.0080, .tendon_r1 = 0.0038, .tendon_flat0 = 0.42, .tendon_flat1 = 0.60, .belly_w = 0.0170, .belly_h_out = 0.0076, .belly_h_in = 0.0056, .t_mtj0 = 0.07, .t_mtj1 = 0.74, .mtj_feather = 0.10, .peak_t = 0.34, .n_stations = 24, .n_radial = 12, .flatten_left = 0.16, .flatten_right = 0.16, .color_tone = 0.58, .epimysium = 0.14, .bio = .{ .pcsa_gain = 0.86, .sex_gain = 0.12, .anime_soften = 0.14 } },
            .{ .name = "biceps_femoris_long", .origin = lpt(isch, side, k, 0.005, 0, 0), .insert = lpt(fib_h, side, k, 0, 0.004, 0), .waypoints = wp(.{ lpt(anc.linea_aspera[si][1], side, k, 0.007, 0, -0.025), lpt(anc.linea_aspera[si][3], side, k, 0.020, 0, -0.022), lpt(fem_lc, side, k, 0.018, 0.014, -0.008) }), .outward_hint = dir3(side * 0.36, 0.0, -0.93), .bone_clearance_mm = 1.8, .tendon_r0 = 0.0090, .tendon_r1 = 0.0066, .tendon_flat0 = 0.70, .tendon_flat1 = 0.78, .belly_w = 0.0235, .belly_h_out = 0.0185, .belly_h_in = 0.0125, .t_mtj0 = 0.12, .t_mtj1 = 0.76, .mtj_feather = 0.10, .mtj_v_skew = 0.06, .peak_t = 0.44, .n_stations = 24, .n_radial = 14, .bio = .{ .pcsa_gain = 1.15, .sex_gain = 0.16, .concave_factor = 0.24, .anime_soften = 0.12 } },
            .{ .name = "semimembranosus", .origin = lpt(isch, side, k, -0.002, 0, 0.004), .insert = tib_mp, .waypoints = wp(.{ clampMedial(lpt(anc.linea_aspera[si][2], side, k, -0.016, 0, -0.015), side, 0.028 * k), clampMedial(lpt(anc.linea_aspera[si][4], side, k, -0.022, 0, -0.016), side, 0.028 * k), lpt(fem_mc, side, k, -0.010, 0, -0.005) }), .outward_hint = dir3(-side * 0.42, 0.0, -0.91), .bone_clearance_mm = 1.6, .tendon_r0 = 0.0095, .tendon_r1 = 0.0086, .tendon_flat0 = 0.42, .tendon_flat1 = 0.64, .belly_w = 0.0220, .belly_h_out = 0.0155, .belly_h_in = 0.0110, .t_mtj0 = 0.26, .t_mtj1 = 0.88, .mtj_feather = 0.09, .peak_t = 0.58, .n_stations = 22, .n_radial = 14, .bio = .{ .pcsa_gain = 1.12, .sex_gain = 0.15, .concave_factor = 0.20, .anime_soften = 0.12 } },
            .{ .name = "semitendinosus", .origin = lpt(isch, side, k, -0.004, 0, 0), .insert = lpt(pes, side, k, 0, -0.009, 0), .waypoints = wp(.{ clampMedial(lpt(anc.linea_aspera[si][1], side, k, -0.016, 0, -0.027), side, 0.028 * k), clampMedial(lpt(anc.linea_aspera[si][3], side, k, -0.024, 0, -0.024), side, 0.028 * k), lpt(fem_mc, side, k, -0.010, 0.004, -0.008), lpt(tib_mp, side, k, -0.008, 0, 0.005) }), .outward_hint = dir3(-side * 0.34, 0.0, -0.94), .origin_outward_mm = 0.20, .insert_outward_mm = 0.20, .bone_clearance_mm = 1.2, .tendon_r0 = 0.0080, .tendon_r1 = 0.0038, .tendon_flat0 = 0.72, .tendon_flat1 = 0.76, .belly_w = 0.0185, .belly_h_out = 0.0145, .belly_h_in = 0.0095, .t_mtj0 = 0.10, .t_mtj1 = 0.66, .mtj_feather = 0.09, .peak_t = 0.36, .n_stations = 24, .n_radial = 14, .bio = .{ .pcsa_gain = 1.08, .sex_gain = 0.15, .anime_soften = 0.12 } },
        });

        try s_leg.addSheet(.{ .name = "popliteus", .origin_curve = crv(.{ lpt(fem_lc, side, k, 0.004, -0.006, 0), lpt(fem_lc, side, k, -0.004, -0.012, 0) }), .insert_curve = crv(.{ lpt(tib_mp, side, k, 0, -0.016, 0), lpt(anc.soleal_line[si][1], side, k, -0.006, 0.016, 0), lpt(anc.soleal_line[si][2], side, k, -0.004, 0.018, 0) }), .mid_bias = v3(0, 0, -0.0025 * k), .outward_hint = v3(0, 0, -1), .bone_clearance_mm = 0.7, .thickness_out = 0.0058, .thickness_in = 0.0048, .edge_thick = 0.0012, .t_mtj0 = 0.16, .t_mtj1 = 0.90, .peak_v = 0.56, .fascicle_grooves = 2, .nu = 8, .nv = 10, .bio = .{ .pcsa_gain = 0.72, .sex_gain = 0.10, .anime_soften = 0.12 } });

        const fdl_ins = lerpV(anc.mt_head_plantar[si][1], anc.mt_head_plantar[si][2], 0.5);
        const sol_low = lpt(ach_waist, side, k, 0, 0.005, 0.0028);
        const edl_pulley = lpt(ank_a, side, k, 0.0048, 0, 0.0024);

        try s_leg_foot.addSculptedList(&.{
            .{ .name = "tibialis_posterior", .origin = lpt(lerpV(anc.tibia_lat_face[si][0], fib_h, 0.42), side, k, 0, 0, -0.005), .insert = nav, .waypoints = wp(.{ lpt(anc.soleal_line[si][1], side, k, 0.006, 0, -0.0012), lpt(lerpV(anc.soleal_line[si][2], mal_sulc, 0.46), side, k, 0.0035, 0, -0.0012), lpt(mal_sulc, side, k, 0.0020, 0.028, -0.0010), lpt(mal_sulc, side, k, -0.0008, 0, 0.0015), lpt(lerpV(mal_sulc, nav, 0.52), side, k, -0.0016, -0.0010, 0) }), .outward_hint = dir3(-side * 0.42, -0.08, -0.90), .bone_clearance_mm = 0.6, .tendon_r0 = 0.0062, .tendon_r1 = 0.0021, .tendon_flat0 = 0.55, .tendon_flat1 = 0.62, .belly_w = 0.0145, .belly_h_out = 0.0086, .belly_h_in = 0.0080, .t_mtj0 = 0.06, .t_mtj1 = 0.68, .mtj_feather = 0.08, .peak_t = 0.38, .n_stations = 26, .n_radial = 12, .bio = .{ .pcsa_gain = 0.82, .sex_gain = 0.12, .anime_soften = 0.14 } },
            .{ .name = "flexor_digitorum_longus", .origin = lpt(anc.soleal_line[si][1], side, k, -0.006, -0.006, 0), .insert = fdl_ins, .waypoints = wp(.{ lpt(anc.soleal_line[si][2], side, k, -0.004, 0, -0.0020), lpt(lerpV(anc.soleal_line[si][2], mal_sulc, 0.54), side, k, -0.0025, 0, -0.0034), lpt(mal_sulc, side, k, -0.0014, 0.024, -0.0034), lpt(mal_sulc, side, k, -0.0012, 0, -0.0022), lpt(sust_inf, side, k, -0.0020, -0.0012, 0), lpt(lerpV(sust_inf, fdl_ins, 0.48), side, k, 0, -0.0022, 0) }), .outward_hint = dir3(-side * 0.52, -0.18, -0.83), .bone_clearance_mm = 0.5, .tendon_r0 = 0.0056, .tendon_r1 = 0.0019, .tendon_flat0 = 0.55, .tendon_flat1 = 0.66, .belly_w = 0.0132, .belly_h_out = 0.0082, .belly_h_in = 0.0076, .t_mtj0 = 0.06, .t_mtj1 = 0.66, .mtj_feather = 0.08, .peak_t = 0.38, .pennation = .unipennate, .n_stations = 26, .n_radial = 12, .bio = .{ .pcsa_gain = 0.82, .sex_gain = 0.12, .anime_soften = 0.14 } },
            .{ .name = "flexor_hallucis_longus", .origin = lpt(lerpV(fib_h, anc.fibula_shaft[si][1], 0.48), side, k, -0.004, 0, -0.002), .insert = anc.hallux_distal_plantar[si], .waypoints = wp(.{ lpt(lerpV(anc.fibula_shaft[si][1], anc.fibula_shaft[si][2], 0.55), side, k, -0.006, 0, -0.0040), lpt(lerpV(anc.fibula_shaft[si][3], mal_sulc, 0.44), side, k, 0, 0.020, -0.0055), lpt(sust_inf, side, k, 0, 0.0055, -0.0055), lpt(sust_inf, side, k, 0, -0.0020, 0), lpt(anc.mt_head_plantar[si][0], side, k, 0, -0.0018, 0) }), .outward_hint = dir3(-side * 0.24, -0.34, -0.91), .bone_clearance_mm = 0.6, .tendon_r0 = 0.0060, .tendon_r1 = 0.0020, .tendon_flat0 = 0.56, .tendon_flat1 = 0.70, .belly_w = 0.0172, .belly_h_out = 0.0118, .belly_h_in = 0.0088, .t_mtj0 = 0.05, .t_mtj1 = 0.75, .mtj_feather = 0.08, .peak_t = 0.52, .pennation = .bipennate, .n_stations = 28, .n_radial = 12, .bio = .{ .pcsa_gain = 0.88, .sex_gain = 0.12, .anime_soften = 0.14 } },
        });

        try s_leg_foot.addSheet(.{ .name = "soleus_sheet", .origin_curve = crv(.{ lpt(fib_h, side, k, 0, 0, -0.002), lpt(anc.fibula_shaft[si][0], side, k, 0, 0, -0.002), anc.soleal_line[si][0], anc.soleal_line[si][1], lpt(anc.soleal_line[si][2], side, k, -0.007, 0, 0) }), .mid_curve = crv(.{ lpt(anc.fibula_shaft[si][2], side, k, 0.0105, 0, -0.0105), lpt(lerpV(anc.soleal_line[si][1], sol_low, 0.52), side, k, 0, 0, -0.0080), lpt(lerpV(anc.soleal_line[si][2], mal_sulc, 0.48), side, k, -0.0130, 0, -0.0135) }), .insert_curve = crv(.{ lpt(sol_low, side, k, 0.0100, 0, 0.0026), sol_low, lpt(sol_low, side, k, -0.0132, 0, 0.0038) }), .outward_hint = v3(0, 0, -1), .insert_part = leg_m, .wrap_part = leg_m, .snap_insert = false, .bone_clearance_mm = 0.7, .thickness_out = 0.0142, .thickness_in = 0.0148, .edge_thick = 0.0024, .t_mtj0 = 0.04, .t_mtj1 = 0.91, .mtj_feather = 0.11, .mtj1_center_boost = 0.06, .peak_v = 0.56, .fascicle_grooves = 5, .nu = 18, .nv = 22, .color_tone = 0.38, .epimysium = 0.24, .shader_pennation = 0.66, .bio = .{ .pcsa_gain = 1.10, .sex_gain = 0.14, .concave_factor = 0.18, .anime_soften = 0.14 } });

        try s_leg_foot.addSculptedList(&.{
            .{ .name = "tibialis_anterior", .origin = lerpV(gerdy, anc.tibia_lat_face[si][0], 0.52), .insert = cun1_med, .waypoints = wp(.{ lpt(anc.tibia_lat_face[si][1], side, k, 0.0045, 0, 0.0068), lpt(anc.tibia_lat_face[si][3], side, k, 0.0022, 0, 0.0056), lpt(ank_a, side, k, -0.0050, 0.036, 0.0032), lpt(ank_a, side, k, -0.0088, 0, 0.0024), lpt(nav, side, k, -0.0012, 0.0075, 0.0045) }), .outward_hint = dir3(side * 0.42, 0.12, 0.90), .bone_clearance_mm = 0.7, .tendon_r0 = 0.0078, .tendon_r1 = 0.0029, .tendon_flat0 = 0.56, .tendon_flat1 = 0.54, .belly_w = 0.0150, .belly_h_out = 0.0126, .belly_h_in = 0.0094, .t_mtj0 = 0.07, .t_mtj1 = 0.67, .mtj_feather = 0.09, .peak_t = 0.36, .pennation = .unipennate, .n_stations = 28, .n_radial = 14, .bio = .{ .pcsa_gain = 1.00, .sex_gain = 0.14, .concave_factor = 0.20, .anime_soften = 0.14 } },
            .{ .name = "extensor_hallucis_longus", .origin = lpt(lerpV(anc.fibula_shaft[si][1], anc.tibia_lat_face[si][1], 0.38), side, k, 0, 0, 0.003), .insert = anc.toe_distal_dorsal[si][0], .waypoints = wp(.{ lpt(lerpV(anc.fibula_shaft[si][2], anc.tibia_lat_face[si][2], 0.50), side, k, 0, 0, 0.0068), lpt(ank_a, side, k, -0.0020, 0, 0.0025), lpt(anc.mt_base_dorsal[si][0], side, k, 0, 0.0036, 0), lpt(anc.mt_head_dorsal[si][0], side, k, 0, 0.0020, 0) }), .outward_hint = dir3(side * 0.14, 0.68, 0.72), .bone_clearance_mm = 0.8, .tendon_r0 = 0.0044, .tendon_r1 = 0.0017, .tendon_flat0 = 0.54, .tendon_flat1 = 0.54, .belly_w = 0.0098, .belly_h_out = 0.0072, .belly_h_in = 0.0064, .t_mtj0 = 0.08, .t_mtj1 = 0.44, .mtj_feather = 0.08, .peak_t = 0.26, .pennation = .unipennate, .n_stations = 26, .n_radial = 10, .bio = .{ .pcsa_gain = 0.82, .sex_gain = 0.12, .anime_soften = 0.14 } },
            .{ .name = "extensor_digitorum_longus", .origin = lpt(lerpV(fib_h, gerdy, 0.44), side, k, 0, -0.006, 0), .insert = anc.toe_distal_dorsal[si][1], .waypoints = wp(.{ lpt(anc.fibula_shaft[si][1], side, k, -0.0025, 0, 0.0102), lpt(anc.fibula_shaft[si][3], side, k, -0.0048, 0, 0.0086), edl_pulley, lpt(anc.mt_base_dorsal[si][1], side, k, 0, 0.0050, 0), lpt(anc.mt_head_dorsal[si][1], side, k, 0, 0.0022, 0) }), .outward_hint = dir3(side * 0.46, 0.48, 0.74), .bone_clearance_mm = 0.8, .tendon_r0 = 0.0062, .tendon_r1 = 0.0014, .tendon_flat0 = 0.56, .tendon_flat1 = 0.52, .belly_w = 0.0124, .belly_h_out = 0.0090, .belly_h_in = 0.0076, .t_mtj0 = 0.07, .t_mtj1 = 0.49, .mtj_feather = 0.09, .peak_t = 0.29, .pennation = .unipennate, .n_stations = 28, .n_radial = 10, .bio = .{ .pcsa_gain = 0.86, .sex_gain = 0.12, .anime_soften = 0.14 } },
        });
        for ([3][]const u8{ "edl_slip_digit3", "edl_slip_digit4", "edl_slip_digit5" }, 0..) |sl_name, si_slip| {
            const di = si_slip + 2;
            const lat_off = (@as(f32, @floatFromInt(si_slip)) + 1.0) * 0.0018;
            const sl_pul = lpt(edl_pulley, side, k, lat_off, 0, 0);
            try s_leg_foot.addSculpted(.{ .name = sl_name, .origin = lpt(edl_pulley, side, k, lat_off * 0.45, 0.022, 0.0014), .insert = anc.toe_distal_dorsal[si][di], .waypoints = wp(.{ lpt(sl_pul, side, k, 0, 0.0006, 0), lpt(lerpV(sl_pul, anc.mt_base_dorsal[si][di], 0.52), side, k, 0, 0.0052, 0), lpt(anc.mt_base_dorsal[si][di], side, k, 0, 0.0050, 0), lpt(anc.mt_head_dorsal[si][di], side, k, 0, 0.0021, 0) }), .outward_hint = dir3(side * 0.26, 0.92, 0.28), .snap_origin = false, .bone_clearance_mm = 1.0, .tendon_r0 = 0.0014, .tendon_r1 = 0.0012, .tendon_flat0 = 0.52, .tendon_flat1 = 0.52, .belly_w = 0.0015, .belly_h_out = 0.0009, .belly_h_in = 0.0008, .t_mtj0 = 0.03, .t_mtj1 = 0.04, .mtj_feather = 0.02, .peak_t = 0.15, .n_stations = 22, .n_radial = 8, .bio = .{ .pcsa_gain = 0.06, .tendon_mass_gain = 0.03, .sex_gain = 0.08, .anime_soften = 0.08 } });
        }
        try s_leg_foot.addSculptedList(&.{
            .{ .name = "fibularis_tertius", .origin = lpt(lerpV(anc.fibula_shaft[si][2], anc.fibula_shaft[si][3], 0.55), side, k, 0, 0, 0.005), .insert = anc.mt_base_dorsal[si][4], .waypoints = wp(.{ lpt(edl_pulley, side, k, 0.0068, 0, 0), lpt(lerpV(lpt(edl_pulley, side, k, 0.0068, 0, 0), anc.mt_base_dorsal[si][4], 0.55), side, k, 0.0015, 0.0036, 0) }), .outward_hint = dir3(side * 0.56, 0.68, 0.48), .bone_clearance_mm = 0.9, .tendon_r0 = 0.0030, .tendon_r1 = 0.0015, .tendon_flat0 = 0.52, .tendon_flat1 = 0.48, .belly_w = 0.0056, .belly_h_out = 0.0040, .belly_h_in = 0.0032, .t_mtj0 = 0.06, .t_mtj1 = 0.38, .peak_t = 0.22, .n_stations = 18, .n_radial = 8, .bio = .{ .pcsa_gain = 0.60, .sex_gain = 0.10, .anime_soften = 0.12 } },
            .{ .name = "fibularis_longus", .origin = lpt(fib_h, side, k, 0.002, 0.002, 0), .insert = mt1_pl, .waypoints = wp(.{ lpt(anc.fibula_shaft[si][1], side, k, 0.0044, 0, -0.0012), lpt(anc.fibula_shaft[si][3], side, k, 0.0022, 0, -0.0022), lpt(retro_lat, side, k, 0.0012, -0.0020, -0.0026), lpt(lerpV(retro_lat, mt5, 0.46), side, k, 0.0016, -0.0095, 0), lpt(mt5, side, k, -0.0035, -0.0065, -0.010), lpt(lerpV(mt5, mt1_pl, 0.52), side, k, 0, -0.0030, 0) }), .outward_hint = dir3(side * 0.94, -0.18, -0.18), .bone_clearance_mm = 0.7, .tendon_r0 = 0.0064, .tendon_r1 = 0.0017, .tendon_flat0 = 0.55, .tendon_flat1 = 0.54, .belly_w = 0.0140, .belly_h_out = 0.0096, .belly_h_in = 0.0080, .t_mtj0 = 0.05, .t_mtj1 = 0.53, .mtj_feather = 0.09, .peak_t = 0.29, .pennation = .bipennate, .n_stations = 30, .n_radial = 12, .bio = .{ .pcsa_gain = 0.88, .sex_gain = 0.14, .anime_soften = 0.16 } },
            .{ .name = "fibularis_brevis", .origin = lerpV(anc.fibula_shaft[si][0], anc.fibula_shaft[si][1], 0.55), .insert = mt5, .waypoints = wp(.{ lpt(anc.fibula_shaft[si][2], side, k, 0.0020, 0, 0.0005), lpt(anc.fibula_shaft[si][3], side, k, 0.0014, 0, -0.0004), lpt(retro_lat, side, k, 0.0008, 0.0008, 0), lpt(lerpV(retro_lat, mt5, 0.48), side, k, 0.0012, -0.0028, 0) }), .outward_hint = dir3(side * 0.94, 0.22, 0.16), .bone_clearance_mm = 0.6, .tendon_r0 = 0.0052, .tendon_r1 = 0.0017, .tendon_flat0 = 0.52, .tendon_flat1 = 0.48, .belly_w = 0.0110, .belly_h_out = 0.0066, .belly_h_in = 0.0060, .t_mtj0 = 0.06, .t_mtj1 = 0.56, .mtj_feather = 0.10, .peak_t = 0.36, .pennation = .unipennate, .n_stations = 24, .n_radial = 12, .bio = .{ .pcsa_gain = 0.80, .sex_gain = 0.12, .anime_soften = 0.16 } },
        });

        try s_leg_foot.withOutward(0.18, 0.18).addApo(.{ .name = "deltoid_ligament", .origin_curve = crv(.{ lpt(mmal, side, k, 0, 0.0012, 0.0040), mmal, lpt(mmal, side, k, 0, 0.0012, -0.0045) }), .insert_curve = crv(.{ lpt(nav, side, k, 0, 0.0042, -0.0030), lpt(sust_inf, side, k, 0, 0.0052, 0), lpt(sust_inf, side, k, 0, 0.0070, -0.012) }), .mid_bias = v3(-side * 0.0014 * k, 0, 0), .outward_hint = dir3(-side * 0.96, 0.10, 0.22), .part0 = foot_p, .part1 = leg_p, .bone_clearance_mm = 0.7, .thickness = 0.0015, .nu = 8, .nv = 8 });

        const ehb_orig = lpt(sin_tar, side, k, 0, -0.0018, 0.004);
        const fhb_orig = lpt(mt1_pl, side, k, 0, 0, -0.012);
        const fhb_ins = anc.mt_head_plantar[si][0];
        const abh_ins = anc.toe_prox_med_hallux[si];
        const abm_ins = anc.toe_prox_lat_minimi[si];

        try s_foot.withBio(bio_foot_intr).addSculpted(.{ .name = "extensor_hallucis_brevis", .origin = ehb_orig, .insert = lerpV(anc.mt_head_dorsal[si][0], anc.toe_distal_dorsal[si][0], 0.30), .waypoints = wp(.{ lpt(lerpV(ehb_orig, anc.mt_base_dorsal[si][1], 0.55), side, k, 0, 0.0008, 0), lpt(lerpV(anc.mt_base_dorsal[si][0], anc.mt_head_dorsal[si][0], 0.55), side, k, 0.0022, 0.0005, 0) }), .outward_hint = dir3(-side * 0.15, 0.94, 0.30), .bone_clearance_mm = 0.55, .tendon_r0 = 0.0032, .tendon_r1 = 0.0011, .tendon_flat0 = 0.42, .tendon_flat1 = 0.44, .belly_w = 0.0074, .belly_h_out = 0.0032, .belly_h_in = 0.0022, .t_mtj0 = 0.06, .t_mtj1 = 0.66, .peak_t = 0.36, .pennation = .unipennate, .n_stations = 18, .n_radial = 10 });
        try s_foot.withBio(bio_foot_intr).addSheet(.{ .name = "extensor_digitorum_brevis", .origin_curve = crv(.{ lpt(sin_tar, side, k, 0, 0, 0.006), lpt(sin_tar, side, k, 0.005, -0.002, 0.004), lpt(sin_tar, side, k, 0.009, -0.004, 0.002) }), .insert_curve = crv(.{ lpt(anc.mt_head_dorsal[si][1], side, k, 0.0018, 0, 0), lpt(anc.mt_head_dorsal[si][2], side, k, 0.0018, 0, 0), lpt(anc.mt_head_dorsal[si][3], side, k, 0.0018, 0, 0) }), .mid_bias = v3(side * 0.0012 * k, 0.0008 * k, 0.0), .outward_hint = dir3(side * 0.34, 0.90, 0.26), .bone_clearance_mm = 0.50, .thickness_out = 0.0029, .thickness_in = 0.0018, .edge_thick = 0.0008, .t_mtj0 = 0.05, .t_mtj1 = 0.72, .mtj_feather = 0.12, .peak_v = 0.38, .fascicle_grooves = 3, .nu = 10, .nv = 12 });
        try s_foot.withBio(bio_foot_intr).addSculptedList(&.{
            .{ .name = "abductor_hallucis", .origin = calc_med, .insert = abh_ins, .waypoints = wp(.{ lpt(lerpV(calc_med, nav, 0.48), side, k, 0.0022, -0.0042, 0), lpt(cun1_med, side, k, 0.0024, -0.0048, 0), lpt(lerpV(cun1_med, abh_ins, 0.60), side, k, 0.0012, -0.0032, 0) }), .outward_hint = dir3(-side * 0.52, -0.84, 0.14), .bone_clearance_mm = 0.8, .tendon_r0 = 0.0042, .tendon_r1 = 0.0016, .tendon_flat0 = 0.50, .tendon_flat1 = 0.52, .belly_w = 0.0056, .belly_h_out = 0.0040, .belly_h_in = 0.0032, .t_mtj0 = 0.12, .t_mtj1 = 0.64, .mtj_feather = 0.09, .peak_t = 0.36, .pennation = .unipennate, .n_stations = 22, .n_radial = 12 },
            .{ .name = "flexor_hallucis_brevis", .origin = fhb_orig, .insert = fhb_ins, .waypoints = wp(.{lpt(lerpV(fhb_orig, fhb_ins, 0.52), side, k, 0, -0.0028, 0)}), .outward_hint = dir3(-side * 0.20, -0.98, 0.0), .bone_clearance_mm = 0.9, .tendon_r0 = 0.0040, .tendon_r1 = 0.0038, .tendon_flat0 = 0.52, .tendon_flat1 = 0.52, .belly_w = 0.0076, .belly_h_out = 0.0046, .belly_h_in = 0.0032, .t_mtj0 = 0.08, .t_mtj1 = 0.84, .peak_t = 0.52, .pennation = .bipennate, .n_stations = 14, .n_radial = 10 },
            .{ .name = "abductor_digiti_minimi", .origin = calc_lat, .insert = abm_ins, .waypoints = wp(.{ lpt(mt5, side, k, -0.0035, -0.0040, 0), lpt(lerpV(mt5, abm_ins, 0.55), side, k, -0.0020, -0.0028, 0) }), .outward_hint = dir3(side * 0.42, -0.90, 0.06), .bone_clearance_mm = 0.8, .tendon_r0 = 0.0034, .tendon_r1 = 0.0014, .tendon_flat0 = 0.52, .tendon_flat1 = 0.52, .belly_w = 0.0046, .belly_h_out = 0.0032, .belly_h_in = 0.0026, .t_mtj0 = 0.06, .t_mtj1 = 0.72, .mtj_feather = 0.10, .peak_t = 0.40, .n_stations = 18, .n_radial = 10 },
        });
        for ([4][]const u8{ "foot_dorsal_interosseous_1", "foot_dorsal_interosseous_2", "foot_dorsal_interosseous_3", "foot_dorsal_interosseous_4" }, 0..) |dn, ii| {
            const dio_o = lpt(lerpV(anc.mt_base_dorsal[si][ii], anc.mt_base_dorsal[si][ii + 1], 0.50), side, k, 0, -0.0030, 0);
            const dio_i = lpt(lerpV(anc.mt_head_dorsal[si][ii], anc.mt_head_dorsal[si][ii + 1], 0.50), side, k, 0, -0.0025, 0);
            try s_foot.withBio(bio_foot_intr).addSculpted(.{ .name = dn, .origin = dio_o, .insert = dio_i, .waypoints = wp(.{lpt(lerpV(dio_o, dio_i, 0.50), side, k, 0, 0.0008, 0)}), .outward_hint = dir3(side * 0.16, 0.96, 0.22), .snap_origin = false, .snap_insert = false, .wrap_bone = false, .tendon_r0 = 0.0024, .tendon_r1 = 0.0018, .tendon_flat0 = 0.55, .tendon_flat1 = 0.55, .belly_w = if (ii == 0) 0.0054 else 0.0042, .belly_h_out = 0.0038, .belly_h_in = 0.0032, .t_mtj0 = 0.08, .t_mtj1 = 0.86, .peak_t = 0.48, .pennation = .bipennate, .n_stations = 12, .n_radial = 8 });
        }
        try s_foot.withBio(bio_foot_intr).addSheet(.{ .name = "flexor_digitorum_brevis", .origin_curve = crv(.{ lpt(calc_med, side, k, 0.003, 0, 0), lpt(lerpV(calc_med, calc_lat, 0.50), side, k, 0, -0.001, 0), lpt(calc_lat, side, k, -0.003, 0, 0) }), .insert_curve = crv(anc.mt_head_plantar[si][1..5]), .mid_bias = down.mul(0.0025 * k), .outward_hint = down, .bone_clearance_mm = 1.0, .thickness_out = 0.0046, .thickness_in = 0.0028, .edge_thick = 0.0010, .t_mtj0 = 0.08, .t_mtj1 = 0.72, .peak_v = 0.44, .fascicle_grooves = 3, .nu = 10, .nv = 12 });
        try s_foot.addApo(.{ .name = "plantar_aponeurosis", .origin_curve = crv(.{ lpt(calc_med, side, k, 0, -0.0010, 0), lpt(lerpV(calc_med, calc_lat, 0.50), side, k, 0, -0.0012, 0), lpt(calc_lat, side, k, 0, -0.0010, 0) }), .insert_curve = crv(.{ lpt(anc.mt_head_plantar[si][0], side, k, 0, 0.0005, 0), lpt(anc.mt_head_plantar[si][1], side, k, 0, 0.0005, 0), lpt(anc.mt_head_plantar[si][2], side, k, 0, 0.0005, 0), lpt(anc.mt_head_plantar[si][3], side, k, 0, 0.0005, 0), lpt(anc.mt_head_plantar[si][4], side, k, 0, 0.0005, 0) }), .mid_bias = down.mul(0.0014 * k), .outward_hint = down, .snap_origin = false, .snap_insert = false, .bone_clearance_mm = 1.4, .thickness = 0.0011, .nu = 8, .nv = 10 });
    }

    var leg_deep = try mb.captureLayerSurface();
    defer leg_deep.deinit();

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const leg_p = ba.legPart(side);
        const foot_p = ba.footPart(side);
        const leg_m = ba.legMask(side);
        const foot_m = ba.footMask(side);
        const s_pelvis_leg = mb.scope(.{ .origin_part = torso_m, .insert_part = leg_m, .wrap_part = torso_m | leg_m, .part0 = .torso, .part1 = leg_p }).withOutward(0.20, 0.20).withDrape(&leg_deep, null);
        const s_leg_foot = mb.scope(.{ .origin_part = leg_m, .insert_part = foot_m, .wrap_part = leg_m | foot_m, .part0 = leg_p, .part1 = foot_p }).withOutward(0.20, 0.20);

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
        const ank_mid = lerpV(mmal, lmal, 0.48);

        const ach_high = v3(ms.lerp(ank_mid.x, calc.x, 0.56), ank_mid.y + 0.125 * k, ms.lerp(ank_mid.z, calc.z, 0.72));
        const ach_upper = v3(ms.lerp(ank_mid.x, calc.x, 0.68), ank_mid.y + 0.072 * k, ms.lerp(ank_mid.z, calc.z, 0.55));
        const ach_waist = v3(ms.lerp(ank_mid.x, calc.x, 0.76), ank_mid.y + 0.032 * k, ms.lerp(ank_mid.z, calc.z, 0.46));
        const ach_flare = v3(ms.lerp(ank_mid.x, calc.x, 0.88), ank_mid.y + 0.008 * k, ms.lerp(ank_mid.z, calc.z, 0.74));
        const ach_ins = lpt(calc, side, k, 0, 0.003, 0.0015);

        const fem_glute_bias: f32 = 1.0 + 0.08 * (1.0 - sp.sex);
        const gmax_orig = [10]Vec3{ lpt(anc.iliac_crest[si][4], side, k, 0, -0.0015, -0.002), lpt(anc.iliac_crest[si][5], side, k, 0, -0.001, -0.002), lpt(anc.iliac_crest[si][6], side, k, 0, 0, -0.002), lpt(anc.iliac_crest[si][7], side, k, 0, 0, -0.002), lpt(anc.iliac_crest[si][8], side, k, 0, 0, -0.002), lpt(anc.sacrum_crest[0], side, k, 0.011, 0, 0), lpt(anc.sacrum_crest[1], side, k, 0.010, 0, 0), lpt(anc.sacrum_crest[2], side, k, 0.009, 0, 0), lpt(anc.sacrum_crest[3], side, k, 0.009, 0, 0), lpt(isch, side, k, -0.005, 0.004, 0) };
        const gmax_ins = [5]Vec3{ lpt(gt, side, k, 0.004, 0.002, -0.004), lpt(gt, side, k, 0.006, -0.024, -0.003), lpt(gtub, side, k, 0.008, 0.005, 0), lpt(anc.linea_aspera[si][0], side, k, 0.007, 0, 0), lpt(anc.linea_aspera[si][1], side, k, 0.006, 0, 0) };
        try s_pelvis_leg.addSheet(.{ .name = "gluteus_maximus", .origin_curve = crv(&gmax_orig), .mid_curve = crv(.{ lpt(lerpV(gmax_orig[0], gmax_ins[0], 0.45), side, k, 0.005, 0.011, -0.023 * fem_glute_bias), lpt(lerpV(gmax_orig[3], gmax_ins[1], 0.46), side, k, 0.008, 0.010, -0.032 * fem_glute_bias), lpt(lerpV(gmax_orig[5], gmax_ins[2], 0.50), side, k, 0.007, -0.004, -0.034 * fem_glute_bias), lpt(lerpV(gmax_orig[7], gmax_ins[3], 0.50), side, k, 0.005, -0.012, -0.033 * fem_glute_bias), lpt(isch, side, k, 0.011, -0.015, -0.026 * fem_glute_bias) }), .insert_curve = crv(&gmax_ins), .outward_hint = dir3(side * 0.30, -0.14, -0.94), .drape_clearance_mm = 0.70, .bone_clearance_mm = 1.8, .thickness_out = 0.0225 * fem_glute_bias, .thickness_in = 0.0095, .edge_thick = 0.0018, .t_mtj0 = 0.05, .t_mtj1 = 0.84, .mtj_feather = 0.14, .thick_u_curve = &.{ 0.72, 0.94, 1.00, 0.98, 0.84 }, .peak_v = 0.45, .fascicle_grooves = 6, .nu = 18, .nv = 20, .color_tone = 0.56, .epimysium = 0.18, .shader_pennation = 0.33, .bio = .{ .pcsa_gain = 1.08, .sex_gain = 0.04, .concave_factor = 0.16, .ptosis_gain = 0.60, .anime_soften = 0.14 } });

        const tfl_orig = lpt(asis, side, k, 0.001, -0.004, -0.007);
        const tfl_ins = lpt(gt, side, k, 0.009, -0.056, 0.014);
        const st_sart = 1.0 - 0.52 * sp.stylize_anime;
        try s_pelvis_leg.addSculptedList(&.{
            .{ .name = "tensor_fasciae_latae", .origin = tfl_orig, .insert = tfl_ins, .waypoints = wp(.{lpt(lerpV(tfl_orig, tfl_ins, 0.46), side, k, 0.0045, 0, 0.007)}), .outward_hint = dir3(side * 0.72, 0.04, 0.69), .snap_insert = false, .drape_clearance_mm = 0.55, .bone_clearance_mm = 1.5, .tendon_r0 = 0.0072, .tendon_r1 = 0.0110, .tendon_flat0 = 0.44, .tendon_flat1 = 0.28, .belly_w = 0.0175, .belly_h_out = 0.0086, .belly_h_in = 0.0055, .t_mtj0 = 0.06, .t_mtj1 = 0.72, .mtj_feather = 0.14, .peak_t = 0.40, .n_stations = 18, .n_radial = 12, .color_tone = 0.64, .epimysium = 0.14, .bio = .{ .pcsa_gain = 0.92, .sex_gain = 0.10, .concave_factor = 0.14, .anime_soften = 0.12 } },
            .{ .name = "sartorius", .origin = lpt(asis, side, k, 0, -0.003, 0.002), .insert = lpt(pes, side, k, 0, 0.004, 0), .waypoints = wp(.{ lpt(lerpV(asis, anc.fem_shaft[si][1], 0.52), side, k, 0.002, 0, 0.018 * st_sart), clampMedial(lpt(anc.fem_shaft[si][2], side, k, -0.030, 0, 0.014 * st_sart), side, 0.034 * k), clampMedial(lpt(anc.fem_shaft[si][4], side, k, -0.035, 0, 0.004), side, 0.030 * k), clampMedial(lpt(fem_me, side, k, -0.006, 0, -0.009), side, 0.024 * k) }), .outward_hint = dir3(-side * 0.56, 0.0, 0.83), .drape_clearance_mm = 0.72 * (0.55 + 0.45 * st_sart), .bone_clearance_mm = 1.2, .tendon_r0 = 0.0060, .tendon_r1 = 0.0052, .tendon_flat0 = 0.44, .tendon_flat1 = 0.32, .belly_w = 0.0156, .belly_h_out = 0.0064 * (0.68 + 0.32 * st_sart), .belly_h_in = 0.0042, .t_mtj0 = 0.06, .t_mtj1 = 0.85, .mtj_feather = 0.10, .peak_t = 0.44, .n_stations = 30, .n_radial = 14, .color_tone = 0.66, .epimysium = 0.10, .bio = .{ .pcsa_gain = 0.82, .sex_gain = 0.12, .anime_soften = 0.14 } },
        });

        const ach_orig = lerpV(anc.soleal_line[si][0], anc.soleal_line[si][1], 0.50);
        const gastro_flat: f32 = 0.34;
        try s_leg_foot.addSculptedList(&.{
            .{ .name = "soleus_achilles", .origin = ach_orig, .insert = ach_ins, .waypoints = wp(.{ lpt(lerpV(ach_orig, ach_high, 0.52), side, k, 0, 0, -0.0075), ach_high, ach_upper, ach_waist, ach_flare }), .outward_hint = v3(0, 0, -1), .bone_clearance_mm = 1.0, .tendon_r0 = 0.0072, .tendon_r1 = 0.0074, .tendon_flat0 = 0.42, .tendon_flat1 = 0.56, .belly_w = 0.0200, .belly_h_out = 0.0114, .belly_h_in = 0.0102, .t_mtj0 = 0.05, .t_mtj1 = 0.44, .mtj_feather = 0.13, .mtj_v_skew = 0.08, .peak_t = 0.28, .twist_deg = side * 62.0, .n_stations = 34, .n_radial = 16, .color_tone = 0.40, .epimysium = 0.22, .bio = .{ .pcsa_gain = 1.08, .sex_gain = 0.14, .anime_soften = 0.14 }, .record_tendon = .achilles },
            .{ .name = "gastrocnemius_medial", .origin = fem_mc, .insert = lpt(ach_ins, side, k, -0.0002, 0.002, 0), .waypoints = wp(.{ lpt(lerpV(fem_mc, ach_high, 0.36), side, k, -0.0042, 0, -0.0115), lpt(lerpV(fem_mc, ach_high, 0.76), side, k, -0.0024, 0, -0.0095), lpt(ach_high, side, k, -0.0004, 0, -0.0005), lpt(ach_upper, side, k, -0.0002, 0, -0.0003), lpt(ach_waist, side, k, 0, 0, -0.0002), lpt(ach_flare, side, k, 0, 0, -0.0002) }), .outward_hint = dir3(-side * 0.24, 0.0, -0.97), .drape_surface = &leg_deep, .drape_clearance_mm = 0.85, .bone_clearance_mm = 1.0, .tendon_r0 = 0.0088, .tendon_r1 = 0.0038, .tendon_flat0 = 0.50, .tendon_flat1 = 0.36, .belly_w = 0.0278, .belly_h_out = 0.0205, .belly_h_in = 0.0135, .t_mtj0 = 0.05, .t_mtj1 = 0.57, .mtj_feather = 0.14, .mtj_v_skew = 0.09, .peak_t = 0.39, .pennation = .unipennate, .flatten_left = if (side < 0.0) gastro_flat else 0.0, .flatten_right = if (side > 0.0) gastro_flat else 0.0, .n_stations = 34, .n_radial = 16, .color_tone = 0.62, .epimysium = 0.16, .bio = .{ .pcsa_gain = 1.14, .sex_gain = 0.15, .concave_factor = 0.22, .anime_soften = 0.16 } },
            .{ .name = "gastrocnemius_lateral", .origin = fem_lc, .insert = lpt(ach_ins, side, k, 0.0002, 0.002, 0), .waypoints = wp(.{ lpt(lerpV(fem_lc, ach_high, 0.28), side, k, 0.0036, 0, -0.0098), lpt(lerpV(fem_lc, ach_high, 0.66), side, k, 0.0018, 0, -0.0068), lpt(ach_high, side, k, 0.0004, 0, -0.0005), lpt(ach_upper, side, k, 0.0002, 0, -0.0003), lpt(ach_waist, side, k, 0, 0, -0.0002), lpt(ach_flare, side, k, 0, 0, -0.0002) }), .outward_hint = dir3(side * 0.26, 0.0, -0.965), .drape_surface = &leg_deep, .drape_clearance_mm = 0.85, .bone_clearance_mm = 1.0, .tendon_r0 = 0.0080, .tendon_r1 = 0.0036, .tendon_flat0 = 0.50, .tendon_flat1 = 0.36, .belly_w = 0.0218, .belly_h_out = 0.0168, .belly_h_in = 0.0124, .t_mtj0 = 0.05, .t_mtj1 = 0.43, .mtj_feather = 0.14, .mtj_v_skew = 0.08, .peak_t = 0.25, .pennation = .unipennate, .flatten_left = if (side > 0.0) gastro_flat else 0.0, .flatten_right = if (side < 0.0) gastro_flat else 0.0, .n_stations = 34, .n_radial = 16, .color_tone = 0.54, .epimysium = 0.16, .bio = .{ .pcsa_gain = 1.08, .sex_gain = 0.15, .concave_factor = 0.22, .anime_soften = 0.16 } },
        });

        const rinf_lo_c = lpt(lerpV(sin_tar, lerpV(nav, cun1_med, 0.50), 0.50), side, k, 0, 0.009, 0.004);
        const fib_inf_base = lpt(lerpV(calc_lat, mt5, 0.36), side, k, 0, 0.004, 0);
        try s_leg_foot.withOutward(0.18, 0.18).withDrape(&leg_deep, 0.90).addApoList(&.{
            .{ .name = "ankle_extensor_retinaculum_sup", .origin_curve = crv(.{ lpt(ank_a, side, k, -0.015, 0.056, 0.001), lpt(ank_a, side, k, -0.015, 0.047, 0.001), lpt(ank_a, side, k, -0.015, 0.038, 0.001) }), .mid_curve = crv(.{ lpt(ank_a, side, k, 0, 0.058, 0.007), lpt(ank_a, side, k, 0, 0.049, 0.008), lpt(ank_a, side, k, 0, 0.040, 0.007) }), .insert_curve = crv(.{ lpt(lmal, side, k, 0, 0.060, 0.007), lpt(lmal, side, k, 0, 0.051, 0.007), lpt(lmal, side, k, 0, 0.042, 0.007) }), .outward_hint = dir3(side * 0.14, 0.10, 0.98), .insert_part = leg_m, .drape_clearance_mm = 0.95, .bone_clearance_mm = 1.2, .thickness = 0.0014, .nu = 6, .nv = 14 },
            .{ .name = "ankle_extensor_retinaculum_inf_sup", .origin_curve = crv(.{ lpt(sin_tar, side, k, 0.004, 0.005, -0.002), lpt(sin_tar, side, k, 0.004, 0, 0), lpt(sin_tar, side, k, 0.003, -0.005, 0.003) }), .mid_curve = crv(.{ lpt(ank_a, side, k, 0, 0.009, 0.007), lpt(ank_a, side, k, 0, 0.003, 0.008), lpt(ank_a, side, k, 0, -0.003, 0.007) }), .insert_curve = crv(.{ lpt(mmal, side, k, 0, 0.016, 0.007), lpt(mmal, side, k, 0, 0.010, 0.007), lpt(mmal, side, k, 0, 0.004, 0.007) }), .outward_hint = dir3(-side * 0.06, 0.44, 0.89), .origin_part = foot_m, .insert_part = leg_m, .part0 = foot_p, .part1 = leg_p, .drape_clearance_mm = 1.00, .bone_clearance_mm = 1.2, .thickness = 0.0014, .nu = 6, .nv = 16 },
            .{ .name = "ankle_extensor_retinaculum_inf_low", .origin_curve = crv(.{ lpt(sin_tar, side, k, 0.003, 0.002, -0.001), lpt(sin_tar, side, k, 0.003, 0, 0.004), lpt(sin_tar, side, k, 0.002, -0.002, 0.009) }), .mid_curve = crv(.{ lpt(rinf_lo_c, side, k, 0, 0.0015, -0.0045), rinf_lo_c, lpt(rinf_lo_c, side, k, 0, -0.0015, 0.0045) }), .insert_curve = crv(.{ lpt(nav, side, k, 0, 0.002, 0), lpt(lerpV(nav, cun1_med, 0.50), side, k, 0, 0.002, 0), lpt(cun1_med, side, k, 0, 0.002, 0) }), .outward_hint = dir3(-side * 0.14, 0.78, 0.61), .origin_part = foot_m, .part0 = foot_p, .part1 = leg_p, .drape_clearance_mm = 1.00, .bone_clearance_mm = 1.2, .thickness = 0.0013, .nu = 6, .nv = 14 },
            .{ .name = "ankle_fibular_retinaculum_sup", .origin_curve = crv(.{ lpt(lmal, side, k, 0, 0.007, -0.0055), lpt(lmal, side, k, 0, 0.002, -0.0055), lpt(lmal, side, k, 0, -0.003, -0.0050) }), .insert_curve = crv(.{ lpt(calc_lat, side, k, 0, 0.017, -0.005), lpt(calc_lat, side, k, 0, 0.011, -0.001), lpt(calc_lat, side, k, 0, 0.005, 0.003) }), .mid_bias = v3(side * 0.0035 * k, 0, -0.0028 * k), .outward_hint = dir3(side * 0.86, -0.10, -0.50), .part0 = foot_p, .part1 = leg_p, .bone_clearance_mm = 1.1, .thickness = 0.0013, .nu = 6, .nv = 10 },
            .{ .name = "ankle_fibular_retinaculum_inf", .origin_curve = crv(.{ lpt(sin_tar, side, k, 0.003, -0.002, -0.004), lpt(sin_tar, side, k, 0.003, -0.003, 0), lpt(sin_tar, side, k, 0.003, -0.004, 0.003) }), .insert_curve = crv(.{ lpt(fib_inf_base, side, k, 0, 0, -0.004), fib_inf_base, lpt(fib_inf_base, side, k, 0, 0, 0.004) }), .mid_bias = v3(side * 0.0030 * k, 0, 0), .outward_hint = dir3(side * 0.95, -0.18, 0.22), .origin_part = foot_m, .part0 = foot_p, .part1 = leg_p, .bone_clearance_mm = 1.0, .thickness = 0.0012, .nu = 6, .nv = 8 },
            .{ .name = "ankle_flexor_retinaculum", .origin_curve = crv(.{ lpt(mmal, side, k, 0, 0.007, -0.004), lpt(mmal, side, k, 0, 0.001, -0.004), lpt(mmal, side, k, 0, -0.004, -0.004) }), .insert_curve = crv(.{ lpt(calc_med, side, k, 0, 0.015, -0.005), lpt(calc_med, side, k, 0, 0.009, 0), lpt(calc_med, side, k, 0, 0.003, 0.004) }), .mid_bias = v3(-side * 0.0032 * k, 0, -0.0020 * k), .outward_hint = dir3(-side * 0.88, -0.14, -0.45), .part0 = foot_p, .part1 = leg_p, .bone_clearance_mm = 1.1, .thickness = 0.0013, .nu = 6, .nv = 10 },
        });
    }

    var leg_mid = try mb.captureLayerSurface();
    defer leg_mid.deinit();

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const leg_p = ba.legPart(side);
        const leg_m = ba.legMask(side);
        const s_leg = mb.scope(.{ .origin_part = leg_m, .insert_part = leg_m, .wrap_part = leg_m, .part0 = leg_p });

        const gt = anc.greater_troch[si];
        const gerdy = anc.gerdy_tub[si];
        const pat_c = anc.patella_center[si];
        const pat_sup = anc.patella_sup[si];
        const pat_inf = anc.patella_inf[si];
        const pat_med = anc.patella_med[si];
        const pat_lat = anc.patella_lat[si];
        const tib_tub = anc.tibial_tub[si];

        const it_w_s: f32 = 1.0 - 0.26 * sp.stylize_anime;
        const it_lat_m: f32 = std.math.clamp(0.55 + 0.45 * sp.muscle_mass, 0.74, 1.15);
        const it_orig_c = lpt(gt, side, k, 0.0045 * it_lat_m, 0.012 * it_w_s, 0);
        const it_mid_c = lpt(anc.fem_shaft[si][2], side, k, 0.0295 * it_lat_m * (0.86 + 0.14 * it_w_s), 0, 0.001);
        const qt_top_c = lpt(lerpV(anc.fem_shaft[si][5], pat_sup, 0.46), side, k, 0, 0, 0.0125);
        const pat_upper_dome = lerpV(pat_sup, pat_c, 0.20);
        const pat_low_dome = lerpV(pat_inf, pat_c, 0.24);
        const pat_hw_top = 0.0098;
        const pat_hw_bot = 0.0086;

        try s_leg.addApoList(&.{
            .{ .name = "iliotibial_band", .origin_curve = crv(.{ lpt(it_orig_c, side, k, -0.005, 0.008 * it_w_s, 0.023 * it_w_s), lpt(it_orig_c, side, k, -0.001, 0.004 * it_w_s, 0.012 * it_w_s), lpt(it_orig_c, side, k, 0.001, 0, 0), lpt(it_orig_c, side, k, -0.001, -0.004 * it_w_s, -0.012 * it_w_s), lpt(it_orig_c, side, k, -0.005, -0.008 * it_w_s, -0.024 * it_w_s) }), .mid_curve = crv(.{ lpt(it_mid_c, side, k, -0.005, 0, 0.019 * it_w_s), lpt(it_mid_c, side, k, -0.0008, 0, 0.010 * it_w_s), lpt(it_mid_c, side, k, 0.0020, 0, 0), lpt(it_mid_c, side, k, -0.0008, 0, -0.010 * it_w_s), lpt(it_mid_c, side, k, -0.005, 0, -0.019 * it_w_s) }), .insert_curve = crv(.{ lpt(gerdy, side, k, 0, 0.002, 0.0068), lpt(gerdy, side, k, 0, 0.001, 0.0034), gerdy, lpt(gerdy, side, k, 0, 0.001, -0.0034), lpt(gerdy, side, k, 0, 0.0015, -0.0068) }), .outward_hint = dir3(side * 0.98, 0.0, 0.14), .snap_origin = false, .insert_outward_mm = 0.20, .bone_clearance_mm = 1.6, .thickness = 0.0024 * (0.78 + 0.22 * it_w_s), .nu = 16, .nv = 26, .drape_surface = &leg_mid, .drape_clearance_mm = 2.25 * (0.68 + 0.32 * it_w_s), .pin_drape_v0 = false },
            .{ .name = "quadriceps_tendon_aponeurosis", .origin_curve = crv(.{ lpt(qt_top_c, side, k, -0.0125, -0.008, -0.004), lpt(qt_top_c, side, k, -0.0065, -0.0020, -0.0005), qt_top_c, lpt(qt_top_c, side, k, 0.0065, -0.0020, -0.0005), lpt(qt_top_c, side, k, 0.0125, -0.008, -0.004) }), .insert_curve = crv(.{ lpt(lerpV(pat_med, pat_sup, 0.42), side, k, 0, 0.001, 0), lpt(lerpV(pat_med, pat_upper_dome, 0.56), side, k, 0, 0.003, 0), pat_upper_dome, lpt(lerpV(pat_lat, pat_upper_dome, 0.56), side, k, 0, 0.003, 0), lpt(lerpV(pat_lat, pat_sup, 0.42), side, k, 0, 0.001, 0) }), .mid_bias = ant.mul(0.0024 * k), .outward_hint = ant, .snap_origin = false, .insert_outward_mm = 0.20, .bone_clearance_mm = 0.9, .thickness = 0.0017, .nu = 10, .nv = 8, .drape_surface = &leg_mid, .drape_clearance_mm = 1.25 },
            .{ .name = "patellar_ligament", .origin_curve = crv(.{ lpt(pat_low_dome, side, k, -pat_hw_top, 0.0032, 0), lpt(pat_low_dome, side, k, -pat_hw_top * 0.50, 0.0014, 0), pat_low_dome, lpt(pat_low_dome, side, k, pat_hw_top * 0.50, 0.0014, 0), lpt(pat_low_dome, side, k, pat_hw_top, 0.0032, 0) }), .insert_curve = crv(.{ lpt(tib_tub, side, k, -pat_hw_bot, 0, 0), lpt(tib_tub, side, k, -pat_hw_bot * 0.50, 0, 0), tib_tub, lpt(tib_tub, side, k, pat_hw_bot * 0.50, 0, 0), lpt(tib_tub, side, k, pat_hw_bot, 0, 0) }), .mid_bias = ant.mul(0.0009 * k), .outward_hint = ant, .origin_outward_mm = 0.20, .insert_outward_mm = 0.20, .bone_clearance_mm = 0.9, .thickness = 0.0026, .nu = 10, .nv = 12, .record_tendon = .patellar },
        });
    }
}
