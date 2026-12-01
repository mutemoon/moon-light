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
/// `arch_exp` controls anterior squareness (~0.83 broader male U-arch, ~0.96 tapered female parabolic arch).
fn dentalArchPt(u: f32, arch_w: f32, arch_len: f32, z_front: f32, arch_exp: f32) ArchSample {
    const a_max: f32 = 1.50;
    const a = u * a_max;
    const sa = @sin(a);
    const ca = @cos(a);
    const x = arch_w * std.math.pow(f32, @max(sa, 1e-6), arch_exp);
    const z = z_front - arch_len * (1.0 - ca);

    const eps: f32 = 0.002;
    const ub = @min(1.0, u + eps);
    const ua = @max(0.0, u - eps);
    const ab = ub * a_max;
    const aa = ua * a_max;
    const xb = arch_w * std.math.pow(f32, @max(@sin(ab), 1e-6), arch_exp);
    const xa = arch_w * std.math.pow(f32, @max(@sin(aa), 1e-6), arch_exp);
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
fn dentalArchAtArcLen(target_s: f32, arch_w: f32, arch_len: f32, z_front: f32, arch_exp: f32) f32 {
    const steps: usize = 96;
    var acc_s: f32 = 0.0;
    var prev = dentalArchPt(0.0, arch_w, arch_len, z_front, arch_exp);
    for (1..steps + 1) |i| {
        const u = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        const cur = dentalArchPt(u, arch_w, arch_len, z_front, arch_exp);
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
    arch_exp: f32,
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

        // Neurocranium sits inside ~5.5-6mm of scalp on every axis: bony g-op ≈ head_len - 12mm (176 F / 189 M),
        // eu-eu ≈ head_breadth - 11mm (137 F / 145 M) — ANSUR `head_*` are SKIN measurements.
        const real_w0 = 1.0 - st;
        const scalp = 0.0058 * k * real_w0;
        const cr_w = hw * lerp(0.868, 0.855, st);
        const z_face = lerp(0.002, 0.006, st) + hd * lerp(0.812, 0.720, st) - scalp;
        const z_occ_back = lerp(0.001, 0.006, st) - hd * lerp(0.946, 0.790, st) + scalp;

        // Orbital opening ~38x33.5mm F / ~40x34mm M (Howells), rounded-quadrilateral margin
        const eye_x = lerp(sp.eye_x * 0.942, sp.eye_x * 0.935, st);
        const orb_w = lerp((0.0186 + 0.0010 * sex) * scale_f, 0.0200 * scale_f, st * 0.60);
        const orb_h = lerp((0.0170 - 0.0004 * sex) * scale_f, 0.0176 * scale_f, st * 0.60);

        // Bony bizygomatic ≈ skin bizygomatic - 12mm (123 F / 133 M)
        const zyg_w = hw * lerp(lerp(0.807, 0.823, sex), 0.745, st);

        // Frankfort horizontal plane: EAM (porion) level with orbitale
        const tmj_y = y_eye - orb_h * lerp(1.06, 0.88, st);

        // Cross-bone skull-cervical contract: basion / occipital condyles; C1 docks right below (`thorax.zig` reads `basionY`).
        // Known gap: real basion sits ~25-29mm below porion (~64mm F / ~70mm M above menton); raising it here lengthens the
        // cervical column and the neck skin/muscles must be re-fitted first (male poke 9.6 -> 12.9mm when tried).
        const occ_y = sp.y_chin + sp.head_h * lerp(0.220, 0.230, st);
        const occ_z = (-0.022 + 0.008 * st) * k;

        const tmj_x = zyg_w * lerp(0.835, 0.720, st);
        const eam_z = occ_z + lerp(0.0038, 0.0030, st) * k;
        const tmj_z = eam_z + 0.0132 * scale_f; // immediately anterior to EAM

        // Sculpted conical mastoid process immediately behind & below ear canal. Bimastoid breadth ~9.6cm F / ~10.6cm M
        // (~0.70-0.74 of bony cranial breadth). Stylized necks keep the REAL neck-to-bimastoid ratio (neck_rx ≈ 0.87·mast_x)
        // instead of collapsing the skull base onto the neck, so the SCM still forms its V.
        const mast_x = lerp(cr_w * lerp(0.752, 0.795, sex), sp.neck_rx * 1.15, st);
        const mast_y = tmj_y - lerp(lerp(0.0240, 0.0298, sex), 0.0145, st) * scale_f;
        const mast_z = eam_z - lerp(0.0138, 0.0088, st) * scale_f;

        // Dental arches & lower face (male broader U-arch, female narrower parabolic arch; compact dainty arch on anime!)
        const arch_exp = lerp(0.95, 0.83, sex * (1.0 - 0.5 * st));
        const arch_w_up = (0.0272 + 0.0028 * sex) * scale_f * (1.0 - 0.20 * st);
        const arch_len_up = (0.0440 + 0.0012 * sex) * scale_f * (1.0 - 0.18 * st);
        const z_inc_up = z_face - lerp(0.0078, 0.0068, st) * scale_f;

        const arch_w_lo = arch_w_up - 0.0018 * scale_f;
        const arch_len_lo = arch_len_up - 0.0024 * scale_f;
        const z_inc_lo = z_inc_up - 0.0024 * scale_f;

        // Dimorphic mandibular gonion (aligns naturally with C2-C3 in lateral view!):
        //   Male: lower, broader, slightly everted, more vertical posterior ramus (~114-118 deg)
        //   Female: higher, narrower, softer, more obtuse gonial angle (~126-132 deg)
        //   Anime: gentle +5.5mm chin lift preserves full lower alveolar room (ZERO lower-tooth / jaw Z-fighting!)
        const y_chin_b = y_chin + 0.0055 * st;
        // Bigonial ~90mm F / ~100mm M
        const gonial_x = hw * lerp(0.568, 0.445, st) * (0.91 + 0.04 * sex) * (0.88 + 0.14 * sp.jaw_taper) * std.math.clamp(sp.bone_params.jaw_width, 0.70, 1.30);
        const gonial_y = y_chin_b + lerp(lerp(0.0335, 0.0250, sex), 0.0245, st) * scale_f;
        const gonial_z = tmj_z + lerp(lerp(0.0130, 0.0038, sex), 0.0135, st) * scale_f;
        const chin_z = z_inc_lo - (0.0052 - 0.0024 * sex + 0.0016 * st) * scale_f;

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
            .arch_exp = arch_exp,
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
    zyg_pts: [5]Vec3,
    tl_pts: [5]Vec3,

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

    nasal_c: Vec3,
    nasal_ux: Vec3,
    nasal_uy: Vec3,
    nasal_uz: Vec3,
    nasal_half: Vec3,

    oc_c: Vec3,
    oc_ux: Vec3,
    oc_uy: Vec3,
    oc_uz: Vec3,
    oc_rad: Vec3,
};

fn makeCraniumCtx(d: SkullDims) CraniumCtx {
    const sc = d.scale_f;

    // Seamless tapering orbital pyramid frame:
    // Male: slightly broader rectangular sockets (~7 deg yaw, ~5.5 deg roll, crisper corners)
    // Female: rounder taller sockets with sharper thin supraorbital edges
    const yaw_o: f32 = 0.14;
    // Orbital opening slopes down laterally ~8-10 deg (lateral margin lower than the medial)
    const roll_o: f32 = lerp(-0.150, -0.165, d.sex);
    const cy = @cos(yaw_o);
    const sy = @sin(yaw_o);
    const cr = @cos(roll_o);
    const sr = @sin(roll_o);
    const orb_ux = Vec3.init(cy * cr, sr, -sy * cr).norm();
    const orb_uy = Vec3.init(-cy * sr, cr, sy * sr).norm();
    const orb_uz = orb_ux.cross(orb_uy).norm();

    const orb_front_c = Vec3.init(d.eye_x, d.y_eye - 0.0004 * sc, d.z_face + 0.0022 * sc);
    const orb_depth = 0.052 * sc;
    // Rounded-quadrilateral margin: corner radius ~45-55% of the half-height (never a slot or a drawer)
    const orb_r = lerp(0.0092, 0.0080, d.sex * (1.0 - 0.5 * d.st)) * sc;
    const orb_half_xy = [2]f32{
        @max(d.orb_w * 1.04 - orb_r, 0.0045),
        @max(d.orb_h * 1.04 - orb_r, 0.0040),
    };

    // Maxillary alveolar ridge waypoints cleanly above upper tooth crowns
    var alv_pts: [6]Vec3 = undefined;
    const alv_y_base = d.y_mouth + lerp(0.0126, 0.0106, d.st) * sc;
    for (0..6) |i| {
        const u = @as(f32, @floatFromInt(i)) / 5.0;
        const ap = dentalArchPt(u, d.arch_w_up * 0.94, d.arch_len_up, d.z_inc_up - 0.0028 * sc, d.arch_exp);
        const y_cur = alv_y_base + 0.0028 * u * u * sc;
        alv_pts[i] = Vec3.init(ap.x, y_cur, ap.z);
    }

    // 5-point anatomical Zygomatic Arch: sleek organic sweep from integrated malar body -> gently arched ribbon -> tucked supramastoid root
    const z_malar_back = d.z_face - 0.022 * sc;
    const zyg_pts = [5]Vec3{
        Vec3.init(d.zyg_w * 0.82, d.y_eye - d.orb_h * 1.00, z_malar_back),
        Vec3.init(d.zyg_w * 0.925, d.y_eye - d.orb_h * 1.03, lerp(z_malar_back, d.tmj_z, 0.34)),
        Vec3.init(d.zyg_w * lerp(0.970, 0.940, d.st), d.y_eye - d.orb_h * 0.93, lerp(z_malar_back, d.tmj_z, 0.68)),
        Vec3.init(d.zyg_w * lerp(0.915, 0.815, d.st), d.y_eye - d.orb_h * 0.84, d.tmj_z + 0.003 * sc),
        Vec3.init(d.zyg_w * lerp(0.815, 0.690, d.st), d.y_eye - d.orb_h * 0.80, d.eam_z - 0.002 * sc),
    };

    // Anatomical Superior Temporal Line landmarks (exported to L2 temporalis & smoothly tucked into cranial wall posteriorly)
    const tl_pts = [5]Vec3{
        Vec3.init(d.eye_x + d.orb_w * 0.96, d.y_eye + d.orb_h * 0.94, d.z_face - 0.0165 * sc),
        Vec3.init(d.cr_w * 0.86, d.y_eye + d.h_upper * 0.34, d.z_face - 0.039 * sc),
        Vec3.init(d.cr_w * 0.93, d.y_eye + d.h_upper * 0.44, d.eam_z + 0.014 * sc),
        Vec3.init(d.cr_w * 0.87, d.y_eye + d.h_upper * 0.25, d.eam_z - 0.024 * sc),
        Vec3.init(d.cr_w * lerp(0.75, 0.56, d.st), d.y_eye - d.orb_h * lerp(0.78, 0.64, d.st), d.mast_z - lerp(0.010, 0.004, d.st) * sc),
    };

    // Subtle flat-concave Temporal Fossa sculpting authentic anterior/lateral temple plane break (gentler on anime!)
    const tf_frame = bs.makeFrame(Vec3.init(0.11, 0.99, -0.09), Vec3.init(0, 0, 1));
    const tf_c = Vec3.init(d.cr_w * lerp(1.225, 1.32, d.st), d.y_eye + 0.015 * sc, lerp(d.z_face - 0.052 * sc, d.eam_z + 0.024 * sc, 0.35));
    const tf_rad = Vec3.init(0.0245 * sc, 0.041 * sc, 0.044 * sc);

    // Smooth organic anterolateral Malar (Zygomatic Body) contour: stronger angular cheek plane in male, sleek & graceful in female!
    const malar_dir = Vec3.init(-0.14, 0.97, 0.18).norm();
    const malar_frame = bs.makeFrame(malar_dir, Vec3.init(0.56, 0.0, 0.83));
    const orb_lat_x = d.eye_x + d.orb_w;
    const malar_c = Vec3.init(lerp(orb_lat_x * 0.88, d.zyg_w * 0.80, 0.44), d.y_eye - d.orb_h * 0.96, d.z_face - 0.0185 * sc);
    const malar_rad = Vec3.init((0.0098 + 0.0018 * d.sex) * sc, (0.0102 + 0.0016 * d.sex) * sc, (0.0084 + 0.0008 * d.sex) * sc);

    // Nasal bones ~18-22mm (nasion -> rhinion) so the piriform aperture keeps its full ~30mm height below
    const nasion_p = Vec3.init(0, d.y_eye + 0.0056 * sc, d.z_face - 0.0038 * sc);
    const rhinion_p = Vec3.init(0, d.y_nose + 0.0190 * sc, d.z_face + (0.0050 + 0.0008 * d.sex) * sc);
    const nasal_axis = rhinion_p.sub(nasion_p).norm();
    const nasal_frame = bs.makeFrame(nasal_axis, Vec3.init(0.68, 0.0, 0.73));
    const nasal_c = nasion_p.add(rhinion_p).mul(0.5).add(Vec3.init(0.0028 * sc, 0.0, -0.0020 * sc));
    const nasal_len = @sqrt(rhinion_p.sub(nasion_p).dot(rhinion_p.sub(nasion_p)));
    const nasal_half = Vec3.init(0.0038 * sc, nasal_len * 0.50, 0.0014 * sc);

    // Paired Occipital Condyles docking directly into C1 Atlas superior articular facets (`thorax.zig` lm_x = 0.0140*k*male_bone)!
    const male_bone = (1.0 + 0.14 * d.sex) * std.math.clamp(d.rob, 0.65, 1.50);
    const oc_frame = bs.makeFrame(Vec3.init(0, 1, 0), Vec3.init(-0.32, 0, 0.95));
    const oc_c = Vec3.init(0.0138 * d.k * male_bone, d.occ_y + 0.0064 * sc, d.occ_z + 0.0010 * d.k);
    const oc_rad = Vec3.init(0.0056 * sc, 0.0058 * sc, 0.0098 * sc);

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
        .tl_pts = tl_pts,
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
        .nasal_c = nasal_c,
        .nasal_ux = nasal_frame.ux,
        .nasal_uy = nasal_frame.uy,
        .nasal_uz = nasal_frame.uz,
        .nasal_half = nasal_half,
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
    const real_w = 1.0 - d.st;

    // =========================================================================
    // A. NEUROCRANIUM (True Ovoid Vault, Pentagonal Parietal Bosses, Dimorphic Forehead, Full Occiput)
    // =========================================================================
    // Reserve authentic ~6.5mm vertex scalp clearance so bony eye line sits near classical 50% of skull height!
    const h_upper_b = d.h_upper - lerp(0.0066, 0.0032, d.st) * sc;
    // Cranial vault vertex sits slightly posterior to ear canal (classic norma lateralis!)
    const y_vault = d.y_eye + h_upper_b * lerp(0.382, 0.348, d.st);
    const z_vault = lerp(d.z_occ_back, d.z_face, lerp(0.440, 0.422, d.sex * real_w));
    const rx_vault = d.cr_w * 0.990;
    const ry_vault = h_upper_b * lerp(0.614, 0.556, d.st);
    const rz_vault = (d.z_face - d.z_occ_back) * 0.514;

    // Anatomical pear-ovoid taper (wider posteriorly at parietal bosses, sleeker anteriorly at temples, stable bimastoid width below)
    const z_front_t = bs.smoothstep(-0.015, 0.075, p.z);
    const y_low_t = bs.smoothstep(d.y_eye + 0.015, d.y_eye - 0.048, p.y);
    const x_taper = 1.0 + 0.072 * z_front_t + lerp(0.032, 0.068, d.st) * y_low_t;
    const p_vault = Vec3.init(p.x * x_taper, p.y, p.z);
    var res = bs.sdEllipsoid(p_vault, Vec3.init(0, y_vault, z_vault), Vec3.init(rx_vault, ry_vault, rz_vault)) * 0.92;

    // Bilateral Parietal Eminences (upper-posterior bosses creating authentic pentagonal norma occipitalis & full posterosuperior curve!)
    const d_parietal = bs.sdEllipsoid(
        p,
        Vec3.init(d.cr_w * lerp(0.46, 0.36, d.st), d.y_eye + h_upper_b * lerp(0.46, 0.35, d.st), d.z_occ_back + d.hd * 0.54),
        Vec3.init(d.cr_w * lerp(0.54, 0.46, d.st), h_upper_b * lerp(0.39, 0.30, d.st), d.hd * 0.56),
    );
    res = bs.smin(res, d_parietal, 0.022 * sc);

    // Dimorphic Frontal Squama:
    //   Female: smoothly continuous vertical rounded forehead flowing directly into sharp orbital margin
    //   Male: gently oblique sloping forehead flowing seamlessly into broad superciliary arch (ZERO brow crease!)
    const frontal_z_shift = lerp(-0.0010, -0.0044, d.sex) * sc * real_w;
    const frontal_y_shift = lerp(0.30, 0.255, d.sex * real_w);
    const d_frontal = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_eye + h_upper_b * frontal_y_shift, d.z_face - d.hd * 0.380 + frontal_z_shift),
        Vec3.init(d.cr_w * 0.85, h_upper_b * lerp(0.45, 0.425, d.sex * real_w), d.hd * lerp(0.418, 0.402, d.sex * real_w)),
    );
    // Smooth integrated frontal boss fullness (recedes naturally on male for authentic oblique frontal slope!)
    const d_front_upper = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_eye + h_upper_b * lerp(lerp(0.42, 0.37, d.sex), 0.34, d.st), d.z_face - d.hd * lerp(0.368, 0.432, d.sex)),
        Vec3.init(d.cr_w * 0.67, h_upper_b * lerp(lerp(0.30, 0.25, d.sex), 0.25, d.st), d.hd * lerp(0.305, 0.265, d.sex)),
    );
    res = bs.smin(res, bs.smin(d_frontal, d_front_upper, 0.026 * sc), 0.024 * sc);

    // Full Rounded Occipital Squama / Occipital Bun posteriorly (peak opisthocranion near eye level for lush 1 HU profile!)
    const occ_lift = 0.020 * d.st * sc;
    const d_occ = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_eye - 0.001 * sc + occ_lift, d.z_occ_back + d.hd * lerp(0.395, 0.36, d.st)),
        Vec3.init(d.cr_w * lerp(0.82, 0.68, d.st), h_upper_b * lerp(0.425, 0.29, d.st), d.hd * lerp(0.468, 0.370, d.st)),
    );
    res = bs.smin(res, d_occ, 0.020 * sc);

    // Solid Temporal Squama & Petrous Base bridging vault cleanly into ear canal & supporting broad posterior cranial base!
    const d_temporal_base = bs.sdEllipsoid(
        p,
        Vec3.init(d.cr_w * lerp(0.46, 0.37, d.st), d.tmj_y - 0.001 * sc + 0.012 * d.st * sc, d.eam_z - 0.009 * sc + 0.008 * d.st * sc),
        Vec3.init(d.cr_w * lerp(0.42, 0.35, d.st), (0.023 - 0.004 * d.st) * sc, (0.034 - 0.006 * d.st) * sc),
    );
    res = bs.smin(res, d_temporal_base, 0.014 * sc);

    // Basilar Occipital & Nuchal Vault: robustly cradles Occipital Condyles & gracefully hoods C1 posterior arch in rear view!
    const d_base = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.occ_y + 0.020 * sc, d.occ_z - 0.015 * sc),
        Vec3.init(d.cr_w * lerp(0.68, 0.56, d.st), 0.0245 * sc, d.hd * lerp(0.51, 0.41, d.st)),
    );
    res = bs.smin(res, d_base, 0.016 * sc);

    // Gentle Inferior Nuchal Plane undercut below inion (leaves a clean low-curving occipital hood right over C1 posterior arch!)
    const d_nuchal_cut = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.occ_y - 0.0225 * sc, d.z_occ_back + 0.011 * sc),
        Vec3.init(d.cr_w * 0.78, 0.020 * sc, 0.042 * sc),
    );
    res = bs.sdSub(res, d_nuchal_cut, 0.012 * sc);

    // Subtle anatomical External Occipital Protuberance (Inion) + Wide Low-Relief Superior Nuchal Line (male stronger, female smooth)
    const inion_p = Vec3.init(0, d.y_eye - 0.024 * sc + occ_lift, d.z_occ_back + 0.007 * sc);
    const nuchal_mid = Vec3.init(d.cr_w * 0.42, d.y_eye - 0.023 * sc + occ_lift, d.z_occ_back + 0.024 * sc);
    const nuchal_lat = Vec3.init(d.mast_x * 1.00, d.tmj_y - 0.010 * sc + occ_lift * 0.6, d.mast_z - 0.011 * sc);
    const r_inion = (0.0032 + 0.0028 * d.sex) * sc * real_w + 0.0020 * d.st * sc;
    const r_nuch = (0.0028 + 0.0016 * d.sex) * sc * real_w + 0.0018 * d.st * sc;
    const d_nuch1 = bs.sdRoundCone(p, inion_p, nuchal_mid, r_inion, r_nuch);
    const d_nuch2 = bs.sdRoundCone(p, nuchal_mid, nuchal_lat, r_nuch, 0.0026 * sc);
    res = bs.smin(res, bs.smin(d_nuch1, d_nuch2, 0.006 * sc), 0.0095 * sc);

    // Subtle flat-concave Temporal Fossa behind lateral orbital rim & above zygomatic arch (crisp classical temple plane!)
    const d_temp_fossa = bs.sdEllipsoidFrame(p, c.tf_c, c.tf_ux, c.tf_uy, c.tf_uz, c.tf_rad);
    res = bs.sdSub(res, d_temp_fossa, 0.013 * sc);

    // Sculpted Anterior Frontal Temporal Crest curving cleanly up from lateral orbital rim to separate frontal/temporal planes!
    const tl_fade_pt = Vec3.init(d.cr_w * 0.83, d.y_eye + h_upper_b * 0.34, d.z_face - 0.038 * sc);
    const d_front_tcrest = bs.sdRoundCone(
        p,
        c.tl_pts[0],
        tl_fade_pt,
        (0.0038 + 0.0012 * d.sex) * sc,
        (0.0020 + 0.0010 * d.sex) * sc,
    );
    res = bs.smin(res, d_front_tcrest, 0.0085 * sc);

    // =========================================================================
    // B. DIMORPHIC SUPRAORBITAL MARGINS, SUPERCILIARY ARCHES & GLABELLA
    // =========================================================================
    // Male: broad seamless superciliary slope flowing smoothly up into frontal bone; Female: razor-clean delicate orbital roof!
    const brow_boost = (0.0022 * d.sex) * sc * real_w;
    const glabella_p = Vec3.init(0, d.y_eye + d.orb_h + lerp(0.0034, 0.0036, d.sex) * sc, d.z_face - 0.0008 * sc + brow_boost);
    const brow_peak_p = Vec3.init(d.eye_x * 0.84, d.y_eye + d.orb_h + lerp(0.0058, 0.0064, d.sex) * sc, d.z_face - 0.0028 * sc + brow_boost * 0.82);
    const brow_lat_p = Vec3.init(d.eye_x + d.orb_w * 0.98, d.y_eye + d.orb_h * 0.80, d.z_face - 0.0155 * sc);
    const d_brow1 = bs.sdRoundCone(p, glabella_p, brow_peak_p, (0.0040 + 0.0032 * d.sex) * sc, (0.0038 + 0.0026 * d.sex) * sc);
    const d_brow2 = bs.sdRoundCone(p, brow_peak_p, brow_lat_p, (0.0038 + 0.0024 * d.sex) * sc, (0.0042 + 0.0016 * d.sex) * sc);
    res = bs.smin(res, bs.smin(d_brow1, d_brow2, 0.006 * sc), lerp(0.010, 0.0145, d.sex) * sc);

    // Sleek sculpted Frontal Process of Zygomatic (lateral orbital pillar flowing seamlessly into malar cheek!)
    const lat_orb_mid = Vec3.init(d.eye_x + d.orb_w * 1.01, d.y_eye - d.orb_h * 0.10, d.z_face - 0.0185 * sc);
    const lat_orb_bot = Vec3.init(d.eye_x + d.orb_w * 1.01, d.y_eye - d.orb_h * 0.92, d.z_face - 0.0185 * sc);
    const d_lat_p1 = bs.sdRoundCone(p, brow_lat_p, lat_orb_mid, (0.0048 + 0.0008 * d.sex) * sc, (0.0052 + 0.0008 * d.sex) * sc);
    const d_lat_p2 = bs.sdRoundCone(p, lat_orb_mid, lat_orb_bot, (0.0052 + 0.0008 * d.sex) * sc, (0.0064 + 0.0008 * d.sex) * sc);
    res = bs.smin(res, bs.smin(d_lat_p1, d_lat_p2, 0.003 * sc), 0.0065 * sc);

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

    // Open Infratemporal Tunnel behind the zygomatic arch & below the lateral orbital wall (strictly medial to arch!)
    const d_infra_tunnel = bs.sdCapsule(
        p,
        Vec3.init(d.zyg_w * 0.66, d.y_eye - d.orb_h * 0.72, d.tmj_z + 0.020 * sc),
        Vec3.init(d.zyg_w * 0.71, d.y_eye - 0.052 * sc, d.tmj_z + 0.024 * sc),
        0.0135 * sc,
    );
    res = bs.sdSub(res, d_infra_tunnel, 0.006 * sc);

    // Nasomaxillary pillars descending from medial/infraorbital margins to anterior maxilla
    const d_max_pillar = bs.sdRoundCone(
        p,
        Vec3.init(d.eye_x * 0.60, d.y_eye - d.orb_h * 0.64, d.z_face - 0.014 * sc),
        Vec3.init(d.arch_w_up * 0.58, d.y_mouth + 0.0165 * sc, d.z_inc_up - 0.013 * sc),
        0.0152 * sc,
        0.0132 * sc,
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
        0.0040 * sc,
        0.0030 * sc,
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
    // D. ORGANIC INTEGRATED MALAR CHEEKBONES & SLEEK ARCHED ZYGOMATIC ARCHES
    // =========================================================================
    // Smooth organic malar body (integrated with orbit, ZERO boxy corner flare!)
    const d_malar = bs.sdEllipsoidFrame(p, c.malar_c, c.malar_ux, c.malar_uy, c.malar_uz, c.malar_rad);
    // Smooth infraorbital margin sweeping medially from malar body to nasal pillar
    const infra_med = Vec3.init(d.eye_x * 0.54, d.y_eye - d.orb_h * 1.06, d.z_face - 0.003 * sc);
    const d_infra_rim = bs.sdRoundCone(p, c.malar_c.add(Vec3.init(-0.002 * sc, 0.002 * sc, 0.002 * sc)), infra_med, 0.0052 * sc, 0.0044 * sc);
    // Sweeping concave zygomaticomaxillary buttress descending cleanly to 1st/2nd molar root
    const d_buttress = bs.sdFlatCapsule(
        p,
        c.malar_c.add(Vec3.init(-0.002 * sc, -0.003 * sc, -0.001 * sc)),
        c.alv_pts[3].add(Vec3.init(0, 0.005 * sc, 0)),
        Vec3.init(0.35, 0.0, 0.94),
        0.0066 * sc,
        0.0054 * sc,
        0.0044 * sc,
        0.0040 * sc,
    );
    const d_malar_union = bs.smin(d_malar, bs.smin(d_infra_rim, d_buttress, 0.0050 * sc), 0.0062 * sc);

    // Sleek, vertically-sculpted, gently arched Zygomatic Arch (broad malar root -> sculpted curved ribbon -> intact supramastoid root!)
    const z_h = [5]f32{ 0.0076, 0.0059, 0.0055, 0.0051, 0.0046 };
    const z_t = [5]f32{ 0.0037, 0.0031, 0.0030, 0.0034, 0.0034 };
    const arch_sex_h = 1.0 + 0.10 * d.sex;
    var d_zarch: f32 = 1e6;
    for (0..4) |i| {
        const seg = bs.sdFlatCapsule(
            p,
            c.zyg_pts[i],
            c.zyg_pts[i + 1],
            Vec3.init(1, 0, 0),
            z_h[i] * arch_sex_h * sc,
            z_h[i + 1] * arch_sex_h * sc,
            z_t[i] * sc,
            z_t[i + 1] * sc,
        );
        d_zarch = bs.smin(d_zarch, seg, 0.0034 * sc);
    }
    // Soft transitional curve filling the concave angle between frontal process & upper arch border
    const d_malar_web = bs.sdRoundCone(
        p,
        lat_orb_bot,
        c.zyg_pts[1],
        0.0056 * sc,
        0.0046 * sc,
    );
    const d_zyg_complex = bs.smin(d_malar_union, bs.smin(d_zarch, d_malar_web, 0.0048 * sc), 0.0060 * sc);
    res = bs.smin(res, d_zyg_complex, 0.0054 * sc);

    // Supramastoid crest sweeping smoothly back above EAM into lower parietal wall (fades cleanly flush on anime!)
    if (d.st < 0.85) {
        const d_supramast = bs.sdRoundCone(
            p,
            c.zyg_pts[4],
            c.tl_pts[4],
            0.0036 * real_w * sc + 0.0014 * sc,
            0.0024 * real_w * sc + 0.0010 * sc,
        );
        res = bs.smin(res, d_supramast, 0.0065 * sc);
    }

    // =========================================================================
    // E. SCULPTED CONICAL MASTOID PROCESSES, TYMPANIC RIM & OCCIPITAL CONDYLES
    // =========================================================================
    // Crisp, recognizable conical Mastoid Process tapering gracefully INWARD & DOWNWARD behind ear canal (bold in male, gracile in female!)
    const mast_top = Vec3.init(d.mast_x * lerp(1.06, 0.92, d.st), d.tmj_y - 0.002 * sc, d.mast_z - 0.001 * sc);
    const mast_mid = Vec3.init(d.mast_x * lerp(0.99, 0.88, d.st), lerp(d.tmj_y, d.mast_y, 0.54), d.mast_z + 0.0020 * sc);
    const mast_tip = Vec3.init(d.mast_x * lerp(0.86, 0.82, d.st), d.mast_y - (0.0038 + 0.0026 * d.sex) * sc * real_w, d.mast_z + 0.0062 * sc);
    const r_m0 = (0.0082 + 0.0028 * d.sex - 0.0030 * d.st) * sc;
    const r_m1 = (0.0062 + 0.0022 * d.sex - 0.0024 * d.st) * sc;
    const r_m2 = (0.0032 + 0.0015 * d.sex - 0.0012 * d.st) * sc;
    const d_mast1 = bs.sdRoundCone(p, mast_top, mast_mid, r_m0, r_m1);
    const d_mast2 = bs.sdRoundCone(p, mast_mid, mast_tip, r_m1, r_m2);
    const d_tympanic = bs.sdEllipsoid(
        p,
        Vec3.init(d.zyg_w * lerp(0.76, 0.62, d.st), d.tmj_y - 0.0058 * sc, d.eam_z + 0.001 * sc),
        Vec3.init(0.0054 * sc, 0.0048 * sc, 0.0050 * sc),
    );
    res = bs.smin(res, bs.smin(d_mast1, @min(d_mast2, d_tympanic), 0.0036 * sc), 0.0045 * sc);

    // Paired oval Occipital Condyles articulating directly onto C1 Atlas superior articular facets
    const d_oc = bs.sdEllipsoidFrame(p, c.oc_c, c.oc_ux, c.oc_uy, c.oc_uz, c.oc_rad);
    res = bs.smin(res, d_oc, 0.0052 * sc);

    // =========================================================================
    // F. SCULPTED PAIRED ROOF-SHAPED NASAL BONES (NASION DIP -> SADDLE BRIDGE -> RHINION)
    // =========================================================================
    const d_nasal_plate = bs.sdBoxFrame(p, c.nasal_c, c.nasal_ux, c.nasal_uy, c.nasal_uz, c.nasal_half, 0.0015 * sc);
    const d_nasal_wall = bs.sdRoundCone(
        p,
        Vec3.init(0.0042 * sc, d.y_eye + 0.0035 * sc, d.z_face - 0.0054 * sc),
        Vec3.init(0.0090 * sc, d.y_nose + 0.0015 * sc, d.z_face - 0.0036 * sc),
        0.0038 * sc,
        0.0040 * sc,
    );
    res = bs.smin(res, bs.smin(d_nasal_plate, d_nasal_wall, 0.0022 * sc), 0.0036 * sc);

    // Smooth nasion saddle indentation right below glabella (balanced classical overhang without deep notch!)
    const d_nasion_dip = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_eye + 0.0078 * sc, d.z_face + (0.0044 + 0.0008 * d.sex) * sc),
        Vec3.init(0.0072 * sc, 0.0040 * sc, 0.0056 * sc),
    );
    res = bs.sdSub(res, d_nasion_dip, 0.0028 * sc);

    // =========================================================================
    // G. DEEP CONCAVE CARVINGS (SEAMLESS TAPERED ORBITS, INVERTED-HEART PIRIFORM CAVITY,
    //    CANINE FOSSAE, PALATE VAULT, EAM EAR CANAL, TMJ FOSSA, FORAMEN MAGNUM)
    // =========================================================================
    // 1) SEAMLESS DEEP TAPERED-PYRAMID ORBITAL SOCKETS (zero flat interior step — crisp anatomical margin!)
    {
        const rel = p.sub(c.orb_front_c);
        const lx = rel.dot(c.orb_ux);
        const ly = rel.dot(c.orb_uy);
        const lz = rel.dot(c.orb_uz); // ~0 at orbital rim, negative going deep back into cranium!
        const depth_t = std.math.clamp(-lz / c.orb_depth, 0.0, 1.0);
        const med_shift = depth_t * 0.015 * sc;
        const shrink = lerp(1.0, 0.24, depth_t * depth_t * 0.35 + depth_t * 0.65);
        const inv_s = 1.0 / @max(shrink, 0.22);
        const q_orb = Vec3.init(
            (lx + med_shift) * inv_s,
            (ly - depth_t * 0.002 * sc) * inv_s,
            lz + c.orb_depth * 0.5,
        );
        // Superelliptic (n≈2.7) rounded-quadrilateral margin: square-ish like a real orbit, never a slot/drawer.
        const se_a = c.orb_half_xy[0] + c.orb_r;
        const se_b = c.orb_half_xy[1] + c.orb_r;
        const se_n: f32 = lerp(2.5, 2.9, d.sex);
        const ux = @abs(q_orb.x) / se_a;
        const uy = @abs(q_orb.y) / se_b;
        const se = std.math.pow(f32, std.math.pow(f32, ux, se_n) + std.math.pow(f32, uy, se_n), 1.0 / se_n) - 1.0;
        const d_xy = se * @min(se_a, se_b);
        const d_zz = @abs(q_orb.z) - c.orb_depth * 0.5;
        const d_orb_pyr = @max(d_xy, d_zz) * shrink;
        const orb_fillet = lerp(0.0016, 0.0025, d.sex) * sc;
        res = bs.sdSub(res, d_orb_pyr, orb_fillet);
    }

    // Subtle supraorbital notch gently nicking superomedial orbital rim (NO deep holes!)
    const d_sonotch = bs.sdCapsule(
        p,
        Vec3.init(d.eye_x * 0.68, d.y_eye + d.orb_h + 0.0005 * sc, d.z_face + 0.004 * sc),
        Vec3.init(d.eye_x * 0.68, d.y_eye + d.orb_h + 0.0005 * sc, d.z_face - 0.004 * sc),
        0.0011 * sc,
    );
    res = bs.sdSub(res, d_sonotch, 0.0010 * sc);

    // 2) PEAR-SHAPED PIRIFORM NASAL APERTURE (~24 x 30mm F / ~25 x 32mm M): narrow apex under the rhinion, widest
    //    just above the floor, rounded nasal floor; extruded straight back into the nasal cavity.
    const piri_w = (0.0118 + 0.0006 * d.sex) * sc * (1.0 - 0.12 * d.st);
    const piri_yc = d.y_nose - 0.0010 * sc;
    const piri_top_y = d.y_nose + 0.0195 * sc;
    const piri_floor_y = d.y_nose - 0.0085 * sc;
    const pq = Vec3.init(p.x, p.y, 0);
    const d_piri_low = bs.sdEllipsoid(pq, Vec3.init(0, piri_yc, 0), Vec3.init(piri_w, piri_w * 0.92, 1.0));
    const d_piri_up = bs.sdRoundCone(pq, Vec3.init(0, piri_yc + 0.002 * sc, 0), Vec3.init(0, piri_top_y, 0), piri_w * 0.80, 0.0016 * sc);
    var d_piri2 = bs.smin(d_piri_low, d_piri_up, 0.004 * sc);
    d_piri2 = bs.smax(d_piri2, piri_floor_y - p.y, 0.003 * sc);
    const d_piriform = bs.smax(d_piri2, @max(p.z - (d.z_face + 0.014 * sc), (d.z_face - 0.050 * sc) - p.z), 0.002 * sc);
    res = bs.sdSub(res, d_piriform, 0.0016 * sc);

    // 3) CONCAVE CANINE FOSSAE (classic anterior maxillary hollows below infraorbital rims!)
    const d_canine_fossa = bs.sdEllipsoid(
        p,
        Vec3.init(d.eye_x * 0.88, d.y_nose - 0.0032 * sc, d.z_face + 0.0025 * sc),
        Vec3.init(0.0115 * sc, 0.0096 * sc, 0.0095 * sc),
    );
    res = bs.sdSub(res, d_canine_fossa, 0.0055 * sc);

    // Graceful concave hollowing under zygomaticomaxillary arch (sculpts sweeping cheek-to-molar arc!)
    const d_submalar_cut = bs.sdEllipsoid(
        p,
        Vec3.init(d.zyg_w * 0.84, d.y_mouth + 0.0050 * sc, d.z_face - 0.024 * sc),
        Vec3.init(0.0150 * sc, 0.0140 * sc, 0.0160 * sc),
    );
    res = bs.sdSub(res, d_submalar_cut, 0.0065 * sc);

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
        Vec3.init(d.zyg_w * 1.05, d.tmj_y - 0.0012 * sc, d.eam_z),
        Vec3.init(d.zyg_w * 0.48, d.tmj_y - 0.0012 * sc, d.eam_z),
        0.0044 * sc,
    );
    res = bs.sdSub(res, d_eam, 0.0016 * sc);

    // 6) MANDIBULAR (GLENOID) FOSSA (TMJ socket anterior to EAM — sits strictly below & medial to posterior zygomatic root!)
    const d_tmj_fossa = bs.sdEllipsoid(
        p,
        Vec3.init(d.tmj_x - 0.0028 * sc, d.tmj_y - 0.0030 * sc, d.tmj_z),
        Vec3.init(0.0102 * sc, 0.0052 * sc, 0.0064 * sc),
    );
    res = bs.sdSub(res, d_tmj_fossa, 0.0020 * sc);

    const d_mast_notch = bs.sdCapsule(
        p,
        Vec3.init(d.mast_x * 0.68, d.mast_y - 0.001 * sc, d.mast_z - 0.008 * sc),
        Vec3.init(d.mast_x * 0.68, d.mast_y + 0.003 * sc, d.mast_z + 0.007 * sc),
        (0.0042 - 0.0014 * d.st) * sc,
    );
    res = bs.sdSub(res, d_mast_notch, 0.0026 * sc);

    // 7) FORAMEN MAGNUM (true oval opening in cranial base cleanly between paired occipital condyles!)
    const d_foramen = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.occ_y + 0.005 * sc, d.occ_z - 0.008 * sc),
        Vec3.init(0.0114 * sc, 0.0175 * sc, 0.0148 * sc),
    );
    res = bs.sdSub(res, d_foramen, 0.0022 * sc);

    // =========================================================================
    // H. INTERNAL NASAL SEPTUM (VOMER) & RESTRAINED ANTERIOR NASAL SPINE
    // =========================================================================
    const d_septum = bs.sdRoundBox(
        p,
        Vec3.init(0, d.y_nose + 0.0012 * sc, d.z_face - 0.0235 * sc),
        Vec3.init(0.00025 * sc, 0.0110 * sc, 0.0145 * sc),
        0.00085 * sc,
    );
    const d_ans = bs.sdRoundCone(
        p,
        Vec3.init(0, d.y_nose - 0.0080 * sc, d.z_face - 0.0085 * sc),
        Vec3.init(0, d.y_nose - 0.0086 * sc, d.z_face - 0.0026 * sc),
        0.0020 * sc,
        0.0011 * sc,
    );
    res = bs.smin(res, @min(d_septum, d_ans), 0.0014 * sc);

    return res;
}

