const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = math.Vec3;
const v3 = ms.v3;
const dir3 = ms.dir3;
const offK = ms.offK;
const lerp = ms.lerp;
const lerpV = ms.lerpV;
const wp = ms.wp;
const crv = ms.crv;

fn neckSurfacePoint(sp: spec.CharSpec, anc: *const ba.OsteoAnchors, side: f32, y: f32, phi: f32, inset: f32) Vec3 {
    var vz = anc.vert_body[7].z;
    for (0..7) |i| {
        const a = anc.vert_body[i];
        const b = anc.vert_body[i + 1];
        if (y <= a.y and y >= b.y) {
            vz = lerp(a.z, b.z, (a.y - y) / @max(a.y - b.y, 1e-5));
            break;
        }
        if (i == 0 and y > a.y) {
            vz = a.z;
            break;
        }
    }
    const cz = vz + sp.neck_rz * 0.30;
    return v3(side * sp.neck_rx * 0.86 * inset * @sin(phi), y, cz + sp.neck_rz * 0.86 * inset * @cos(phi));
}

fn neckPushOut(sp: spec.CharSpec, anc: *const ba.OsteoAnchors, p: Vec3, inset: f32) Vec3 {
    const c = neckSurfacePoint(sp, anc, 1.0, p.y, 0.0, 0.0);
    const rx = sp.neck_rx * 0.86 * inset;
    const rz = sp.neck_rz * 0.86 * inset;
    const nx = p.x / rx;
    const nz = (p.z - c.z) / rz;
    const rho = @sqrt(nx * nx + nz * nz);
    if (rho >= 1.0 or rho < 1e-4) return p;
    return v3(p.x / rho, p.y, c.z + (p.z - c.z) / rho);
}

const HeadMetrics = struct {
    k: f32,
    sex: f32,
    st: f32,
    sc: f32,
    hw: f32,
    hh: f32,
    hd: f32,
    y_chin: f32,
    y_crown: f32,
    y_eye: f32,
    y_nose: f32,
    y_mouth: f32,
    h_upper: f32,
    h_mid: f32,
    h_sub: f32,
    cr_w: f32,
    z_face: f32,
    z_occ_back: f32,
    eye_x: f32,
    orb_w: f32,
    orb_h: f32,
    zyg_w: f32,
    arch_w_up: f32,
    arch_w_lo: f32,
    z_inc_up: f32,
    z_inc_lo: f32,
    chin_z: f32,

    fn fromSpec(sp: spec.CharSpec) HeadMetrics {
        const st = sp.stylize_anime;
        const hd = sp.head_d * 0.5;
        const y_crown = sp.yCrown();
        const y_eye = sp.yEye();
        const y_nose = sp.yNose();
        const y_mouth = sp.yMouth();
        const h_mid = y_eye - y_nose;
        const h_sub = y_nose - y_mouth;
        const sc = std.math.clamp((h_mid + h_sub) / 0.0632, 0.88, 1.15);
        const z_face = 0.006 + hd * lerp(0.815, 0.720, st);
        const arch_w_up = (0.0272 + 0.0028 * sp.sex) * sc * (1.0 - 0.12 * st);
        const z_inc_up = z_face - 0.0064 * sc;
        const z_inc_lo = z_inc_up - 0.0024 * sc;
        return .{
            .k = sp.height / 1.629,
            .sex = sp.sex,
            .st = st,
            .sc = sc,
            .hw = sp.head_w * 0.5,
            .hh = sp.head_h * 0.5,
            .hd = hd,
            .y_chin = sp.y_chin + 0.014 * st,
            .y_crown = y_crown,
            .y_eye = y_eye,
            .y_nose = y_nose,
            .y_mouth = y_mouth,
            .h_upper = y_crown - y_eye,
            .h_mid = h_mid,
            .h_sub = h_sub,
            .cr_w = sp.head_w * 0.5 * lerp(0.925, 0.855, st),
            .z_face = z_face,
            .z_occ_back = 0.006 - hd * lerp(0.922, 0.785, st),
            .eye_x = lerp(sp.eye_x * 0.96, sp.eye_x * 0.94, st),
            .orb_w = lerp((0.0170 + 0.0009 * sp.sex) * sc, 0.0200 * sc, st * 0.60),
            .orb_h = lerp((0.0155 - 0.0012 * sp.sex) * sc, 0.0176 * sc, st * 0.60),
            .zyg_w = sp.head_w * 0.5 * lerp(0.805, 0.745, st) + 0.0032 * sp.sex,
            .arch_w_up = arch_w_up,
            .arch_w_lo = arch_w_up - 0.0018 * sc,
            .z_inc_up = z_inc_up,
            .z_inc_lo = z_inc_lo,
            .chin_z = z_inc_lo - (0.0044 - 0.0024 * sp.sex + 0.0105 * st) * sc,
        };
    }
};

fn hpt(atlas: *const ms.LandmarkAtlas, x: f32, y: f32, z: f32) Vec3 {
    return atlas.pt(.head, v3(x, y, z));
}

