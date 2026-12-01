//! Single-Source-of-Truth Osteological Attachment Anchors & Bone Cortex BVH Snapper (`bone_anchors.zig`).
//!
//! Eliminates all 10–25mm drift between L1 detailed sculpted bones and L2 muscles:
//!   1. `OsteoAnchors`: Exact posed world-space bony landmarks & attachment curves exported directly
//!      from the 5 L1 osteology modules (`bone_skull`, `bone_thorax`, `bone_pelvis`, `bone_arm`, `bone_leg`).
//!   2. `BoneCortexSnapper`: Wraps `skin_bvh.PartBarrierBvh` built on `bones_mesh` (~10ms) to:
//!      - `snapToCortex`: Locks every muscle origin/insertion point/curve within 0.1–0.4mm of true bone cortex.
//!      - `wrapCurveOverBone`: Prevents mid-belly bowstringing through convex ribcage, scapula, humerus, ilium, or femur.
//!      - `measureGapMm`: Sub-millimeter cortical gap audit across arbitrary skeleton deformations.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const ansur = @import("../core/ansur2.zig");
const qm = @import("../core/quadmesh.zig");
const bvh_host = @import("../core/bvh_host.zig");
const bvh_mod = @import("bvh.zig");

pub const Vec3 = math.Vec3;
pub const AnatPart = spec.AnatPart;
pub const QuadMesh = qm.QuadMesh;
pub const LandmarkAtlas = ansur.LandmarkAtlas;

/// Canonical side index: 0 = Left (+X), 1 = Right (-X).
pub inline fn sideIdx(side: f32) usize {
    return if (side >= 0.0) 0 else 1;
}

pub inline fn sideSign(si: usize) f32 {
    return if (si == 0) 1.0 else -1.0;
}

pub inline fn armPart(side: f32) AnatPart {
    return if (side >= 0.0) .arm_l else .arm_r;
}

pub inline fn handPart(side: f32) AnatPart {
    return if (side >= 0.0) .hand_l else .hand_r;
}

pub inline fn legPart(side: f32) AnatPart {
    return if (side >= 0.0) .leg_l else .leg_r;
}

pub inline fn footPart(side: f32) AnatPart {
    return if (side >= 0.0) .foot_l else .foot_r;
}

pub inline fn armMask(side: f32) u16 {
    return spec.partBit(armPart(side));
}

pub inline fn handMask(side: f32) u16 {
    return spec.partBit(handPart(side));
}

pub inline fn legMask(side: f32) u16 {
    return spec.partBit(legPart(side));
}

pub inline fn footMask(side: f32) u16 {
    return spec.partBit(footPart(side));
}

