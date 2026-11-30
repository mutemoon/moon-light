//! Osteology Module 1: Cranium, Facial Skeleton, Dental Arches & Articulated Mandible (`bone_skull.zig`).
//! Target: Museum-grade parametric human skull generated 100% from ANSUR II landmarks & `bone_sculpt.zig`.
//!
//! Architecture (4 watertight Pure-Quad Surface Nets meshes in head-local bind space -> `atlas.pt(.head, p)`):
//!   1. Cranium & Facial Skeleton (56x60x58): ovoid neurocranium with parietal eminences, subtle temporal fossae
//!      & temporal lines, gracefully arched supraorbital margins & dimorphic brow ridges/glabella, seamless deep
//!      tapered-pyramid orbital sockets (100% solid walls, zero interior steps!), projecting nasal bones with
//!      nasion dip + crisp inverted-heart piriform cavity + anterior nasal spine + central vomer septum,
//!      sleek anatomical malar cheekbones + gracefully S-curved open zygomatic arches (genuine temporal tunnels!),
//!      concave canine fossae + canine alveolar eminences, U-shaped maxillary alveolar process + vaulted hard palate,
//!      external auditory meatus, sculpted conical mastoid processes, TMJ mandibular fossae, pterygoid plates,
//!      superior nuchal line & inion, foramen magnum, and paired occipital condyles docking onto C1 Atlas.
//!   2. Articulated Mandible (46x40x44): hollow horseshoe mandibular body, sculpted triangular mental protuberance
//!      & mental tubercles, mentolabial sulcus, bilateral mental foramina, obtuse anatomical gonial angles (~122 deg),
//!      100% solid inclined flat ascending rami, sharp anterior coronoid processes (tucking cleanly medial to the
//!      zygomatic arches), deep U-shaped mandibular notches, and slender condylar necks + oval condylar heads.
//!   3. Maxillary Dental Arch (46x18x40): 14 individually sculpted permanent upper teeth (I1..M2) via exact arc-length.
//!   4. Mandibular Dental Arch (44x18x38): 14 individually sculpted permanent lower teeth with natural overbite/overjet.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const bs = @import("sculpt.zig");
const ba = @import("../anchors.zig");

const Vec3 = math.Vec3;
const LandmarkAtlas = ansur.LandmarkAtlas;
const QuadMesh = qm.QuadMesh;
const AnatomyScene = sys.AnatomyScene;

inline fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

const ToothDef = struct {
    center: Vec3,
    ux: Vec3, // mesiodistal tangent along dental arch
    uy: Vec3, // crown vertical axis
    uz: Vec3, // labiolingual outward normal
    half: Vec3, // half-width, half-height, half-thickness (inside bevel)
    round_r: f32,
    is_upper: bool,
    is_canine: bool,
    is_molar: bool,
};

const DentalArchCtx = struct {
    teeth: [7]ToothDef,
    is_upper: bool,
};

const ArchSample = struct { x: f32, z: f32, tx: f32, tz: f32, nx: f32, nz: f32 };

/// Evaluates a point and unit tangent/outward-normal on a human catenary-parabolic dental U-arch.
/// `u` in [0, 1]: 0 = anterior midline, 1 = posterior 2nd molar.
fn dentalArchPt(u: f32, arch_w: f32, arch_len: f32, z_front: f32) ArchSample {
    const a_max: f32 = 1.50;
    const a = u * a_max;
    const sa = @sin(a);
    const ca = @cos(a);
    const x = arch_w * std.math.pow(f32, @max(sa, 1e-6), 0.90);
    const z = z_front - arch_len * (1.0 - ca);

    const eps: f32 = 0.002;
    const ub = @min(1.0, u + eps);
    const ua = @max(0.0, u - eps);
    const ab = ub * a_max;
    const aa = ua * a_max;
    const xb = arch_w * std.math.pow(f32, @max(@sin(ab), 1e-6), 0.90);
    const xa = arch_w * std.math.pow(f32, @max(@sin(aa), 1e-6), 0.90);
    const zb = z_front - arch_len * (1.0 - @cos(ab));
    const za = z_front - arch_len * (1.0 - @cos(aa));
    const dx = xb - xa;
    const dz = zb - za;
    const inv_l = 1.0 / @max(@sqrt(dx * dx + dz * dz), 1e-6);
    const tx = dx * inv_l;
    const tz = dz * inv_l;
    const nx = -tz;
    const nz = tx;
    return .{ .x = x, .z = z, .tx = tx, .tz = tz, .nx = nx, .nz = nz };
}

/// Finds exact arch parameter `u` at cumulative arc-length `target_s` from anterior midline (`u = 0`).
fn dentalArchAtArcLen(target_s: f32, arch_w: f32, arch_len: f32, z_front: f32) f32 {
    const steps: usize = 96;
    var acc_s: f32 = 0.0;
    var prev = dentalArchPt(0.0, arch_w, arch_len, z_front);
    for (1..steps + 1) |i| {
        const u = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        const cur = dentalArchPt(u, arch_w, arch_len, z_front);
        const seg = @sqrt((cur.x - prev.x) * (cur.x - prev.x) + (cur.z - prev.z) * (cur.z - prev.z));
        if (acc_s + seg >= target_s) {
            const frac = if (seg > 1e-7) std.math.clamp((target_s - acc_s) / seg, 0.0, 1.0) else 0.0;
            const u_prev = @as(f32, @floatFromInt(i - 1)) / @as(f32, @floatFromInt(steps));
            return u_prev + (u - u_prev) * frac;
        }
        acc_s += seg;
        prev = cur;
    }
    return 1.0;
}

/// Parametric osteology dimensions derived strictly from `CharSpec` (fits Real Female, Real Male, & Genshin Teen!).
const SkullDims = struct {
    k: f32,
    sex: f32,
    st: f32,
    rob: f32,
    scale_f: f32,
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
    h_chin: f32,

    cr_w: f32,
    z_face: f32,
    z_occ_back: f32,
    eye_x: f32,
    orb_w: f32,
    orb_h: f32,
    zyg_w: f32,
    tmj_x: f32,
    tmj_y: f32,
    tmj_z: f32,
    eam_z: f32,
    mast_x: f32,
    mast_y: f32,
    mast_z: f32,
    occ_y: f32,
    occ_z: f32,
    arch_w_up: f32,
    arch_len_up: f32,
    z_inc_up: f32,
    arch_w_lo: f32,
    arch_len_lo: f32,
    z_inc_lo: f32,
    gonial_x: f32,
    gonial_y: f32,
    gonial_z: f32,
    chin_z: f32,

    fn fromSpec(sp: spec.CharSpec) SkullDims {
        const k = sp.height / 1.629;
        const sex = sp.sex;
        const st = sp.stylize_anime;
        const hw = sp.head_w * 0.5;
        const hh = sp.head_h * 0.5;
        const hd = sp.head_d * 0.5;
        const y_chin = sp.y_chin;
        const y_crown = sp.yCrown();
        const y_eye = sp.yEye();
        const y_nose = sp.yNose();
        const y_mouth = sp.yMouth();
        const h_upper = y_crown - y_eye;
        const h_mid = y_eye - y_nose;
        const h_sub = y_nose - y_mouth;
        const h_chin = y_mouth - y_chin;

        const scale_f = std.math.clamp((h_mid + h_sub) / 0.0632, 0.88, 1.15);

        // Neurocranium sits ~6mm inside outer scalp skin on ALL axes (including occipital bun vs ANSUR II `head_len`!)
        const cr_w = hw * lerp(0.925, 0.855, st);
        const z_face = 0.006 + hd * lerp(0.815, 0.720, st);
        const z_occ_back = 0.006 - hd * lerp(0.922, 0.785, st);

        // Natural rounded-rectangular orbits (no lateral goggle flare!)
        const eye_x = lerp(sp.eye_x * 0.96, sp.eye_x * 0.94, st);
        const orb_w = lerp(0.0170 * scale_f, 0.0200 * scale_f, st * 0.60);
        const orb_h = lerp(0.0148 * scale_f, 0.0176 * scale_f, st * 0.60);

        // Sleek bizygomatic arch width (bony ~120mm female, ~130mm male)
        const zyg_w = hw * lerp(0.810, 0.745, st) + 0.0022 * sex;

        // Frankfort horizontal plane: EAM & TMJ align near infraorbital margin height
        const tmj_y = y_eye - orb_h * lerp(1.10, 0.88, st);
        const tmj_x = zyg_w * 0.84;
        const eam_z = -hd * lerp(0.125, 0.085, st);
        const tmj_z = eam_z + 0.0135 * scale_f; // immediately anterior to EAM

        // Sculpted conical mastoid process immediately behind & below ear canal:
        // True human bimastoid outer breadth (~82mm female, ~96mm male) aligns flush with the cylindrical neck column!
        const mast_x = sp.neck_rx * (0.84 + 0.04 * sex) * (1.0 - 0.05 * st);
        const mast_y = tmj_y - (0.022 + 0.0035 * sex - 0.020 * st) * scale_f;
        const mast_z = eam_z - (0.0135 - 0.010 * st) * scale_f;

        // Occipital condyles aligned directly onto C1 Atlas superior articular facets in `bone_thorax.zig`!
        const occ_y = y_chin + 0.028 + 0.024 * st;
        const occ_z = (-0.018 + 0.012 * st) * k;

        // Dental arches & lower face
        const arch_w_up = (0.0278 + 0.0022 * sex) * scale_f * (1.0 - 0.12 * st);
        const arch_len_up = 0.0445 * scale_f * (1.0 - 0.10 * st);
        const z_inc_up = z_face - 0.0066 * scale_f;

        const arch_w_lo = arch_w_up - 0.0018 * scale_f;
        const arch_len_lo = arch_len_up - 0.0024 * scale_f;
        const z_inc_lo = z_inc_up - 0.0024 * scale_f;

        // Mandibular gonion sits anterior to TMJ -> authentic ~122 deg obtuse gonial angle!
        // On stylized anime (`st > 0`), tuck chin/gonion cleanly inside the tapered anime jawline!
        const y_chin_b = y_chin + 0.014 * st;
        const gonial_x = hw * lerp(0.575, 0.365, st) * (0.94 + 0.12 * sex) * (0.88 + 0.14 * sp.jaw_taper) * std.math.clamp(sp.bone_params.jaw_width, 0.70, 1.30);
        const gonial_y = y_chin_b + 0.034;
        const gonial_z = tmj_z + (0.0095 - 0.0025 * sex + 0.010 * st) * scale_f;
        const chin_z = z_inc_lo - (0.0036 + 0.0105 * st) * scale_f;

        return .{
            .k = k,
            .sex = sex,
            .st = st,
            .rob = sp.bone_params.robustness,
            .scale_f = scale_f,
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
            .h_chin = h_chin,
            .cr_w = cr_w,
            .z_face = z_face,
            .z_occ_back = z_occ_back,
            .eye_x = eye_x,
            .orb_w = orb_w,
            .orb_h = orb_h,
            .zyg_w = zyg_w,
            .tmj_x = tmj_x,
            .tmj_y = tmj_y,
            .tmj_z = tmj_z,
            .eam_z = eam_z,
            .mast_x = mast_x,
            .mast_y = mast_y,
            .mast_z = mast_z,
            .occ_y = occ_y,
            .occ_z = occ_z,
            .arch_w_up = arch_w_up,
            .arch_len_up = arch_len_up,
            .z_inc_up = z_inc_up,
            .arch_w_lo = arch_w_lo,
            .arch_len_lo = arch_len_lo,
            .z_inc_lo = z_inc_lo,
            .gonial_x = gonial_x,
            .gonial_y = gonial_y,
            .gonial_z = gonial_z,
            .chin_z = chin_z,
        };
    }
};

