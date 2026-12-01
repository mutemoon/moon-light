//! Osteology Module 5: Museum-Grade Lower Limb (Femur, Patella, Triangular Tibia, Slender Fibula)
//! & Complete Articulated 26-Bone Foot Skeleton (`bone_leg.zig`).
//!
//! Coordinate convention inside canonical local bone frames:
//!   +x = LATERAL (outer side of leg/foot, mirrored via `side` with exact `flip_winding`)
//!   +y = PROXIMAL / SUPERIOR
//!   +z = ANTERIOR
//! All coordinates and proportions derive directly from ANSUR II `atlas.sp`, `atlas.lmBind(...)`,
//! and `atlas.pt(bone, ...)` so Real Male, Real Female, and Genshin Stylized fit cleanly.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const bs = @import("sculpt.zig");
const ba = @import("../anchors.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;
const LandmarkAtlas = ansur.LandmarkAtlas;
const QuadMesh = qm.QuadMesh;
const AnatomyScene = sys.AnatomyScene;

inline fn vecLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

inline fn lerpF(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

inline fn lerpV(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.add(b.sub(a).mul(t));
}

/// Exact 2D Euclidean signed distance to triangle `(a, b, c)` in the (x, z) plane.
inline fn sdTriangle2D(px: f32, pz: f32, ax: f32, az: f32, bx: f32, bz: f32, cx: f32, cz: f32) f32 {
    const e0x = bx - ax;
    const e0z = bz - az;
    const e1x = cx - bx;
    const e1z = cz - bz;
    const e2x = ax - cx;
    const e2z = az - cz;

    const v0x = px - ax;
    const v0z = pz - az;
    const v1x = px - bx;
    const v1z = pz - bz;
    const v2x = px - cx;
    const v2z = pz - cz;

    const t0 = std.math.clamp((v0x * e0x + v0z * e0z) / @max(e0x * e0x + e0z * e0z, 1e-10), 0.0, 1.0);
    const pq0x = v0x - e0x * t0;
    const pq0z = v0z - e0z * t0;

    const t1 = std.math.clamp((v1x * e1x + v1z * e1z) / @max(e1x * e1x + e1z * e1z, 1e-10), 0.0, 1.0);
    const pq1x = v1x - e1x * t1;
    const pq1z = v1z - e1z * t1;

    const t2 = std.math.clamp((v2x * e2x + v2z * e2z) / @max(e2x * e2x + e2z * e2z, 1e-10), 0.0, 1.0);
    const pq2x = v2x - e2x * t2;
    const pq2z = v2z - e2z * t2;

    const s = std.math.sign(e0x * e2z - e0z * e2x);
    const d0 = pq0x * pq0x + pq0z * pq0z;
    const d1 = pq1x * pq1x + pq1z * pq1z;
    const d2 = pq2x * pq2x + pq2z * pq2z;
    const dx = @min(d0, @min(d1, d2));

    const c0 = s * (v0x * e0z - v0z * e0x);
    const c1 = s * (v1x * e1z - v1z * e1x);
    const c2 = s * (v2x * e2z - v2z * e2x);
    const dy = @min(c0, @min(c1, c2));

    return -@sqrt(dx) * std.math.sign(dy);
}

/// Orthonormal local bone frame where +x is always LATERAL on both left and right limbs.
/// When `side < 0`, `det(ux, uy, uz) = -1` so `extractSdfMesh` receives `flip_winding = true`.
const LocalFrame = struct {
    atlas: *const LandmarkAtlas,
    bone: Bone,
    origin: Vec3,
    ux: Vec3,
    uy: Vec3,
    uz: Vec3,

    fn make(atlas: *const LandmarkAtlas, bone: Bone, origin: Vec3, up_axis: Vec3, ant_hint: Vec3, side: f32) LocalFrame {
        const uy = up_axis.norm();
        var uz = ant_hint.sub(uy.mul(ant_hint.dot(uy)));
        if (uz.dot(uz) < 1e-6) uz = Vec3.init(0, 0, 1);
        uz = uz.norm();
        const ux = uy.cross(uz).norm().mul(side);
        return .{ .atlas = atlas, .bone = bone, .origin = origin, .ux = ux, .uy = uy, .uz = uz };
    }

    fn bindToLocal(self: LocalFrame, bp: Vec3) Vec3 {
        const d = bp.sub(self.origin);
        return Vec3.init(d.dot(self.ux), d.dot(self.uy), d.dot(self.uz));
    }

    fn bindDirToLocal(self: LocalFrame, dir: Vec3) Vec3 {
        return Vec3.init(dir.dot(self.ux), dir.dot(self.uy), dir.dot(self.uz)).norm();
    }

    fn toBind(self: LocalFrame, lp: Vec3) Vec3 {
        return self.origin
            .add(self.ux.mul(lp.x))
            .add(self.uy.mul(lp.y))
            .add(self.uz.mul(lp.z));
    }

    fn toWorld(self: LocalFrame, lp: Vec3) Vec3 {
        return self.atlas.pt(self.bone, self.toBind(lp));
    }
};

// =============================================================================
// 1. FEMUR (Head + Fovea Capitis, Constricted ~126° Neck, Anatomically Balanced
//    Overhanging Greater Trochanter + Deep Trochanteric Fossa + Lesser Trochanter
//    + Intertrochanteric Crest, Smooth Bowed Shaft + Crisp Posterior Linea Aspera,
//    Bicondylar Distal Flare + Trochlear Groove + Deep Intercondylar Fossa)
// =============================================================================

const FemurCtx = struct {
    k: f32,
    rob: f32,
    sex: f32,
    st: f32,
    head_r: f32,
    kn_w: f32,
    kn_r: f32,
    shaft_len: f32,
    p_hip: Vec3,
    p_head: Vec3,
    p_troch: Vec3,
    p_kn: Vec3,
    w_lat: Vec3,
    w_up: Vec3,
    w_ant: Vec3,
};

fn femurSdf(ctx: FemurCtx, p: Vec3) f32 {
    const k = ctx.k;
    const hr = ctx.head_r;
    const L = ctx.shaft_len;
    const kw = ctx.kn_w;
    const kr = ctx.kn_r;
    const m_crisp = 0.85 + 0.30 * ctx.sex; // sharper angularity on male, softer on female

    // --- A. PROXIMAL EPIPHYSIS ---
    // 1) True spherical Femoral Head concentric with pelvic acetabular socket center (`p_head`)!
    var d_head = bs.sdSphere(p, ctx.p_head, hr);
    // Subtle posteromedial-inferior Fovea Capitis pit (ligamentum teres attachment)
    const p_fovea = ctx.p_head.add(ctx.w_lat.mul(-hr * 0.90)).add(ctx.w_up.mul(-hr * 0.16)).add(ctx.w_ant.mul(-hr * 0.24));
    d_head = bs.sdSub(d_head, bs.sdSphere(p, p_fovea, hr * 0.26), 0.0022 * k);

    // 2) Anatomically Sculpted Hourglass Femoral Neck (clear subcapital constriction ~58% vertical / ~47% AP,
    //    ~12° anteversion flowing organically from head center back-down-out to shaft top + graceful Calcar arch!)
    const neck_root = Vec3.init(0.0025 * k, L - 0.0145 * k, -0.0010 * k);
    const neck_top = lerpV(ctx.p_head, neck_root, 0.27);
    const neck_mid = lerpV(ctx.p_head, neck_root, 0.56);
    const d_neck_a = bs.sdFlatCapsule(p, neck_top, neck_mid, ctx.w_ant, hr * 0.59, hr * 0.55, hr * 0.48, hr * 0.45);
    const d_neck_b = bs.sdFlatCapsule(p, neck_mid, neck_root, ctx.w_ant, hr * 0.55, hr * 0.80, hr * 0.45, hr * 0.62);
    // Graceful inferior Calcar Femorale / Shenton's arch sweeping smoothly from inferior neck to medial shaft
    const calcar_a = lerpV(ctx.p_head, neck_root, 0.48).add(ctx.w_up.mul(-hr * 0.34)).add(ctx.w_ant.mul(-0.0012 * k));
    const calcar_b = Vec3.init(-0.0062 * k * ctx.rob, L - 0.034 * k, -0.0025 * k);
    const d_calcar = bs.sdFlatCapsule(p, calcar_a, calcar_b, ctx.w_ant, hr * 0.42, 0.0118 * k * ctx.rob, hr * 0.36, 0.0100 * k);
    const d_neck = bs.smin(bs.smin(d_neck_a, d_neck_b, 0.0052 * k), d_calcar, 0.0058 * k);

    // Crisp subcapital collar transition keeps the spherical femoral head distinct inside acetabular rim!
    var d_prox = bs.smin(d_head, d_neck, 0.0026 * k);

    // 3) Organic Rounded-Arch Greater Trochanter:
    //    Gracefully arched superior border sloping up-and-medially toward a curved apex below head crown,
    //    rounded lateral gluteus-medius facet flowing organically via Vastus Lateralis ridge into lateral shaft
    //    (cf. pelvis_sacrum_femur_hip_joint_3d.jpg — zero flat shoulder or sharp corner!).
    const gt_base = Vec3.init(0.0038 * k, L - 0.029 * k, -0.0015 * k);
    const gt_lat_c = ctx.p_troch.add(Vec3.init(0.0004 * k, -0.0122 * k, -0.0018 * k));
    const gt_apex = ctx.p_troch.add(Vec3.init(-0.0072 * k, 0.0046 * k, -0.0058 * k));

    const gt_frame = bs.makeFrame(Vec3.init(-0.36, 0.91, -0.20), Vec3.init(0, 0, 1));
    const gt_box_c = ctx.p_troch.add(Vec3.init(-0.0004 * k, -0.0115 * k, -0.0022 * k));
    const d_gt_block = bs.sdBoxFrame(
        p,
        gt_box_c,
        gt_frame.ux,
        gt_frame.uy,
        gt_frame.uz,
        Vec3.init(0.0054 * k * ctx.rob, 0.0076 * k, 0.0086 * k),
        0.0082 * k / (0.94 + 0.10 * m_crisp),
    );
    const d_gt_sweep = bs.sdFlatCapsule(p, gt_base, gt_lat_c, ctx.w_ant, 0.0122 * k * ctx.rob, 0.0132 * k * ctx.rob, 0.0118 * k, 0.0136 * k);
    const d_gt_hood = bs.sdFlatCapsule(p, gt_lat_c, gt_apex, ctx.w_ant, 0.0120 * k * ctx.rob, 0.0082 * k * ctx.rob, 0.0128 * k, 0.0094 * k);
    // Smooth organic Vastus Lateralis transition ridge sweeping down into proximal lateral diaphysis
    const d_vastus_ridge = bs.sdRoundCone(
        p,
        ctx.p_troch.add(Vec3.init(0.0030 * k * ctx.rob, -0.0185 * k, 0.0042 * k)),
        Vec3.init(0.0048 * k * ctx.rob, L - 0.046 * k, -0.0035 * k),
        0.0062 * k,
        0.0058 * k,
    );
    var d_gt = bs.smin(bs.smin(d_gt_block, d_gt_sweep, 0.0058 * k), d_gt_hood, 0.0056 * k);
    d_gt = bs.smin(d_gt, d_vastus_ridge, 0.0062 * k);
    d_prox = bs.smin(d_prox, d_gt, 0.0066 * k);

    // Soft curved superior neck-trochanter saddle notch: defines graceful trochanteric arch without pinching neck
    const saddle_c = lerpV(ctx.p_head, gt_apex, 0.63).add(ctx.w_up.mul(0.0160 * k));
    d_prox = bs.sdSub(d_prox, bs.sdEllipsoid(p, saddle_c, Vec3.init(0.0088 * k, 0.0082 * k, 0.0155 * k)), 0.0042 * k);

    // 4) Natural Rounded-Conical Posteromedial Lesser Trochanter (iliopsoas insertion — smooth crescent in front view!)
    const p_ltroch = Vec3.init(-0.0148 * k * ctx.rob, L - 0.036 * k, -0.0128 * k);
    const lt_root = Vec3.init(-0.0042 * k, L - 0.031 * k, -0.0045 * k);
    const d_ltroch = bs.sdRoundCone(p, lt_root, p_ltroch, 0.0118 * k * ctx.rob, 0.0068 * k * ctx.rob);
    // Smooth inferior pectineal / spiral line tapering lesser trochanter cleanly into posterior shaft
    const p_pect_end = Vec3.init(-0.0035 * k, L - 0.072 * k, -0.0095 * k);
    const d_pect = bs.sdRoundCone(p, p_ltroch.add(Vec3.init(0.0025 * k, -0.002 * k, 0.002 * k)), p_pect_end, 0.0072 * k, 0.0042 * k);
    d_prox = bs.smin(d_prox, bs.smin(d_ltroch, d_pect, 0.0050 * k), 0.0066 * k);

    // 5) Crisp Sweeping Posterior Intertrochanteric Crest + Quadrate Tubercle bridging GT -> LT!
    const crest_top = ctx.p_troch.add(Vec3.init(-0.0028 * k, -0.0025 * k, -0.0118 * k));
    const crest_mid = lerpV(crest_top, p_ltroch, 0.45).add(Vec3.init(0.0005 * k, 0.0, -0.0056 * k));
    const d_icrest1 = bs.sdRoundCone(p, crest_top, crest_mid, 0.0068 * k, 0.0082 * k);
    const d_icrest2 = bs.sdRoundCone(p, crest_mid, p_ltroch, 0.0082 * k, 0.0064 * k);
    const d_quad_tub = bs.sdEllipsoid(p, crest_mid.add(Vec3.init(0.0005 * k, -0.001 * k, -0.0022 * k)), Vec3.init(0.0062 * k, 0.0072 * k, 0.0048 * k));
    d_prox = bs.smin(d_prox, bs.smin(bs.smin(d_icrest1, d_icrest2, 0.0042 * k), d_quad_tub, 0.0040 * k), 0.0048 * k);

    // Subtle Anterior Intertrochanteric Line (capsular attachment ridge across anterior neck-shaft junction)
    const iline_a = ctx.p_troch.add(Vec3.init(-0.0018 * k, -0.0085 * k, 0.0112 * k));
    const iline_b = Vec3.init(-0.0088 * k, L - 0.036 * k, 0.0072 * k);
    d_prox = bs.smin(d_prox, bs.sdRoundCone(p, iline_a, iline_b, 0.0048 * k, 0.0042 * k), 0.0056 * k);

    // Gluteal Tuberosity sweeping posteriorly down from greater trochanter into upper linea aspera
    const glut_a = ctx.p_troch.add(Vec3.init(0.0015 * k, -0.025 * k, -0.0105 * k));
    const glut_b = Vec3.init(0.0018 * k, L - 0.092 * k, -0.0115 * k);
    d_prox = bs.smin(d_prox, bs.sdRoundCone(p, glut_a, glut_b, 0.0050 * k, 0.0036 * k), 0.0048 * k);

    // 6) Deep Posterior Trochanteric (Piriformis) Fossa carved crisply medial to Greater Trochanter!
    const p_tfossa = ctx.p_troch.add(Vec3.init(-0.0115 * k, -0.0045 * k, -0.0128 * k));
    d_prox = bs.sdSub(d_prox, bs.sdEllipsoid(p, p_tfossa, Vec3.init(0.0076 * k, 0.0098 * k, 0.0092 * k)), 0.0028 * k);

    // --- B. CONTINUOUS SMOOTH ANTERIORLY-BOWED DIAPHYSIS + SEAMLESS BIFURCATING LINEA ASPERA ---
    const y_sh0 = 0.016 * k;
    const y_sh1 = L - 0.014 * k;
    const ts = std.math.clamp((p.y - y_sh0) / @max(y_sh1 - y_sh0, 1e-4), 0.0, 1.0);

    // Natural physiological anterior femoral bow peaking around upper-middle diaphysis (~56% height),
    // yielding the classic elongated plumb-line rhythm in pure lateral view!
    const sin_t = @sin(ts * std.math.pi);
    const bow_phase = std.math.pow(f32, ts, 0.86);
    const sin_bow = @sin(bow_phase * std.math.pi);
    const scx = (-0.0015 * k) * sin_t + (0.0036 * k) * bs.smoothstep(0.76, 1.0, ts);
    const scz = (-0.0018 * k) * (1.0 - ts) + (-0.0015 * k) * ts + (0.0166 * k) * sin_bow;

    // Smooth inverted-trumpet distal supracondylar flare (zero abrupt epicondyle bumps!)
    const dist_flare = bs.smoothstep(0.36, 0.0, ts);
    const dist_flare_e = dist_flare * dist_flare * (1.65 - 0.65 * dist_flare);
    const prox_flare = bs.smoothstep(0.72, 1.0, ts);
    const rx_sh = (0.0114 + 0.0034 * prox_flare) * k * ctx.rob + (kw * 0.90 - 0.0114 * k * ctx.rob) * dist_flare_e;
    const rz_sh = (0.0118 + 0.0026 * prox_flare + 0.0058 * dist_flare * dist_flare) * k * ctx.rob;

    const dx_sh = p.x - scx;
    const dz_sh = p.z - scz;
    const k0 = @sqrt((dx_sh / rx_sh) * (dx_sh / rx_sh) + (dz_sh / rz_sh) * (dz_sh / rz_sh));
    const r_min = @min(rx_sh, rz_sh);
    var d_cyl = (k0 - 1.0) * r_min;
    if (k0 > 1e-4) {
        const k1 = @sqrt((dx_sh / (rx_sh * rx_sh)) * (dx_sh / (rx_sh * rx_sh)) + (dz_sh / (rz_sh * rz_sh)) * (dz_sh / (rz_sh * rz_sh)));
        d_cyl = k0 * (k0 - 1.0) / @max(k1, 1e-6);
    }

    // Continuous Posterior Linea Aspera that subtly bifurcates into broad soft Medial & Lateral Supracondylar Lines
    // framing the smooth triangular Popliteal Surface (silky ivory transition in both lateral & posterior views!).
    const la_split_t = bs.smoothstep(0.38, 0.05, ts);
    const la_env = bs.smoothstep(0.03, 0.16, ts) * bs.smoothstep(0.90, 0.72, ts);
    if (la_env > 0.01) {
        const split_x = (kw * 0.72) * la_split_t * la_split_t;
        const ridge_h = (0.0038 * (1.0 - 0.68 * la_split_t)) * k * la_env;
        const la_z = scz - rz_sh * (0.94 - 0.14 * la_split_t) - ridge_h;
        const la_rx = (0.0036 + 0.0028 * la_split_t) * k;
        const la_rz = (0.0050 * (1.0 - 0.50 * la_split_t)) * k * la_env + 0.0018 * k;

        const ldx_r = (p.x - (scx + split_x)) / la_rx;
        const ldx_l = (p.x - (scx - split_x)) / la_rx;
        const ldz = (p.z - la_z) / la_rz;
        const d_la_r = (@sqrt(ldx_r * ldx_r + ldz * ldz) - 1.0) * @min(la_rx, la_rz);
        const d_la_l = (@sqrt(ldx_l * ldx_l + ldz * ldz) - 1.0) * @min(la_rx, la_rz);
        d_cyl = bs.smin(d_cyl, @min(d_la_r, d_la_l), (0.0034 + 0.0034 * la_split_t) * k);
    }

    const cap_y = @max(y_sh0 - p.y, p.y - y_sh1);
    const ex = @max(d_cyl, 0.0);
    const ey = @max(cap_y, 0.0);
    var d_shaft = @sqrt(ex * ex + ey * ey) + @min(@max(d_cyl, cap_y), 0.0);

    // Subtle smooth flattening of the posterior triangular Popliteal Surface above condyles (zero hard seams!)
    const pop_c = ctx.p_kn.add(ctx.w_up.mul(0.052 * k)).add(ctx.w_ant.mul(-0.029 * k));
    d_shaft = bs.sdSub(d_shaft, bs.sdEllipsoidFrame(p, pop_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.56, 0.032 * k, 0.015 * k)), 0.0085 * k);

    // --- C. DISTAL EPIPHYSIS (Bicondylar Knee Joint, Smooth Patellar Trochlea & Deep Intercondylar Fossa) ---
    // Medial condyle projects ~1.4mm further inferiorly & slightly longer AP; lateral condyle projects further anteriorly!
    const mc_c = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.54)).add(ctx.w_up.mul(0.0112 * k)).add(ctx.w_ant.mul(-0.0112 * k));
    const lc_c = ctx.p_kn.add(ctx.w_lat.mul(kw * 0.55)).add(ctx.w_up.mul(0.0126 * k)).add(ctx.w_ant.mul(-0.0098 * k));

    const d_mc = bs.sdEllipsoidFrame(p, mc_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.48, 0.0226 * k, 0.0322 * k));
    const d_lc = bs.sdEllipsoidFrame(p, lc_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.46, 0.0218 * k, 0.0310 * k));

    // Organically integrated Medial & Lateral Epicondyles + Adductor Tubercle (clean bony inflection, zero pasted beads!)
    const mepi_c = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.94)).add(ctx.w_up.mul(0.0195 * k)).add(ctx.w_ant.mul(-0.0040 * k));
    const lepi_c = ctx.p_kn.add(ctx.w_lat.mul(kw * 0.91)).add(ctx.w_up.mul(0.0195 * k)).add(ctx.w_ant.mul(-0.0042 * k));
    const add_tub = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.86)).add(ctx.w_up.mul(0.0355 * k)).add(ctx.w_ant.mul(-0.0055 * k));
    const d_epi = @min(
        bs.sdEllipsoidFrame(p, mepi_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(0.0092 * k, 0.0132 * k, 0.0135 * k)),
        bs.sdEllipsoidFrame(p, lepi_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(0.0084 * k, 0.0125 * k, 0.0128 * k)),
    );
    const d_add = bs.sdEllipsoidFrame(p, add_tub, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(0.0056 * k, 0.0074 * k, 0.0062 * k));

    // Sculpted Anterior Patellar Trochlear Facets (higher/more anterior lateral lip stabilizing patellar tracking!)
    const tr_lat_c = ctx.p_kn.add(ctx.w_lat.mul(kw * 0.44)).add(ctx.w_up.mul(0.0225 * k)).add(ctx.w_ant.mul(kr * 0.36));
    const tr_med_c = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.41)).add(ctx.w_up.mul(0.0198 * k)).add(ctx.w_ant.mul(kr * 0.31));
    const d_tr_lat = bs.sdEllipsoidFrame(p, tr_lat_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.36, 0.0205 * k, kr * 0.21));
    const d_tr_med = bs.sdEllipsoidFrame(p, tr_med_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.34, 0.0185 * k, kr * 0.19));
    // Smooth anterior suprapatellar bridge seamlessly uniting trochlea to distal shaft
    const tr_floor_c = ctx.p_kn.add(ctx.w_up.mul(0.025 * k)).add(ctx.w_ant.mul(kr * 0.23));
    const d_tr_floor = bs.sdEllipsoidFrame(p, tr_floor_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.64, 0.024 * k, kr * 0.22));

    var d_dist = bs.smin(d_mc, d_lc, 0.0085 * k);
    d_dist = bs.smin(d_dist, bs.smin(bs.smin(d_tr_lat, d_tr_med, 0.0072 * k), d_tr_floor, 0.0074 * k), 0.0068 * k);
    d_dist = bs.smin(d_dist, bs.smin(d_epi, d_add, 0.0060 * k), 0.0082 * k);

    var d = bs.smin(bs.smin(d_prox, d_shaft, 0.0095 * k), d_dist, 0.0105 * k);

    // Gentle saddle-shaped Anterior Patellar Trochlear Groove (smoothly cradles patellar posterior ridge, no hole!)
    const tr_gr_a = ctx.p_kn.add(ctx.w_lat.mul(kw * 0.02)).add(ctx.w_up.mul(0.037 * k)).add(ctx.w_ant.mul(kr * 0.67));
    const tr_gr_b = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.02)).add(ctx.w_up.mul(-0.003 * k)).add(ctx.w_ant.mul(kr * 0.60));
    d = bs.sdSub(d, bs.sdRoundCone(p, tr_gr_a, tr_gr_b, 0.0112 * k, 0.0110 * k), 0.0056 * k);

    // Carve genuinely DEEP arched Posterior Intercondylar Fossa (Notch) between condyles!
    const ic_a = ctx.p_kn.add(ctx.w_up.mul(-0.013 * k)).add(ctx.w_ant.mul(-0.028 * k));
    const ic_b = ctx.p_kn.add(ctx.w_up.mul(0.018 * k)).add(ctx.w_ant.mul(-0.017 * k));
    const d_notch = bs.sdFlatCapsule(p, ic_a, ic_b, ctx.w_lat, 0.0175 * k, 0.0142 * k, kw * 0.25, kw * 0.23);
    d = bs.sdSub(d, d_notch, 0.0032 * k);

    const ic_back = ctx.p_kn.add(ctx.w_up.mul(0.003 * k)).add(ctx.w_ant.mul(-0.033 * k));
    d = bs.sdSub(d, bs.sdEllipsoidFrame(p, ic_back, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.24, 0.0195 * k, 0.0195 * k)), 0.0028 * k);

    return d;
}