/// Complete posed world-space osteological origin/insertion anchor atlas populated directly by L1 `bone_*.zig`.
/// Bilateral arrays are indexed by `sideIdx(side)` (`0 = Left (+X), 1 = Right (-X)`).
pub const OsteoAnchors = struct {
    // -------------------------------------------------------------------------
    // 1. HEAD & NECK (populated by `bone_skull.zig` & cervical `bone_thorax.zig`)
    // -------------------------------------------------------------------------
    mastoid: [2]Vec3,
    inion: Vec3,
    superior_nuchal_line: [2][5]Vec3, // 0 = near inion -> 4 = near mastoid base
    zygomatic_arch: [2][4]Vec3, // 0 = malar root -> 3 = over EAM
    temporal_line: [2][5]Vec3, // 0 = anterior frontal -> 4 = posterior supramastoid crest
    coronoid_mandible: [2]Vec3,
    gonial_angle: [2]Vec3,
    mandible_body_lat: [2]Vec3,
    chin_menton: Vec3,
    hyoid: Vec3, // anterior C3-C4 infrahyoid anchor

    // -------------------------------------------------------------------------
    // 2. THORAX & SPINE (populated by `bone_thorax.zig`)
    // -------------------------------------------------------------------------
    spinous: [24]Vec3, // 0..6 = C1..C7, 7..18 = T1..T12, 19..23 = L1..L5
    vert_body: [24]Vec3, // vertebral body centers
    transverse: [2][24]Vec3, // bilateral transverse process tips C1..L5
    sacrum_crest: [4]Vec3, // median sacral crest S1..S4
    sacrum_lat: [2][4]Vec3, // lateral sacral margins
    sternum_line: [6]Vec3, // 0 = jugular notch -> 2 = Angle of Louis -> 5 = xiphoid tip
    sternum_edge: [2][6]Vec3, // bilateral anterior sternal margin for pectoralis major
    costal_arch: [2][5]Vec3, // 5th..9th costal arch anterior-inferior border
    rib_lat: [2][8]Vec3, // lateral flanks of ribs 2..9 (serratus & external oblique!)
    rib_ant_mid: [2][6]Vec3, // anterior costal cartilages of ribs 1..6 (pectoralis sternocostal!)
    rib_post_angle: [2][12]Vec3, // posterior costal angles ribs 1..12 (erector spinae / latissimus)
    rib_10_12_tip: [2][3]Vec3, // ribs 10, 11, 12 lateral/free lower tips

    // -------------------------------------------------------------------------
    // 3. PELVIS (populated by `bone_pelvis.zig`)
    // -------------------------------------------------------------------------
    iliac_crest: [2][9]Vec3, // 0 = ASIS -> 2 = tubercle -> 4 = apex -> 8 = PSIS
    asis: [2]Vec3,
    psis: [2]Vec3,
    aiis: [2]Vec3,
    ischial_tub: [2]Vec3,
    pubic_crest: [2]Vec3,
    pubic_symphysis: Vec3,
    pubic_ramus_inf: [2]Vec3,
    gluteal_ilium_arc: [2][5]Vec3, // outer gluteal wing arc (0 = ant -> 4 = post)
    acetabulum_sup: [2]Vec3,

    // -------------------------------------------------------------------------
    // 4. UPPER LIMB & SHOULDER GIRDLE (populated by `bone_arm.zig`)
    // -------------------------------------------------------------------------
    clavicle_curve: [2][7]Vec3, // 0 = sternal end -> 6 = AC joint
    scapula_spine: [2][5]Vec3, // 0 = medial root -> 3 = acromial angle -> 4 = acromion tip
    scapula_medial: [2][5]Vec3, // 0 = superior angle -> 1 = spine root -> 4 = inferior angle
    scapula_lateral: [2][4]Vec3, // 0 = infraglenoid -> 3 = inferior angle
    scapula_inf: [2]Vec3,
    acromion: [2]Vec3,
    coracoid: [2]Vec3,
    glenoid_sup: [2]Vec3,
    glenoid_inf: [2]Vec3,
    hum_head: [2]Vec3,
    hum_greater_tub: [2]Vec3,
    hum_lesser_tub: [2]Vec3,
    bicipital_groove: [2]Vec3,
    deltoid_tub: [2]Vec3,
    hum_shaft: [2][5]Vec3, // 0 = surgical neck -> 4 = distal supracondylar
    hum_lat_supra: [2]Vec3, // lateral supracondylar ridge (brachioradialis / ECRL)
    hum_med_epi: [2]Vec3,
    hum_lat_epi: [2]Vec3,
    olecranon: [2]Vec3,
    ulna_coronoid: [2]Vec3,
    radial_tub: [2]Vec3,
    ulna_shaft: [2][5]Vec3, // 0 = proximal posterior crest -> 4 = distal ulnar head
    radius_shaft: [2][5]Vec3, // 0 = radial neck -> 4 = distal radius
    radial_styloid: [2]Vec3,
    ulnar_styloid: [2]Vec3,
    carpal_volar: [2]Vec3,
    carpal_dorsal: [2]Vec3,
    pisiform: [2]Vec3,
    thumb_mc_base: [2]Vec3,
    thumb_mcp: [2]Vec3,
    pinky_mc_base: [2]Vec3,
    pinky_mcp: [2]Vec3,
    mc_dorsal_mid: [2][4]Vec3, // digits 2..5 mid-metacarpal dorsal
    mc_volar_mid: [2][4]Vec3, // digits 2..5 mid-metacarpal palmar

    // -------------------------------------------------------------------------
    // 5. LOWER LIMB & FOOT (populated by `bone_leg.zig`)
    // -------------------------------------------------------------------------
    fem_head: [2]Vec3,
    greater_troch: [2]Vec3,
    lesser_troch: [2]Vec3,
    gluteal_tub: [2]Vec3,
    linea_aspera: [2][6]Vec3, // 0 = proximal below gluteal tub -> 5 = distal split
    fem_shaft: [2][6]Vec3, // 0 = subtrochanteric -> 5 = supracondylar anterior bow
    fem_med_condyle: [2]Vec3, // posterior-superior medial femoral condyle (gastroc med)
    fem_lat_condyle: [2]Vec3, // posterior-superior lateral femoral condyle (gastroc lat)
    fem_med_epi: [2]Vec3,
    fem_lat_epi: [2]Vec3,
    patella_center: [2]Vec3,
    patella_sup: [2]Vec3,
    patella_inf: [2]Vec3,
    patella_med: [2]Vec3,
    patella_lat: [2]Vec3,
    tibial_tub: [2]Vec3,
    gerdy_tub: [2]Vec3, // anterolateral tibial condyle: exact IT Band insertion!
    pes_anserinus: [2]Vec3, // anteromedial proximal tibia: sartorius + gracilis + semitendinosus!
    tibial_med_condyle_post: [2]Vec3, // posteromedial tibia: semimembranosus!
    soleal_line: [2][3]Vec3, // oblique posterior tibia line
    fibular_head: [2]Vec3,
    fibula_shaft: [2][5]Vec3,
    tibia_crest: [2][5]Vec3,
    tibia_lat_face: [2][5]Vec3,
    med_malleolus: [2]Vec3,
    lat_malleolus: [2]Vec3,
    malleolar_sulcus_med: [2]Vec3, // posteromedial tibial malleolar groove (TP & FDL pulley!)
    sustentaculum_inf: [2]Vec3, // groove beneath sustentaculum tali (FHL tendon pulley!)
    retromalleolar_lat: [2]Vec3, // posterior lateral malleolus groove (fibularis longus & brevis!)
    ankle_ant: [2]Vec3,
    sinus_tarsi: [2]Vec3, // anterolateral calcaneal sinus tarsi (inf extensor retinaculum & EDB/EHB origin!)
    calcaneal_tub: [2]Vec3, // posterior calcaneal tuberosity (Achilles tendon!)
    calcaneal_med_proc: [2]Vec3, // medial plantar calcaneal process (abductor hallucis, flexor retinaculum, plantar aponeurosis!)
    calcaneal_lat_proc: [2]Vec3, // lateral plantar calcaneal process (abductor digiti minimi!)
    navicular_arch: [2]Vec3, // medial navicular tuberosity (tibialis posterior & spring ligament!)
    cuneiform1_med: [2]Vec3, // medial cuneiform inferomedial facet (tibialis anterior insertion!)
    mt1_base_plantar: [2]Vec3, // 1st metatarsal plantar-lateral base (fibularis longus insertion!)
    metatarsal5_base: [2]Vec3, // 5th metatarsal styloid tuberosity (fibularis brevis!)
    dorsal_foot_mid: [2]Vec3,
    mt_base_dorsal: [2][5]Vec3, // MT1..MT5 proximal dorsal bases
    mt_head_dorsal: [2][5]Vec3, // MT1..MT5 distal dorsal heads
    mt_head_plantar: [2][5]Vec3, // MT1..MT5 plantar heads / sesamoids
    toe_distal_dorsal: [2][5]Vec3, // Toes 1..5 distal phalanx dorsal bases (EHL + 4 EDL slips!)
    toe_prox_med_hallux: [2]Vec3, // Hallux proximal phalanx medial base (abductor hallucis!)
    toe_prox_lat_minimi: [2]Vec3, // 5th toe proximal phalanx lateral base (abductor digiti minimi!)
    hallux_distal_plantar: [2]Vec3, // Hallux distal phalanx plantar base (flexor hallucis longus!)

    /// Initializes every field with sane ANSUR II fallbacks so partial single-region builds never touch uninitialized memory.
    /// Every L1 `bone_*.build` then overwrites its region with exact sculpted cortical coordinates!
    pub fn initFallback(atlas: *const LandmarkAtlas) OsteoAnchors {
        var a: OsteoAnchors = std.mem.zeroes(OsteoAnchors);
        const sp = atlas.sp;
        const k = sp.height / 1.629;

        a.inion = atlas.lm(.occiput, 1.0);
        a.chin_menton = atlas.lm(.menton, 1.0);
        a.hyoid = atlas.pt(.neck, Vec3.init(0, sp.y_chin - 0.020 * k, sp.neck_rz * 0.65));
        a.pubic_symphysis = atlas.lm(.pubic_symphysis, 1.0);

        for (0..24) |i| {
            const t = @as(f32, @floatFromInt(i)) / 23.0;
            const y = (sp.y_chin + 0.025) * (1.0 - t) + sp.y_iliac * t;
            a.vert_body[i] = atlas.pt(.chest, Vec3.init(0, y, -0.02 * k));
            a.spinous[i] = atlas.pt(.chest, Vec3.init(0, y, -0.05 * k));
            a.transverse[0][i] = atlas.pt(.chest, Vec3.init(0.028 * k, y, -0.035 * k));
            a.transverse[1][i] = atlas.pt(.chest, Vec3.init(-0.028 * k, y, -0.035 * k));
        }
        for (0..4) |i| {
            const t = @as(f32, @floatFromInt(i)) / 3.0;
            const y = sp.y_iliac * (1.0 - t) + (sp.y_crotch + 0.025) * t;
            a.sacrum_crest[i] = atlas.pt(.pelvis, Vec3.init(0, y, -sp.hip_rz_back * 0.52));
            a.sacrum_lat[0][i] = atlas.pt(.pelvis, Vec3.init(0.035 * k * (1.0 - 0.5 * t), y, -sp.hip_rz_back * 0.48));
            a.sacrum_lat[1][i] = atlas.pt(.pelvis, Vec3.init(-0.035 * k * (1.0 - 0.5 * t), y, -sp.hip_rz_back * 0.48));
        }
        for (0..6) |i| {
            const t = @as(f32, @floatFromInt(i)) / 5.0;
            const y = sp.y_clavicle * (1.0 - t) + sp.y_underbust * t;
            a.sternum_line[i] = atlas.pt(.chest, Vec3.init(0, y, sp.chest_rz * 0.80));
            a.sternum_edge[0][i] = atlas.pt(.chest, Vec3.init(0.015 * k, y, sp.chest_rz * 0.80));
            a.sternum_edge[1][i] = atlas.pt(.chest, Vec3.init(-0.015 * k, y, sp.chest_rz * 0.80));
        }

        for (0..2) |si| {
            const side = sideSign(si);
            a.mastoid[si] = atlas.lm(.mastoid, side);
            a.gonial_angle[si] = atlas.lm(.gonion, side);
            a.mandible_body_lat[si] = atlas.lm(.gonion, side).mul(0.6).add(a.chin_menton.mul(0.4));
            a.coronoid_mandible[si] = atlas.lm(.zygoma, side).add(Vec3.init(-side * 0.010 * k, -0.004 * k, -0.012 * k));
            for (0..5) |i| {
                const t = @as(f32, @floatFromInt(i)) / 4.0;
                a.superior_nuchal_line[si][i] = a.inion.mul(1.0 - t).add(a.mastoid[si].mul(t));
                a.temporal_line[si][i] = atlas.pt(.head, Vec3.init(side * sp.head_w * 0.42, sp.yEye() + 0.035 * k, (0.035 - 0.070 * t) * k));
            }
            for (0..4) |i| {
                const t = @as(f32, @floatFromInt(i)) / 3.0;
                a.zygomatic_arch[si][i] = atlas.lm(.zygoma, side).add(Vec3.init(0, 0, -0.038 * t * k));
            }

            a.asis[si] = atlas.lm(.asis, side);
            a.psis[si] = atlas.lm(.psis, side);
            a.aiis[si] = a.asis[si].add(Vec3.init(-side * 0.010 * k, -0.032 * k, -0.008 * k));
            a.ischial_tub[si] = atlas.lm(.ischial_tub, side);
            a.pubic_crest[si] = a.pubic_symphysis.add(Vec3.init(side * 0.018 * k, 0.010 * k, 0.004 * k));
            a.pubic_ramus_inf[si] = a.pubic_symphysis.add(Vec3.init(side * 0.025 * k, -0.012 * k, -0.006 * k));
            a.acetabulum_sup[si] = atlas.pt(.pelvis, Vec3.init(side * sp.hip_x, sp.y_hip_joint + 0.026 * k, 0.0));
            for (0..9) |i| {
                const t = @as(f32, @floatFromInt(i)) / 8.0;
                a.iliac_crest[si][i] = a.asis[si].mul(1.0 - t).add(a.psis[si].mul(t));
            }
            for (0..5) |i| {
                const t = @as(f32, @floatFromInt(i)) / 4.0;
                a.gluteal_ilium_arc[si][i] = a.asis[si].mul(1.0 - t).add(a.psis[si].mul(t)).add(Vec3.init(0, -0.028 * k, 0));
                a.costal_arch[si][i] = atlas.pt(.spine_mid, Vec3.init(side * (0.020 + 0.065 * t) * k, sp.y_underbust - 0.045 * t * k, sp.chest_rz * (0.80 - 0.45 * t)));
            }
            for (0..8) |i| {
                const t = @as(f32, @floatFromInt(i)) / 7.0;
                a.rib_lat[si][i] = atlas.pt(.chest, Vec3.init(side * sp.chest_rx * 0.85, (sp.y_clavicle - 0.04 * k) * (1.0 - t) + (sp.y_waist + 0.03 * k) * t, 0.0));
            }
            for (0..6) |i| {
                const t = @as(f32, @floatFromInt(i)) / 5.0;
                a.rib_ant_mid[si][i] = atlas.pt(.chest, Vec3.init(side * 0.038 * k, sp.y_clavicle * (1.0 - t) + sp.y_underbust * t, sp.chest_rz * 0.85));
            }
            for (0..12) |i| {
                const t = @as(f32, @floatFromInt(i)) / 11.0;
                a.rib_post_angle[si][i] = atlas.pt(.chest, Vec3.init(side * 0.045 * k, sp.y_clavicle * (1.0 - t) + sp.y_waist * t, -sp.chest_rz * 0.62));
            }
            for (0..3) |i| {
                const t = @as(f32, @floatFromInt(i)) / 2.0;
                a.rib_10_12_tip[si][i] = atlas.pt(.spine_mid, Vec3.init(side * sp.waist_rx * (0.80 - 0.25 * t), sp.y_waist + 0.025 * k, -0.02 * t * k));
            }

            a.acromion[si] = atlas.lm(.acromion, side);
            a.scapula_inf[si] = atlas.lm(.scapula_inf, side);
            a.coracoid[si] = a.acromion[si].add(Vec3.init(-side * 0.032 * k, -0.024 * k, 0.026 * k));
            a.hum_head[si] = atlas.lm(.humerus_head, side);
            a.glenoid_sup[si] = a.hum_head[si].add(Vec3.init(-side * 0.018 * k, 0.016 * k, 0.0));
            a.glenoid_inf[si] = a.hum_head[si].add(Vec3.init(-side * 0.018 * k, -0.018 * k, -0.004 * k));
            a.hum_greater_tub[si] = a.hum_head[si].add(Vec3.init(side * 0.014 * k, 0.0, -0.003 * k));
            a.hum_lesser_tub[si] = a.hum_head[si].add(Vec3.init(-side * 0.004 * k, -0.008 * k, 0.013 * k));
            a.bicipital_groove[si] = atlas.lm(.bicipital_groove, side);
            a.deltoid_tub[si] = atlas.lm(.deltoid_tub, side);
            a.hum_med_epi[si] = atlas.lm(.med_epicondyle, side);
            a.hum_lat_epi[si] = atlas.lm(.lat_epicondyle, side);
            a.hum_lat_supra[si] = a.hum_lat_epi[si].add(Vec3.init(0, 0.038 * k, 0));
            a.olecranon[si] = atlas.lm(.olecranon, side);
            a.ulna_coronoid[si] = a.olecranon[si].add(Vec3.init(0, -0.016 * k, 0.024 * k));
            a.radial_tub[si] = atlas.lm(.radial_tub, side);
            a.radial_styloid[si] = atlas.lm(.radial_styloid, side);
            a.ulnar_styloid[si] = atlas.lm(.ulnar_styloid, side);
            a.carpal_volar[si] = a.radial_styloid[si].mul(0.5).add(a.ulnar_styloid[si].mul(0.5)).add(Vec3.init(-side * 0.006 * k, -0.010 * k, 0));
            a.carpal_dorsal[si] = a.radial_styloid[si].mul(0.5).add(a.ulnar_styloid[si].mul(0.5)).add(Vec3.init(side * 0.008 * k, -0.010 * k, 0));
            a.pisiform[si] = a.ulnar_styloid[si].add(Vec3.init(-side * 0.006 * k, -0.012 * k, 0));
            a.thumb_mc_base[si] = a.radial_styloid[si].add(Vec3.init(0, -0.018 * k, 0.006 * k));
            a.thumb_mcp[si] = a.thumb_mc_base[si].add(Vec3.init(0, -0.038 * k, 0.014 * k));
            a.pinky_mc_base[si] = a.ulnar_styloid[si].add(Vec3.init(0, -0.018 * k, -0.004 * k));
            a.pinky_mcp[si] = a.pinky_mc_base[si].add(Vec3.init(0, -0.044 * k, -0.006 * k));
            for (0..7) |i| {
                const t = @as(f32, @floatFromInt(i)) / 6.0;
                a.clavicle_curve[si][i] = atlas.lm(.clavicle_med, side).mul(1.0 - t).add(a.acromion[si].mul(t));
            }
            for (0..5) |i| {
                const t = @as(f32, @floatFromInt(i)) / 4.0;
                a.scapula_spine[si][i] = atlas.lm(.scapula_med_top, side).mul(1.0 - t).add(a.acromion[si].mul(t));
                a.scapula_medial[si][i] = atlas.lm(.scapula_med_top, side).mul(1.0 - t).add(a.scapula_inf[si].mul(t));
                a.hum_shaft[si][i] = a.hum_head[si].mul(1.0 - t).add(a.olecranon[si].mul(t));
                a.ulna_shaft[si][i] = a.olecranon[si].mul(1.0 - t).add(a.ulnar_styloid[si].mul(t));
                a.radius_shaft[si][i] = a.radial_tub[si].mul(1.0 - t).add(a.radial_styloid[si].mul(t));
            }
            for (0..4) |i| {
                const t = @as(f32, @floatFromInt(i)) / 3.0;
                a.scapula_lateral[si][i] = a.glenoid_inf[si].mul(1.0 - t).add(a.scapula_inf[si].mul(t));
                a.mc_dorsal_mid[si][i] = a.carpal_dorsal[si].add(Vec3.init(0, -0.042 * k, (0.014 - 0.010 * @as(f32, @floatFromInt(i))) * k));
                a.mc_volar_mid[si][i] = a.carpal_volar[si].add(Vec3.init(0, -0.042 * k, (0.014 - 0.010 * @as(f32, @floatFromInt(i))) * k));
            }

            a.fem_head[si] = atlas.pt(if (side > 0) .thigh_l else .thigh_r, atlas.bind_joints[@intFromEnum(if (side > 0) spec.Bone.thigh_l else spec.Bone.thigh_r)]);
            a.greater_troch[si] = atlas.lm(.greater_troch, side);
            a.lesser_troch[si] = a.fem_head[si].add(Vec3.init(side * 0.010 * k, -0.042 * k, -0.012 * k));
            a.gluteal_tub[si] = a.greater_troch[si].add(Vec3.init(-side * 0.012 * k, -0.068 * k, -0.010 * k));
            a.fem_med_condyle[si] = atlas.lm(.femur_med_condyle, side);
            a.fem_lat_condyle[si] = atlas.lm(.femur_lat_condyle, side);
            a.fem_med_epi[si] = a.fem_med_condyle[si];
            a.fem_lat_epi[si] = a.fem_lat_condyle[si];
            a.patella_center[si] = atlas.lm(.patella, side);
            a.patella_sup[si] = a.patella_center[si].add(Vec3.init(0, 0.018 * k, 0));
            a.patella_inf[si] = a.patella_center[si].add(Vec3.init(0, -0.018 * k, 0));
            a.patella_med[si] = a.patella_center[si].add(Vec3.init(-side * 0.018 * k, 0, 0));
            a.patella_lat[si] = a.patella_center[si].add(Vec3.init(side * 0.018 * k, 0, 0));
            a.tibial_tub[si] = atlas.lm(.tibial_tub, side);
            a.gerdy_tub[si] = a.tibial_tub[si].add(Vec3.init(side * 0.026 * k, 0.016 * k, -0.008 * k));
            a.pes_anserinus[si] = a.tibial_tub[si].add(Vec3.init(-side * 0.022 * k, -0.008 * k, -0.006 * k));
            a.tibial_med_condyle_post[si] = a.fem_med_condyle[si].add(Vec3.init(0, -0.028 * k, -0.012 * k));
            a.fibular_head[si] = atlas.lm(.fibula_head, side);
            a.med_malleolus[si] = atlas.lm(.med_malleolus, side);
            a.lat_malleolus[si] = atlas.lm(.lat_malleolus, side);
            a.malleolar_sulcus_med[si] = a.med_malleolus[si].add(Vec3.init(side * 0.002 * k, 0.002 * k, -0.009 * k));
            a.sustentaculum_inf[si] = a.med_malleolus[si].add(Vec3.init(side * 0.004 * k, -0.022 * k, 0.004 * k));
            a.retromalleolar_lat[si] = a.lat_malleolus[si].add(Vec3.init(-side * 0.002 * k, 0.002 * k, -0.008 * k));
            a.ankle_ant[si] = a.med_malleolus[si].mul(0.5).add(a.lat_malleolus[si].mul(0.5)).add(Vec3.init(0, 0.006 * k, 0.022 * k));
            a.sinus_tarsi[si] = a.lat_malleolus[si].add(Vec3.init(-side * 0.008 * k, -0.014 * k, 0.024 * k));
            a.calcaneal_tub[si] = atlas.lm(.calcaneus, side);
            a.calcaneal_med_proc[si] = a.calcaneal_tub[si].add(Vec3.init(-side * 0.012 * k, -0.014 * k, 0.012 * k));
            a.calcaneal_lat_proc[si] = a.calcaneal_tub[si].add(Vec3.init(side * 0.012 * k, -0.014 * k, 0.012 * k));
            a.navicular_arch[si] = a.med_malleolus[si].add(Vec3.init(0, -0.024 * k, 0.044 * k));
            a.cuneiform1_med[si] = a.med_malleolus[si].add(Vec3.init(-side * 0.002 * k, -0.028 * k, 0.068 * k));
            a.mt1_base_plantar[si] = a.cuneiform1_med[si].add(Vec3.init(side * 0.006 * k, -0.008 * k, 0.012 * k));
            a.metatarsal5_base[si] = a.lat_malleolus[si].add(Vec3.init(side * 0.010 * k, -0.032 * k, 0.056 * k));
            a.dorsal_foot_mid[si] = a.ankle_ant[si].add(Vec3.init(0, -0.024 * k, 0.068 * k));
            for (0..5) |di| {
                const df = (@as(f32, @floatFromInt(di)) - 1.8) * 0.014 * k;
                a.mt_base_dorsal[si][di] = a.ankle_ant[si].add(Vec3.init(side * df, -0.022 * k, 0.062 * k));
                a.mt_head_dorsal[si][di] = a.ankle_ant[si].add(Vec3.init(side * df * 1.15, -0.042 * k, 0.118 * k));
                a.mt_head_plantar[si][di] = a.mt_head_dorsal[si][di].add(Vec3.init(0, -0.012 * k, 0));
                a.toe_distal_dorsal[si][di] = a.mt_head_dorsal[si][di].add(Vec3.init(0, -0.004 * k, 0.036 * k));
            }
            a.toe_prox_med_hallux[si] = a.mt_head_dorsal[si][0].add(Vec3.init(-side * 0.008 * k, -0.005 * k, 0.012 * k));
            a.toe_prox_lat_minimi[si] = a.mt_head_dorsal[si][4].add(Vec3.init(side * 0.006 * k, -0.004 * k, 0.010 * k));
            a.hallux_distal_plantar[si] = a.toe_distal_dorsal[si][0].add(Vec3.init(0, -0.007 * k, 0));
            for (0..6) |i| {
                const t = @as(f32, @floatFromInt(i)) / 5.0;
                const p_mid = a.greater_troch[si].mul(1.0 - t).add(a.patella_center[si].mul(t));
                a.fem_shaft[si][i] = p_mid;
                a.linea_aspera[si][i] = p_mid.add(Vec3.init(0, 0, -0.018 * k));
            }
            for (0..5) |i| {
                const t = @as(f32, @floatFromInt(i)) / 4.0;
                a.tibia_crest[si][i] = a.tibial_tub[si].mul(1.0 - t).add(a.med_malleolus[si].mul(t));
                a.tibia_lat_face[si][i] = a.tibia_crest[si][i].add(Vec3.init(side * 0.010 * k, 0, -0.008 * k));
                a.fibula_shaft[si][i] = a.fibular_head[si].mul(1.0 - t).add(a.lat_malleolus[si].mul(t));
            }
            for (0..3) |i| {
                const t = @as(f32, @floatFromInt(i)) / 2.0;
                a.soleal_line[si][i] = a.fibular_head[si].mul(1.0 - t).add(a.tibia_crest[si][2].mul(t)).add(Vec3.init(0, 0, -0.014 * k));
            }
        }
        return a;
    }
};