// =============================================================================
// 1. CRANIUM & FACIAL SKELETON SDF CONTEXT & EVALUATOR
// =============================================================================

const CraniumCtx = struct {
    d: SkullDims,
    orb_ux: Vec3,
    orb_uy: Vec3,
    orb_uz: Vec3,
    orb_front_c: Vec3,
    orb_depth: f32,
    orb_half_xy: [2]f32,
    orb_r: f32,

    alv_pts: [6]Vec3,
    zyg_pts: [4]Vec3,

    tf_c: Vec3,
    tf_ux: Vec3,
    tf_uy: Vec3,
    tf_uz: Vec3,
    tf_rad: Vec3,

    malar_c: Vec3,
    malar_ux: Vec3,
    malar_uy: Vec3,
    malar_uz: Vec3,
    malar_rad: Vec3,

    oc_c: Vec3,
    oc_ux: Vec3,
    oc_uy: Vec3,
    oc_uz: Vec3,
    oc_rad: Vec3,
};

fn makeCraniumCtx(d: SkullDims) CraniumCtx {
    const sc = d.scale_f;

    // Seamless tapering rounded-rectangular orbital pyramid frame:
    // Tilted slightly laterally (~9 deg yaw) and subtly inferolaterally (~7 deg roll)
    const yaw_o: f32 = 0.15;
    const roll_o: f32 = -0.12;
    const cy = @cos(yaw_o);
    const sy = @sin(yaw_o);
    const cr = @cos(roll_o);
    const sr = @sin(roll_o);
    const orb_ux = Vec3.init(cy * cr, sr, -sy * cr).norm();
    const orb_uy = Vec3.init(-cy * sr, cr, sy * sr).norm();
    const orb_uz = orb_ux.cross(orb_uy).norm();

    const orb_front_c = Vec3.init(d.eye_x, d.y_eye - 0.0005 * sc, d.z_face + 0.002 * sc);
    const orb_depth = 0.044 * sc;
    const orb_r = 0.0052 * sc;
    const orb_half_xy = [2]f32{
        @max(d.orb_w - orb_r, 0.005),
        @max(d.orb_h - orb_r, 0.004),
    };

    // Maxillary alveolar ridge waypoints cleanly above upper tooth crowns
    var alv_pts: [6]Vec3 = undefined;
    const alv_y_base = d.y_mouth + 0.0126 * sc;
    for (0..6) |i| {
        const u = @as(f32, @floatFromInt(i)) / 5.0;
        const ap = dentalArchPt(u, d.arch_w_up * 0.94, d.arch_len_up, d.z_inc_up - 0.0028 * sc);
        const y_cur = alv_y_base + 0.0028 * u * u * sc;
        alv_pts[i] = Vec3.init(ap.x, y_cur, ap.z);
    }

    // Gracefully S-curved Zygomatic Arch (sloping gently down at malar root, curving smoothly back & slightly up over EAM!)
    const zyg_pts = [4]Vec3{
        Vec3.init(d.zyg_w * 0.87, d.y_eye - d.orb_h * 1.18, d.z_face - 0.023 * sc),
        Vec3.init(d.zyg_w * 0.975, d.y_eye - d.orb_h * 1.24, d.z_face - 0.041 * sc),
        Vec3.init(d.zyg_w * 0.98, d.y_eye - d.orb_h * 1.12, d.tmj_z + 0.011 * sc),
        Vec3.init(d.zyg_w * 0.86, d.y_eye - d.orb_h * 0.88, d.eam_z - 0.003 * sc),
    };

    // Subtle flat-concave Temporal Fossa behind lateral orbital rim & above zygomatic arch
    const tf_frame = bs.makeFrame(Vec3.init(0.10, 0.98, -0.14), Vec3.init(0, 0, 1));
    const tf_c = Vec3.init(d.cr_w * 1.27, d.y_eye + 0.016 * sc, d.z_face - 0.056 * sc);
    const tf_rad = Vec3.init(0.021 * sc, 0.032 * sc, 0.030 * sc);

    // Sleek, integrated Malar Cheekbone flush with lateral & inferior orbital margins (ZERO protruding knobs!)
    const malar_frame = bs.makeFrame(Vec3.init(-0.14, 0.96, 0.24), Vec3.init(0.45, 0, 0.89));
    const malar_c = Vec3.init(d.zyg_w * 0.80, d.y_eye - d.orb_h * 1.12, d.z_face - 0.0185 * sc);
    const malar_rad = Vec3.init(0.0085 * sc, 0.0102 * sc, 0.0110 * sc);

    // Paired Occipital Condyles docking cleanly onto C1 Atlas superior facets!
    const male_bone = (1.0 + 0.14 * d.sex) * std.math.clamp(d.rob, 0.65, 1.50);
    const oc_frame = bs.makeFrame(Vec3.init(0, 1, 0), Vec3.init(-0.32, 0, 0.95));
    const oc_c = Vec3.init(0.0138 * d.k * male_bone, d.occ_y + 0.003, d.occ_z);
    const oc_rad = Vec3.init(0.0056 * sc, 0.0054 * sc, 0.0098 * sc);

    return .{
        .d = d,
        .orb_ux = orb_ux,
        .orb_uy = orb_uy,
        .orb_uz = orb_uz,
        .orb_front_c = orb_front_c,
        .orb_depth = orb_depth,
        .orb_half_xy = orb_half_xy,
        .orb_r = orb_r,
        .alv_pts = alv_pts,
        .zyg_pts = zyg_pts,
        .tf_c = tf_c,
        .tf_ux = tf_frame.ux,
        .tf_uy = tf_frame.uy,
        .tf_uz = tf_frame.uz,
        .tf_rad = tf_rad,
        .malar_c = malar_c,
        .malar_ux = malar_frame.ux,
        .malar_uy = malar_frame.uy,
        .malar_uz = malar_frame.uz,
        .malar_rad = malar_rad,
        .oc_c = oc_c,
        .oc_ux = oc_frame.ux,
        .oc_uy = oc_frame.uy,
        .oc_uz = oc_frame.uz,
        .oc_rad = oc_rad,
    };
}