// =============================================================================
// 2. PATELLA (Anatomically True Rounded Chestnut-Shield Sesamoid + Articular Facets)
// =============================================================================

const PatellaCtx = struct {
    pw: f32,
    ph: f32,
    pt: f32,
};

fn patellaSdf(ctx: PatellaCtx, p_in: Vec3) f32 {
    const pw = ctx.pw;
    const ph = ctx.ph;
    const pt = ctx.pt;

    // Gentle physiological anterior tilt (~6 deg superiorly leaning slightly back into suprapatellar trochlea)
    const ca: f32 = 0.9945;
    const sa: f32 = 0.1045;
    const p = Vec3.init(p_in.x, p_in.y * ca + p_in.z * sa, -p_in.y * sa + p_in.z * ca);

    // Classic osteological rounded-shield chestnut patella (broad convex superior base, fuller lateral border,
    // softly-tapered blunt rounded inferior apex — matches lower_limb_pelvis_knee_foot_front_lat3q.jpg!)
    const d_upper = bs.sdEllipsoid(p, Vec3.init(pw * 0.05, ph * 0.24, pt * 0.14), Vec3.init(pw * 0.96, ph * 0.56, pt * 0.72));
    const d_mid = bs.sdEllipsoid(p, Vec3.init(pw * 0.02, -ph * 0.16, pt * 0.08), Vec3.init(pw * 0.74, ph * 0.52, pt * 0.64));
    // Softly tapered, rounded inferior apex (classic anatomical shield silhouette!)
    const d_apex = bs.sdEllipsoid(p, Vec3.init(-pw * 0.02, -ph * 0.56, -pt * 0.04), Vec3.init(pw * 0.38, ph * 0.34, pt * 0.46));
    // Thick gently-beveled superior base border receiving quadriceps femoris tendon
    const d_base_rim = bs.sdEllipsoid(p, Vec3.init(pw * 0.04, ph * 0.50, -pt * 0.02), Vec3.init(pw * 0.84, ph * 0.26, pt * 0.58));

    var d = bs.smin(bs.smin(d_upper, d_mid, pt * 0.58), d_apex, pt * 0.52);
    d = bs.smin(d, d_base_rim, pt * 0.44);

    // Posterior vertical median articular ridge tracking snugly inside the femoral trochlear groove!
    const d_ridge = bs.sdRoundCone(
        p,
        Vec3.init(-pw * 0.08, ph * 0.46, -pt * 0.44),
        Vec3.init(-pw * 0.04, -ph * 0.40, -pt * 0.34),
        pt * 0.44,
        pt * 0.36,
    );
    d = bs.smin(d, d_ridge, pt * 0.42);

    // Asymmetric concave posterior articular facets (wider, deeper lateral facet vs narrower medial facet!)
    const f_lat = bs.sdEllipsoid(p, Vec3.init(pw * 0.60, ph * 0.08, -pt * 1.12), Vec3.init(pw * 0.64, ph * 0.68, pt * 0.56));
    const f_med = bs.sdEllipsoid(p, Vec3.init(-pw * 0.64, ph * 0.08, -pt * 1.10), Vec3.init(pw * 0.46, ph * 0.62, pt * 0.52));
    d = bs.sdSub(d, f_lat, pt * 0.32);
    d = bs.sdSub(d, f_med, pt * 0.32);

    return d;
}

// =============================================================================
// 3. TIBIA (Broad Symmetrical Mushroom-Eave Plateau + Crisp Intercondylar Eminence,
//    Teardrop Tibial Tuberosity Flowing Into Razor S-Curved Anterior Crest,
//    Crisp Posterior Soleal Line, Bell-Flared Distal Plafond + Asymmetric Medial Malleolus)
// =============================================================================

