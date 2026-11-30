//! Osteology Module 4: Pectoral Girdle (S-Clavicle, Curved Scapula) & Upper Limb (Humerus, Ulna, Radius, 27-Bone Hand) (`bone_arm.zig`).
//! Pure-Zig procedural medical osteology — zero external meshes.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const bs = @import("sculpt.zig");
const anchors_mod = @import("../anchors.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;
const LandmarkAtlas = ansur.LandmarkAtlas;
const QuadMesh = qm.QuadMesh;
const AnatomyScene = sys.AnatomyScene;

// =============================================================================
// LOCAL-TO-WORLD ORTHONORMAL FRAME TRANSFORM FOR SDF EXTRACTION
// =============================================================================

const FrameXform = struct {
    atlas: *const LandmarkAtlas,
    bone: Bone,
    origin: Vec3,
    ux: Vec3,
    uy: Vec3,
    uz: Vec3,

    fn map(self: FrameXform, lp: Vec3) Vec3 {
        const bp = self.origin
            .add(self.ux.mul(lp.x))
            .add(self.uy.mul(lp.y))
            .add(self.uz.mul(lp.z));
        return self.atlas.pt(self.bone, bp);
    }

    fn needsFlip(self: FrameXform) bool {
        return self.ux.cross(self.uy).dot(self.uz) < 0.0;
    }
};

fn vLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

fn vLerp(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.mul(1.0 - t).add(b.mul(t));
}

/// Exact overflow-free 3D rounded triangle plate SDF (uses i32 inside-test, avoiding Zig 0.17 i2 sign() overflow!).
fn sdTriPlate(p: Vec3, a: Vec3, b: Vec3, c: Vec3, half_thick: f32) f32 {
    const ba = b.sub(a);
    const pa = p.sub(a);
    const cb = c.sub(b);
    const pb = p.sub(b);
    const ac = a.sub(c);
    const pc = p.sub(c);
    const nor = ba.cross(ac);
    const nor2 = nor.dot(nor);
    if (nor2 < 1e-12) return bs.sdCapsule(p, a, b, half_thick);

    const in0: i32 = if (ba.cross(nor).dot(pa) >= 0.0) 1 else -1;
    const in1: i32 = if (cb.cross(nor).dot(pb) >= 0.0) 1 else -1;
    const in2: i32 = if (ac.cross(nor).dot(pc) >= 0.0) 1 else -1;

    var d2: f32 = 0.0;
    if (in0 + in1 + in2 < 2) {
        const e0 = ba.mul(std.math.clamp(ba.dot(pa) / @max(ba.dot(ba), 1e-10), 0.0, 1.0)).sub(pa);
        const e1 = cb.mul(std.math.clamp(cb.dot(pb) / @max(cb.dot(cb), 1e-10), 0.0, 1.0)).sub(pb);
        const e2 = ac.mul(std.math.clamp(ac.dot(pc) / @max(ac.dot(ac), 1e-10), 0.0, 1.0)).sub(pc);
        d2 = @min(e0.dot(e0), @min(e1.dot(e1), e2.dot(e2)));
    } else {
        const dn = nor.dot(pa);
        d2 = dn * dn / nor2;
    }
    return @sqrt(d2) - half_thick;
}

// =============================================================================
// 1. S-CURVED CLAVICLE (Continuous C-infinity Analytical S-Curve SDF — Zero Lumps!)
// =============================================================================

const ClavicleCtx = struct {
    len: f32,
    k: f32,
    br: f32,
    s_amp_med: f32,
    s_amp_lat: f32,

    /// Smooth physiological clavicle S-curve centerline:
    /// x: 0 (sternal end) -> len (acromial end)
    /// y: superior (+Y)
    /// z: anterior (+Z)
    fn centerAt(self: ClavicleCtx, t: f32) Vec3 {
        const tc = std.math.clamp(t, 0.0, 1.0);
        const s1 = @sin(tc * std.math.pi);
        const s2 = @sin(tc * std.math.tau);
        // Medial 2/3 boldly convex anteriorly (+Z), lateral 1/3 concave anteriorly (-Z) arching over coracoid!
        const z = self.s_amp_med * s1 * (1.0 - 0.65 * tc) + self.s_amp_lat * s2;
        // Graceful anatomical vertical S: dips slightly at sternoclavicular end, rises smoothly toward acromion!
        const y = -0.0045 * self.k * s1 * (1.0 - 1.9 * tc) + 0.0020 * self.k * s1;
        return Vec3.init(tc * self.len, y, z);
    }

    fn tangentAt(self: ClavicleCtx, t: f32) Vec3 {
        const eps: f32 = 0.004;
        const a = self.centerAt(@max(0.0, t - eps));
        const b = self.centerAt(@min(1.0, t + eps));
        const d = b.sub(a);
        return if (d.dot(d) > 1e-10) d.norm() else Vec3.init(1, 0, 0);
    }

    fn eval(self: ClavicleCtx, p: Vec3) f32 {
        const br = self.br;

        // Exact closest curve parameter t via 3 fast damped Newton projections along monotonic X curve!
        var t = std.math.clamp(p.x / @max(self.len, 0.05), 0.0, 1.0);
        for (0..3) |_| {
            const c = self.centerAt(t);
            const tan = self.tangentAt(t);
            const proj = p.sub(c).dot(tan);
            t = std.math.clamp(t + proj / @max(self.len, 0.05), 0.0, 1.0);
        }

        const c = self.centerAt(t);
        const tan = self.tangentAt(t);
        const up = Vec3.init(0, 1, 0).sub(tan.mul(tan.y)).norm();
        const ant = up.cross(tan).norm(); // anterior-posterior perpendicular axis

        const rel = p.sub(c);
        const dt = rel.dot(tan); // nonzero only past t=0 or t=1 ends!
        const dv = rel.dot(up);
        const dw = rel.dot(ant);

        // Smooth C-infinity anatomical cross-section along clavicle:
        // - Sternal end (t -> 0): robust prismatic/bulbous knob (tall & deep!)
        // - Mid shaft (t ~ 0.35..0.58): sleek rounded-triangular shaft
        // - Lateral 1/3 (t -> 1): flattens superoinferiorly while broadening anteroposteriorly into flat acromial paddle!
        const st_w = std.math.pow(f32, @max(0.0, 1.0 - t / 0.25), 2.0);
        const lat_w = bs.smoothstep(0.54, 0.96, t);

        const ry = (0.0058 + 0.0052 * st_w - 0.0011 * lat_w) * br; // superoinferior half-height
        const rz = (0.0064 + 0.0044 * st_w + 0.0056 * lat_w) * br; // anteroposterior half-width
        const r_end = @min(ry, rz);

        // Exact ellipsoidal tube cross-section distance
        const k0 = @sqrt((dv / ry) * (dv / ry) + (dw / rz) * (dw / rz) + (dt / r_end) * (dt / r_end));
        var d: f32 = if (k0 < 1e-5) -r_end else blk: {
            const k1 = @sqrt((dv / (ry * ry)) * (dv / (ry * ry)) + (dw / (rz * rz)) * (dw / (rz * rz)) + (dt / (r_end * r_end)) * (dt / (r_end * r_end)));
            break :blk k0 * (k0 - 1.0) / @max(k1, 1e-6);
        };

        // Prismatic sternal head flare + flattened sternoclavicular articular facet
        const c_st = self.centerAt(0.015);
        const st_knob = bs.sdEllipsoid(p, c_st.add(Vec3.init(-0.001 * br, 0.0015 * br, 0.0)), Vec3.init(0.0085, 0.0112, 0.0102).mul(br));
        d = bs.smin(d, st_knob, 0.0038 * br);
        d = bs.smax(d, bs.sdPlane(p, Vec3.init(-0.0045 * br, 0, 0), Vec3.init(-1, -0.15, 0.15)), 0.0022 * br);

        // Broad flat acromial end bevel meeting AC joint
        const c_ac = self.centerAt(0.97);
        const ac_pad = bs.sdEllipsoid(p, c_ac.add(Vec3.init(0.002 * br, 0.0, -0.001 * br)), Vec3.init(0.0125, 0.0048, 0.0122).mul(br));
        d = bs.smin(d, ac_pad, 0.0035 * br);
        d = bs.smax(d, bs.sdPlane(p, Vec3.init(self.len + 0.004 * br, 0, 0), Vec3.init(1, -0.12, -0.18)), 0.0020 * br);

        // Conoid tubercle on posteroinferior surface of lateral 1/3 (right above coracoid!)
        const c_con = self.centerAt(0.75).add(Vec3.init(0, -0.0046 * br, -0.0065 * br));
        d = bs.smin(d, bs.sdEllipsoid(p, c_con, Vec3.init(0.0068, 0.0040, 0.0052).mul(br)), 0.0032 * br);

        // Subtle inferior subclavian groove along middle third
        const sg_a = self.centerAt(0.28).add(Vec3.init(0, -0.0074 * br, 0));
        const sg_b = self.centerAt(0.60).add(Vec3.init(0, -0.0070 * br, 0));
        d = bs.sdSub(d, bs.sdCapsule(p, sg_a, sg_b, 0.0028 * br), 0.0025 * br);

        return d;
    }
};

// =============================================================================
// 2. CURVED TRIANGULAR SCAPULA (Solid Rib-Conforming Curved Blade, Fossae,
//    Oblique Scapular Spine, Broad Overhanging Acromion, Concave Glenoid, Hooked Coracoid!)
// =============================================================================

const ScapulaCtx = struct {
    // Local frame:
    // +X = lateral (toward glenoid / acromion)
    // +Y = superior (inferior angle -> superior border)
    // +Z = posterior (outward from posterior ribcage)
    v_sup_med: Vec3,
    v_spine_med: Vec3,
    v_inf: Vec3,
    v_neck: Vec3,
    p_glenoid: Vec3,
    p_acro_root: Vec3,
    p_acro_mid: Vec3,
    p_acro_tip: Vec3,
    p_cor_base: Vec3,
    p_cor_knee: Vec3,
    p_cor_tip: Vec3,
    glen_dir: Vec3,
    k: f32,
    br: f32,
    curve_x: f32,
    curve_y: f32,

    /// Rib-conforming posterior arch Z surface of the scapular blade at local (x, y).
    fn bladeSurfZ(self: ScapulaCtx, x: f32, y: f32) f32 {
        // Organic posterior bow (+Z in middle) curving anteriorly (-Z) laterally & vertically around ribcage,
        // creating the genuine concave anterior SUBSCAPULAR FOSSA!
        const base_arch = 0.0095 * self.k - self.curve_x * (x * x) - self.curve_y * (y * y);
        // Subtle organic posterior concavity in the infraspinous fossa below the spine (never thins the bone!)
        const inf_cx = 0.5 * (self.v_inf.x + self.v_spine_med.x) + 0.016 * self.k;
        const inf_cy = 0.54 * self.v_inf.y + 0.46 * self.v_spine_med.y;
        const dx = (x - inf_cx) / (0.036 * self.k);
        const dy = (y - inf_cy) / (0.048 * self.k);
        const fossa_dimple = -0.0032 * self.br * @exp(-0.5 * (dx * dx + dy * dy));
        // Subtle concave supraspinous fossa above the spine!
        const sup_cx = 0.5 * (self.v_sup_med.x + self.v_neck.x);
        const sup_cy = 0.5 * (self.v_sup_med.y + self.v_spine_med.y) + 0.008 * self.k;
        const sdx = (x - sup_cx) / (0.034 * self.k);
        const sdy = (y - sup_cy) / (0.018 * self.k);
        const supra_dimple = -0.0022 * self.br * @exp(-0.5 * (sdx * sdx + sdy * sdy));
        return base_arch + fossa_dimple + supra_dimple;
    }

    fn eval(self: ScapulaCtx, p: Vec3) f32 {
        const br = self.br;
        const k = self.k;

        // --- 1. SOLID CURVED RIB-CONFORMING TRIANGULAR SCAPULAR BLADE (100% WATERTIGHT!) ---
        const z_s = self.bladeSurfZ(p.x, p.y);
        const pb = Vec3.init(p.x, p.y, p.z - z_s);

        // Two triangles sharing (v_spine_med -> v_neck) + soft rounded inferior & superior corner arcs
        // (eliminates rigid sharp Dorito corners and matches real Gray's Anatomy scapular silhouette!)
        const d_tri_hi = sdTriPlate(pb, self.v_sup_med, self.v_spine_med, self.v_neck, 0.0);
        const d_tri_lo = sdTriPlate(pb, self.v_spine_med, self.v_inf, self.v_neck, 0.0);
        const d_sheet = @min(d_tri_hi, d_tri_lo);

        const h_thick = 0.0033 * br;
        var blade = d_sheet - h_thick;

        // Broad, thick, smoothly rounded U-shaped INFERIOR ANGLE (anatomical teres major origin!)
        const inf_pad = bs.sdEllipsoid(pb, self.v_inf.add(Vec3.init(0.008 * k, 0.014 * k, 0)), Vec3.init(0.017 * k, 0.019 * k, 0.0052 * br));
        blade = bs.smin(blade, inf_pad, 0.008 * br);

        // Softly rounded SUPERIOR ANGLE (sits gracefully below clavicle line!)
        const sup_pad = bs.sdEllipsoid(pb, self.v_sup_med.add(Vec3.init(0.008 * k, -0.005 * k, 0)), Vec3.init(0.013 * k, 0.011 * k, 0.0046 * br));
        blade = bs.smin(blade, sup_pad, 0.007 * br);

        // Stout reinforced LATERAL (AXILLARY) BORDER pillar supporting the glenoid neck!
        const ax_a = self.v_inf.add(Vec3.init(0.008 * br, 0.012 * k, 0.0));
        const ax_b = self.v_neck.add(Vec3.init(-0.002 * br, -0.014 * k, -0.001 * br));
        const lat_pillar = bs.sdRoundCone(pb, ax_a, ax_b, 0.0062 * br, 0.0084 * br);
        blade = bs.smin(blade, lat_pillar, 0.006 * br);

        // Gently convex MEDIAL (VERTEBRAL) BORDER (subtle anatomical bow toward spine!)
        const med_mid = vLerp(self.v_inf, self.v_spine_med, 0.52).add(Vec3.init(-0.004 * k, 0, 0));
        const med_lo1 = bs.sdRoundCone(pb, self.v_inf.add(Vec3.init(0.002 * k, 0.006 * k, 0)), med_mid, 0.0056 * br, 0.0048 * br);
        const med_lo2 = bs.sdRoundCone(pb, med_mid, self.v_spine_med, 0.0048 * br, 0.0046 * br);
        const med_hi = bs.sdRoundCone(pb, self.v_spine_med, self.v_sup_med.add(Vec3.init(0.004 * k, -0.004 * k, 0)), 0.0046 * br, 0.0044 * br);
        blade = bs.smin(blade, bs.smin(med_lo1, bs.smin(med_lo2, med_hi, 0.004 * br), 0.004 * br), 0.005 * br);

        // Crisp U-shaped SUPRASCAPULAR NOTCH carved cleanly into superior border just medial to coracoid base!
        const notch_c = vLerp(self.v_sup_med, self.v_neck, 0.70).add(Vec3.init(0.0, 0.003 * k, 0.0));
        const notch_cyl = bs.sdCapsule(pb, notch_c.add(Vec3.init(0, 0, -0.025 * k)), notch_c.add(Vec3.init(0, 0, 0.025 * k)), 0.0064 * br);
        blade = bs.sdSub(blade, notch_cyl, 0.0022 * br);

        var d = blade;

        // --- 2. BOLD OBLIQUE SCAPULAR SPINE + SPINOGLENOID ARCH + BROAD OVERHANGING ACROMION ROOF ---
        const sp_z0 = self.bladeSurfZ(self.v_spine_med.x + 0.005 * k, self.v_spine_med.y);
        const sp0 = Vec3.init(self.v_spine_med.x + 0.005 * k, self.v_spine_med.y, sp_z0 + 0.004 * br);
        const sp1 = vLerp(sp0, self.p_acro_root, 0.50).add(Vec3.init(0, 0.004 * k, 0.0195 * br));
        const sp2 = self.p_acro_root;

        // Solid continuous triangular spine fin rising prominently off the posterior curved blade!
        const sp_b_mid = Vec3.init(sp1.x, sp1.y - 0.004 * k, self.bladeSurfZ(sp1.x, sp1.y - 0.004 * k));
        const sp_b_lat = Vec3.init(self.v_neck.x - 0.012 * k, self.v_neck.y + 0.005 * k, self.bladeSurfZ(self.v_neck.x - 0.012 * k, self.v_neck.y + 0.005 * k));
        const fin_a = sdTriPlate(p, sp0, sp1, sp_b_mid, 0.0040 * br);
        const fin_b = sdTriPlate(p, sp1, sp2, sp_b_lat, 0.0042 * br);
        const fin_c = sdTriPlate(p, sp_b_mid, sp_b_lat, sp1, 0.0040 * br);
        const spine_wall = bs.smin(fin_a, bs.smin(fin_b, fin_c, 0.003 * br), 0.003 * br);

        // Bold palpable subcutaneous CREST OF SCAPULAR SPINE (flared lips + deltoid tubercle!)
        const crest_a = bs.sdFlatCapsule(p, sp0, sp1, Vec3.init(0, 1, 0.2), 0.0050 * br, 0.0080 * br, 0.0042 * br, 0.0060 * br);
        const crest_b = bs.sdFlatCapsule(p, sp1, sp2, Vec3.init(0, 1, 0.15), 0.0080 * br, 0.0102 * br, 0.0060 * br, 0.0054 * br);
        const delt_tub = bs.sdEllipsoid(p, vLerp(sp0, sp1, 0.52).add(Vec3.init(0, -0.0052 * br, 0.0038 * br)), Vec3.init(0.012, 0.0062, 0.0062).mul(br));
        var spine = bs.smin(spine_wall, bs.smin(crest_a, crest_b, 0.004 * br), 0.0038 * br);
        spine = bs.smin(spine, delt_tub, 0.0035 * br);

        // Broad, flat, paddle-like ACROMION ROOF sweeping around the acromial angle & overhanging humeral greater tubercle!
        const acro_a = bs.sdFlatCapsule(p, self.p_acro_root, self.p_acro_mid, Vec3.init(0, 1, 0), 0.0115 * br, 0.0145 * br, 0.0048 * br, 0.0045 * br);
        const acro_b = bs.sdFlatCapsule(p, self.p_acro_mid, self.p_acro_tip, Vec3.init(0, 1, 0), 0.0145 * br, 0.0125 * br, 0.0045 * br, 0.0042 * br);
        const acro_hood = bs.sdEllipsoid(p, vLerp(self.p_acro_mid, self.p_acro_tip, 0.50).add(Vec3.init(0.002 * br, 0, -0.002 * br)), Vec3.init(0.0155, 0.0046, 0.0165).mul(br));
        const acromion = bs.smin(bs.smin(acro_a, acro_b, 0.0048 * br), acro_hood, 0.0045 * br);

        d = bs.smin(d, bs.smin(spine, acromion, 0.0050 * br), 0.0042 * br);

        // Carve clean SPINOGLENOID NOTCH arch between scapular neck and overhanging acromion root
        const sgn_a = self.p_glenoid.add(Vec3.init(-0.012 * br, 0.002 * br, 0.009 * br));
        const sgn_b = sgn_a.add(Vec3.init(0.0, 0.015 * br, 0.005 * br));
        d = bs.sdSub(d, bs.sdCapsule(p, sgn_a, sgn_b, 0.0056 * br), 0.0022 * br);

        // --- 3. SCAPULAR NECK + CONCAVE PEAR-SHAPED GLENOID CAVITY (SOCKET) ---
        const neck_c = Vec3.init(self.v_neck.x, self.v_neck.y, self.bladeSurfZ(self.v_neck.x, self.v_neck.y));
        const neck_col = bs.sdRoundCone(p, neck_c, self.p_glenoid.sub(self.glen_dir.mul(0.005 * br)), 0.0110 * br, 0.0132 * br);
        const gf = bs.makeFrame(self.glen_dir, Vec3.init(0, 1, 0));
        const glen_lo = bs.sdEllipsoidFrame(p, self.p_glenoid.add(Vec3.init(0, -0.0038 * br, 0)), gf.ux, gf.uy, gf.uz, Vec3.init(0.0142, 0.0098, 0.0162).mul(br));
        const glen_hi = bs.sdEllipsoidFrame(p, self.p_glenoid.add(Vec3.init(0, 0.0068 * br, 0)), gf.ux, gf.uy, gf.uz, Vec3.init(0.0108, 0.0088, 0.0124).mul(br));
        const supra_t = bs.sdSphere(p, self.p_glenoid.add(Vec3.init(-0.002 * br, 0.0182 * br, 0)), 0.0050 * br);
        const infra_t = bs.sdSphere(p, self.p_glenoid.add(Vec3.init(-0.003 * br, -0.0192 * br, 0)), 0.0058 * br);
        var glenoid = bs.smin(neck_col, bs.smin(glen_lo, glen_hi, 0.005 * br), 0.0045 * br);
        glenoid = bs.smin(glenoid, bs.smin(supra_t, infra_t, 0.002 * br), 0.0035 * br);

        // Smooth deeply-carved concave oval GLENOID FOSSA facing humeral head!
        const cup_c = self.p_glenoid.add(self.glen_dir.mul(0.0132 * br));
        const cup = bs.sdEllipsoidFrame(p, cup_c, gf.ux, gf.uy, gf.uz, Vec3.init(0.0126, 0.0112, 0.0174).mul(br));
        glenoid = bs.sdSub(glenoid, cup, 0.0028 * br);
        d = bs.smin(d, glenoid, 0.0045 * br);

        // --- 4. BOLD HOOKED FINGER-LIKE CORACOID PROCESS (Crow's beak projecting anteriorly under clavicle!) ---
        const cor_stem = bs.sdRoundCone(p, self.p_cor_base, self.p_cor_knee, 0.0076 * br, 0.0064 * br);
        const cor_beak = bs.sdRoundCone(p, self.p_cor_knee, self.p_cor_tip, 0.0064 * br, 0.0052 * br);
        const cor_tip_b = bs.sdEllipsoid(p, self.p_cor_tip, Vec3.init(0.0062, 0.0052, 0.0065).mul(br));
        const coracoid = bs.smin(bs.smin(cor_stem, cor_beak, 0.0038 * br), cor_tip_b, 0.0028 * br);
        d = bs.smin(d, coracoid, 0.0040 * br);

        return d;
    }
};

// =============================================================================
// 3. HUMERUS (Head, Tubercles, Crisp Bicipital Groove, Sleek Shaft, Deltoid Ridge,
//    Supracondylar Ridges, Epicondyles, Spool Trochlea, Capitulum, NON-PERFORATING Fossae!)
// =============================================================================

const HumerusCtx = struct {
    len: f32,
    k: f32,
    br: f32,

    // +X = lateral, +Y = distal (0 = humeral head center, len = elbow axis), +Z = anterior
    fn eval(self: HumerusCtx, p: Vec3) f32 {
        const L = self.len;
        const br = self.br;
        const k = self.k;

        // --- A. PROXIMAL EPIPHYSIS ---
        const c_head = Vec3.init(-0.0094 * br, -0.0015 * k, -0.0022 * br);
        const head_ball = bs.sdEllipsoid(p, c_head, Vec3.init(0.0194, 0.0190, 0.0185).mul(br));
        const p_neck = Vec3.init(0.0010 * br, 0.021 * k, 0.0);
        const meta_neck = bs.sdRoundCone(p, c_head.add(Vec3.init(0.006 * br, 0.005 * k, 0.0)), p_neck, 0.0148 * br, 0.0110 * br);
        var prox = bs.smin(head_ball, meta_neck, 0.0045 * br);

        // Anatomical neck constriction groove separating spherical articular head from tubercles
        const neck_ax = Vec3.init(-0.74, -0.65, -0.18).norm();
        prox = bs.sdSub(prox, bs.sdTorus(p, c_head.add(neck_ax.mul(-0.0048 * br)), neck_ax, 0.0196 * br, 0.0034 * br), 0.0025 * br);

        // Bold GREATER TUBERCLE (lateral-superior-posterior) & LESSER TUBERCLE (anterior-medial)
        const gt_a = Vec3.init(0.0120 * br, 0.0015 * k, -0.0032 * br);
        const gt_b = Vec3.init(0.0088 * br, 0.0185 * k, -0.0015 * br);
        const greater_tub = bs.smin(
            bs.sdEllipsoid(p, gt_a, Vec3.init(0.0106, 0.0118, 0.0114).mul(br)),
            bs.sdRoundCone(p, gt_a, gt_b, 0.0098 * br, 0.0080 * br),
            0.004 * br,
        );
        const lesser_tub = bs.sdEllipsoid(p, Vec3.init(-0.0042 * br, 0.0085 * k, 0.0128 * br), Vec3.init(0.0078, 0.0092, 0.0086).mul(br));
        prox = bs.smin(prox, greater_tub, 0.0038 * br);
        prox = bs.smin(prox, lesser_tub, 0.0032 * br);

        // Crisp, unmistakable INTERTUBERCULAR (BICIPITAL) GROOVE descending between both tubercles!
        const bg_top = Vec3.init(0.0038 * br, -0.004 * k, 0.0126 * br);
        const bg_bot = Vec3.init(0.0014 * br, 0.056 * k, 0.0098 * br);
        prox = bs.sdSub(prox, bs.sdRoundCone(p, bg_top, bg_bot, 0.0058 * br, 0.0038 * br), 0.0020 * br);

        // --- B. SLEEK CONTINUOUS SHAFT + SUBTLE DELTOID TUBEROSITY + SUPRACONDYLAR RIDGES ---
        const s0 = Vec3.init(0.0010 * br, 0.019 * k, 0.0);
        const s1 = Vec3.init(0.0005 * br, L * 0.36, -0.0012 * br);
        const s2 = Vec3.init(0.0000, L * 0.66, -0.0016 * br);
        const s3 = Vec3.init(-0.0008 * br, L * 0.89, 0.0012 * br);

        const sh_hi = bs.sdRoundCone(p, s0, s1, 0.0110 * br, 0.0096 * br);
        const sh_mid = bs.sdRoundCone(p, s1, s2, 0.0096 * br, 0.0090 * br);
        // Distal shaft widens mediolaterally while keeping thick enough AP septum (~9.5mm) so fossae NEVER perforate!
        const sh_lo = bs.sdFlatCapsule(p, s2, s3, Vec3.init(0, 0, 1), 0.0096 * br, 0.0178 * br, 0.0086 * br, 0.0082 * br);
        var shaft = bs.smin(sh_hi, bs.smin(sh_mid, sh_lo, 0.0065 * br), 0.0065 * br);

        // Smooth anatomical lateral DELTOID TUBEROSITY ridge (no abrupt lump!)
        const dt_a = Vec3.init(0.0050 * br, L * 0.30, 0.0012 * br);
        const dt_b = Vec3.init(0.0046 * br, L * 0.48, 0.0018 * br);
        const deltoid_ridge = bs.sdFlatCapsule(p, dt_a, dt_b, Vec3.init(0, 0, 1), 0.0052 * br, 0.0038 * br, 0.0048 * br, 0.0038 * br);
        shaft = bs.smin(shaft, deltoid_ridge, 0.0075 * br);

        // Subtle oblique posterior-lateral spiral groove
        const rg_a = Vec3.init(-0.003 * br, L * 0.38, -0.0115 * br);
        const rg_b = Vec3.init(0.009 * br, L * 0.56, -0.0085 * br);
        shaft = bs.sdSub(shaft, bs.sdCapsule(p, rg_a, rg_b, 0.0032 * br), 0.0042 * br);

        // Sharp MEDIAL & LATERAL SUPRACONDYLAR RIDGES flaring cleanly into epicondyles
        const med_supra = bs.sdFlatCapsule(
            p,
            Vec3.init(-0.0072 * br, L * 0.67, -0.0012 * br),
            Vec3.init(-0.0260 * br, L - 0.0065 * k, -0.0022 * br),
            Vec3.init(0, 0, 1),
            0.0045 * br,
            0.0062 * br,
            0.0040 * br,
            0.0052 * br,
        );
        const lat_supra = bs.sdFlatCapsule(
            p,
            Vec3.init(0.0070 * br, L * 0.64, -0.0010 * br),
            Vec3.init(0.0212 * br, L - 0.0075 * k, -0.0010 * br),
            Vec3.init(0, 0, 1),
            0.0048 * br,
            0.0058 * br,
            0.0040 * br,
            0.0048 * br,
        );
        shaft = bs.smin(shaft, bs.smin(med_supra, lat_supra, 0.003 * br), 0.0048 * br);

        var d = bs.smin(prox, shaft, 0.0055 * br);

        // --- C. DISTAL EPIPHYSIS (Bold Medial Epicondyle, Spool Trochlea, Capitulum, NON-PERFORATING Fossae!) ---
        const med_epi = bs.sdEllipsoid(p, Vec3.init(-0.0272 * br, L - 0.0062 * k, -0.0025 * br), Vec3.init(0.0096, 0.0076, 0.0072).mul(br));
        const lat_epi = bs.sdEllipsoid(p, Vec3.init(0.0215 * br, L - 0.0075 * k, -0.0012 * br), Vec3.init(0.0072, 0.0070, 0.0068).mul(br));

        const cond_bar = bs.sdFlatCapsule(
            p,
            Vec3.init(-0.022 * br, L - 0.005 * k, 0.0005 * br),
            Vec3.init(0.0185 * br, L - 0.005 * k, 0.0012 * br),
            Vec3.init(0, 0, 1),
            0.0078 * br,
            0.0072 * br,
            0.0070 * br,
            0.0066 * br,
        );

        // Asymmetric hourglass spool TROCHLEA (medial lip extends lower -> real carrying angle!)
        const troch_y = L + 0.0025 * k;
        const troch_z = 0.0038 * br;
        const troch_med_lip = bs.sdEllipsoid(p, Vec3.init(-0.0118 * br, troch_y + 0.0020 * k, troch_z), Vec3.init(0.0048, 0.0098, 0.0100).mul(br));
        const troch_lat_lip = bs.sdEllipsoid(p, Vec3.init(-0.0004 * br, troch_y + 0.0004 * k, troch_z), Vec3.init(0.0044, 0.0086, 0.0088).mul(br));
        const troch_core = bs.sdCapsule(p, Vec3.init(-0.012 * br, troch_y + 0.0012 * k, troch_z), Vec3.init(-0.0004 * br, troch_y + 0.0002 * k, troch_z), 0.0066 * br);
        var trochlea = bs.smin(troch_core, bs.smin(troch_med_lip, troch_lat_lip, 0.0025 * br), 0.0028 * br);
        trochlea = bs.sdSub(trochlea, bs.sdTorus(p, Vec3.init(-0.0062 * br, troch_y + 0.0010 * k, troch_z), Vec3.init(1.0, -0.10, 0.0), 0.0102 * br, 0.0036 * br), 0.0016 * br);

        // Smooth spherical CAPITULUM on anterior-lateral distal aspect
        const capitulum = bs.sdEllipsoid(p, Vec3.init(0.0114 * br, L + 0.0012 * k, 0.0056 * br), Vec3.init(0.0086, 0.0088, 0.0092).mul(br));

        var distal = bs.smin(cond_bar, bs.smin(med_epi, lat_epi, 0.003 * br), 0.004 * br);
        distal = bs.smin(distal, bs.smin(trochlea, capitulum, 0.0022 * br), 0.0032 * br);
        distal = bs.sdSub(distal, bs.sdTorus(p, Vec3.init(0.0036 * br, L + 0.001 * k, 0.005 * br), Vec3.init(1, 0, 0), 0.0105 * br, 0.0025 * br), 0.0015 * br);

        d = bs.smin(d, distal, 0.004 * br);

        // DEEP POSTERIOR OLECRANON FOSSA & ANTERIOR CORONOID/RADIAL FOSSAE — guaranteed ~4.5mm intact bony septum (ZERO perforation!)
        const olec_fossa = bs.sdEllipsoid(p, Vec3.init(-0.0035 * br, L - 0.0145 * k, -0.0138 * br), Vec3.init(0.0096, 0.0090, 0.0088).mul(br));
        const cor_fossa = bs.sdEllipsoid(p, Vec3.init(-0.0045 * br, L - 0.0128 * k, 0.0135 * br), Vec3.init(0.0070, 0.0065, 0.0070).mul(br));
        const rad_fossa = bs.sdEllipsoid(p, Vec3.init(0.0106 * br, L - 0.0128 * k, 0.0135 * br), Vec3.init(0.0058, 0.0060, 0.0066).mul(br));
        d = bs.sdSub(d, olec_fossa, 0.0020 * br);
        d = bs.sdSub(d, cor_fossa, 0.0018 * br);
        d = bs.sdSub(d, rad_fossa, 0.0018 * br);

        return d;
    }
};

// =============================================================================
// 4. ULNA (Crisp C-Wrench Olecranon, Trochlear Notch, Beak Coronoid, Radial Notch,
//    Triangular Shaft, Distal Ulnar Head & Styloid Process!)
// =============================================================================

const UlnaCtx = struct {
    len: f32,
    k: f32,
    br: f32,

    fn eval(self: UlnaCtx, p: Vec3) f32 {
        const L = self.len;
        const br = self.br;
        const k = self.k;

        // --- A. PROXIMAL C-WRENCH EPIPHYSIS ---
        const ol_top = Vec3.init(0.0, -0.0168 * k, -0.0102 * br);
        const ol_beak = Vec3.init(0.0, -0.0145 * k, 0.0012 * br);
        const ol_base = Vec3.init(0.0, 0.014 * k, -0.0072 * br);
        const olec_back = bs.sdFlatCapsule(p, ol_top, ol_base, Vec3.init(1, 0, 0), 0.0090 * br, 0.0094 * br, 0.0090 * br, 0.0080 * br);
        const olec_hood = bs.sdEllipsoid(p, vLerp(ol_top, ol_beak, 0.54), Vec3.init(0.0084, 0.0064, 0.0106).mul(br));
        const olec_tip = bs.sdSphere(p, ol_beak, 0.0050 * br);

        // Crisp anterior beak CORONOID PROCESS (leaner & sharper!)
        const cor_root = Vec3.init(0.0, 0.0135 * k, -0.002 * br);
        const cor_tip = Vec3.init(0.0, 0.0120 * k, 0.0118 * br);
        const coronoid = bs.sdFlatCapsule(p, cor_root, cor_tip, Vec3.init(0, 1, 0), 0.0086 * br, 0.0062 * br, 0.0060 * br, 0.0040 * br);
        const u_tub = bs.sdEllipsoid(p, Vec3.init(-0.0005 * br, 0.0235 * k, 0.0052 * br), Vec3.init(0.0054, 0.0078, 0.0052).mul(br));

        var prox = bs.smin(olec_back, bs.smin(olec_hood, olec_tip, 0.0028 * br), 0.0032 * br);
        prox = bs.smin(prox, bs.smin(coronoid, u_tub, 0.0030 * br), 0.0036 * br);

        // Deeply carved smooth crescent TROCHLEAR NOTCH hugging humeral trochlea!
        const tn_a = Vec3.init(-0.018 * br, -0.0005 * k, 0.0046 * br);
        const tn_b = Vec3.init(0.018 * br, -0.0005 * k, 0.0046 * br);
        prox = bs.sdSub(prox, bs.sdCapsule(p, tn_a, tn_b, 0.0104 * br), 0.0020 * br);

        // Lateral concave RADIAL NOTCH cradling discoid radial head
        const rad_notch = bs.sdEllipsoid(p, Vec3.init(0.0112 * br, 0.0125 * k, 0.0045 * br), Vec3.init(0.0062, 0.0065, 0.0072).mul(br));
        prox = bs.sdSub(prox, rad_notch, 0.0020 * br);

        // --- B. TAPERING TRIANGULAR SHAFT ---
        const s0 = Vec3.init(0.0, 0.022 * k, -0.0025 * br);
        const s1 = Vec3.init(-0.0032 * br, L * 0.36, -0.0046 * br);
        const s2 = Vec3.init(-0.0020 * br, L * 0.70, -0.0028 * br);
        const s3 = Vec3.init(0.0, L - 0.010 * k, 0.0);

        const sh0 = bs.sdRoundCone(p, s0, s1, 0.0078 * br, 0.0064 * br);
        const sh1 = bs.sdRoundCone(p, s1, s2, 0.0064 * br, 0.0052 * br);
        const sh2 = bs.sdRoundCone(p, s2, s3, 0.0052 * br, 0.0046 * br);
        var shaft = bs.smin(sh0, bs.smin(sh1, sh2, 0.005 * br), 0.005 * br);

        // Sharp interosseous border ridge facing the radius
        const ic_a = Vec3.init(0.0038 * br, L * 0.18, 0.0014 * br);
        const ic_b = Vec3.init(0.0022 * br, L * 0.76, 0.0014 * br);
        shaft = bs.smin(shaft, bs.sdFlatCapsule(p, ic_a, ic_b, Vec3.init(0, 0, 1), 0.0036 * br, 0.0024 * br, 0.0022 * br, 0.0018 * br), 0.0035 * br);

        var d = bs.smin(prox, shaft, 0.0042 * br);

        // --- C. DISTAL ULNAR HEAD + POSTEROMEDIAL ULNAR STYLOID ---
        const head_c = Vec3.init(0.0, L - 0.003 * k, 0.0);
        const u_head = bs.sdEllipsoid(p, head_c, Vec3.init(0.0068, 0.0066, 0.0068).mul(br));
        const sty_a = Vec3.init(-0.0030 * br, L - 0.001 * k, -0.0032 * br);
        const sty_b = Vec3.init(-0.0040 * br, L + 0.0072 * k, -0.0046 * br);
        const u_styloid = bs.sdRoundCone(p, sty_a, sty_b, 0.0034 * br, 0.0021 * br);
        d = bs.smin(d, bs.smin(u_head, u_styloid, 0.0022 * br), 0.0035 * br);

        return d;
    }
};

// =============================================================================
// 5. RADIUS (Discoid Button Radial Head + Concave Fovea, Neck, Tuberosity,
//    Laterally Bowed Shaft, Wide Cupped Wrist + Lister's Tubercle + Radial Styloid!)
// =============================================================================

const RadiusCtx = struct {
    len: f32,
    k: f32,
    br: f32,

    fn eval(self: RadiusCtx, p: Vec3) f32 {
        const L = self.len;
        const br = self.br;
        const k = self.k;

        // --- A. PROXIMAL DISCOID BUTTON RADIAL HEAD + CONCAVE SUPERIOR FOVEA ---
        const head_disc = bs.sdEllipsoid(p, Vec3.init(0.0, 0.0048 * k, 0.0), Vec3.init(0.0094, 0.0052, 0.0092).mul(br));
        const head_collar = bs.sdTorus(p, Vec3.init(0.0, 0.0048 * k, 0.0), Vec3.init(0, 1, 0), 0.0066 * br, 0.0032 * br);
        var rad_head = bs.smin(head_disc, head_collar, 0.0018 * br);
        const fovea = bs.sdEllipsoid(p, Vec3.init(0.0, -0.0022 * k, 0.0), Vec3.init(0.0072, 0.0052, 0.0072).mul(br));
        rad_head = bs.sdSub(rad_head, fovea, 0.0016 * br);

        // Constricted cylindrical RADIAL NECK + medial-anterior RADIAL TUBEROSITY
        const rad_neck = bs.sdRoundCone(p, Vec3.init(0.0, 0.0080 * k, 0.0), Vec3.init(0.0, 0.024 * k, 0.0), 0.0052 * br, 0.0054 * br);
        const rad_tub = bs.sdEllipsoid(p, Vec3.init(-0.0052 * br, 0.027 * k, 0.0038 * br), Vec3.init(0.0054, 0.0084, 0.0056).mul(br));
        var prox = bs.smin(rad_head, rad_neck, 0.0022 * br);
        prox = bs.smin(prox, rad_tub, 0.0032 * br);

        // --- B. LATERALLY BOWED SHAFT (Crisp Open Interosseous Space!) ---
        const s0 = Vec3.init(0.0, 0.025 * k, 0.0);
        const s1 = Vec3.init(0.0056 * br, L * 0.36, 0.0032 * br);
        const s2 = Vec3.init(0.0064 * br, L * 0.64, 0.0038 * br);
        const s3 = Vec3.init(0.0012 * br, L - 0.019 * k, 0.0014 * br);

        const sh0 = bs.sdRoundCone(p, s0, s1, 0.0056 * br, 0.0058 * br);
        const sh1 = bs.sdRoundCone(p, s1, s2, 0.0058 * br, 0.0065 * br);
        const sh2 = bs.sdFlatCapsule(p, s2, s3, Vec3.init(1, 0, 0), 0.0066 * br, 0.0118 * br, 0.0060 * br, 0.0076 * br);
        var shaft = bs.smin(sh0, bs.smin(sh1, sh2, 0.006 * br), 0.006 * br);

        const ic_a = Vec3.init(0.0010 * br, L * 0.25, -0.0010 * br);
        const ic_b = Vec3.init(0.0015 * br, L * 0.78, -0.0012 * br);
        shaft = bs.smin(shaft, bs.sdFlatCapsule(p, ic_a, ic_b, Vec3.init(1, 0, 0), 0.0032 * br, 0.0038 * br, 0.0024 * br, 0.0028 * br), 0.0035 * br);

        var d = bs.smin(prox, shaft, 0.004 * br);

        // --- C. WIDE CUPPED DISTAL RADIUS + LISTER'S TUBERCLE + RADIAL STYLOID ---
        const dist_flare = bs.sdEllipsoid(p, Vec3.init(0.0, L - 0.006 * k, 0.0010 * br), Vec3.init(0.0086, 0.0118, 0.0148).mul(br));
        const sty_a = Vec3.init(0.0, L - 0.007 * k, 0.0108 * br);
        const sty_b = Vec3.init(0.0005 * br, L + 0.0085 * k, 0.0142 * br);
        const rad_styloid = bs.sdRoundCone(p, sty_a, sty_b, 0.0056 * br, 0.0027 * br);
        // Prominent dorsal Lister's tubercle + dorsal extensor groove
        const lister = bs.sdEllipsoid(p, Vec3.init(0.0084 * br, L - 0.0085 * k, 0.0022 * br), Vec3.init(0.0036, 0.0072, 0.0036).mul(br));

        var distal = bs.smin(dist_flare, rad_styloid, 0.0032 * br);
        distal = bs.smin(distal, lister, 0.0022 * br);

        // Concave distal carpal articular cup (cradling scaphoid & lunate!)
        const carpal_cup = bs.sdEllipsoid(p, Vec3.init(-0.0014 * br, L + 0.0075 * k, -0.0005 * br), Vec3.init(0.0074, 0.0084, 0.0132).mul(br));
        distal = bs.sdSub(distal, carpal_cup, 0.0020 * br);
        // Medial ulnar notch articulating snugly with distal ulnar head
        const ulnar_notch = bs.sdEllipsoid(p, Vec3.init(0.0, L - 0.004 * k, -0.0152 * br), Vec3.init(0.0064, 0.0066, 0.0056).mul(br));
        distal = bs.sdSub(distal, ulnar_notch, 0.0018 * br);

        d = bs.smin(d, distal, 0.004 * br);
        return d;
    }
};

// =============================================================================
// 6. INDIVIDUAL CARPAL STONE SDF (8 Distinct Sculpted Cobblestone Carpals!)
// =============================================================================

const CarpalKind = enum {
    scaphoid,
    lunate,
    triquetrum,
    pisiform,
    trapezium,
    trapezoid,
    capitate,
    hamate,
};

const CarpalCtx = struct {
    kind: CarpalKind,
    rad: Vec3,
    scale: f32,

    fn eval(self: CarpalCtx, p: Vec3) f32 {
        const s = self.scale;
        const r = self.rad;
        return switch (self.kind) {
            .scaphoid => blk: {
                // Boat/peanut shape + pronounced palmar scaphoid tubercle (radial wall of carpal tunnel!)
                const body = bs.sdRoundCone(p, Vec3.init(-0.0022 * s, 0.0010 * s, -0.0026 * s), Vec3.init(0.0026 * s, -0.0018 * s, 0.0028 * s), 0.0045 * s, 0.0042 * s);
                const tub = bs.sdSphere(p, Vec3.init(0.0024 * s, -0.0048 * s, 0.0022 * s), 0.0031 * s);
                break :blk bs.smin(body, tub, 0.0020 * s);
            },
            .lunate => blk: {
                // Crescent moon: smooth convex proximal dome, concave distal cup for capitate head
                const base = bs.sdRoundBox(p, Vec3{}, r.mul(0.62), r.y * 0.42);
                const cup = bs.sdSphere(p, Vec3.init(0, 0, r.z * 1.15), r.z * 0.85);
                break :blk bs.sdSub(base, cup, 0.0016 * s);
            },
            .triquetrum => blk: {
                // Bold pyramidal ulnar proximal stone
                break :blk bs.sdRoundCone(p, Vec3.init(0.0024 * s, 0.0, 0.0), Vec3.init(-0.0028 * s, -0.0004 * s, -0.0006 * s), 0.0048 * s, 0.0036 * s);
            },
            .pisiform => blk: {
                // Iconic pea-shaped sesamoid perched palmarly on triquetrum!
                break :blk bs.sdEllipsoid(p, Vec3{}, r);
            },
            .trapezium => blk: {
                // Saddle-faceted radial distal carpal + bold palmar tubercle
                const box = bs.sdRoundBox(p, Vec3{}, r.mul(0.58), r.y * 0.45);
                const ridge = bs.sdSphere(p, Vec3.init(0.0006 * s, -0.0048 * s, 0.0010 * s), 0.0030 * s);
                break :blk bs.smin(box, ridge, 0.0018 * s);
            },
            .trapezoid => blk: {
                break :blk bs.sdRoundBox(p, Vec3{}, r.mul(0.56), r.y * 0.46);
            },
            .capitate => blk: {
                // Largest keystone carpal with rounded head nesting into lunate/scaphoid
                const head = bs.sdEllipsoid(p, Vec3.init(0, 0.0005 * s, -0.0032 * s), Vec3.init(0.0046, 0.0046, 0.0050).mul(s));
                const body = bs.sdRoundBox(p, Vec3.init(0, -0.0002 * s, 0.0022 * s), Vec3.init(0.0028, 0.0030, 0.0026).mul(s), 0.0024 * s);
                break :blk bs.smin(head, body, 0.0022 * s);
            },
            .hamate => blk: {
                // Wedge body + crisp palmar HOOK OF HAMATE (ulnar wall of carpal tunnel!)
                const body = bs.sdRoundBox(p, Vec3.init(0, 0.0008 * s, 0), Vec3.init(0.0033, 0.0029, 0.0033).mul(s), 0.0024 * s);
                const hook = bs.sdRoundCone(p, Vec3.init(0.0012 * s, -0.0016 * s, 0.0010 * s), Vec3.init(0.0026 * s, -0.0074 * s, 0.0022 * s), 0.0030 * s, 0.0022 * s);
                break :blk bs.smin(body, hook, 0.0018 * s);
            },
        };
    }
};

// =============================================================================
// 7. METACARPAL & PHALANX PARAMETRIC OSTEOLOGY PROFILES
// =============================================================================

const MetacarpalProfile = struct {
    r_shaft: f32,
    r_base: f32,
    r_head: f32,
    is_thumb: bool,

    fn eval(self: MetacarpalProfile, t: f32, theta: f32) [2]f32 {
        const c = @cos(theta);
        const s = @sin(theta);

        const base_f = std.math.pow(f32, @max(0.0, 1.0 - t / 0.25), 1.9);
        const neck_pinch = 1.0 - 0.14 * @exp(-std.math.pow(f32, (t - 0.72) / 0.12, 2.0));
        const head_f = bs.smoothstep(0.74, 0.96, t);

        var ru = (self.r_shaft * neck_pinch) + (self.r_base - self.r_shaft) * base_f + (self.r_head * 0.94 - self.r_shaft) * head_f;
        var rv = (self.r_shaft * 0.96 * neck_pinch) + (self.r_base * 0.98 - self.r_shaft) * base_f + (self.r_head * 1.12 - self.r_shaft) * head_f;

        if (self.is_thumb) {
            ru *= 1.14;
            rv *= 0.88;
        }

        const sq = 1.0 + 0.07 * base_f * @cos(4.0 * theta);
        const dorsal_flat: f32 = if (s > 0.0) 1.0 - 0.12 * (1.0 - head_f) * s * s else 1.0 + 0.06 * (1.0 - head_f) * s * s;
        const v_shift = -0.14 * self.r_head * head_f;
        return .{ c * ru * sq, s * rv * sq * dorsal_flat + v_shift };
    }
};

const PhalanxKind = enum { proximal, middle, distal };

const PhalanxProfile = struct {
    r_shaft: f32,
    kind: PhalanxKind,
    is_thumb: bool,

    fn eval(self: PhalanxProfile, t: f32, theta: f32) [2]f32 {
        const c = @cos(theta);
        const s = @sin(theta);
        const base_f = std.math.pow(f32, @max(0.0, 1.0 - t / 0.28), 1.8);
        const head_f = bs.smoothstep(0.72, 0.96, t);

        var ru: f32 = self.r_shaft;
        var rv: f32 = self.r_shaft * 0.84;

        switch (self.kind) {
            .proximal, .middle => {
                const base_w: f32 = if (self.kind == .proximal) 1.48 else 1.40;
                const head_w: f32 = if (self.kind == .proximal) 1.30 else 1.26;
                const waist = 1.0 - 0.12 * @sin(t * std.math.pi);
                ru = self.r_shaft * (waist + (base_w - waist) * base_f + (head_w - waist) * head_f);
                rv = self.r_shaft * (0.82 * waist + (1.14 - 0.82 * waist) * base_f + (1.00 - 0.82 * waist) * head_f);
                const bicond = 1.0 + 0.10 * head_f * @cos(2.0 * theta);
                const palmar_flat: f32 = if (s < 0.0) 0.78 else 1.04;
                if (self.is_thumb) {
                    ru *= 1.10;
                    rv *= 0.95;
                }
                return .{ c * ru * bicond, s * rv * palmar_flat };
            },
            .distal => {
                // Graceful anatomical horseshoe ungual tuft (fingertip spade, refined proportions!)
                const tuft_f = bs.smoothstep(0.68, 0.93, t);
                const waist = 1.0 - 0.20 * @exp(-std.math.pow(f32, (t - 0.50) / 0.20, 2.0));
                const tuft_w: f32 = if (self.is_thumb) 1.24 else 1.22;
                ru = self.r_shaft * (waist + (1.44 - waist) * base_f + (tuft_w - waist) * tuft_f);
                rv = self.r_shaft * (0.78 * waist + (1.10 - 0.78 * waist) * base_f + (0.60 - 0.78 * waist) * tuft_f);
                if (self.is_thumb) {
                    ru *= 1.12;
                    rv *= 0.90;
                }
                const palmar_flat: f32 = if (s < 0.0) 0.82 else 1.02;
                return .{ c * ru, s * rv * palmar_flat };
            },
        }
    }
};

fn addHandBoneTube(
    mesh: *QuadMesh,
    atlas: *const LandmarkAtlas,
    b_hd: Bone,
    p0: Vec3,
    p1: Vec3,
    dors_ax: Vec3,
    bow_amt: f32,
    n_pts: usize,
    radial_segs: usize,
    ctx: anytype,
    comptime profFn: fn (@TypeOf(ctx), f32, f32) [2]f32,
) !void {
    var pts_buf: [16]Vec3 = undefined;
    std.debug.assert(n_pts <= 16);
    for (0..n_pts) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n_pts - 1));
        const bp = vLerp(p0, p1, t).add(dors_ax.mul(bow_amt * @sin(t * std.math.pi)));
        pts_buf[i] = atlas.pt(b_hd, bp);
    }
    const up_w = atlas.pt(b_hd, p0.add(dors_ax.mul(0.01))).sub(atlas.pt(b_hd, p0)).norm();
    try bs.addSculptedTube(mesh, pts_buf[0..n_pts], up_w, radial_segs, ctx, profFn, .bone);
}