fn evalCranium(c: CraniumCtx, p_in: Vec3) f32 {
    const d = c.d;
    const sc = d.scale_f;
    const p = Vec3.init(@abs(p_in.x), p_in.y, p_in.z);

    // =========================================================================
    // A. NEUROCRANIUM (True Ovoid Parietal Vault, Broad Forehead, Vertex Posterior, Occipital Bun)
    // =========================================================================
    // Cranial vault vertex sits slightly posterior to ear canal (classic norma lateralis!)
    const y_vault = d.y_eye + d.h_upper * lerp(0.375, 0.340, d.st);
    const z_vault = lerp(d.z_occ_back, d.z_face, 0.445);
    const rx_vault = d.cr_w * 0.99;
    const ry_vault = d.h_upper * lerp(0.615, 0.545, d.st);
    const rz_vault = (d.z_face - d.z_occ_back) * 0.505;

    // Gentle anatomical pear-ovoid taper (wider posteriorly at parietal eminences, natural frontal breadth anteriorly)
    const z_front_t = bs.smoothstep(-0.015, 0.078, p.z);
    const y_low_t = bs.smoothstep(d.y_eye + 0.012, d.y_eye - 0.044, p.y);
    const x_taper = 1.0 + 0.062 * z_front_t + 0.060 * y_low_t;
    const p_vault = Vec3.init(p.x * x_taper, p.y, p.z);
    var res = bs.sdEllipsoid(p_vault, Vec3.init(0, y_vault, z_vault), Vec3.init(rx_vault, ry_vault, rz_vault)) * 0.92;

    // Bilateral Parietal Eminences (upper-posterior bosses giving true pentagonal-ovoid norma occipitalis!)
    const d_parietal = bs.sdEllipsoid(
        p,
        Vec3.init(d.cr_w * 0.44, d.y_eye + d.h_upper * 0.43, d.z_occ_back + d.hd * 0.62),
        Vec3.init(d.cr_w * 0.54, d.h_upper * 0.41, d.hd * 0.56),
    );
    res = bs.smin(res, d_parietal, 0.020 * sc);

    // Broad Frontal Bone & Frontal Eminences flowing seamlessly down to supraorbital arches (zero temple step!)
    const frontal_slope_z = 0.005 * d.sex * sc;
    const d_frontal = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_eye + d.h_upper * 0.30, d.z_face - d.hd * 0.38 - frontal_slope_z),
        Vec3.init(d.cr_w * 0.91, d.h_upper * 0.45, d.hd * 0.43),
    );
    res = bs.smin(res, d_frontal, 0.020 * sc);

    // Full Occipital Lobe / Occipital Bun posteriorly (lifted gently on anime heads to stay inside tapered lower occiput!)
    const occ_lift = 0.024 * d.st * sc;
    const d_occ = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_eye - 0.002 * sc + occ_lift, d.z_occ_back + d.hd * lerp(0.41, 0.36, d.st)),
        Vec3.init(d.cr_w * lerp(0.78, 0.68, d.st), d.h_upper * lerp(0.39, 0.27, d.st), d.hd * lerp(0.43, 0.36, d.st)),
    );
    res = bs.smin(res, d_occ, 0.018 * sc);

    // Solid Temporal Squama & Petrous Base bridging vault cleanly into ear canal & mastoid!
    const d_temporal_base = bs.sdEllipsoid(
        p,
        Vec3.init(d.cr_w * lerp(0.46, 0.34, d.st), d.tmj_y - 0.003 * sc + 0.018 * d.st * sc, d.eam_z - 0.012 * sc + 0.012 * d.st * sc),
        Vec3.init(d.cr_w * lerp(0.43, 0.27, d.st), (0.025 - 0.009 * d.st) * sc, (0.036 - 0.010 * d.st) * sc),
    );
    res = bs.smin(res, d_temporal_base, 0.014 * sc);

    // Crisp External Occipital Protuberance (Inion) + Curved Superior Nuchal Line
    const inion_p = Vec3.init(0, d.y_eye - 0.026 * sc + occ_lift, d.z_occ_back + 0.008 * sc);
    const nuchal_lat = Vec3.init(d.cr_w * 0.66, d.y_eye - 0.028 * sc + occ_lift, d.z_occ_back + 0.048 * sc);
    const d_nuchal = bs.sdRoundCone(p, inion_p, nuchal_lat, (0.0072 + 0.0030 * d.sex) * sc, 0.0044 * sc);
    res = bs.smin(res, d_nuchal, 0.008 * sc);

    // Basilar Occipital & Cranial Base descending centrally to Foramen Magnum & Occipital Condyles
    const d_base = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.occ_y + 0.025 * sc, d.occ_z - 0.004 * sc),
        Vec3.init(d.cr_w * 0.60, 0.029 * sc, d.hd * 0.48),
    );
    res = bs.smin(res, d_base, 0.014 * sc);

    // Inferior Nuchal Plane sculpt: crisp inward undercut below inion toward foramen magnum!
    const d_nuchal_cut = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.occ_y - 0.010 * sc, d.z_occ_back + 0.022 * sc),
        Vec3.init(d.cr_w * 0.84, 0.029 * sc, 0.042 * sc),
    );
    res = bs.sdSub(res, d_nuchal_cut, 0.009 * sc);

    // Subtle flat-concave Temporal Fossa behind lateral orbital rim & above zygomatic arch
    const d_temp_fossa = bs.sdEllipsoidFrame(p, c.tf_c, c.tf_ux, c.tf_uy, c.tf_uz, c.tf_rad);
    res = bs.sdSub(res, d_temp_fossa, 0.010 * sc);

    // =========================================================================
    // B. GRACEFULLY ARCHED SUPRAORBITAL MARGINS, SUPERCILIARY ARCHES & GLABELLA
    // =========================================================================
    const brow_boost = 0.0030 * d.sex * sc;
    // Glabella sits slightly LOWER than the mid-brow peak -> authentic graceful brow arch (not a flat bar!)
    const glabella_p = Vec3.init(0, d.y_eye + d.orb_h + 0.0028 * sc, d.z_face + 0.0012 * sc + brow_boost);
    const brow_peak_p = Vec3.init(d.eye_x * 0.90, d.y_eye + d.orb_h + 0.0074 * sc, d.z_face - 0.0018 * sc + brow_boost * 0.7);
    const brow_lat_p = Vec3.init(d.eye_x + d.orb_w * 0.96, d.y_eye + d.orb_h * 0.78, d.z_face - 0.0160 * sc);
    const d_brow1 = bs.sdRoundCone(p, glabella_p, brow_peak_p, (0.0068 + 0.0024 * d.sex) * sc, (0.0058 + 0.0016 * d.sex) * sc);
    const d_brow2 = bs.sdRoundCone(p, brow_peak_p, brow_lat_p, (0.0058 + 0.0015 * d.sex) * sc, 0.0052 * sc);
    res = bs.smin(res, @min(d_brow1, d_brow2), 0.008 * sc);

    // Sleek Lateral Orbital Pillar flowing cleanly down into malar cheek (flush with frontal temporal crest!)
    const lat_orb_bot = Vec3.init(d.eye_x + d.orb_w * 0.98, d.y_eye - d.orb_h * 0.90, d.z_face - 0.0190 * sc);
    const d_lat_pillar = bs.sdRoundCone(p, brow_lat_p, lat_orb_bot, 0.0054 * sc, 0.0060 * sc);
    res = bs.smin(res, d_lat_pillar, 0.0055 * sc);

    // =========================================================================
    // C. SOLID ORBITAL BACKING, MAXILLA, ALVEOLAR ARCH & VAULTED HARD PALATE
    // =========================================================================
    const d_orb_backing = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_eye - 0.004 * sc, d.z_face - 0.025 * sc),
        Vec3.init(d.eye_x + d.orb_w * 1.24, d.orb_h * 1.48, 0.028 * sc),
    );
    const d_lat_wall = bs.sdFlatCapsule(
        p,
        Vec3.init(d.eye_x + d.orb_w * 1.00, d.y_eye, d.z_face - 0.018 * sc),
        Vec3.init(d.eye_x + d.orb_w * 0.56, d.y_eye, d.z_face - 0.044 * sc),
        Vec3.init(1, 0, 0),
        d.orb_h * 1.15,
        d.orb_h * 0.90,
        0.0046 * sc,
        0.0050 * sc,
    );
    res = bs.smin(res, @min(d_orb_backing, d_lat_wall), 0.008 * sc);

    // Open Infratemporal Tunnel behind the zygomatic arch & below the lateral orbital wall
    const d_infra_tunnel = bs.sdCapsule(
        p,
        Vec3.init(d.zyg_w * 0.72, d.y_eye - d.orb_h * 1.00, d.tmj_z + 0.018 * sc),
        Vec3.init(d.zyg_w * 0.78, d.y_eye - 0.050 * sc, d.tmj_z + 0.021 * sc),
        0.0125 * sc,
    );
    res = bs.sdSub(res, d_infra_tunnel, 0.006 * sc);

    // Nasomaxillary pillars descending from medial/infraorbital margins to anterior maxilla
    const d_max_pillar = bs.sdRoundCone(
        p,
        Vec3.init(d.eye_x * 0.64, d.y_eye - d.orb_h * 0.68, d.z_face - 0.015 * sc),
        Vec3.init(d.arch_w_up * 0.60, d.y_mouth + 0.0165 * sc, d.z_inc_up - 0.014 * sc),
        0.0158 * sc,
        0.0135 * sc,
    );
    res = bs.smin(res, d_max_pillar, 0.008 * sc);

    // Subnasal premaxilla above upper incisors + subtle bilateral Canine Eminences (juga alveolaria!)
    const d_premax = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_mouth + 0.0175 * sc, d.z_inc_up - 0.012 * sc),
        Vec3.init(d.arch_w_up * 0.72, d.h_sub * 0.36, 0.015 * sc),
    );
    const d_canine_jugum = bs.sdRoundCone(
        p,
        Vec3.init(d.arch_w_up * 0.56, d.y_mouth + 0.010 * sc, d.z_inc_up - 0.007 * sc),
        Vec3.init(d.arch_w_up * 0.54, d.y_nose - 0.001 * sc, d.z_inc_up - 0.009 * sc),
        0.0042 * sc,
        0.0032 * sc,
    );
    res = bs.smin(res, @min(d_premax, d_canine_jugum), 0.005 * sc);

    // U-shaped Maxillary Alveolar Process
    var d_alv: f32 = 1e6;
    for (0..5) |i| {
        const t = @as(f32, @floatFromInt(i)) / 4.0;
        const r_w0 = lerp(0.0052, 0.0066, t) * sc;
        const r_w1 = lerp(0.0052, 0.0066, @min(1.0, t + 0.25)) * sc;
        const seg = bs.sdFlatCapsule(
            p,
            c.alv_pts[i],
            c.alv_pts[i + 1],
            Vec3.init(0, 1, 0),
            r_w0,
            r_w1,
            0.0054 * sc,
            0.0052 * sc,
        );
        d_alv = @min(d_alv, seg);
    }
    res = bs.smin(res, d_alv, 0.0045 * sc);

    // Vaulted Hard Palate roof + paired Pterygoid plates behind hard palate
    const d_palate = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_mouth + 0.0195 * sc, d.z_inc_up - d.arch_len_up * 0.56),
        Vec3.init(d.arch_w_up * 0.86, 0.0042 * sc, d.arch_len_up * 0.52),
    );
    const d_pterygoid = bs.sdFlatCapsule(
        p,
        Vec3.init(d.arch_w_up * 0.56, d.y_eye - 0.024 * sc, d.z_inc_up - d.arch_len_up - 0.005 * sc),
        Vec3.init(d.arch_w_up * 0.60, d.y_mouth + 0.013 * sc, d.z_inc_up - d.arch_len_up - 0.003 * sc),
        Vec3.init(1, 0, 0),
        0.0080 * sc,
        0.0065 * sc,
        0.0030 * sc,
        0.0026 * sc,
    );
    res = bs.smin(res, @min(d_palate, d_pterygoid), 0.004 * sc);

    // =========================================================================
    // D. SLEEK MALAR CHEEKBONES & GRACEFULLY S-CURVED OPEN ZYGOMATIC ARCHES
    // =========================================================================
    const d_malar = bs.sdEllipsoidFrame(p, c.malar_c, c.malar_ux, c.malar_uy, c.malar_uz, c.malar_rad);
    const infra_med = Vec3.init(d.eye_x * 0.56, d.y_eye - d.orb_h * 1.12, d.z_face - 0.004 * sc);
    const d_infra_rim = bs.sdRoundCone(p, c.malar_c, infra_med, 0.0056 * sc, 0.0046 * sc);
    const d_buttress = bs.sdRoundCone(p, c.malar_c, c.alv_pts[3].add(Vec3.init(0, 0.004 * sc, 0)), 0.0068 * sc, 0.0054 * sc);
    res = bs.smin(res, @min(d_malar, @min(d_infra_rim, d_buttress)), 0.0055 * sc);

    // Sleek bowed Zygomatic Arch with genuine open temporal tunnel behind it!
    var d_zarch: f32 = 1e6;
    for (0..3) |i| {
        const rw_a: f32 = (if (i == 0) @as(f32, 0.0064) else 0.0048) * sc;
        const rw_b: f32 = (if (i == 2) @as(f32, 0.0045) else 0.0048) * sc;
        const rt_a: f32 = (if (i == 0) @as(f32, 0.0035) else 0.0029) * sc;
        const rt_b: f32 = (if (i == 2) @as(f32, 0.0033) else 0.0029) * sc;
        const seg = bs.sdFlatCapsule(p, c.zyg_pts[i], c.zyg_pts[i + 1], Vec3.init(1, 0, 0), rw_a, rw_b, rt_a, rt_b);
        d_zarch = bs.smin(d_zarch, seg, 0.0026 * sc);
    }
    res = bs.smin(res, d_zarch, 0.0044 * sc);

    // Supramastoid crest sweeping smoothly back above ear canal
    const d_supramast = bs.sdRoundCone(
        p,
        c.zyg_pts[3],
        Vec3.init(d.cr_w * 0.78, d.y_eye - d.orb_h * 0.76, d.mast_z - 0.012 * sc),
        0.0045 * sc,
        0.0036 * sc,
    );
    res = bs.smin(res, d_supramast, 0.005 * sc);

    // =========================================================================
    // E. SCULPTED CONICAL MASTOID PROCESSES & OCCIPITAL CONDYLES
    // =========================================================================
    // Crisp, recognizable teardrop/conical Mastoid Process descending immediately posteroinferior to EAM!
    const mast_top = Vec3.init(d.mast_x * 1.05, d.tmj_y - 0.002 * sc, d.mast_z - 0.001 * sc);
    const mast_tip = Vec3.init(d.mast_x, d.mast_y - 0.003 * sc, d.mast_z + 0.003 * sc);
    const d_mastoid = bs.sdRoundCone(p, mast_top, mast_tip, (0.0074 + 0.0016 * d.sex - 0.0024 * d.st) * sc, (0.0038 + 0.0010 * d.sex - 0.0012 * d.st) * sc);
    res = bs.smin(res, d_mastoid, 0.0038 * sc);

    // Paired oval Occipital Condyles articulating directly onto C1 Atlas superior articular facets
    const d_oc = bs.sdEllipsoidFrame(p, c.oc_c, c.oc_ux, c.oc_uy, c.oc_uz, c.oc_rad);
    res = bs.smin(res, d_oc, 0.004 * sc);

    // =========================================================================
    // F. PROJECTING NASAL BONES (CRISP NASION DIP -> RHINION OVERHANG!)
    // =========================================================================
    const nasion_p = Vec3.init(0, d.y_eye + 0.0062 * sc, d.z_face - 0.0022 * sc);
    const rhinion_p = Vec3.init(0, d.y_nose + 0.0120 * sc, d.z_face + 0.0076 * sc);
    const d_nasal_bridge = bs.sdFlatCapsule(
        p,
        nasion_p,
        rhinion_p,
        Vec3.init(1, 0, 0),
        0.0048 * sc,
        0.0054 * sc,
        0.0044 * sc,
        0.0064 * sc,
    );
    const d_nasal_wall = bs.sdRoundCone(
        p,
        Vec3.init(0.0038 * sc, d.y_eye + 0.004 * sc, d.z_face - 0.0042 * sc),
        Vec3.init(0.0086 * sc, d.y_nose + 0.003 * sc, d.z_face - 0.0022 * sc),
        0.0038 * sc,
        0.0042 * sc,
    );
    res = bs.smin(res, @min(d_nasal_bridge, d_nasal_wall), 0.0030 * sc);

    // Crisp nasion indentation right below glabella (gives unmistakable classical profile!)
    const d_nasion_dip = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_eye + 0.0088 * sc, d.z_face + 0.0056 * sc),
        Vec3.init(0.0080 * sc, 0.0044 * sc, 0.0060 * sc),
    );
    res = bs.sdSub(res, d_nasion_dip, 0.0022 * sc);

    // =========================================================================
    // G. DEEP CONCAVE CARVINGS (SEAMLESS TAPERED ORBITS, PIRIFORM CAVITY, CANINE
    //    FOSSAE, PALATE VAULT, EAM EAR CANAL, TMJ FOSSA, FORAMEN MAGNUM)
    // =========================================================================
    // 1) SEAMLESS DEEP TAPERED-PYRAMID ORBITAL SOCKETS (zero flat interior step — silky dark depth!)
    {
        const rel = p.sub(c.orb_front_c);
        const lx = rel.dot(c.orb_ux);
        const ly = rel.dot(c.orb_uy);
        const lz = rel.dot(c.orb_uz); // ~0 at orbital rim, negative going deep back into cranium!
        const depth_t = std.math.clamp(-lz / c.orb_depth, 0.0, 1.0);
        // Smooth medial convergence & cross-section taper toward optic canal apex!
        const med_shift = depth_t * 0.015 * sc;
        const shrink = lerp(1.0, 0.24, depth_t * depth_t * 0.35 + depth_t * 0.65);
        const inv_s = 1.0 / @max(shrink, 0.22);
        const q_orb = Vec3.init(
            (lx + med_shift) * inv_s,
            (ly - depth_t * 0.002 * sc) * inv_s,
            lz + c.orb_depth * 0.5,
        );
        const d_orb_pyr = bs.sdRoundBox(
            q_orb,
            Vec3{},
            Vec3.init(c.orb_half_xy[0], c.orb_half_xy[1], c.orb_depth * 0.5),
            c.orb_r,
        ) * shrink;
        res = bs.sdSub(res, d_orb_pyr, 0.0024 * sc);
    }

    // Subtle supraorbital notch on superomedial orbital rim
    const d_sonotch = bs.sdCapsule(
        p,
        Vec3.init(d.eye_x * 0.72, d.y_eye + d.orb_h + 0.0022 * sc, d.z_face + 0.008 * sc),
        Vec3.init(d.eye_x * 0.72, d.y_eye + d.orb_h + 0.0022 * sc, d.z_face - 0.010 * sc),
        0.0022 * sc,
    );
    res = bs.sdSub(res, d_sonotch, 0.0014 * sc);

    // 2) DEEP INVERTED-HEART / PEAR-SHAPED PIRIFORM NASAL APERTURE
    const piri_top = Vec3.init(0, d.y_nose + 0.0110 * sc, d.z_face + 0.003 * sc);
    const piri_mid = Vec3.init(0, d.y_nose - 0.0005 * sc, d.z_face - 0.001 * sc);
    const piri_deep = Vec3.init(0, d.y_nose + 0.004 * sc, d.z_face - 0.044 * sc);
    const d_piri_apex = bs.sdRoundCone(p, piri_top, piri_mid, 0.0030 * sc, 0.0096 * sc);
    const d_piri_lobe = bs.sdRoundCone(
        p,
        Vec3.init(0.0058 * sc, d.y_nose - 0.0022 * sc, d.z_face + 0.006 * sc),
        Vec3.init(0.0058 * sc, d.y_nose - 0.0005 * sc, d.z_face - 0.036 * sc),
        0.0070 * sc,
        0.0078 * sc,
    );
    const d_piri_tunnel = bs.sdRoundCone(p, piri_mid, piri_deep, 0.0102 * sc, 0.0092 * sc);
    const d_piriform = bs.smin(@min(d_piri_apex, d_piri_lobe), d_piri_tunnel, 0.0024 * sc);
    res = bs.sdSub(res, d_piriform, 0.0018 * sc);

    // 3) CONCAVE CANINE FOSSAE (classic anterior maxillary hollows below infraorbital rims!)
    const d_canine_fossa = bs.sdEllipsoid(
        p,
        Vec3.init(d.eye_x * 0.90, d.y_nose - 0.0035 * sc, d.z_face + 0.002 * sc),
        Vec3.init(0.0120 * sc, 0.0102 * sc, 0.0102 * sc),
    );
    res = bs.sdSub(res, d_canine_fossa, 0.0055 * sc);

    // Concave hollowing under zygomaticomaxillary arch (between malar cheekbone & molars)
    const d_submalar_cut = bs.sdEllipsoid(
        p,
        Vec3.init(d.zyg_w * 0.84, d.y_mouth + 0.007 * sc, d.z_face - 0.022 * sc),
        Vec3.init(0.0160 * sc, 0.0155 * sc, 0.0150 * sc),
    );
    res = bs.sdSub(res, d_submalar_cut, 0.0055 * sc);

    // 4) VAULTED ORAL PALATE HOLLOW + clean maxillary alveolar gumline
    const d_palate_hollow = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_mouth + 0.0035 * sc, d.z_inc_up - d.arch_len_up * 0.58),
        Vec3.init(d.arch_w_up * 0.72, 0.0145 * sc, d.arch_len_up * 0.56),
    );
    res = bs.sdSub(res, d_palate_hollow, 0.0035 * sc);

    const d_alv_trim = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_mouth - 0.0032 * sc, d.z_inc_up - 0.018 * sc),
        Vec3.init(d.arch_w_up * 1.12, 0.0114 * sc, d.arch_len_up * 0.65),
    );
    res = bs.sdSub(res, d_alv_trim, 0.0022 * sc);

    // 5) EXTERNAL AUDITORY MEATUS (EAM — crisp deep ear canal opening right in front of mastoid!)
    const d_eam = bs.sdCapsule(
        p,
        Vec3.init(d.zyg_w * 1.05, d.tmj_y - 0.001 * sc, d.eam_z),
        Vec3.init(d.zyg_w * 0.48, d.tmj_y - 0.001 * sc, d.eam_z),
        0.0046 * sc,
    );
    res = bs.sdSub(res, d_eam, 0.0018 * sc);

    // 6) MANDIBULAR (GLENOID) FOSSA (TMJ socket anterior to EAM) & DIGASTRIC MASTOID NOTCH
    const d_tmj_fossa = bs.sdEllipsoid(
        p,
        Vec3.init(d.tmj_x, d.tmj_y - 0.001 * sc, d.tmj_z),
        Vec3.init(0.0110 * sc, 0.0066 * sc, 0.0070 * sc),
    );
    res = bs.sdSub(res, d_tmj_fossa, 0.0022 * sc);

    const d_mast_notch = bs.sdCapsule(
        p,
        Vec3.init(d.mast_x * 0.68, d.mast_y - 0.002 * sc, d.mast_z - 0.008 * sc),
        Vec3.init(d.mast_x * 0.68, d.mast_y + 0.001 * sc, d.mast_z + 0.006 * sc),
        0.0042 * sc,
    );
    res = bs.sdSub(res, d_mast_notch, 0.0026 * sc);

    // 7) FORAMEN MAGNUM (true oval opening in cranial base between paired occipital condyles!)
    const d_foramen = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.occ_y + 0.008 * sc, d.occ_z - 0.009 * sc),
        Vec3.init(0.0128 * sc, 0.022 * sc, 0.0155 * sc),
    );
    res = bs.sdSub(res, d_foramen, 0.0025 * sc);

    // =========================================================================
    // H. INTERNAL NASAL SEPTUM (VOMER) & ANTERIOR NASAL SPINE
    // =========================================================================
    const d_septum = bs.sdRoundBox(
        p,
        Vec3.init(0, d.y_nose + 0.0015 * sc, d.z_face - 0.022 * sc),
        Vec3.init(0.0004 * sc, 0.0115 * sc, 0.0155 * sc),
        0.0014 * sc,
    );
    const d_ans = bs.sdRoundCone(
        p,
        Vec3.init(0, d.y_nose - 0.0080 * sc, d.z_face - 0.008 * sc),
        Vec3.init(0, d.y_nose - 0.0082 * sc, d.z_face + 0.0022 * sc),
        0.0025 * sc,
        0.0013 * sc,
    );
    res = bs.smin(res, @min(d_septum, d_ans), 0.0016 * sc);

    return res;
}