const TibiaCtx = struct {
    k: f32,
    rob: f32,
    shin_len: f32,
    kn_w: f32,
    kn_r: f32,
    an_rx: f32,
    an_rz: f32,
    p_tub: Vec3,
    p_mmal: Vec3,
};

fn tibiaSdf(ctx: TibiaCtx, p: Vec3) f32 {
    const k = ctx.k;
    const L = ctx.shin_len;
    const kw = ctx.kn_w;
    const kr = ctx.kn_r;
    const arx = ctx.an_rx;
    const arz = ctx.an_rz;

    // --- A. PROXIMAL EPIPHYSIS (Broad Overhanging Mushroom-Eave Tibial Plateau — cf. CGATLAS ref!) ---
    const y_plat = L - 0.0092 * k;
    const mc_p = Vec3.init(-kw * 0.57, y_plat - 0.0122 * k, -0.0072 * k);
    const lc_p = Vec3.init(kw * 0.59, y_plat - 0.0122 * k, -0.0080 * k);
    const d_mc = bs.sdEllipsoid(p, mc_p, Vec3.init(kw * 0.60, 0.0176 * k, 0.0282 * k));
    const d_lc = bs.sdEllipsoid(p, lc_p, Vec3.init(kw * 0.61, 0.0172 * k, 0.0270 * k));
    const d_plat_c = bs.sdEllipsoid(p, Vec3.init(0.001 * k, y_plat - 0.0132 * k, -0.0038 * k), Vec3.init(kw * 0.94, 0.0160 * k, 0.0258 * k));
    // Distinct anterolateral Gerdy's Tubercle (IT band boss) blended smoothly into lateral condylar rim
    const d_gerdy = bs.sdEllipsoid(p, Vec3.init(kw * 0.78, y_plat - 0.0165 * k, 0.0128 * k), Vec3.init(0.0084 * k, 0.0072 * k, 0.0076 * k));
    // Concave funnel-shaped proximal metaphysis transitioning smoothly from overhanging condyles into shaft!
    const d_meta = bs.sdFlatCapsule(
        p,
        Vec3.init(0.000 * k, y_plat - 0.017 * k, -0.004 * k),
        Vec3.init(-0.001 * k, y_plat - 0.064 * k, 0.0005 * k),
        Vec3.init(0, 0, 1),
        kw * 0.72,
        0.0138 * k * ctx.rob,
        0.0205 * k,
        0.0134 * k * ctx.rob,
    );

    var d_prox = bs.smin(bs.smin(d_mc, d_lc, 0.0068 * k), d_plat_c, 0.0065 * k);
    d_prox = bs.smin(d_prox, d_gerdy, 0.0066 * k);
    d_prox = bs.smin(d_prox, d_meta, 0.0092 * k);

    // Organic rounded top plateau with ~6 deg posterior tibial slope
    const slope_n = Vec3.init(0.0, 0.994, 0.105).norm();
    d_prox = bs.sdSub(d_prox, -bs.sdPlane(p, Vec3.init(0.0, y_plat, -0.005 * k), slope_n), 0.0048 * k);

    // Subtly concave medial & lateral meniscal articular dishes
    const dish_m = bs.sdEllipsoid(p, Vec3.init(-kw * 0.54, y_plat + 0.0054 * k, -0.006 * k), Vec3.init(kw * 0.40, 0.0092 * k, 0.0205 * k));
    const dish_l = bs.sdEllipsoid(p, Vec3.init(kw * 0.54, y_plat + 0.0054 * k, -0.007 * k), Vec3.init(kw * 0.38, 0.0088 * k, 0.0195 * k));
    d_prox = bs.sdSub(d_prox, dish_m, 0.0036 * k);
    d_prox = bs.sdSub(d_prox, dish_l, 0.0036 * k);

    // Smooth concave underside sculpt beneath overhanging condyles (clean CGATLAS mushroom eave — ZERO pinch creases!)
    const eave_post_l = bs.sdEllipsoid(p, Vec3.init(kw * 0.78, y_plat - 0.052 * k, -0.025 * k), Vec3.init(kw * 0.44, 0.020 * k, 0.0145 * k));
    const eave_post_m = bs.sdEllipsoid(p, Vec3.init(-kw * 0.78, y_plat - 0.052 * k, -0.024 * k), Vec3.init(kw * 0.44, 0.020 * k, 0.0140 * k));
    // Subtle anteromedial & anterolateral subcondylar hollows framing the teardrop tibial tuberosity (classic Y-shading!)
    const sub_ant_m = bs.sdEllipsoid(p, Vec3.init(-kw * 0.56, y_plat - 0.052 * k, 0.024 * k), Vec3.init(kw * 0.34, 0.022 * k, 0.0135 * k));
    const sub_ant_l = bs.sdEllipsoid(p, Vec3.init(kw * 0.60, y_plat - 0.052 * k, 0.025 * k), Vec3.init(kw * 0.34, 0.022 * k, 0.0135 * k));
    d_prox = bs.sdSub(d_prox, eave_post_l, 0.0075 * k);
    d_prox = bs.sdSub(d_prox, eave_post_m, 0.0075 * k);
    d_prox = bs.sdSub(d_prox, sub_ant_m, 0.0068 * k);
    d_prox = bs.sdSub(d_prox, sub_ant_l, 0.0068 * k);

    // Clean, voxel-resolved Central Intercondylar Eminence (twin rounded tibial spines tucking into femoral notch!)
    const sp_m = bs.sdRoundCone(p, Vec3.init(-0.0056 * k, y_plat - 0.004 * k, -0.0055 * k), Vec3.init(-0.0046 * k, y_plat + 0.0056 * k, -0.0060 * k), 0.0068 * k, 0.0042 * k);
    const sp_l = bs.sdRoundCone(p, Vec3.init(0.0056 * k, y_plat - 0.004 * k, -0.0060 * k), Vec3.init(0.0046 * k, y_plat + 0.0050 * k, -0.0065 * k), 0.0064 * k, 0.0040 * k);
    d_prox = bs.smin(d_prox, bs.smin(sp_m, sp_l, 0.0030 * k), 0.0032 * k);

    // Sculpted Teardrop Anterior Tibial Tuberosity (crisp compact upper patellar boss tapering seamlessly into S-crest!)
    const tub_top = Vec3.init(0.0022 * k, y_plat - 0.025 * k, @max(ctx.p_tub.z * 0.72, kr * 0.42));
    const tub_mid = Vec3.init(0.0018 * k, y_plat - 0.043 * k, @max(ctx.p_tub.z * 0.77, kr * 0.46));
    const tub_tail = Vec3.init(0.0012 * k, y_plat - 0.076 * k, 0.0185 * k * ctx.rob);
    const d_tub_body = bs.sdFlatCapsule(p, tub_top, tub_mid, Vec3.init(0, 0, 1), 0.0076 * k * ctx.rob, 0.0084 * k * ctx.rob, 0.0074 * k, 0.0090 * k);
    const d_tub_ramp = bs.sdFlatCapsule(p, tub_mid, tub_tail, Vec3.init(1, 0, 0), 0.0092 * k, 0.0050 * k, 0.0070 * k * ctx.rob, 0.0038 * k * ctx.rob);
    d_prox = bs.smin(d_prox, bs.smin(d_tub_body, d_tub_ramp, 0.0048 * k), 0.0060 * k);

    // Smooth Organic Oblique Posterior Soleal (Popliteal) Line (subtle anatomical muscle-attachment ridge — cf. CGATLAS!)
    const sol_a = Vec3.init(kw * 0.44, y_plat - 0.038 * k, -0.0148 * k);
    const sol_mid = Vec3.init(0.0035 * k, y_plat - 0.078 * k, -0.0138 * k);
    const sol_b = Vec3.init(-0.0090 * k * ctx.rob, y_plat - 0.128 * k, -0.0108 * k);
    const d_soleal = bs.smin(
        bs.sdRoundCone(p, sol_a, sol_mid, 0.0052 * k, 0.0046 * k),
        bs.sdRoundCone(p, sol_mid, sol_b, 0.0046 * k, 0.0034 * k),
        0.0050 * k,
    );

    // --- B. AUTHENTIC TRIANGULAR-PRISM DIAPHYSIS WITH RAZOR-CRISP S-CURVED ANTERIOR CREST ---
    const y0 = 0.024 * k;
    const y1 = y_plat - 0.028 * k;
    const t = std.math.clamp((p.y - y0) / @max(y1 - y0, 1e-4), 0.0, 1.0);

    // Classic CGATLAS slender distal-third waist broadening smoothly upward to condyles & downward to ankle bell
    const waist_prof = 0.77 + 0.30 * std.math.pow(f32, @abs(t - 0.24), 1.45) + 0.26 * bs.smoothstep(0.68, 1.0, t) + 0.32 * bs.smoothstep(0.18, 0.0, t);
    const scale_s = waist_prof * k * ctx.rob;

    // Subtle physiological S-curve: upper-mid shaft leans slightly laterally, distal 1/3 sweeps medially into medial malleolus!
    const cx = (-0.0042 * k) * bs.smoothstep(0.36, 0.0, t) + (0.0020 * k) * @sin(t * std.math.pi);
    const cz = (0.0014 * k) * @sin(t * std.math.pi * 1.08);
    // Razor-crisp S-curved Anterior Border (Crest): upper sweeps slightly lateral, mid-lower sweeps gently medial!
    const crest_s = (0.0036 * k) * @sin((t - 0.30) * std.math.pi * 1.25) - (0.0062 * k) * bs.smoothstep(0.34, 0.0, t);

    const ax = cx + crest_s;
    const az = cz + 0.0182 * scale_s;
    const bx = cx - 0.0112 * scale_s;
    const bz = cz - 0.0108 * scale_s;
    const lcx = cx + 0.0116 * scale_s;
    const lcz = cz - 0.0086 * scale_s;

    // Sharper anterior ridge along mid 2/3, rounding smoothly into broad flat anterior surface near distal ankle!
    const tri_round = (0.0018 + 0.0046 * bs.smoothstep(0.24, 0.0, t) + 0.0014 * bs.smoothstep(0.84, 1.0, t)) * k;
    var d_tri = sdTriangle2D(p.x, p.z, ax, az, bx, bz, lcx, lcz) - tri_round;

    // Rounded convex posterior diaphysis belly (prevents flat/knife-edge rear wall — cf. CGATLAS back view!)
    const post_rx = 0.0108 * scale_s;
    const post_rz = 0.0062 * scale_s;
    const pdx = (p.x - (cx + 0.0002 * k)) / post_rx;
    const pdz = (p.z - (cz - 0.0092 * scale_s)) / post_rz;
    const d_post_belly = (@sqrt(pdx * pdx + pdz * pdz) - 1.0) * @min(post_rx, post_rz);
    d_tri = bs.smin(d_tri, d_post_belly, 0.0034 * k);

    // Subtle longitudinal concavity along anterolateral (tibialis anterior) surface!
    const lat_f_x = cx + 0.0148 * scale_s;
    const lat_f_z = cz + 0.0076 * scale_s;
    const lat_dist = @sqrt((p.x - lat_f_x) * (p.x - lat_f_x) + (p.z - lat_f_z) * (p.z - lat_f_z)) - 0.0092 * scale_s;
    const lat_env = bs.smoothstep(0.10, 0.26, t) * bs.smoothstep(0.92, 0.72, t);
    if (lat_env > 0.01) {
        d_tri = bs.sdSub(d_tri, lat_dist + (1.0 - lat_env) * 0.012 * k, 0.0030 * k);
    }

    const cap_y = @max(y0 - p.y, p.y - y1);
    const ex = @max(d_tri, 0.0);
    const ey = @max(cap_y, 0.0);
    var d_shaft = @sqrt(ex * ex + ey * ey) + @min(@max(d_tri, cap_y), 0.0);
    // Blend smooth oblique Soleal Line organically onto posterior proximal shaft!
    d_shaft = bs.smin(d_shaft, d_soleal, 0.0062 * k);

    // --- C. BELL-FLARED DISTAL EPIPHYSIS (Substantial Plafond + Asymmetric Anterior-High Medial Malleolus!) ---
    const y_plaf = 0.0120 * k;
    const d_flare = bs.sdFlatCapsule(
        p,
        Vec3.init(-0.0020 * k, y_plaf + 0.0075 * k, 0.0014 * k),
        Vec3.init(-0.0022 * k, y_plaf + 0.072 * k, 0.0),
        Vec3.init(0, 0, 1),
        arx * 0.89,
        0.0108 * k * ctx.rob,
        arz * 0.59,
        0.0106 * k * ctx.rob,
    );
    // Broad organic distal tibial bell rim with distinct anterior plafond lip hugging talar dome!
    const d_lip = bs.sdEllipsoid(
        p,
        Vec3.init(-0.0012 * k, y_plaf + 0.0070 * k, 0.0026 * k),
        Vec3.init(arx * 0.90, 0.0140 * k, arz * 0.60),
    );
    // Thickened Anterior Tibial Rim Margin curving smoothly above talar neck (cf. CGATLAS anterior distal tibia!)
    const d_ant_lip = bs.sdFlatCapsule(
        p,
        Vec3.init(-arx * 0.58, y_plaf + 0.0046 * k, arz * 0.39),
        Vec3.init(arx * 0.52, y_plaf + 0.0040 * k, arz * 0.34),
        Vec3.init(0, 1, 0),
        0.0074 * k,
        0.0070 * k,
        0.0062 * k,
        0.0058 * k,
    );
    // Posterior Malleolus (Volkmann's lip) overhanging posterior talar dome slightly lower than anterior lip!
    const d_pmal = bs.sdEllipsoid(
        p,
        Vec3.init(0.002 * k, y_plaf + 0.0005 * k, -arz * 0.42),
        Vec3.init(arx * 0.56, 0.0088 * k, 0.0084 * k),
    );
    // Anterolateral Tillaux-Chaput tubercle hugging anterior distal fibular syndesmosis
    const d_chaput = bs.sdEllipsoid(
        p,
        Vec3.init(arx * 0.58, y_plaf + 0.0062 * k, arz * 0.31),
        Vec3.init(0.0070 * k, 0.0076 * k, 0.0068 * k),
    );

    // Robust, Anteriorly-Positioned & Higher Medial Malleolus (~12mm higher & ~15mm more anterior than lateral malleolus!):
    const mm_top = Vec3.init(-arx * 0.56, y_plaf + 0.025 * k, 0.0042 * k);
    const mm_ant = Vec3.init(-arx * 0.72, -0.0022 * k, 0.0076 * k);
    const mm_post = Vec3.init(-arx * 0.69, 0.0020 * k, -0.0052 * k);
    const d_mmal_ant = bs.sdFlatCapsule(p, mm_top, mm_ant, Vec3.init(1, 0, 0), 0.0136 * k, 0.0098 * k, 0.0080 * k, 0.0062 * k);
    const d_mmal_post = bs.sdRoundCone(p, mm_top.add(Vec3.init(0, -0.003 * k, -0.0055 * k)), mm_post, 0.0094 * k, 0.0072 * k);
    const d_mmal_body = bs.sdEllipsoid(
        p,
        Vec3.init(-arx * 0.69, y_plaf - 0.0052 * k, 0.0024 * k),
        Vec3.init(0.0086 * k, 0.0134 * k, 0.0140 * k),
    );
    const d_mmal = bs.smin(bs.smin(d_mmal_ant, d_mmal_post, 0.0054 * k), d_mmal_body, 0.0056 * k);

    var d_dist = bs.smin(bs.smin(d_flare, bs.smin(d_lip, d_ant_lip, 0.0058 * k), 0.0072 * k), bs.smin(bs.smin(d_mmal, d_pmal, 0.0052 * k), d_chaput, 0.0048 * k), 0.0062 * k);

    // Concave cylindrical Tibial Plafond mortise ceiling (~1.8mm snug articulation over talar trochlea!)
    const pl_a = Vec3.init(-arx * 0.48, y_plaf - 0.0136 * k, 0.0005 * k);
    const pl_b = Vec3.init(arx * 0.58, y_plaf - 0.0136 * k, -0.0005 * k);
    d_dist = bs.sdSub(d_dist, bs.sdRoundCone(p, pl_a, pl_b, 0.0158 * k, 0.0162 * k), 0.0020 * k);

    // Smooth Posteromedial Malleolar Sulcus (pulley groove for Tibialis Posterior & FDL — thick cortical floor, zero nick!)
    const ms_a = Vec3.init(-arx * 0.74, y_plaf + 0.024 * k, -0.0124 * k);
    const ms_b = Vec3.init(-arx * 0.75, 0.0005 * k, -0.0096 * k);
    d_dist = bs.sdSub(d_dist, bs.sdCapsule(p, ms_a, ms_b, 0.0042 * k), 0.0028 * k);

    // Crisp lateral Fibular Notch (incisura fibularis) cradling distal fibular syndesmosis cleanly!
    const fn_a = Vec3.init(arx * 0.75, y_plaf - 0.002 * k, -0.0068 * k);
    const fn_b = Vec3.init(arx * 0.77, y_plaf + 0.042 * k, -0.0068 * k);
    d_dist = bs.sdSub(d_dist, bs.sdRoundCone(p, fn_a, fn_b, 0.0072 * k, 0.0060 * k), 0.0022 * k);

    const d_upper = bs.smin(d_prox, d_shaft, 0.0085 * k);
    return bs.smin(d_upper, d_dist, 0.0088 * k);
}