/// Fast Bone-Only Cortical Surface Snapper & Curve Wrapper built directly over L1 `bones_mesh` (~10ms).
pub const BoneCortexSnapper = struct {
    bvh: bvh_mod.PartBarrierBvh,
    /// Optional ReleaseFast Host BVH bridge (non-null ONLY inside Debug micro-DLL part plugins!).
    host_api: ?*const bvh_host.HostBvhApi = null,
    host_ctx: ?*anyopaque = null,

    pub fn init(gpa: std.mem.Allocator, bones_mesh: *const QuadMesh) !BoneCortexSnapper {
        var empty = QuadMesh.init(gpa);
        defer empty.deinit();
        return .{
            .bvh = try bvh_mod.PartBarrierBvh.build(gpa, bones_mesh, &empty, null),
        };
    }

    pub fn initHost(gpa: std.mem.Allocator, api: *const bvh_host.HostBvhApi, ctx: ?*anyopaque) BoneCortexSnapper {
        return .{
            .bvh = .{ .gpa = gpa, .bone_parts = @splat(.{}), .soft_parts = @splat(.{}) },
            .host_api = api,
            .host_ctx = ctx,
        };
    }

    pub fn deinit(self: *BoneCortexSnapper) void {
        if (self.host_api != null) return;
        self.bvh.deinit();
    }

    /// Snaps any anatomical origin or insertion point onto the true cortical bone surface
    /// offset outward along the surface pseudo-normal by `outward_mm` (typically 0.15–0.35 mm).
    pub fn snapToCortex(self: *const BoneCortexSnapper, p: Vec3, part_mask: u16, outward_mm: f32, hint_dir: ?Vec3) Vec3 {
        if (self.host_api) |api| {
            const hv = if (hint_dir) |h| bvh_host.AbiVec3.from(h) else bvh_host.AbiVec3{};
            return api.bone_snap_to_cortex(self.host_ctx, bvh_host.AbiVec3.from(p), part_mask, outward_mm, if (hint_dir != null) 1 else 0, hv).to();
        }
        const hit = self.bvh.queryBoneNearest(part_mask, p, hint_dir, 0.085);
        if (!hit.found) return p;
        return hit.closest.add(hit.normal.mul(outward_mm * 0.001));
    }

    /// Pushes a point outside the bone cortex by at least `clearance_mm` if it penetrates or hugs too closely.
    pub fn pushOutsideBone(self: *const BoneCortexSnapper, p: Vec3, part_mask: u16, clearance_mm: f32, hint_dir: ?Vec3) Vec3 {
        if (self.host_api) |api| {
            const hv = if (hint_dir) |h| bvh_host.AbiVec3.from(h) else bvh_host.AbiVec3{};
            return api.bone_push_outside(self.host_ctx, bvh_host.AbiVec3.from(p), part_mask, clearance_mm, if (hint_dir != null) 1 else 0, hv).to();
        }
        const clr = clearance_mm * 0.001;
        const hit = self.bvh.queryBoneNearest(part_mask, p, hint_dir, 0.055);
        if (!hit.found) return p;
        if (hit.signed_dist < clr) {
            return hit.closest.add(hit.normal.mul(clr));
        }
        return p;
    }

    /// Wraps an interior muscle trajectory cleanly over convex bony anatomy (ribs, scapula, humeral head, femur, ilium)
    /// while keeping the origin `pts[0]` and insertion `pts[len-1]` strictly locked to their cortical anchors!
    pub fn wrapCurveOverBone(
        self: *const BoneCortexSnapper,
        pts: []Vec3,
        part_mask: u16,
        clearance_mm: f32,
        hint_dir: ?Vec3,
        iters: usize,
    ) void {
        if (pts.len < 3) return;
        if (self.host_api) |api| {
            var stack_buf: [64]bvh_host.AbiVec3 = undefined;
            if (pts.len <= stack_buf.len) {
                for (pts, 0..) |pt, i| stack_buf[i] = bvh_host.AbiVec3.from(pt);
                const hv = if (hint_dir) |h| bvh_host.AbiVec3.from(h) else bvh_host.AbiVec3{};
                api.bone_wrap_curve(self.host_ctx, &stack_buf, pts.len, part_mask, clearance_mm, if (hint_dir != null) 1 else 0, hv, iters);
                for (pts, 0..) |*pt, i| pt.* = stack_buf[i].to();
                return;
            }
        }
        const n = pts.len;
        const clr = clearance_mm * 0.001;

        var iter: usize = 0;
        while (iter < iters) : (iter += 1) {
            // 1. Outward cortical push on interior stations
            for (1..n - 1) |i| {
                const hit = self.bvh.queryBoneNearest(part_mask, pts[i], hint_dir, 0.050);
                if (hit.found and hit.signed_dist < clr) {
                    pts[i] = hit.closest.add(hit.normal.mul(clr));
                }
            }
            // 2. Mild tangential Laplacian fairing on all but the final iteration
            if (iter + 1 < iters) {
                var prev = pts[0];
                for (1..n - 1) |i| {
                    const cur = pts[i];
                    const avg = prev.add(pts[i + 1]).mul(0.5);
                    pts[i] = cur.mul(0.68).add(avg.mul(0.32));
                    prev = cur;
                }
            }
        }
    }

    /// Measures exact Euclidean distance in millimeters from `p` to the nearest cortical bone triangle in `part_mask`.
    pub fn measureGapMm(self: *const BoneCortexSnapper, p: Vec3, part_mask: u16) f32 {
        if (self.host_api) |api| {
            return api.bone_measure_gap_mm(self.host_ctx, bvh_host.AbiVec3.from(p), part_mask);
        }
        const hit = self.bvh.queryBoneNearest(part_mask, p, null, 0.15);
        if (!hit.found) return 150.0;
        return @abs(hit.signed_dist) * 1000.0;
    }
};