// =============================================================================
// 2. ARTICULATED MANDIBLE SDF CONTEXT & EVALUATOR (100% SOLID, ZERO GAPS!)
// =============================================================================

const MandibleCtx = struct {
    d: SkullDims,
    body_pts: [5]Vec3,
    alv_pts: [5]Vec3,
    // Inclined solid flat Ascending Ramus box frame (~122 deg gonial angle!)
    ramus_c: Vec3,
    ramus_ux: Vec3,
    ramus_uy: Vec3,
    ramus_uz: Vec3,
    ramus_half: Vec3,
    // Solid anterior Coronoid blade overlapping ramus cleanly down to molar body
    cor_c: Vec3,
    cor_ux: Vec3,
    cor_uy: Vec3,
    cor_uz: Vec3,
    cor_half: Vec3,
    coronoid_tip: Vec3,
    ramus_post_bot: Vec3,
    condyle_neck_bot: Vec3,
    condyle_c: Vec3,
    notch_a: Vec3,
    notch_b: Vec3,
    ant_conc_a: Vec3,
    ant_conc_b: Vec3,
};

fn makeMandibleCtx(d: SkullDims) MandibleCtx {
    const sc = d.scale_f;
    const y_base = d.y_chin + 0.0125 * sc;

    // Smooth U-shaped hollow horseshoe mandibular body
    const body_pts = [5]Vec3{
        Vec3.init(0.0, y_base, d.chin_z - 0.0015 * sc),
        Vec3.init(d.arch_w_lo * 0.58, y_base + 0.0015 * sc, d.chin_z - 0.0075 * sc),
        Vec3.init(d.arch_w_lo * 1.02, y_base + 0.0042 * sc, d.chin_z - 0.0245 * sc),
        Vec3.init(d.gonial_x * 0.93, d.gonial_y - 0.0038 * sc, d.gonial_z + 0.0145 * sc),
        Vec3.init(d.gonial_x, d.gonial_y, d.gonial_z),
    };

    // Lower alveolar ridge seated cleanly below lower teeth crowns (exposing full ~8mm lower incisors!)
    var alv_pts: [5]Vec3 = undefined;
    const y_alv_lo = d.y_mouth - 0.0124 * sc;
    for (0..5) |i| {
        const u = @as(f32, @floatFromInt(i)) / 4.0;
        const ap = dentalArchPt(u, d.arch_w_lo * 0.94, d.arch_len_lo, d.z_inc_lo - 0.0022 * sc);
        alv_pts[i] = Vec3.init(ap.x, y_alv_lo + 0.0028 * u * u * sc, ap.z);
    }

    const ramus_post_bot = Vec3.init(d.gonial_x, d.gonial_y, d.gonial_z);
    const condyle_c = Vec3.init(d.tmj_x, d.tmj_y - 0.0012 * sc, d.tmj_z);
    const condyle_neck_bot = Vec3.init(lerp(d.gonial_x, d.tmj_x, 0.72), d.tmj_y - 0.0155 * sc, d.tmj_z - 0.0005 * sc);

    // Sharp triangular Coronoid tip tucking cleanly MEDIAL to the zygomatic arch!
    const cor_x = @min(d.tmj_x * 0.94, d.zyg_w * 0.76);
    const coronoid_tip = Vec3.init(cor_x, d.tmj_y + 0.0025 * sc, d.tmj_z + 0.0235 * sc);

    // Inclined solid flat Ascending Ramus box (bottom seated cleanly inside body -> ZERO lower-front step!)
    const ramus_top_mid = Vec3.init(lerp(cor_x, d.tmj_x, 0.48), d.tmj_y - 0.008 * sc, d.tmj_z + 0.0115 * sc);
    const ramus_bot_mid = Vec3.init(d.gonial_x * 0.96, d.gonial_y + 0.0095 * sc, d.gonial_z + 0.0115 * sc);
    const ramus_c = ramus_bot_mid.add(ramus_top_mid).mul(0.5);
    const ramus_dir = ramus_top_mid.sub(ramus_bot_mid);
    const ramus_len = @sqrt(ramus_dir.dot(ramus_dir));
    const rf = bs.makeFrame(ramus_dir, Vec3.init(0, 0, 1));
    const ramus_half = Vec3.init(0.0022 * sc, ramus_len * 0.46, 0.0132 * sc);

    // Solid Coronoid fin seamlessly overlapping upper-anterior ramus down into the retromolar fossa (ZERO gaps!)
    const cor_base = Vec3.init(lerp(d.gonial_x * 0.94, cor_x, 0.45), d.y_mouth - 0.005 * sc, d.gonial_z + 0.0215 * sc);
    const cor_c = cor_base.add(coronoid_tip).mul(0.5);
    const cor_dir = coronoid_tip.sub(cor_base);
    const cor_len = @sqrt(cor_dir.dot(cor_dir));
    const cf = bs.makeFrame(cor_dir, Vec3.init(0, 0, 1));
    const cor_half = Vec3.init(0.0021 * sc, cor_len * 0.48, 0.0082 * sc);

    // Deep, crisp U-shaped Mandibular (Sigmoid) Notch cutter cleanly between coronoid tip & condylar neck!
    const notch_y = d.tmj_y + 0.0005 * sc;
    const notch_z = d.tmj_z + 0.0118 * sc;
    const notch_a = Vec3.init(cor_x - 0.016 * sc, notch_y, notch_z);
    const notch_b = Vec3.init(d.tmj_x + 0.016 * sc, notch_y, notch_z);

    // Gentle concave anterior ramus border scoop right in front of the coronoid base (authentic graceful S-sweep!)
    const ant_y = d.y_mouth + 0.008 * sc;
    const ant_z = d.gonial_z + 0.036 * sc;
    const ant_conc_a = Vec3.init(cor_x - 0.016 * sc, ant_y, ant_z);
    const ant_conc_b = Vec3.init(d.tmj_x + 0.016 * sc, ant_y, ant_z);

    return .{
        .d = d,
        .body_pts = body_pts,
        .alv_pts = alv_pts,
        .ramus_c = ramus_c,
        .ramus_ux = rf.ux,
        .ramus_uy = rf.uy,
        .ramus_uz = rf.uz,
        .ramus_half = ramus_half,
        .cor_c = cor_c,
        .cor_ux = cf.ux,
        .cor_uy = cf.uy,
        .cor_uz = cf.uz,
        .cor_half = cor_half,
        .coronoid_tip = coronoid_tip,
        .ramus_post_bot = ramus_post_bot,
        .condyle_neck_bot = condyle_neck_bot,
        .condyle_c = condyle_c,
        .notch_a = notch_a,
        .notch_b = notch_b,
        .ant_conc_a = ant_conc_a,
        .ant_conc_b = ant_conc_b,
    };
}