// =============================================================================
// 4. FIBULA (Prominent Posterolateral Head + Styloid Apex -> Constricted Neck
//    -> Slender Straight Shaft + Clean Interosseous Space -> Distal Syndesmosis
//    -> Distinctly Lower & More-Posterior Spearhead Lateral Malleolus)
// =============================================================================

const FibulaProfileCtx = struct {
    k: f32,
    rob: f32,
    side: f32,
};

fn fibulaProfile(ctx: FibulaProfileCtx, t: f32, th: f32) [2]f32 {
    const k = ctx.k * ctx.rob;
    const ct = @cos(th);
    const st = @sin(th);

    // Prominent bulbous four-faceted Fibular Head with distinct posterolateral styloid apex + constricted neck
    const head_bulge = @exp(-std.math.pow(f32, (t - 0.046) / 0.036, 2.0));
    const apex_taper = bs.smoothstep(0.0, 0.026, t);
    const neck_pinch = 1.0 - 0.22 * @exp(-std.math.pow(f32, (t - 0.118) / 0.036, 2.0));
    // Sculpted elongated teardrop/spearhead Lateral Malleolus: widest at ankle-joint boss (t ~ 0.915),
    // tapering cleanly down into a sleek triangular spear tip!
    const mal_bulge = @exp(-std.math.pow(f32, (t - 0.915) / 0.056, 2.0));
    const tip_taper = bs.smoothstep(1.0, 0.942, t);

    var ru = (0.0044 * k) * neck_pinch;
    var rv = (0.0052 * k) * neck_pinch;

    // Prominent anatomical Fibular Head (clearly visible laterally right below lateral tibial eave — cf. CGATLAS!)
    ru = ru * (0.40 + 0.60 * apex_taper) + (0.0096 * k) * head_bulge;
    rv = rv * (0.40 + 0.60 * apex_taper) + (0.0104 * k) * head_bulge;

    // Crisp 3-crest fluted interosseous shaft (slender & taut!)
    const shaft_env = bs.smoothstep(0.14, 0.24, t) * bs.smoothstep(0.84, 0.72, t);
    const flute = 1.0 + 0.18 * shaft_env * @cos(3.0 * th - ctx.side * 0.45);
    ru *= flute;
    rv *= flute;

    // Spearhead Lateral Malleolus: flat medial talar facet, gently convex lateral subcutaneous boss,
    // shallow posterior peroneal groove, gracefully tapered triangular inferior tip!
    const med_flat: f32 = if (ct * ctx.side < 0.0 and t > 0.82) 0.58 else 1.0;
    const post_groove: f32 = if (st < -0.52 and t > 0.86) 0.84 else 1.0;
    const spear_tip = bs.smoothstep(1.0, 0.922, t);
    ru = (ru * (0.42 + 0.58 * tip_taper) + (0.0044 * k) * mal_bulge * (0.30 + 0.70 * spear_tip)) * med_flat;
    rv = (rv * (0.40 + 0.60 * tip_taper) + (0.0098 * k) * mal_bulge * (0.34 + 0.66 * spear_tip)) * post_groove;

    return .{ ct * ru, st * rv };
}

fn buildFibula(mesh: *QuadMesh, atlas: *const LandmarkAtlas, b_sh: Bone, side: f32, k: f32, rob: f32, kw: f32, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const j = atlas.bind_joints;
    const kn = j[@intFromEnum(b_sh)];
    const an = j[@intFromEnum(if (side > 0) Bone.foot_l else Bone.foot_r)];

    // Snug proximal tibiofibular joint seated cleanly under posterolateral tibial eave (ZERO front penetration, tight posterior seat!):
    const p_apex = kn.add(Vec3.init(side * (kw * 0.89), -0.0215 * k, -0.0168 * k));
    const p_head = kn.add(Vec3.init(side * (kw * 0.94), -0.0335 * k, -0.0148 * k));
    const p_neck = kn.add(Vec3.init(side * (kw * 0.90), -0.059 * k, -0.0135 * k));

    // Clean interosseous space -> snug syndesmosis locked into incisura fibularis -> outer malleolar boss
    // -> sleek spearhead tip ~12mm LOWER & ~15mm MORE POSTERIOR than medial malleolus, hugging talus!
    const p_synd = an.add(Vec3.init(side * (sp.ankle_rx * 0.745), 0.026 * k, -0.0068 * k));
    const p_boss = an.add(Vec3.init(side * (sp.ankle_rx * 0.825), -0.0010 * k, -0.0098 * k));
    const p_lmal = an.add(Vec3.init(side * (sp.ankle_rx * 0.775), -0.0145 * k, -0.0128 * k));

    const N_ST = 36;
    var pts: [N_ST]Vec3 = undefined;
    for (0..N_ST) |idx| {
        const t = @as(f32, @floatFromInt(idx)) / @as(f32, @floatFromInt(N_ST - 1));
        const bp = if (t < 0.05)
            lerpV(p_apex, p_head, t / 0.05)
        else if (t < 0.13)
            lerpV(p_head, p_neck, (t - 0.05) / 0.08)
        else if (t < 0.85) blk: {
            const u = (t - 0.13) / 0.72;
            // Subtle straight-taut diaphysis preserving crisp daylight interosseous gap (cf. CGATLAS ref!)
            const bow = Vec3.init(side * 0.0026 * k * @sin(u * std.math.pi), 0.0, -0.0022 * k * @sin(u * std.math.pi));
            break :blk lerpV(p_neck, p_synd, u).add(bow);
        } else if (t < 0.93)
            lerpV(p_synd, p_boss, (t - 0.85) / 0.08)
        else
            lerpV(p_boss, p_lmal, (t - 0.93) / 0.07);

        pts[idx] = atlas.pt(b_sh, bp);
    }

    const ctx: FibulaProfileCtx = .{ .k = k, .rob = rob, .side = side };
    try bs.addSculptedTube(mesh, &pts, Vec3.init(0, 0, 1), 16, ctx, fibulaProfile, .bone);

    if (anchors) |anc| {
        const si = ba.sideIdx(side);
        anc.fibular_head[si] = atlas.pt(b_sh, p_head);
        anc.lat_malleolus[si] = atlas.pt(b_sh, p_lmal);
        anc.retromalleolar_lat[si] = atlas.pt(b_sh, p_lmal.add(Vec3.init(-side * 0.0015 * k, 0.0045 * k, -0.0080 * k)));
        for (0..5) |fi| {
            const idx = 2 + (fi * (N_ST - 4)) / 4;
            anc.fibula_shaft[si][fi] = pts[idx];
        }
    }
}

// =============================================================================
// 5. ARTICULATED 28-BONE FOOT SKELETON (26 Canonical Bones + 2 Hallux Sesamoids:
//    Pulley Talus, ~21° Pitched Calcaneus + Sustentaculum FHL Groove, 5 Faceted
//    Roman-Arch Tarsals, 5 Arched Metatarsals + MT5 Styloid + Paired Sesamoids,
//    and 14 Snugly Articulated Phalanges Synced 1:1 with 5-Toe Skin!)
// =============================================================================

const FootScale = struct {
    k: f32,
    fl: f32,
    y_an: f32,
    arx: f32,
    rob: f32,
};

// --- 5A. TALUS (Broad Wedge Trochlear Dome + Short Sturdy Neck + Rounded Head Seated in Navicular!) ---
fn talusSdf(fs: FootScale, p: Vec3) f32 {
    const k = fs.k;
    const fl = fs.fl;
    const yan = fs.y_an;
    const arx = fs.arx;

    // 1) Broad anteriorly-wider Wedge Trochlear Dome locking snugly inside tibial/fibular ankle mortise!
    const tro_w = @min(arx * 0.63, fl * 0.086);
    const dome_med_ant = Vec3.init(-tro_w * 0.68, yan - 0.0022 * k, 0.022 * fl);
    const dome_lat_ant = Vec3.init(tro_w * 0.70, yan - 0.0022 * k, 0.020 * fl);
    const dome_med_post = Vec3.init(-tro_w * 0.56, yan - 0.0036 * k, -0.026 * fl);
    const dome_lat_post = Vec3.init(tro_w * 0.58, yan - 0.0036 * k, -0.028 * fl);
    var d_body = bs.smin(
        bs.sdRoundCone(p, dome_med_ant, dome_lat_ant, 0.0158 * k, 0.0162 * k),
        bs.sdRoundCone(p, dome_med_post, dome_lat_post, 0.0148 * k, 0.0150 * k),
        0.0065 * k,
    );
    const d_core = bs.sdEllipsoid(p, Vec3.init(-0.002 * fl, yan - 0.0062 * k, -0.002 * fl), Vec3.init(tro_w * 1.12, 0.0168 * k, fl * 0.092));
    d_body = bs.smin(d_body, d_core, 0.0048 * k);

    // Central sagittal Trochlear Saddle Groove
    const sulc_a = Vec3.init(0.0, yan + 0.0168 * k, -0.075 * fl);
    const sulc_b = Vec3.init(0.0, yan + 0.0168 * k, 0.075 * fl);
    d_body = bs.sdSub(d_body, bs.sdCapsule(p, sulc_a, sulc_b, 0.0058 * k), 0.0026 * k);

    // Lateral triangular malleolar process & twin posterior tubercles (framing the FHL tendon groove!)
    const d_lat_p = bs.sdEllipsoid(p, Vec3.init(tro_w * 0.96, yan - 0.0135 * k, -0.010 * fl), Vec3.init(0.0076 * k, 0.0072 * k, 0.0102 * k));
    const d_post_lat = bs.sdEllipsoid(p, Vec3.init(0.016 * fl, yan - 0.0130 * k, -0.076 * fl), Vec3.init(0.0068 * k, 0.0064 * k, 0.0092 * k));
    const d_post_med = bs.sdEllipsoid(p, Vec3.init(-0.025 * fl, yan - 0.0130 * k, -0.072 * fl), Vec3.init(0.0064 * k, 0.0062 * k, 0.0086 * k));
    d_body = bs.smin(d_body, @min(d_lat_p, @min(d_post_lat, d_post_med)), 0.0040 * k);

    // 2) Short, Sturdy Talar Neck angling medially & gently plantarly into high medial arch!
    const neck_a = Vec3.init(-0.012 * fl, yan - 0.0085 * k, 0.026 * fl);
    const neck_b = Vec3.init(-0.048 * fl, yan * 0.63, 0.098 * fl);
    const d_neck = bs.sdFlatCapsule(p, neck_a, neck_b, Vec3.init(0, 1, 0), 0.0154 * k, 0.0142 * k, 0.0136 * k, 0.0124 * k);

    // 3) Broad Convex Ovoid Talar Head seating snugly into concave posterior Navicular cup (`z ≈ +0.168*fl`)
    const head_c = Vec3.init(-0.056 * fl, yan * 0.60, 0.126 * fl);
    const d_head = bs.sdEllipsoid(p, head_c, Vec3.init(0.0162 * k, 0.0140 * k, fl * 0.045));

    var d = bs.smin(bs.smin(d_body, d_neck, 0.0052 * k), d_head, 0.0046 * k);

    // Crisp inferior Subtalar Sulcus -> authentic Sinus Tarsi tunnel with Calcaneus!
    const subt_c = Vec3.init(0.024 * fl, yan * 0.46, 0.046 * fl);
    d = bs.sdSub(d, bs.sdEllipsoid(p, subt_c, Vec3.init(0.0125 * k, 0.0074 * k, fl * 0.052)), 0.0026 * k);

    return d;
}