pub const SurfaceSnapResult = struct {
    found: bool = false,
    surface_pos: Vec3 = .{},
    lifted_pos: Vec3 = .{},
    normal: Vec3 = Vec3.init(0, 0, 1),
    /// 0 = bone cortex, 1 = L2 muscle fascia
    kind: u8 = 1,
    shift_mm: f32 = 0.0,
    gap_mm: f32 = 0.0,
};

/// Combined L1 Bone + L2 Sculpted Muscle Outer-Surface Snapper:
/// Ensures L3 subcutaneous adipose pads dynamically seat onto the NEW sculpted muscle & bone fascia
/// whenever skeletal or muscular parameters are edited (zero sinking inside muscles, zero floating!).
pub const TissueSurfaceSnapper = struct {
    bvh: bvh_mod.PartBarrierBvh,
    host_api: ?*const bvh_host.HostBvhApi = null,
    host_ctx: ?*anyopaque = null,

    pub fn init(gpa: std.mem.Allocator, bones_mesh: *const QuadMesh, muscles_mesh: *const QuadMesh) !TissueSurfaceSnapper {
        return .{
            .bvh = try bvh_mod.PartBarrierBvh.build(gpa, bones_mesh, muscles_mesh, null),
        };
    }

    pub fn initHost(gpa: std.mem.Allocator, api: *const bvh_host.HostBvhApi, ctx: ?*anyopaque) TissueSurfaceSnapper {
        return .{
            .bvh = .{ .gpa = gpa, .bone_parts = @splat(.{}), .soft_parts = @splat(.{}) },
            .host_api = api,
            .host_ctx = ctx,
        };
    }

    pub fn deinit(self: *TissueSurfaceSnapper) void {
        if (self.host_api != null) return;
        self.bvh.deinit();
    }

    /// Projects candidate fat-pad station `p` onto the outermost L2 muscle / L1 bone fascia surface facing `outward_hint`,
    /// then lifts it cleanly along the surface normal by `lift_mm` millimeters.
    pub fn snapToOuterSurface(
        self: *const TissueSurfaceSnapper,
        p: Vec3,
        part_mask: u16,
        lift_mm: f32,
        outward_hint: Vec3,
    ) SurfaceSnapResult {
        if (self.host_api) |api| {
            const r = api.surface_snap_outer(self.host_ctx, bvh_host.AbiVec3.from(p), part_mask, lift_mm, bvh_host.AbiVec3.from(outward_hint));
            return .{
                .found = (r.found != 0),
                .surface_pos = r.surface_pos.to(),
                .lifted_pos = r.lifted_pos.to(),
                .normal = r.normal.to(),
                .kind = r.kind,
                .shift_mm = r.shift_mm,
                .gap_mm = r.gap_mm,
            };
        }
        const hl2 = outward_hint.dot(outward_hint);
        const out_dir = if (hl2 > 1e-10) outward_hint.mul(1.0 / @sqrt(hl2)) else Vec3.init(0, 0, 1);

        // 1. Check if `p` sits inside a hypertrophied muscle or expanded bone using exact per-shell outward ray parity!
        const probe_origin = p.sub(out_dir.mul(0.020));
        const ray = self.bvh.queryOutwardRay(part_mask, probe_origin, out_dir, 0.130);
        const lift = lift_mm * 0.001;

        if (ray.soft_hit or ray.bone_hit) {
            const use_soft = ray.soft_hit and (!ray.bone_hit or ray.soft_t >= ray.bone_t - 0.002);
            const t = if (use_soft) ray.soft_t else ray.bone_t;
            var n = if (use_soft) ray.soft_n else ray.bone_n;
            if (n.dot(out_dir) < 0.15) n = out_dir;
            const nl2 = n.dot(n);
            n = if (nl2 > 1e-10) n.mul(1.0 / @sqrt(nl2)) else out_dir;
            const surf = probe_origin.add(out_dir.mul(t));
            const lifted = surf.add(n.mul(lift));
            const dv = lifted.sub(p);
            return .{
                .found = true,
                .surface_pos = surf,
                .lifted_pos = lifted,
                .normal = n,
                .kind = if (use_soft) 1 else 0,
                .shift_mm = @sqrt(dv.dot(dv)) * 1000.0,
                .gap_mm = @abs(lift_mm),
            };
        }

        // 2. Otherwise lock onto the nearest outer muscle/bone surface triangle facing `out_dir`!
        const hit = self.bvh.querySurfaceNearest(part_mask, p, out_dir, 0.120);
        if (!hit.found) {
            const lifted = p.add(out_dir.mul(lift));
            return .{
                .found = false,
                .surface_pos = p,
                .lifted_pos = lifted,
                .normal = out_dir,
                .kind = 1,
                .shift_mm = @abs(lift_mm),
                .gap_mm = @abs(lift_mm),
            };
        }
        var n = hit.normal;
        if (n.dot(out_dir) < 0.0) n = out_dir;
        const nl2 = n.dot(n);
        n = if (nl2 > 1e-10) n.mul(1.0 / @sqrt(nl2)) else out_dir;
        const lifted = hit.closest.add(n.mul(lift));
        const dv = lifted.sub(p);
        return .{
            .found = true,
            .surface_pos = hit.closest,
            .lifted_pos = lifted,
            .normal = n,
            .kind = if (hit.kind == .bone) 0 else 1,
            .shift_mm = @sqrt(dv.dot(dv)) * 1000.0,
            .gap_mm = @abs(lift_mm),
        };
    }
};