fn evalMandible(c: MandibleCtx, p_in: Vec3) f32 {
    const d = c.d;
    const sc = d.scale_f;
    const p = Vec3.init(@abs(p_in.x), p_in.y, p_in.z);

    // 1. Hollow U-Shaped Mandibular Body (smooth continuous sweep from chin to obtuse gonial angle!)
    var d_body: f32 = 1e6;
    for (0..4) |i| {
        const t0 = @as(f32, @floatFromInt(i)) / 4.0;
        const t1 = @as(f32, @floatFromInt(i + 1)) / 4.0;
        const mid_p = c.body_pts[i].add(c.body_pts[i + 1]).mul(0.5);
        const flat_ax = Vec3.init(mid_p.x, 0, mid_p.z - d.gonial_z).norm();
        const r_h0 = lerp(0.0106, 0.0086, t0) * sc;
        const r_h1 = lerp(0.0106, 0.0086, t1) * sc;
        const r_t0 = lerp(0.0052, 0.0042, t0) * sc;
        const r_t1 = lerp(0.0052, 0.0042, t1) * sc;
        const seg = bs.sdFlatCapsule(p, c.body_pts[i], c.body_pts[i + 1], flat_ax, r_h0, r_h1, r_t0, r_t1);
        d_body = bs.smin(d_body, seg, 0.005 * sc);
    }

    // Mandibular alveolar process supporting lower teeth roots
    var d_alv: f32 = 1e6;
    for (0..4) |i| {
        const seg = bs.sdFlatCapsule(
            p,
            c.alv_pts[i],
            c.alv_pts[i + 1],
            Vec3.init(0, 1, 0),
            0.0046 * sc,
            0.0052 * sc,
            0.0050 * sc,
            0.0048 * sc,
        );
        d_alv = @min(d_alv, seg);
    }
    var res = bs.smin(d_body, d_alv, 0.0045 * sc);

    // 2. Sculpted Triangular Mental Protuberance (Chin) & Mental Tubercles (smooth unbroken symphysis!)
    const mt_x = (0.0080 + 0.0045 * d.sex) * sc * (1.0 - 0.16 * d.st);
    const chin_p0 = Vec3.init(0, d.y_chin + 0.0108 * sc, d.chin_z + 0.0016 * sc);
    const chin_p1 = Vec3.init(mt_x, d.y_chin + 0.0102 * sc, d.chin_z - 0.0018 * sc);
    const d_chin = bs.sdRoundCone(p, chin_p0, chin_p1, (0.0056 + 0.0014 * d.sex) * sc, (0.0048 + 0.0012 * d.sex) * sc);
    res = bs.smin(res, d_chin, 0.0072 * sc);

    // 3. 100% SOLID Inclined Flat Ascending Ramus + Seamless Coronoid Process (ZERO lower-front step!)
    const d_ramus_box = bs.sdBoxFrame(p, c.ramus_c, c.ramus_ux, c.ramus_uy, c.ramus_uz, c.ramus_half, 0.0036 * sc);

    // Tapered solid coronoid blade rising smoothly into sharp triangular apex
    const rel_cor = p.sub(c.cor_c);
    const cor_y_frac = bs.smoothstep(-c.cor_half.y, c.cor_half.y, rel_cor.dot(c.cor_uy));
    const cor_z_taper = 1.0 + 1.05 * cor_y_frac;
    const lp_cor = Vec3.init(rel_cor.dot(c.cor_ux), rel_cor.dot(c.cor_uy), rel_cor.dot(c.cor_uz) * cor_z_taper);
    const d_cor_blade = bs.sdRoundBox(lp_cor, Vec3{}, c.cor_half, 0.0018 * sc) * 0.78;

    // Posterior ramus border curving smoothly around the obtuse gonial angle
    const d_post_border = bs.sdRoundCone(p, c.ramus_post_bot, c.condyle_neck_bot, (0.0048 + 0.0012 * d.sex) * sc, 0.0034 * sc);

    // Solid retromolar bridge seamlessly fusing the anterior ramus into the posterior molar body
    const d_retromolar = bs.sdFlatCapsule(
        p,
        c.alv_pts[4],
        c.body_pts[3].add(Vec3.init(0, 0.008 * sc, 0)),
        Vec3.init(1, 0, 0),
        0.0090 * sc,
        0.0095 * sc,
        0.0038 * sc,
        0.0036 * sc,
    );

    const d_ramus = bs.smin(
        d_ramus_box,
        bs.smin(d_cor_blade, @min(d_post_border, d_retromolar), 0.0040 * sc),
        0.0048 * sc,
    );
    res = bs.smin(res, d_ramus, 0.0085 * sc);

    // 4. Slender Condylar Neck & Transversely-Oval Mandibular Condyle Head (seats cleanly inside TMJ fossa!)
    const d_neck = bs.sdRoundCone(p, c.condyle_neck_bot, c.condyle_c, 0.0034 * sc, 0.0030 * sc);
    const d_condyle = bs.sdEllipsoid(p, c.condyle_c, Vec3.init(0.0078 * sc, 0.0039 * sc, 0.0042 * sc));
    res = bs.smin(res, bs.smin(d_neck, d_condyle, 0.0020 * sc), 0.0030 * sc);

    // 5. SUBTRACTIONS: Deep U-Shaped Mandibular Notch, Concave Anterior Ramus Curve, Mentolabial Sulcus, Mental Foramina
    // Deep crisp U-shaped mandibular (sigmoid) notch cleanly separating coronoid process & condylar process
    const d_notch = bs.sdCapsule(p, c.notch_a, c.notch_b, 0.0090 * sc);
    res = bs.sdSub(res, d_notch, 0.0020 * sc);

    // Subtle concave sweep along front of coronoid base above the 2nd molar
    const d_ant_scoop = bs.sdCapsule(p, c.ant_conc_a, c.ant_conc_b, 0.0095 * sc);
    res = bs.sdSub(res, d_ant_scoop, 0.0032 * sc);

    // Sub-labial concavity (mentolabial sulcus) between lower incisor alveolar border and chin prominence
    const d_sublabial = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_chin + 0.0225 * sc, d.chin_z + 0.0075 * sc),
        Vec3.init(0.020 * sc, 0.0056 * sc, 0.0072 * sc),
    );
    res = bs.sdSub(res, d_sublabial, 0.0035 * sc);

    // Clean small circular Bilateral Mental Foramina on lateral body below 2nd premolar
    const d_mforamen = bs.sdCapsule(
        p,
        Vec3.init(d.arch_w_lo * 0.78, d.y_chin + 0.0180 * sc, d.chin_z - 0.015 * sc),
        Vec3.init(d.arch_w_lo * 1.06, d.y_chin + 0.0180 * sc, d.chin_z - 0.011 * sc),
        0.0017 * sc,
    );
    res = bs.sdSub(res, d_mforamen, 0.0012 * sc);

    // Clean flat lower-chin trim
    const d_floor = bs.sdPlane(p, Vec3.init(0, d.y_chin + 0.0048 * sc, 0), Vec3.init(0, -1, 0));
    res = bs.smax(res, d_floor, 0.0032 * sc);

    return res;
}

