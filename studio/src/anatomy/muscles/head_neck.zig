//! L2 Myology Module 1: Head, Craniofacial Expression & Neck Musculature (`head_neck.zig`).
//! Museum-grade 3-Pass Layered Écorché Myology calibrated against multi-view anatomical references
//! and anchored onto the sculpted L1 cranium, mandible, dental arches, hyoid, and cervical spine:
//!
//!   PASS 1 (Deep Bone-Hugging Layer):
//!     - Cervical Core: Longus Colli & Capitis, Semispinalis Cervicis & Capitis, Scalenus Anterior /
//!       Medius / Posterior (tightly tapered to 1st & 2nd ribs, zero lateral flare or exposed vertebrae),
//!       Levator Scapulae, Deep Sternothyroid-Thyrohyoid laryngeal bed, Omohyoid, Mylohyoid submental
//!       floor, and Posterior Digastric + Stylohyoid sealing the retromandibular / submandibular space.
//!     - Deep Mastication & Deep Facial: Broad fan Temporalis (gliding medial to bare zygomatic arch
//!       into coronoid process) + Temporal Fascia rim, Deep Masseter sheet, full Buccinator cheek wall
//!       (tucked deep to Masseter -> converging onto Modiolus), Levator Anguli Oris (canine fossa ->
//!       Modiolus), paired sculpted Mentalis cushions, broad quadrangular Depressor Labii Inferioris,
//!       Corrugator Supercilii, and Nasalis (transverse & alar slips).
//!
//!   PASS 2 (Mid / Superficial Layer — BVH-Draped over Pass 1 `deep_surf`):
//!     - Posterior & Anterior Neck: Bandage-like Splenius Capitis, paired Sternohyoid ribbons,
//!       sculpted Anterior Digastric bellies, iconic 2-Head V-Architecture Sternocleidomastoid
//!       (clavicular strap + corded sternal head framing the lesser supraclavicular fossa).
//!     - Superficial Mastication: Full-coverage oblique Superficial Masseter w/ upper aponeurosis
//!       sheathing the lateral ramus and sculpted gonial angle.
//!     - Epicranius & Upper Face: Seamless cranial-vault Galea Aponeurotica (zero parietal breakthrough),
//!       paired arched Frontalis & Occipitalis bellies, midline Procerus, and concentric-fiber
//!       Orbicularis Oculi (orbital + palpebral upper/lower rings framing bare recessed orbits).
//!     - Perioral Expression System: Levator Labii Superioris Alaeque Nasi (LLSAN), Levator Labii
//!       Superioris (LLS), Zygomaticus Minor, full-width horizontal-fiber Orbicularis Oris upper &
//!       lower arches (spanning Modiolus-to-Modiolus across midline w/ zero dental poke-through),
//!       Zygomaticus Major, Risorius, triangular Depressor Anguli Oris (DAO), and Modiolus hub.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = math.Vec3;
const lerp = ms.lerp;
const lerpV = ms.lerpV;
const d2r: f32 = std.math.pi / 180.0;

/// Point on the investing-fascia ellipse of the neck at height `y` and azimuth `phi` (0 = front midline,
/// 90 deg = lateral). Center tracks the posed cervical bodies (+~0.3 neck_rz forward to the airway column).
fn neckSurfacePoint(sp: spec.CharSpec, anc: *const ba.OsteoAnchors, side: f32, y: f32, phi: f32, inset: f32) Vec3 {
    var vz = anc.vert_body[7].z;
    var i: usize = 0;
    while (i < 7) : (i += 1) {
        const a = anc.vert_body[i]; // C1..C7 descending
        const b = anc.vert_body[i + 1];
        if (y <= a.y and y >= b.y) {
            const t = (a.y - y) / @max(a.y - b.y, 1e-5);
            vz = lerp(a.z, b.z, t);
            break;
        }
        if (i == 0 and y > a.y) {
            vz = a.z;
            break;
        }
    }
    const cz = vz + sp.neck_rz * 0.30;
    const rx = sp.neck_rx * 0.86 * inset;
    const rz = sp.neck_rz * 0.86 * inset;
    return Vec3.init(side * rx * @sin(phi), y, cz + rz * @cos(phi));
}

/// Pushes a straight-chord point radially out (never in) onto the investing-fascia ellipse at its height,
/// so superficial neck straps ride the column surface instead of cutting through the cervical core.
fn neckPushOut(sp: spec.CharSpec, anc: *const ba.OsteoAnchors, p: Vec3, inset: f32) Vec3 {
    const c = neckSurfacePoint(sp, anc, 1.0, p.y, 0.0, 0.0); // center (zero radius)
    const rx = sp.neck_rx * 0.86 * inset;
    const rz = sp.neck_rz * 0.86 * inset;
    const nx = p.x / rx;
    const nz = (p.z - c.z) / rz;
    const rho = @sqrt(nx * nx + nz * nz);
    if (rho >= 1.0 or rho < 1e-4) return p;
    return Vec3.init(p.x / rho, p.y, c.z + (p.z - c.z) / rho);
}