// --- 5B. CALCANEUS (Substantial Organic Heel Tuberosity + Sculpted Sustentaculum Tali + High Medial Arch!) ---
fn calcaneusSdf(fs: FootScale, p: Vec3) f32 {
    const k = fs.k;
    const fl = fs.fl;
    const yan = fs.y_an;
    const heel_w = @min(fs.arx * 0.64, fl * 0.076);

    // 1) Substantial Deeply-Rounded Organic Posterior Calcaneal Tuberosity (grounded vertical heel, no upturned rear tip!)
    const d_heel_core = bs.sdEllipsoid(p, Vec3.init(0.002 * fl, yan * 0.43, -0.136 * fl), Vec3.init(heel_w * 1.00, yan * 0.32, fl * 0.104));
    // Weight-bearing plantar medial & lateral processes anchoring rearfoot cleanly onto floor plane
    const d_med_proc = bs.sdEllipsoid(p, Vec3.init(-heel_w * 0.40, 0.0168 * k, -0.162 * fl), Vec3.init(heel_w * 0.66, 0.0110 * k, fl * 0.060));
    const d_lat_proc = bs.sdEllipsoid(p, Vec3.init(heel_w * 0.44, 0.0172 * k, -0.158 * fl), Vec3.init(heel_w * 0.56, 0.0104 * k, fl * 0.056));
    // Rounded grounded posterior Achilles tuberosity wall (balanced height so upper heel slopes gently without hooking up!)
    const d_achilles = bs.sdEllipsoid(p, Vec3.init(0.002 * fl, yan * 0.42, -0.194 * fl), Vec3.init(heel_w * 0.86, yan * 0.26, fl * 0.055));

    var d_calc = bs.smin(d_heel_core, bs.smin(d_med_proc, d_lat_proc, 0.0054 * k), 0.0064 * k);
    d_calc = bs.smin(d_calc, d_achilles, 0.0074 * k);

    // 2) Thick Upward-Pitched Anterior Body (~22° calcaneal pitch) + Posterior Subtalar Articular Facet cradling Talus!
    const pitch_a = Vec3.init(0.004 * fl, yan * 0.39, -0.125 * fl);
    const pitch_b = Vec3.init(0.044 * fl, yan * 0.47, 0.118 * fl);
    const d_body = bs.sdFlatCapsule(p, pitch_a, pitch_b, Vec3.init(1, 0, 0), 0.0178 * k, 0.0142 * k, heel_w * 0.94, heel_w * 0.80);
    const d_subtalar_dome = bs.sdEllipsoid(p, Vec3.init(0.008 * fl, yan * 0.58, -0.018 * fl), Vec3.init(heel_w * 0.88, 0.0118 * k, fl * 0.058));
    const d_beak = bs.sdEllipsoid(p, Vec3.init(0.044 * fl, yan * 0.47, 0.116 * fl), Vec3.init(heel_w * 0.80, 0.0130 * k, fl * 0.034));
    d_calc = bs.smin(d_calc, bs.smin(d_body, bs.smin(d_subtalar_dome, d_beak, 0.0046 * k), 0.0052 * k), 0.0060 * k);

    // 3) Organic Medial Sustentaculum Tali shelf cradling Talar Neck/Middle Facet + Lateral Peroneal Trochlea!
    const d_sust_bridge = bs.sdFlatCapsule(
        p,
        Vec3.init(-0.020 * fl, yan * 0.53, 0.014 * fl),
        Vec3.init(-0.068 * fl, yan * 0.57, 0.020 * fl),
        Vec3.init(0, 1, 0),
        fl * 0.046,
        fl * 0.036,
        0.0082 * k,
        0.0062 * k,
    );
    const d_sust_lip = bs.sdEllipsoid(p, Vec3.init(-0.064 * fl, yan * 0.57, 0.018 * fl), Vec3.init(0.0115 * k, 0.0064 * k, fl * 0.046));
    const d_sust = bs.smin(d_sust_bridge, d_sust_lip, 0.0038 * k);
    const d_per_tub = bs.sdEllipsoid(p, Vec3.init(heel_w * 0.92, yan * 0.36, 0.028 * fl), Vec3.init(0.0042 * k, 0.0046 * k, fl * 0.028));
    d_calc = bs.smin(d_calc, @min(d_sust, d_per_tub), 0.0040 * k);

    // 4) Anatomical Surface Carves:
    //    - Crisp superior pre-Achilles concave saddle (Kager's triangle floor ahead of posterior tuberosity!)
    d_calc = bs.sdSub(d_calc, bs.sdEllipsoid(p, Vec3.init(0.002 * fl, yan * 0.78, -0.120 * fl), Vec3.init(heel_w * 1.20, yan * 0.20, fl * 0.058)), 0.0046 * k);
    //    - High plantar calcaneal arch hollow rising smoothly ahead of the weight-bearing heel tuberosity!
    d_calc = bs.sdSub(d_calc, bs.sdEllipsoid(p, Vec3.init(-0.006 * fl, 0.0040 * k, 0.032 * fl), Vec3.init(0.038 * k, 0.0185 * k, fl * 0.148)), 0.0056 * k);
    //    - Deep Medial Tarsal Tunnel & FHL Tendon Groove directly beneath Sustentaculum Tali!
    d_calc = bs.sdSub(d_calc, bs.sdCapsule(
        p,
        Vec3.init(-0.052 * fl, yan * 0.41, -0.062 * fl),
        Vec3.init(-0.066 * fl, yan * 0.39, 0.068 * fl),
        0.0074 * k,
    ), 0.0034 * k);
    d_calc = bs.sdSub(d_calc, bs.sdEllipsoid(p, Vec3.init(-heel_w - 0.010 * k, yan * 0.34, -0.042 * fl), Vec3.init(0.0165 * k, 0.0132 * k, fl * 0.116)), 0.0042 * k);
    //    - Crisp Dorsolateral Sinus Tarsi depression under talar neck
    d_calc = bs.sdSub(d_calc, bs.sdEllipsoid(p, Vec3.init(0.036 * fl, yan * 0.65, 0.068 * fl), Vec3.init(0.0120 * k, 0.0076 * k, fl * 0.052)), 0.0028 * k);

    // Clean saddle-flat anterior Calcaneocuboid facet & sole clearance >= 0.0058m
    d_calc = bs.sdSub(d_calc, -bs.sdPlane(p, Vec3.init(0.052 * fl, yan * 0.44, 0.140 * fl), Vec3.init(0.14, 0.0, 0.99)), 0.0032 * k);
    d_calc = bs.sdSub(d_calc, -bs.sdPlane(p, Vec3.init(0, 0.0058 * k, 0), Vec3.init(0, -1, 0)), 0.0032 * k);

    return d_calc;
}

// --- 5C. FIVE ORGANIC FACETED MIDFOOT TARSALS (Smooth Continuous Instep Dome + High Clear Medial Arch!) ---
const MidTarsalKind = enum {
    navicular,
    cuboid,
    cuneiform_med,
    cuneiform_int,
    cuneiform_lat,
};

const MidTarsalCtx = struct {
    fs: FootScale,
    kind: MidTarsalKind,
};

fn midTarsalSdf(ctx: MidTarsalCtx, p: Vec3) f32 {
    const k = ctx.fs.k;
    const fl = ctx.fs.fl;
    const yan = ctx.fs.y_an;
    // Unified smooth dorsal instep dome plane tangent across Navicular -> Cuneiforms -> Cuboid!
    return switch (ctx.kind) {
        .navicular => blk: {
            // Organic transverse boat-shaped keystone (`z = 0.162..0.232*fl`) high at the medial longitudinal arch apex!
            const c = Vec3.init(-0.048 * fl, yan * 0.62, 0.197 * fl);
            var d = bs.sdEllipsoid(p, c, Vec3.init(0.0260 * k, 0.0155 * k, fl * 0.038));
            // Smooth medial body extension + rounded palpable inferomedial Navicular Tuberosity!
            const d_med = bs.sdEllipsoid(p, Vec3.init(-0.084 * fl, yan * 0.57, 0.196 * fl), Vec3.init(0.0135 * k, 0.0120 * k, fl * 0.032));
            const tub = Vec3.init(-0.102 * fl, yan * 0.53, 0.194 * fl);
            d = bs.smin(bs.smin(d, d_med, 0.0046 * k), bs.sdEllipsoid(p, tub, Vec3.init(0.0068 * k, 0.0076 * k, fl * 0.025)), 0.0044 * k);
            // Deep concave posterior glenoid cup tightly hugging Talar Head
            const cup = Vec3.init(-0.056 * fl, yan * 0.61, 0.128 * fl);
            d = bs.sdSub(d, bs.sdSphere(p, cup, fl * 0.051), 0.0026 * k);
            // Gently-beveled anterior articular facet + smooth convex dorsal instep slope + HIGH arched underside!
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.048 * fl, yan * 0.62, 0.232 * fl), Vec3.init(0.04, 0.0, 1.0)), 0.0030 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.048 * fl, yan * 0.78, 0.197 * fl), Vec3.init(-0.12, 0.94, 0.30)), 0.0042 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.048 * fl, yan * 0.45, 0.197 * fl), Vec3.init(0.0, -1.0, 0.0)), 0.0042 * k);
            break :blk d;
        },
        .cuboid => blk: {
            // Organic pillow-faceted lateral midfoot keystone (`z = 0.144..0.242*fl`, low lateral longitudinal arch!)
            const c_med = Vec3.init(0.060 * fl, yan * 0.42, 0.192 * fl);
            const c_lat = Vec3.init(0.098 * fl, yan * 0.34, 0.196 * fl);
            var d = bs.sdFlatCapsule(p, c_med, c_lat, Vec3.init(0, 1, 0), fl * 0.049, fl * 0.036, 0.0114 * k, 0.0086 * k);
            d = bs.smin(d, bs.sdEllipsoid(p, Vec3.init(0.076 * fl, yan * 0.41, 0.193 * fl), Vec3.init(0.0175 * k, 0.0115 * k, fl * 0.048)), 0.0048 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.078 * fl, yan * 0.55, 0.193 * fl), Vec3.init(0.36, 0.90, 0.22)), 0.0044 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.074 * fl, yan * 0.40, 0.144 * fl), Vec3.init(-0.14, 0.0, -0.99)), 0.0030 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.084 * fl, yan * 0.37, 0.242 * fl), Vec3.init(0.28, 0.0, 0.96)), 0.0030 * k);
            // Plantar peroneal groove for Fibularis Longus tendon
            d = bs.sdSub(d, bs.sdEllipsoid(p, Vec3.init(0.086 * fl, 0.0105 * k, 0.198 * fl), Vec3.init(0.016 * k, 0.0056 * k, fl * 0.028)), 0.0024 * k);
            break :blk d;
        },
        .cuneiform_med => blk: {
            // Organic robust Medial Cuneiform (`z = 0.235..0.318*fl`, cf. Anatomy Standard ref!):
            // Smoothly matches Navicular dorsal slope & vaults high above floor (`y >= yan * 0.39`) for crisp medial arch!
            const d_top = bs.sdEllipsoid(p, Vec3.init(-0.084 * fl, yan * 0.64, 0.276 * fl), Vec3.init(0.0114 * k, 0.0116 * k, fl * 0.044));
            const d_bot = bs.sdEllipsoid(p, Vec3.init(-0.088 * fl, yan * 0.50, 0.276 * fl), Vec3.init(0.0122 * k, 0.0108 * k, fl * 0.046));
            var d = bs.smin(d_top, d_bot, 0.0048 * k);
            // Smooth continuous instep dorsal slope + softly beveled intertarsal joint planes!
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.086 * fl, yan * 0.74, 0.276 * fl), Vec3.init(-0.18, 0.92, 0.34)), 0.0044 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.088 * fl, yan * 0.57, 0.318 * fl), Vec3.init(-0.06, 0.0, 1.0)), 0.0028 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.086 * fl, yan * 0.57, 0.235 * fl), Vec3.init(0.0, 0.0, -1.0)), 0.0028 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.060 * fl, yan * 0.57, 0.276 * fl), Vec3.init(1.0, 0.0, 0.0)), 0.0028 * k);
            // Cleanly vaulted plantar underside leaving wide open medial arch daylight underneath!
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.086 * fl, yan * 0.39, 0.276 * fl), Vec3.init(0.0, -0.97, -0.22)), 0.0042 * k);
            break :blk d;
        },
        .cuneiform_int => blk: {
            // Compact organic wedge (`z = 0.235..0.286*fl`, forms Lisfranc mortise locking MT2 base!)
            const d_top = bs.sdEllipsoid(p, Vec3.init(-0.038 * fl, yan * 0.63, 0.260 * fl), Vec3.init(0.0112 * k, 0.0102 * k, fl * 0.029));
            const d_bot = bs.sdEllipsoid(p, Vec3.init(-0.038 * fl, yan * 0.53, 0.260 * fl), Vec3.init(0.0080 * k, 0.0084 * k, fl * 0.026));
            var d = bs.smin(d_top, d_bot, 0.0042 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.038 * fl, yan * 0.72, 0.260 * fl), Vec3.init(0.08, 0.94, 0.32)), 0.0040 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.038 * fl, yan * 0.58, 0.286 * fl), Vec3.init(0.0, 0.0, 1.0)), 0.0026 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.038 * fl, yan * 0.58, 0.235 * fl), Vec3.init(0.0, 0.0, -1.0)), 0.0026 * k);
            break :blk d;
        },
        .cuneiform_lat => blk: {
            // Organic lateral arch wedge (`z = 0.235..0.304*fl`, bridges Intermediate Cuneiform seamlessly into Cuboid!)
            const d_top = bs.sdEllipsoid(p, Vec3.init(0.016 * fl, yan * 0.56, 0.269 * fl), Vec3.init(0.0118 * k, 0.0102 * k, fl * 0.036));
            const d_bot = bs.sdEllipsoid(p, Vec3.init(0.015 * fl, yan * 0.45, 0.269 * fl), Vec3.init(0.0086 * k, 0.0086 * k, fl * 0.032));
            var d = bs.smin(d_top, d_bot, 0.0042 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.016 * fl, yan * 0.65, 0.269 * fl), Vec3.init(0.24, 0.92, 0.30)), 0.0040 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.016 * fl, yan * 0.50, 0.304 * fl), Vec3.init(0.0, 0.0, 1.0)), 0.0026 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.016 * fl, yan * 0.50, 0.235 * fl), Vec3.init(0.0, 0.0, -1.0)), 0.0026 * k);
            break :blk d;
        },
    };
}