// =============================================================================
// 3. INDIVIDUAL SCULPTED UPPER & LOWER DENTAL ARCHES (28 PERMANENT TEETH!)
// =============================================================================

fn makeDentalArchCtx(d: SkullDims, is_upper: bool) DentalArchCtx {
    const sc = d.scale_f;
    const arch_w = if (is_upper) d.arch_w_up else d.arch_w_lo;
    const arch_len = if (is_upper) d.arch_len_up else d.arch_len_lo;
    const z_front = if (is_upper) d.z_inc_up else d.z_inc_lo;

    // 7 permanent teeth per quadrant: I1, I2, C, P1, P2, M1, M2
    const up_hw = [7]f32{ 0.0040, 0.0032, 0.0036, 0.0034, 0.0033, 0.0047, 0.0043 };
    const lo_hw = [7]f32{ 0.0027, 0.0029, 0.0033, 0.0034, 0.0034, 0.0048, 0.0044 };
    const up_hh = [7]f32{ 0.0070, 0.0064, 0.0071, 0.0060, 0.0056, 0.0054, 0.0051 };
    const lo_hh = [7]f32{ 0.0064, 0.0064, 0.0069, 0.0060, 0.0057, 0.0054, 0.0051 };
    const up_ht = [7]f32{ 0.0026, 0.0025, 0.0032, 0.0037, 0.0038, 0.0046, 0.0044 };
    const lo_ht = [7]f32{ 0.0024, 0.0024, 0.0030, 0.0035, 0.0036, 0.0045, 0.0043 };

    const hw_arr = if (is_upper) up_hw else lo_hw;
    const hh_arr = if (is_upper) up_hh else lo_hh;
    const ht_arr = if (is_upper) up_ht else lo_ht;

    var teeth: [7]ToothDef = undefined;
    var acc_s: f32 = 0.0002 * sc;
    for (0..7) |i| {
        const tw = hw_arr[i] * sc * (1.0 - 0.04 * d.st);
        const th = hh_arr[i] * sc;
        const tt = ht_arr[i] * sc;
        const r = 0.0014 * sc;

        const center_s = acc_s + tw;
        acc_s += tw * 2.03;
        const u = dentalArchAtArcLen(center_s, arch_w, arch_len, z_front);
        const ap = dentalArchPt(u, arch_w, arch_len, z_front);

        const spee = (0.0026 * u * u - 0.0006 * u) * sc;
        // Authentic slight overbite: upper incisors overlap ~1.8mm in front of lower incisors, tight molar occlusion!
        const bite_y = if (is_upper)
            d.y_mouth - 0.0014 * sc + spee + (if (i == 1) @as(f32, 0.0005) * sc else 0.0) - (if (i == 2) @as(f32, 0.0005) * sc else 0.0)
        else
            d.y_mouth + (if (i < 3) @as(f32, 0.0009) * sc else -0.0004 * sc) + spee;

        const cy_tooth = if (is_upper) bite_y + th else bite_y - th;

        const tilt: f32 = if (i < 2) (if (is_upper) @as(f32, 0.12) else @as(f32, 0.07)) else 0.02;
        const ux = Vec3.init(ap.tx, 0, ap.tz).norm();
        const uz_raw = Vec3.init(ap.nx, if (is_upper) -tilt else tilt, ap.nz).norm();
        const uy = uz_raw.cross(ux).norm();
        const uz = ux.cross(uy).norm();

        const c_pos = Vec3.init(ap.x - ap.nx * tt * 0.82, cy_tooth, ap.z - ap.nz * tt * 0.82);
        teeth[i] = .{
            .center = c_pos,
            .ux = ux,
            .uy = uy,
            .uz = uz,
            .half = Vec3.init(@max(tw - r, 0.0006), @max(th - r, 0.0015), @max(tt - r, 0.0006)),
            .round_r = r,
            .is_upper = is_upper,
            .is_canine = (i == 2),
            .is_molar = (i >= 5),
        };
    }
    return .{ .teeth = teeth, .is_upper = is_upper };
}