/// Exact craniofacial metric mirror matching L1 `bones/skull.zig` (`SkullDims`) so every facial
/// muscle anchor aligns to millimeter accuracy across Real Male, Real Female, and Anime presets.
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
        const k = sp.height / 1.629;
        const sex = sp.sex;
        const st = sp.stylize_anime;
        const hw = sp.head_w * 0.5;
        const hh = sp.head_h * 0.5;
        const hd = sp.head_d * 0.5;
        const y_chin_raw = sp.y_chin;
        const y_crown = sp.yCrown();
        const y_eye = sp.yEye();
        const y_nose = sp.yNose();
        const y_mouth = sp.yMouth();
        const h_upper = y_crown - y_eye;
        const h_mid = y_eye - y_nose;
        const h_sub = y_nose - y_mouth;
        const sc = std.math.clamp((h_mid + h_sub) / 0.0632, 0.88, 1.15);

        const cr_w = hw * lerp(0.925, 0.855, st);
        const z_face = 0.006 + hd * lerp(0.815, 0.720, st);
        const z_occ_back = 0.006 - hd * lerp(0.922, 0.785, st);

        const eye_x = lerp(sp.eye_x * 0.96, sp.eye_x * 0.94, st);
        const orb_w = lerp((0.0170 + 0.0009 * sex) * sc, 0.0200 * sc, st * 0.60);
        const orb_h = lerp((0.0155 - 0.0012 * sex) * sc, 0.0176 * sc, st * 0.60);
        const zyg_w = hw * lerp(0.805, 0.745, st) + 0.0032 * sex;

        const arch_w_up = (0.0272 + 0.0028 * sex) * sc * (1.0 - 0.12 * st);
        const arch_w_lo = arch_w_up - 0.0018 * sc;
        const z_inc_up = z_face - 0.0064 * sc;
        const z_inc_lo = z_inc_up - 0.0024 * sc;
        const y_chin_b = y_chin_raw + 0.014 * st;
        const chin_z = z_inc_lo - (0.0044 - 0.0024 * sex + 0.0105 * st) * sc;

        return .{
            .k = k,
            .sex = sex,
            .st = st,
            .sc = sc,
            .hw = hw,
            .hh = hh,
            .hd = hd,
            .y_chin = y_chin_b,
            .y_crown = y_crown,
            .y_eye = y_eye,
            .y_nose = y_nose,
            .y_mouth = y_mouth,
            .h_upper = h_upper,
            .h_mid = h_mid,
            .h_sub = h_sub,
            .cr_w = cr_w,
            .z_face = z_face,
            .z_occ_back = z_occ_back,
            .eye_x = eye_x,
            .orb_w = orb_w,
            .orb_h = orb_h,
            .zyg_w = zyg_w,
            .arch_w_up = arch_w_up,
            .arch_w_lo = arch_w_lo,
            .z_inc_up = z_inc_up,
            .z_inc_lo = z_inc_lo,
            .chin_z = chin_z,
        };
    }
};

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

    // Phenotype sculpting scales: lean muscular Real Male, sleek feminine Real Female, delicate Anime.
    const jaw_sleek: f32 = (0.86 + 0.14 * sp.sex) * (1.0 - 0.30 * st);
    const neck_sleek: f32 = (0.88 + 0.12 * sp.sex) * (1.0 - 0.44 * st);
    const face_s: f32 = (0.90 + 0.10 * sp.sex) * (1.0 - 0.38 * st);

    const face_bio: ms.MuscleBioProfile = .{
        .pcsa_gain = 0.18,
        .tendon_mass_gain = 0.03,
        .sex_gain = 0.10,
        .anime_soften = 0.24,
    };

    // Shared anatomical landmarks in world space
    const hyoid_pos = anc.hyoid.add(Vec3.init(0.0, 0.0044 * k, 0.0020 * k));
    const larynx_prom = (0.0014 + 0.0034 * sp.sex) * (1.0 - 0.65 * st) * k;

    // Precompute bilateral Modiolus (fibromuscular hub lateral to oral commissure)
    // Placed slightly anterior & lateral to the canine/premolar alveolar cortex so teeth never poke through!
    var modiolus: [2]Vec3 = undefined;
    const mouth_w = @max(hm.arch_w_up * lerp(0.96, 0.90, st), sp.mouth_half_w * 1.06);
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const mod_raw = atlas.pt(.head, Vec3.init(
            side * mouth_w,
            hm.y_mouth - 0.0005 * sc,
            hm.z_inc_up - 0.0115 * sc,
        ));
        const mod_out = Vec3.init(side * 0.56, 0.0, 0.83).norm();
        modiolus[si] = mb.snapper.snapToCortex(mod_raw, head_bit, 2.2 * (0.65 + 0.35 * face_s), mod_out);
    }

    // =========================================================================
    // PASS 1 (DEEP LAYER): PREVERTEBRAL, POSTERIOR DEEP NECK, SCALENES, LEVATOR,
    //                      SUPRAHYOID FLOOR, DEEP MASTICATION, DEEP FACIAL BED
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const mast = anc.mastoid[si];
        const gon = anc.gonial_angle[si];
        const mbody = anc.mandible_body_lat[si];
        const chin = anc.chin_menton;
        const z1 = anc.zygomatic_arch[si][1];
        const z2 = anc.zygomatic_arch[si][2];
        const z3 = anc.zygomatic_arch[si][3];

        // ---------------------------------------------------------------------
        // 1A. TEMPORALIS (Full Fan Sheet hugging temporal fossa -> gliding MEDIAL
        //     to bare ivory zygomatic arch -> coronoid process) + Temporal Fascia
        // ---------------------------------------------------------------------
        {
            const out_temp = Vec3.init(side * 0.96, 0.20, 0.06).norm();
            const cor = anc.coronoid_mandible[si];
            const cor_ins = [3]Vec3{
                cor.add(Vec3.init(0.0, -0.0022 * k, 0.0048 * k)),
                cor.add(Vec3.init(0.0, 0.0018 * k, 0.0)),
                cor.add(Vec3.init(0.0, -0.0024 * k, -0.0048 * k)),
            };

            // Full temporal fossa rim sweeping high along superior temporal line
            // to meet Temporal Fascia & Galea Aponeurotica cleanly (ref_1 & ref_2).
            // Moderated lift on highly spherical `anime` vaults keeps mid-sheet proud of cortex!
            const temp_lift_s: f32 = 1.0 - 0.60 * st;
            const temp_orig = [5]Vec3{
                anc.temporal_line[si][0].add(Vec3.init(0.0, -0.0015 * sc, 0.0055 * sc * temp_lift_s)),
                anc.temporal_line[si][1].add(Vec3.init(0.0, 0.0095 * sc * temp_lift_s, 0.0032 * sc * temp_lift_s)),
                anc.temporal_line[si][2].add(Vec3.init(0.0, 0.0115 * sc * temp_lift_s, 0.0005 * sc)),
                anc.temporal_line[si][3].add(Vec3.init(0.0, 0.0090 * sc * temp_lift_s, -0.0028 * sc * temp_lift_s)),
                anc.temporal_line[si][4].add(Vec3.init(0.0, 0.0040 * sc * temp_lift_s, -0.0036 * sc * temp_lift_s)),
            };

            // Sample TWO stations along upper belly & bias `temp_mid` slightly proud of cranial cortex
            // so even round `anime` skulls show the full uninterrupted Temporalis fan above the bare zygomatic arch!
            const temp_mid_clr_mm: f32 = 2.4 + 2.8 * st;
            var temp_mid: [5]Vec3 = undefined;
            for (0..5) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 4.0;
                const p_ins_u = ms.evalPolylineCatmull(&cor_ins, uf);
                const p_hi = mb.snapper.snapToCortex(lerpV(temp_orig[i], p_ins_u, 0.36), head_bit, temp_mid_clr_mm, out_temp);
                const p_lo = mb.snapper.snapToCortex(lerpV(temp_orig[i], p_ins_u, 0.50), head_bit, temp_mid_clr_mm * 0.78, out_temp);
                temp_mid[i] = lerpV(p_hi, p_lo, 0.42).add(out_temp.mul((0.0018 + 0.0032 * st) * sc));
            }
            const temp_thick_s: f32 = (0.88 + 0.12 * sp.sex) * (1.0 - 0.14 * st);

            try mb.addMuscleSheet(.{
                .name = "m_temporalis",
                .origin_curve = &temp_orig,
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
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .thickness_out = 0.0078 * temp_thick_s,
                .thickness_in = 0.0018,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.70,
                .mtj_feather = 0.11,
                .peak_v = 0.36,
                .fascicle_grooves = 7,
                .nu = 16,
                .nv = 14,
                .color_tone = 0.46,
                .epimysium = 0.22,
                .shader_pennation = 1.0,
                .bio = .{
                    .pcsa_gain = 0.36,
                    .sex_gain = 0.14,
                    .concave_factor = 0.55,
                    .anime_soften = 0.18,
                },
            });

            // 1B. Temporal Fascia (Broad pearlescent aponeurotic bridge seamlessly meeting Galea Aponeurotica!)
            const out_tf = Vec3.init(side * 0.86, 0.50, 0.04).norm();
            var tf_top: [5]Vec3 = undefined;
            var tf_bot: [5]Vec3 = undefined;
            for (0..5) |i| {
                const p_tl = temp_orig[i];
                const p_md = temp_mid[i];
                const lift_y = (if (i == 0 or i == 4) @as(f32, 0.0115) else @as(f32, 0.0185)) * sc;
                tf_top[i] = mb.snapper.snapToCortex(
                    p_tl.add(Vec3.init(-side * 0.0085 * sc, lift_y, 0.0)),
                    head_bit,
                    0.20,
                    out_tf,
                );
                tf_bot[i] = lerpV(p_tl, p_md, 0.22).add(out_temp.mul(0.0022 * k));
            }
            try mb.addAponeurosisSheet(.{
                .name = "a_temporal_fascia",
                .origin_curve = &tf_top,
                .insert_curve = &tf_bot,
                .outward_hint = out_tf,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .bone_clearance_mm = 1.25 + 0.45 * st,
                .thickness = 0.0014,
                .nu = 14,
                .nv = 6,
            });
        }

        // ---------------------------------------------------------------------
        // 1C. DEEP MASSETER SHEET (Vertical posterior fibers: posterior half of
        //     zygomatic arch -> upper lateral ascending ramus, tucked behind Superficial Masseter!)
        // ---------------------------------------------------------------------
        {
            const out_deep = Vec3.init(side * 0.96, -0.02, 0.24).norm();
            const dm_orig = [3]Vec3{
                lerpV(z1, z2, 0.55).add(Vec3.init(-side * 0.0022 * sc, -0.0046 * sc, 0.0)),
                z2.add(Vec3.init(-side * 0.0024 * sc, -0.0046 * sc, -0.0010 * sc)),
                lerpV(z2, z3, 0.58).add(Vec3.init(-side * 0.0026 * sc, -0.0044 * sc, 0.0)),
            };
            const ramus_hi_ant = lerpV(mbody, z1, 0.44).add(Vec3.init(-side * 0.0018 * sc, 0.0, -0.0040 * sc));
            const ramus_hi_post = lerpV(gon, z3, 0.42).add(Vec3.init(-side * 0.0016 * sc, 0.0015 * sc, 0.0055 * sc));
            const dm_ins = [3]Vec3{
                ramus_hi_ant,
                lerpV(ramus_hi_ant, ramus_hi_post, 0.52).add(Vec3.init(0.0, -0.0035 * sc, 0.0)),
                ramus_hi_post,
            };

            try mb.addMuscleSheet(.{
                .name = "m_masseter_deep",
                .origin_curve = &dm_orig,
                .insert_curve = &dm_ins,
                .mid_bias = out_deep.mul(0.0014 * sc * jaw_sleek),
                .outward_hint = out_deep,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.0,
                .thickness_out = 0.0048 * jaw_sleek,
                .thickness_in = 0.0018,
                .edge_thick = 0.0009,
                .t_mtj0 = 0.14,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.09,
                .peak_v = 0.48,
                .fascicle_grooves = 3,
                .nu = 8,
                .nv = 10,
                .color_tone = 0.36,
                .epimysium = 0.18,
                .bio = .{
                    .pcsa_gain = 0.36,
                    .sex_gain = 0.16,
                    .anime_soften = 0.28,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 1D. DEEP PREVERTEBRAL CORE: LONGUS COLLI & LONGUS CAPITIS
        // ---------------------------------------------------------------------
        {
            const out_longus = Vec3.init(side * 0.48, 0.04, 0.88).norm();
            const lc_orig = [3]Vec3{
                anc.vert_body[7].add(Vec3.init(side * 0.0055 * k, 0.0, 0.0050 * k)),
                lerpV(anc.vert_body[6], anc.transverse[si][6], 0.48).add(Vec3.init(0.0, 0.0, 0.0040 * k)),
                anc.transverse[si][5].add(Vec3.init(-side * 0.0015 * k, 0.0, 0.0025 * k)),
            };
            const lc_ins = [3]Vec3{
                anc.vert_body[0].add(Vec3.init(side * 0.0045 * k, 0.0020 * k, 0.0050 * k)),
                lerpV(anc.vert_body[0], anc.transverse[si][0], 0.50).add(Vec3.init(0.0, 0.0010 * k, 0.0038 * k)),
                anc.transverse[si][1].add(Vec3.init(-side * 0.0015 * k, 0.0, 0.0025 * k)),
            };
            var lc_mid: [3]Vec3 = undefined;
            for (0..3) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 2.0;
                const p_c3 = lerpV(anc.vert_body[3], anc.transverse[si][3], 0.22 + 0.58 * uf);
                lc_mid[i] = p_c3.add(Vec3.init(side * 0.0022 * k, 0.0, (0.0055 - 0.0012 * uf) * k));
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
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.0,
                .thickness_out = 0.0062 * neck_sleek,
                .thickness_in = 0.0034,
                .edge_thick = 0.0015,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.92,
                .mtj_feather = 0.08,
                .peak_v = 0.52,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 14,
                .color_tone = 0.32,
                .bio = .{
                    .pcsa_gain = 0.30,
                    .sex_gain = 0.12,
                    .concave_factor = 0.06,
                    .anime_soften = 0.22,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 1E. POSTERIOR DEEP NECK: SEMISPINALIS CERVICIS & SEMISPINALIS CAPITIS
        //     Full paired posterior columns sealing C1-T2 lamina -> occipital base!
        // ---------------------------------------------------------------------
        {
            const out_scerv = Vec3.init(side * 0.44, 0.06, -0.89).norm();
            const scerv_orig = [4]Vec3{
                anc.transverse[si][3].add(Vec3.init(-side * 0.0015 * k, 0.0, -0.0015 * k)),
                anc.transverse[si][5].add(Vec3.init(-side * 0.0015 * k, 0.0, -0.0015 * k)),
                anc.transverse[si][6].add(Vec3.init(-side * 0.0015 * k, 0.0, -0.0015 * k)),
                anc.transverse[si][8].add(Vec3.init(-side * 0.0015 * k, 0.0, -0.0015 * k)),
            };
            const scerv_ins = [4]Vec3{
                anc.spinous[1].add(Vec3.init(side * 0.0030 * k, 0.0, 0.0010 * k)),
                anc.spinous[2].add(Vec3.init(side * 0.0032 * k, 0.0, 0.0010 * k)),
                anc.spinous[4].add(Vec3.init(side * 0.0034 * k, 0.0, 0.0010 * k)),
                anc.spinous[6].add(Vec3.init(side * 0.0034 * k, 0.0, 0.0010 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "m_semispinalis_cervicis",
                .origin_curve = &scerv_orig,
                .insert_curve = &scerv_ins,
                .mid_bias = Vec3.init(side * 0.0026 * k, 0.0, -0.0026 * k),
                .outward_hint = out_scerv,
                .origin_part = hn_torso,
                .insert_part = hn_torso,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.0,
                .thickness_out = 0.0058 * neck_sleek,
                .thickness_in = 0.0034,
                .edge_thick = 0.0015,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.08,
                .peak_v = 0.50,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 12,
                .color_tone = 0.34,
                .bio = .{
                    .pcsa_gain = 0.36,
                    .sex_gain = 0.14,
                    .concave_factor = 0.08,
                    .anime_soften = 0.24,
                },
            });

            const out_semi = Vec3.init(side * 0.22, 0.08, -0.97).norm();
            const semi_orig = [4]Vec3{
                anc.spinous[6].add(Vec3.init(side * 0.0040 * k, 0.0, -0.0010 * k)),
                anc.transverse[si][6].add(Vec3.init(-side * 0.0035 * k, 0.0, -0.0015 * k)),
                anc.transverse[si][7].add(Vec3.init(-side * 0.0015 * k, 0.0, -0.0015 * k)),
                anc.transverse[si][8].add(Vec3.init(0.0, 0.0, -0.0015 * k)),
            };
            const semi_ins = [4]Vec3{
                anc.superior_nuchal_line[si][0].add(Vec3.init(side * 0.0014 * k, -0.0044 * k, -0.0010 * k)),
                anc.superior_nuchal_line[si][1].add(Vec3.init(side * 0.0004 * k, -0.0046 * k, -0.0010 * k)),
                anc.superior_nuchal_line[si][2].add(Vec3.init(-side * 0.0005 * k, -0.0044 * k, -0.0010 * k)),
                anc.superior_nuchal_line[si][3].add(Vec3.init(-side * 0.0012 * k, -0.0042 * k, -0.0010 * k)),
            };
            var semi_mid: [4]Vec3 = undefined;
            for (0..4) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 3.0;
                const p_c3_lam = lerpV(anc.spinous[3], anc.transverse[si][3], 0.22 + 0.62 * uf);
                semi_mid[i] = p_c3_lam.add(Vec3.init(side * 0.0030 * k, 0.0, -0.0032 * k));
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
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.4,
                .thickness_out = 0.0068 * neck_sleek,
                .thickness_in = 0.0028,
                .edge_thick = 0.0012,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.08,
                .peak_v = 0.54,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 14,
                .color_tone = 0.42,
                .bio = .{
                    .pcsa_gain = 0.44,
                    .sex_gain = 0.18,
                    .concave_factor = 0.10,
                    .anime_soften = 0.24,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 1F. SCALENUS GROUP (Anterior, Medius, Posterior — Compact, Tightly
        //     Shingled Lateral Cervical Column with ZERO lateral splay or rib spikes!)
        // ---------------------------------------------------------------------
        {
            const rib1_ant = anc.rib_ant_mid[si][0];
            const rib1_post = anc.rib_post_angle[si][0];
            const rib_up = Vec3.init(side * 0.20, 0.96, 0.18).norm();

            // Scalenus Anterior (C2-C6 anterior tubercles -> 1st rib scalene tubercle)
            const out_sca = Vec3.init(side * 0.74, 0.18, 0.64).norm();
            const sca_orig = [4]Vec3{
                anc.transverse[si][1].add(Vec3.init(0.0, 0.0, 0.0032 * k)),
                anc.transverse[si][2].add(Vec3.init(0.0, 0.0, 0.0035 * k)),
                anc.transverse[si][4].add(Vec3.init(0.0, 0.0, 0.0035 * k)),
                anc.transverse[si][5].add(Vec3.init(0.0, 0.0, 0.0035 * k)),
            };
            const sca_ins_raw = [4]Vec3{
                lerpV(rib1_ant, rib1_post, 0.18).add(Vec3.init(0.0, 0.0065 * k, 0.0)),
                lerpV(rib1_ant, rib1_post, 0.24).add(Vec3.init(0.0, 0.0065 * k, 0.0)),
                lerpV(rib1_ant, rib1_post, 0.30).add(Vec3.init(0.0, 0.0065 * k, 0.0)),
                lerpV(rib1_ant, rib1_post, 0.36).add(Vec3.init(0.0, 0.0065 * k, 0.0)),
            };
            var sca_ins: [4]Vec3 = undefined;
            var sca_mid: [4]Vec3 = undefined;
            for (0..4) |i| {
                sca_ins[i] = mb.snapper.snapToCortex(sca_ins_raw[i], torso_bit, 0.20, rib_up);
                const chord = lerpV(sca_orig[i], sca_ins[i], 0.50);
                const c5_ref = anc.transverse[si][4].add(Vec3.init(side * 0.0005 * k, 0.0, 0.0038 * k));
                sca_mid[i] = lerpV(chord, c5_ref, 0.24);
            }

            try mb.addMuscleSheet(.{
                .name = "m_scalenus_anterior",
                .origin_curve = &sca_orig,
                .insert_curve = &sca_ins,
                .mid_curve = &sca_mid,
                .outward_hint = out_sca,
                .origin_part = hn_torso,
                .insert_part = torso_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.2,
                .thickness_out = 0.0046 * neck_sleek,
                .thickness_in = 0.0028,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.08,
                .peak_v = 0.48,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 14,
                .color_tone = 0.46,
                .bio = .{
                    .pcsa_gain = 0.34,
                    .sex_gain = 0.16,
                    .concave_factor = 0.08,
                    .anime_soften = 0.26,
                },
            });

            // Scalenus Medius (C1-C7 transverse -> compact medial-mid 1st rib, tightly hugged to cervical column
            // & completely covering C7 transverse process so ZERO white bone nub protrudes laterally!)
            const out_smed = Vec3.init(side * 0.94, 0.20, 0.22).norm();
            const smed_orig = [5]Vec3{
                anc.transverse[si][0].add(Vec3.init(0.0, -0.0010 * k, 0.0008 * k)),
                anc.transverse[si][1].add(Vec3.init(0.0, 0.0, 0.0008 * k)),
                anc.transverse[si][3].add(Vec3.init(0.0, 0.0, 0.0004 * k)),
                anc.transverse[si][5].add(Vec3.init(0.0, 0.0, -0.0002 * k)),
                anc.transverse[si][6].add(Vec3.init(side * 0.0015 * k, 0.0, -0.0008 * k)),
            };
            // Tightly tapered 1st-rib footprint (0.34..0.62) eliminates lateral flaring!
            const smed_ins_raw = [5]Vec3{
                lerpV(rib1_ant, rib1_post, 0.34).add(Vec3.init(0.0, 0.0068 * k, 0.0)),
                lerpV(rib1_ant, rib1_post, 0.41).add(Vec3.init(0.0, 0.0068 * k, 0.0)),
                lerpV(rib1_ant, rib1_post, 0.48).add(Vec3.init(0.0, 0.0068 * k, 0.0)),
                lerpV(rib1_ant, rib1_post, 0.55).add(Vec3.init(0.0, 0.0068 * k, 0.0)),
                lerpV(rib1_ant, rib1_post, 0.62).add(Vec3.init(0.0, 0.0068 * k, 0.0)),
            };
            var smed_ins: [5]Vec3 = undefined;
            var smed_mid: [5]Vec3 = undefined;
            for (0..5) |i| {
                smed_ins[i] = mb.snapper.snapToCortex(smed_ins_raw[i], torso_bit, 0.20, rib_up);
                const chord = lerpV(smed_orig[i], smed_ins[i], 0.50);
                const c_idx: usize = if (i < 2) 4 else if (i < 4) 5 else 6;
                const c5_tuck = anc.transverse[si][c_idx].add(Vec3.init(
                    side * 0.0024 * k * neck_sleek,
                    0.0,
                    0.0002 * k,
                ));
                const hugged = lerpV(chord, c5_tuck, 0.42 + 0.30 * st);
                smed_mid[i] = chord.add(hugged.sub(chord).mul(1.55));
            }

            try mb.addMuscleSheet(.{
                .name = "m_scalenus_medius",
                .origin_curve = &smed_orig,
                .insert_curve = &smed_ins,
                .mid_curve = &smed_mid,
                .outward_hint = out_smed,
                .origin_part = hn_torso,
                .insert_part = torso_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.6 * (1.0 - 0.28 * st),
                .thickness_out = 0.0056 * neck_sleek * (1.0 - 0.24 * st),
                .thickness_in = 0.0034,
                .edge_thick = 0.0013,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.08,
                .peak_v = 0.50,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 16,
                .color_tone = 0.52,
                .bio = .{
                    .pcsa_gain = 0.36,
                    .sex_gain = 0.16,
                    .concave_factor = 0.10,
                    .anime_soften = 0.26,
                },
            });

            // Scalenus Posterior (C4-C7 -> 2nd rib superior border, sealing C7 transverse nub cleanly!)
            const out_scp = Vec3.init(side * 0.88, 0.20, -0.42).norm();
            const scp_orig = [4]Vec3{
                anc.transverse[si][3].add(Vec3.init(0.0, 0.0, -0.0012 * k)),
                anc.transverse[si][4].add(Vec3.init(0.0, 0.0, -0.0014 * k)),
                anc.transverse[si][5].add(Vec3.init(0.0, 0.0, -0.0016 * k)),
                anc.transverse[si][6].add(Vec3.init(side * 0.0018 * k, 0.0, -0.0018 * k)),
            };
            const scp_ins_raw = [4]Vec3{
                lerpV(anc.rib_post_angle[si][1], anc.rib_lat[si][0], 0.14).add(Vec3.init(0.0, 0.0062 * k, 0.0)),
                lerpV(anc.rib_post_angle[si][1], anc.rib_lat[si][0], 0.20).add(Vec3.init(0.0, 0.0062 * k, 0.0)),
                lerpV(anc.rib_post_angle[si][1], anc.rib_lat[si][0], 0.26).add(Vec3.init(0.0, 0.0062 * k, 0.0)),
                lerpV(anc.rib_post_angle[si][1], anc.rib_lat[si][0], 0.32).add(Vec3.init(0.0, 0.0062 * k, 0.0)),
            };
            var scp_ins: [4]Vec3 = undefined;
            var scp_mid: [4]Vec3 = undefined;
            for (0..4) |i| {
                scp_ins[i] = mb.snapper.snapToCortex(scp_ins_raw[i], torso_bit, 0.20, rib_up);
                const chord = lerpV(scp_orig[i], scp_ins[i], 0.50);
                const c6_ref = anc.transverse[si][5 + (i / 2)].add(Vec3.init(side * 0.0024 * k * neck_sleek, 0.0, -0.0020 * k));
                const hugged = lerpV(chord, c6_ref, 0.42 + 0.26 * st);
                scp_mid[i] = chord.add(hugged.sub(chord).mul(1.45));
            }

            try mb.addMuscleSheet(.{
                .name = "m_scalenus_posterior",
                .origin_curve = &scp_orig,
                .insert_curve = &scp_ins,
                .mid_curve = &scp_mid,
                .outward_hint = out_scp,
                .origin_part = hn_torso,
                .insert_part = torso_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.8,
                .thickness_out = 0.0048 * neck_sleek,
                .thickness_in = 0.0032,
                .edge_thick = 0.0012,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.87,
                .mtj_feather = 0.08,
                .peak_v = 0.48,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 14,
                .color_tone = 0.36,
                .epimysium = 0.16,
                .bio = .{
                    .pcsa_gain = 0.34,
                    .sex_gain = 0.16,
                    .anime_soften = 0.26,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 1G. LEVATOR SCAPULAE (Full-bodied 4-Slip Posterolateral Strap:
        //     C1-C4 Transverse -> Superior Angle & Upper Medial Scapular Border)
        // ---------------------------------------------------------------------
        {
            const out_lev = Vec3.init(side * 0.78, 0.14, -0.61).norm();
            const lev_orig = [4]Vec3{
                anc.transverse[si][0].add(Vec3.init(0.0, 0.0010 * k, -0.0015 * k)),
                anc.transverse[si][1].add(Vec3.init(0.0, 0.0, -0.0015 * k)),
                anc.transverse[si][2].add(Vec3.init(0.0, 0.0, -0.0015 * k)),
                anc.transverse[si][3].add(Vec3.init(0.0, -0.0010 * k, -0.0018 * k)),
            };
            const sup_ang = anc.scapula_medial[si][0];
            const sp_root = anc.scapula_medial[si][1];
            const lev_ins = [4]Vec3{
                sup_ang.add(Vec3.init(-side * 0.0014 * k, 0.0012 * k, -0.0012 * k)),
                lerpV(sup_ang, sp_root, 0.25).add(Vec3.init(-side * 0.0010 * k, 0.0, -0.0012 * k)),
                lerpV(sup_ang, sp_root, 0.50).add(Vec3.init(-side * 0.0008 * k, 0.0, -0.0012 * k)),
                lerpV(sup_ang, sp_root, 0.75).add(Vec3.init(-side * 0.0008 * k, 0.0, -0.0012 * k)),
            };
            var lev_mid: [4]Vec3 = undefined;
            for (0..4) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 3.0;
                const chord = lerpV(lev_orig[i], lev_ins[i], 0.50);
                const c5_ref = anc.transverse[si][4 + (i / 2)].add(Vec3.init(
                    side * 0.0022 * k * neck_sleek,
                    -0.0020 * st * k,
                    -0.0042 * k * neck_sleek,
                ));
                const hugged = lerpV(chord, c5_ref, (0.50 + 0.24 * st) * (1.0 - 0.18 * uf));
                lev_mid[i] = chord.add(hugged.sub(chord).mul(1.70));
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
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 2.1 * (1.0 - 0.25 * st),
                .thickness_out = 0.0066 * neck_sleek * (1.0 - 0.20 * st),
                .thickness_in = 0.0036,
                .edge_thick = 0.0014,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.08,
                .peak_v = 0.52,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 16,
                .color_tone = 0.54,
                .bio = .{
                    .pcsa_gain = 0.44,
                    .sex_gain = 0.18,
                    .concave_factor = 0.10,
                    .anime_soften = 0.24,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 1H. ANTERIOR DEEP NECK: STERNOTHYROID/THYROHYOID, OMOHYOID,
        //     MYLOHYOID SUBMENTAL FLOOR, & POSTERIOR DIGASTRIC + STYLOHYOID
        // ---------------------------------------------------------------------
        {
            // Deep Sternothyroid + Thyrohyoid visceral laryngeal bed
            const out_st_th = Vec3.init(side * 0.44, 0.04, 0.90).norm();
            const st_th_orig = [3]Vec3{
                anc.sternum_line[0].add(Vec3.init(side * 0.0024 * k, -0.0032 * k, -0.0020 * k)),
                anc.sternum_line[0].add(Vec3.init(side * 0.0105 * k, -0.0034 * k, -0.0032 * k)),
                lerpV(anc.sternum_line[0], anc.rib_ant_mid[si][0], 0.34).add(Vec3.init(0.0, 0.0020 * k, -0.0028 * k)),
            };
            const st_th_ins = [3]Vec3{
                hyoid_pos.add(Vec3.init(side * 0.0020 * k, 0.0016 * k, 0.0014 * k)),
                hyoid_pos.add(Vec3.init(side * 0.0110 * k, 0.0015 * k, -0.0015 * k)),
                hyoid_pos.add(Vec3.init(side * 0.0190 * k, 0.0020 * k, -0.0072 * k)),
            };
            var st_th_mid: [3]Vec3 = undefined;
            for (0..3) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 2.0;
                const chord = lerpV(st_th_orig[i], st_th_ins[i], 0.58);
                st_th_mid[i] = chord.add(Vec3.init(
                    side * 0.0018 * uf * k,
                    0.0,
                    larynx_prom * (1.0 - 0.68 * uf) + 0.0026 * k,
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
                .wrap_part = torso_bit,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = false,
                .origin_outward_mm = 0.20,
                .thickness_out = 0.0044 * neck_sleek,
                .thickness_in = 0.0048,
                .edge_thick = 0.0014,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.08,
                .peak_v = 0.58,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 14,
                .color_tone = 0.38,
                .bio = .{
                    .pcsa_gain = 0.24,
                    .sex_gain = 0.14,
                    .anime_soften = 0.28,
                },
            });

            // Omohyoid (Slender 2-belly infrahyoid strap diving deep to SCM -> superior scapular notch)
            const out_omo = Vec3.init(side * 0.64, 0.20, 0.74).norm();
            const omo_orig = hyoid_pos.add(Vec3.init(side * 0.0145 * k, -0.0012 * k, -0.0010 * k));
            const omo_ins = lerpV(anc.scapula_medial[si][0], anc.coracoid[si], 0.22)
                .add(Vec3.init(0.0, 0.0020 * k, 0.0));
            const cl_sling = lerpV(anc.clavicle_curve[si][1], anc.clavicle_curve[si][2], 0.42);
            const rib1_mid = lerpV(anc.rib_ant_mid[si][0], anc.rib_post_angle[si][0], 0.34);
            const omo_pulley = Vec3.init(
                cl_sling.x * 0.84,
                @min(cl_sling.y - 0.0012 * k, rib1_mid.y + 0.0038 * k),
                cl_sling.z - 0.0095 * k,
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
                .insert_outward_mm = 0.20,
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
                .pennation = .fusiform,
                .n_stations = 18,
                .n_radial = 10,
                .color_tone = 0.58,
                .bio = .{
                    .pcsa_gain = 0.22,
                    .sex_gain = 0.12,
                    .anime_soften = 0.28,
                },
            });

            // Mylohyoid Submental Floor (Complete muscular diaphragm closing entire inferior mandibular arch -> hyoid!)
            const out_subm = Vec3.init(side * 0.24, -0.90, 0.36).norm();
            const subm_orig = [4]Vec3{
                chin.add(Vec3.init(side * 0.0022 * k, -0.0022 * k, -0.0045 * k)),
                lerpV(chin, mbody, 0.36).add(Vec3.init(-side * 0.0018 * k, -0.0018 * k, -0.0035 * k)),
                lerpV(chin, mbody, 0.72).add(Vec3.init(-side * 0.0032 * k, -0.0016 * k, -0.0028 * k)),
                lerpV(mbody, gon, 0.25).add(Vec3.init(-side * 0.0045 * k, -0.0010 * k, -0.0020 * k)),
            };
            const subm_ins = [4]Vec3{
                hyoid_pos.add(Vec3.init(side * 0.0018 * k, 0.0014 * k, 0.0026 * k)),
                hyoid_pos.add(Vec3.init(side * 0.0070 * k, 0.0014 * k, 0.0010 * k)),
                hyoid_pos.add(Vec3.init(side * 0.0125 * k, 0.0016 * k, -0.0020 * k)),
                hyoid_pos.add(Vec3.init(side * 0.0175 * k, 0.0022 * k, -0.0062 * k)),
            };

            try mb.addMuscleSheet(.{
                .name = "m_mylohyoid",
                .origin_curve = &subm_orig,
                .insert_curve = &subm_ins,
                .mid_bias = Vec3.init(0.0, 0.0018 * k, -0.0015 * k),
                .outward_hint = out_subm,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = false,
                .origin_outward_mm = 0.20,
                .thickness_out = 0.0032 * jaw_sleek,
                .thickness_in = 0.0024,
                .edge_thick = 0.0010,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.08,
                .peak_v = 0.45,
                .fascicle_grooves = 3,
                .nu = 8,
                .nv = 8,
                .color_tone = 0.44,
                .bio = .{
                    .pcsa_gain = 0.22,
                    .sex_gain = 0.12,
                    .anime_soften = 0.26,
                },
            });

            // Posterior Digastric + Stylohyoid (Mastoid notch -> oblique forward-downward to greater horn of hyoid!
            // Seals the submandibular/retromandibular triangle behind gonion cleanly!)
            const out_digp = Vec3.init(side * 0.72, -0.34, 0.60).norm();
            const digp_orig = mast.add(Vec3.init(-side * 0.0035 * k, 0.0010 * k, 0.0015 * k));
            const digp_ins = hyoid_pos.add(Vec3.init(side * 0.0150 * k, 0.0015 * k, -0.0035 * k));
            const digp_wp = [1]Vec3{
                lerpV(digp_orig, digp_ins, 0.48).add(Vec3.init(-side * 0.0020 * k, -0.0025 * k, 0.0020 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "m_digastric_posterior",
                .origin = digp_orig,
                .insert = digp_ins,
                .waypoints = &digp_wp,
                .outward_hint = out_digp,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = false,
                .origin_outward_mm = 0.20,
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
                .pennation = .fusiform,
                .n_stations = 14,
                .n_radial = 10,
                .color_tone = 0.50,
                .bio = .{
                    .pcsa_gain = 0.26,
                    .sex_gain = 0.12,
                    .anime_soften = 0.26,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 1I. DEEP FACIAL LAYER: BUCCINATOR, LEVATOR ANGULI ORIS, MENTALIS,
        //     DEPRESSOR LABII INFERIORIS, CORRUGATOR SUPERCILII, NASALIS
        // ---------------------------------------------------------------------

        // (a) Buccinator — Broad muscular cheek wall (maxillary & mandibular molar ridges tucked
        //     deep beneath anterior Masseter -> seamlessly converging into Modiolus & deep lips!)
        {
            const out_buc = Vec3.init(side * 0.84, 0.02, 0.54).norm();
            const buc_back_x = hm.arch_w_up * 1.15;
            const buc_back_z = hm.z_inc_up - 0.044 * sc;
            const buc_orig = [4]Vec3{
                atlas.pt(.head, Vec3.init(side * buc_back_x, hm.y_mouth + 0.0210 * sc, buc_back_z + 0.004 * sc)),
                atlas.pt(.head, Vec3.init(side * buc_back_x * 1.04, hm.y_mouth + 0.0070 * sc, buc_back_z)),
                atlas.pt(.head, Vec3.init(side * buc_back_x * 1.04, hm.y_mouth - 0.0070 * sc, buc_back_z)),
                atlas.pt(.head, Vec3.init(side * buc_back_x * 1.00, hm.y_mouth - 0.0210 * sc, buc_back_z + 0.004 * sc)),
            };
            const buc_ins = [4]Vec3{
                modiolus[si].add(Vec3.init(-side * 0.0035 * sc, 0.0100 * sc, -0.0010 * sc)),
                modiolus[si].add(Vec3.init(-side * 0.0010 * sc, 0.0032 * sc, -0.0010 * sc)),
                modiolus[si].add(Vec3.init(-side * 0.0010 * sc, -0.0032 * sc, -0.0010 * sc)),
                modiolus[si].add(Vec3.init(-side * 0.0035 * sc, -0.0100 * sc, -0.0012 * sc)),
            };
            var buc_mid: [4]Vec3 = undefined;
            for (0..4) |i| {
                const lower_drop: f32 = if (i == 3) -0.0022 * sc else 0.0;
                buc_mid[i] = lerpV(buc_orig[i], buc_ins[i], 0.50)
                    .add(out_buc.mul(0.0056 * sc * face_s))
                    .add(Vec3.init(0.0, lower_drop, 0.0));
            }
            try mb.addMuscleSheet(.{
                .name = "m_buccinator",
                .origin_curve = &buc_orig,
                .insert_curve = &buc_ins,
                .mid_curve = &buc_mid,
                .outward_hint = out_buc,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .bone_clearance_mm = 1.65 * (0.60 + 0.40 * face_s),
                .thickness_out = 0.0040 * face_s,
                .thickness_in = 0.0018,
                .edge_thick = 0.0009,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.95,
                .peak_v = 0.48,
                .fascicle_grooves = 4,
                .nu = 10,
                .nv = 12,
                .color_tone = 0.34,
                .epimysium = 0.14,
                .bio = face_bio,
            });
        }

        // (b) Levator Anguli Oris (Caninus — deep canine fossa -> Modiolus, fills submalar hollow!)
        {
            const out_lao = Vec3.init(side * 0.44, -0.06, 0.90).norm();
            const lao_orig = [3]Vec3{
                atlas.pt(.head, Vec3.init(side * (hm.eye_x * 0.66), hm.y_nose + 0.0030 * sc, hm.z_face - 0.003 * sc)),
                atlas.pt(.head, Vec3.init(side * (hm.eye_x * 0.94), hm.y_nose + 0.0020 * sc, hm.z_face - 0.007 * sc)),
                atlas.pt(.head, Vec3.init(side * (hm.eye_x * 1.22), hm.y_nose - 0.0005 * sc, hm.z_face - 0.012 * sc)),
            };
            const lao_ins = [3]Vec3{
                modiolus[si].add(Vec3.init(-side * 0.0040 * sc, 0.0042 * sc, -0.0008 * sc)),
                modiolus[si].add(Vec3.init(-side * 0.0010 * sc, 0.0024 * sc, -0.0008 * sc)),
                modiolus[si].add(Vec3.init(side * 0.0015 * sc, 0.0008 * sc, -0.0010 * sc)),
            };
            try mb.addMuscleSheet(.{
                .name = "m_levator_anguli_oris",
                .origin_curve = &lao_orig,
                .insert_curve = &lao_ins,
                .mid_bias = out_lao.mul(0.0022 * sc * face_s),
                .outward_hint = out_lao,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .bone_clearance_mm = 1.25 * (0.60 + 0.40 * face_s),
                .thickness_out = 0.0028 * face_s,
                .thickness_in = 0.0010,
                .edge_thick = 0.0006,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.95,
                .peak_v = 0.50,
                .fascicle_grooves = 2,
                .nu = 6,
                .nv = 8,
                .color_tone = 0.40,
                .epimysium = 0.14,
                .bio = face_bio,
            });
        }

        // (c) Mentalis (Paired sculpted fan cushions sheathing anterior chin symphysis — ref_3 purple pair!)
        {
            const out_ment = Vec3.init(side * 0.16, -0.20, 0.97).norm();
            const ment_w = lerp(0.0124, 0.0156, sp.sex) * sc * (1.0 - 0.14 * st);
            const y_ment_top = hm.y_mouth - 0.0105 * sc;
            const y_ment_bot = hm.y_chin + 0.0022 * sc;
            const ment_orig = [3]Vec3{
                atlas.pt(.head, Vec3.init(side * 0.0009 * sc, y_ment_top, hm.z_inc_lo - 0.0012 * sc)),
                atlas.pt(.head, Vec3.init(side * ment_w * 0.48, y_ment_top - 0.0006 * sc, hm.z_inc_lo - 0.0028 * sc)),
                atlas.pt(.head, Vec3.init(side * ment_w * 0.90, y_ment_top - 0.0018 * sc, hm.z_inc_lo - 0.0055 * sc)),
            };
            const ment_ins = [3]Vec3{
                atlas.pt(.head, Vec3.init(side * 0.0008 * sc, y_ment_bot, hm.chin_z + 0.0044 * sc)),
                atlas.pt(.head, Vec3.init(side * ment_w * 0.58, y_ment_bot + 0.0002 * sc, hm.chin_z + 0.0030 * sc)),
                atlas.pt(.head, Vec3.init(side * ment_w * 1.12, y_ment_bot + 0.0010 * sc, hm.chin_z - 0.0008 * sc)),
            };
            try mb.addMuscleSheet(.{
                .name = "m_mentalis",
                .origin_curve = &ment_orig,
                .insert_curve = &ment_ins,
                .mid_bias = out_ment.mul(0.0032 * sc * face_s),
                .outward_hint = out_ment,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.90 * (0.62 + 0.38 * face_s),
                .thickness_out = 0.0038 * face_s,
                .thickness_in = 0.0012,
                .edge_thick = 0.0008,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.96,
                .peak_v = 0.60,
                .fascicle_grooves = 3,
                .nu = 8,
                .nv = 10,
                .color_tone = 0.68,
                .epimysium = 0.10,
                .bio = face_bio,
            });
        }

        // (d) Depressor Labii Inferioris (Broad quadrangular sheet overlapping Mentalis tubercle cleanly -> lower lip!)
        {
            const out_dli = Vec3.init(side * 0.34, -0.18, 0.92).norm();
            const dli_orig = [4]Vec3{
                atlas.pt(.head, Vec3.init(side * 0.0075 * sc, hm.y_chin + 0.0030 * sc, hm.chin_z + 0.0020 * sc)),
                lerpV(chin, mbody, 0.16).add(Vec3.init(0.0, -0.0032 * sc, 0.0022 * sc)),
                lerpV(chin, mbody, 0.30).add(Vec3.init(0.0, -0.0028 * sc, 0.0016 * sc)),
                lerpV(chin, mbody, 0.45).add(Vec3.init(0.0, -0.0020 * sc, 0.0012 * sc)),
            };
            const y_dli_top = hm.y_mouth - 0.0056 * sc;
            const dli_ins = [4]Vec3{
                atlas.pt(.head, Vec3.init(side * 0.0016 * sc, y_dli_top, hm.z_inc_lo + 0.0030 * sc)),
                atlas.pt(.head, Vec3.init(side * mouth_w * 0.34, y_dli_top, hm.z_inc_lo + 0.0020 * sc)),
                atlas.pt(.head, Vec3.init(side * mouth_w * 0.66, y_dli_top + 0.0005 * sc, hm.z_inc_lo - 0.0018 * sc)),
                modiolus[si].add(Vec3.init(-side * 0.0018 * sc, -0.0046 * sc, -0.0002 * sc)),
            };
            try mb.addMuscleSheet(.{
                .name = "m_depressor_labii_inferioris",
                .origin_curve = &dli_orig,
                .insert_curve = &dli_ins,
                .mid_bias = out_dli.mul(0.0026 * sc * face_s),
                .outward_hint = out_dli,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .bone_clearance_mm = 1.95 * (0.62 + 0.38 * face_s),
                .thickness_out = 0.0031 * face_s,
                .thickness_in = 0.0010,
                .edge_thick = 0.0007,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.96,
                .peak_v = 0.52,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 10,
                .color_tone = 0.58,
                .epimysium = 0.12,
                .bio = face_bio,
            });
        }

        // (e) Corrugator Supercilii (Deep oblique brow-furrow strap along medial superciliary arch!)
        {
            const out_corr = Vec3.init(side * 0.22, 0.16, 0.96).norm();
            const y_brow_in = hm.y_eye + hm.orb_h + 0.0030 * sc;
            const corr_orig = [2]Vec3{
                atlas.pt(.head, Vec3.init(side * 0.0018 * sc, y_brow_in - 0.0025 * sc, hm.z_face + 0.004 * sc)),
                atlas.pt(.head, Vec3.init(side * 0.0025 * sc, y_brow_in + 0.0060 * sc, hm.z_face + 0.003 * sc)),
            };
            const corr_ins = [2]Vec3{
                atlas.pt(.head, Vec3.init(side * (hm.eye_x + hm.orb_w * 0.28), y_brow_in + 0.0028 * sc, hm.z_face - 0.005 * sc)),
                atlas.pt(.head, Vec3.init(side * (hm.eye_x + hm.orb_w * 0.38), y_brow_in + 0.0110 * sc, hm.z_face - 0.006 * sc)),
            };
            try mb.addMuscleSheet(.{
                .name = "m_corrugator_supercilii",
                .origin_curve = &corr_orig,
                .insert_curve = &corr_ins,
                .outward_hint = out_corr,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.30 * (0.60 + 0.40 * face_s),
                .thickness_out = 0.0024 * face_s,
                .thickness_in = 0.0008,
                .edge_thick = 0.0005,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.92,
                .peak_v = 0.44,
                .fascicle_grooves = 2,
                .nu = 6,
                .nv = 8,
                .color_tone = 0.48,
                .epimysium = 0.14,
                .bio = face_bio,
            });
        }
    }

    // Snapshot Pass 1 deep musculature into a fast BVH so superficial neck & facial sheets
    // drape seamlessly over deep bellies with zero interpenetration and zero air gaps!
    var deep_surf = try mb.captureLayerSurface();
    defer deep_surf.deinit();

    // =========================================================================
    // PASS 2 (MID & SUPERFICIAL NECK + SUPERFICIAL MASSETER + CRANIOFACIAL RING)
    // =========================================================================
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

        // ---------------------------------------------------------------------
        // 2A. SPLENIUS CAPITIS (Broad Oblique Posterior Bandage draped cleanly
        //     over Semispinalis Capitis — tightly anchored along spinous midline!)
        // ---------------------------------------------------------------------
        {
            const out_spl = Vec3.init(side * 0.62, 0.12, -0.78).norm();
            const spl_orig = [5]Vec3{
                anc.spinous[3].add(Vec3.init(side * 0.0020 * k, 0.0, -0.0012 * k)), // C4
                anc.spinous[4].add(Vec3.init(side * 0.0022 * k, 0.0, -0.0014 * k)), // C5
                anc.spinous[6].add(Vec3.init(side * 0.0024 * k, 0.0, -0.0015 * k)), // C7
                anc.spinous[7].add(Vec3.init(side * 0.0024 * k, 0.0, -0.0015 * k)), // T1
                anc.spinous[8].add(Vec3.init(side * 0.0024 * k, 0.0, -0.0015 * k)), // T2
            };
            const spl_ins = [5]Vec3{
                anc.superior_nuchal_line[si][1].add(Vec3.init(side * 0.0012 * k, -0.0016 * k, -0.0012 * k)),
                anc.superior_nuchal_line[si][2].add(Vec3.init(0.0, -0.0016 * k, -0.0012 * k)),
                anc.superior_nuchal_line[si][3].add(Vec3.init(0.0, -0.0016 * k, -0.0012 * k)),
                anc.superior_nuchal_line[si][4].add(Vec3.init(0.0, -0.0016 * k, -0.0012 * k)),
                mast.add(Vec3.init(side * 0.0005 * k, 0.0016 * k, -0.0036 * k)),
            };
            var spl_mid: [5]Vec3 = undefined;
            for (0..5) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 4.0;
                const base = lerpV(spl_orig[i], spl_ins[i], 0.50);
                const c_ref = anc.transverse[si][1 + @min(i, 4)];
                const blend_lat = lerpV(base, c_ref, 0.34);
                spl_mid[i] = blend_lat.add(Vec3.init(
                    side * (0.0042 + 0.0018 * uf) * k * neck_sleek,
                    0.0008 * k,
                    -(0.0086 - 0.0022 * uf) * k * neck_sleek,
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
                .drape_surface = &deep_surf,
                .drape_clearance_mm = 1.1,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.6,
                .thickness_out = 0.0056 * neck_sleek,
                .thickness_in = 0.0024,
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
                    .concave_factor = 0.10,
                    .anime_soften = 0.24,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 2B. ANTERIOR SUPERFICIAL NECK: STERNOHYOID & ANTERIOR DIGASTRIC BELLIES
        // ---------------------------------------------------------------------
        {
            const out_sh = Vec3.init(side * 0.20, 0.04, 0.98).norm();
            const sh_orig = anc.sternum_line[0].add(Vec3.init(side * 0.0062 * k, -0.0024 * k, -0.0010 * k));
            const sh_ins = hyoid_pos.add(Vec3.init(side * 0.0058 * k, 0.0016 * k, 0.0028 * k));
            const sh_wp = [1]Vec3{
                lerpV(sh_orig, sh_ins, 0.56).add(Vec3.init(side * 0.0005 * k, 0.0, 0.0032 * k + larynx_prom * 0.70)),
            };

            try mb.addSculptedMuscle(.{
                .name = "m_sternohyoid",
                .origin = sh_orig,
                .insert = sh_ins,
                .waypoints = &sh_wp,
                .outward_hint = out_sh,
                .origin_part = torso_bit,
                .insert_part = head_bit,
                .wrap_part = torso_bit,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = false,
                .origin_outward_mm = 0.20,
                .tendon_r0 = 0.0058,
                .tendon_r1 = 0.0052,
                .tendon_flat0 = 0.34,
                .tendon_flat1 = 0.34,
                .belly_w = 0.0088 * (0.34 + 0.66 * neck_sleek),
                .belly_h_out = 0.0028,
                .belly_h_in = 0.0018,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.91,
                .mtj_feather = 0.08,
                .peak_t = 0.52,
                .pennation = .fusiform,
                .n_stations = 16,
                .n_radial = 12,
                .color_tone = 0.54,
                .bio = .{
                    .pcsa_gain = 0.22,
                    .sex_gain = 0.12,
                    .anime_soften = 0.28,
                },
            });

            // Anterior Digastric Belly (Sculpted paired anterior submental ribbons resting cleanly on Mylohyoid!)
            const out_diga = Vec3.init(side * 0.24, -0.88, 0.42).norm();
            const diga_orig = chin.add(Vec3.init(side * 0.0068 * k, -0.0032 * k, -0.0055 * k));
            const diga_ins = hyoid_pos.add(Vec3.init(side * 0.0115 * k, 0.0005 * k, 0.0005 * k));
            const diga_wp = [1]Vec3{
                lerpV(diga_orig, diga_ins, 0.48).add(Vec3.init(side * 0.0008 * k, -0.0016 * k, 0.0010 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "m_digastric_anterior",
                .origin = diga_orig,
                .insert = diga_ins,
                .waypoints = &diga_wp,
                .outward_hint = out_diga,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = false,
                .wrap_bone = false,
                .origin_outward_mm = 0.20,
                .tendon_r0 = 0.0032 * jaw_sleek,
                .tendon_r1 = 0.0022 * jaw_sleek,
                .tendon_flat0 = 0.52,
                .tendon_flat1 = 0.58,
                .belly_w = 0.0054 * neck_sleek,
                .belly_h_out = 0.0030 * neck_sleek,
                .belly_h_in = 0.0018,
                .t_mtj0 = 0.10,
                .t_mtj1 = 0.84,
                .mtj_feather = 0.09,
                .peak_t = 0.44,
                .pennation = .fusiform,
                .n_stations = 12,
                .n_radial = 10,
                .color_tone = 0.60,
                .bio = .{
                    .pcsa_gain = 0.24,
                    .sex_gain = 0.12,
                    .anime_soften = 0.28,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 2C. STERNOCLEIDOMASTOID (Iconic 2-Head V-Architecture!)
        //     Clavicular strap seated cleanly on medial 1/3 clavicle crest ->
        //     distinct Lesser Supraclavicular Fossa gap -> corded Sternal head!
        // ---------------------------------------------------------------------
        {
            // Belly bow scales with muscle mass, not style: a slender neck still wraps the SCM around its column.
            const scm_in = (0.76 + 0.16 * sp.sex) * (1.0 - 0.25 * st);

            // Clavicular Head (built first so Sternal head overlays its anterior margin cleanly!)
            const out_scm_c = Vec3.init(side * 0.86, 0.24, 0.45).norm();
            const up_post_hint = Vec3.init(0.0, 0.92, -0.39).norm();
            const cl0 = anc.clavicle_curve[si][0];
            const cl1 = anc.clavicle_curve[si][1];
            const cl2 = anc.clavicle_curve[si][2];
            // Offset laterally just enough from sternal head to sculpt the authentic Lesser Supraclavicular Fossa!
            const raw_cl_orig = [3]Vec3{
                lerpV(cl0, cl1, 0.46 - 0.14 * st).add(Vec3.init(0.0, 0.0092 * k, -0.0042 * k)),
                lerpV(cl0, cl1, 0.76 - 0.18 * st).add(Vec3.init(0.0, 0.0092 * k, -0.0048 * k)),
                lerpV(cl1, cl2, 0.06 - 0.04 * st).add(Vec3.init(0.0, 0.0092 * k, -0.0052 * k)),
            };
            var cl_orig: [3]Vec3 = undefined;
            for (0..3) |i| {
                cl_orig[i] = mb.snapper.snapToCortex(raw_cl_orig[i], torso_bit, 0.20, up_post_hint);
            }
            const cl_ins = [3]Vec3{
                mast.add(Vec3.init(side * 0.0008 * k, 0.0022 * k, -0.0022 * k)),
                nuch4.add(Vec3.init(0.0, 0.0006 * k, -0.0012 * k)),
                lerpV(nuch3, nuch4, 0.54),
            };
            var cl_mid: [3]Vec3 = undefined;
            for (0..3) |i| {
                const uf = @as(f32, @floatFromInt(i)) / 2.0;
                const chord_mid = lerpV(cl_orig[i], cl_ins[i], 0.50);
                cl_mid[i] = neckPushOut(sp, anc, chord_mid, 1.0).add(Vec3.init(side * (0.0012 + 0.0006 * uf) * k * scm_in, 0.0, 0.0));
            }

            try mb.addMuscleSheet(.{
                .name = "m_scm_clavicular",
                .origin_curve = &cl_orig,
                .insert_curve = &cl_ins,
                .mid_curve = &cl_mid,
                .outward_hint = out_scm_c,
                .origin_part = torso_bit,
                .insert_part = head_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .drape_surface = &deep_surf,
                .drape_clearance_mm = 1.0,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.4,
                .thickness_out = 0.0046 * neck_sleek,
                .thickness_in = 0.0018,
                .edge_thick = 0.0008,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.87,
                .mtj_feather = 0.08,
                .peak_v = 0.48,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 18,
                .color_tone = 0.52,
                .bio = .{
                    .pcsa_gain = 0.42,
                    .sex_gain = 0.16,
                    .concave_factor = 0.10,
                    .anime_soften = 0.26,
                },
            });

            // Sternal Head (Crisp taut straight-curved strap w/ silver manubrial tendon framing jugular notch -> Mastoid!)
            const out_scm_s = Vec3.init(side * 0.68, 0.04, 0.73).norm();
            const scm_s_orig = anc.sternum_line[0].add(Vec3.init(side * 0.0074 * k, -0.0034 * k, 0.0034 * k));
            const scm_s_ins = lerpV(mast, nuch4, 0.14).add(Vec3.init(side * 0.0016 * k, 0.0016 * k, -0.0006 * k));
            // Sternal head rides the neck column: the chord from manubrium to mastoid already turns from anterior
            // to lateral-posterior (the SCM spiral); push it out onto the investing-fascia ellipse so it never cuts
            // straight through the cervical core.
            var scm_wps: [4]Vec3 = undefined;
            for (0..4) |wi| {
                const t = @as(f32, @floatFromInt(wi + 1)) / 5.0;
                scm_wps[wi] = neckPushOut(sp, anc, lerpV(scm_s_orig, scm_s_ins, t), 1.0);
            }

            try mb.addSculptedMuscle(.{
                .name = "m_scm_sternal",
                .origin = scm_s_orig,
                .insert = scm_s_ins,
                .waypoints = &scm_wps,
                .outward_hint = out_scm_s,
                .origin_part = torso_bit,
                .insert_part = head_bit,
                .wrap_part = hn_torso,
                .part0 = .head_neck,
                .part1 = .torso,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .drape_surface = &deep_surf,
                .drape_clearance_mm = 0.8,
                // Sternal head spirals ~40 deg: anterior face at the manubrium turns lateral at the mastoid.
                .twist_deg = 40.0 * side,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.2 * (1.0 - 0.36 * st),
                .tendon_r0 = 0.0038 * (1.0 - 0.36 * st),
                .tendon_r1 = 0.0066 * (1.0 - 0.34 * st),
                .tendon_flat0 = 0.80,
                .tendon_flat1 = 0.40,
                .belly_w = 0.0132 * neck_sleek,
                .belly_h_out = 0.0062 * neck_sleek * (1.0 - 0.28 * st),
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
                    .anime_soften = 0.26,
                },
            });
        }

        // ---------------------------------------------------------------------
        // 2D. SUPERFICIAL MASSETER (Full-bodied oblique rectangular muscle with
        //     crisp upper aponeurosis sheathing posterior body & full gonial angle!)
        // ---------------------------------------------------------------------
        {
            const out_mass = Vec3.init(side * 0.88, -0.08, 0.46).norm();
            // Inferior border of anterior 2/3 of zygomatic arch -> keeps ivory zygomatic arch sharp & bare!
            const mass_orig = [4]Vec3{
                z0.add(Vec3.init(-side * 0.0020 * sc, -0.0044 * sc, 0.0075 * sc)),
                lerpV(z0, z1, 0.52).add(Vec3.init(-side * 0.0008 * sc, -0.0048 * sc, 0.0022 * sc)),
                lerpV(z1, z2, 0.44).add(Vec3.init(-side * 0.0008 * sc, -0.0046 * sc, 0.0)),
                z2.add(Vec3.init(-side * 0.0010 * sc, -0.0044 * sc, -0.0020 * sc)),
            };
            // Extends cleanly forward to antegonial molar region (`lerp(chin, mbody, 0.62)`) and sweeps
            // solidly across the entire sculpted gonial angle so zero bare jaw strip splits Masseter & DAO!
            const mass_ant_ins = lerpV(chin, mbody, 0.62).add(Vec3.init(side * 0.0010 * sc, 0.0010 * sc, 0.0010 * sc));
            const mass_ins = [4]Vec3{
                mass_ant_ins,
                lerpV(mass_ant_ins, mbody, 0.65).add(Vec3.init(0.0, -0.0016 * sc, 0.0)),
                lerpV(mbody, gon, 0.55).add(Vec3.init(0.0, -0.0026 * sc, -0.0008 * sc)),
                gon.add(Vec3.init(0.0, 0.0016 * sc, -0.0024 * sc)),
            };
            var mass_mid: [4]Vec3 = undefined;
            for (0..4) |i| {
                mass_mid[i] = lerpV(mass_orig[i], mass_ins[i], 0.50).add(out_mass.mul(0.0038 * sc * jaw_sleek));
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
                .drape_surface = &deep_surf,
                .drape_clearance_mm = 0.85,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.4,
                .thickness_out = 0.0080 * jaw_sleek,
                .thickness_in = 0.0024,
                .edge_thick = 0.0012,
                .t_mtj0 = 0.17, // Iconic upper pearlescent aponeurotic sheen!
                .t_mtj1 = 0.94,
                .mtj_feather = 0.10,
                .peak_v = 0.58,
                .fascicle_grooves = 5,
                .nu = 12,
                .nv = 14,
                .color_tone = 0.56,
                .epimysium = 0.16,
                .bio = .{
                    .pcsa_gain = 0.38,
                    .sex_gain = 0.18,
                    .concave_factor = 0.14,
                    .anime_soften = 0.28,
                },
            });
        }
    }

    // =========================================================================
    // PASS 3 (CRANIOFACIAL EPICRANIUS & COMPLETE LAYERED EXPRESSION SYSTEM)
    // =========================================================================
    {
        const y_eye = hm.y_eye;
        const y_nose = hm.y_nose;
        const y_mouth = hm.y_mouth;
        const y_crown = hm.y_crown;
        const y_fore_hi = lerp(y_eye, y_crown, 0.58);
        const y_brow = y_eye + hm.orb_h + 0.0025 * sc;
        const y_occ_top = anc.inion.y + 0.038 * k;

        // ---------------------------------------------------------------------
        // 3A. GALEA APONEUROTICA (Broad Seamless Cranial Vault Skull Cap —
        //     meets Temporal Fascia cleanly laterally, ZERO bone breakthrough!)
        // ---------------------------------------------------------------------
        {
            const gw_f = hm.cr_w * 0.94;
            const gw_m = hm.cr_w * 1.04;
            const gw_b = hm.cr_w * 0.90;
            const z_f = hm.z_face - hm.hd * 0.24;
            const z_b = hm.z_occ_back + hm.hd * 0.14;
            const g_orig = [5]Vec3{
                atlas.pt(.head, Vec3.init(-gw_f, y_fore_hi - 0.010 * sc, z_f - 0.022 * sc)),
                atlas.pt(.head, Vec3.init(-gw_f * 0.48, y_fore_hi + 0.008 * sc, z_f + 0.004 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_fore_hi - 0.005 * sc, z_f + 0.012 * sc)),
                atlas.pt(.head, Vec3.init(gw_f * 0.48, y_fore_hi + 0.008 * sc, z_f + 0.004 * sc)),
                atlas.pt(.head, Vec3.init(gw_f, y_fore_hi - 0.010 * sc, z_f - 0.022 * sc)),
            };
            const g_mid = [5]Vec3{
                atlas.pt(.head, Vec3.init(-gw_m, y_crown + 0.008 * sc, -0.012 * sc)),
                atlas.pt(.head, Vec3.init(-gw_m * 0.52, y_crown + 0.044 * sc, -0.010 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_crown + 0.052 * sc, -0.008 * sc)),
                atlas.pt(.head, Vec3.init(gw_m * 0.52, y_crown + 0.044 * sc, -0.010 * sc)),
                atlas.pt(.head, Vec3.init(gw_m, y_crown + 0.008 * sc, -0.012 * sc)),
            };
            const g_ins = [5]Vec3{
                atlas.pt(.head, Vec3.init(-gw_b, y_occ_top - 0.006 * sc, z_b + 0.014 * sc)),
                atlas.pt(.head, Vec3.init(-gw_b * 0.48, y_occ_top + 0.005 * sc, z_b - 0.002 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_occ_top + 0.008 * sc, z_b - 0.005 * sc)),
                atlas.pt(.head, Vec3.init(gw_b * 0.48, y_occ_top + 0.005 * sc, z_b - 0.002 * sc)),
                atlas.pt(.head, Vec3.init(gw_b, y_occ_top - 0.006 * sc, z_b + 0.014 * sc)),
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
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.25 * (0.65 + 0.35 * face_s),
                .thickness = 0.0017 * (0.65 + 0.35 * face_s),
                .nu = 20,
                .nv = 18,
            });
        }

        // ---------------------------------------------------------------------
        // 3B. PROCERUS & TRANSVERSE NASALIS (Seamless Midline Glabella & Nasal Bridge!)
        // ---------------------------------------------------------------------
        {
            const out_proc = Vec3.init(0.0, 0.14, 0.99).norm();
            const pw_b = 0.0072 * sc;
            const pw_t = 0.0115 * sc;
            const brow_boost = 0.0034 * sp.sex * sc * (1.0 - st);
            const proc_orig = [3]Vec3{
                atlas.pt(.head, Vec3.init(-pw_b, y_nose + 0.0110 * sc, hm.z_face + 0.0045 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_nose + 0.0105 * sc, hm.z_face + 0.0068 * sc)),
                atlas.pt(.head, Vec3.init(pw_b, y_nose + 0.0110 * sc, hm.z_face + 0.0045 * sc)),
            };
            const proc_ins = [3]Vec3{
                atlas.pt(.head, Vec3.init(-pw_t, y_brow + 0.0220 * sc, hm.z_face + 0.0020 * sc + brow_boost)),
                atlas.pt(.head, Vec3.init(0.0, y_brow + 0.0255 * sc, hm.z_face + 0.0038 * sc + brow_boost)),
                atlas.pt(.head, Vec3.init(pw_t, y_brow + 0.0220 * sc, hm.z_face + 0.0020 * sc + brow_boost)),
            };
            try mb.addMuscleSheet(.{
                .name = "m_procerus",
                .origin_curve = &proc_orig,
                .insert_curve = &proc_ins,
                .mid_bias = out_proc.mul(0.0013 * sc * face_s),
                .outward_hint = out_proc,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.40 * (0.60 + 0.40 * face_s),
                .thickness_out = 0.0025 * face_s,
                .thickness_in = 0.0007,
                .edge_thick = 0.0006,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.10,
                .peak_v = 0.50,
                .fascicle_grooves = 3,
                .nu = 8,
                .nv = 10,
                .color_tone = 0.66,
                .epimysium = 0.12,
                .bio = face_bio,
            });

            // Transverse Nasalis spanning cleanly across nasal bridge (left canine fossa -> bridge -> right canine fossa!)
            // Eliminates midline bridge split while leaving the piriform aperture crisp and open below!
            const out_nas = Vec3.init(0.0, 0.18, 0.98).norm();
            const nas_l = [3]Vec3{
                atlas.pt(.head, Vec3.init(0.0132 * sc, y_nose + 0.0055 * sc, hm.z_face - 0.0045 * sc)),
                atlas.pt(.head, Vec3.init(0.0145 * sc, y_nose + 0.0002 * sc, hm.z_face - 0.0040 * sc)),
                atlas.pt(.head, Vec3.init(0.0130 * sc, y_nose - 0.0052 * sc, hm.z_face - 0.0035 * sc)),
            };
            const nas_r = [3]Vec3{
                atlas.pt(.head, Vec3.init(-0.0132 * sc, y_nose + 0.0055 * sc, hm.z_face - 0.0045 * sc)),
                atlas.pt(.head, Vec3.init(-0.0145 * sc, y_nose + 0.0002 * sc, hm.z_face - 0.0040 * sc)),
                atlas.pt(.head, Vec3.init(-0.0130 * sc, y_nose - 0.0052 * sc, hm.z_face - 0.0035 * sc)),
            };
            const nas_mid = [3]Vec3{
                atlas.pt(.head, Vec3.init(0.0, y_nose + 0.0165 * sc, hm.z_face + 0.0105 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_nose + 0.0118 * sc, hm.z_face + 0.0122 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_nose + 0.0072 * sc, hm.z_face + 0.0108 * sc)),
            };
            try mb.addMuscleSheet(.{
                .name = "m_nasalis",
                .origin_curve = &nas_l,
                .insert_curve = &nas_r,
                .mid_curve = &nas_mid,
                .outward_hint = out_nas,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = true,
                .snap_insert = true,
                .wrap_bone = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .bone_clearance_mm = 1.20 * (0.60 + 0.40 * face_s),
                .thickness_out = 0.0021 * face_s,
                .thickness_in = 0.0006,
                .edge_thick = 0.0005,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.94,
                .peak_v = 0.50,
                .fascicle_grooves = 2,
                .nu = 6,
                .nv = 12,
                .color_tone = 0.56,
                .epimysium = 0.18,
                .bio = face_bio,
            });
        }

        // ---------------------------------------------------------------------
        // 3C. ORBICULARIS ORIS — FULL-WIDTH HORIZONTAL-FIBER UPPER & LOWER ARCHES!
        //     Spanning Modiolus (+X) -> Midline -> Modiolus (-X):
        //       * Fibers run horizontally (`v` along mouth width) like true sphincter!
        //       * Gentle Cupid's bow lip fullness & clean oral fissure!
        //       * Generous alveolar bone clearance guarantees ZERO tooth poke-through!
        // ---------------------------------------------------------------------
        {
            const out_lip = Vec3.init(0.0, 0.0, 1.0);
            const z_lip_up = hm.z_inc_up + 0.0054 * sc * (0.70 + 0.30 * face_s);
            const z_lip_lo = hm.z_inc_lo + 0.0048 * sc * (0.70 + 0.30 * face_s);
            const lip_h_up = @max(hm.h_sub * 0.80, 0.0118 * sc);
            const lip_h_lo = 0.0132 * sc;

            const oo_u_orig = [4]Vec3{
                modiolus[0].add(Vec3.init(0.0, 0.0005 * sc, 0.0006 * sc)),
                modiolus[0].add(Vec3.init(0.0, 0.0034 * sc, 0.0004 * sc)),
                modiolus[0].add(Vec3.init(0.0, 0.0064 * sc, -0.0002 * sc)),
                modiolus[0].add(Vec3.init(-0.0010 * sc, 0.0092 * sc, -0.0008 * sc)),
            };
            const oo_u_ins = [4]Vec3{
                modiolus[1].add(Vec3.init(0.0, 0.0005 * sc, 0.0006 * sc)),
                modiolus[1].add(Vec3.init(0.0, 0.0034 * sc, 0.0004 * sc)),
                modiolus[1].add(Vec3.init(0.0, 0.0064 * sc, -0.0002 * sc)),
                modiolus[1].add(Vec3.init(0.0010 * sc, 0.0092 * sc, -0.0008 * sc)),
            };
            // Subtle Cupid's-bow central tubercle dip at vermilion edge (u=0) & natural profile lip pout (u=1)!
            const oo_u_mid = [4]Vec3{
                atlas.pt(.head, Vec3.init(0.0, y_mouth - 0.0003 * sc, z_lip_up + 0.0086 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_mouth + lip_h_up * 0.38, z_lip_up + 0.0102 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_mouth + lip_h_up * 0.74, z_lip_up + 0.0082 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_nose - 0.0028 * sc, z_lip_up + 0.0060 * sc)),
            };
            const thick_lip_u = [4]f32{ 1.18, 1.16, 0.92, 0.72 };

            try mb.addMuscleSheet(.{
                .name = "m_orbicularis_oris_sup",
                .origin_curve = &oo_u_orig,
                .insert_curve = &oo_u_ins,
                .mid_curve = &oo_u_mid,
                .outward_hint = out_lip,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = false,
                .snap_insert = false,
                .wrap_bone = true,
                .bone_clearance_mm = 2.5 * (0.65 + 0.35 * face_s),
                .thickness_out = 0.0042 * face_s,
                .thickness_in = 0.0014,
                .edge_thick = 0.0009,
                .thick_u_curve = &thick_lip_u,
                .t_mtj0 = 0.03,
                .t_mtj1 = 0.97,
                .peak_v = 0.50,
                .fascicle_grooves = 4,
                .nu = 8,
                .nv = 18,
                .color_tone = 0.72,
                .epimysium = 0.10,
                .bio = face_bio,
            });

            const oo_l_orig = [4]Vec3{
                modiolus[0].add(Vec3.init(0.0, -0.0006 * sc, 0.0004 * sc)),
                modiolus[0].add(Vec3.init(0.0, -0.0036 * sc, 0.0002 * sc)),
                modiolus[0].add(Vec3.init(0.0, -0.0068 * sc, -0.0004 * sc)),
                modiolus[0].add(Vec3.init(-0.0010 * sc, -0.0094 * sc, -0.0010 * sc)),
            };
            const oo_l_ins = [4]Vec3{
                modiolus[1].add(Vec3.init(0.0, -0.0006 * sc, 0.0004 * sc)),
                modiolus[1].add(Vec3.init(0.0, -0.0036 * sc, 0.0002 * sc)),
                modiolus[1].add(Vec3.init(0.0, -0.0068 * sc, -0.0004 * sc)),
                modiolus[1].add(Vec3.init(0.0010 * sc, -0.0094 * sc, -0.0010 * sc)),
            };
            const oo_l_mid = [4]Vec3{
                atlas.pt(.head, Vec3.init(0.0, y_mouth - 0.0012 * sc, z_lip_lo + 0.0082 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_mouth - lip_h_lo * 0.38, z_lip_lo + 0.0098 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_mouth - lip_h_lo * 0.74, z_lip_lo + 0.0074 * sc)),
                atlas.pt(.head, Vec3.init(0.0, y_mouth - lip_h_lo * 1.08, z_lip_lo + 0.0046 * sc)),
            };
            const thick_lip_l = [4]f32{ 1.18, 1.18, 0.90, 0.70 };

            try mb.addMuscleSheet(.{
                .name = "m_orbicularis_oris_inf",
                .origin_curve = &oo_l_orig,
                .insert_curve = &oo_l_ins,
                .mid_curve = &oo_l_mid,
                .outward_hint = out_lip,
                .origin_part = head_bit,
                .insert_part = head_bit,
                .wrap_part = head_bit,
                .part0 = .head_neck,
                .snap_origin = false,
                .snap_insert = false,
                .wrap_bone = true,
                .bone_clearance_mm = 2.4 * (0.65 + 0.35 * face_s),
                .thickness_out = 0.0040 * face_s,
                .thickness_in = 0.0014,
                .edge_thick = 0.0009,
                .thick_u_curve = &thick_lip_l,
                .t_mtj0 = 0.03,
                .t_mtj1 = 0.97,
                .peak_v = 0.50,
                .fascicle_grooves = 4,
                .nu = 8,
                .nv = 18,
                .color_tone = 0.70,
                .epimysium = 0.10,
                .bio = face_bio,
            });
        }

        // ---------------------------------------------------------------------
        // 3D. BILATERAL CRANIOFACIAL EXPRESSION MUSCLES
        // ---------------------------------------------------------------------
        for ([2]f32{ 1.0, -1.0 }) |side| {
            const si = ba.sideIdx(side);
            const z0 = anc.zygomatic_arch[si][0];
            const mbody = anc.mandible_body_lat[si];
            const chin = anc.chin_menton;
            const brow_boost = 0.0036 * sp.sex * sc * (1.0 - st);

            // (i) Occipitofrontalis — Frontalis Belly (Arched Dome Forehead meeting Procerus & Orbicularis Oculi!)
            {
                const out_fr = Vec3.init(side * 0.28, 0.26, 0.92).norm();
                const fw = hm.cr_w * 0.90;
                const z_brow_f = hm.z_face + 0.0035 * sc + brow_boost;
                // Lower margin interdigitates directly across supraorbital arch into Orbicularis Oculi & Procerus!
                const fr_orig = [5]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.0008 * sc, y_brow - 0.0040 * sc, z_brow_f)),
                    atlas.pt(.head, Vec3.init(side * fw * 0.28, y_brow - 0.0008 * sc, z_brow_f - 0.003 * sc)),
                    atlas.pt(.head, Vec3.init(side * fw * 0.56, y_brow - 0.0015 * sc, z_brow_f - 0.010 * sc)),
                    atlas.pt(.head, Vec3.init(side * fw * 0.80, y_brow - 0.0040 * sc, z_brow_f - 0.018 * sc)),
                    atlas.pt(.head, Vec3.init(side * fw, y_brow - 0.0072 * sc, z_brow_f - 0.028 * sc)),
                };
                // Double-domed upper margin with authentic upper anterior midline V into Galea!
                const fr_ins = [5]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.0032 * sc, y_fore_hi - 0.0055 * sc, hm.z_face - hm.hd * 0.20)),
                    atlas.pt(.head, Vec3.init(side * fw * 0.30, y_fore_hi + 0.0095 * sc, hm.z_face - hm.hd * 0.25)),
                    atlas.pt(.head, Vec3.init(side * fw * 0.60, y_fore_hi + 0.0108 * sc, hm.z_face - hm.hd * 0.31)),
                    atlas.pt(.head, Vec3.init(side * fw * 0.83, y_fore_hi + 0.0040 * sc, hm.z_face - hm.hd * 0.39)),
                    atlas.pt(.head, Vec3.init(side * fw, y_fore_hi - 0.0085 * sc, hm.z_face - hm.hd * 0.48)),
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
                    .origin_outward_mm = 0.20,
                    .insert_outward_mm = 0.20,
                    .bone_clearance_mm = 1.95 * (0.62 + 0.38 * face_s),
                    .thickness_out = 0.0031 * face_s,
                    .thickness_in = 0.0006,
                    .edge_thick = 0.0005,
                    .t_mtj0 = 0.04,
                    .t_mtj1 = 0.82,
                    .mtj_feather = 0.14,
                    .peak_v = 0.46,
                    .fascicle_grooves = 5,
                    .nu = 14,
                    .nv = 12,
                    .color_tone = 0.62,
                    .epimysium = 0.14,
                    .bio = face_bio,
                });
            }

            // (ii) Occipitofrontalis — Occipitalis Belly (Broad posterior vault ribbon -> Galea)
            {
                const out_oc = Vec3.init(side * 0.28, 0.12, -0.95).norm();
                const occ_orig = [4]Vec3{
                    anc.superior_nuchal_line[si][0].add(Vec3.init(side * 0.0008 * k, 0.0020 * k, 0.0)),
                    anc.superior_nuchal_line[si][1].add(Vec3.init(0.0, 0.0022 * k, 0.0)),
                    anc.superior_nuchal_line[si][2].add(Vec3.init(0.0, 0.0022 * k, 0.0)),
                    anc.superior_nuchal_line[si][3].add(Vec3.init(side * 0.0030 * k, 0.0018 * k, 0.0)),
                };
                const occ_ins = [4]Vec3{
                    occ_orig[0].add(Vec3.init(0.0, 0.040 * k, -0.004 * k)),
                    occ_orig[1].add(Vec3.init(0.0, 0.041 * k, -0.004 * k)),
                    occ_orig[2].add(Vec3.init(0.0, 0.039 * k, -0.003 * k)),
                    occ_orig[3].add(Vec3.init(0.0, 0.035 * k, -0.002 * k)),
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
                    .origin_outward_mm = 0.20,
                    .insert_outward_mm = 0.20,
                    .bone_clearance_mm = 1.25 * (0.60 + 0.40 * face_s),
                    .thickness_out = 0.0027 * face_s,
                    .thickness_in = 0.0007,
                    .edge_thick = 0.0005,
                    .t_mtj0 = 0.10,
                    .t_mtj1 = 0.80,
                    .mtj_feather = 0.14,
                    .peak_v = 0.48,
                    .fascicle_grooves = 4,
                    .nu = 12,
                    .nv = 10,
                    .color_tone = 0.48,
                    .epimysium = 0.16,
                    .bio = face_bio,
                });
            }

            // (iii) ORBICULARIS OCULI — FULL CONCENTRIC-FIBER PERIORBITAL RINGS!
            //       Exact quadratic Bezier midpoint inversion (`y_mid = 2 * y_target - y_end`) blankets
            //       the supraorbital brow ridge & broad malar cheek cleanly with ZERO brow-bone slicing!
            {
                const out_eye = Vec3.init(side * 0.30, 0.02, 0.95).norm();
                const ex_c = side * hm.eye_x;
                const rx_in = hm.orb_w * 0.92;
                const rx_med_out = rx_in + 0.0092 * sc;
                const rx_lat_out = rx_in + 0.0185 * sc;

                var oo_med: [4]Vec3 = undefined;
                var oo_lat: [4]Vec3 = undefined;
                var oo_sup_mid: [4]Vec3 = undefined;
                var oo_inf_mid: [4]Vec3 = undefined;

                const out_eye_sup = Vec3.init(side * 0.24, 0.14, 0.96).norm();
                for (0..4) |iu| {
                    const uf = @as(f32, @floatFromInt(iu)) / 3.0;
                    const y_end = y_eye - 0.0008 * sc;
                    const x_m = ex_c - side * lerp(rx_in * 0.92, rx_med_out, uf);
                    const z_m = hm.z_face + lerp(0.0022, 0.0038, uf) * sc;
                    oo_med[iu] = atlas.pt(.head, Vec3.init(x_m, y_end, z_m));

                    const x_l = ex_c + side * lerp(rx_in * 0.98, rx_lat_out, uf);
                    const z_l = hm.z_face - lerp(0.0155, 0.0225, uf) * sc;
                    oo_lat[iu] = atlas.pt(.head, Vec3.init(x_l, y_end - 0.0008 * sc, z_l));

                    // Snap exact endpoints & true supraorbital/infraorbital cortex apex so B(0.5) hugs
                    // the skull profile to sub-millimeter precision on Male, Female & Anime (ZERO brow visor)!
                    const p0_s = mb.snapper.snapToCortex(oo_med[iu], head_bit, 0.20, out_eye_sup);
                    const p1_s = mb.snapper.snapToCortex(oo_lat[iu], head_bit, 0.20, out_eye_sup);
                    const chord_s = p0_s.add(p1_s).mul(0.5);

                    const y_sup_target = y_eye + lerp(hm.orb_h * 0.88, hm.orb_h + 0.0145 * sc, uf);
                    const y_inf_target = y_eye - lerp(hm.orb_h * 0.88, hm.orb_h + 0.0170 * sc, uf);

                    const sup_probe = atlas.pt(.head, Vec3.init(ex_c + side * 0.0018 * sc, y_sup_target, hm.z_face + 0.004 * sc));
                    const inf_probe = atlas.pt(.head, Vec3.init(ex_c + side * 0.0036 * sc, y_inf_target, hm.z_face + 0.002 * sc));
                    const sup_apex = mb.snapper.snapToCortex(sup_probe, head_bit, 2.1 * (0.64 + 0.36 * face_s), out_eye_sup);
                    const inf_apex = mb.snapper.snapToCortex(inf_probe, head_bit, 2.0 * (0.64 + 0.36 * face_s), out_eye);

                    oo_sup_mid[iu] = sup_apex.mul(2.0).sub(chord_s);
                    oo_inf_mid[iu] = inf_apex.mul(2.0).sub(chord_s);
                }

                const oo_thick_u = [4]f32{ 0.82, 1.10, 1.10, 0.82 };

                try mb.addMuscleSheet(.{
                    .name = "m_orbicularis_oculi_sup",
                    .origin_curve = &oo_med,
                    .insert_curve = &oo_lat,
                    .mid_curve = &oo_sup_mid,
                    .outward_hint = out_eye_sup,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.20,
                    .insert_outward_mm = 0.20,
                    .bone_clearance_mm = 2.05 * (0.64 + 0.36 * face_s),
                    .thickness_out = 0.0029 * face_s,
                    .thickness_in = 0.0008,
                    .edge_thick = 0.0006,
                    .thick_u_curve = &oo_thick_u,
                    .t_mtj0 = 0.03,
                    .t_mtj1 = 0.97,
                    .peak_v = 0.50,
                    .fascicle_grooves = 6,
                    .nu = 8,
                    .nv = 18,
                    .color_tone = 0.68,
                    .epimysium = 0.13,
                    .bio = face_bio,
                });

                try mb.addMuscleSheet(.{
                    .name = "m_orbicularis_oculi_inf",
                    .origin_curve = &oo_med,
                    .insert_curve = &oo_lat,
                    .mid_curve = &oo_inf_mid,
                    .outward_hint = out_eye,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = true,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.20,
                    .insert_outward_mm = 0.20,
                    .bone_clearance_mm = 2.20 * (0.64 + 0.36 * face_s),
                    .thickness_out = 0.0034 * face_s,
                    .thickness_in = 0.0008,
                    .edge_thick = 0.0006,
                    .thick_u_curve = &oo_thick_u,
                    .t_mtj0 = 0.03,
                    .t_mtj1 = 0.97,
                    .peak_v = 0.50,
                    .fascicle_grooves = 6,
                    .nu = 8,
                    .nv = 18,
                    .color_tone = 0.66,
                    .epimysium = 0.13,
                    .bio = face_bio,
                });
            }

            // (iv) Levator Labii Superioris Alaeque Nasi (LLSAN — straight strap hugging lateral nose wall -> upper lip! ref_3 orange strip)
            {
                const out_llsan = Vec3.init(side * 0.44, 0.04, 0.90).norm();
                const llsan_o = [2]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.0056 * sc, y_eye - 0.0020 * sc, hm.z_face + 0.0028 * sc)),
                    atlas.pt(.head, Vec3.init(side * 0.0145 * sc, y_eye - 0.0040 * sc, hm.z_face - 0.0005 * sc)),
                };
                const llsan_i = [2]Vec3{
                    atlas.pt(.head, Vec3.init(side * 0.0072 * sc, y_mouth + 0.0062 * sc, hm.z_inc_up + 0.0042 * sc)),
                    atlas.pt(.head, Vec3.init(side * 0.0168 * sc, y_mouth + 0.0058 * sc, hm.z_inc_up + 0.0020 * sc)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_levator_labii_sup_alaeque_nasi",
                    .origin_curve = &llsan_o,
                    .insert_curve = &llsan_i,
                    .mid_bias = out_llsan.mul(0.0024 * sc * face_s),
                    .outward_hint = out_llsan,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = false,
                    .wrap_bone = true,
                    .origin_outward_mm = 0.20,
                    .bone_clearance_mm = 1.75 * (0.60 + 0.40 * face_s),
                    .thickness_out = 0.0028 * face_s,
                    .thickness_in = 0.0008,
                    .edge_thick = 0.0006,
                    .t_mtj0 = 0.05,
                    .t_mtj1 = 0.94,
                    .peak_v = 0.46,
                    .fascicle_grooves = 2,
                    .nu = 6,
                    .nv = 12,
                    .color_tone = 0.74,
                    .epimysium = 0.12,
                    .bio = face_bio,
                });
            }

            // (v) Levator Labii Superioris (Broad infraorbital trapezoid tucking seamlessly under lower eye ring -> upper lip!)
            {
                const out_lls = Vec3.init(side * 0.42, -0.02, 0.91).norm();
                const y_infra = y_eye - hm.orb_h - 0.0018 * sc;
                const lls_o = [3]Vec3{
                    atlas.pt(.head, Vec3.init(side * (hm.eye_x - hm.orb_w * 0.48), y_infra, hm.z_face - 0.001 * sc)),
                    atlas.pt(.head, Vec3.init(side * (hm.eye_x + hm.orb_w * 0.04), y_infra - 0.0012 * sc, hm.z_face - 0.004 * sc)),
                    atlas.pt(.head, Vec3.init(side * (hm.eye_x + hm.orb_w * 0.56), y_infra - 0.0020 * sc, hm.z_face - 0.010 * sc)),
                };
                const lls_i = [3]Vec3{
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.42, y_mouth + 0.0062 * sc, hm.z_inc_up + 0.0032 * sc)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.68, y_mouth + 0.0056 * sc, hm.z_inc_up + 0.0008 * sc)),
                    atlas.pt(.head, Vec3.init(side * mouth_w * 0.92, y_mouth + 0.0046 * sc, hm.z_inc_up - 0.0032 * sc)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_levator_labii_superioris",
                    .origin_curve = &lls_o,
                    .insert_curve = &lls_i,
                    .mid_bias = out_lls.mul(0.0026 * sc * face_s),
                    .outward_hint = out_lls,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = false,
                    .wrap_bone = true,
                    .drape_surface = &deep_surf,
                    .drape_clearance_mm = 0.75,
                    .origin_outward_mm = 0.20,
                    .bone_clearance_mm = 1.60 * (0.60 + 0.40 * face_s),
                    .thickness_out = 0.0027 * face_s,
                    .thickness_in = 0.0008,
                    .edge_thick = 0.0006,
                    .t_mtj0 = 0.05,
                    .t_mtj1 = 0.94,
                    .peak_v = 0.48,
                    .fascicle_grooves = 3,
                    .nu = 8,
                    .nv = 10,
                    .color_tone = 0.56,
                    .epimysium = 0.14,
                    .bio = face_bio,
                });
            }

            // (vi) Zygomaticus Minor (Malar cheekbone -> lateral upper lip! ref_3 magenta strap)
            {
                const out_zmin = Vec3.init(side * 0.54, 0.0, 0.84).norm();
                const zmin_o = [2]Vec3{
                    z0.add(Vec3.init(-side * 0.0076 * sc, 0.0012 * sc, 0.0072 * sc)),
                    z0.add(Vec3.init(-side * 0.0024 * sc, -0.0014 * sc, 0.0048 * sc)),
                };
                const zmin_i = [2]Vec3{
                    modiolus[si].add(Vec3.init(-side * 0.0056 * sc, 0.0056 * sc, 0.0020 * sc)),
                    modiolus[si].add(Vec3.init(-side * 0.0012 * sc, 0.0038 * sc, 0.0010 * sc)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_zygomaticus_minor",
                    .origin_curve = &zmin_o,
                    .insert_curve = &zmin_i,
                    .mid_bias = out_zmin.mul(0.0026 * sc * face_s),
                    .outward_hint = out_zmin,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = false,
                    .wrap_bone = true,
                    .drape_surface = &deep_surf,
                    .drape_clearance_mm = 0.80,
                    .origin_outward_mm = 0.20,
                    .bone_clearance_mm = 1.45 * (0.60 + 0.40 * face_s),
                    .thickness_out = 0.0025 * face_s,
                    .thickness_in = 0.0007,
                    .edge_thick = 0.0005,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.92,
                    .peak_v = 0.48,
                    .fascicle_grooves = 2,
                    .nu = 6,
                    .nv = 10,
                    .color_tone = 0.66,
                    .epimysium = 0.12,
                    .bio = face_bio,
                });
            }

            // (vii) Zygomaticus Major (Iconic diagonal malar-to-modiolus ribbon draping cleanly over Buccinator! ref_3 cyan strap)
            {
                const out_zmaj = Vec3.init(side * 0.64, 0.0, 0.77).norm();
                const zm_o = [2]Vec3{
                    z0.add(Vec3.init(-side * 0.0012 * sc, -0.0010 * sc, 0.0030 * sc)),
                    z0.add(Vec3.init(side * 0.0044 * sc, -0.0046 * sc, -0.0012 * sc)),
                };
                const zm_i = [2]Vec3{
                    modiolus[si].add(Vec3.init(0.0, 0.0036 * sc, 0.0010 * sc)),
                    modiolus[si].add(Vec3.init(0.0, -0.0024 * sc, 0.0008 * sc)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_zygomaticus_major",
                    .origin_curve = &zm_o,
                    .insert_curve = &zm_i,
                    .mid_bias = out_zmaj.mul(0.0032 * sc * face_s),
                    .outward_hint = out_zmaj,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = false,
                    .wrap_bone = true,
                    .drape_surface = &deep_surf,
                    .drape_clearance_mm = 0.95,
                    .origin_outward_mm = 0.20,
                    .bone_clearance_mm = 1.50 * (0.60 + 0.40 * face_s),
                    .thickness_out = 0.0030 * face_s,
                    .thickness_in = 0.0009,
                    .edge_thick = 0.0006,
                    .t_mtj0 = 0.07,
                    .t_mtj1 = 0.92,
                    .peak_v = 0.48,
                    .fascicle_grooves = 2,
                    .nu = 6,
                    .nv = 12,
                    .color_tone = 0.62,
                    .epimysium = 0.12,
                    .bio = face_bio,
                });
            }

            // (viii) Risorius (Delicate horizontal smile ribbon: anterior masseteric fascia -> Modiolus! ref_2 #16, ref_3 amber)
            {
                const out_ris = Vec3.init(side * 0.78, -0.04, 0.62).norm();
                const mass_ant_ref = lerpV(chin, mbody, 0.72).add(Vec3.init(side * 0.0068 * sc * jaw_sleek, 0.0110 * sc, 0.0015 * sc));
                const ris_o = [2]Vec3{
                    mass_ant_ref.add(Vec3.init(0.0, 0.0036 * sc, 0.0)),
                    mass_ant_ref.add(Vec3.init(0.0, -0.0036 * sc, 0.0)),
                };
                const ris_i = [2]Vec3{
                    modiolus[si].add(Vec3.init(0.0, 0.0018 * sc, 0.0012 * sc)),
                    modiolus[si].add(Vec3.init(0.0, -0.0022 * sc, 0.0012 * sc)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_risorius",
                    .origin_curve = &ris_o,
                    .insert_curve = &ris_i,
                    .mid_bias = out_ris.mul(0.0024 * sc * face_s),
                    .outward_hint = out_ris,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = false,
                    .snap_insert = false,
                    .wrap_bone = true,
                    .drape_surface = &deep_surf,
                    .drape_clearance_mm = 1.05,
                    .bone_clearance_mm = 1.6,
                    .thickness_out = 0.0018 * face_s,
                    .thickness_in = 0.0005,
                    .edge_thick = 0.0004,
                    .t_mtj0 = 0.14,
                    .t_mtj1 = 0.92,
                    .mtj_feather = 0.12,
                    .peak_v = 0.52,
                    .fascicle_grooves = 2,
                    .nu = 4,
                    .nv = 10,
                    .color_tone = 0.74,
                    .epimysium = 0.14,
                    .bio = face_bio,
                });
            }

            // (ix) Depressor Anguli Oris (Broad superficial triangle: mandibular oblique line 0.22..0.64 -> Modiolus,
            //      abutting anterior Masseter & draped cleanly over Depressor Labii Inferioris! ref_2 #17, ref_3 green)
            {
                const out_dao = Vec3.init(side * 0.50, -0.12, 0.86).norm();
                const dao_o = [4]Vec3{
                    lerpV(chin, mbody, 0.20).add(Vec3.init(0.0, -0.0030 * sc, 0.0020 * sc)),
                    lerpV(chin, mbody, 0.35).add(Vec3.init(0.0, -0.0026 * sc, 0.0016 * sc)),
                    lerpV(chin, mbody, 0.50).add(Vec3.init(0.0, -0.0020 * sc, 0.0012 * sc)),
                    lerpV(chin, mbody, 0.65).add(Vec3.init(0.0, -0.0010 * sc, 0.0008 * sc)),
                };
                const dao_i = [2]Vec3{
                    modiolus[si].add(Vec3.init(-side * 0.0026 * sc, -0.0024 * sc, 0.0012 * sc)),
                    modiolus[si].add(Vec3.init(side * 0.0018 * sc, -0.0006 * sc, 0.0010 * sc)),
                };
                try mb.addMuscleSheet(.{
                    .name = "m_depressor_anguli_oris",
                    .origin_curve = &dao_o,
                    .insert_curve = &dao_i,
                    .mid_bias = out_dao.mul(0.0022 * sc * face_s),
                    .outward_hint = out_dao,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = true,
                    .snap_insert = false,
                    .wrap_bone = true,
                    .drape_surface = &deep_surf,
                    .drape_clearance_mm = 0.85,
                    .origin_outward_mm = 0.20,
                    .bone_clearance_mm = 1.65 * (0.60 + 0.40 * face_s),
                    .thickness_out = 0.0029 * face_s,
                    .thickness_in = 0.0008,
                    .edge_thick = 0.0006,
                    .t_mtj0 = 0.05,
                    .t_mtj1 = 0.95,
                    .peak_v = 0.44,
                    .fascicle_grooves = 3,
                    .nu = 10,
                    .nv = 10,
                    .color_tone = 0.54,
                    .epimysium = 0.12,
                    .bio = face_bio,
                });
            }

            // (x) Modiolus Fibromuscular Hub (Compact soft commissural node uniting all perioral slips!)
            {
                const out_mod = Vec3.init(side * 0.52, 0.0, 0.85).norm();
                const mod_c = modiolus[si].add(Vec3.init(-side * 0.0010 * sc, 0.0, 0.0006 * sc));
                const mod_p0 = mod_c.add(Vec3.init(0.0, 0.0034 * sc, 0.0));
                const mod_p1 = mod_c.add(Vec3.init(0.0, -0.0034 * sc, 0.0));
                try mb.addSculptedMuscle(.{
                    .name = "m_modiolus",
                    .origin = mod_p0,
                    .insert = mod_p1,
                    .outward_hint = out_mod,
                    .origin_part = head_bit,
                    .insert_part = head_bit,
                    .wrap_part = head_bit,
                    .part0 = .head_neck,
                    .snap_origin = false,
                    .snap_insert = false,
                    .wrap_bone = false,
                    .tendon_r0 = 0.0020 * face_s,
                    .tendon_r1 = 0.0020 * face_s,
                    .tendon_flat0 = 0.52,
                    .tendon_flat1 = 0.52,
                    .belly_w = 0.0034 * face_s,
                    .belly_h_out = 0.0022 * face_s,
                    .belly_h_in = 0.0012,
                    .t_mtj0 = 0.28,
                    .t_mtj1 = 0.72,
                    .mtj_feather = 0.24,
                    .peak_t = 0.50,
                    .pennation = .fusiform,
                    .n_stations = 10,
                    .n_radial = 10,
                    .color_tone = 0.62,
                    .epimysium = 0.26,
                    .bio = face_bio,
                });
            }
        }
    }
}