// =============================================================================
// MAIN BILATERAL UPPER LIMB & PECTORAL GIRDLE BUILDER
// =============================================================================

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*anchors_mod.OsteoAnchors) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const br = k * (1.0 + 0.12 * sp.sex) * (1.0 - 0.10 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const clav_c = std.math.clamp(sp.bone_params.clavicle_curve, 0.35, 1.85);
    const j = atlas.bind_joints;

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const b_cl: Bone = if (side > 0) .clavicle_l else .clavicle_r;
        const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
        const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
        const b_hd: Bone = if (side > 0) .hand_l else .hand_r;

        const sh = j[@intFromEnum(b_ua)];
        const el = j[@intFromEnum(b_fa)];
        const wr = j[@intFromEnum(b_hd)];

        // Seat sternal clavicle end flush into manubrium clavicular notch (tucked cleanly under delicate anime collarbone!)
        const p_clav_med = atlas.lmBind(.clavicle_med, side).add(Vec3.init(side * 0.003 * k, (-0.003 - 0.008 * sp.stylize_anime) * k, (-0.006 - 0.008 * sp.stylize_anime) * k));
        const p_acro_lm = atlas.lmBind(.acromion, side);
        const p_scap_top = atlas.lmBind(.scapula_med_top, side);
        const p_scap_inf = atlas.lmBind(.scapula_inf, side);

        // Glenohumeral head center ~12mm below acromial hood (raised slightly on slender anime shoulder away from armpit hollow!)
        const p_hum_prox = sh.add(Vec3.init(-side * (0.002 + 0.005 * sp.stylize_anime) * k, (-0.012 + 0.008 * sp.stylize_anime) * k, -0.002 * k));

        // =====================================================================
        // 1. S-CURVED CLAVICLE (Continuous Analytical S-Curve SDF)
        // =====================================================================
        // Tuck AC joint cleanly inside deltoid cap (no lateral acromion poke-through on slender anime shoulders!)
        const p_ac_joint = p_acro_lm.add(Vec3.init(-side * (0.015 + 0.012 * sp.stylize_anime) * br, -0.006 * sp.stylize_anime * k, (0.006 - 0.008 * sp.stylize_anime) * br));
        const cl_vec = p_ac_joint.sub(p_clav_med);
        const cl_len = @max(vLen(cl_vec), 0.05);
        const cl_ux = cl_vec.mul(1.0 / cl_len);
        const cl_uy = Vec3.init(0, 1, 0).sub(cl_ux.mul(cl_ux.y)).norm();
        var cl_uz = Vec3.init(0, 0, 1).sub(cl_ux.mul(cl_ux.z)).sub(cl_uy.mul(cl_uy.z));
        if (cl_uz.dot(cl_uz) < 1e-6) cl_uz = Vec3.init(0, 0, 1) else cl_uz = cl_uz.norm();
        if (cl_uz.z < 0.0) cl_uz = cl_uz.mul(-1.0);

        const cl_xform: FrameXform = .{
            .atlas = atlas,
            .bone = b_cl,
            .origin = p_clav_med,
            .ux = cl_ux,
            .uy = cl_uy,
            .uz = cl_uz,
        };
        const cl_ctx: ClavicleCtx = .{
            .len = cl_len,
            .k = k,
            .br = br,
            .s_amp_med = (0.018 - 0.010 * sp.stylize_anime) * k * clav_c, // crisp convex-anterior medial 2/3 arch!
            .s_amp_lat = (0.016 - 0.006 * sp.stylize_anime) * k * clav_c, // unmistakable concave-anterior lateral 1/3 over coracoid!
        };
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-0.014 * br, -0.018 * br, -0.030 * k),
            Vec3.init(cl_len + 0.014 * br, 0.018 * br, 0.038 * k),
            34,
            14,
            16,
            cl_ctx,
            ClavicleCtx.eval,
            cl_xform,
            FrameXform.map,
            2,
            cl_xform.needsFlip(),
            .bone,
        );

        {
            var cl_pts: [7]Vec3 = undefined;
            var cl_ru: [7]f32 = undefined;
            var cl_rv: [7]f32 = undefined;
            for (0..7) |i| {
                const t = @as(f32, @floatFromInt(i)) / 6.0;
                cl_pts[i] = cl_xform.map(cl_ctx.centerAt(t));
                cl_ru[i] = (0.008 + 0.003 * @abs(t - 0.5)) * br;
                cl_rv[i] = 0.007 * br;
            }
            try bs.addBoneProxy(scene, "b_clavicle", &cl_pts, &cl_ru, &cl_rv, Vec3.init(0, 1, 0));
            if (anchors) |anc| {
                const si = anchors_mod.sideIdx(side);
                for (0..7) |ci| anc.clavicle_curve[si][ci] = cl_pts[ci];
            }
        }

        // =====================================================================
        // 2. HUMERUS FRAME (Locks Glenoid 1:1 onto Humeral Head!)
        // =====================================================================
        const h_vec = el.sub(p_hum_prox);
        const h_len = @max(vLen(h_vec), 0.12);
        const hy = h_vec.mul(1.0 / h_len);
        const hz = Vec3.init(0, 0, 1).sub(hy.mul(hy.z)).norm();
        const hx = hz.cross(hy).mul(side).norm();

        const hum_xform: FrameXform = .{
            .atlas = atlas,
            .bone = b_ua,
            .origin = p_hum_prox,
            .ux = hx,
            .uy = hy,
            .uz = hz,
        };
        const hum_ctx: HumerusCtx = .{ .len = h_len, .k = k, .br = br };

        const hum_head_bind = p_hum_prox
            .add(hx.mul(-0.0094 * br))
            .add(hy.mul(-0.0015 * k))
            .add(hz.mul(-0.0022 * br));
        const glenoid_bind = hum_head_bind.add(hx.mul(-0.0218 * br)).add(Vec3.init(0, 0.001 * k, -0.002 * br));

        // =====================================================================
        // 3. CURVED TRIANGULAR SCAPULA (Watertight Solid Blade + Spine + Acromion + Glenoid + Coracoid!)
        // =====================================================================
        {
            // Glide subscapular fossa cleanly 3-4mm POSTERIOR to true-CT posterior rib angles (~-0.65*chest_rz)
            // while remaining 100% INSIDE posterior back skin (~-0.96*chest_rz)!
            const v_sup_b = p_scap_top.add(Vec3.init(side * 0.006 * k, 0.002 * k, -0.002 * k));
            const v_inf_b = p_scap_inf.add(Vec3.init(-side * 0.002 * k, -0.004 * k, -0.004 * k));
            const v_neck_b = glenoid_bind.add(Vec3.init(-side * 0.014 * br, -0.002 * k, -0.010 * br));

            const sc_origin = v_sup_b.add(v_inf_b).add(v_neck_b).mul(1.0 / 3.0);
            const med_mid = vLerp(v_inf_b, v_sup_b, 0.54);
            const sc_x = v_neck_b.sub(med_mid).norm();
            const up_raw = v_sup_b.sub(v_inf_b);
            const sc_y = up_raw.sub(sc_x.mul(up_raw.dot(sc_x))).norm();
            var sc_z = sc_x.cross(sc_y).norm();
            if (sc_z.z > 0.0) sc_z = sc_z.mul(-1.0); // +sc_z = POSTERIOR (away from ribs!)

            const sc_xform: FrameXform = .{
                .atlas = atlas,
                .bone = b_cl,
                .origin = sc_origin,
                .ux = sc_x,
                .uy = sc_y,
                .uz = sc_z,
            };

            const toScLocal = struct {
                fn run(xf: FrameXform, bp: Vec3) Vec3 {
                    const d = bp.sub(xf.origin);
                    return Vec3.init(d.dot(xf.ux), d.dot(xf.uy), d.dot(xf.uz));
                }
            }.run;

            const l_sup = toScLocal(sc_xform, v_sup_b);
            const l_inf = toScLocal(sc_xform, v_inf_b);
            const l_neck = toScLocal(sc_xform, v_neck_b);
            const l_spine_med = vLerp(l_sup, l_inf, 0.24).add(Vec3.init(-0.007 * k, 0.0, 0.0));
            const l_glen = toScLocal(sc_xform, glenoid_bind);

            // Broad flat overhanging Acromion arching over humeral head and kissing lateral clavicle INSIDE deltoid cap!
            const acro_in = 0.016 * sp.stylize_anime * br;
            const acro_drop = 0.005 * sp.stylize_anime * k;
            const acro_tip_b = p_acro_lm.add(Vec3.init(side * (0.003 * br - acro_in), 0.002 * k - acro_drop, 0.004 * br));
            const acro_mid_b = p_acro_lm.add(Vec3.init(side * (0.003 * br - acro_in), 0.002 * k - acro_drop, -0.015 * br));
            const acro_root_b = glenoid_bind.add(Vec3.init(-side * 0.015 * br, 0.015 * k, -0.024 * br));

            // Bold hooked Coracoid Process projecting forward & slightly laterally cleanly beneath the concave lateral clavicle!
            const cor_k = 1.0 - 0.35 * sp.stylize_anime;
            const cor_base_b = glenoid_bind.add(Vec3.init(-side * 0.012 * br, 0.011 * k, 0.004 * br));
            const cor_knee_b = cor_base_b.add(Vec3.init(-side * 0.004 * br, 0.010 * k * cor_k, 0.012 * br * cor_k));
            const cor_tip_b = cor_knee_b.add(Vec3.init(side * 0.022 * br * cor_k, -0.011 * k * cor_k, 0.034 * br * cor_k));

            const glen_dir_w = hum_head_bind.sub(glenoid_bind).norm();
            const l_glen_dir = Vec3.init(glen_dir_w.dot(sc_x), glen_dir_w.dot(sc_y), glen_dir_w.dot(sc_z)).norm();

            const sc_ctx: ScapulaCtx = .{
                .v_sup_med = Vec3.init(l_sup.x, l_sup.y, 0),
                .v_spine_med = Vec3.init(l_spine_med.x, l_spine_med.y, 0),
                .v_inf = Vec3.init(l_inf.x, l_inf.y, 0),
                .v_neck = Vec3.init(l_neck.x, l_neck.y, 0),
                .p_glenoid = l_glen,
                .p_acro_root = toScLocal(sc_xform, acro_root_b),
                .p_acro_mid = toScLocal(sc_xform, acro_mid_b),
                .p_acro_tip = toScLocal(sc_xform, acro_tip_b),
                .p_cor_base = toScLocal(sc_xform, cor_base_b),
                .p_cor_knee = toScLocal(sc_xform, cor_knee_b),
                .p_cor_tip = toScLocal(sc_xform, cor_tip_b),
                .glen_dir = l_glen_dir,
                .k = k,
                .br = br,
                .curve_x = 1.85 / @max(k, 0.6),
                .curve_y = 0.78 / @max(k, 0.6),
            };

            const key_pts = [_]Vec3{
                sc_ctx.v_sup_med, sc_ctx.v_spine_med, sc_ctx.v_inf, sc_ctx.v_neck,
                sc_ctx.p_glenoid, sc_ctx.p_acro_root, sc_ctx.p_acro_mid, sc_ctx.p_acro_tip,
                sc_ctx.p_cor_base, sc_ctx.p_cor_knee, sc_ctx.p_cor_tip,
            };
            var smin = Vec3.init(1e6, 1e6, 1e6);
            var smax = Vec3.init(-1e6, -1e6, -1e6);
            for (key_pts) |kp| {
                smin.x = @min(smin.x, kp.x);
                smin.y = @min(smin.y, kp.y);
                smin.z = @min(smin.z, kp.z);
                smax.x = @max(smax.x, kp.x);
                smax.y = @max(smax.y, kp.y);
                smax.z = @max(smax.z, kp.z);
            }
            // Tight Z padding + nz = 34 ensures dz ~ 2.8mm so solid curved blade has ZERO pinholes!
            const pad = Vec3.init(0.016 * br, 0.016 * br, 0.014 * br);
            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                smin.sub(pad),
                smax.add(pad),
                34,
                40,
                34,
                sc_ctx,
                ScapulaCtx.eval,
                sc_xform,
                FrameXform.map,
                2,
                sc_xform.needsFlip(),
                .bone,
            );

            // Skin-wrap proxies for Scapula
            {
                const p_sp_med_w = sc_xform.map(sc_ctx.v_spine_med);
                const p_sp_mid_w = sc_xform.map(sc_ctx.p_acro_root);
                const p_sp_tip_w = sc_xform.map(sc_ctx.p_acro_tip);
                const sp_pts = [_]Vec3{ p_sp_med_w, p_sp_mid_w, p_sp_tip_w };
                const sp_ru = [_]f32{ 0.008 * br, 0.011 * br, 0.013 * br };
                const sp_rv = [_]f32{ 0.006 * br, 0.007 * br, 0.006 * br };
                try bs.addBoneProxy(scene, "b_scapula_spine", &sp_pts, &sp_ru, &sp_rv, Vec3.init(0, 1, 0));

                const med_pts = [_]Vec3{ atlas.pt(b_cl, v_sup_b), p_sp_med_w, atlas.pt(b_cl, v_inf_b) };
                const med_ru = [_]f32{ 0.008 * br, 0.010 * br, 0.009 * br };
                const med_rv = [_]f32{ 0.006 * br, 0.006 * br, 0.006 * br };
                try bs.addBoneProxy(scene, "b_scapula_medial", &med_pts, &med_ru, &med_rv, Vec3.init(0, 0, -1));

                const lat_pts = [_]Vec3{ atlas.pt(b_cl, v_inf_b), atlas.pt(b_cl, v_neck_b), atlas.pt(b_cl, glenoid_bind) };
                const lat_ru = [_]f32{ 0.009 * br, 0.011 * br, 0.014 * br };
                const lat_rv = [_]f32{ 0.007 * br, 0.009 * br, 0.012 * br };
                try bs.addBoneProxy(scene, "b_scapula_lateral", &lat_pts, &lat_ru, &lat_rv, Vec3.init(0, 0, -1));

                // Export exact cortical Scapula anchors!
                if (anchors) |anc| {
                    const si = anchors_mod.sideIdx(side);
                    anc.scapula_spine[si][0] = p_sp_med_w;
                    anc.scapula_spine[si][1] = vLerp(p_sp_med_w, p_sp_mid_w, 0.55);
                    anc.scapula_spine[si][2] = p_sp_mid_w;
                    anc.scapula_spine[si][3] = sc_xform.map(sc_ctx.p_acro_mid);
                    anc.scapula_spine[si][4] = p_sp_tip_w;

                    const sup_w = atlas.pt(b_cl, v_sup_b);
                    const inf_w = atlas.pt(b_cl, v_inf_b);
                    anc.scapula_medial[si][0] = sup_w;
                    anc.scapula_medial[si][1] = p_sp_med_w;
                    anc.scapula_medial[si][2] = vLerp(p_sp_med_w, inf_w, 0.35);
                    anc.scapula_medial[si][3] = vLerp(p_sp_med_w, inf_w, 0.70);
                    anc.scapula_medial[si][4] = inf_w;

                    const gl_w = atlas.pt(b_cl, glenoid_bind);
                    const gl_sup_w = atlas.pt(b_cl, glenoid_bind.add(Vec3.init(0, 0.015 * br, 0)));
                    const gl_inf_w = atlas.pt(b_cl, glenoid_bind.add(Vec3.init(0, -0.016 * br, -0.002 * br)));
                    anc.glenoid_sup[si] = gl_sup_w;
                    anc.glenoid_inf[si] = gl_inf_w;
                    for (0..4) |li| {
                        const tf = @as(f32, @floatFromInt(li)) / 3.0;
                        anc.scapula_lateral[si][li] = vLerp(gl_inf_w, inf_w, tf);
                    }
                    anc.scapula_inf[si] = inf_w;
                    anc.acromion[si] = p_sp_tip_w;
                    anc.coracoid[si] = sc_xform.map(sc_ctx.p_cor_tip);
                    _ = gl_w;
                }
            }
        }

        // =====================================================================
        // 4. HUMERUS (High-res Local SDF: 24 x 62 x 24)
        // =====================================================================
        const v_arm_start = mesh.verts.items.len;
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-0.041 * br, -0.027 * k, -0.027 * br),
            Vec3.init(0.036 * br, h_len + 0.021 * k, 0.027 * br),
            24,
            62,
            24,
            hum_ctx,
            HumerusCtx.eval,
            hum_xform,
            FrameXform.map,
            2,
            hum_xform.needsFlip(),
            .bone,
        );

        {
            var hu_pts: [7]Vec3 = undefined;
            var hu_ru: [7]f32 = undefined;
            var hu_rv: [7]f32 = undefined;
            for (0..7) |i| {
                const t = @as(f32, @floatFromInt(i)) / 6.0;
                hu_pts[i] = hum_xform.map(Vec3.init(0, t * h_len, 0));
                const flare = @max(0.0, 1.0 - @sin(t * std.math.pi) * 1.15);
                hu_ru[i] = (0.011 + 0.013 * flare) * br;
                hu_rv[i] = (0.011 + 0.009 * flare) * br;
            }
            try bs.addBoneProxy(scene, "b_humerus", &hu_pts, &hu_ru, &hu_rv, Vec3.init(0, 0, 1));
            if (anchors) |anc| {
                const si = anchors_mod.sideIdx(side);
                anc.hum_head[si] = hum_xform.map(Vec3.init(-0.0094 * br, -0.0015 * k, -0.0022 * br));
                anc.hum_greater_tub[si] = hum_xform.map(Vec3.init(0.0155 * br, 0.004 * k, -0.004 * br));
                anc.hum_lesser_tub[si] = hum_xform.map(Vec3.init(-0.0042 * br, 0.0085 * k, 0.0165 * br));
                anc.bicipital_groove[si] = hum_xform.map(Vec3.init(0.0025 * br, 0.036 * k, 0.0125 * br));
                anc.deltoid_tub[si] = hum_xform.map(Vec3.init(0.0105 * br, h_len * 0.41, 0.002 * br));
                anc.hum_lat_supra[si] = hum_xform.map(Vec3.init(0.0155 * br, h_len * 0.78, -0.001 * br));
                anc.hum_med_epi[si] = hum_xform.map(Vec3.init(-0.0310 * br, h_len - 0.0062 * k, -0.0025 * br));
                anc.hum_lat_epi[si] = hum_xform.map(Vec3.init(0.0255 * br, h_len - 0.0075 * k, -0.0012 * br));
                for (0..5) |hi| {
                    const tf = 0.14 + 0.72 * (@as(f32, @floatFromInt(hi)) / 4.0);
                    anc.hum_shaft[si][hi] = hum_xform.map(Vec3.init(0, h_len * tf, 0));
                }
            }
        }

        // =====================================================================
        // 5. ULNA & RADIUS
        // =====================================================================
        const f_vec = wr.sub(el);
        const f_len = @max(vLen(f_vec), 0.12);
        const fy = f_vec.mul(1.0 / f_len);
        const fz = Vec3.init(0, 0, 1).sub(fy.mul(fy.z)).norm();
        const fx = fz.cross(fy).mul(side).norm();

        // --- 5A. ULNA (Snug distal radioulnar articulation + crisp C-wrench olecranon!) ---
        const ulna_prox_b = el
            .add(hx.mul(-0.0062 * br))
            .add(hy.mul(0.0025 * k))
            .add(hz.mul(0.0038 * br));
        const ulna_dist_b = wr
            .add(fx.mul(0.0012 * br))
            .add(fy.mul(-0.0048 * k))
            .add(fz.mul(-0.0114 * br));
        const u_vec = ulna_dist_b.sub(ulna_prox_b);
        const u_len = @max(vLen(u_vec), 0.12);
        const u_uy = u_vec.mul(1.0 / u_len);
        const u_uz = hz.sub(u_uy.mul(hz.dot(u_uy))).norm();
        const u_ux = u_uz.cross(u_uy).mul(side).norm();

        const ulna_xform: FrameXform = .{
            .atlas = atlas,
            .bone = b_fa,
            .origin = ulna_prox_b,
            .ux = u_ux,
            .uy = u_uy,
            .uz = u_uz,
        };
        const ulna_ctx: UlnaCtx = .{ .len = u_len, .k = k, .br = br };

        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-0.017 * br, -0.026 * k, -0.023 * br),
            Vec3.init(0.017 * br, u_len + 0.015 * k, 0.021 * br),
            18,
            50,
            18,
            ulna_ctx,
            UlnaCtx.eval,
            ulna_xform,
            FrameXform.map,
            2,
            ulna_xform.needsFlip(),
            .bone,
        );

        {
            const u_pts = [_]Vec3{
                ulna_xform.map(Vec3.init(0, -0.015 * k, -0.010 * br)),
                ulna_xform.map(Vec3.init(-0.002 * br, u_len * 0.35, -0.004 * br)),
                ulna_xform.map(Vec3.init(-0.001 * br, u_len * 0.72, -0.002 * br)),
                ulna_xform.map(Vec3.init(0, u_len, 0)),
            };
            const u_ru = [_]f32{ 0.011 * br, 0.008 * br, 0.007 * br, 0.008 * br };
            try bs.addBoneProxy(scene, "b_ulna", &u_pts, &u_ru, &u_ru, Vec3.init(0, 0, 1));
            if (anchors) |anc| {
                const si = anchors_mod.sideIdx(side);
                anc.olecranon[si] = ulna_xform.map(Vec3.init(0.0, -0.0165 * k, -0.0145 * br));
                anc.ulna_coronoid[si] = ulna_xform.map(Vec3.init(-0.0005 * br, 0.0235 * k, 0.0095 * br));
                anc.ulnar_styloid[si] = ulna_xform.map(Vec3.init(-0.0040 * br, u_len + 0.0065 * k, -0.0046 * br));
                for (0..5) |ui| {
                    const tf = 0.08 + 0.84 * (@as(f32, @floatFromInt(ui)) / 4.0);
                    anc.ulna_shaft[si][ui] = ulna_xform.map(Vec3.init(-0.0025 * br, u_len * tf, -0.0065 * br));
                }
            }
        }

        // --- 5B. RADIUS ---
        const rad_prox_b = el
            .add(hx.mul(0.0115 * br))
            .add(hy.mul(0.0116 * k))
            .add(hz.mul(0.0056 * br));
        const rad_dist_b = wr
            .add(fx.mul(0.0004 * br))
            .add(fy.mul(-0.0018 * k))
            .add(fz.mul(0.0068 * br));
        const r_vec = rad_dist_b.sub(rad_prox_b);
        const r_len = @max(vLen(r_vec), 0.12);
        const r_uy = r_vec.mul(1.0 / r_len);
        const r_uz = Vec3.init(0, 0, 1).sub(r_uy.mul(r_uy.z)).norm();
        const r_ux = r_uz.cross(r_uy).mul(side).norm();

        const rad_xform: FrameXform = .{
            .atlas = atlas,
            .bone = b_fa,
            .origin = rad_prox_b,
            .ux = r_ux,
            .uy = r_uy,
            .uz = r_uz,
        };
        const rad_ctx: RadiusCtx = .{ .len = r_len, .k = k, .br = br };

        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-0.015 * br, -0.007 * k, -0.019 * br),
            Vec3.init(0.019 * br, r_len + 0.015 * k, 0.023 * br),
            18,
            50,
            18,
            rad_ctx,
            RadiusCtx.eval,
            rad_xform,
            FrameXform.map,
            2,
            rad_xform.needsFlip(),
            .bone,
        );

        {
            const r_pts = [_]Vec3{
                rad_xform.map(Vec3.init(0, 0.004 * k, 0)),
                rad_xform.map(Vec3.init(0.005 * br, r_len * 0.36, 0.003 * br)),
                rad_xform.map(Vec3.init(0.006 * br, r_len * 0.65, 0.004 * br)),
                rad_xform.map(Vec3.init(0, r_len, 0.004 * br)),
            };
            const r_ru = [_]f32{ 0.010 * br, 0.007 * br, 0.008 * br, 0.013 * br };
            const r_rv = [_]f32{ 0.010 * br, 0.007 * br, 0.008 * br, 0.009 * br };
            try bs.addBoneProxy(scene, "b_radius", &r_pts, &r_ru, &r_rv, Vec3.init(0, 0, 1));
            if (anchors) |anc| {
                const si = anchors_mod.sideIdx(side);
                anc.radial_tub[si] = rad_xform.map(Vec3.init(-0.0075 * br, 0.027 * k, 0.0065 * br));
                anc.radial_styloid[si] = rad_xform.map(Vec3.init(0.0005 * br, r_len + 0.0082 * k, 0.0145 * br));
                for (0..5) |ri| {
                    const tf = 0.12 + 0.78 * (@as(f32, @floatFromInt(ri)) / 4.0);
                    anc.radius_shaft[si][ri] = rad_xform.map(Vec3.init(0.0055 * br, r_len * tf, 0.0032 * br));
                }
            }
        }

        // Stamp Humerus + Ulna + Radius with exact arm_l / arm_r anatomical part ID!
        const arm_pid: u8 = @intFromEnum(if (side > 0) spec.AnatPart.arm_l else spec.AnatPart.arm_r);
        for (mesh.verts.items[v_arm_start..]) |*mv| {
            mv.bones[0] = arm_pid;
            mv.bones[1] = arm_pid;
        }

        // =====================================================================
        // 6. ARTICULATED 27-BONE HAND (Snug Radiocarpal Nesting + 8 Carpals + 5 MC + 14 Phalanges!)
        // =====================================================================
        const v_hand_start = mesh.verts.items.len;
        const h_dist = fy.add(Vec3.init(side * 0.14, -0.05, 0.08)).norm();
        const h_dors = Vec3.init(0, 0, 1).cross(h_dist).mul(side).norm();
        const h_rad = h_dist.cross(h_dors).mul(side).norm();

        // Scale hand bones cleanly inside the sculpted hand/finger skin envelope on ALL presets!
        const hsl = (sp.hand_len * (0.82 - 0.20 * sp.stylize_anime)) / 0.177;
        const hw = hsl * (0.82 - 0.18 * sp.stylize_anime + 0.08 * sp.sex);
        const curl_k = 1.0 - 0.84 * sp.stylize_anime;

        const handPt = struct {
            fn run(origin: Vec3, ax_r: Vec3, ax_d: Vec3, ax_l: Vec3, cr: f32, cd: f32, cl: f32) Vec3 {
                return origin.add(ax_r.mul(cr)).add(ax_d.mul(cd)).add(ax_l.mul(cl));
            }
        }.run;

        // --- 6A. 8 INDIVIDUAL CARPAL STONES (Seated snugly ~2.2mm into distal radial articular cup!) ---
        const CarpalDef = struct {
            kind: CarpalKind,
            pos: [3]f32,
            rad: [3]f32,
            grid: usize,
        };
        const carpals = [8]CarpalDef{
            // Proximal row: Scaphoid, Lunate, Triquetrum, Pisiform (shifted ~2.5mm proximally into radial cup!)
            .{ .kind = .scaphoid, .pos = .{ 0.0128, -0.0012, 0.0080 }, .rad = .{ 0.0058, 0.0050, 0.0060 }, .grid = 9 },
            .{ .kind = .lunate, .pos = .{ 0.0018, 0.0014, 0.0062 }, .rad = .{ 0.0052, 0.0046, 0.0046 }, .grid = 9 },
            .{ .kind = .triquetrum, .pos = .{ -0.0094, 0.0004, 0.0074 }, .rad = .{ 0.0052, 0.0046, 0.0046 }, .grid = 9 },
            .{ .kind = .pisiform, .pos = .{ -0.0118, -0.0066, 0.0078 }, .rad = .{ 0.0040, 0.0036, 0.0044 }, .grid = 8 },
            // Distal row: Trapezium, Trapezoid, Capitate, Hamate (with Hook of Hamate!)
            .{ .kind = .trapezium, .pos = .{ 0.0168, -0.0034, 0.0170 }, .rad = .{ 0.0055, 0.0050, 0.0054 }, .grid = 9 },
            .{ .kind = .trapezoid, .pos = .{ 0.0078, 0.0008, 0.0184 }, .rad = .{ 0.0044, 0.0044, 0.0044 }, .grid = 9 },
            .{ .kind = .capitate, .pos = .{ -0.0008, 0.0012, 0.0174 }, .rad = .{ 0.0052, 0.0052, 0.0078 }, .grid = 10 },
            .{ .kind = .hamate, .pos = .{ -0.0108, -0.0006, 0.0180 }, .rad = .{ 0.0052, 0.0050, 0.0056 }, .grid = 11 },
        };

        for (carpals) |cp| {
            const c_origin = handPt(wr, h_rad, h_dors, h_dist, cp.pos[0] * hw, cp.pos[1] * hw, cp.pos[2] * hsl);
            const c_xform: FrameXform = .{
                .atlas = atlas,
                .bone = b_hd,
                .origin = c_origin,
                .ux = h_rad,
                .uy = h_dors,
                .uz = h_dist,
            };
            const c_ctx: CarpalCtx = .{
                .kind = cp.kind,
                .rad = Vec3.init(cp.rad[0] * hw, cp.rad[1] * hw, cp.rad[2] * hsl),
                .scale = hw,
            };
            const half_ext = Vec3.init(
                cp.rad[0] * hw + 0.0034 * hw,
                cp.rad[1] * hw + (if (cp.kind == .hamate) 0.0064 * hw else 0.0034 * hw),
                cp.rad[2] * hsl + 0.0034 * hsl,
            );
            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                Vec3.init(-half_ext.x, -half_ext.y, -half_ext.z),
                half_ext,
                cp.grid,
                cp.grid,
                cp.grid,
                c_ctx,
                CarpalCtx.eval,
                c_xform,
                FrameXform.map,
                1,
                c_xform.needsFlip(),
                .bone,
            );
        }

        // --- 6B. THUMB (1st MC seated snugly on Trapezium + Proximal & Distal Phalanges in Opposition!) ---
        {
            const th_base = handPt(wr, h_rad, h_dors, h_dist, 0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
            const th_mc_dir = h_rad.mul(0.50).add(h_dors.mul(-0.34 * curl_k)).add(h_dist.mul(0.796)).norm();
            const th_dors_raw = h_dors.mul(0.72).add(h_rad.mul(0.69));
            const th_dors = th_dors_raw.sub(th_mc_dir.mul(th_dors_raw.dot(th_mc_dir))).norm();
            const th_palm = th_dors.mul(-1.0);

            const l_mc1 = 0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime);
            const th_mcp = th_base.add(th_mc_dir.mul(l_mc1));
            const mc1_prof: MetacarpalProfile = .{
                .r_shaft = 0.0041 * hw,
                .r_base = 0.0062 * hw,
                .r_head = 0.0058 * hw,
                .is_thumb = true,
            };
            try addHandBoneTube(mesh, atlas, b_hd, th_base, th_mcp, th_dors, 0.0018 * hsl, 10, 10, mc1_prof, MetacarpalProfile.eval);

            // Thumb Proximal Phalanx
            const th_p_dir = th_mc_dir.mul(0.95).add(th_palm.mul(0.20 * curl_k)).add(h_rad.mul(-0.14)).norm();
            const th_p0 = th_mcp.add(th_p_dir.mul(0.0038 * hsl));
            const th_p1 = th_p0.add(th_p_dir.mul(0.0275 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
            const th_p_dors = th_dors.sub(th_p_dir.mul(th_dors.dot(th_p_dir))).norm();
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                th_p0,
                th_p1,
                th_p_dors,
                0.0010 * hsl,
                8,
                8,
                PhalanxProfile{ .r_shaft = 0.0034 * hw, .kind = .proximal, .is_thumb = true },
                PhalanxProfile.eval,
            );

            // Thumb Distal Phalanx
            const th_d_dir = th_p_dir.mul(0.95).add(th_palm.mul(0.28 * curl_k)).norm();
            const th_d0 = th_p1.add(th_d_dir.mul(0.0032 * hsl));
            const th_d1 = th_d0.add(th_d_dir.mul(0.0195 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
            const th_d_dors = th_dors.sub(th_d_dir.mul(th_dors.dot(th_d_dir))).norm();
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                th_d0,
                th_d1,
                th_d_dors,
                0.0005 * hsl,
                7,
                8,
                PhalanxProfile{ .r_shaft = 0.0029 * hw, .kind = .distal, .is_thumb = true },
                PhalanxProfile.eval,
            );

            const th_proxy = [_]Vec3{
                atlas.pt(b_hd, th_base),
                atlas.pt(b_hd, th_mcp),
                atlas.pt(b_hd, th_p1),
                atlas.pt(b_hd, th_d1),
            };
            const th_r = [_]f32{ 0.008 * hw, 0.007 * hw, 0.006 * hw, 0.005 * hw };
            try bs.addBoneProxy(scene, "b_hand_ray", &th_proxy, &th_r, &th_r, Vec3.init(0, 0, 1));
        }

        // --- 6C. DIGITS 2–5 (Index, Middle, Ring, Pinky) ---
        const FingerSpec = struct {
            mc_base: [3]f32,
            mc_head: [3]f32,
            r_mc: f32,
            len_p: f32,
            len_m: f32,
            len_d: f32,
            r_p: f32,
            splay: f32,
            flex_mcp: f32,
            flex_pip: f32,
            flex_dip: f32,
        };
        const fingers = [4]FingerSpec{
            .{
                .mc_base = .{ 0.0092, 0.0005, 0.0258 },
                .mc_head = .{ 0.0182, 0.0002, 0.0865 },
                .r_mc = 0.0033,
                .len_p = 0.0365,
                .len_m = 0.0220,
                .len_d = 0.0150,
                .r_p = 0.0030,
                .splay = 0.07,
                .flex_mcp = 0.16,
                .flex_pip = 0.24,
                .flex_dip = 0.14,
            },
            .{
                .mc_base = .{ -0.0002, 0.0018, 0.0264 },
                .mc_head = .{ 0.0042, 0.0022, 0.0888 },
                .r_mc = 0.0034,
                .len_p = 0.0410,
                .len_m = 0.0255,
                .len_d = 0.0160,
                .r_p = 0.0031,
                .splay = 0.01,
                .flex_mcp = 0.21,
                .flex_pip = 0.28,
                .flex_dip = 0.17,
            },
            .{
                .mc_base = .{ -0.0082, 0.0006, 0.0260 },
                .mc_head = .{ -0.0090, 0.0002, 0.0820 },
                .r_mc = 0.0031,
                .len_p = 0.0375,
                .len_m = 0.0235,
                .len_d = 0.0155,
                .r_p = 0.0029,
                .splay = -0.05,
                .flex_mcp = 0.26,
                .flex_pip = 0.33,
                .flex_dip = 0.20,
            },
            .{
                .mc_base = .{ -0.0150, -0.0016, 0.0252 },
                .mc_head = .{ -0.0208, -0.0028, 0.0758 },
                .r_mc = 0.0029,
                .len_p = 0.0295,
                .len_m = 0.0172,
                .len_d = 0.0140,
                .r_p = 0.0025,
                .splay = -0.11,
                .flex_mcp = 0.31,
                .flex_pip = 0.38,
                .flex_dip = 0.23,
            },
        };

        for (fingers) |f| {
            const mc0 = handPt(wr, h_rad, h_dors, h_dist, f.mc_base[0] * hw, f.mc_base[1] * hw, f.mc_base[2] * hsl);
            const mc1 = handPt(wr, h_rad, h_dors, h_dist, f.mc_head[0] * hw, f.mc_head[1] * hw, f.mc_head[2] * hsl);
            const mc_dir = mc1.sub(mc0).norm();
            const mc_dors = h_dors.sub(mc_dir.mul(h_dors.dot(mc_dir))).norm();

            const mc_prof: MetacarpalProfile = .{
                .r_shaft = f.r_mc * hw,
                .r_base = f.r_mc * 1.62 * hw,
                .r_head = f.r_mc * 1.68 * hw,
                .is_thumb = false,
            };
            try addHandBoneTube(mesh, atlas, b_hd, mc0, mc1, mc_dors, 0.0024 * hsl, 10, 10, mc_prof, MetacarpalProfile.eval);

            const f_base_dir = h_dist.add(h_rad.mul(f.splay)).norm();
            const f_dors0 = h_dors.sub(f_base_dir.mul(h_dors.dot(f_base_dir))).norm();

            const rotPalmar = struct {
                fn run(fwd: Vec3, dors: Vec3, ang: f32) Vec3 {
                    return fwd.mul(@cos(ang)).add(dors.mul(-@sin(ang))).norm();
                }
            }.run;

            const a1 = f.flex_mcp * curl_k;
            const p_dir = rotPalmar(f_base_dir, f_dors0, a1);
            const p_dors = f_dors0.sub(p_dir.mul(f_dors0.dot(p_dir))).norm();
            const p0 = mc1.add(p_dir.mul(0.0044 * hsl));
            const p1 = p0.add(p_dir.mul(f.len_p * hsl));
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                p0,
                p1,
                p_dors,
                0.0012 * hsl,
                8,
                8,
                PhalanxProfile{ .r_shaft = f.r_p * hw, .kind = .proximal, .is_thumb = false },
                PhalanxProfile.eval,
            );

            const a2 = a1 + f.flex_pip * curl_k;
            const m_dir = rotPalmar(f_base_dir, f_dors0, a2);
            const m_dors = f_dors0.sub(m_dir.mul(f_dors0.dot(m_dir))).norm();
            const m0 = p1.add(m_dir.mul(0.0034 * hsl));
            const m1 = m0.add(m_dir.mul(f.len_m * hsl));
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                m0,
                m1,
                m_dors,
                0.0008 * hsl,
                7,
                8,
                PhalanxProfile{ .r_shaft = f.r_p * 0.84 * hw, .kind = .middle, .is_thumb = false },
                PhalanxProfile.eval,
            );

            const a3 = a2 + f.flex_dip * curl_k;
            const d_dir = rotPalmar(f_base_dir, f_dors0, a3);
            const d_dors = f_dors0.sub(d_dir.mul(f_dors0.dot(d_dir))).norm();
            const d0 = m1.add(d_dir.mul(0.0029 * hsl));
            const d1 = d0.add(d_dir.mul(f.len_d * hsl));
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                d0,
                d1,
                d_dors,
                0.0004 * hsl,
                7,
                8,
                PhalanxProfile{ .r_shaft = f.r_p * 0.68 * hw, .kind = .distal, .is_thumb = false },
                PhalanxProfile.eval,
            );

            const ray_pts = [_]Vec3{
                atlas.pt(b_hd, mc0),
                atlas.pt(b_hd, mc1),
                atlas.pt(b_hd, p1),
                atlas.pt(b_hd, m1),
                atlas.pt(b_hd, d1),
            };
            const ray_r = [_]f32{ 0.007 * hw, 0.007 * hw, 0.0055 * hw, 0.0045 * hw, 0.0038 * hw };
            try bs.addBoneProxy(scene, "b_hand_ray", &ray_pts, &ray_r, &ray_r, Vec3.init(0, 0, 1));
        }
        const hand_pid: u8 = @intFromEnum(if (side > 0) spec.AnatPart.hand_l else spec.AnatPart.hand_r);
        for (mesh.verts.items[v_hand_start..]) |*mv| {
            mv.bones[0] = hand_pid;
            mv.bones[1] = hand_pid;
        }
        // Export exact wrist/carpal/metacarpal anchors for forearm tendons, retinacula & thenar/hypothenar!
        if (anchors) |anc| {
            const si = anchors_mod.sideIdx(side);
            anc.carpal_volar[si] = atlas.pt(b_hd, handPt(wr, h_rad, h_dors, h_dist, 0.001 * hw, -0.0075 * hw, 0.014 * hsl));
            anc.carpal_dorsal[si] = atlas.pt(b_hd, handPt(wr, h_rad, h_dors, h_dist, 0.001 * hw, 0.0085 * hw, 0.014 * hsl));
            anc.pisiform[si] = atlas.pt(b_hd, handPt(wr, h_rad, h_dors, h_dist, -0.0118 * hw, -0.0078 * hw, 0.0082 * hsl));
            const th_b = handPt(wr, h_rad, h_dors, h_dist, 0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
            const th_d = h_rad.mul(0.50).add(h_dors.mul(-0.34 * curl_k)).add(h_dist.mul(0.796)).norm();
            const th_l = 0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime);
            anc.thumb_mc_base[si] = atlas.pt(b_hd, th_b);
            anc.thumb_mcp[si] = atlas.pt(b_hd, th_b.add(th_d.mul(th_l)));
            const pk_b = handPt(wr, h_rad, h_dors, h_dist, -0.0150 * hw, -0.0025 * hw, 0.0252 * hsl);
            const pk_h = handPt(wr, h_rad, h_dors, h_dist, -0.0208 * hw, -0.0035 * hw, 0.0758 * hsl);
            anc.pinky_mc_base[si] = atlas.pt(b_hd, pk_b);
            anc.pinky_mcp[si] = atlas.pt(b_hd, pk_h);
            for (fingers, 0..) |f, fi| {
                const mc0 = handPt(wr, h_rad, h_dors, h_dist, f.mc_base[0] * hw, f.mc_base[1] * hw, f.mc_base[2] * hsl);
                const mc1 = handPt(wr, h_rad, h_dors, h_dist, f.mc_head[0] * hw, f.mc_head[1] * hw, f.mc_head[2] * hsl);
                const mid = vLerp(mc0, mc1, 0.45);
                anc.mc_dorsal_mid[si][fi] = atlas.pt(b_hd, mid.add(h_dors.mul(0.0045 * hw)));
                anc.mc_volar_mid[si][fi] = atlas.pt(b_hd, mid.sub(h_dors.mul(0.0045 * hw)));
            }
        }
    }
}