fn evalDentalArch(c: DentalArchCtx, p_in: Vec3) f32 {
    const p = Vec3.init(@abs(p_in.x), p_in.y, p_in.z);
    var res: f32 = 1e6;
    for (c.teeth) |t| {
        const rel = p.sub(t.center);
        const lx = rel.dot(t.ux);
        const ly = rel.dot(t.uy);
        const lz = rel.dot(t.uz);

        const tot_h = t.half.y + t.round_r;
        const v_bite = std.math.clamp((if (t.is_upper) -ly else ly) / @max(tot_h, 1e-4), -1.0, 1.0);

        const cerv_scale = 1.0 + 0.18 * bs.smoothstep(0.10, -0.85, v_bite);
        const cusp_scale = if (t.is_canine) (1.0 + 0.36 * bs.smoothstep(0.42, 1.0, v_bite)) else 1.0;
        const thick_scale = if (t.is_molar) 1.0 else (1.0 + 0.42 * bs.smoothstep(0.15, 1.0, v_bite));
        const tot_w = t.half.x + t.round_r;
        const u_norm = std.math.clamp(lx / @max(tot_w, 1e-4), -1.0, 1.0);
        const labial_curve = 0.00072 * u_norm * u_norm;

        const lp = Vec3.init(lx * cerv_scale * cusp_scale, ly, (lz + labial_curve) * thick_scale);
        const d_tooth = bs.sdRoundBox(lp, Vec3{}, t.half, t.round_r) * 0.86;
        res = @min(res, d_tooth);
    }
    return res;
}