pub fn build(mb: *ms.MuscleBuilder) !void {
    const atlas = mb.atlas;
    const sp = atlas.sp;
    const anc = mb.anchors;
    const hm = HeadMetrics.fromSpec(sp);
    const k = hm.k;
    const sc = hm.sc;
    const st = hm.st;

    const head_bit = spec.partBit(.head_neck);
    const torso_bit = spec.partBit(.torso);
    const hn_torso = head_bit | torso_bit;

    const jaw_sleek: f32 = (0.86 + 0.14 * sp.sex) * (1.0 - 0.30 * st);
    const neck_sleek: f32 = (0.88 + 0.12 * sp.sex) * (1.0 - 0.44 * st);
    const face_s: f32 = (0.90 + 0.10 * sp.sex) * (1.0 - 0.38 * st);
    const face_bio: ms.MuscleBioProfile = .{ .pcsa_gain = 0.18, .tendon_mass_gain = 0.03, .sex_gain = 0.10, .anime_soften = 0.24 };

    const s_head = mb.scope(.{ .origin_part = head_bit, .insert_part = head_bit, .wrap_part = head_bit, .part0 = .head_neck }).withOutward(0.20, 0.20);
    const s_face = s_head.withBio(face_bio);
    const s_neck = mb.scope(.{ .origin_part = hn_torso, .insert_part = hn_torso, .wrap_part = hn_torso, .part0 = .head_neck, .part1 = .torso }).withOutward(0.20, 0.20);

    const hyoid_pos = offK(anc.hyoid, k, 0.0, 0.0044, 0.0020);
    const larynx_prom = (0.0014 + 0.0034 * sp.sex) * (1.0 - 0.65 * st) * k;

    var modiolus: [2]Vec3 = undefined;
    const mouth_w = @max(hm.arch_w_up * lerp(0.96, 0.90, st), sp.mouth_half_w * 1.06);
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        modiolus[si] = mb.snapper.snapToCortex(hpt(atlas, side * mouth_w, hm.y_mouth - 0.0005 * sc, hm.z_inc_up - 0.0115 * sc), head_bit, 2.2 * (0.65 + 0.35 * face_s), dir3(side * 0.56, 0.0, 0.83));
    }

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const mast = anc.mastoid[si];
        const gon = anc.gonial_angle[si];
        const mbody = anc.mandible_body_lat[si];
        const chin = anc.chin_menton;
        const z1 = anc.zygomatic_arch[si][1];
        const z2 = anc.zygomatic_arch[si][2];
        const z3 = anc.zygomatic_arch[si][3];

        const out_temp = dir3(side * 0.96, 0.20, 0.06);
        const cor = anc.coronoid_mandible[si];
        const cor_ins = [3]Vec3{ offK(cor, k, 0.0, -0.0022, 0.0048), offK(cor, k, 0.0, 0.0018, 0.0), offK(cor, k, 0.0, -0.0024, -0.0048) };
        const temp_lift_s: f32 = 1.0 - 0.60 * st;
        const temp_orig = [5]Vec3{
            offK(anc.temporal_line[si][0], sc, 0.0, -0.0015, 0.0055 * temp_lift_s),
            offK(anc.temporal_line[si][1], sc, 0.0, 0.0095 * temp_lift_s, 0.0032 * temp_lift_s),
            offK(anc.temporal_line[si][2], sc, 0.0, 0.0115 * temp_lift_s, 0.0005),
            offK(anc.temporal_line[si][3], sc, 0.0, 0.0090 * temp_lift_s, -0.0028 * temp_lift_s),
            offK(anc.temporal_line[si][4], sc, 0.0, 0.0040 * temp_lift_s, -0.0036 * temp_lift_s),
        };
        const temp_mid_clr_mm: f32 = 2.4 + 2.8 * st;
        var temp_mid: [5]Vec3 = undefined;
        var tf_top: [5]Vec3 = undefined;
        var tf_bot: [5]Vec3 = undefined;
        const out_tf = dir3(side * 0.86, 0.50, 0.04);
        for (0..5) |i| {
            const p_ins_u = ms.evalPolylineCatmull(&cor_ins, @as(f32, @floatFromInt(i)) / 4.0);
            const p_hi = mb.snapper.snapToCortex(lerpV(temp_orig[i], p_ins_u, 0.36), head_bit, temp_mid_clr_mm, out_temp);
            const p_lo = mb.snapper.snapToCortex(lerpV(temp_orig[i], p_ins_u, 0.50), head_bit, temp_mid_clr_mm * 0.78, out_temp);
            temp_mid[i] = lerpV(p_hi, p_lo, 0.42).add(out_temp.mul((0.0018 + 0.0032 * st) * sc));
            const lift_y = (if (i == 0 or i == 4) @as(f32, 0.0115) else @as(f32, 0.0185)) * sc;
            tf_top[i] = mb.snapper.snapToCortex(temp_orig[i].add(v3(-side * 0.0085 * sc, lift_y, 0.0)), head_bit, 0.20, out_tf);
            tf_bot[i] = lerpV(temp_orig[i], temp_mid[i], 0.22).add(out_temp.mul(0.0022 * k));
        }

        const out_deep = dir3(side * 0.96, -0.02, 0.24);
        const ramus_hi_ant = offK(lerpV(mbody, z1, 0.44), sc, -side * 0.0018, 0.0, -0.0040);
        const ramus_hi_post = offK(lerpV(gon, z3, 0.42), sc, -side * 0.0016, 0.0015, 0.0055);
        try s_head.addSheetList(&.{
            .{ .name = "m_temporalis", .origin_curve = crv(&temp_orig), .insert_curve = crv(&cor_ins), .mid_curve = crv(&temp_mid), .outward_hint = out_temp, .wrap_bone = false, .thickness_out = 0.0078 * (0.88 + 0.12 * sp.sex) * (1.0 - 0.14 * st), .thickness_in = 0.0018, .edge_thick = 0.0010, .t_mtj0 = 0.07, .t_mtj1 = 0.70, .mtj_feather = 0.11, .peak_v = 0.36, .fascicle_grooves = 7, .nu = 16, .nv = 14, .color_tone = 0.46, .epimysium = 0.22, .shader_pennation = 1.0, .bio = .{ .pcsa_gain = 0.36, .sex_gain = 0.14, .concave_factor = 0.55, .anime_soften = 0.18 } },
            .{ .name = "m_masseter_deep", .origin_curve = crv(.{ offK(lerpV(z1, z2, 0.55), sc, -side * 0.0022, -0.0046, 0.0), offK(z2, sc, -side * 0.0024, -0.0046, -0.0010), offK(lerpV(z2, z3, 0.58), sc, -side * 0.0026, -0.0044, 0.0) }), .insert_curve = crv(.{ ramus_hi_ant, offK(lerpV(ramus_hi_ant, ramus_hi_post, 0.52), sc, 0.0, -0.0035, 0.0), ramus_hi_post }), .mid_bias = out_deep.mul(0.0014 * sc * jaw_sleek), .outward_hint = out_deep, .bone_clearance_mm = 1.0, .thickness_out = 0.0048 * jaw_sleek, .thickness_in = 0.0018, .edge_thick = 0.0009, .t_mtj0 = 0.14, .t_mtj1 = 0.90, .mtj_feather = 0.09, .peak_v = 0.48, .fascicle_grooves = 3, .nu = 8, .nv = 10, .color_tone = 0.36, .epimysium = 0.18, .bio = .{ .pcsa_gain = 0.36, .sex_gain = 0.16, .anime_soften = 0.28 } },
        });
        try s_head.addApo(.{ .name = "a_temporal_fascia", .origin_curve = crv(&tf_top), .insert_curve = crv(&tf_bot), .outward_hint = out_tf, .snap_insert = false, .bone_clearance_mm = 1.25 + 0.45 * st, .thickness = 0.0014, .nu = 14, .nv = 6 });

        const lc_orig = [3]Vec3{ offK(anc.vert_body[7], k, side * 0.0055, 0, 0.0050), offK(lerpV(anc.vert_body[6], anc.transverse[si][6], 0.48), k, 0, 0, 0.0040), offK(anc.transverse[si][5], k, -side * 0.0015, 0, 0.0025) };
        const lc_ins = [3]Vec3{ offK(anc.vert_body[0], k, side * 0.0045, 0.0020, 0.0050), offK(lerpV(anc.vert_body[0], anc.transverse[si][0], 0.50), k, 0, 0.0010, 0.0038), offK(anc.transverse[si][1], k, -side * 0.0015, 0, 0.0025) };
        var lc_mid: [3]Vec3 = undefined;
        for (0..3) |i| lc_mid[i] = offK(lerpV(anc.vert_body[3], anc.transverse[si][3], 0.22 + 0.58 * (@as(f32, @floatFromInt(i)) / 2.0)), k, side * 0.0022, 0.0, 0.0055 - 0.0012 * (@as(f32, @floatFromInt(i)) / 2.0));

        var semi_mid: [4]Vec3 = undefined;
        for (0..4) |i| semi_mid[i] = offK(lerpV(anc.spinous[3], anc.transverse[si][3], 0.22 + 0.62 * (@as(f32, @floatFromInt(i)) / 3.0)), k, side * 0.0030, 0.0, -0.0032);

        const rib1_ant = anc.rib_ant_mid[si][0];
        const rib1_post = anc.rib_post_angle[si][0];
        const rib_up = dir3(side * 0.20, 0.96, 0.18);
        const sca_orig = [4]Vec3{ offK(anc.transverse[si][1], k, 0, 0, 0.0032), offK(anc.transverse[si][2], k, 0, 0, 0.0035), offK(anc.transverse[si][4], k, 0, 0, 0.0035), offK(anc.transverse[si][5], k, 0, 0, 0.0035) };
        var sca_ins: [4]Vec3 = undefined;
        var sca_mid: [4]Vec3 = undefined;
        for (0..4) |i| {
            sca_ins[i] = mb.snapper.snapToCortex(offK(lerpV(rib1_ant, rib1_post, 0.18 + 0.06 * @as(f32, @floatFromInt(i))), k, 0, 0.0065, 0), torso_bit, 0.20, rib_up);
            sca_mid[i] = lerpV(lerpV(sca_orig[i], sca_ins[i], 0.50), offK(anc.transverse[si][4], k, side * 0.0005, 0, 0.0038), 0.24);
        }

        const smed_orig = [5]Vec3{ offK(anc.transverse[si][0], k, 0, -0.0010, 0.0008), offK(anc.transverse[si][1], k, 0, 0, 0.0008), offK(anc.transverse[si][3], k, 0, 0, 0.0004), offK(anc.transverse[si][5], k, 0, 0, -0.0002), offK(anc.transverse[si][6], k, side * 0.0015, 0, -0.0008) };
        var smed_ins: [5]Vec3 = undefined;
        var smed_mid: [5]Vec3 = undefined;
        for (0..5) |i| {
            smed_ins[i] = mb.snapper.snapToCortex(offK(lerpV(rib1_ant, rib1_post, 0.34 + 0.07 * @as(f32, @floatFromInt(i))), k, 0, 0.0068, 0), torso_bit, 0.20, rib_up);
            const chord = lerpV(smed_orig[i], smed_ins[i], 0.50);
            const c_idx: usize = if (i < 2) 4 else if (i < 4) 5 else 6;
            const hugged = lerpV(chord, offK(anc.transverse[si][c_idx], k, side * 0.0024 * neck_sleek, 0, 0.0002), 0.42 + 0.30 * st);
            smed_mid[i] = chord.add(hugged.sub(chord).mul(1.55));
        }

        const scp_orig = [4]Vec3{ offK(anc.transverse[si][3], k, 0, 0, -0.0012), offK(anc.transverse[si][4], k, 0, 0, -0.0014), offK(anc.transverse[si][5], k, 0, 0, -0.0016), offK(anc.transverse[si][6], k, side * 0.0018, 0, -0.0018) };
        var scp_ins: [4]Vec3 = undefined;
        var scp_mid: [4]Vec3 = undefined;
        for (0..4) |i| {
            scp_ins[i] = mb.snapper.snapToCortex(offK(lerpV(anc.rib_post_angle[si][1], anc.rib_lat[si][0], 0.14 + 0.06 * @as(f32, @floatFromInt(i))), k, 0, 0.0062, 0), torso_bit, 0.20, rib_up);
            const chord = lerpV(scp_orig[i], scp_ins[i], 0.50);
            const hugged = lerpV(chord, offK(anc.transverse[si][5 + (i / 2)], k, side * 0.0024 * neck_sleek, 0, -0.0020), 0.42 + 0.26 * st);
            scp_mid[i] = chord.add(hugged.sub(chord).mul(1.45));
        }

        const sup_ang = anc.scapula_medial[si][0];
        const sp_root = anc.scapula_medial[si][1];
        const lev_orig = [4]Vec3{ offK(anc.transverse[si][0], k, 0, 0.0010, -0.0015), offK(anc.transverse[si][1], k, 0, 0, -0.0015), offK(anc.transverse[si][2], k, 0, 0, -0.0015), offK(anc.transverse[si][3], k, 0, -0.0010, -0.0018) };
        const lev_ins = [4]Vec3{ offK(sup_ang, k, -side * 0.0014, 0.0012, -0.0012), offK(lerpV(sup_ang, sp_root, 0.25), k, -side * 0.0010, 0, -0.0012), offK(lerpV(sup_ang, sp_root, 0.50), k, -side * 0.0008, 0, -0.0012), offK(lerpV(sup_ang, sp_root, 0.75), k, -side * 0.0008, 0, -0.0012) };
        var lev_mid: [4]Vec3 = undefined;
        for (0..4) |i| {
            const uf = @as(f32, @floatFromInt(i)) / 3.0;
            const chord = lerpV(lev_orig[i], lev_ins[i], 0.50);
            const hugged = lerpV(chord, offK(anc.transverse[si][4 + (i / 2)], k, side * 0.0022 * neck_sleek, -0.0020 * st, -0.0042 * neck_sleek), (0.50 + 0.24 * st) * (1.0 - 0.18 * uf));
            lev_mid[i] = chord.add(hugged.sub(chord).mul(1.70));
        }

        const st_th_orig = [3]Vec3{ offK(anc.sternum_line[0], k, side * 0.0024, -0.0032, -0.0020), offK(anc.sternum_line[0], k, side * 0.0105, -0.0034, -0.0032), offK(lerpV(anc.sternum_line[0], anc.rib_ant_mid[si][0], 0.34), k, 0, 0.0020, -0.0028) };
        const st_th_ins = [3]Vec3{ offK(hyoid_pos, k, side * 0.0020, 0.0016, 0.0014), offK(hyoid_pos, k, side * 0.0110, 0.0015, -0.0015), offK(hyoid_pos, k, side * 0.0190, 0.0020, -0.0072) };
        var st_th_mid: [3]Vec3 = undefined;
        for (0..3) |i| {
            const uf = @as(f32, @floatFromInt(i)) / 2.0;
            st_th_mid[i] = lerpV(st_th_orig[i], st_th_ins[i], 0.58).add(v3(side * 0.0018 * uf * k, 0.0, larynx_prom * (1.0 - 0.68 * uf) + 0.0026 * k));
        }

        try s_neck.addSheetList(&.{
            .{ .name = "m_longus_colli_capitis", .origin_curve = crv(&lc_orig), .insert_curve = crv(&lc_ins), .mid_curve = crv(&lc_mid), .outward_hint = dir3(side * 0.48, 0.04, 0.88), .insert_part = head_bit, .bone_clearance_mm = 1.0, .thickness_out = 0.0062 * neck_sleek, .thickness_in = 0.0034, .edge_thick = 0.0015, .t_mtj0 = 0.06, .t_mtj1 = 0.92, .mtj_feather = 0.08, .peak_v = 0.52, .fascicle_grooves = 2, .nu = 8, .nv = 14, .color_tone = 0.32, .bio = .{ .pcsa_gain = 0.30, .sex_gain = 0.12, .concave_factor = 0.06, .anime_soften = 0.22 } },
            .{ .name = "m_semispinalis_cervicis", .origin_curve = crv(.{ offK(anc.transverse[si][3], k, -side * 0.0015, 0, -0.0015), offK(anc.transverse[si][5], k, -side * 0.0015, 0, -0.0015), offK(anc.transverse[si][6], k, -side * 0.0015, 0, -0.0015), offK(anc.transverse[si][8], k, -side * 0.0015, 0, -0.0015) }), .insert_curve = crv(.{ offK(anc.spinous[1], k, side * 0.0030, 0, 0.0010), offK(anc.spinous[2], k, side * 0.0032, 0, 0.0010), offK(anc.spinous[4], k, side * 0.0034, 0, 0.0010), offK(anc.spinous[6], k, side * 0.0034, 0, 0.0010) }), .mid_bias = v3(side * 0.0026 * k, 0.0, -0.0026 * k), .outward_hint = dir3(side * 0.44, 0.06, -0.89), .bone_clearance_mm = 1.0, .thickness_out = 0.0058 * neck_sleek, .thickness_in = 0.0034, .edge_thick = 0.0015, .t_mtj0 = 0.06, .t_mtj1 = 0.90, .mtj_feather = 0.08, .peak_v = 0.50, .fascicle_grooves = 2, .nu = 8, .nv = 12, .color_tone = 0.34, .bio = .{ .pcsa_gain = 0.36, .sex_gain = 0.14, .concave_factor = 0.08, .anime_soften = 0.24 } },
            .{ .name = "m_semispinalis_capitis", .origin_curve = crv(.{ offK(anc.spinous[6], k, side * 0.0040, 0, -0.0010), offK(anc.transverse[si][6], k, -side * 0.0035, 0, -0.0015), offK(anc.transverse[si][7], k, -side * 0.0015, 0, -0.0015), offK(anc.transverse[si][8], k, 0, 0, -0.0015) }), .insert_curve = crv(.{ offK(anc.superior_nuchal_line[si][0], k, side * 0.0014, -0.0044, -0.0010), offK(anc.superior_nuchal_line[si][1], k, side * 0.0004, -0.0046, -0.0010), offK(anc.superior_nuchal_line[si][2], k, -side * 0.0005, -0.0044, -0.0010), offK(anc.superior_nuchal_line[si][3], k, -side * 0.0012, -0.0042, -0.0010) }), .mid_curve = crv(&semi_mid), .outward_hint = dir3(side * 0.22, 0.08, -0.97), .insert_part = head_bit, .bone_clearance_mm = 1.4, .thickness_out = 0.0068 * neck_sleek, .thickness_in = 0.0028, .edge_thick = 0.0012, .t_mtj0 = 0.07, .t_mtj1 = 0.90, .mtj_feather = 0.08, .peak_v = 0.54, .fascicle_grooves = 3, .nu = 10, .nv = 14, .color_tone = 0.42, .bio = .{ .pcsa_gain = 0.44, .sex_gain = 0.18, .concave_factor = 0.10, .anime_soften = 0.24 } },
            .{ .name = "m_scalenus_anterior", .origin_curve = crv(&sca_orig), .insert_curve = crv(&sca_ins), .mid_curve = crv(&sca_mid), .outward_hint = dir3(side * 0.74, 0.18, 0.64), .insert_part = torso_bit, .bone_clearance_mm = 1.2, .thickness_out = 0.0046 * neck_sleek, .thickness_in = 0.0028, .edge_thick = 0.0010, .t_mtj0 = 0.08, .t_mtj1 = 0.88, .mtj_feather = 0.08, .peak_v = 0.48, .fascicle_grooves = 2, .nu = 8, .nv = 14, .color_tone = 0.46, .bio = .{ .pcsa_gain = 0.34, .sex_gain = 0.16, .concave_factor = 0.08, .anime_soften = 0.26 } },
            .{ .name = "m_scalenus_medius", .origin_curve = crv(&smed_orig), .insert_curve = crv(&smed_ins), .mid_curve = crv(&smed_mid), .outward_hint = dir3(side * 0.94, 0.20, 0.22), .insert_part = torso_bit, .bone_clearance_mm = 1.6 * (1.0 - 0.28 * st), .thickness_out = 0.0056 * neck_sleek * (1.0 - 0.24 * st), .thickness_in = 0.0034, .edge_thick = 0.0013, .t_mtj0 = 0.08, .t_mtj1 = 0.88, .mtj_feather = 0.08, .peak_v = 0.50, .fascicle_grooves = 3, .nu = 10, .nv = 16, .color_tone = 0.52, .bio = .{ .pcsa_gain = 0.36, .sex_gain = 0.16, .concave_factor = 0.10, .anime_soften = 0.26 } },
            .{ .name = "m_scalenus_posterior", .origin_curve = crv(&scp_orig), .insert_curve = crv(&scp_ins), .mid_curve = crv(&scp_mid), .outward_hint = dir3(side * 0.88, 0.20, -0.42), .insert_part = torso_bit, .bone_clearance_mm = 1.8, .thickness_out = 0.0048 * neck_sleek, .thickness_in = 0.0032, .edge_thick = 0.0012, .t_mtj0 = 0.09, .t_mtj1 = 0.87, .mtj_feather = 0.08, .peak_v = 0.48, .fascicle_grooves = 2, .nu = 8, .nv = 14, .color_tone = 0.36, .epimysium = 0.16, .bio = .{ .pcsa_gain = 0.34, .sex_gain = 0.16, .anime_soften = 0.26 } },
            .{ .name = "m_levator_scapulae", .origin_curve = crv(&lev_orig), .insert_curve = crv(&lev_ins), .mid_curve = crv(&lev_mid), .outward_hint = dir3(side * 0.78, 0.14, -0.61), .insert_part = torso_bit, .bone_clearance_mm = 2.1 * (1.0 - 0.25 * st), .thickness_out = 0.0066 * neck_sleek * (1.0 - 0.20 * st), .thickness_in = 0.0036, .edge_thick = 0.0014, .t_mtj0 = 0.08, .t_mtj1 = 0.89, .mtj_feather = 0.08, .peak_v = 0.52, .fascicle_grooves = 3, .nu = 10, .nv = 16, .color_tone = 0.54, .bio = .{ .pcsa_gain = 0.44, .sex_gain = 0.18, .concave_factor = 0.10, .anime_soften = 0.24 } },
            .{ .name = "m_sternothyroid_thyrohyoid", .origin_curve = crv(&st_th_orig), .insert_curve = crv(&st_th_ins), .mid_curve = crv(&st_th_mid), .outward_hint = dir3(side * 0.44, 0.04, 0.90), .origin_part = torso_bit, .insert_part = head_bit, .wrap_part = torso_bit, .snap_insert = false, .wrap_bone = false, .thickness_out = 0.0044 * neck_sleek, .thickness_in = 0.0048, .edge_thick = 0.0014, .t_mtj0 = 0.08, .t_mtj1 = 0.90, .mtj_feather = 0.08, .peak_v = 0.58, .fascicle_grooves = 2, .nu = 8, .nv = 14, .color_tone = 0.38, .bio = .{ .pcsa_gain = 0.24, .sex_gain = 0.14, .anime_soften = 0.28 } },
            .{ .name = "m_mylohyoid", .origin_curve = crv(.{ offK(chin, k, side * 0.0022, -0.0022, -0.0045), offK(lerpV(chin, mbody, 0.36), k, -side * 0.0018, -0.0018, -0.0035), offK(lerpV(chin, mbody, 0.72), k, -side * 0.0032, -0.0016, -0.0028), offK(lerpV(mbody, gon, 0.25), k, -side * 0.0045, -0.0010, -0.0020) }), .insert_curve = crv(.{ offK(hyoid_pos, k, side * 0.0018, 0.0014, 0.0026), offK(hyoid_pos, k, side * 0.0070, 0.0014, 0.0010), offK(hyoid_pos, k, side * 0.0125, 0.0016, -0.0020), offK(hyoid_pos, k, side * 0.0175, 0.0022, -0.0062) }), .mid_bias = v3(0.0, 0.0018 * k, -0.0015 * k), .outward_hint = dir3(side * 0.24, -0.90, 0.36), .origin_part = head_bit, .insert_part = head_bit, .snap_insert = false, .wrap_bone = false, .thickness_out = 0.0032 * jaw_sleek, .thickness_in = 0.0024, .edge_thick = 0.0010, .t_mtj0 = 0.08, .t_mtj1 = 0.90, .mtj_feather = 0.08, .peak_v = 0.45, .fascicle_grooves = 3, .nu = 8, .nv = 8, .color_tone = 0.44, .bio = .{ .pcsa_gain = 0.22, .sex_gain = 0.12, .anime_soften = 0.26 } },
        });

        const cl_sling = lerpV(anc.clavicle_curve[si][1], anc.clavicle_curve[si][2], 0.42);
        const rib1_mid = lerpV(rib1_ant, rib1_post, 0.34);
        const digp_orig = offK(mast, k, -side * 0.0035, 0.0010, 0.0015);
        const digp_ins = offK(hyoid_pos, k, side * 0.0150, 0.0015, -0.0035);
        try s_neck.addSculpted(.{
            .name = "m_omohyoid",
            .origin = offK(hyoid_pos, k, side * 0.0145, -0.0012, -0.0010),
            .insert = offK(lerpV(sup_ang, anc.coracoid[si], 0.22), k, 0.0, 0.0020, 0.0),
            .waypoints = wp(.{v3(cl_sling.x * 0.84, @min(cl_sling.y - 0.0012 * k, rib1_mid.y + 0.0038 * k), cl_sling.z - 0.0095 * k)}),
            .outward_hint = dir3(side * 0.64, 0.20, 0.74),
            .origin_part = head_bit,
            .insert_part = torso_bit,
            .snap_origin = false,
            .bone_clearance_mm = 1.2,
            .tendon_r0 = 0.0030,
            .tendon_r1 = 0.0032,
            .tendon_flat0 = 0.36,
            .tendon_flat1 = 0.36,
            .belly_w = 0.0046 * neck_sleek,
            .belly_h_out = 0.0022,
            .belly_h_in = 0.0015,
            .t_mtj0 = 0.08,
            .t_mtj1 = 0.89,
            .mtj_feather = 0.08,
            .peak_t = 0.30,
            .n_stations = 18,
            .n_radial = 10,
            .color_tone = 0.58,
            .bio = .{ .pcsa_gain = 0.22, .sex_gain = 0.12, .anime_soften = 0.28 },
        });
        try s_head.addSculpted(.{
            .name = "m_digastric_posterior",
            .origin = digp_orig,
            .insert = digp_ins,
            .waypoints = wp(.{offK(lerpV(digp_orig, digp_ins, 0.48), k, -side * 0.0020, -0.0025, 0.0020)}),
            .outward_hint = dir3(side * 0.72, -0.34, 0.60),
            .snap_insert = false,
            .wrap_bone = false,
            .tendon_r0 = 0.0034 * jaw_sleek,
            .tendon_r1 = 0.0024 * jaw_sleek,
            .tendon_flat0 = 0.55,
            .tendon_flat1 = 0.60,
            .belly_w = 0.0056 * neck_sleek,
            .belly_h_out = 0.0038 * neck_sleek,
            .belly_h_in = 0.0026,
            .t_mtj0 = 0.12,
            .t_mtj1 = 0.80,
            .mtj_feather = 0.10,
            .peak_t = 0.42,
            .n_stations = 14,
            .n_radial = 10,
            .color_tone = 0.50,
            .bio = .{ .pcsa_gain = 0.26, .sex_gain = 0.12, .anime_soften = 0.26 },
        });

        const out_buc = dir3(side * 0.84, 0.02, 0.54);
        const buc_back_x = hm.arch_w_up * 1.15;
        const buc_back_z = hm.z_inc_up - 0.044 * sc;
        const buc_orig = [4]Vec3{
            hpt(atlas, side * buc_back_x, hm.y_mouth + 0.0210 * sc, buc_back_z + 0.004 * sc),
            hpt(atlas, side * buc_back_x * 1.04, hm.y_mouth + 0.0070 * sc, buc_back_z),
            hpt(atlas, side * buc_back_x * 1.04, hm.y_mouth - 0.0070 * sc, buc_back_z),
            hpt(atlas, side * buc_back_x, hm.y_mouth - 0.0210 * sc, buc_back_z + 0.004 * sc),
        };
        const buc_ins = [4]Vec3{
            offK(modiolus[si], sc, -side * 0.0035, 0.0100, -0.0010),
            offK(modiolus[si], sc, -side * 0.0010, 0.0032, -0.0010),
            offK(modiolus[si], sc, -side * 0.0010, -0.0032, -0.0010),
            offK(modiolus[si], sc, -side * 0.0035, -0.0100, -0.0012),
        };
        var buc_mid: [4]Vec3 = undefined;
        for (0..4) |i| buc_mid[i] = lerpV(buc_orig[i], buc_ins[i], 0.50).add(out_buc.mul(0.0056 * sc * face_s)).add(v3(0.0, if (i == 3) -0.0022 * sc else 0.0, 0.0));

        const out_lao = dir3(side * 0.44, -0.06, 0.90);
        const out_ment = dir3(side * 0.16, -0.20, 0.97);
        const out_dli = dir3(side * 0.34, -0.18, 0.92);
        const ment_w = lerp(0.0124, 0.0156, sp.sex) * sc * (1.0 - 0.14 * st);
        const y_ment_top = hm.y_mouth - 0.0105 * sc;
        const y_ment_bot = hm.y_chin + 0.0022 * sc;
        const y_dli_top = hm.y_mouth - 0.0056 * sc;
        const y_brow_in = hm.y_eye + hm.orb_h + 0.0030 * sc;

        try s_face.addSheetList(&.{
            .{ .name = "m_buccinator", .origin_curve = crv(&buc_orig), .insert_curve = crv(&buc_ins), .mid_curve = crv(&buc_mid), .outward_hint = out_buc, .snap_insert = false, .bone_clearance_mm = 1.65 * (0.60 + 0.40 * face_s), .thickness_out = 0.0040 * face_s, .thickness_in = 0.0018, .edge_thick = 0.0009, .t_mtj0 = 0.05, .t_mtj1 = 0.95, .peak_v = 0.48, .fascicle_grooves = 4, .nu = 10, .nv = 12, .color_tone = 0.34, .epimysium = 0.14 },
            .{ .name = "m_levator_anguli_oris", .origin_curve = crv(.{ hpt(atlas, side * (hm.eye_x * 0.66), hm.y_nose + 0.0030 * sc, hm.z_face - 0.003 * sc), hpt(atlas, side * (hm.eye_x * 0.94), hm.y_nose + 0.0020 * sc, hm.z_face - 0.007 * sc), hpt(atlas, side * (hm.eye_x * 1.22), hm.y_nose - 0.0005 * sc, hm.z_face - 0.012 * sc) }), .insert_curve = crv(.{ offK(modiolus[si], sc, -side * 0.0040, 0.0042, -0.0008), offK(modiolus[si], sc, -side * 0.0010, 0.0024, -0.0008), offK(modiolus[si], sc, side * 0.0015, 0.0008, -0.0010) }), .mid_bias = out_lao.mul(0.0022 * sc * face_s), .outward_hint = out_lao, .snap_insert = false, .bone_clearance_mm = 1.25 * (0.60 + 0.40 * face_s), .thickness_out = 0.0028 * face_s, .thickness_in = 0.0010, .edge_thick = 0.0006, .t_mtj0 = 0.05, .t_mtj1 = 0.95, .peak_v = 0.50, .fascicle_grooves = 2, .nu = 6, .nv = 8, .color_tone = 0.40, .epimysium = 0.14 },
            .{ .name = "m_mentalis", .origin_curve = crv(.{ hpt(atlas, side * 0.0009 * sc, y_ment_top, hm.z_inc_lo - 0.0012 * sc), hpt(atlas, side * ment_w * 0.48, y_ment_top - 0.0006 * sc, hm.z_inc_lo - 0.0028 * sc), hpt(atlas, side * ment_w * 0.90, y_ment_top - 0.0018 * sc, hm.z_inc_lo - 0.0055 * sc) }), .insert_curve = crv(.{ hpt(atlas, side * 0.0008 * sc, y_ment_bot, hm.chin_z + 0.0044 * sc), hpt(atlas, side * ment_w * 0.58, y_ment_bot + 0.0002 * sc, hm.chin_z + 0.0030 * sc), hpt(atlas, side * ment_w * 1.12, y_ment_bot + 0.0010 * sc, hm.chin_z - 0.0008 * sc) }), .mid_bias = out_ment.mul(0.0032 * sc * face_s), .outward_hint = out_ment, .bone_clearance_mm = 1.90 * (0.62 + 0.38 * face_s), .thickness_out = 0.0038 * face_s, .thickness_in = 0.0012, .edge_thick = 0.0008, .t_mtj0 = 0.04, .t_mtj1 = 0.96, .peak_v = 0.60, .fascicle_grooves = 3, .nu = 8, .nv = 10, .color_tone = 0.68, .epimysium = 0.10 },
            .{ .name = "m_depressor_labii_inferioris", .origin_curve = crv(.{ hpt(atlas, side * 0.0075 * sc, hm.y_chin + 0.0030 * sc, hm.chin_z + 0.0020 * sc), offK(lerpV(chin, mbody, 0.16), sc, 0, -0.0032, 0.0022), offK(lerpV(chin, mbody, 0.30), sc, 0, -0.0028, 0.0016), offK(lerpV(chin, mbody, 0.45), sc, 0, -0.0020, 0.0012) }), .insert_curve = crv(.{ hpt(atlas, side * 0.0016 * sc, y_dli_top, hm.z_inc_lo + 0.0030 * sc), hpt(atlas, side * mouth_w * 0.34, y_dli_top, hm.z_inc_lo + 0.0020 * sc), hpt(atlas, side * mouth_w * 0.66, y_dli_top + 0.0005 * sc, hm.z_inc_lo - 0.0018 * sc), offK(modiolus[si], sc, -side * 0.0018, -0.0046, -0.0002) }), .mid_bias = out_dli.mul(0.0026 * sc * face_s), .outward_hint = out_dli, .snap_insert = false, .bone_clearance_mm = 1.95 * (0.62 + 0.38 * face_s), .thickness_out = 0.0031 * face_s, .thickness_in = 0.0010, .edge_thick = 0.0007, .t_mtj0 = 0.04, .t_mtj1 = 0.96, .peak_v = 0.52, .fascicle_grooves = 3, .nu = 10, .nv = 10, .color_tone = 0.58, .epimysium = 0.12 },
            .{ .name = "m_corrugator_supercilii", .origin_curve = crv(.{ hpt(atlas, side * 0.0018 * sc, y_brow_in - 0.0025 * sc, hm.z_face + 0.004 * sc), hpt(atlas, side * 0.0025 * sc, y_brow_in + 0.0060 * sc, hm.z_face + 0.003 * sc) }), .insert_curve = crv(.{ hpt(atlas, side * (hm.eye_x + hm.orb_w * 0.28), y_brow_in + 0.0028 * sc, hm.z_face - 0.005 * sc), hpt(atlas, side * (hm.eye_x + hm.orb_w * 0.38), y_brow_in + 0.0110 * sc, hm.z_face - 0.006 * sc) }), .outward_hint = dir3(side * 0.22, 0.16, 0.96), .bone_clearance_mm = 1.30 * (0.60 + 0.40 * face_s), .thickness_out = 0.0024 * face_s, .thickness_in = 0.0008, .edge_thick = 0.0005, .t_mtj0 = 0.05, .t_mtj1 = 0.92, .peak_v = 0.44, .fascicle_grooves = 2, .nu = 6, .nv = 8, .color_tone = 0.48, .epimysium = 0.14 },
        });
    }

    var deep_surf = try mb.captureLayerSurface();
    defer deep_surf.deinit();
    const s_neck_drape = s_neck.withDrape(&deep_surf, null);
    const s_face_drape = s_face.withDrape(&deep_surf, null);

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const mast = anc.mastoid[si];
        const gon = anc.gonial_angle[si];
        const mbody = anc.mandible_body_lat[si];
        const chin = anc.chin_menton;
        const nuch4 = anc.superior_nuchal_line[si][4];
        const nuch3 = anc.superior_nuchal_line[si][3];
        const z0 = anc.zygomatic_arch[si][0];
        const z1 = anc.zygomatic_arch[si][1];
        const z2 = anc.zygomatic_arch[si][2];

        const spl_orig = [5]Vec3{ offK(anc.spinous[3], k, side * 0.0020, 0, -0.0012), offK(anc.spinous[4], k, side * 0.0022, 0, -0.0014), offK(anc.spinous[6], k, side * 0.0024, 0, -0.0015), offK(anc.spinous[7], k, side * 0.0024, 0, -0.0015), offK(anc.spinous[8], k, side * 0.0024, 0, -0.0015) };
        const spl_ins = [5]Vec3{ offK(anc.superior_nuchal_line[si][1], k, side * 0.0012, -0.0016, -0.0012), offK(anc.superior_nuchal_line[si][2], k, 0, -0.0016, -0.0012), offK(anc.superior_nuchal_line[si][3], k, 0, -0.0016, -0.0012), offK(nuch4, k, 0, -0.0016, -0.0012), offK(mast, k, side * 0.0005, 0.0016, -0.0036) };
        var spl_mid: [5]Vec3 = undefined;
        for (0..5) |i| {
            const uf = @as(f32, @floatFromInt(i)) / 4.0;
            spl_mid[i] = offK(lerpV(lerpV(spl_orig[i], spl_ins[i], 0.50), anc.transverse[si][1 + @min(i, 4)], 0.34), k, side * (0.0042 + 0.0018 * uf) * neck_sleek, 0.0008, -(0.0086 - 0.0022 * uf) * neck_sleek);
        }

        const up_post_hint = dir3(0.0, 0.92, -0.39);
        const cl0 = anc.clavicle_curve[si][0];
        const cl1 = anc.clavicle_curve[si][1];
        const cl2 = anc.clavicle_curve[si][2];
        const raw_cl_orig = [3]Vec3{ offK(lerpV(cl0, cl1, 0.46 - 0.14 * st), k, 0, 0.0092, -0.0042), offK(lerpV(cl0, cl1, 0.76 - 0.18 * st), k, 0, 0.0092, -0.0048), offK(lerpV(cl1, cl2, 0.06 - 0.04 * st), k, 0, 0.0092, -0.0052) };
        var cl_orig: [3]Vec3 = undefined;
        for (0..3) |i| cl_orig[i] = mb.snapper.snapToCortex(raw_cl_orig[i], torso_bit, 0.20, up_post_hint);
        const cl_ins = [3]Vec3{ offK(mast, k, side * 0.0008, 0.0022, -0.0022), offK(nuch4, k, 0, 0.0006, -0.0012), lerpV(nuch3, nuch4, 0.54) };
        const scm_in = (0.76 + 0.16 * sp.sex) * (1.0 - 0.25 * st);
        var cl_mid: [3]Vec3 = undefined;
        for (0..3) |i| cl_mid[i] = offK(neckPushOut(sp, anc, lerpV(cl_orig[i], cl_ins[i], 0.50), 1.0), k, side * (0.0012 + 0.0006 * (@as(f32, @floatFromInt(i)) / 2.0)) * scm_in, 0, 0);

        const out_mass = dir3(side * 0.88, -0.08, 0.46);
        const mass_orig = [4]Vec3{ offK(z0, sc, -side * 0.0020, -0.0044, 0.0075), offK(lerpV(z0, z1, 0.52), sc, -side * 0.0008, -0.0048, 0.0022), offK(lerpV(z1, z2, 0.44), sc, -side * 0.0008, -0.0046, 0.0), offK(z2, sc, -side * 0.0010, -0.0044, -0.0020) };
        const mass_ant_ins = offK(lerpV(chin, mbody, 0.62), sc, side * 0.0010, 0.0010, 0.0010);
        const mass_ins = [4]Vec3{ mass_ant_ins, offK(lerpV(mass_ant_ins, mbody, 0.65), sc, 0, -0.0016, 0), offK(lerpV(mbody, gon, 0.55), sc, 0, -0.0026, -0.0008), offK(gon, sc, 0, 0.0016, -0.0024) };
        var mass_mid: [4]Vec3 = undefined;
        for (0..4) |i| mass_mid[i] = lerpV(mass_orig[i], mass_ins[i], 0.50).add(out_mass.mul(0.0038 * sc * jaw_sleek));

        try s_neck_drape.addSheetList(&.{
            .{ .name = "m_splenius_capitis", .origin_curve = crv(&spl_orig), .insert_curve = crv(&spl_ins), .mid_curve = crv(&spl_mid), .outward_hint = dir3(side * 0.62, 0.12, -0.78), .insert_part = head_bit, .drape_clearance_mm = 1.1, .bone_clearance_mm = 1.6, .thickness_out = 0.0056 * neck_sleek, .thickness_in = 0.0024, .edge_thick = 0.0010, .t_mtj0 = 0.04, .t_mtj1 = 0.89, .mtj_feather = 0.07, .peak_v = 0.50, .fascicle_grooves = 4, .nu = 12, .nv = 16, .color_tone = 0.48, .epimysium = 0.16, .bio = .{ .pcsa_gain = 0.46, .sex_gain = 0.18, .concave_factor = 0.10, .anime_soften = 0.24 } },
            .{ .name = "m_scm_clavicular", .origin_curve = crv(&cl_orig), .insert_curve = crv(&cl_ins), .mid_curve = crv(&cl_mid), .outward_hint = dir3(side * 0.86, 0.24, 0.45), .origin_part = torso_bit, .insert_part = head_bit, .drape_clearance_mm = 1.0, .bone_clearance_mm = 1.4, .thickness_out = 0.0046 * neck_sleek, .thickness_in = 0.0018, .edge_thick = 0.0008, .t_mtj0 = 0.07, .t_mtj1 = 0.87, .mtj_feather = 0.08, .peak_v = 0.48, .fascicle_grooves = 3, .nu = 10, .nv = 18, .color_tone = 0.52, .bio = .{ .pcsa_gain = 0.42, .sex_gain = 0.16, .concave_factor = 0.10, .anime_soften = 0.26 } },
            .{ .name = "m_masseter_superficial", .origin_curve = crv(&mass_orig), .insert_curve = crv(&mass_ins), .mid_curve = crv(&mass_mid), .outward_hint = out_mass, .origin_part = head_bit, .insert_part = head_bit, .wrap_part = head_bit, .clear_part1 = true, .drape_clearance_mm = 0.85, .bone_clearance_mm = 1.4, .thickness_out = 0.0080 * jaw_sleek, .thickness_in = 0.0024, .edge_thick = 0.0012, .t_mtj0 = 0.17, .t_mtj1 = 0.94, .mtj_feather = 0.10, .peak_v = 0.58, .fascicle_grooves = 5, .nu = 12, .nv = 14, .color_tone = 0.56, .epimysium = 0.16, .bio = .{ .pcsa_gain = 0.38, .sex_gain = 0.18, .concave_factor = 0.14, .anime_soften = 0.28 } },
        });

        const sh_orig = offK(anc.sternum_line[0], k, side * 0.0062, -0.0024, -0.0010);
        const sh_ins = offK(hyoid_pos, k, side * 0.0058, 0.0016, 0.0028);
        const diga_orig = offK(chin, k, side * 0.0068, -0.0032, -0.0055);
        const diga_ins = offK(hyoid_pos, k, side * 0.0115, 0.0005, 0.0005);
        const scm_s_orig = offK(anc.sternum_line[0], k, side * 0.0074, -0.0034, 0.0034);
        const scm_s_ins = offK(lerpV(mast, nuch4, 0.14), k, side * 0.0016, 0.0016, -0.0006);
        var scm_wps: [4]Vec3 = undefined;
        for (0..4) |wi| scm_wps[wi] = neckPushOut(sp, anc, lerpV(scm_s_orig, scm_s_ins, @as(f32, @floatFromInt(wi + 1)) / 5.0), 1.0);

        try s_neck_drape.addSculptedList(&.{
            .{ .name = "m_sternohyoid", .origin = sh_orig, .insert = sh_ins, .waypoints = wp(.{lerpV(sh_orig, sh_ins, 0.56).add(v3(side * 0.0005 * k, 0.0, 0.0032 * k + larynx_prom * 0.70))}), .outward_hint = dir3(side * 0.20, 0.04, 0.98), .origin_part = torso_bit, .insert_part = head_bit, .wrap_part = torso_bit, .snap_insert = false, .wrap_bone = false, .no_drape = true, .tendon_r0 = 0.0058, .tendon_r1 = 0.0052, .tendon_flat0 = 0.34, .tendon_flat1 = 0.34, .belly_w = 0.0088 * (0.34 + 0.66 * neck_sleek), .belly_h_out = 0.0028, .belly_h_in = 0.0018, .t_mtj0 = 0.08, .t_mtj1 = 0.91, .mtj_feather = 0.08, .peak_t = 0.52, .n_stations = 16, .n_radial = 12, .color_tone = 0.54, .bio = .{ .pcsa_gain = 0.22, .sex_gain = 0.12, .anime_soften = 0.28 } },
            .{ .name = "m_digastric_anterior", .origin = diga_orig, .insert = diga_ins, .waypoints = wp(.{offK(lerpV(diga_orig, diga_ins, 0.48), k, side * 0.0008, -0.0016, 0.0010)}), .outward_hint = dir3(side * 0.24, -0.88, 0.42), .origin_part = head_bit, .insert_part = head_bit, .wrap_part = head_bit, .clear_part1 = true, .snap_insert = false, .wrap_bone = false, .no_drape = true, .tendon_r0 = 0.0032 * jaw_sleek, .tendon_r1 = 0.0022 * jaw_sleek, .tendon_flat0 = 0.52, .tendon_flat1 = 0.58, .belly_w = 0.0054 * neck_sleek, .belly_h_out = 0.0030 * neck_sleek, .belly_h_in = 0.0018, .t_mtj0 = 0.10, .t_mtj1 = 0.84, .mtj_feather = 0.09, .peak_t = 0.44, .n_stations = 12, .n_radial = 10, .color_tone = 0.60, .bio = .{ .pcsa_gain = 0.24, .sex_gain = 0.12, .anime_soften = 0.28 } },
            .{ .name = "m_scm_sternal", .origin = scm_s_orig, .insert = scm_s_ins, .waypoints = wp(&scm_wps), .outward_hint = dir3(side * 0.68, 0.04, 0.73), .origin_part = torso_bit, .insert_part = head_bit, .drape_clearance_mm = 0.8, .twist_deg = 40.0 * side, .bone_clearance_mm = 1.2 * (1.0 - 0.36 * st), .tendon_r0 = 0.0038 * (1.0 - 0.36 * st), .tendon_r1 = 0.0066 * (1.0 - 0.34 * st), .tendon_flat0 = 0.80, .tendon_flat1 = 0.40, .belly_w = 0.0132 * neck_sleek, .belly_h_out = 0.0062 * neck_sleek * (1.0 - 0.28 * st), .belly_h_in = 0.0034, .t_mtj0 = 0.16, .t_mtj1 = 0.87, .mtj_feather = 0.10, .mtj_v_skew = 0.04, .peak_t = 0.54, .n_stations = 24, .n_radial = 16, .color_tone = 0.64, .epimysium = 0.14, .bio = .{ .pcsa_gain = 0.42, .sex_gain = 0.18, .concave_factor = 0.0, .anime_soften = 0.26 } },
        });
    }

    {
        const y_eye = hm.y_eye;
        const y_nose = hm.y_nose;
        const y_mouth = hm.y_mouth;
        const y_crown = hm.y_crown;
        const y_fore_hi = lerp(y_eye, y_crown, 0.58);
        const y_brow = y_eye + hm.orb_h + 0.0025 * sc;
        const y_occ_top = anc.inion.y + 0.038 * k;

        const gw_f = hm.cr_w * 0.94;
        const gw_m = hm.cr_w * 1.04;
        const gw_b = hm.cr_w * 0.90;
        const z_f = hm.z_face - hm.hd * 0.24;
        const z_b = hm.z_occ_back + hm.hd * 0.14;
        try s_head.addApo(.{
            .name = "a_galea_aponeurotica",
            .origin_curve = crv(.{ hpt(atlas, -gw_f, y_fore_hi - 0.010 * sc, z_f - 0.022 * sc), hpt(atlas, -gw_f * 0.48, y_fore_hi + 0.008 * sc, z_f + 0.004 * sc), hpt(atlas, 0.0, y_fore_hi - 0.005 * sc, z_f + 0.012 * sc), hpt(atlas, gw_f * 0.48, y_fore_hi + 0.008 * sc, z_f + 0.004 * sc), hpt(atlas, gw_f, y_fore_hi - 0.010 * sc, z_f - 0.022 * sc) }),
            .mid_curve = crv(.{ hpt(atlas, -gw_m, y_crown + 0.008 * sc, -0.012 * sc), hpt(atlas, -gw_m * 0.52, y_crown + 0.044 * sc, -0.010 * sc), hpt(atlas, 0.0, y_crown + 0.052 * sc, -0.008 * sc), hpt(atlas, gw_m * 0.52, y_crown + 0.044 * sc, -0.010 * sc), hpt(atlas, gw_m, y_crown + 0.008 * sc, -0.012 * sc) }),
            .insert_curve = crv(.{ hpt(atlas, -gw_b, y_occ_top - 0.006 * sc, z_b + 0.014 * sc), hpt(atlas, -gw_b * 0.48, y_occ_top + 0.005 * sc, z_b - 0.002 * sc), hpt(atlas, 0.0, y_occ_top + 0.008 * sc, z_b - 0.005 * sc), hpt(atlas, gw_b * 0.48, y_occ_top + 0.005 * sc, z_b - 0.002 * sc), hpt(atlas, gw_b, y_occ_top - 0.006 * sc, z_b + 0.014 * sc) }),
            .outward_hint = v3(0.0, 1.0, 0.0),
            .bone_clearance_mm = 1.25 * (0.65 + 0.35 * face_s),
            .thickness = 0.0017 * (0.65 + 0.35 * face_s),
            .nu = 20,
            .nv = 18,
        });

        const out_proc = dir3(0.0, 0.14, 0.99);
        const pw_b = 0.0072 * sc;
        const pw_t = 0.0115 * sc;
        const brow_b = 0.0034 * sp.sex * sc * (1.0 - st);
        const z_lip_up = hm.z_inc_up + 0.0054 * sc * (0.70 + 0.30 * face_s);
        const z_lip_lo = hm.z_inc_lo + 0.0048 * sc * (0.70 + 0.30 * face_s);
        const lip_h_up = @max(hm.h_sub * 0.80, 0.0118 * sc);
        const lip_h_lo = 0.0132 * sc;

        try s_face.addSheetList(&.{
            .{ .name = "m_procerus", .origin_curve = crv(.{ hpt(atlas, -pw_b, y_nose + 0.0110 * sc, hm.z_face + 0.0045 * sc), hpt(atlas, 0.0, y_nose + 0.0105 * sc, hm.z_face + 0.0068 * sc), hpt(atlas, pw_b, y_nose + 0.0110 * sc, hm.z_face + 0.0045 * sc) }), .insert_curve = crv(.{ hpt(atlas, -pw_t, y_brow + 0.0220 * sc, hm.z_face + 0.0020 * sc + brow_b), hpt(atlas, 0.0, y_brow + 0.0255 * sc, hm.z_face + 0.0038 * sc + brow_b), hpt(atlas, pw_t, y_brow + 0.0220 * sc, hm.z_face + 0.0020 * sc + brow_b) }), .mid_bias = out_proc.mul(0.0013 * sc * face_s), .outward_hint = out_proc, .bone_clearance_mm = 1.40 * (0.60 + 0.40 * face_s), .thickness_out = 0.0025 * face_s, .thickness_in = 0.0007, .edge_thick = 0.0006, .t_mtj0 = 0.05, .t_mtj1 = 0.88, .mtj_feather = 0.10, .peak_v = 0.50, .fascicle_grooves = 3, .nu = 8, .nv = 10, .color_tone = 0.66, .epimysium = 0.12 },
            .{ .name = "m_nasalis", .origin_curve = crv(.{ hpt(atlas, 0.0132 * sc, y_nose + 0.0055 * sc, hm.z_face - 0.0045 * sc), hpt(atlas, 0.0145 * sc, y_nose + 0.0002 * sc, hm.z_face - 0.0040 * sc), hpt(atlas, 0.0130 * sc, y_nose - 0.0052 * sc, hm.z_face - 0.0035 * sc) }), .insert_curve = crv(.{ hpt(atlas, -0.0132 * sc, y_nose + 0.0055 * sc, hm.z_face - 0.0045 * sc), hpt(atlas, -0.0145 * sc, y_nose + 0.0002 * sc, hm.z_face - 0.0040 * sc), hpt(atlas, -0.0130 * sc, y_nose - 0.0052 * sc, hm.z_face - 0.0035 * sc) }), .mid_curve = crv(.{ hpt(atlas, 0.0, y_nose + 0.0165 * sc, hm.z_face + 0.0105 * sc), hpt(atlas, 0.0, y_nose + 0.0118 * sc, hm.z_face + 0.0122 * sc), hpt(atlas, 0.0, y_nose + 0.0072 * sc, hm.z_face + 0.0108 * sc) }), .outward_hint = dir3(0.0, 0.18, 0.98), .bone_clearance_mm = 1.20 * (0.60 + 0.40 * face_s), .thickness_out = 0.0021 * face_s, .thickness_in = 0.0006, .edge_thick = 0.0005, .t_mtj0 = 0.06, .t_mtj1 = 0.94, .peak_v = 0.50, .fascicle_grooves = 2, .nu = 6, .nv = 12, .color_tone = 0.56, .epimysium = 0.18 },
            .{ .name = "m_orbicularis_oris_sup", .origin_curve = crv(.{ offK(modiolus[0], sc, 0, 0.0005, 0.0006), offK(modiolus[0], sc, 0, 0.0034, 0.0004), offK(modiolus[0], sc, 0, 0.0064, -0.0002), offK(modiolus[0], sc, -0.0010, 0.0092, -0.0008) }), .insert_curve = crv(.{ offK(modiolus[1], sc, 0, 0.0005, 0.0006), offK(modiolus[1], sc, 0, 0.0034, 0.0004), offK(modiolus[1], sc, 0, 0.0064, -0.0002), offK(modiolus[1], sc, 0.0010, 0.0092, -0.0008) }), .mid_curve = crv(.{ hpt(atlas, 0.0, y_mouth - 0.0003 * sc, z_lip_up + 0.0086 * sc), hpt(atlas, 0.0, y_mouth + lip_h_up * 0.38, z_lip_up + 0.0102 * sc), hpt(atlas, 0.0, y_mouth + lip_h_up * 0.74, z_lip_up + 0.0082 * sc), hpt(atlas, 0.0, y_nose - 0.0028 * sc, z_lip_up + 0.0060 * sc) }), .outward_hint = v3(0.0, 0.0, 1.0), .snap_origin = false, .snap_insert = false, .bone_clearance_mm = 2.5 * (0.65 + 0.35 * face_s), .thickness_out = 0.0042 * face_s, .thickness_in = 0.0014, .edge_thick = 0.0009, .thick_u_curve = &.{ 1.18, 1.16, 0.92, 0.72 }, .t_mtj0 = 0.03, .t_mtj1 = 0.97, .peak_v = 0.50, .fascicle_grooves = 4, .nu = 8, .nv = 18, .color_tone = 0.72, .epimysium = 0.10 },
            .{ .name = "m_orbicularis_oris_inf", .origin_curve = crv(.{ offK(modiolus[0], sc, 0, -0.0006, 0.0004), offK(modiolus[0], sc, 0, -0.0036, 0.0002), offK(modiolus[0], sc, 0, -0.0068, -0.0004), offK(modiolus[0], sc, -0.0010, -0.0094, -0.0010) }), .insert_curve = crv(.{ offK(modiolus[1], sc, 0, -0.0006, 0.0004), offK(modiolus[1], sc, 0, -0.0036, 0.0002), offK(modiolus[1], sc, 0, -0.0068, -0.0004), offK(modiolus[1], sc, 0.0010, -0.0094, -0.0010) }), .mid_curve = crv(.{ hpt(atlas, 0.0, y_mouth - 0.0012 * sc, z_lip_lo + 0.0082 * sc), hpt(atlas, 0.0, y_mouth - lip_h_lo * 0.38, z_lip_lo + 0.0098 * sc), hpt(atlas, 0.0, y_mouth - lip_h_lo * 0.74, z_lip_lo + 0.0074 * sc), hpt(atlas, 0.0, y_mouth - lip_h_lo * 1.08, z_lip_lo + 0.0046 * sc) }), .outward_hint = v3(0.0, 0.0, 1.0), .snap_origin = false, .snap_insert = false, .bone_clearance_mm = 2.4 * (0.65 + 0.35 * face_s), .thickness_out = 0.0040 * face_s, .thickness_in = 0.0014, .edge_thick = 0.0009, .thick_u_curve = &.{ 1.18, 1.18, 0.90, 0.70 }, .t_mtj0 = 0.03, .t_mtj1 = 0.97, .peak_v = 0.50, .fascicle_grooves = 4, .nu = 8, .nv = 18, .color_tone = 0.70, .epimysium = 0.10 },
        });

        for ([2]f32{ 1.0, -1.0 }) |side| {
            const si = ba.sideIdx(side);
            const z0 = anc.zygomatic_arch[si][0];
            const mbody = anc.mandible_body_lat[si];
            const chin = anc.chin_menton;
            const brow_boost = 0.0036 * sp.sex * sc * (1.0 - st);

            const fw = hm.cr_w * 0.90;
            const z_brow_f = hm.z_face + 0.0035 * sc + brow_boost;
            const occ_orig = [4]Vec3{ offK(anc.superior_nuchal_line[si][0], k, side * 0.0008, 0.0020, 0), offK(anc.superior_nuchal_line[si][1], k, 0, 0.0022, 0), offK(anc.superior_nuchal_line[si][2], k, 0, 0.0022, 0), offK(anc.superior_nuchal_line[si][3], k, side * 0.0030, 0.0018, 0) };
            const occ_ins = [4]Vec3{ offK(occ_orig[0], k, 0, 0.040, -0.004), offK(occ_orig[1], k, 0, 0.041, -0.004), offK(occ_orig[2], k, 0, 0.039, -0.003), offK(occ_orig[3], k, 0, 0.035, -0.002) };

            const out_eye = dir3(side * 0.30, 0.02, 0.95);
            const out_eye_sup = dir3(side * 0.24, 0.14, 0.96);
            const ex_c = side * hm.eye_x;
            const rx_in = hm.orb_w * 0.92;
            var oo_med: [4]Vec3 = undefined;
            var oo_lat: [4]Vec3 = undefined;
            var oo_sup_mid: [4]Vec3 = undefined;
            var oo_inf_mid: [4]Vec3 = undefined;
            for (0..4) |iu| {
                const uf = @as(f32, @floatFromInt(iu)) / 3.0;
                const y_end = y_eye - 0.0008 * sc;
                oo_med[iu] = hpt(atlas, ex_c - side * lerp(rx_in * 0.92, rx_in + 0.0092 * sc, uf), y_end, hm.z_face + lerp(0.0022, 0.0038, uf) * sc);
                oo_lat[iu] = hpt(atlas, ex_c + side * lerp(rx_in * 0.98, rx_in + 0.0185 * sc, uf), y_end - 0.0008 * sc, hm.z_face - lerp(0.0155, 0.0225, uf) * sc);
                const chord_s = mb.snapper.snapToCortex(oo_med[iu], head_bit, 0.20, out_eye_sup).add(mb.snapper.snapToCortex(oo_lat[iu], head_bit, 0.20, out_eye_sup)).mul(0.5);
                const sup_apex = mb.snapper.snapToCortex(hpt(atlas, ex_c + side * 0.0018 * sc, y_eye + lerp(hm.orb_h * 0.88, hm.orb_h + 0.0145 * sc, uf), hm.z_face + 0.004 * sc), head_bit, 2.1 * (0.64 + 0.36 * face_s), out_eye_sup);
                const inf_apex = mb.snapper.snapToCortex(hpt(atlas, ex_c + side * 0.0036 * sc, y_eye - lerp(hm.orb_h * 0.88, hm.orb_h + 0.0170 * sc, uf), hm.z_face + 0.002 * sc), head_bit, 2.0 * (0.64 + 0.36 * face_s), out_eye);
                oo_sup_mid[iu] = sup_apex.mul(2.0).sub(chord_s);
                oo_inf_mid[iu] = inf_apex.mul(2.0).sub(chord_s);
            }
            const oo_thick_u = &[_]f32{ 0.82, 1.10, 1.10, 0.82 };
            const y_infra = y_eye - hm.orb_h - 0.0018 * sc;
            const mass_ant_ref = offK(lerpV(chin, mbody, 0.72), sc, side * 0.0068 * jaw_sleek, 0.0110, 0.0015);
            const out_llsan = dir3(side * 0.44, 0.04, 0.90);
            const out_lls = dir3(side * 0.42, -0.02, 0.91);
            const out_zmin = dir3(side * 0.54, 0.0, 0.84);
            const out_zmaj = dir3(side * 0.64, 0.0, 0.77);
            const out_ris = dir3(side * 0.78, -0.04, 0.62);
            const out_dao = dir3(side * 0.50, -0.12, 0.86);

            try s_face.addSheetList(&.{
                .{ .name = "m_frontalis", .origin_curve = crv(.{ hpt(atlas, side * 0.0008 * sc, y_brow - 0.0040 * sc, z_brow_f), hpt(atlas, side * fw * 0.28, y_brow - 0.0008 * sc, z_brow_f - 0.003 * sc), hpt(atlas, side * fw * 0.56, y_brow - 0.0015 * sc, z_brow_f - 0.010 * sc), hpt(atlas, side * fw * 0.80, y_brow - 0.0040 * sc, z_brow_f - 0.018 * sc), hpt(atlas, side * fw, y_brow - 0.0072 * sc, z_brow_f - 0.028 * sc) }), .insert_curve = crv(.{ hpt(atlas, side * 0.0032 * sc, y_fore_hi - 0.0055 * sc, hm.z_face - hm.hd * 0.20), hpt(atlas, side * fw * 0.30, y_fore_hi + 0.0095 * sc, hm.z_face - hm.hd * 0.25), hpt(atlas, side * fw * 0.60, y_fore_hi + 0.0108 * sc, hm.z_face - hm.hd * 0.31), hpt(atlas, side * fw * 0.83, y_fore_hi + 0.0040 * sc, hm.z_face - hm.hd * 0.39), hpt(atlas, side * fw, y_fore_hi - 0.0085 * sc, hm.z_face - hm.hd * 0.48) }), .outward_hint = dir3(side * 0.28, 0.26, 0.92), .bone_clearance_mm = 1.95 * (0.62 + 0.38 * face_s), .thickness_out = 0.0031 * face_s, .thickness_in = 0.0006, .edge_thick = 0.0005, .t_mtj0 = 0.04, .t_mtj1 = 0.82, .mtj_feather = 0.14, .peak_v = 0.46, .fascicle_grooves = 5, .nu = 14, .nv = 12, .color_tone = 0.62, .epimysium = 0.14 },
                .{ .name = "m_occipitalis", .origin_curve = crv(&occ_orig), .insert_curve = crv(&occ_ins), .outward_hint = dir3(side * 0.28, 0.12, -0.95), .bone_clearance_mm = 1.25 * (0.60 + 0.40 * face_s), .thickness_out = 0.0027 * face_s, .thickness_in = 0.0007, .edge_thick = 0.0005, .t_mtj0 = 0.10, .t_mtj1 = 0.80, .mtj_feather = 0.14, .peak_v = 0.48, .fascicle_grooves = 4, .nu = 12, .nv = 10, .color_tone = 0.48, .epimysium = 0.16 },
                .{ .name = "m_orbicularis_oculi_sup", .origin_curve = crv(&oo_med), .insert_curve = crv(&oo_lat), .mid_curve = crv(&oo_sup_mid), .outward_hint = out_eye_sup, .bone_clearance_mm = 2.05 * (0.64 + 0.36 * face_s), .thickness_out = 0.0029 * face_s, .thickness_in = 0.0008, .edge_thick = 0.0006, .thick_u_curve = oo_thick_u, .t_mtj0 = 0.03, .t_mtj1 = 0.97, .peak_v = 0.50, .fascicle_grooves = 6, .nu = 8, .nv = 18, .color_tone = 0.68, .epimysium = 0.13 },
                .{ .name = "m_orbicularis_oculi_inf", .origin_curve = crv(&oo_med), .insert_curve = crv(&oo_lat), .mid_curve = crv(&oo_inf_mid), .outward_hint = out_eye, .bone_clearance_mm = 2.20 * (0.64 + 0.36 * face_s), .thickness_out = 0.0034 * face_s, .thickness_in = 0.0008, .edge_thick = 0.0006, .thick_u_curve = oo_thick_u, .t_mtj0 = 0.03, .t_mtj1 = 0.97, .peak_v = 0.50, .fascicle_grooves = 6, .nu = 8, .nv = 18, .color_tone = 0.66, .epimysium = 0.13 },
                .{ .name = "m_levator_labii_sup_alaeque_nasi", .origin_curve = crv(.{ hpt(atlas, side * 0.0056 * sc, y_eye - 0.0020 * sc, hm.z_face + 0.0028 * sc), hpt(atlas, side * 0.0145 * sc, y_eye - 0.0040 * sc, hm.z_face - 0.0005 * sc) }), .insert_curve = crv(.{ hpt(atlas, side * 0.0072 * sc, y_mouth + 0.0062 * sc, hm.z_inc_up + 0.0042 * sc), hpt(atlas, side * 0.0168 * sc, y_mouth + 0.0058 * sc, hm.z_inc_up + 0.0020 * sc) }), .mid_bias = out_llsan.mul(0.0024 * sc * face_s), .outward_hint = out_llsan, .snap_insert = false, .bone_clearance_mm = 1.75 * (0.60 + 0.40 * face_s), .thickness_out = 0.0028 * face_s, .thickness_in = 0.0008, .edge_thick = 0.0006, .t_mtj0 = 0.05, .t_mtj1 = 0.94, .peak_v = 0.46, .fascicle_grooves = 2, .nu = 6, .nv = 12, .color_tone = 0.74, .epimysium = 0.12 },
            });

            try s_face_drape.addSheetList(&.{
                .{ .name = "m_levator_labii_superioris", .origin_curve = crv(.{ hpt(atlas, side * (hm.eye_x - hm.orb_w * 0.48), y_infra, hm.z_face - 0.001 * sc), hpt(atlas, side * (hm.eye_x + hm.orb_w * 0.04), y_infra - 0.0012 * sc, hm.z_face - 0.004 * sc), hpt(atlas, side * (hm.eye_x + hm.orb_w * 0.56), y_infra - 0.0020 * sc, hm.z_face - 0.010 * sc) }), .insert_curve = crv(.{ hpt(atlas, side * mouth_w * 0.42, y_mouth + 0.0062 * sc, hm.z_inc_up + 0.0032 * sc), hpt(atlas, side * mouth_w * 0.68, y_mouth + 0.0056 * sc, hm.z_inc_up + 0.0008 * sc), hpt(atlas, side * mouth_w * 0.92, y_mouth + 0.0046 * sc, hm.z_inc_up - 0.0032 * sc) }), .mid_bias = out_lls.mul(0.0026 * sc * face_s), .outward_hint = out_lls, .snap_insert = false, .drape_clearance_mm = 0.75, .bone_clearance_mm = 1.60 * (0.60 + 0.40 * face_s), .thickness_out = 0.0027 * face_s, .thickness_in = 0.0008, .edge_thick = 0.0006, .t_mtj0 = 0.05, .t_mtj1 = 0.94, .peak_v = 0.48, .fascicle_grooves = 3, .nu = 8, .nv = 10, .color_tone = 0.56, .epimysium = 0.14 },
                .{ .name = "m_zygomaticus_minor", .origin_curve = crv(.{ offK(z0, sc, -side * 0.0076, 0.0012, 0.0072), offK(z0, sc, -side * 0.0024, -0.0014, 0.0048) }), .insert_curve = crv(.{ offK(modiolus[si], sc, -side * 0.0056, 0.0056, 0.0020), offK(modiolus[si], sc, -side * 0.0012, 0.0038, 0.0010) }), .mid_bias = out_zmin.mul(0.0026 * sc * face_s), .outward_hint = out_zmin, .snap_insert = false, .drape_clearance_mm = 0.80, .bone_clearance_mm = 1.45 * (0.60 + 0.40 * face_s), .thickness_out = 0.0025 * face_s, .thickness_in = 0.0007, .edge_thick = 0.0005, .t_mtj0 = 0.06, .t_mtj1 = 0.92, .peak_v = 0.48, .fascicle_grooves = 2, .nu = 6, .nv = 10, .color_tone = 0.66, .epimysium = 0.12 },
                .{ .name = "m_zygomaticus_major", .origin_curve = crv(.{ offK(z0, sc, -side * 0.0012, -0.0010, 0.0030), offK(z0, sc, side * 0.0044, -0.0046, -0.0012) }), .insert_curve = crv(.{ offK(modiolus[si], sc, 0, 0.0036, 0.0010), offK(modiolus[si], sc, 0, -0.0024, 0.0008) }), .mid_bias = out_zmaj.mul(0.0032 * sc * face_s), .outward_hint = out_zmaj, .snap_insert = false, .drape_clearance_mm = 0.95, .bone_clearance_mm = 1.50 * (0.60 + 0.40 * face_s), .thickness_out = 0.0030 * face_s, .thickness_in = 0.0009, .edge_thick = 0.0006, .t_mtj0 = 0.07, .t_mtj1 = 0.92, .peak_v = 0.48, .fascicle_grooves = 2, .nu = 6, .nv = 12, .color_tone = 0.62, .epimysium = 0.12 },
                .{ .name = "m_risorius", .origin_curve = crv(.{ offK(mass_ant_ref, sc, 0, 0.0036, 0), offK(mass_ant_ref, sc, 0, -0.0036, 0) }), .insert_curve = crv(.{ offK(modiolus[si], sc, 0, 0.0018, 0.0012), offK(modiolus[si], sc, 0, -0.0022, 0.0012) }), .mid_bias = out_ris.mul(0.0024 * sc * face_s), .outward_hint = out_ris, .snap_origin = false, .snap_insert = false, .drape_clearance_mm = 1.05, .bone_clearance_mm = 1.6, .thickness_out = 0.0018 * face_s, .thickness_in = 0.0005, .edge_thick = 0.0004, .t_mtj0 = 0.14, .t_mtj1 = 0.92, .mtj_feather = 0.12, .peak_v = 0.52, .fascicle_grooves = 2, .nu = 4, .nv = 10, .color_tone = 0.74, .epimysium = 0.14 },
                .{ .name = "m_depressor_anguli_oris", .origin_curve = crv(.{ offK(lerpV(chin, mbody, 0.20), sc, 0, -0.0030, 0.0020), offK(lerpV(chin, mbody, 0.35), sc, 0, -0.0026, 0.0016), offK(lerpV(chin, mbody, 0.50), sc, 0, -0.0020, 0.0012), offK(lerpV(chin, mbody, 0.65), sc, 0, -0.0010, 0.0008) }), .insert_curve = crv(.{ offK(modiolus[si], sc, -side * 0.0026, -0.0024, 0.0012), offK(modiolus[si], sc, side * 0.0018, -0.0006, 0.0010) }), .mid_bias = out_dao.mul(0.0022 * sc * face_s), .outward_hint = out_dao, .snap_insert = false, .drape_clearance_mm = 0.85, .bone_clearance_mm = 1.65 * (0.60 + 0.40 * face_s), .thickness_out = 0.0029 * face_s, .thickness_in = 0.0008, .edge_thick = 0.0006, .t_mtj0 = 0.05, .t_mtj1 = 0.95, .peak_v = 0.44, .fascicle_grooves = 3, .nu = 10, .nv = 10, .color_tone = 0.54, .epimysium = 0.12 },
            });

            const mod_c = offK(modiolus[si], sc, -side * 0.0010, 0, 0.0006);
            try s_face.addSculpted(.{ .name = "m_modiolus", .origin = offK(mod_c, sc, 0, 0.0034, 0), .insert = offK(mod_c, sc, 0, -0.0034, 0), .outward_hint = dir3(side * 0.52, 0.0, 0.85), .snap_origin = false, .snap_insert = false, .wrap_bone = false, .tendon_r0 = 0.0020 * face_s, .tendon_r1 = 0.0020 * face_s, .tendon_flat0 = 0.52, .tendon_flat1 = 0.52, .belly_w = 0.0034 * face_s, .belly_h_out = 0.0022 * face_s, .belly_h_in = 0.0012, .t_mtj0 = 0.28, .t_mtj1 = 0.72, .mtj_feather = 0.24, .peak_t = 0.50, .n_stations = 10, .n_radial = 10, .color_tone = 0.62, .epimysium = 0.26 });
        }
    }
}