// =============================================================================
// 2. ARTICULATED MANDIBLE SDF CONTEXT & EVALUATOR (100% SOLID, ZERO GAPS!)
// =============================================================================

const MandibleCtx = struct {
    d: SkullDims,
    body_pts: [6]Vec3,
    alv_pts: [5]Vec3,

    // Anatomical triangular-plate Ascending Ramus & Shark-Fin Coronoid Process (ZERO rectangular board look!)
    gonial_corner: Vec3,
    retromolar_pt: Vec3,
    notch_floor: Vec3,
    coronoid_tip: Vec3,
    coronoid_ant_mid: Vec3,
    condyle_neck_bot: Vec3,
    condyle_neck_mid: Vec3,
    condyle_c: Vec3,

    notch_a: Vec3,
    notch_b: Vec3,
    ant_conc_a: Vec3,
    ant_conc_b: Vec3,
};

fn makeMandibleCtx(d: SkullDims) MandibleCtx {
    const sc = d.scale_f;
    const real_w = 1.0 - d.st;
    const y_base = d.y_chin + lerp(0.0115, 0.0086, d.st) * sc;

    // 6-point continuous U-shaped mandibular body (male: crisp horizontal lower border + subtle antegonial curve; female: graceful rising taper!)
    const chin_corner_x = lerp(d.arch_w_lo * 0.36, d.arch_w_lo * 0.64, d.sex * real_w);
    const body_mid_y = lerp(y_base + 0.0018 * sc, d.gonial_y, lerp(0.32, 0.22, d.sex * real_w));
    const antegonial_y = lerp(y_base + 0.0020 * sc, d.gonial_y, lerp(0.74, 0.68, d.sex * real_w)) + (0.0010 * real_w) * sc;
    const body_pts = [6]Vec3{
        Vec3.init(0.0, y_base, d.chin_z - 0.0012 * sc),
        Vec3.init(chin_corner_x, y_base + lerp(0.0018, 0.0002, d.sex) * sc, lerp(d.chin_z - 0.0012 * sc, d.gonial_z, lerp(0.11, 0.08, d.sex))),
        Vec3.init(d.arch_w_lo * lerp(0.92, 1.04, d.sex), body_mid_y, lerp(d.chin_z, d.gonial_z, 0.42)),
        Vec3.init(lerp(d.arch_w_lo * 1.00, d.gonial_x * 0.94, 0.62), antegonial_y, lerp(d.chin_z, d.gonial_z, 0.70)),
        Vec3.init(d.gonial_x * lerp(0.95, 0.99, d.sex), d.gonial_y - 0.0014 * sc, lerp(d.chin_z, d.gonial_z, 0.88)),
        Vec3.init(d.gonial_x, d.gonial_y + 0.0046 * sc, d.gonial_z - 0.0015 * sc),
    };

    // Lower alveolar ridge seated cleanly below lower teeth crowns (exposing full lower incisors on all presets!)
    var alv_pts: [5]Vec3 = undefined;
    const y_alv_lo = d.y_mouth - lerp(0.0124, 0.0104, d.st) * sc;
    for (0..5) |i| {
        const u = @as(f32, @floatFromInt(i)) / 4.0;
        const ap = dentalArchPt(u, d.arch_w_lo * 0.94, d.arch_len_lo, d.z_inc_lo - 0.0022 * sc, d.arch_exp);
        alv_pts[i] = Vec3.init(ap.x, y_alv_lo + 0.0028 * u * u * sc, ap.z);
    }

    const gonial_corner = body_pts[5];
    // Anatomical condylar head extends MEDIALLY inside TMJ fossa so its lateral pole sits cleanly flush under posterior zygomatic root (ZERO poke-through!)
    const cond_x = d.tmj_x - 0.0036 * sc;
    const condyle_c = Vec3.init(cond_x, d.tmj_y - 0.0030 * sc, d.tmj_z);
    const condyle_neck_mid = Vec3.init(lerp(d.gonial_x, cond_x + 0.0018 * sc, 0.78), d.tmj_y - 0.0112 * sc, d.tmj_z - 0.0008 * sc);
    const condyle_neck_bot = Vec3.init(lerp(d.gonial_x, cond_x + 0.0018 * sc, 0.50), lerp(d.gonial_y, d.tmj_y, 0.54), lerp(d.gonial_z, d.tmj_z, 0.52) - 0.0008 * sc);

    // Retromolar junction cleanly behind 2nd molar where external oblique line sweeps up into anterior ramus border
    const retromolar_z = @max(alv_pts[4].z - 0.0005 * sc, d.gonial_z + 0.008 * sc);
    const retromolar_pt = Vec3.init(lerp(alv_pts[4].x, d.gonial_x, 0.66), d.y_mouth - 0.0040 * sc, retromolar_z);

    // Sharp, slightly recurved triangular Coronoid Process tucking cleanly MEDIAL to the zygomatic arch & coplanar with ramus!
    const cor_x = @min(lerp(cond_x * 0.94, lerp(retromolar_pt.x, cond_x, 0.65), d.st), d.zyg_w * 0.71);
    const coronoid_tip = Vec3.init(cor_x, d.tmj_y + lerp(0.0014, -0.0015, d.st) * sc, d.tmj_z + lerp(0.0258, 0.0215, d.st) * sc);
    const coronoid_ant_mid = Vec3.init(lerp(retromolar_pt.x, cor_x, 0.56), lerp(retromolar_pt.y, coronoid_tip.y, 0.50), lerp(retromolar_pt.z, coronoid_tip.z, 0.44) + 0.0024 * sc);

    // Distinct visible U-shaped Mandibular Notch floor sitting clearly below the inferior edge of zygomatic arch!
    const notch_floor = Vec3.init(lerp(cor_x, condyle_neck_mid.x, 0.50), lerp(d.tmj_y - 0.0150 * sc, lerp(d.gonial_y, d.tmj_y, 0.58), d.st), d.tmj_z + lerp(0.0130, 0.0110, d.st) * sc);

    // Deep crisp U-shaped Mandibular (Sigmoid) Notch cutter carving clean crescent between coronoid tip & condylar neck!
    const notch_y = lerp(d.tmj_y - 0.0042 * sc, d.tmj_y - 0.0025 * sc, d.st);
    const notch_z = d.tmj_z + lerp(0.0128, 0.0108, d.st) * sc;
    const notch_a = Vec3.init(cor_x - 0.016 * sc, notch_y, notch_z);
    const notch_b = Vec3.init(d.tmj_x + 0.016 * sc, notch_y, notch_z);

    // Graceful concave anterior ramus sweep above 2nd molar (sculpts smooth curved leading edge of coronoid!)
    const ant_y = d.y_mouth + 0.0074 * sc;
    const ant_z = retromolar_pt.z + 0.0148 * sc;
    const ant_conc_a = Vec3.init(cor_x - 0.016 * sc, ant_y, ant_z);
    const ant_conc_b = Vec3.init(d.tmj_x + 0.016 * sc, ant_y, ant_z);

    return .{
        .d = d,
        .body_pts = body_pts,
        .alv_pts = alv_pts,
        .gonial_corner = gonial_corner,
        .retromolar_pt = retromolar_pt,
        .notch_floor = notch_floor,
        .coronoid_tip = coronoid_tip,
        .coronoid_ant_mid = coronoid_ant_mid,
        .condyle_neck_bot = condyle_neck_bot,
        .condyle_neck_mid = condyle_neck_mid,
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
    const real_w = 1.0 - d.st;

    // 1. Continuous Sculpted U-Shaped Mandibular Body (male deeper & thicker; female gracile; dainty compact body on anime!)
    const body_h_sex = lerp(1.0 + 0.14 * d.sex, 0.78, d.st);
    const body_t_sex = lerp(1.0 + 0.12 * d.sex, 0.92, d.st);
    var d_body: f32 = 1e6;
    for (0..5) |i| {
        const t0 = @as(f32, @floatFromInt(i)) / 5.0;
        const t1 = @as(f32, @floatFromInt(i + 1)) / 5.0;
        const mid_p = c.body_pts[i].add(c.body_pts[i + 1]).mul(0.5);
        const flat_ax = Vec3.init(mid_p.x, 0, mid_p.z - d.gonial_z + 0.004 * sc).norm();
        const r_h0 = lerp(0.0108, 0.0080, t0) * body_h_sex * sc;
        const r_h1 = lerp(0.0108, 0.0080, t1) * body_h_sex * sc;
        const r_t0 = lerp(0.0052, 0.0038, t0) * body_t_sex * sc;
        const r_t1 = lerp(0.0052, 0.0038, t1) * body_t_sex * sc;
        const seg = bs.sdFlatCapsule(p, c.body_pts[i], c.body_pts[i + 1], flat_ax, r_h0, r_h1, r_t0, r_t1);
        d_body = bs.smin(d_body, seg, 0.0055 * sc);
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
    var res = bs.smin(d_body, d_alv, 0.0052 * sc);

    // 2. Dimorphic Mental Protuberance (Chin) & Mental Tubercles:
    //    Male: wide square trapezoidal chin with distinct bilateral mental tubercles & strong grounded projection (ZERO upturned beak!)
    //    Female: narrow soft rounded chin flowing smoothly into lower border (ZERO pointy hook!)
    const mt_x = lerp(0.0034, 0.0136, d.sex * real_w) * sc * (1.0 - 0.14 * d.st);
    const chin_proj = lerp(-0.0008, 0.0020, d.sex * real_w) * sc;
    const chin_p0 = Vec3.init(0, d.y_chin + 0.0102 * sc, d.chin_z + chin_proj);
    const chin_p1 = Vec3.init(mt_x, d.y_chin + lerp(0.0114, 0.0098, d.sex) * sc, d.chin_z + chin_proj * 0.45 - 0.0014 * sc);
    const d_chin_bar = bs.sdRoundCone(
        p,
        chin_p0,
        chin_p1,
        (0.0044 + 0.0020 * d.sex) * sc,
        (0.0034 + 0.0024 * d.sex) * sc,
    );
    // Triangular mental trigone apex rising gently toward midline below lower incisors
    const chin_apex = Vec3.init(0, d.y_chin + 0.0176 * sc, d.chin_z - 0.0004 * sc);
    const d_chin_tri = bs.sdRoundCone(p, chin_p0, chin_apex, (0.0042 + 0.0016 * d.sex) * sc, 0.0034 * sc);
    res = bs.smin(res, bs.smin(d_chin_bar, d_chin_tri, 0.004 * sc), 0.0074 * sc);

    // 3. SCULPTED ANATOMICAL ASCENDING RAMUS (Seamless smooth plate, curved borders, sharp Coronoid fin, authentic Gonial curve!)
    const ramus_ht = (0.0042 + 0.0005 * d.sex + 0.0010 * d.st) * sc;
    const d_plate_post = bs.sdTrianglePlate(p, c.gonial_corner, c.retromolar_pt, c.condyle_neck_mid, ramus_ht);
    const d_plate_mid = bs.sdTrianglePlate(p, c.gonial_corner, c.retromolar_pt, c.notch_floor, ramus_ht * 0.98);
    const d_plate_low = bs.sdTrianglePlate(p, c.body_pts[4], c.retromolar_pt, c.condyle_neck_bot, ramus_ht * 0.98);
    const d_plate_cor = bs.sdTrianglePlate(p, c.retromolar_pt, c.coronoid_tip, c.notch_floor, ramus_ht * 0.80);

    // Flush Curved Posterior Ramus Border flowing smoothly around anatomical gonial angle up to condylar neck (ZERO vertical seam!)
    const d_post_1 = bs.sdRoundCone(p, c.gonial_corner, c.condyle_neck_bot, (0.0039 + 0.0008 * d.sex) * sc, (0.0036 + 0.0005 * d.sex) * sc);
    const d_post_2 = bs.sdRoundCone(p, c.condyle_neck_bot, c.condyle_neck_mid, (0.0036 + 0.0005 * d.sex) * sc, 0.0031 * sc);

    // Crisp Anterior Ramus Margin & External Oblique Line (sweeps from coronoid tip smoothly down onto lateral molar body!)
    const d_ant_1 = bs.sdRoundCone(p, c.coronoid_tip, c.coronoid_ant_mid, 0.0019 * sc, 0.0034 * sc);
    const d_ant_2 = bs.sdRoundCone(p, c.coronoid_ant_mid, c.retromolar_pt, 0.0034 * sc, 0.0042 * sc);
    const oblique_end = c.body_pts[2].add(Vec3.init(0.0012 * sc, 0.0055 * sc, 0.001 * sc));
    const d_oblique = bs.sdRoundCone(p, c.retromolar_pt, oblique_end, 0.0040 * sc, 0.0032 * sc);

    // Solid retromolar buttress seamlessly fusing lower molar alveolar arch into ramus
    const d_retromolar = bs.sdFlatCapsule(
        p,
        c.alv_pts[4],
        c.body_pts[4].add(Vec3.init(0, 0.008 * sc, 0.004 * sc)),
        Vec3.init(1, 0, 0),
        0.0094 * sc,
        0.0096 * sc,
        0.0040 * sc,
        0.0038 * sc,
    );

    const d_plates = bs.smin(bs.smin(d_plate_post, d_plate_low, 0.0060 * sc), bs.smin(d_plate_mid, d_plate_cor, 0.0050 * sc), 0.0056 * sc);
    const d_borders = bs.smin(@min(d_post_1, d_post_2), bs.smin(@min(d_ant_1, d_ant_2), @min(d_oblique, d_retromolar), 0.0045 * sc), 0.0052 * sc);
    const d_ramus = bs.smin(d_plates, d_borders, 0.0062 * sc);
    res = bs.smin(res, d_ramus, 0.0082 * sc);

    // Subtle lateral Masseteric Tuberosity flare at male gonial angle (adds authentic muscular jaw definition!)
    if (d.sex > 0.1 and real_w > 0.05) {
        const d_gon_flare = bs.sdEllipsoid(
            p,
            c.gonial_corner.add(Vec3.init(0.0016 * d.sex * sc, 0.0010 * sc, 0.0035 * sc)),
            Vec3.init(0.0042 * sc, 0.0085 * sc, 0.0080 * sc),
        );
        res = bs.smin(res, d_gon_flare, 0.006 * sc);
    }

    // 4. Slender Condylar Neck & Transversely-Oval Mandibular Condyle Head (seats strictly INSIDE TMJ fossa, zero arch poke-through!)
    const d_neck = bs.sdRoundCone(p, c.condyle_neck_mid, c.condyle_c, 0.0031 * sc, 0.0029 * sc);
    const d_condyle = bs.sdEllipsoid(p, c.condyle_c, Vec3.init(0.0068 * sc, 0.0036 * sc, 0.0039 * sc));
    res = bs.smin(res, bs.smin(d_neck, d_condyle, 0.0022 * sc), 0.0034 * sc);

    // 5. SUBTRACTIONS: Deep Crescent Mandibular Notch, Concave Anterior Ramus Curve, Mentolabial Sulcus, Mental Foramina
    // Deep crisp U-shaped mandibular (sigmoid) notch clearly separating sharp coronoid fin & slender condylar neck!
    const d_notch = bs.sdCapsule(p, c.notch_a, c.notch_b, lerp(0.0096, 0.0072, d.st) * sc);
    res = bs.sdSub(res, d_notch, 0.0024 * sc);

    // Smooth concave sweep along leading edge of coronoid above 2nd molar
    const d_ant_scoop = bs.sdCapsule(p, c.ant_conc_a, c.ant_conc_b, lerp(0.0074, 0.0054, d.st) * sc);
    res = bs.sdSub(res, d_ant_scoop, 0.0044 * sc);

    // Sub-labial concavity (mentolabial sulcus) — softer & shallower on female to avoid chin hook; crisp & broad above male chin!
    const d_sublabial = bs.sdEllipsoid(
        p,
        Vec3.init(0, d.y_chin + 0.0226 * sc, d.chin_z + (0.0072 + 0.0014 * d.sex) * sc),
        Vec3.init(lerp(0.0135, 0.0190, d.sex) * sc, lerp(0.0042, 0.0052, d.sex) * sc, lerp(0.0050, 0.0066, d.sex) * sc),
    );
    res = bs.sdSub(res, d_sublabial, lerp(0.0050, 0.0038, d.sex) * sc);

    // Subtle anatomical Bilateral Mental Foramina at mid-body height below 2nd premolar
    const d_mforamen = bs.sdCapsule(
        p,
        Vec3.init(d.arch_w_lo * 0.78, d.y_chin + 0.0200 * sc, d.chin_z - 0.0145 * sc),
        Vec3.init(d.arch_w_lo * 1.08, d.y_chin + 0.0200 * sc, d.chin_z - 0.0105 * sc),
        0.0014 * sc,
    );
    res = bs.sdSub(res, d_mforamen, 0.0010 * sc);

    // Gentle lower-border trim so chin base stays crisp without creating bottom nubs
    const d_floor = bs.sdPlane(p, Vec3.init(0, d.y_chin + 0.0038 * sc, 0), Vec3.init(0, -1, 0));
    res = bs.smax(res, d_floor, 0.0042 * sc);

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
        const tooth_st = 1.0 - 0.16 * d.st;
        const tw = hw_arr[i] * sc * tooth_st;
        const th = hh_arr[i] * sc * tooth_st;
        const tt = ht_arr[i] * sc * tooth_st;
        const r = 0.0014 * sc * (1.0 - 0.12 * d.st);

        const center_s = acc_s + tw;
        acc_s += tw * 2.03;
        const u = dentalArchAtArcLen(center_s, arch_w, arch_len, z_front, d.arch_exp);
        const ap = dentalArchPt(u, arch_w, arch_len, z_front, d.arch_exp);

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

/// Basion / occipital-condyle height (bind space) — the single skull-to-C1 contract read by `thorax.zig`.
pub fn basionY(sp: spec.CharSpec) f32 {
    return SkullDims.fromSpec(sp).occ_y;
}

// =============================================================================
// 5. CRANIOMETRIC AUDIT (`studio-look --landmarks`): Martin/Howells measurements probed straight from the SDF
// =============================================================================

fn scanEdge(ctx: anytype, comptime evalFn: anytype, from: Vec3, dir: Vec3, max_d: f32) f32 {
    // Distance along `dir` from an empty `from` to the first solid sample (0.25mm steps).
    var t: f32 = 0.0;
    while (t < max_d) : (t += 0.00025) {
        if (evalFn(ctx, from.add(dir.mul(t))) < 0.0) return t;
    }
    return max_d;
}

fn scanOuter(ctx: anytype, comptime evalFn: anytype, outside: Vec3, dir: Vec3, max_d: f32) f32 {
    // Coordinate (along `dir`) of the outermost solid hit, scanning inward from `outside`.
    const t = scanEdge(ctx, evalFn, outside, dir, max_d);
    return if (t >= max_d) -1e3 else outside.add(dir.mul(t)).dot(dir.mul(-1.0));
}

pub fn printCraniometry(sp: spec.CharSpec) void {
    const d = SkullDims.fromSpec(sp);
    const c = makeCraniumCtx(d);
    const m = makeMandibleCtx(d);
    const mm = 1000.0;
    const out = std.debug.print;

    // Glabella-opisthocranion length & euryon breadth & vertex (midsagittal / coronal sweeps above the arches)
    var len_max: f32 = 0;
    var g_front: f32 = -1e3;
    var op_back: f32 = -1e3;
    var br_max: f32 = 0;
    var vertex: f32 = -1e3;
    var y = d.y_eye - 0.004;
    while (y < d.y_crown + 0.01) : (y += 0.002) {
        const zf = scanOuter(c, evalCranium, Vec3.init(0, y, 0.25), Vec3.init(0, 0, -1), 0.5);
        const zb = scanOuter(c, evalCranium, Vec3.init(0, y, -0.25), Vec3.init(0, 0, 1), 0.5);
        if (zf > -1e2 and zb > -1e2) len_max = @max(len_max, zf + zb);
        g_front = @max(g_front, zf);
        op_back = @max(op_back, zb);
        if (y > d.tmj_y + 0.012) {
            var z = d.z_occ_back;
            while (z < d.z_face) : (z += 0.003) {
                br_max = @max(br_max, scanOuter(c, evalCranium, Vec3.init(0.2, y, z), Vec3.init(-1, 0, 0), 0.2));
            }
        }
    }
    {
        var z = d.z_occ_back;
        while (z < d.z_face) : (z += 0.002) vertex = @max(vertex, scanOuter(c, evalCranium, Vec3.init(0, 0.5 + d.y_crown, z), Vec3.init(0, -1, 0), 0.6));
    }
    // Bizygomatic breadth (arch band)
    var bizyg: f32 = 0;
    {
        var yy = d.y_eye - d.orb_h * 1.3;
        while (yy < d.y_eye - d.orb_h * 0.5) : (yy += 0.0015) {
            var z = d.tmj_z;
            while (z < d.z_face - 0.010) : (z += 0.002) bizyg = @max(bizyg, scanOuter(c, evalCranium, Vec3.init(0.2, yy, z), Vec3.init(-1, 0, 0), 0.2));
        }
    }
    // Orbit opening (12mm deep along the socket axis, past the recessed lateral rim) & depth
    const oc = c.orb_front_c.add(c.orb_uz.mul(-0.012));
    const o_lat = scanEdge(c, evalCranium, oc, c.orb_ux, 0.05);
    const o_med = scanEdge(c, evalCranium, oc, c.orb_ux.mul(-1.0), 0.05);
    const o_up = scanEdge(c, evalCranium, oc, c.orb_uy, 0.05);
    const o_dn = scanEdge(c, evalCranium, oc, c.orb_uy.mul(-1.0), 0.05);
    const o_depth = scanEdge(c, evalCranium, c.orb_front_c.add(c.orb_uz.mul(0.004)), c.orb_uz.mul(-1.0), 0.08) - 0.004;
    // Piriform aperture (lateral of the septum, 8mm behind the face plane)
    const pc = Vec3.init(0.0035, d.y_nose + 0.004, d.z_face - 0.008);
    const p_half = scanEdge(c, evalCranium, pc, Vec3.init(1, 0, 0), 0.04) + pc.x;
    const p_up = scanEdge(c, evalCranium, pc, Vec3.init(0, 1, 0), 0.05);
    const p_dn = scanEdge(c, evalCranium, pc, Vec3.init(0, -1, 0), 0.05);
    // Bigonial breadth & minimum ramus breadth
    var bigon: f32 = 0;
    {
        var yy = d.gonial_y - 0.008;
        while (yy < d.gonial_y + 0.010) : (yy += 0.001) {
            var z = d.gonial_z - 0.010;
            while (z < d.gonial_z + 0.012) : (z += 0.0015) bigon = @max(bigon, scanOuter(m, evalMandible, Vec3.init(0.2, yy, z), Vec3.init(-1, 0, 0), 0.2));
        }
    }
    var ramus_min: f32 = 1e3;
    {
        var yy = lerp(d.gonial_y, d.tmj_y, 0.35);
        while (yy < lerp(d.gonial_y, d.tmj_y, 0.70)) : (yy += 0.002) {
            var zmin: f32 = 1e3;
            var zmax: f32 = -1e3;
            var z = d.tmj_z - 0.015;
            while (z < d.tmj_z + 0.050) : (z += 0.0005) {
                // ramus = solid somewhere laterally in the outer band (gonial_x*0.75 .. *1.15)
                var x = d.gonial_x * 0.75;
                while (x < d.gonial_x * 1.15) : (x += 0.0008) {
                    if (evalMandible(m, Vec3.init(x, yy, z)) < 0.0) {
                        zmin = @min(zmin, z);
                        zmax = @max(zmax, z);
                        break;
                    }
                }
            }
            if (zmax > zmin) ramus_min = @min(ramus_min, zmax - zmin);
        }
    }
    out("{{\"skull\":\"{s}\",\"cranial_len\":{d:.1},\"cranial_breadth\":{d:.1},\"vertex_over_basion\":{d:.1},\"bizygomatic\":{d:.1},", .{ sp.name, len_max * mm, br_max * 2 * mm, (vertex - d.occ_y) * mm, bizyg * 2 * mm });
    out("\"orbit_w\":{d:.1},\"orbit_h\":{d:.1},\"orbit_depth\":{d:.1},\"piriform_w\":{d:.1},\"piriform_h\":{d:.1},", .{ (o_lat + o_med) * mm, (o_up + o_dn) * mm, o_depth * mm, p_half * 2 * mm, (p_up + p_dn) * mm });
    out("\"bigonial\":{d:.1},\"ramus_min\":{d:.1},\"upper_face_h\":{d:.1},\"voxel\":{d:.2},", .{ bigon * 2 * mm, ramus_min * mm, ((d.y_eye + 0.0056 * d.scale_f) - (d.y_mouth + 0.011 * d.scale_f)) * mm, (2.0 * (@max(d.cr_w, d.zyg_w) + 0.012 * d.scale_f)) / 80.0 * mm });
    out("\"glabella_ahead_porion\":{d:.1},\"opisth_behind_porion\":{d:.1},\"basion_over_menton\":{d:.1},\"porion_over_menton\":{d:.1}}}\n", .{ (g_front - d.eam_z) * mm, (op_back + d.eam_z) * mm, (d.occ_y - d.y_chin) * mm, (d.tmj_y - d.y_chin) * mm });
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
        const occ_lift = 0.020 * d.st * sc;
        const inion_l = Vec3.init(0, d.y_eye - 0.024 * sc + occ_lift, d.z_occ_back + 0.008 * sc);
        anc.inion = atlas.pt(.head, inion_l);
        anc.chin_menton = atlas.pt(.head, Vec3.init(0, d.y_chin + 0.009 * sc, d.chin_z));
        // Hyoid sits high at C3-C4 (~10mm below menton) to form the crisp ~105 deg cervicomental throat corner!
        anc.hyoid = atlas.pt(.neck, Vec3.init(0, sp.y_chin - (0.010 - 0.003 * d.st) * d.k, sp.neck_rz * 0.54));

        for ([2]f32{ 1.0, -1.0 }) |side| {
            const si = ba.sideIdx(side);
            anc.mastoid[si] = atlas.pt(.head, Vec3.init(side * d.mast_x * 0.94, d.mast_y - 0.002 * sc * (1.0 - d.st), d.mast_z + 0.004 * sc));
            anc.coronoid_mandible[si] = atlas.pt(.head, Vec3.init(side * md_ctx.coronoid_tip.x, md_ctx.coronoid_tip.y, md_ctx.coronoid_tip.z));
            anc.gonial_angle[si] = atlas.pt(.head, Vec3.init(side * d.gonial_x, d.gonial_y, d.gonial_z));
            anc.mandible_body_lat[si] = atlas.pt(.head, Vec3.init(side * md_ctx.body_pts[4].x, md_ctx.body_pts[4].y, md_ctx.body_pts[4].z));

            const zyg_idx = [4]usize{ 0, 1, 2, 4 };
            for (0..4) |zi| {
                const zp = cr_ctx.zyg_pts[zyg_idx[zi]];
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
            // Curved superior temporal line directly matched to sculpted cranial temporal ridge
            for (0..5) |ti| {
                anc.temporal_line[si][ti] = atlas.pt(.head, Vec3.init(side * cr_ctx.tl_pts[ti].x, cr_ctx.tl_pts[ti].y, cr_ctx.tl_pts[ti].z));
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
                atlas.pt(.head, Vec3.init(side * cr_ctx.zyg_pts[0].x, cr_ctx.zyg_pts[0].y, cr_ctx.zyg_pts[0].z)),
                atlas.pt(.head, Vec3.init(side * cr_ctx.zyg_pts[2].x, cr_ctx.zyg_pts[2].y, cr_ctx.zyg_pts[2].z)),
                atlas.pt(.head, Vec3.init(side * cr_ctx.zyg_pts[4].x, cr_ctx.zyg_pts[4].y, cr_ctx.zyg_pts[4].z)),
            };
            const z_ru = [_]f32{ 0.008 * sc, 0.006 * sc, 0.005 * sc };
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
    // B. Mesh 1: Cranium & Facial Skeleton (66 x 70 x 68 Pure-Quad Surface Nets)
    // -------------------------------------------------------------------------
    {
        const pad = 0.012 * sc;
        const bmin_y = @min(@min(d.occ_y, d.mast_y) - 0.014 * sc, d.y_mouth - 0.006 * sc);
        const bmin = Vec3.init(-@max(d.cr_w, d.zyg_w) - pad, bmin_y, d.z_occ_back - 0.018 * sc);
        const bmax = Vec3.init(@max(d.cr_w, d.zyg_w) + pad, d.y_crown + 0.004 * sc, d.z_face + 0.018 * sc);
        try bs.extractSdfMesh(mesh.gpa, mesh, bmin, bmax, 80, 84, 82, cr_ctx, evalCranium, atlas, xformFn, 2, false, .bone);
    }

    // -------------------------------------------------------------------------
    // C. Mesh 2: Articulated Mandible (58 x 50 x 56 Pure-Quad Surface Nets)
    // -------------------------------------------------------------------------
    {
        const pad = 0.010 * sc;
        const mx = @max(d.tmj_x, d.gonial_x) + 0.014 * sc;
        const bmin = Vec3.init(-mx, d.y_chin - 0.006 * sc, d.tmj_z - 0.015 * sc);
        const bmax = Vec3.init(mx, d.tmj_y + 0.013 * sc, @max(d.chin_z, d.z_inc_lo) + 0.014 * sc + pad * 0.4);
        try bs.extractSdfMesh(mesh.gpa, mesh, bmin, bmax, 58, 50, 56, md_ctx, evalMandible, atlas, xformFn, 2, false, .bone);
    }

    // -------------------------------------------------------------------------
    // D. Mesh 3 & 4: High-Resolution Upper & Lower Dental Arches (28 Sculpted Teeth!)
    // -------------------------------------------------------------------------
    {
        const up_ctx = makeDentalArchCtx(d, true);
        const pad = 0.006 * sc;
        const bmin_u = Vec3.init(-d.arch_w_up - pad, d.y_mouth - 0.006 * sc, d.z_inc_up - d.arch_len_up - 0.010 * sc);
        const bmax_u = Vec3.init(d.arch_w_up + pad, d.y_mouth + 0.016 * sc, d.z_inc_up + pad);
        try bs.extractSdfMesh(mesh.gpa, mesh, bmin_u, bmax_u, 48, 20, 42, up_ctx, evalDentalArch, atlas, xformFn, 1, false, .bone);

        const lo_ctx = makeDentalArchCtx(d, false);
        const bmin_l = Vec3.init(-d.arch_w_lo - pad, d.y_mouth - 0.016 * sc, d.z_inc_lo - d.arch_len_lo - 0.010 * sc);
        const bmax_l = Vec3.init(d.arch_w_lo + pad, d.y_mouth + 0.006 * sc, d.z_inc_lo + pad);
        try bs.extractSdfMesh(mesh.gpa, mesh, bmin_l, bmax_l, 46, 20, 40, lo_ctx, evalDentalArch, atlas, xformFn, 1, false, .bone);
    }
}