// =============================================================================
// 4. MASTER BUILD ENTRYPOINT + INVISIBLE L5 SKIN-WRAP COLLISION PROXIES
// =============================================================================

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const d = SkullDims.fromSpec(sp);
    const sc = d.scale_f;

    const cr_ctx = makeCraniumCtx(d);
    const md_ctx = makeMandibleCtx(d);

    // Export exact cortical osteology anchors for L2 head & neck muscles!
    if (anchors) |anc| {
        const occ_lift = 0.024 * d.st * sc;
        const inion_l = Vec3.init(0, d.y_eye - 0.026 * sc + occ_lift, d.z_occ_back + 0.008 * sc);
        anc.inion = atlas.pt(.head, inion_l);
        anc.chin_menton = atlas.pt(.head, Vec3.init(0, d.y_chin + 0.009 * sc, d.chin_z));
        // Hyoid sits high at C3-C4 (~10mm below menton) to form the crisp ~105 deg cervicomental throat corner!
        anc.hyoid = atlas.pt(.neck, Vec3.init(0, sp.y_chin - (0.010 - 0.003 * d.st) * d.k, sp.neck_rz * 0.54));

        for ([2]f32{ 1.0, -1.0 }) |side| {
            const si = ba.sideIdx(side);
            anc.mastoid[si] = atlas.pt(.head, Vec3.init(side * d.mast_x, d.mast_y - 0.002 * sc, d.mast_z + 0.002 * sc));
            anc.coronoid_mandible[si] = atlas.pt(.head, Vec3.init(side * md_ctx.coronoid_tip.x, md_ctx.coronoid_tip.y, md_ctx.coronoid_tip.z));
            anc.gonial_angle[si] = atlas.pt(.head, Vec3.init(side * d.gonial_x, d.gonial_y, d.gonial_z));
            anc.mandible_body_lat[si] = atlas.pt(.head, Vec3.init(side * md_ctx.body_pts[3].x, md_ctx.body_pts[3].y, md_ctx.body_pts[3].z));

            for (0..4) |zi| {
                const zp = cr_ctx.zyg_pts[zi];
                anc.zygomatic_arch[si][zi] = atlas.pt(.head, Vec3.init(side * zp.x, zp.y, zp.z));
            }
            // Superior nuchal line sweeping from Inion -> actual Mastoid base (never wider than mastoid on anime!)
            const nuchal_lat = Vec3.init(d.mast_x * 0.96, @max(d.mast_y + 0.008 * sc, inion_l.y - 0.006 * sc), lerp(inion_l.z, d.mast_z, 0.82));
            for (0..5) |ni| {
                const t = @as(f32, @floatFromInt(ni)) / 4.0;
                const p_n = Vec3.init(
                    side * lerp(0.003 * sc, nuchal_lat.x, t),
                    lerp(inion_l.y, nuchal_lat.y, t) + 0.0025 * sc * @sin(t * std.math.pi),
                    lerp(inion_l.z, nuchal_lat.z, t) - 0.0035 * sc * @sin(t * std.math.pi),
                );
                anc.superior_nuchal_line[si][ni] = atlas.pt(.head, p_n);
            }
            // Curved superior temporal line arching over temporal fossa from frontal process -> supramastoid crest
            const tl_pts = [5]Vec3{
                Vec3.init(d.zyg_w * 0.80, d.y_eye + d.orb_h * 0.92, d.z_face - 0.022 * sc),
                Vec3.init(d.cr_w * 0.90, d.y_eye + d.h_upper * 0.36, d.z_face - 0.044 * sc),
                Vec3.init(d.cr_w * 0.94, d.y_eye + d.h_upper * 0.44, d.eam_z + 0.012 * sc),
                Vec3.init(d.cr_w * 0.88, d.y_eye + d.h_upper * 0.24, d.eam_z - 0.024 * sc),
                Vec3.init(d.cr_w * 0.78, d.y_eye - d.orb_h * 0.76, d.mast_z - 0.010 * sc),
            };
            for (0..5) |ti| {
                anc.temporal_line[si][ti] = atlas.pt(.head, Vec3.init(side * tl_pts[ti].x, tl_pts[ti].y, tl_pts[ti].z));
            }
        }
    }

    // -------------------------------------------------------------------------
    // A. Invisible L5 Skin-Wrap Collision Proxies (`b_cranium`, `b_mandible`, bilateral `b_zygomatic_arch`)
    // -------------------------------------------------------------------------
    {
        const cy = sp.headCenterY();
        const hw_p = d.cr_w * 0.96;
        const hh_p = d.hh * 0.90;
        const c_pts = [_]Vec3{
            atlas.pt(.head, Vec3.init(0, cy - hh_p * 0.24, d.z_occ_back + d.hd * 0.46)),
            atlas.pt(.head, Vec3.init(0, cy + hh_p * 0.16, d.z_occ_back + d.hd * 0.55)),
            atlas.pt(.head, Vec3.init(0, cy + hh_p * 0.46, 0.0)),
            atlas.pt(.head, Vec3.init(0, cy + hh_p * 0.38, d.z_face * 0.46)),
            atlas.pt(.head, Vec3.init(0, d.y_eye + d.orb_h + 0.005 * sc, d.z_face * 0.82)),
        };
        const c_ru = [_]f32{ hw_p * 0.66, hw_p * 0.94, hw_p * 0.98, hw_p * 0.88, hw_p * 0.72 };
        const c_rv = [_]f32{ hh_p * 0.36, hh_p * 0.58, hh_p * 0.60, hh_p * 0.50, hh_p * 0.30 };
        try bs.addBoneProxy(scene, "b_cranium", &c_pts, &c_ru, &c_rv, Vec3.init(0, 1, 0));

        const m_pts = [_]Vec3{
            atlas.pt(.head, Vec3.init(-d.gonial_x, d.gonial_y, d.gonial_z)),
            atlas.pt(.head, Vec3.init(-d.arch_w_lo * 0.95, d.y_chin + 0.018 * sc, d.chin_z - 0.022 * sc)),
            atlas.pt(.head, Vec3.init(0, d.y_chin + 0.012 * sc, d.chin_z)),
            atlas.pt(.head, Vec3.init(d.arch_w_lo * 0.95, d.y_chin + 0.018 * sc, d.chin_z - 0.022 * sc)),
            atlas.pt(.head, Vec3.init(d.gonial_x, d.gonial_y, d.gonial_z)),
        };
        const m_ru = [_]f32{ 0.010 * sc, 0.011 * sc, 0.012 * sc, 0.011 * sc, 0.010 * sc };
        const m_rv = [_]f32{ 0.007 * sc, 0.008 * sc, 0.008 * sc, 0.008 * sc, 0.007 * sc };
        try bs.addBoneProxy(scene, "b_mandible", &m_pts, &m_ru, &m_rv, Vec3.init(0, 1, 0));

        for ([2]f32{ 1.0, -1.0 }) |side| {
            const name = if (side > 0) "b_zygomatic_arch_l" else "b_zygomatic_arch_r";
            const z_pts = [_]Vec3{
                atlas.pt(.head, Vec3.init(side * d.zyg_w * 0.85, d.y_eye - d.orb_h * 1.14, d.z_face - 0.022 * sc)),
                atlas.pt(.head, Vec3.init(side * d.zyg_w * 0.97, d.y_eye - d.orb_h * 1.14, d.z_face - 0.046 * sc)),
                atlas.pt(.head, Vec3.init(side * d.zyg_w * 0.86, d.y_eye - d.orb_h * 0.88, d.eam_z)),
            };
            const z_ru = [_]f32{ 0.007 * sc, 0.006 * sc, 0.006 * sc };
            const z_rv = [_]f32{ 0.006 * sc, 0.005 * sc, 0.005 * sc };
            try bs.addBoneProxy(scene, name, &z_pts, &z_ru, &z_rv, Vec3.init(0, 1, 0));
        }
    }

    const xformFn = struct {
        fn run(a: *const LandmarkAtlas, p: Vec3) Vec3 {
            return a.pt(.head, p);
        }
    }.run;

    // -------------------------------------------------------------------------
    // B. Mesh 1: Cranium & Facial Skeleton (56 x 60 x 58 Pure-Quad Surface Nets)
    // -------------------------------------------------------------------------
    {
        const pad = 0.011 * sc;
        const bmin = Vec3.init(-@max(d.cr_w, d.zyg_w) - pad, @min(d.occ_y, d.mast_y) - 0.008 * sc, d.z_occ_back - pad);
        const bmax = Vec3.init(@max(d.cr_w, d.zyg_w) + pad, d.y_crown + 0.004 * sc, d.z_face + 0.016 * sc);
        try bs.extractSdfMesh(mesh.gpa, mesh, bmin, bmax, 56, 60, 58, cr_ctx, evalCranium, atlas, xformFn, 2, false, .bone);
    }

    // -------------------------------------------------------------------------
    // C. Mesh 2: Articulated Mandible (46 x 40 x 44 Pure-Quad Surface Nets)
    // -------------------------------------------------------------------------
    {
        const pad = 0.009 * sc;
        const mx = @max(d.tmj_x, d.gonial_x) + 0.012 * sc;
        const bmin = Vec3.init(-mx, d.y_chin - 0.004 * sc, d.tmj_z - 0.014 * sc);
        const bmax = Vec3.init(mx, d.tmj_y + 0.012 * sc, d.chin_z + 0.012 * sc + pad * 0.4);
        try bs.extractSdfMesh(mesh.gpa, mesh, bmin, bmax, 46, 40, 44, md_ctx, evalMandible, atlas, xformFn, 2, false, .bone);
    }

    // -------------------------------------------------------------------------
    // D. Mesh 3 & 4: High-Resolution Upper & Lower Dental Arches (28 Sculpted Teeth!)
    // -------------------------------------------------------------------------
    {
        const up_ctx = makeDentalArchCtx(d, true);
        const pad = 0.006 * sc;
        const bmin_u = Vec3.init(-d.arch_w_up - pad, d.y_mouth - 0.006 * sc, d.z_inc_up - d.arch_len_up - 0.010 * sc);
        const bmax_u = Vec3.init(d.arch_w_up + pad, d.y_mouth + 0.016 * sc, d.z_inc_up + pad);
        try bs.extractSdfMesh(mesh.gpa, mesh, bmin_u, bmax_u, 46, 18, 40, up_ctx, evalDentalArch, atlas, xformFn, 1, false, .bone);

        const lo_ctx = makeDentalArchCtx(d, false);
        const bmin_l = Vec3.init(-d.arch_w_lo - pad, d.y_mouth - 0.016 * sc, d.z_inc_lo - d.arch_len_lo - 0.010 * sc);
        const bmax_l = Vec3.init(d.arch_w_lo + pad, d.y_mouth + 0.006 * sc, d.z_inc_lo + pad);
        try bs.extractSdfMesh(mesh.gpa, mesh, bmin_l, bmax_l, 44, 18, 38, lo_ctx, evalDentalArch, atlas, xformFn, 1, false, .bone);
    }
}