// --- 5D. METATARSALS, HALLUX SESAMOIDS & TOE PHALANGES (Synced 1:1 with 5-Toe Manifold Skin!) ---
const RayBoneCtx = struct {
    r_base_u: f32,
    r_base_v: f32,
    r_mid_u: f32,
    r_mid_v: f32,
    r_head_u: f32,
    r_head_v: f32,
    is_distal_tuft: bool = false,
    is_mt5_styloid: bool = false,
    is_mt1_robust: bool = false,
    side: f32 = 1.0,
};

fn rayBoneProfile(ctx: RayBoneCtx, t: f32, th: f32) [2]f32 {
    const ct = @cos(th);
    const st = @sin(th);

    // Crisp hourglass diaphysis with sculpted flared condylar base & trochlear articular head!
    const base_w = @exp(-std.math.pow(f32, t / 0.21, 2.0));
    const head_w = @exp(-std.math.pow(f32, (1.0 - t) / 0.21, 2.0));
    const mid_w = std.math.clamp(1.0 - base_w - head_w, 0.0, 1.0);
    const w_sum = @max(base_w + mid_w + head_w, 1e-4);

    var ru = (ctx.r_base_u * base_w + ctx.r_mid_u * mid_w + ctx.r_head_u * head_w) / w_sum;
    var rv = (ctx.r_base_v * base_w + ctx.r_mid_v * mid_w + ctx.r_head_v * head_w) / w_sum;

    // Slightly flatter plantar shaft aspect & sturdy prismatic dorsal crest on 1st Metatarsal
    if (st < 0.0) {
        rv *= if (ctx.is_mt1_robust) 0.90 else 0.85;
    } else if (ctx.is_mt1_robust) {
        rv *= 1.0 + 0.12 * mid_w * st;
    }

    // Clear bicondylar knuckle flare at distal metatarsal & phalangeal heads!
    if (!ctx.is_distal_tuft and head_w > 0.24) {
        const bicond = 1.0 + 0.14 * head_w * (ct * ct - 0.35);
        ru *= bicond;
        // Slight plantar condylar projection on articular head
        if (st < 0.0) rv *= (1.0 + 0.12 * head_w);
    }

    // Broad horseshoe-shaped distal ungual tuberosity (tuft) on terminal toe phalanges (never sharp needles!)
    if (ctx.is_distal_tuft) {
        const tuft = bs.smoothstep(0.46, 0.92, t);
        ru *= (1.0 + 0.34 * tuft);
        rv *= (1.0 - 0.18 * tuft);
    }

    // Crisp, tapered posterolateral Styloid Tuberosity on 5th Metatarsal base (sleek spur, never a bloated ball!)
    if (ctx.is_mt5_styloid and t < 0.30) {
        const lat_dir = ct * ctx.side;
        if (lat_dir > 0.15) {
            const focused = (lat_dir - 0.15) / 0.85;
            const sty = @exp(-std.math.pow(f32, (t - 0.04) / 0.12, 2.0)) * focused * focused;
            ru += ctx.r_base_u * 0.54 * sty;
        }
    }

    return .{ ct * ru, st * rv };
}

fn addRayTube(
    mesh: *QuadMesh,
    frame: LocalFrame,
    p_start: Vec3,
    p_end: Vec3,
    arch_h: f32,
    lat_base_hook: f32,
    n_pts: usize,
    radial_segs: usize,
    ctx: RayBoneCtx,
) !void {
    var buf: [16]Vec3 = undefined;
    const n = @min(n_pts, buf.len);
    for (0..n) |idx| {
        const t = @as(f32, @floatFromInt(idx)) / @as(f32, @floatFromInt(n - 1));
        var lp = lerpV(p_start, p_end, t);
        lp.y += arch_h * @sin(t * std.math.pi);
        if (lat_base_hook > 0.0) {
            lp.x += lat_base_hook * @exp(-std.math.pow(f32, t / 0.18, 2.0));
        }
        buf[idx] = frame.toWorld(lp);
    }
    try bs.addSculptedTube(mesh, buf[0..n], Vec3.init(0, 1, 0), radial_segs, ctx, rayBoneProfile, .bone);
}

fn buildFoot26(mesh: *QuadMesh, atlas: *const LandmarkAtlas, b_ft: Bone, side: f32, k_in: f32, rob: f32, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const an = atlas.bind_joints[@intFromEnum(b_ft)];
    // 100% unified scale with `body.zig` 5-toe foot envelope across Genshin, Real Female & Real Male!
    const fl = sp.foot_len;
    const yan = sp.y_ankle;
    const k = k_in * std.math.clamp(fl / (0.239 * k_in), 0.78, 1.12);

    const foot_origin = Vec3.init(an.x, 0.0, an.z);
    const f_frame = LocalFrame.make(atlas, b_ft, foot_origin, Vec3.init(0, 1, 0), Vec3.init(0, 0, 1), side);
    const flip = (side < 0.0);
    const fs: FootScale = .{ .k = k, .fl = fl, .y_an = yan, .arx = sp.ankle_rx, .rob = rob };
    const heel_w = @min(sp.ankle_rx * 0.64, fl * 0.076);

    // 1. TALUS (1 bone — high-res trochlear wedge & stout neck)
    try bs.extractSdfMesh(
        mesh.gpa,
        mesh,
        Vec3.init(-0.16 * fl, yan * 0.24, -0.14 * fl),
        Vec3.init(0.15 * fl, yan + 0.025 * k, 0.22 * fl),
        26,
        22,
        28,
        fs,
        talusSdf,
        f_frame,
        LocalFrame.toWorld,
        2,
        flip,
        .bone,
    );

    // 2. CALCANEUS (1 bone — substantial heel tuberosity + prominent Sustentaculum Tali!)
    try bs.extractSdfMesh(
        mesh.gpa,
        mesh,
        Vec3.init(-0.18 * fl, 0.002 * k, -0.30 * fl),
        Vec3.init(0.18 * fl, yan * 0.90, 0.18 * fl),
        26,
        24,
        34,
        fs,
        calcaneusSdf,
        f_frame,
        LocalFrame.toWorld,
        2,
        flip,
        .bone,
    );

    // 3–7. FIVE FACETED ROMAN-ARCH MIDFOOT TARSALS (crisp high-res keystone blocks!)
    const MidSpec = struct { kind: MidTarsalKind, bmin: Vec3, bmax: Vec3, nx: usize, ny: usize, nz: usize };
    const mids = [5]MidSpec{
        .{
            .kind = .navicular,
            .bmin = Vec3.init(-0.21 * fl, yan * 0.26, 0.12 * fl),
            .bmax = Vec3.init(0.08 * fl, yan * 0.92, 0.27 * fl),
            .nx = 18,
            .ny = 16,
            .nz = 16,
        },
        .{
            .kind = .cuboid,
            .bmin = Vec3.init(0.00 * fl, 0.004 * k, 0.11 * fl),
            .bmax = Vec3.init(0.22 * fl, yan * 0.74, 0.28 * fl),
            .nx = 18,
            .ny = 16,
            .nz = 18,
        },
        .{
            .kind = .cuneiform_med,
            .bmin = Vec3.init(-0.21 * fl, yan * 0.24, 0.20 * fl),
            .bmax = Vec3.init(-0.03 * fl, yan * 0.92, 0.35 * fl),
            .nx = 16,
            .ny = 16,
            .nz = 16,
        },
        .{
            .kind = .cuneiform_int,
            .bmin = Vec3.init(-0.10 * fl, yan * 0.30, 0.20 * fl),
            .bmax = Vec3.init(0.03 * fl, yan * 0.90, 0.32 * fl),
            .nx = 14,
            .ny = 14,
            .nz = 14,
        },
        .{
            .kind = .cuneiform_lat,
            .bmin = Vec3.init(-0.04 * fl, yan * 0.24, 0.20 * fl),
            .bmax = Vec3.init(0.10 * fl, yan * 0.84, 0.34 * fl),
            .nx = 14,
            .ny = 14,
            .nz = 14,
        },
    };
    for (mids) |ms_item| {
        const mctx: MidTarsalCtx = .{ .fs = fs, .kind = ms_item.kind };
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            ms_item.bmin,
            ms_item.bmax,
            ms_item.nx,
            ms_item.ny,
            ms_item.nz,
            mctx,
            midTarsalSdf,
            f_frame,
            LocalFrame.toWorld,
            2,
            flip,
            .bone,
        );
    }

    // 8–12. FIVE ARCHED METATARSALS (Massive MT1 + Prominent MT5 Styloid + High Medial Arch Pitch!)
    const MtDef = struct {
        bx: f32,
        by: f32,
        bz: f32,
        hx: f32,
        hy: f32,
        hz: f32,
        arch: f32,
        hook: f32,
        r_base: f32,
        r_mid: f32,
        r_head: f32,
    };
    const mts = [5]MtDef{
        // MT1 (Hallux): sturdy sculpted medial arch beam (~1.8x MT2 diameter, cinched hourglass waist, bicondylar head!)
        .{ .bx = -0.090 * fl, .by = yan * 0.56, .bz = 0.322 * fl, .hx = -0.098 * fl, .hy = 0.0182 * k, .hz = 0.516 * fl, .arch = 0.0064 * k, .hook = 0.0, .r_base = 0.0098 * k, .r_mid = 0.0066 * k, .r_head = 0.0098 * k },
        // MT2: longest ray, locked proximally inside the recessed Lisfranc cuneiform mortise!
        .{ .bx = -0.038 * fl, .by = yan * 0.58, .bz = 0.290 * fl, .hx = -0.036 * fl, .hy = 0.0154 * k, .hz = 0.536 * fl, .arch = 0.0066 * k, .hook = 0.0, .r_base = 0.0064 * k, .r_mid = 0.0038 * k, .r_head = 0.0064 * k },
        // MT3
        .{ .bx = 0.016 * fl, .by = yan * 0.50, .bz = 0.306 * fl, .hx = 0.020 * fl, .hy = 0.0146 * k, .hz = 0.508 * fl, .arch = 0.0054 * k, .hook = 0.0, .r_base = 0.0060 * k, .r_mid = 0.0036 * k, .r_head = 0.0060 * k },
        // MT4
        .{ .bx = 0.062 * fl, .by = yan * 0.40, .bz = 0.258 * fl, .hx = 0.072 * fl, .hy = 0.0138 * k, .hz = 0.468 * fl, .arch = 0.0042 * k, .hook = 0.0, .r_base = 0.0054 * k, .r_mid = 0.0033 * k, .r_head = 0.0055 * k },
        // MT5: sleek tapered posterolateral Styloid Tuberosity flaring cleanly lateral to cuboid!
        .{ .bx = 0.104 * fl, .by = yan * 0.34, .bz = 0.236 * fl, .hx = 0.118 * fl, .hy = 0.0130 * k, .hz = 0.422 * fl, .arch = 0.0030 * k, .hook = 0.0068 * fl, .r_base = 0.0046 * k, .r_mid = 0.0032 * k, .r_head = 0.0049 * k },
    };

    const rs = rob;
    for (mts, 0..) |m, mi| {
        const ctx: RayBoneCtx = .{
            .r_base_u = m.r_base * rs,
            .r_base_v = m.r_base * rs * (if (mi == 0) @as(f32, 1.15) else if (mi == 4) @as(f32, 1.04) else @as(f32, 1.12)),
            .r_mid_u = m.r_mid * rs,
            .r_mid_v = m.r_mid * rs * (if (mi == 0) @as(f32, 1.08) else @as(f32, 1.08)),
            .r_head_u = m.r_head * rs,
            .r_head_v = m.r_head * rs * 1.04,
            .is_mt5_styloid = (mi == 4),
            .is_mt1_robust = (mi == 0),
            .side = side,
        };
        try addRayTube(
            mesh,
            f_frame,
            Vec3.init(m.bx, m.by, m.bz),
            Vec3.init(m.hx, m.hy, m.hz),
            m.arch,
            m.hook,
            12,
            10,
            ctx,
        );
    }

    // Paired Plantar Hallux Sesamoids nestled crisply beneath 1st Metatarsal Head (`y_bottom >= 0.0058*k`)!
    for ([2]f32{ -0.020 * fl, 0.020 * fl }) |sx_off| {
        const ses_a = Vec3.init(-0.098 * fl + sx_off, 0.0086 * k, 0.494 * fl);
        const ses_b = Vec3.init(-0.098 * fl + sx_off, 0.0086 * k, 0.520 * fl);
        try addRayTube(mesh, f_frame, ses_a, ses_b, 0.0, 0.0, 4, 8, .{
            .r_base_u = 0.0035 * k * rs,
            .r_base_v = 0.0025 * k * rs,
            .r_mid_u = 0.0042 * k * rs,
            .r_mid_v = 0.0028 * k * rs,
            .r_head_u = 0.0035 * k * rs,
            .r_head_v = 0.0025 * k * rs,
        });
    }

    // 13–26. FOURTEEN ARTICULATED TOE PHALANGES (Crisp Hourglass Shafts + Flared Joint Heads + Rounded Ungual Tufts!)
    var toe_dist_anchors: [5]Vec3 = undefined;
    // Hallux (Digit 1: Robust Proximal + Broad-Tufted Distal Phalanx)
    {
        const gap = 0.0058 * fl;
        const p1_a = Vec3.init(-0.100 * fl, 0.0166 * k, 0.528 * fl);
        const p1_b = Vec3.init(-0.098 * fl, 0.0140 * k, 0.624 * fl);
        try addRayTube(mesh, f_frame, p1_a, p1_b, 0.0016 * k, 0.0, 8, 10, .{
            .r_base_u = 0.0084 * k * rs,
            .r_base_v = 0.0074 * k * rs,
            .r_mid_u = 0.0056 * k * rs,
            .r_mid_v = 0.0050 * k * rs,
            .r_head_u = 0.0076 * k * rs,
            .r_head_v = 0.0064 * k * rs,
        });

        const d1_a = Vec3.init(-0.098 * fl, 0.0128 * k, 0.624 * fl + gap);
        const d1_b = Vec3.init(-0.096 * fl, 0.0108 * k, 0.712 * fl);
        try addRayTube(mesh, f_frame, d1_a, d1_b, 0.0005 * k, 0.0, 7, 10, .{
            .r_base_u = 0.0074 * k * rs,
            .r_base_v = 0.0060 * k * rs,
            .r_mid_u = 0.0052 * k * rs,
            .r_mid_v = 0.0044 * k * rs,
            .r_head_u = 0.0066 * k * rs,
            .r_head_v = 0.0045 * k * rs,
            .is_distal_tuft = true,
        });
        toe_dist_anchors[0] = f_frame.toWorld(Vec3.init(-0.097 * fl, 0.0170 * k, 0.642 * fl));
    }

    // Digits 2, 3, 4, 5 (3 snugly articulated phalanges each = 12 bones, natural gentle plantar toe arch!)
    const ToeDef = struct {
        x0: f32,
        x1: f32,
        z_start: f32,
        len_p: f32,
        len_m: f32,
        len_d: f32,
        r_scale: f32,
    };
    const toes = [4]ToeDef{
        .{ .x0 = -0.036 * fl, .x1 = -0.035 * fl, .z_start = 0.546 * fl, .len_p = 0.076 * fl, .len_m = 0.043 * fl, .len_d = 0.035 * fl, .r_scale = 1.02 },
        .{ .x0 = 0.020 * fl, .x1 = 0.018 * fl, .z_start = 0.518 * fl, .len_p = 0.072 * fl, .len_m = 0.040 * fl, .len_d = 0.033 * fl, .r_scale = 0.96 },
        .{ .x0 = 0.074 * fl, .x1 = 0.068 * fl, .z_start = 0.478 * fl, .len_p = 0.064 * fl, .len_m = 0.036 * fl, .len_d = 0.031 * fl, .r_scale = 0.90 },
        .{ .x0 = 0.122 * fl, .x1 = 0.111 * fl, .z_start = 0.432 * fl, .len_p = 0.052 * fl, .len_m = 0.030 * fl, .len_d = 0.028 * fl, .r_scale = 0.84 },
    };

    const ip_gap = 0.0052 * fl;
    for (toes, 0..) |td, ti| {
        const s = td.r_scale * k * rs;
        const z_p0 = td.z_start;
        const z_p1 = z_p0 + td.len_p;
        const z_m0 = z_p1 + ip_gap;
        const z_m1 = z_m0 + td.len_m;
        const z_d0 = z_m1 + ip_gap;
        const z_d1 = z_d0 + td.len_d;

        const x_p1 = lerpF(td.x0, td.x1, 0.48);
        const x_m1 = lerpF(td.x0, td.x1, 0.80);

        // Proximal phalanx (gentle physiological dorsal rise into PIP joint!)
        try addRayTube(
            mesh,
            f_frame,
            Vec3.init(td.x0, 0.0144 * k, z_p0),
            Vec3.init(x_p1, 0.0148 * k, z_p1),
            0.0016 * k,
            0.0,
            7,
            10,
            .{
                .r_base_u = 0.0052 * s,
                .r_base_v = 0.0048 * s,
                .r_mid_u = 0.0033 * s,
                .r_mid_v = 0.0031 * s,
                .r_head_u = 0.0046 * s,
                .r_head_v = 0.0042 * s,
            },
        );
        // Middle phalanx (gentle downward plantar flexion toward DIP!)
        try addRayTube(
            mesh,
            f_frame,
            Vec3.init(x_p1, 0.0144 * k, z_m0),
            Vec3.init(x_m1, 0.0120 * k, z_m1),
            0.0007 * k,
            0.0,
            6,
            10,
            .{
                .r_base_u = 0.0044 * s,
                .r_base_v = 0.0040 * s,
                .r_mid_u = 0.0032 * s,
                .r_mid_v = 0.0030 * s,
                .r_head_u = 0.0042 * s,
                .r_head_v = 0.0038 * s,
            },
        );
        // Distal phalanx resting solidly inside toe pad with rounded ungual tuft (`y >= 0.0065m`)
        try addRayTube(
            mesh,
            f_frame,
            Vec3.init(x_m1, 0.0114 * k, z_d0),
            Vec3.init(td.x1, 0.0096 * k, z_d1),
            0.0003 * k,
            0.0,
            6,
            10,
            .{
                .r_base_u = 0.0040 * s,
                .r_base_v = 0.0036 * s,
                .r_mid_u = 0.0031 * s,
                .r_mid_v = 0.0028 * s,
                .r_head_u = 0.0038 * s,
                .r_head_v = 0.0030 * s,
                .is_distal_tuft = true,
            },
        );
        toe_dist_anchors[ti + 1] = f_frame.toWorld(Vec3.init(x_m1, 0.0144 * k, z_d0 + 0.006 * fl));
    }

    if (anchors) |anc| {
        const si = ba.sideIdx(side);
        anc.calcaneal_tub[si] = f_frame.toWorld(Vec3.init(0.002 * fl, yan * 0.50, -0.228 * fl));
        anc.calcaneal_med_proc[si] = f_frame.toWorld(Vec3.init(-heel_w * 0.56, 0.0152 * k, -0.160 * fl));
        anc.calcaneal_lat_proc[si] = f_frame.toWorld(Vec3.init(heel_w * 0.60, 0.0156 * k, -0.156 * fl));
        anc.sustentaculum_inf[si] = f_frame.toWorld(Vec3.init(-0.062 * fl, yan * 0.42, 0.016 * fl));
        anc.sinus_tarsi[si] = f_frame.toWorld(Vec3.init(0.044 * fl, yan * 0.58, 0.074 * fl));
        anc.navicular_arch[si] = f_frame.toWorld(Vec3.init(-0.100 * fl, yan * 0.52, 0.194 * fl));
        anc.cuneiform1_med[si] = f_frame.toWorld(Vec3.init(-0.098 * fl, yan * 0.48, 0.278 * fl));
        anc.mt1_base_plantar[si] = f_frame.toWorld(Vec3.init(-0.088 * fl, yan * 0.39, 0.326 * fl));
        anc.metatarsal5_base[si] = f_frame.toWorld(Vec3.init(0.114 * fl, yan * 0.34, 0.236 * fl));
        anc.dorsal_foot_mid[si] = f_frame.toWorld(Vec3.init(0.004 * fl, yan * 0.58, 0.348 * fl));
        anc.ankle_ant[si] = f_frame.toWorld(Vec3.init(-0.004 * fl, yan * 0.88, 0.066 * fl));
        for (mts, 0..) |m, mi| {
            anc.mt_base_dorsal[si][mi] = f_frame.toWorld(Vec3.init(m.bx, m.by + m.r_base * 0.95, m.bz + 0.012 * fl));
            anc.mt_head_dorsal[si][mi] = f_frame.toWorld(Vec3.init(m.hx, m.hy + m.r_head * 0.95, m.hz - 0.006 * fl));
            anc.mt_head_plantar[si][mi] = f_frame.toWorld(Vec3.init(m.hx, @max(m.hy - m.r_head * 0.95, 0.0075 * k), m.hz - 0.008 * fl));
            anc.toe_distal_dorsal[si][mi] = toe_dist_anchors[mi];
        }
        anc.toe_prox_med_hallux[si] = f_frame.toWorld(Vec3.init(-0.114 * fl, 0.0165 * k, 0.542 * fl));
        anc.toe_prox_lat_minimi[si] = f_frame.toWorld(Vec3.init(0.130 * fl, 0.0135 * k, 0.440 * fl));
        anc.hallux_distal_plantar[si] = f_frame.toWorld(Vec3.init(-0.097 * fl, 0.0088 * k, 0.648 * fl));
    }
}