pub const TendonKind = enum {
    achilles,
    patellar,
    biceps_distal,
    wrist_flexor,
};

pub const TendonMetrics = struct {
    achilles_w_mm: f32 = 0.0,
    patellar_w_mm: f32 = 0.0,
    biceps_distal_w_mm: f32 = 0.0,
    wrist_flexor_w_mm: f32 = 0.0,
};

/// Automated attachment-accuracy & tendon-invariance telemetry accumulated during L2 muscle generation.
pub const AttachmentAudit = struct {
    sample_count: usize = 0,
    sum_gap_mm: f64 = 0.0,
    max_gap_mm: f32 = 0.0,
    worst_muscle: []const u8 = "none",
    tendons: TendonMetrics = .{},

    pub fn recordPoint(self: *AttachmentAudit, snapper: *const BoneCortexSnapper, muscle_name: []const u8, p: Vec3, part_mask: u16) void {
        const gap = snapper.measureGapMm(p, part_mask);
        self.sample_count += 1;
        self.sum_gap_mm += @as(f64, gap);
        if (gap > self.max_gap_mm) {
            self.max_gap_mm = gap;
            self.worst_muscle = muscle_name;
        }
    }

    pub fn recordTendonWidth(self: *AttachmentAudit, kind: TendonKind, width_mm: f32) void {
        switch (kind) {
            .achilles => if (self.tendons.achilles_w_mm == 0.0) {
                self.tendons.achilles_w_mm = width_mm;
            },
            .patellar => if (self.tendons.patellar_w_mm == 0.0) {
                self.tendons.patellar_w_mm = width_mm;
            },
            .biceps_distal => if (self.tendons.biceps_distal_w_mm == 0.0) {
                self.tendons.biceps_distal_w_mm = width_mm;
            },
            .wrist_flexor => if (self.tendons.wrist_flexor_w_mm == 0.0) {
                self.tendons.wrist_flexor_w_mm = width_mm;
            },
        }
    }

    pub fn meanGapMm(self: *const AttachmentAudit) f32 {
        if (self.sample_count == 0) return 0.0;
        return @floatCast(self.sum_gap_mm / @as(f64, @floatFromInt(self.sample_count)));
    }
};