// =============================================================================
// 6. SKIN-WRAP COLLISION PROXIES (Clean Invisible Envelopes for L5 Skin Wrap!)
// =============================================================================

fn emitLegProxies(scene: *AnatomyScene, atlas: *const LandmarkAtlas, side: f32, k: f32, kw: f32) !void {
    const sp = atlas.sp;
    const j = atlas.bind_joints;
    const b_th: Bone = if (side > 0) .thigh_l else .thigh_r;
    const b_sh: Bone = if (side > 0) .shin_l else .thigh_r;
    _ = b_sh;
    const b_shin: Bone = if (side > 0) .shin_l else .shin_r;
    const b_ft: Bone = if (side > 0) .foot_l else .foot_r;

    const hip_b = j[@intFromEnum(b_th)];
    const kn_b = j[@intFromEnum(b_shin)];
    const an_b = j[@intFromEnum(b_ft)];
    const troch_b = atlas.lmBind(.greater_troch, side);
    const pat_b = atlas.lmBind(.patella, side);
    const tub_b = atlas.lmBind(.tibial_tub, side);
    // 100% unified foot length across L1 bones and L5 5-toe skin!
    const fl = sp.foot_len;

    // 1) Femoral head + neck
    const neck_pts = [_]Vec3{ atlas.pt(b_th, hip_b), atlas.pt(b_th, troch_b) };
    const neck_r = [_]f32{ 0.020 * k, 0.019 * k };
    try bs.addBoneProxy(scene, "b_femur_neck", &neck_pts, &neck_r, &neck_r, Vec3.init(0, 0, 1));

    // 2) Femoral shaft + distal condyles (synced with physiological anterior bow!)
    const mid_f_b = lerpV(troch_b.add(Vec3.init(-side * 0.012 * k, -0.036 * k, -0.005 * k)), kn_b.add(Vec3.init(0, 0.015 * k, 0)), 0.5).add(Vec3.init(0, 0, 0.014 * k));
    const fsh_pts = [_]Vec3{
        atlas.pt(b_th, troch_b.add(Vec3.init(-side * 0.003 * k, -0.002 * k, -0.005 * k))),
        atlas.pt(b_th, mid_f_b),
        atlas.pt(b_th, kn_b.add(Vec3.init(0, 0.014 * k, -0.004 * k))),
    };
    const fsh_ru = [_]f32{ 0.020 * k, 0.014 * k, kw * 0.95 };
    const fsh_rv = [_]f32{ 0.018 * k, 0.014 * k, 0.026 * k };
    try bs.addBoneProxy(scene, "b_femur_shaft", &fsh_pts, &fsh_ru, &fsh_rv, Vec3.init(0, 0, 1));

    // 3) Patella
    const pat_pts = [_]Vec3{
        atlas.pt(b_shin, pat_b.add(Vec3.init(0, 0.020 * k, 0))),
        atlas.pt(b_shin, pat_b.add(Vec3.init(0, -0.008 * k, 0))),
    };
    const pat_ru = [_]f32{ sp.knee_r * 0.42, sp.knee_r * 0.30 };
    const pat_rv = [_]f32{ sp.knee_r * 0.19, sp.knee_r * 0.16 };
    try bs.addBoneProxy(scene, "b_patella", &pat_pts, &pat_ru, &pat_rv, Vec3.init(0, 0, 1));

    // 4) Tibia
    const tib_pts = [_]Vec3{
        atlas.pt(b_shin, kn_b.add(Vec3.init(0, -0.020 * k, -0.004 * k))),
        atlas.pt(b_shin, tub_b.add(Vec3.init(0, 0, -0.006 * k))),
        atlas.pt(b_shin, lerpV(kn_b, an_b, 0.58)),
        atlas.pt(b_shin, an_b.add(Vec3.init(-side * sp.ankle_rx * 0.15, 0.012 * k, 0))),
    };
    const tib_ru = [_]f32{ kw * 0.96, 0.018 * k, 0.013 * k, sp.ankle_rx * 0.76 };
    const tib_rv = [_]f32{ 0.026 * k, 0.022 * k, 0.016 * k, sp.ankle_rz * 0.54 };
    try bs.addBoneProxy(scene, "b_tibia", &tib_pts, &tib_ru, &tib_rv, Vec3.init(0, 0, 1));

    // 5) Fibula
    const fib_pts = [_]Vec3{
        atlas.pt(b_shin, kn_b.add(Vec3.init(side * kw * 0.94, -0.034 * k, -0.015 * k))),
        atlas.pt(b_shin, lerpV(kn_b, an_b, 0.50).add(Vec3.init(side * (kw * 0.86), 0, -0.011 * k))),
        atlas.pt(b_shin, an_b.add(Vec3.init(side * sp.ankle_rx * 0.80, -0.010 * k, -0.011 * k))),
    };
    const fib_r = [_]f32{ 0.011 * k, 0.006 * k, 0.010 * k };
    try bs.addBoneProxy(scene, "b_fibula", &fib_pts, &fib_r, &fib_r, Vec3.init(0, 0, 1));

    // 6) Talus + Calcaneus rearfoot
    const tc_pts = [_]Vec3{
        atlas.pt(b_ft, Vec3.init(an_b.x, 0.024 * k, an_b.z - 0.23 * fl)),
        atlas.pt(b_ft, Vec3.init(an_b.x, sp.y_ankle * 0.78, an_b.z)),
        atlas.pt(b_ft, Vec3.init(an_b.x, 0.030 * k, an_b.z + 0.22 * fl)),
    };
    const tc_ru = [_]f32{ sp.ankle_rx * 0.55, sp.ankle_rx * 0.65, fl * 0.14 };
    const tc_rv = [_]f32{ 0.018 * k, 0.026 * k, 0.018 * k };
    try bs.addBoneProxy(scene, "b_talus_calcaneus", &tc_pts, &tc_ru, &tc_rv, Vec3.init(0, 1, 0));

    // 7–9) Three foot rays (medial, central, lateral)
    const ray_xs = [3]f32{ -0.115 * fl, -0.010 * fl, 0.115 * fl };
    const ray_zs = [3]f32{ 0.725 * fl, 0.730 * fl, 0.585 * fl };
    const ray_ru = [3]f32{ 0.012 * k, 0.018 * k, 0.012 * k };
    for (0..3) |ri| {
        const rx = side * ray_xs[ri];
        const r_pts = [_]Vec3{
            atlas.pt(b_ft, Vec3.init(an_b.x + rx * 0.85, 0.028 * k, an_b.z + 0.25 * fl)),
            atlas.pt(b_ft, Vec3.init(an_b.x + rx, 0.016 * k, an_b.z + 0.55 * fl)),
            atlas.pt(b_ft, Vec3.init(an_b.x + rx, 0.010 * k, an_b.z + ray_zs[ri])),
        };
        const r_u = [_]f32{ ray_ru[ri], ray_ru[ri], ray_ru[ri] * 0.75 };
        const r_v = [_]f32{ 0.013 * k, 0.010 * k, 0.007 * k };
        try bs.addBoneProxy(scene, "b_foot_ray", &r_pts, &r_u, &r_v, Vec3.init(0, 1, 0));
    }
}

// =============================================================================
// MASTER ENTRYPOINT: BILATERAL LOWER LIMB + 26-BONE FOOT BUILDER
// =============================================================================

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const rob = (1.0 + 0.08 * sp.sex - 0.08 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const kw = sp.knee_r * 0.72 * std.math.clamp(sp.bone_params.joint_flare, 0.75, 1.40);
    const j = atlas.bind_joints;

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const b_th: Bone = if (side > 0) .thigh_l else .thigh_r;
        const b_sh: Bone = if (side > 0) .shin_l else .shin_r;
        const b_ft: Bone = if (side > 0) .foot_l else .foot_r;
        const flip = (side < 0.0);

        const hip_b = j[@intFromEnum(b_th)];
        const kn_b = j[@intFromEnum(b_sh)];
        const an_b = j[@intFromEnum(b_ft)];
        const troch_b = atlas.lmBind(.greater_troch, side);
        const tub_b = atlas.lmBind(.tibial_tub, side);
        const mmal_b = atlas.lmBind(.med_malleolus, side);

        // --- 1. FEMUR ---
        const v_leg_start = mesh.verts.items.len;
        {
            const dx_troch = (troch_b.x - hip_b.x) * side;
            // Physiological sexual dimorphism: female exhibits a slightly lower neck-shaft angle (~122°)
            // and stronger bicondylar valgus convergence (Q-angle) + authentic ~12° femoral neck anteversion!
            const troch_frac = lerpF(0.81, 0.73, sp.sex);
            const neck_drop = lerpF(0.041, 0.034, sp.sex) * k;
            const shaft_top_b = Vec3.init(
                hip_b.x + side * (dx_troch * troch_frac),
                hip_b.y - neck_drop,
                hip_b.z - 0.0095 * k,
            );
            const knee_mid_b = kn_b.add(Vec3.init(0, 0.015 * k, -0.002 * k));
            const femur_axis = shaft_top_b.sub(knee_mid_b);
            const femur_len = vecLen(femur_axis);
            const f_frame = LocalFrame.make(atlas, b_th, knee_mid_b, femur_axis, Vec3.init(0, 0, 1), side);

            // Exact concentric alignment with `pelvis.zig` acetabular socket center (`sock_c = acet_c + acet_dir * 0.0022*k`)
            // and uniform ~1.9mm hyaline cartilage clearance across male, female, and stylized presets!
            const acet_dir_b = Vec3.init(side * 0.766, -0.588, 0.258).norm();
            const head_center_b = hip_b.add(acet_dir_b.mul(0.0015 * k));
            const acet_r_inner = (0.0226 + 0.0018 * sp.sex) * k * (1.0 - 0.14 * sp.stylize_anime);
            const head_r = acet_r_inner * 0.915;

            // Align greater trochanter posteriorly with the ~12° anteverted proximal shaft axis (zero stiff lateral jut!)
            const troch_adj_b = troch_b.add(Vec3.init(-side * 0.0030 * k, -0.0020 * k, -0.0052 * k));

            const p_hip_l = f_frame.bindToLocal(hip_b);
            const p_head_l = f_frame.bindToLocal(head_center_b);
            const p_troch_l = f_frame.bindToLocal(troch_adj_b);
            const p_kn_l = f_frame.bindToLocal(kn_b);

            const f_ctx: FemurCtx = .{
                .k = k,
                .rob = rob,
                .sex = sp.sex,
                .st = sp.stylize_anime,
                .head_r = head_r,
                .kn_w = kw,
                .kn_r = sp.knee_r,
                .shaft_len = femur_len,
                .p_hip = p_hip_l,
                .p_head = p_head_l,
                .p_troch = p_troch_l,
                .p_kn = p_kn_l,
                .w_lat = f_frame.bindDirToLocal(Vec3.init(side, 0, 0)),
                .w_up = f_frame.bindDirToLocal(Vec3.init(0, 1, 0)),
                .w_ant = f_frame.bindDirToLocal(Vec3.init(0, 0, 1)),
            };

            const min_x = @min(p_head_l.x - head_r - 0.010 * k, -kw * 1.28);
            const max_x = @max(p_troch_l.x + 0.036 * k, kw * 1.28);
            const min_y = -0.042 * k;
            const max_y = @max(p_head_l.y + head_r, p_troch_l.y + 0.028 * k) + 0.010 * k;
            const min_z = -0.054 * k;
            const max_z = @max(sp.knee_r * 0.72, 0.044 * k);

            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                Vec3.init(min_x, min_y, min_z),
                Vec3.init(max_x, max_y, max_z),
                36,
                84,
                30,
                f_ctx,
                femurSdf,
                f_frame,
                LocalFrame.toWorld,
                2,
                flip,
                .bone,
            );

            // Export exact cortical Femur landmarks & Linea Aspera curve!
            if (anchors) |anc| {
                const si = ba.sideIdx(side);
                anc.fem_head[si] = f_frame.toWorld(p_hip_l);
                anc.greater_troch[si] = f_frame.toWorld(p_troch_l.add(Vec3.init(0.011 * k * rob, -0.008 * k, -0.002 * k)));
                anc.lesser_troch[si] = f_frame.toWorld(Vec3.init(-0.0148 * k * rob, femur_len - 0.036 * k, -0.0128 * k));
                anc.gluteal_tub[si] = f_frame.toWorld(Vec3.init(0.004 * k, femur_len - 0.072 * k, -0.012 * k));
                anc.fem_med_condyle[si] = f_frame.toWorld(p_kn_l.add(f_ctx.w_lat.mul(-kw * 0.54)).add(f_ctx.w_up.mul(0.022 * k)).add(f_ctx.w_ant.mul(-0.032 * k)));
                anc.fem_lat_condyle[si] = f_frame.toWorld(p_kn_l.add(f_ctx.w_lat.mul(kw * 0.55)).add(f_ctx.w_up.mul(0.022 * k)).add(f_ctx.w_ant.mul(-0.030 * k)));
                anc.fem_med_epi[si] = f_frame.toWorld(p_kn_l.add(f_ctx.w_lat.mul(-kw * 0.98)).add(f_ctx.w_up.mul(0.0195 * k)).add(f_ctx.w_ant.mul(-0.0040 * k)));
                anc.fem_lat_epi[si] = f_frame.toWorld(p_kn_l.add(f_ctx.w_lat.mul(kw * 0.95)).add(f_ctx.w_up.mul(0.0195 * k)).add(f_ctx.w_ant.mul(-0.0042 * k)));
                const y_sh0 = 0.016 * k;
                const y_sh1 = femur_len - 0.014 * k;
                for (0..6) |fi| {
                    // 0 = proximal (top of shaft) -> 5 = distal (above condyles)
                    const ts = 0.88 - 0.70 * (@as(f32, @floatFromInt(fi)) / 5.0);
                    const sin_t = @sin(ts * std.math.pi);
                    const sin_bow = @sin(std.math.pow(f32, ts, 0.86) * std.math.pi);
                    const scx = (-0.0015 * k) * sin_t + (0.0036 * k) * bs.smoothstep(0.76, 1.0, ts);
                    const scz = (-0.0018 * k) * (1.0 - ts) + (-0.0015 * k) * ts + (0.0166 * k) * sin_bow;
                    const py = lerpF(y_sh0, y_sh1, ts);
                    anc.fem_shaft[si][fi] = f_frame.toWorld(Vec3.init(scx, py, scz + 0.012 * k * rob));
                    anc.linea_aspera[si][fi] = f_frame.toWorld(Vec3.init(scx, py, scz - 0.016 * k * rob));
                }
            }
        }

        // --- 2. PATELLA (Snugly Seated Inside Femoral Trochlear Groove with ~1.8mm Articular Clearance!) ---
        {
            const pat_origin = kn_b.add(Vec3.init(side * 0.0010 * k, 0.0180 * k, sp.knee_r * 0.620));
            const p_frame = LocalFrame.make(atlas, b_sh, pat_origin, Vec3.init(0, 1, 0), Vec3.init(0, 0, 1), side);
            const pw = sp.knee_r * 0.465;
            const ph = sp.knee_r * 0.485;
            const pt = sp.knee_r * 0.220;
            const p_ctx: PatellaCtx = .{ .pw = pw, .ph = ph, .pt = pt };

            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                Vec3.init(-pw * 1.28, -ph * 1.28, -pt * 1.38),
                Vec3.init(pw * 1.28, ph * 1.28, pt * 1.38),
                20,
                20,
                16,
                p_ctx,
                patellaSdf,
                p_frame,
                LocalFrame.toWorld,
                2,
                flip,
                .bone,
            );

            if (anchors) |anc| {
                const si = ba.sideIdx(side);
                anc.patella_center[si] = p_frame.toWorld(Vec3.init(0, 0, pt * 0.86));
                anc.patella_sup[si] = p_frame.toWorld(Vec3.init(0, ph * 0.84, pt * 0.40));
                anc.patella_inf[si] = p_frame.toWorld(Vec3.init(0, -ph * 0.80, pt * 0.35));
                anc.patella_med[si] = p_frame.toWorld(Vec3.init(-pw * 0.94, 0.002 * k, pt * 0.35));
                anc.patella_lat[si] = p_frame.toWorld(Vec3.init(pw * 0.94, 0.002 * k, pt * 0.35));
            }
        }

        // --- 3. TIBIA ---
        {
            const shin_axis = kn_b.sub(an_b);
            const shin_len = vecLen(shin_axis);
            const t_frame = LocalFrame.make(atlas, b_sh, an_b, shin_axis, Vec3.init(0, 0, 1), side);

            const t_ctx: TibiaCtx = .{
                .k = k,
                .rob = rob,
                .shin_len = shin_len,
                .kn_w = kw,
                .kn_r = sp.knee_r,
                .an_rx = sp.ankle_rx,
                .an_rz = sp.ankle_rz,
                .p_tub = t_frame.bindToLocal(tub_b),
                .p_mmal = t_frame.bindToLocal(mmal_b),
            };

            const bound_x = @max(kw * 1.38, sp.ankle_rx * 1.26);
            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                Vec3.init(-bound_x, -0.015 * k, -0.048 * k),
                Vec3.init(bound_x, shin_len + 0.008 * k, @max(sp.knee_r * 0.78, 0.046 * k)),
                34,
                86,
                30,
                t_ctx,
                tibiaSdf,
                t_frame,
                LocalFrame.toWorld,
                2,
                flip,
                .bone,
            );

            if (anchors) |anc| {
                const si = ba.sideIdx(side);
                const y_plat = shin_len - 0.0092 * k;
                const tub_c = Vec3.init(0.0020 * k, y_plat - 0.042 * k, @max(t_ctx.p_tub.z * 0.76, sp.knee_r * 0.45) + 0.008 * k);
                anc.tibial_tub[si] = t_frame.toWorld(tub_c);
                // Gerdy's Tubercle on anterolateral tibial condyle (exact IT Band insertion!)
                anc.gerdy_tub[si] = t_frame.toWorld(Vec3.init(kw * 0.90, y_plat - 0.0165 * k, 0.0145 * k));
                // Pes Anserinus on anteromedial proximal tibia (sartorius + gracilis + semitendinosus!)
                anc.pes_anserinus[si] = t_frame.toWorld(Vec3.init(-kw * 0.64, y_plat - 0.048 * k, 0.008 * k));
                // Posteromedial tibial condyle (semimembranosus!)
                anc.tibial_med_condyle_post[si] = t_frame.toWorld(Vec3.init(-kw * 0.64, y_plat - 0.015 * k, -0.025 * k));
                anc.med_malleolus[si] = t_frame.toWorld(Vec3.init(-sp.ankle_rx * 0.72, -0.0024 * k, 0.0074 * k));
                anc.malleolar_sulcus_med[si] = t_frame.toWorld(Vec3.init(-sp.ankle_rx * 0.74, 0.0020 * k, -0.0076 * k));
                // Soleal line oblique posterior ridge
                anc.soleal_line[si][0] = t_frame.toWorld(Vec3.init(kw * 0.48, y_plat - 0.036 * k, -0.016 * k));
                anc.soleal_line[si][1] = t_frame.toWorld(Vec3.init(0.0045 * k, y_plat - 0.078 * k, -0.015 * k));
                anc.soleal_line[si][2] = t_frame.toWorld(Vec3.init(-0.0095 * k * rob, y_plat - 0.126 * k, -0.012 * k));
                // Anterior tibial crest & anterolateral tibialis anterior face (proximal -> distal)
                const y0 = 0.024 * k;
                const y1 = y_plat - 0.028 * k;
                for (0..5) |ti| {
                    const tf = 0.90 - 0.78 * (@as(f32, @floatFromInt(ti)) / 4.0);
                    const py = lerpF(y0, y1, tf);
                    anc.tibia_crest[si][ti] = t_frame.toWorld(Vec3.init(0.002 * k, py, 0.018 * k * rob));
                    anc.tibia_lat_face[si][ti] = t_frame.toWorld(Vec3.init(0.014 * k * rob, py, 0.005 * k * rob));
                }
            }
        }

        // --- 4. FIBULA ---
        try buildFibula(mesh, atlas, b_sh, side, k, rob, kw, anchors);
        const leg_pid: u8 = @intFromEnum(if (side > 0) spec.AnatPart.leg_l else spec.AnatPart.leg_r);
        for (mesh.verts.items[v_leg_start..]) |*mv| {
            mv.bones[0] = leg_pid;
            mv.bones[1] = leg_pid;
        }

        // --- 5. ARTICULATED 26-BONE FOOT ---
        const v_foot_start = mesh.verts.items.len;
        try buildFoot26(mesh, atlas, b_ft, side, k, rob, anchors);
        const foot_pid: u8 = @intFromEnum(if (side > 0) spec.AnatPart.foot_l else spec.AnatPart.foot_r);
        for (mesh.verts.items[v_foot_start..]) |*mv| {
            mv.bones[0] = foot_pid;
            mv.bones[1] = foot_pid;
        }

        // --- 6. SKIN-WRAP COLLISION PROXIES ---
        try emitLegProxies(scene, atlas, side, k, kw);
    }
}
