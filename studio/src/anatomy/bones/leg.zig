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
    head_r: f32,
    kn_w: f32,
    kn_r: f32,
    shaft_len: f32,
    p_hip: Vec3,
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

    // --- A. PROXIMAL EPIPHYSIS ---
    // 1) True spherical Femoral Head centered EXACTLY at the hip joint (seats in acetabulum!)
    var d_head = bs.sdSphere(p, ctx.p_hip, hr);
    // Subtle posteromedial-inferior Fovea Capitis pit (ligamentum teres attachment)
    const p_fovea = ctx.p_hip.add(ctx.w_lat.mul(-hr * 0.90)).add(ctx.w_up.mul(-hr * 0.16)).add(ctx.w_ant.mul(-hr * 0.24));
    d_head = bs.sdSub(d_head, bs.sdSphere(p, p_fovea, hr * 0.30), 0.0025 * k);

    // 2) Constricted Femoral Neck (~126 deg neck-shaft angle + slight anterior anteversion)
    const neck_root = Vec3.init(0.002 * k, L - 0.017 * k, -0.002 * k);
    const neck_top = lerpV(ctx.p_hip, neck_root, 0.27);
    const neck_mid = lerpV(ctx.p_hip, neck_root, 0.58);
    const d_neck_a = bs.sdFlatCapsule(p, neck_top, neck_mid, ctx.w_ant, hr * 0.57, hr * 0.50, hr * 0.46, hr * 0.41);
    const d_neck_b = bs.sdFlatCapsule(p, neck_mid, neck_root, ctx.w_ant, hr * 0.50, hr * 0.72, hr * 0.41, hr * 0.56);
    const d_neck = bs.smin(d_neck_a, d_neck_b, 0.005 * k);

    // Tight subcapital collar transition keeps the spherical head crisp!
    var d_prox = bs.smin(d_head, d_neck, 0.0030 * k);

    // 3) Authentic Chunky Laterally-Overhanging Greater Trochanter:
    //    Superior apex sits slightly BELOW the crown of the femoral head (never a tall rabbit ear!),
    //    broad anteroposteriorly with palpable lateral gluteus-medius prominence and medial-posterior overhang!
    const gt_base = Vec3.init(0.005 * k, L - 0.024 * k, -0.003 * k);
    const gt_lat_c = ctx.p_troch.add(Vec3.init(0.0035 * k, -0.010 * k, -0.002 * k));
    const gt_apex = ctx.p_troch.add(Vec3.init(-0.0075 * k, 0.0030 * k, -0.0075 * k));

    const d_gt_sweep = bs.sdFlatCapsule(p, gt_base, gt_lat_c, ctx.w_ant, 0.0120 * k * ctx.rob, 0.0155 * k * ctx.rob, 0.0120 * k, 0.0158 * k);
    const d_gt_hood = bs.sdFlatCapsule(p, gt_lat_c, gt_apex, ctx.w_ant, 0.0145 * k * ctx.rob, 0.0095 * k * ctx.rob, 0.0152 * k, 0.0108 * k);
    // Lateral overhanging gluteus medius ridge / quadrate trochanteric prominence
    const d_gt_boss = bs.sdEllipsoid(p, ctx.p_troch.add(Vec3.init(0.0045 * k, -0.0110 * k, -0.002 * k)), Vec3.init(0.0130 * k * ctx.rob, 0.0150 * k, 0.0168 * k));
    const d_gt = bs.smin(bs.smin(d_gt_sweep, d_gt_hood, 0.0052 * k), d_gt_boss, 0.0052 * k);
    d_prox = bs.smin(d_prox, d_gt, 0.0062 * k);

    // Crisp superior neck-trochanter saddle notch so neck clearly separates from greater trochanter!
    const saddle_c = lerpV(ctx.p_hip, gt_apex, 0.56).add(ctx.w_up.mul(0.014 * k));
    d_prox = bs.sdSub(d_prox, bs.sdEllipsoid(p, saddle_c, Vec3.init(0.011 * k, 0.010 * k, 0.018 * k)), 0.0035 * k);

    // 4) Distinct posteromedial Lesser Trochanter (iliopsoas insertion cone)
    const p_ltroch = Vec3.init(-0.0160 * k * ctx.rob, L - 0.033 * k, -0.0145 * k);
    const d_ltroch = bs.sdRoundCone(p, Vec3.init(-0.003 * k, L - 0.029 * k, -0.005 * k), p_ltroch, 0.0112 * k, 0.0068 * k * ctx.rob);
    d_prox = bs.smin(d_prox, d_ltroch, 0.0058 * k);

    // 5) Crisp posterior Intertrochanteric Crest sweeping from Greater Trochanter to Lesser Trochanter
    const crest_top = ctx.p_troch.add(Vec3.init(-0.003 * k, -0.001 * k, -0.013 * k));
    const crest_mid = lerpV(crest_top, p_ltroch, 0.48).add(Vec3.init(0, 0, -0.0046 * k));
    const d_icrest1 = bs.sdRoundCone(p, crest_top, crest_mid, 0.0062 * k, 0.0074 * k);
    const d_icrest2 = bs.sdRoundCone(p, crest_mid, p_ltroch, 0.0074 * k, 0.0052 * k);
    d_prox = bs.smin(d_prox, bs.smin(d_icrest1, d_icrest2, 0.004 * k), 0.0042 * k);

    // Subtle anterior Intertrochanteric Line
    const iline_a = ctx.p_troch.add(Vec3.init(-0.002 * k, -0.008 * k, 0.012 * k));
    const iline_b = Vec3.init(-0.009 * k, L - 0.035 * k, 0.007 * k);
    d_prox = bs.smin(d_prox, bs.sdRoundCone(p, iline_a, iline_b, 0.0048 * k, 0.0040 * k), 0.0048 * k);

    // 6) Deep posterior Trochanteric (Piriformis) Fossa carved into medial-posterior Greater Trochanter!
    const p_tfossa = ctx.p_troch.add(Vec3.init(-0.0125 * k, -0.005 * k, -0.0135 * k));
    d_prox = bs.sdSub(d_prox, bs.sdEllipsoid(p, p_tfossa, Vec3.init(0.0082 * k, 0.0105 * k, 0.0095 * k)), 0.0030 * k);

    // --- B. CONTINUOUS SMOOTH ANTERIORLY-BOWED DIAPHYSIS + CRISP POSTERIOR LINEA ASPERA ---
    const y_sh0 = 0.020 * k;
    const y_sh1 = L - 0.016 * k;
    const ts = std.math.clamp((p.y - y_sh0) / @max(y_sh1 - y_sh0, 1e-4), 0.0, 1.0);

    const sin_t = @sin(ts * std.math.pi);
    const scx = (-0.0018 * k) * sin_t + (0.0045 * k) * bs.smoothstep(0.78, 1.0, ts);
    const scz = (-0.0025 * k) * (1.0 - ts) + (-0.0030 * k) * ts + (0.0132 * k) * sin_t;

    const dist_flare = bs.smoothstep(0.28, 0.0, ts);
    const prox_flare = bs.smoothstep(0.74, 1.0, ts);
    const rx_sh = (0.0115 + 0.0030 * prox_flare) * k * ctx.rob + (kw * 0.86 - 0.0115 * k * ctx.rob) * dist_flare * dist_flare;
    const rz_sh = (0.0119 + 0.0024 * prox_flare + 0.0068 * dist_flare * dist_flare) * k * ctx.rob;

    const dx_sh = p.x - scx;
    const dz_sh = p.z - scz;
    const k0 = @sqrt((dx_sh / rx_sh) * (dx_sh / rx_sh) + (dz_sh / rz_sh) * (dz_sh / rz_sh));
    const r_min = @min(rx_sh, rz_sh);
    var d_cyl = (k0 - 1.0) * r_min;
    if (k0 > 1e-4) {
        const k1 = @sqrt((dx_sh / (rx_sh * rx_sh)) * (dx_sh / (rx_sh * rx_sh)) + (dz_sh / (rz_sh * rz_sh)) * (dz_sh / (rz_sh * rz_sh)));
        d_cyl = k0 * (k0 - 1.0) / @max(k1, 1e-6);
    }

    // Crisp prominent Posterior Linea Aspera ridge (reads razor-sharp in Back 3/4 view!)
    const la_env = bs.smoothstep(0.16, 0.28, ts) * bs.smoothstep(0.88, 0.72, ts);
    if (la_env > 0.01) {
        const la_z = scz - rz_sh * 0.94 - 0.0052 * k * la_env;
        const la_rx = 0.0034 * k;
        const la_rz = 0.0068 * k * la_env + 0.0014 * k;
        const ldx = (p.x - scx) / la_rx;
        const ldz = (p.z - la_z) / la_rz;
        const lk0 = @sqrt(ldx * ldx + ldz * ldz);
        const d_la_cs = (lk0 - 1.0) * @min(la_rx, la_rz);
        d_cyl = bs.smin(d_cyl, d_la_cs, 0.0028 * k);
    }

    const cap_y = @max(y_sh0 - p.y, p.y - y_sh1);
    const ex = @max(d_cyl, 0.0);
    const ey = @max(cap_y, 0.0);
    var d_shaft = @sqrt(ex * ex + ey * ey) + @min(@max(d_cyl, cap_y), 0.0);

    // Diverging Medial & Lateral Supracondylar Lines framing the flat triangular posterior Popliteal Surface
    const la_split = Vec3.init(0.0, lerpF(y_sh0, y_sh1, 0.24), -0.007 * k);
    const sc_med = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.80)).add(ctx.w_up.mul(0.036 * k)).add(ctx.w_ant.mul(-0.011 * k));
    const sc_lat = ctx.p_kn.add(ctx.w_lat.mul(kw * 0.78)).add(ctx.w_up.mul(0.036 * k)).add(ctx.w_ant.mul(-0.011 * k));
    const d_scm = bs.sdRoundCone(p, la_split, sc_med, 0.0040 * k, 0.0052 * k);
    const d_scl = bs.sdRoundCone(p, la_split, sc_lat, 0.0040 * k, 0.0052 * k);
    d_shaft = bs.smin(d_shaft, @min(d_scm, d_scl), 0.0042 * k);

    // Subtle flat triangular posterior Popliteal Surface right above the condyles
    const pop_c = ctx.p_kn.add(ctx.w_up.mul(0.044 * k)).add(ctx.w_ant.mul(-0.025 * k));
    d_shaft = bs.sdSub(d_shaft, bs.sdEllipsoidFrame(p, pop_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.56, 0.026 * k, 0.014 * k)), 0.005 * k);

    // --- C. DISTAL EPIPHYSIS (Bicondylar Knee Joint, Trochlear Groove & Deep Intercondylar Fossa) ---
    const mc_c = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.56)).add(ctx.w_up.mul(0.0135 * k)).add(ctx.w_ant.mul(-0.0105 * k));
    const lc_c = ctx.p_kn.add(ctx.w_lat.mul(kw * 0.56)).add(ctx.w_up.mul(0.0145 * k)).add(ctx.w_ant.mul(-0.0095 * k));

    const d_mc = bs.sdEllipsoidFrame(p, mc_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.45, 0.0212 * k, 0.0298 * k));
    const d_lc = bs.sdEllipsoidFrame(p, lc_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.43, 0.0206 * k, 0.0288 * k));

    // Medial & lateral epicondyles + subtle adductor tubercle
    const mepi_c = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.96)).add(ctx.w_up.mul(0.018 * k)).add(ctx.w_ant.mul(-0.004 * k));
    const lepi_c = ctx.p_kn.add(ctx.w_lat.mul(kw * 0.92)).add(ctx.w_up.mul(0.018 * k)).add(ctx.w_ant.mul(-0.004 * k));
    const add_tub = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.85)).add(ctx.w_up.mul(0.032 * k)).add(ctx.w_ant.mul(-0.006 * k));
    const d_epi = @min(
        bs.sdEllipsoidFrame(p, mepi_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(0.0085 * k, 0.0105 * k, 0.0115 * k)),
        bs.sdEllipsoidFrame(p, lepi_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(0.0080 * k, 0.0100 * k, 0.0110 * k)),
    );
    const d_add = bs.sdSphere(p, add_tub, 0.0055 * k);

    // Anterior patellar trochlear lips (higher lateral lip to stabilize patella!)
    const tr_lat_c = ctx.p_kn.add(ctx.w_lat.mul(kw * 0.45)).add(ctx.w_up.mul(0.021 * k)).add(ctx.w_ant.mul(kr * 0.37));
    const tr_med_c = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.41)).add(ctx.w_up.mul(0.0185 * k)).add(ctx.w_ant.mul(kr * 0.32));
    const d_tr_lat = bs.sdEllipsoidFrame(p, tr_lat_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.34, 0.0190 * k, kr * 0.20));
    const d_tr_med = bs.sdEllipsoidFrame(p, tr_med_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.32, 0.0168 * k, kr * 0.18));

    var d_dist = bs.smin(d_mc, d_lc, 0.008 * k);
    d_dist = bs.smin(d_dist, bs.smin(d_tr_lat, d_tr_med, 0.007 * k), 0.0065 * k);
    d_dist = bs.smin(d_dist, bs.smin(d_epi, d_add, 0.004 * k), 0.005 * k);

    var d = bs.smin(bs.smin(d_prox, d_shaft, 0.009 * k), d_dist, 0.009 * k);

    // Carve smooth anterior Patellar Trochlear Groove
    const tr_gr_a = ctx.p_kn.add(ctx.w_lat.mul(kw * 0.02)).add(ctx.w_up.mul(0.040 * k)).add(ctx.w_ant.mul(kr * 0.60));
    const tr_gr_b = ctx.p_kn.add(ctx.w_lat.mul(-kw * 0.02)).add(ctx.w_up.mul(-0.004 * k)).add(ctx.w_ant.mul(kr * 0.54));
    d = bs.sdSub(d, bs.sdRoundCone(p, tr_gr_a, tr_gr_b, 0.0132 * k, 0.0116 * k), 0.0045 * k);

    // Carve genuinely DEEP U-shaped Posterior Intercondylar Fossa (Notch) between condyles!
    const ic_a = ctx.p_kn.add(ctx.w_up.mul(-0.012 * k)).add(ctx.w_ant.mul(-0.026 * k));
    const ic_b = ctx.p_kn.add(ctx.w_up.mul(0.019 * k)).add(ctx.w_ant.mul(-0.015 * k));
    const d_notch = bs.sdFlatCapsule(p, ic_a, ic_b, ctx.w_lat, 0.0172 * k, 0.0142 * k, kw * 0.26, kw * 0.24);
    d = bs.sdSub(d, d_notch, 0.0032 * k);

    const ic_back = ctx.p_kn.add(ctx.w_up.mul(0.004 * k)).add(ctx.w_ant.mul(-0.031 * k));
    d = bs.sdSub(d, bs.sdEllipsoidFrame(p, ic_back, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.25, 0.019 * k, 0.019 * k)), 0.0028 * k);

    return d;
}

// =============================================================================
// 2. PATELLA (Organic Inverted Rounded-Triangle Sesamoid Shield + Articular Facets)
// =============================================================================

const PatellaCtx = struct {
    pw: f32,
    ph: f32,
    pt: f32,
};

fn patellaSdf(ctx: PatellaCtx, p: Vec3) f32 {
    const pw = ctx.pw;
    const ph = ctx.ph;
    const pt = ctx.pt;

    // Rounded inverted triangle sesamoid shield: broad convex superior base, tapered rounded inferior apex!
    const a_sm = Vec3.init(-pw * 0.62, ph * 0.48, 0.0);
    const a_sl = Vec3.init(pw * 0.68, ph * 0.52, 0.0);
    const a_ap = Vec3.init(-pw * 0.02, -ph * 0.72, -pt * 0.10);
    const d_tri = bs.sdTrianglePlate(p, a_sm, a_sl, a_ap, pt * 0.56);

    // Smooth convex anterior sesamoid face (broad superiorly, gentle longitudinal contour)
    const d_ant = bs.sdEllipsoid(p, Vec3.init(pw * 0.03, ph * 0.14, pt * 0.18), Vec3.init(pw * 0.90, ph * 0.78, pt * 0.64));
    // Broad slightly convex superior base shoulder
    const d_base = bs.sdEllipsoid(p, Vec3.init(0.03 * pw, ph * 0.50, pt * 0.04), Vec3.init(pw * 0.88, ph * 0.36, pt * 0.62));
    // Posterior vertical median articular ridge tracking cleanly in femoral trochlear groove
    const d_ridge = bs.sdRoundCone(
        p,
        Vec3.init(-pw * 0.06, ph * 0.44, -pt * 0.34),
        Vec3.init(-pw * 0.03, -ph * 0.40, -pt * 0.26),
        pt * 0.42,
        pt * 0.32,
    );

    var d = bs.smin(bs.smin(d_tri, d_ant, pt * 0.58), d_base, pt * 0.52);
    d = bs.smin(d, d_ridge, pt * 0.42);

    // Subtle concave lateral & medial posterior articular facets
    const f_lat = bs.sdEllipsoid(p, Vec3.init(pw * 0.58, ph * 0.06, -pt * 1.06), Vec3.init(pw * 0.54, ph * 0.64, pt * 0.56));
    const f_med = bs.sdEllipsoid(p, Vec3.init(-pw * 0.62, ph * 0.06, -pt * 1.04), Vec3.init(pw * 0.42, ph * 0.60, pt * 0.52));
    d = bs.sdSub(d, f_lat, pt * 0.28);
    d = bs.sdSub(d, f_med, pt * 0.28);

    return d;
}

// =============================================================================
// 3. TIBIA (Organic Mushroom-Flared Plateau + Crisp Intercondylar Eminence,
//    Prominent Tibial Tuberosity, Razor Triangular-Prism Shaft + Soleal Line,
//    Organic Flared Distal Plafond + Fibular Notch + Prominent Medial Malleolus)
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

    // --- A. PROXIMAL EPIPHYSIS (Organic Mushroom-Flared Tibial Plateau) ---
    const y_plat = L - 0.0130 * k;
    const mc_p = Vec3.init(-kw * 0.52, y_plat - 0.0115 * k, -0.0055 * k);
    const lc_p = Vec3.init(kw * 0.55, y_plat - 0.0115 * k, -0.0065 * k);
    const d_mc = bs.sdEllipsoid(p, mc_p, Vec3.init(kw * 0.54, 0.0175 * k, 0.0245 * k));
    const d_lc = bs.sdEllipsoid(p, lc_p, Vec3.init(kw * 0.55, 0.0170 * k, 0.0235 * k));
    const d_plat_c = bs.sdEllipsoid(p, Vec3.init(0.001 * k, y_plat - 0.013 * k, -0.002 * k), Vec3.init(kw * 0.86, 0.016 * k, 0.023 * k));
    const d_meta = bs.sdRoundCone(
        p,
        Vec3.init(0.000 * k, y_plat - 0.016 * k, -0.003 * k),
        Vec3.init(-0.001 * k, y_plat - 0.058 * k, 0.001 * k),
        kw * 0.66,
        0.0142 * k * ctx.rob,
    );

    var d_prox = bs.smin(bs.smin(d_mc, d_lc, 0.0065 * k), d_plat_c, 0.0065 * k);
    d_prox = bs.smin(d_prox, d_meta, 0.0075 * k);

    // Organic rounded top plateau with ~6 deg posterior tibial slope
    const slope_n = Vec3.init(0.0, 0.994, 0.105).norm();
    d_prox = bs.sdSub(d_prox, -bs.sdPlane(p, Vec3.init(0.0, y_plat, -0.004 * k), slope_n), 0.0052 * k);

    // Subtly concave medial & lateral meniscal articular dishes
    const dish_m = bs.sdEllipsoid(p, Vec3.init(-kw * 0.50, y_plat + 0.0058 * k, -0.005 * k), Vec3.init(kw * 0.36, 0.0095 * k, 0.0185 * k));
    const dish_l = bs.sdEllipsoid(p, Vec3.init(kw * 0.50, y_plat + 0.0058 * k, -0.006 * k), Vec3.init(kw * 0.34, 0.0090 * k, 0.0175 * k));
    d_prox = bs.sdSub(d_prox, dish_m, 0.0035 * k);
    d_prox = bs.sdSub(d_prox, dish_l, 0.0035 * k);

    // Crisp Central Intercondylar Eminence (twin medial & lateral tibial spines peeking into femoral notch!)
    const sp_m = bs.sdRoundCone(p, Vec3.init(-0.0050 * k, y_plat - 0.004 * k, -0.0045 * k), Vec3.init(-0.0042 * k, y_plat + 0.0062 * k, -0.0050 * k), 0.0056 * k, 0.0022 * k);
    const sp_l = bs.sdRoundCone(p, Vec3.init(0.0050 * k, y_plat - 0.004 * k, -0.0050 * k), Vec3.init(0.0042 * k, y_plat + 0.0055 * k, -0.0055 * k), 0.0052 * k, 0.0020 * k);
    d_prox = bs.smin(d_prox, @min(sp_m, sp_l), 0.0025 * k);

    // Prominent anterior Tibial Tuberosity + oblique posterior Soleal Line!
    const tub_c = Vec3.init(0.001 * k, ctx.p_tub.y, @max(ctx.p_tub.z * 0.78, kr * 0.44));
    const d_tub = bs.sdEllipsoid(p, tub_c, Vec3.init(0.0102 * k * ctx.rob, 0.0145 * k, 0.0108 * k));
    const d_tub_ramp = bs.sdRoundCone(p, tub_c.add(Vec3.init(0, -0.008 * k, 0.001 * k)), Vec3.init(-0.001 * k, y_plat - 0.074 * k, 0.0155 * k), 0.0070 * k, 0.0044 * k);
    const d_soleal = bs.sdRoundCone(p, Vec3.init(0.011 * k, y_plat - 0.044 * k, -0.014 * k), Vec3.init(-0.008 * k, y_plat - 0.112 * k, -0.011 * k), 0.0038 * k, 0.0032 * k);
    d_prox = bs.smin(d_prox, bs.smin(d_tub, d_tub_ramp, 0.0045 * k), 0.0050 * k);
    d_prox = bs.smin(d_prox, d_soleal, 0.0035 * k);

    // --- B. AUTHENTIC TRIANGULAR-PRISM DIAPHYSIS WITH GENTLE S-CURVED ANTERIOR CREST ---
    const y0 = 0.026 * k;
    const y1 = y_plat - 0.040 * k;
    const t = std.math.clamp((p.y - y0) / @max(y1 - y0, 1e-4), 0.0, 1.0);

    const waist_prof = 0.76 + 0.32 * std.math.pow(f32, @abs(t - 0.22), 1.48) + 0.26 * bs.smoothstep(0.68, 1.0, t) + 0.30 * bs.smoothstep(0.16, 0.0, t);
    const scale_s = waist_prof * k * ctx.rob;

    // Subtle physiological S-curve: upper shaft bows gently laterally, distal third sweeps medially toward medial malleolus!
    const cx = (-0.0046 * k) * bs.smoothstep(0.36, 0.0, t) + (0.0022 * k) * @sin(t * std.math.pi);
    const cz = (0.0018 * k) * @sin(t * std.math.pi * 1.10);
    const crest_s = (0.0032 * k) * @sin((t - 0.26) * std.math.pi * 1.15) - (0.0056 * k) * bs.smoothstep(0.34, 0.0, t);

    const ax = cx + crest_s;
    const az = cz + 0.0168 * scale_s;
    const bx = cx - 0.0114 * scale_s;
    const bz = cz - 0.0112 * scale_s;
    const lcx = cx + 0.0118 * scale_s;
    const lcz = cz - 0.0082 * scale_s;

    const tri_round = (0.0024 + 0.0042 * bs.smoothstep(0.20, 0.0, t)) * k;
    var d_tri = sdTriangle2D(p.x, p.z, ax, az, bx, bz, lcx, lcz) - tri_round;

    // Subtle longitudinal concavity along anterolateral (tibialis anterior) surface!
    const lat_f_x = cx + 0.0145 * scale_s;
    const lat_f_z = cz + 0.0072 * scale_s;
    const lat_dist = @sqrt((p.x - lat_f_x) * (p.x - lat_f_x) + (p.z - lat_f_z) * (p.z - lat_f_z)) - 0.0090 * scale_s;
    const lat_env = bs.smoothstep(0.08, 0.24, t) * bs.smoothstep(0.96, 0.78, t);
    if (lat_env > 0.01) {
        d_tri = bs.sdSub(d_tri, lat_dist + (1.0 - lat_env) * 0.012 * k, 0.003 * k);
    }

    const cap_y = @max(y0 - p.y, p.y - y1);
    const ex = @max(d_tri, 0.0);
    const ey = @max(cap_y, 0.0);
    const d_shaft = @sqrt(ex * ex + ey * ey) + @min(@max(d_tri, cap_y), 0.0);

    // --- C. ORGANIC DISTAL EPIPHYSIS (Quadrangular Plafond + Anterior/Posterior Malleolar Lips + Sculpted Medial Malleolus) ---
    const y_plaf = 0.0132 * k;
    const d_flare = bs.sdFlatCapsule(
        p,
        Vec3.init(-0.0025 * k, y_plaf + 0.008 * k, -0.0005 * k),
        Vec3.init(-0.0020 * k, y_plaf + 0.052 * k, 0.0),
        Vec3.init(0, 0, 1),
        arx * 0.76,
        0.0110 * k * ctx.rob,
        arz * 0.48,
        0.0106 * k * ctx.rob,
    );
    const d_lip = bs.sdEllipsoid(
        p,
        Vec3.init(-0.0018 * k, y_plaf + 0.0075 * k, 0.0005 * k),
        Vec3.init(arx * 0.78, 0.0128 * k, arz * 0.52),
    );
    // Posterior malleolus (Volkmann's lip) overhanging posterior talar dome
    const d_pmal = bs.sdEllipsoid(
        p,
        Vec3.init(0.002 * k, y_plaf + 0.0035 * k, -arz * 0.38),
        Vec3.init(arx * 0.48, 0.0078 * k, 0.0075 * k),
    );

    // Prominent Medial Malleolus: broad medial cortical flare hugging medial talar trochlea (~1.6mm mortise gap!)
    const mm_top = Vec3.init(-arx * 0.56, y_plaf + 0.018 * k, 0.0030 * k);
    const mm_ant = Vec3.init(-arx * 0.69, -0.0032 * k, 0.0052 * k);
    const mm_post = Vec3.init(-arx * 0.65, 0.0022 * k, -0.0052 * k);
    const d_mmal_ant = bs.sdFlatCapsule(p, mm_top, mm_ant, Vec3.init(1, 0, 0), 0.0118 * k, 0.0080 * k, 0.0072 * k, 0.0054 * k);
    const d_mmal_post = bs.sdRoundCone(p, mm_top.add(Vec3.init(0, -0.003 * k, -0.006 * k)), mm_post, 0.0076 * k, 0.0058 * k);
    const d_mmal = bs.smin(d_mmal_ant, d_mmal_post, 0.0045 * k);

    var d_dist = bs.smin(bs.smin(d_flare, d_lip, 0.007 * k), bs.smin(d_mmal, d_pmal, 0.0045 * k), 0.0052 * k);

    // Concave cylindrical Tibial Plafond ceiling (~1.8mm snug clearance above talar trochlear dome!)
    const pl_a = Vec3.init(-arx * 0.44, y_plaf - 0.0125 * k, -0.001 * k);
    const pl_b = Vec3.init(arx * 0.54, y_plaf - 0.0125 * k, -0.001 * k);
    d_dist = bs.sdSub(d_dist, bs.sdRoundCone(p, pl_a, pl_b, 0.0148 * k, 0.0154 * k), 0.0024 * k);

    // Posteromedial Malleolar Sulcus (pulley groove for Tibialis Posterior & Flexor Digitorum Longus tendons!)
    const ms_a = Vec3.init(-arx * 0.68, y_plaf + 0.020 * k, -0.0098 * k);
    const ms_b = Vec3.init(-arx * 0.70, -0.002 * k, -0.0068 * k);
    d_dist = bs.sdSub(d_dist, bs.sdCapsule(p, ms_a, ms_b, 0.0040 * k), 0.0020 * k);

    // Snug lateral Fibular Notch (incisura fibularis) cradling the distal fibula syndesmosis!
    const fn_a = Vec3.init(arx * 0.72, y_plaf - 0.002 * k, -0.004 * k);
    const fn_b = Vec3.init(arx * 0.74, y_plaf + 0.034 * k, -0.0045 * k);
    d_dist = bs.sdSub(d_dist, bs.sdRoundCone(p, fn_a, fn_b, 0.0070 * k, 0.0060 * k), 0.0024 * k);

    const d_upper = bs.smin(d_prox, d_shaft, 0.008 * k);
    return bs.smin(d_upper, d_dist, 0.008 * k);
}

// =============================================================================
// 4. FIBULA (Snug Proximal Tibiofibular Articulation -> Narrow Interosseous
//    Space -> Syndesmosis Lock -> Lower/More-Posterior Teardrop Lateral Malleolus)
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

    const head_bulge = @exp(-std.math.pow(f32, (t - 0.048) / 0.036, 2.0));
    const apex_taper = bs.smoothstep(0.0, 0.026, t);
    const neck_pinch = 1.0 - 0.15 * @exp(-std.math.pow(f32, (t - 0.115) / 0.032, 2.0));
    const mal_bulge = @exp(-std.math.pow(f32, (t - 0.935) / 0.058, 2.0));
    const tip_taper = bs.smoothstep(1.0, 0.978, t);

    var ru = (0.0044 * k) * neck_pinch;
    var rv = (0.0052 * k) * neck_pinch;

    // Bulbous proximal Fibular Head with Styloid Apex
    ru = ru * (0.44 + 0.56 * apex_taper) + (0.0068 * k) * head_bulge;
    rv = rv * (0.44 + 0.56 * apex_taper) + (0.0076 * k) * head_bulge;

    // Crisp 3-crest fluted interosseous shaft
    const shaft_env = bs.smoothstep(0.14, 0.24, t) * bs.smoothstep(0.86, 0.74, t);
    const flute = 1.0 + 0.16 * shaft_env * @cos(3.0 * th - ctx.side * 0.45);
    ru *= flute;
    rv *= flute;

    // Sculpted spearhead/teardrop Lateral Malleolus (broad anteroposteriorly, flat medially against talus, grooved posteriorly!)
    const med_flat: f32 = if (ct * ctx.side < 0.0 and t > 0.85) 0.74 else 1.0;
    ru = (ru * (0.70 + 0.30 * tip_taper) + (0.0032 * k) * mal_bulge) * med_flat;
    rv = rv * (0.70 + 0.30 * tip_taper) + (0.0076 * k) * mal_bulge;

    return .{ ct * ru, st * rv };
}

fn buildFibula(mesh: *QuadMesh, atlas: *const LandmarkAtlas, b_sh: Bone, side: f32, k: f32, rob: f32, kw: f32, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const j = atlas.bind_joints;
    const kn = j[@intFromEnum(b_sh)];
    const an = j[@intFromEnum(if (side > 0) Bone.foot_l else Bone.foot_r)];

    // Snug proximal tibiofibular joint right beneath posterolateral tibial condyle overhang!
    const p_apex = kn.add(Vec3.init(side * (kw * 0.77), -0.021 * k, -0.0150 * k));
    const p_head = kn.add(Vec3.init(side * (kw * 0.75), -0.034 * k, -0.0132 * k));
    const p_neck = kn.add(Vec3.init(side * (kw * 0.72), -0.062 * k, -0.0118 * k));

    // Snug distal tibiofibular syndesmosis -> Lateral Malleolus ~11mm LOWER & ~10mm MORE POSTERIOR than medial malleolus!
    const p_synd = an.add(Vec3.init(side * (sp.ankle_rx * 0.64), 0.024 * k, -0.0048 * k));
    const p_lmal = an.add(Vec3.init(side * (sp.ankle_rx * 0.71), -0.0130 * k, -0.0088 * k));

    const N_ST = 24;
    var pts: [N_ST]Vec3 = undefined;
    for (0..N_ST) |idx| {
        const t = @as(f32, @floatFromInt(idx)) / @as(f32, @floatFromInt(N_ST - 1));
        const bp = if (t < 0.05)
            lerpV(p_apex, p_head, t / 0.05)
        else if (t < 0.13)
            lerpV(p_head, p_neck, (t - 0.05) / 0.08)
        else if (t < 0.88) blk: {
            const u = (t - 0.13) / 0.75;
            const bow = Vec3.init(side * 0.0022 * k * @sin(u * std.math.pi), 0.0, -0.0025 * k * @sin(u * std.math.pi));
            break :blk lerpV(p_neck, p_synd, u).add(bow);
        } else lerpV(p_synd, p_lmal, (t - 0.88) / 0.12);

        pts[idx] = atlas.pt(b_sh, bp);
    }

    const ctx: FibulaProfileCtx = .{ .k = k, .rob = rob, .side = side };
    try bs.addSculptedTube(mesh, &pts, Vec3.init(0, 0, 1), 12, ctx, fibulaProfile, .bone);

    if (anchors) |anc| {
        const si = ba.sideIdx(side);
        anc.fibular_head[si] = atlas.pt(b_sh, p_head);
        anc.lat_malleolus[si] = atlas.pt(b_sh, p_lmal);
        anc.retromalleolar_lat[si] = atlas.pt(b_sh, p_lmal.add(Vec3.init(-side * 0.0015 * k, 0.0045 * k, -0.0075 * k)));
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

// --- 5A. TALUS (Compact Wedge Trochlear Dome + Short Sturdy Neck + Broad Rounded Head — Zero Peanut Waist!) ---
fn talusSdf(fs: FootScale, p: Vec3) f32 {
    const k = fs.k;
    const fl = fs.fl;
    const yan = fs.y_an;
    const arx = fs.arx;

    // 1) Wedge-shaped Trochlear Dome locking snugly inside tibial/fibular ankle mortise!
    const tro_w = @min(arx * 0.56, fl * 0.078);
    const dome_med = Vec3.init(-tro_w * 0.66, yan - 0.0038 * k, 0.002 * fl);
    const dome_lat = Vec3.init(tro_w * 0.66, yan - 0.0038 * k, 0.002 * fl);
    var d_body = bs.sdRoundCone(p, dome_med, dome_lat, 0.0150 * k, 0.0156 * k);
    const d_core = bs.sdEllipsoid(p, Vec3.init(-0.003 * fl, yan - 0.0075 * k, -0.002 * fl), Vec3.init(tro_w * 1.08, 0.0160 * k, fl * 0.086));
    d_body = bs.smin(d_body, d_core, 0.0045 * k);

    // Central sagittal Trochlear Saddle Groove
    const sulc_a = Vec3.init(0.0, yan + 0.0156 * k, -0.07 * fl);
    const sulc_b = Vec3.init(0.0, yan + 0.0156 * k, 0.07 * fl);
    d_body = bs.sdSub(d_body, bs.sdCapsule(p, sulc_a, sulc_b, 0.0060 * k), 0.0026 * k);

    // Lateral triangular malleolar process & twin posterior tubercles (framing the FHL tendon groove!)
    const d_lat_p = bs.sdEllipsoid(p, Vec3.init(tro_w * 0.94, yan - 0.0135 * k, -0.010 * fl), Vec3.init(0.0072 * k, 0.0070 * k, 0.0096 * k));
    const d_post_lat = bs.sdEllipsoid(p, Vec3.init(0.015 * fl, yan - 0.0130 * k, -0.074 * fl), Vec3.init(0.0066 * k, 0.0064 * k, 0.0090 * k));
    const d_post_med = bs.sdEllipsoid(p, Vec3.init(-0.024 * fl, yan - 0.0130 * k, -0.070 * fl), Vec3.init(0.0062 * k, 0.0062 * k, 0.0085 * k));
    d_body = bs.smin(d_body, @min(d_lat_p, @min(d_post_lat, d_post_med)), 0.0038 * k);

    // 2) Sturdy Compact Talar Neck angling medially & plantarly (thick real bone neck, never a thin stalk!)
    const neck_a = Vec3.init(-0.014 * fl, yan - 0.0095 * k, 0.028 * fl);
    const neck_b = Vec3.init(-0.046 * fl, yan * 0.60, 0.096 * fl);
    const d_neck = bs.sdFlatCapsule(p, neck_a, neck_b, Vec3.init(0, 1, 0), 0.0142 * k, 0.0128 * k, 0.0125 * k, 0.0112 * k);

    // 3) Broad Ovoid Talar Head seating into concave posterior Navicular cup (`z ≈ +0.164*fl`)
    const head_c = Vec3.init(-0.055 * fl, yan * 0.56, 0.124 * fl);
    const d_head = bs.sdEllipsoid(p, head_c, Vec3.init(0.0148 * k, 0.0130 * k, fl * 0.042));

    var d = bs.smin(bs.smin(d_body, d_neck, 0.0052 * k), d_head, 0.0045 * k);

    // Subtle inferior Subtalar Sulcus -> crisp compact Sinus Tarsi aperture with Calcaneus!
    const subt_c = Vec3.init(0.022 * fl, yan * 0.44, 0.044 * fl);
    d = bs.sdSub(d, bs.sdEllipsoid(p, subt_c, Vec3.init(0.0120 * k, 0.0072 * k, fl * 0.052)), 0.0026 * k);

    return d;
}

// --- 5B. CALCANEUS (Rounded Protruding Posterior Heel Bulb `-0.264*fl` + Pre-Achilles Saddle + ~21° Pitch Arch!) ---
fn calcaneusSdf(fs: FootScale, p: Vec3) f32 {
    const k = fs.k;
    const fl = fs.fl;
    const yan = fs.y_an;
    const heel_w = @min(fs.arx * 0.62, fl * 0.074);

    // 1) Prominent Rounded Egg-Shaped Posterior Calcaneal Tuberosity (`z -> -0.244*fl`, natural human heel ratio!):
    const d_heel_core = bs.sdEllipsoid(p, Vec3.init(0.002 * fl, yan * 0.41, -0.136 * fl), Vec3.init(heel_w * 0.98, yan * 0.30, fl * 0.100));
    // Weight-bearing plantar medial & lateral processes curving smoothly up into the rounded posterior heel
    const d_med_proc = bs.sdEllipsoid(p, Vec3.init(-heel_w * 0.42, 0.0160 * k, -0.158 * fl), Vec3.init(heel_w * 0.66, 0.0098 * k, fl * 0.056));
    const d_lat_proc = bs.sdEllipsoid(p, Vec3.init(heel_w * 0.46, 0.0165 * k, -0.154 * fl), Vec3.init(heel_w * 0.56, 0.0092 * k, fl * 0.052));
    // Sculpted posterior-superior dome + beveled retrocalcaneal facet receiving the gently-curved Achilles tendon!
    const d_achilles = bs.sdEllipsoid(p, Vec3.init(0.002 * fl, yan * 0.48, -0.192 * fl), Vec3.init(heel_w * 0.86, yan * 0.25, fl * 0.052));

    var d_calc = bs.smin(d_heel_core, bs.smin(d_med_proc, d_lat_proc, 0.0052 * k), 0.0060 * k);
    d_calc = bs.smin(d_calc, d_achilles, 0.0064 * k);

    // 2) Thick Upward-Pitched Anterior Body (~21° pitch) + Posterior Subtalar Articular Facet cradling Talus!
    const pitch_a = Vec3.init(0.004 * fl, yan * 0.35, -0.125 * fl);
    const pitch_b = Vec3.init(0.042 * fl, yan * 0.45, 0.116 * fl);
    const d_body = bs.sdFlatCapsule(p, pitch_a, pitch_b, Vec3.init(1, 0, 0), 0.0168 * k, 0.0132 * k, heel_w * 0.94, heel_w * 0.78);
    const d_subtalar_dome = bs.sdEllipsoid(p, Vec3.init(0.008 * fl, yan * 0.56, -0.020 * fl), Vec3.init(heel_w * 0.86, 0.0110 * k, fl * 0.056));
    const d_beak = bs.sdEllipsoid(p, Vec3.init(0.042 * fl, yan * 0.47, 0.114 * fl), Vec3.init(heel_w * 0.78, 0.0124 * k, fl * 0.032));
    d_calc = bs.smin(d_calc, bs.smin(d_body, bs.smin(d_subtalar_dome, d_beak, 0.0045 * k), 0.0048 * k), 0.0058 * k);

    // 3) Prominent Medial Sustentaculum Tali shelf cradling middle talar facet + sleek Lateral Peroneal Trochlea!
    const d_sust = bs.sdEllipsoid(p, Vec3.init(-0.052 * fl, yan * 0.53, 0.014 * fl), Vec3.init(0.0142 * k, 0.0068 * k, fl * 0.058));
    const d_per_tub = bs.sdEllipsoid(p, Vec3.init(heel_w * 0.88, yan * 0.36, 0.026 * fl), Vec3.init(0.0036 * k, 0.0042 * k, fl * 0.026));
    d_calc = bs.smin(d_calc, @min(d_sust, d_per_tub), 0.0038 * k);

    // 4) Anatomical Surface Carves:
    //    - Superior pre-Achilles concave saddle (Kager's triangle floor ahead of posterior tuberosity dome!)
    d_calc = bs.sdSub(d_calc, bs.sdEllipsoid(p, Vec3.init(0.002 * fl, yan * 0.74, -0.124 * fl), Vec3.init(heel_w * 1.18, yan * 0.18, fl * 0.054)), 0.0040 * k);
    //    - Plantar calcaneal arch hollow rising smoothly ahead of the rounded weight-bearing heel tuberosity
    d_calc = bs.sdSub(d_calc, bs.sdEllipsoid(p, Vec3.init(0.004 * fl, 0.0020 * k, 0.016 * fl), Vec3.init(0.030 * k, 0.0122 * k, fl * 0.136)), 0.0048 * k);
    //    - Medial Tarsal Tunnel & FHL Tendon Groove directly beneath Sustentaculum Tali!
    d_calc = bs.sdSub(d_calc, bs.sdCapsule(
        p,
        Vec3.init(-0.048 * fl, yan * 0.39, -0.056 * fl),
        Vec3.init(-0.060 * fl, yan * 0.37, 0.060 * fl),
        0.0055 * k,
    ), 0.0032 * k);
    d_calc = bs.sdSub(d_calc, bs.sdEllipsoid(p, Vec3.init(-heel_w - 0.010 * k, yan * 0.33, -0.048 * fl), Vec3.init(0.0135 * k, 0.0105 * k, fl * 0.105)), 0.0040 * k);
    //    - Compact Dorsolateral Sinus Tarsi depression under talar neck
    d_calc = bs.sdSub(d_calc, bs.sdEllipsoid(p, Vec3.init(0.034 * fl, yan * 0.64, 0.066 * fl), Vec3.init(0.0115 * k, 0.0072 * k, fl * 0.050)), 0.0028 * k);

    // Clean saddle-flat anterior Calcaneocuboid facet & sole clearance >= 0.0058m
    d_calc = bs.sdSub(d_calc, -bs.sdPlane(p, Vec3.init(0.050 * fl, yan * 0.44, 0.138 * fl), Vec3.init(0.14, 0.0, 0.99)), 0.0028 * k);
    d_calc = bs.sdSub(d_calc, -bs.sdPlane(p, Vec3.init(0, 0.0058 * k, 0), Vec3.init(0, -1, 0)), 0.0030 * k);

    return d_calc;
}

// --- 5C. FIVE FACETED KEYSTONE MIDFOOT TARSALS (Crisp Wedge-Cut Roman-Arch Stones, Never Beaded Spheres!) ---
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
    return switch (ctx.kind) {
        .navicular => blk: {
            // Curved boat-shaped keystone (`z = 0.168..0.232*fl`) cupping Talar Head posteriorly!
            const c = Vec3.init(-0.052 * fl, yan * 0.54, 0.200 * fl);
            var d = bs.sdEllipsoid(p, c, Vec3.init(0.0220 * k, 0.0128 * k, fl * 0.033));
            // Smoothly integrated inferomedial Navicular Tuberosity aligned cleanly inside medial arch!
            const tub = Vec3.init(-0.090 * fl, yan * 0.47, 0.198 * fl);
            d = bs.smin(d, bs.sdEllipsoid(p, tub, Vec3.init(0.0058 * k, 0.0072 * k, fl * 0.025)), 0.0048 * k);
            // Deep posterior glenoid socket hugging Talar Head
            const cup = Vec3.init(-0.054 * fl, yan * 0.55, 0.128 * fl);
            d = bs.sdSub(d, bs.sdSphere(p, cup, fl * 0.049), 0.0024 * k);
            // Crisp faceted anterior face against the 3 Cuneiforms + smooth dorsal arch slope
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.054 * fl, yan * 0.54, 0.232 * fl), Vec3.init(0.04, 0.0, 1.0)), 0.0022 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.054 * fl, yan * 0.72, 0.200 * fl), Vec3.init(-0.12, 0.96, 0.22)), 0.0028 * k);
            break :blk d;
        },
        .cuboid => blk: {
            // Faceted lateral midfoot keystone (`z = 0.144..0.246*fl`) bridging Calcaneus smoothly to MT4 & MT5!
            const c_med = Vec3.init(0.064 * fl, yan * 0.39, 0.193 * fl);
            const c_lat = Vec3.init(0.098 * fl, yan * 0.32, 0.199 * fl);
            var d = bs.sdFlatCapsule(p, c_med, c_lat, Vec3.init(0, 1, 0), fl * 0.047, fl * 0.033, 0.0102 * k, 0.0072 * k);
            d = bs.smin(d, bs.sdEllipsoid(p, Vec3.init(0.080 * fl, yan * 0.40, 0.195 * fl), Vec3.init(0.0150 * k, 0.0102 * k, fl * 0.047)), 0.0038 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.080 * fl, yan * 0.54, 0.195 * fl), Vec3.init(0.34, 0.92, 0.14)), 0.0028 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.074 * fl, yan * 0.39, 0.144 * fl), Vec3.init(-0.14, 0.0, -0.99)), 0.0022 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.084 * fl, yan * 0.36, 0.246 * fl), Vec3.init(0.26, 0.0, 0.96)), 0.0022 * k);
            // Plantar peroneal groove for Fibularis Longus tendon
            d = bs.sdSub(d, bs.sdEllipsoid(p, Vec3.init(0.084 * fl, 0.0095 * k, 0.199 * fl), Vec3.init(0.015 * k, 0.0052 * k, fl * 0.027)), 0.0020 * k);
            break :blk d;
        },
        .cuneiform_med => blk: {
            // Largest medial arch wedge (`z = 0.238..0.318*fl`, tall plantar-based wedge supporting robust MT1!)
            const d_top = bs.sdEllipsoid(p, Vec3.init(-0.086 * fl, yan * 0.56, 0.278 * fl), Vec3.init(0.0082 * k, 0.0092 * k, fl * 0.041));
            const d_bot = bs.sdEllipsoid(p, Vec3.init(-0.088 * fl, yan * 0.39, 0.277 * fl), Vec3.init(0.0096 * k, 0.0092 * k, fl * 0.043));
            var d = bs.smin(d_top, d_bot, 0.0036 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.086 * fl, yan * 0.67, 0.278 * fl), Vec3.init(-0.24, 0.93, 0.26)), 0.0026 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.088 * fl, yan * 0.47, 0.318 * fl), Vec3.init(-0.06, 0.0, 1.0)), 0.0022 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.086 * fl, yan * 0.48, 0.238 * fl), Vec3.init(0.0, 0.0, -1.0)), 0.0022 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.064 * fl, yan * 0.48, 0.278 * fl), Vec3.init(1.0, 0.0, 0.0)), 0.0022 * k);
            break :blk d;
        },
        .cuneiform_int => blk: {
            // Short recessed keystone wedge (`z = 0.238..0.288*fl`, forms Lisfranc mortise for MT2!)
            const d_top = bs.sdEllipsoid(p, Vec3.init(-0.040 * fl, yan * 0.56, 0.263 * fl), Vec3.init(0.0092 * k, 0.0086 * k, fl * 0.026));
            const d_bot = bs.sdEllipsoid(p, Vec3.init(-0.040 * fl, yan * 0.44, 0.263 * fl), Vec3.init(0.0064 * k, 0.0072 * k, fl * 0.023));
            var d = bs.smin(d_top, d_bot, 0.0036 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.040 * fl, yan * 0.66, 0.263 * fl), Vec3.init(0.06, 0.96, 0.27)), 0.0024 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.040 * fl, yan * 0.50, 0.288 * fl), Vec3.init(0.0, 0.0, 1.0)), 0.0020 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(-0.040 * fl, yan * 0.50, 0.238 * fl), Vec3.init(0.0, 0.0, -1.0)), 0.0020 * k);
            break :blk d;
        },
        .cuneiform_lat => blk: {
            // Lateral keystone wedge (`z = 0.238..0.302*fl`, supports MT3 beside Cuboid!)
            const d_top = bs.sdEllipsoid(p, Vec3.init(0.016 * fl, yan * 0.50, 0.270 * fl), Vec3.init(0.0098 * k, 0.0090 * k, fl * 0.033));
            const d_bot = bs.sdEllipsoid(p, Vec3.init(0.015 * fl, yan * 0.38, 0.270 * fl), Vec3.init(0.0070 * k, 0.0074 * k, fl * 0.029));
            var d = bs.smin(d_top, d_bot, 0.0036 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.016 * fl, yan * 0.60, 0.270 * fl), Vec3.init(0.22, 0.94, 0.25)), 0.0024 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.016 * fl, yan * 0.45, 0.302 * fl), Vec3.init(0.0, 0.0, 1.0)), 0.0020 * k);
            d = bs.sdSub(d, -bs.sdPlane(p, Vec3.init(0.016 * fl, yan * 0.45, 0.238 * fl), Vec3.init(0.0, 0.0, -1.0)), 0.0020 * k);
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

    const base_w = @exp(-std.math.pow(f32, t / 0.24, 2.0));
    const head_w = @exp(-std.math.pow(f32, (1.0 - t) / 0.23, 2.0));
    const mid_w = std.math.clamp(1.0 - base_w - head_w, 0.0, 1.0);
    const w_sum = @max(base_w + mid_w + head_w, 1e-4);

    var ru = (ctx.r_base_u * base_w + ctx.r_mid_u * mid_w + ctx.r_head_u * head_w) / w_sum;
    var rv = (ctx.r_base_v * base_w + ctx.r_mid_v * mid_w + ctx.r_head_v * head_w) / w_sum;

    // Slightly flatter plantar shaft aspect & prismatic dorsal arch on metatarsals
    if (st < 0.0) {
        rv *= if (ctx.is_mt1_robust) 0.92 else 0.86;
    } else if (ctx.is_mt1_robust) {
        // Subtle triangular-prism medial-dorsal crest on 1st Metatarsal (cf. medical ref!)
        rv *= 1.0 + 0.08 * mid_w * st;
    }

    if (!ctx.is_distal_tuft and head_w > 0.30) {
        const bicond = 1.0 + 0.08 * head_w * (ct * ct - 0.45);
        ru *= bicond;
    }

    if (ctx.is_distal_tuft) {
        const tuft = bs.smoothstep(0.52, 0.94, t);
        ru *= (1.0 + 0.24 * tuft);
        rv *= (1.0 - 0.28 * tuft);
    }

    // Subtle anatomical lateral Styloid Tuberosity on the 5th Metatarsal base (~1.6mm flare, sleek outer border!)
    if (ctx.is_mt5_styloid and t < 0.32) {
        const lat_dir = ct * ctx.side;
        if (lat_dir > 0.0) {
            const sty = @exp(-std.math.pow(f32, (t - 0.04) / 0.13, 2.0)) * lat_dir;
            ru += ctx.r_base_u * 0.35 * sty;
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
            lp.x += lat_base_hook * @exp(-std.math.pow(f32, t / 0.16, 2.0));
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
    const heel_w = @min(sp.ankle_rx * 0.60, fl * 0.072);

    // 1. TALUS (1 bone)
    try bs.extractSdfMesh(
        mesh.gpa,
        mesh,
        Vec3.init(-0.15 * fl, yan * 0.24, -0.13 * fl),
        Vec3.init(0.14 * fl, yan + 0.024 * k, 0.21 * fl),
        22,
        18,
        24,
        fs,
        talusSdf,
        f_frame,
        LocalFrame.toWorld,
        2,
        flip,
        .bone,
    );

    // 2. CALCANEUS (1 bone — ~21° pitched longitudinal arch rear pillar extending to `-0.264*fl`!)
    try bs.extractSdfMesh(
        mesh.gpa,
        mesh,
        Vec3.init(-0.16 * fl, 0.002 * k, -0.29 * fl),
        Vec3.init(0.17 * fl, yan * 0.86, 0.17 * fl),
        22,
        22,
        30,
        fs,
        calcaneusSdf,
        f_frame,
        LocalFrame.toWorld,
        2,
        flip,
        .bone,
    );

    // 3–7. FIVE FACETED KEYSTONE MIDFOOT TARSALS
    const MidSpec = struct { kind: MidTarsalKind, bmin: Vec3, bmax: Vec3, nx: usize, ny: usize, nz: usize };
    const mids = [5]MidSpec{
        .{
            .kind = .navicular,
            .bmin = Vec3.init(-0.20 * fl, yan * 0.20, 0.12 * fl),
            .bmax = Vec3.init(0.06 * fl, yan * 0.88, 0.27 * fl),
            .nx = 14,
            .ny = 12,
            .nz = 12,
        },
        .{
            .kind = .cuboid,
            .bmin = Vec3.init(0.00 * fl, 0.004 * k, 0.11 * fl),
            .bmax = Vec3.init(0.22 * fl, yan * 0.72, 0.28 * fl),
            .nx = 14,
            .ny = 12,
            .nz = 14,
        },
        .{
            .kind = .cuneiform_med,
            .bmin = Vec3.init(-0.20 * fl, yan * 0.16, 0.20 * fl),
            .bmax = Vec3.init(-0.04 * fl, yan * 0.86, 0.35 * fl),
            .nx = 12,
            .ny = 12,
            .nz = 12,
        },
        .{
            .kind = .cuneiform_int,
            .bmin = Vec3.init(-0.10 * fl, yan * 0.24, 0.20 * fl),
            .bmax = Vec3.init(0.03 * fl, yan * 0.84, 0.32 * fl),
            .nx = 12,
            .ny = 12,
            .nz = 12,
        },
        .{
            .kind = .cuneiform_lat,
            .bmin = Vec3.init(-0.04 * fl, yan * 0.18, 0.20 * fl),
            .bmax = Vec3.init(0.09 * fl, yan * 0.78, 0.34 * fl),
            .nx = 12,
            .ny = 12,
            .nz = 12,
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

    // 8–12. FIVE ARCHED METATARSALS (MT1–MT5) + 2 PLANTAR HALLUX SESAMOIDS (Sleek Compact Forefoot!)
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
        // MT1 (Hallux): massive, robust medial arch beam, compactly aligned beside MT2!
        .{ .bx = -0.094 * fl, .by = yan * 0.47, .bz = 0.326 * fl, .hx = -0.104 * fl, .hy = 0.0170 * k, .hz = 0.518 * fl, .arch = 0.0058 * k, .hook = 0.0, .r_base = 0.0088 * k, .r_mid = 0.0062 * k, .r_head = 0.0090 * k },
        // MT2: longest ray, locked proximally in Lisfranc cuneiform mortise!
        .{ .bx = -0.038 * fl, .by = yan * 0.51, .bz = 0.296 * fl, .hx = -0.038 * fl, .hy = 0.0148 * k, .hz = 0.536 * fl, .arch = 0.0062 * k, .hook = 0.0, .r_base = 0.0062 * k, .r_mid = 0.0038 * k, .r_head = 0.0062 * k },
        // MT3
        .{ .bx = 0.016 * fl, .by = yan * 0.45, .bz = 0.308 * fl, .hx = 0.019 * fl, .hy = 0.0140 * k, .hz = 0.508 * fl, .arch = 0.0052 * k, .hook = 0.0, .r_base = 0.0058 * k, .r_mid = 0.0036 * k, .r_head = 0.0058 * k },
        // MT4
        .{ .bx = 0.060 * fl, .by = yan * 0.37, .bz = 0.266 * fl, .hx = 0.072 * fl, .hy = 0.0132 * k, .hz = 0.468 * fl, .arch = 0.0040 * k, .hook = 0.0, .r_base = 0.0052 * k, .r_mid = 0.0033 * k, .r_head = 0.0052 * k },
        // MT5: sleek lateral-posterior styloid tuberosity widening smoothly into MTP5!
        .{ .bx = 0.098 * fl, .by = yan * 0.30, .bz = 0.240 * fl, .hx = 0.118 * fl, .hy = 0.0124 * k, .hz = 0.420 * fl, .arch = 0.0030 * k, .hook = 0.0030 * fl, .r_base = 0.0046 * k, .r_mid = 0.0031 * k, .r_head = 0.0045 * k },
    };

    const rs = rob;
    for (mts, 0..) |m, mi| {
        const ctx: RayBoneCtx = .{
            .r_base_u = m.r_base * rs,
            .r_base_v = m.r_base * rs * 1.14,
            .r_mid_u = m.r_mid * rs,
            .r_mid_v = m.r_mid * rs * 1.08,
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
            11,
            10,
            ctx,
        );
    }

    // Medial & Lateral Plantar Hallux Sesamoids nestled beneath 1st Metatarsal Head!
    for ([2]f32{ -0.020 * fl, 0.020 * fl }) |sx_off| {
        const ses_a = Vec3.init(-0.108 * fl + sx_off, 0.0076 * k, 0.502 * fl);
        const ses_b = Vec3.init(-0.108 * fl + sx_off, 0.0076 * k, 0.524 * fl);
        try addRayTube(mesh, f_frame, ses_a, ses_b, 0.0, 0.0, 4, 8, .{
            .r_base_u = 0.0032 * k * rs,
            .r_base_v = 0.0024 * k * rs,
            .r_mid_u = 0.0038 * k * rs,
            .r_mid_v = 0.0028 * k * rs,
            .r_head_u = 0.0032 * k * rs,
            .r_head_v = 0.0024 * k * rs,
        });
    }

    // 13–26. FOURTEEN SNUGLY ARTICULATED TOE PHALANGES (Graceful Compact Natural Alignment!)
    var toe_dist_anchors: [5]Vec3 = undefined;
    // Hallux (Digit 1: Proximal + Distal)
    {
        const gap = 0.0052 * fl;
        const p1_a = Vec3.init(-0.108 * fl, 0.0154 * k, 0.528 * fl);
        const p1_b = Vec3.init(-0.104 * fl, 0.0128 * k, 0.624 * fl);
        try addRayTube(mesh, f_frame, p1_a, p1_b, 0.0014 * k, 0.0, 7, 10, .{
            .r_base_u = 0.0078 * k * rs,
            .r_base_v = 0.0068 * k * rs,
            .r_mid_u = 0.0055 * k * rs,
            .r_mid_v = 0.0048 * k * rs,
            .r_head_u = 0.0070 * k * rs,
            .r_head_v = 0.0058 * k * rs,
        });

        const d1_a = Vec3.init(-0.104 * fl, 0.0120 * k, 0.624 * fl + gap);
        const d1_b = Vec3.init(-0.101 * fl, 0.0104 * k, 0.710 * fl);
        try addRayTube(mesh, f_frame, d1_a, d1_b, 0.0005 * k, 0.0, 6, 10, .{
            .r_base_u = 0.0068 * k * rs,
            .r_base_v = 0.0055 * k * rs,
            .r_mid_u = 0.0051 * k * rs,
            .r_mid_v = 0.0042 * k * rs,
            .r_head_u = 0.0060 * k * rs,
            .r_head_v = 0.0040 * k * rs,
            .is_distal_tuft = true,
        });
        toe_dist_anchors[0] = f_frame.toWorld(Vec3.init(-0.103 * fl, 0.0166 * k, 0.640 * fl));
    }

    // Digits 2, 3, 4, 5 (3 snugly articulated phalanges each = 12 bones, gently converging!)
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
        .{ .x0 = -0.038 * fl, .x1 = -0.037 * fl, .z_start = 0.544 * fl, .len_p = 0.078 * fl, .len_m = 0.044 * fl, .len_d = 0.034 * fl, .r_scale = 0.96 },
        .{ .x0 = 0.019 * fl, .x1 = 0.018 * fl, .z_start = 0.516 * fl, .len_p = 0.073 * fl, .len_m = 0.040 * fl, .len_d = 0.032 * fl, .r_scale = 0.91 },
        .{ .x0 = 0.074 * fl, .x1 = 0.069 * fl, .z_start = 0.476 * fl, .len_p = 0.065 * fl, .len_m = 0.036 * fl, .len_d = 0.030 * fl, .r_scale = 0.85 },
        .{ .x0 = 0.126 * fl, .x1 = 0.113 * fl, .z_start = 0.428 * fl, .len_p = 0.054 * fl, .len_m = 0.030 * fl, .len_d = 0.027 * fl, .r_scale = 0.78 },
    };

    const ip_gap = 0.0046 * fl;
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

        // Proximal phalanx (gentle dorsal arch into PIP joint)
        try addRayTube(
            mesh,
            f_frame,
            Vec3.init(td.x0, 0.0132 * k, z_p0),
            Vec3.init(x_p1, 0.0126 * k, z_p1),
            0.0014 * k,
            0.0,
            6,
            8,
            .{
                .r_base_u = 0.0046 * s,
                .r_base_v = 0.0043 * s,
                .r_mid_u = 0.0032 * s,
                .r_mid_v = 0.0030 * s,
                .r_head_u = 0.0040 * s,
                .r_head_v = 0.0037 * s,
            },
        );
        // Middle phalanx
        try addRayTube(
            mesh,
            f_frame,
            Vec3.init(x_p1, 0.0122 * k, z_m0),
            Vec3.init(x_m1, 0.0106 * k, z_m1),
            0.0005 * k,
            0.0,
            5,
            8,
            .{
                .r_base_u = 0.0039 * s,
                .r_base_v = 0.0036 * s,
                .r_mid_u = 0.0030 * s,
                .r_mid_v = 0.0028 * s,
                .r_head_u = 0.0036 * s,
                .r_head_v = 0.0032 * s,
            },
        );
        // Distal phalanx resting neatly inside toe pad (`y >= 0.0065m`)
        try addRayTube(
            mesh,
            f_frame,
            Vec3.init(x_m1, 0.0102 * k, z_d0),
            Vec3.init(td.x1, 0.0088 * k, z_d1),
            0.0002 * k,
            0.0,
            5,
            8,
            .{
                .r_base_u = 0.0035 * s,
                .r_base_v = 0.0031 * s,
                .r_mid_u = 0.0028 * s,
                .r_mid_v = 0.0025 * s,
                .r_head_u = 0.0033 * s,
                .r_head_v = 0.0024 * s,
                .is_distal_tuft = true,
            },
        );
        toe_dist_anchors[ti + 1] = f_frame.toWorld(Vec3.init(x_m1, 0.0132 * k, z_d0 + 0.006 * fl));
    }

    if (anchors) |anc| {
        const si = ba.sideIdx(side);
        anc.calcaneal_tub[si] = f_frame.toWorld(Vec3.init(0.002 * fl, yan * 0.56, -0.224 * fl));
        anc.calcaneal_med_proc[si] = f_frame.toWorld(Vec3.init(-heel_w * 0.56, 0.0148 * k, -0.158 * fl));
        anc.calcaneal_lat_proc[si] = f_frame.toWorld(Vec3.init(heel_w * 0.60, 0.0152 * k, -0.154 * fl));
        anc.sustentaculum_inf[si] = f_frame.toWorld(Vec3.init(-0.054 * fl, yan * 0.40, 0.014 * fl));
        anc.sinus_tarsi[si] = f_frame.toWorld(Vec3.init(0.042 * fl, yan * 0.56, 0.074 * fl));
        anc.navicular_arch[si] = f_frame.toWorld(Vec3.init(-0.094 * fl, yan * 0.45, 0.198 * fl));
        anc.cuneiform1_med[si] = f_frame.toWorld(Vec3.init(-0.096 * fl, yan * 0.42, 0.280 * fl));
        anc.mt1_base_plantar[si] = f_frame.toWorld(Vec3.init(-0.088 * fl, 0.020 * k, 0.334 * fl));
        anc.metatarsal5_base[si] = f_frame.toWorld(Vec3.init(0.104 * fl, yan * 0.29, 0.238 * fl));
        anc.dorsal_foot_mid[si] = f_frame.toWorld(Vec3.init(0.004 * fl, yan * 0.52, 0.348 * fl));
        anc.ankle_ant[si] = f_frame.toWorld(Vec3.init(-0.004 * fl, yan * 0.88, 0.066 * fl));
        for (mts, 0..) |m, mi| {
            anc.mt_base_dorsal[si][mi] = f_frame.toWorld(Vec3.init(m.bx, m.by + m.r_base * 0.95, m.bz + 0.012 * fl));
            anc.mt_head_dorsal[si][mi] = f_frame.toWorld(Vec3.init(m.hx, m.hy + m.r_head * 0.95, m.hz - 0.006 * fl));
            anc.mt_head_plantar[si][mi] = f_frame.toWorld(Vec3.init(m.hx, @max(m.hy - m.r_head * 0.95, 0.0075 * k), m.hz - 0.008 * fl));
            anc.toe_distal_dorsal[si][mi] = toe_dist_anchors[mi];
        }
        anc.toe_prox_med_hallux[si] = f_frame.toWorld(Vec3.init(-0.120 * fl, 0.0145 * k, 0.542 * fl));
        anc.toe_prox_lat_minimi[si] = f_frame.toWorld(Vec3.init(0.132 * fl, 0.0125 * k, 0.440 * fl));
        anc.hallux_distal_plantar[si] = f_frame.toWorld(Vec3.init(-0.103 * fl, 0.0082 * k, 0.646 * fl));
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

    // 2) Femoral shaft + distal condyles
    const mid_f_b = lerpV(troch_b.add(Vec3.init(-side * 0.012 * k, -0.036 * k, 0)), kn_b.add(Vec3.init(0, 0.015 * k, 0)), 0.5).add(Vec3.init(0, 0, 0.010 * k));
    const fsh_pts = [_]Vec3{
        atlas.pt(b_th, troch_b),
        atlas.pt(b_th, mid_f_b),
        atlas.pt(b_th, kn_b.add(Vec3.init(0, 0.014 * k, -0.004 * k))),
    };
    const fsh_ru = [_]f32{ 0.020 * k, 0.014 * k, kw * 0.95 };
    const fsh_rv = [_]f32{ 0.018 * k, 0.014 * k, 0.026 * k };
    try bs.addBoneProxy(scene, "b_femur_shaft", &fsh_pts, &fsh_ru, &fsh_rv, Vec3.init(0, 0, 1));

    // 3) Patella
    const pat_pts = [_]Vec3{
        atlas.pt(b_shin, pat_b.add(Vec3.init(0, 0.018 * k, 0))),
        atlas.pt(b_shin, pat_b.add(Vec3.init(0, -0.010 * k, 0))),
    };
    const pat_ru = [_]f32{ sp.knee_r * 0.40, sp.knee_r * 0.28 };
    const pat_rv = [_]f32{ sp.knee_r * 0.18, sp.knee_r * 0.15 };
    try bs.addBoneProxy(scene, "b_patella", &pat_pts, &pat_ru, &pat_rv, Vec3.init(0, 0, 1));

    // 4) Tibia
    const tib_pts = [_]Vec3{
        atlas.pt(b_shin, kn_b.add(Vec3.init(0, -0.020 * k, -0.003 * k))),
        atlas.pt(b_shin, tub_b.add(Vec3.init(0, 0, -0.006 * k))),
        atlas.pt(b_shin, lerpV(kn_b, an_b, 0.58)),
        atlas.pt(b_shin, an_b.add(Vec3.init(-side * sp.ankle_rx * 0.15, 0.012 * k, 0))),
    };
    const tib_ru = [_]f32{ kw * 0.92, 0.018 * k, 0.013 * k, sp.ankle_rx * 0.72 };
    const tib_rv = [_]f32{ 0.024 * k, 0.022 * k, 0.016 * k, sp.ankle_rz * 0.50 };
    try bs.addBoneProxy(scene, "b_tibia", &tib_pts, &tib_ru, &tib_rv, Vec3.init(0, 0, 1));

    // 5) Fibula
    const fib_pts = [_]Vec3{
        atlas.pt(b_shin, kn_b.add(Vec3.init(side * kw * 0.85, -0.035 * k, -0.013 * k))),
        atlas.pt(b_shin, lerpV(kn_b, an_b, 0.50).add(Vec3.init(side * (kw * 0.85), 0, -0.010 * k))),
        atlas.pt(b_shin, an_b.add(Vec3.init(side * sp.ankle_rx * 0.84, -0.006 * k, -0.005 * k))),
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
        const pat_b = atlas.lmBind(.patella, side);
        const tub_b = atlas.lmBind(.tibial_tub, side);
        const mmal_b = atlas.lmBind(.med_malleolus, side);

        // --- 1. FEMUR ---
        const v_leg_start = mesh.verts.items.len;
        {
            const dx_troch = (troch_b.x - hip_b.x) * side;
            const shaft_top_b = Vec3.init(
                hip_b.x + side * (dx_troch * 0.74),
                hip_b.y - 0.036 * k,
                hip_b.z - 0.006 * k,
            );
            const knee_mid_b = kn_b.add(Vec3.init(0, 0.015 * k, -0.002 * k));
            const femur_axis = shaft_top_b.sub(knee_mid_b);
            const femur_len = vecLen(femur_axis);
            const f_frame = LocalFrame.make(atlas, b_th, knee_mid_b, femur_axis, Vec3.init(0, 0, 1), side);

            const p_hip_l = f_frame.bindToLocal(hip_b);
            const p_troch_l = f_frame.bindToLocal(troch_b);
            const p_kn_l = f_frame.bindToLocal(kn_b);
            const head_r = 0.0205 * k * (1.0 + 0.05 * sp.sex - 0.06 * sp.stylize_anime);

            const f_ctx: FemurCtx = .{
                .k = k,
                .rob = rob,
                .head_r = head_r,
                .kn_w = kw,
                .kn_r = sp.knee_r,
                .shaft_len = femur_len,
                .p_hip = p_hip_l,
                .p_troch = p_troch_l,
                .p_kn = p_kn_l,
                .w_lat = f_frame.bindDirToLocal(Vec3.init(side, 0, 0)),
                .w_up = f_frame.bindDirToLocal(Vec3.init(0, 1, 0)),
                .w_ant = f_frame.bindDirToLocal(Vec3.init(0, 0, 1)),
            };

            const min_x = @min(p_hip_l.x - head_r - 0.010 * k, -kw * 1.24);
            const max_x = @max(p_troch_l.x + 0.036 * k, kw * 1.24);
            const min_y = -0.040 * k;
            const max_y = @max(p_hip_l.y + head_r, p_troch_l.y + 0.028 * k) + 0.010 * k;
            const min_z = -0.050 * k;
            const max_z = @max(sp.knee_r * 0.68, 0.038 * k);

            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                Vec3.init(min_x, min_y, min_z),
                Vec3.init(max_x, max_y, max_z),
                28,
                68,
                24,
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
                anc.greater_troch[si] = f_frame.toWorld(p_troch_l.add(Vec3.init(0.012 * k * rob, -0.008 * k, -0.002 * k)));
                anc.lesser_troch[si] = f_frame.toWorld(Vec3.init(-0.0160 * k * rob, femur_len - 0.033 * k, -0.0145 * k));
                anc.gluteal_tub[si] = f_frame.toWorld(Vec3.init(0.008 * k, femur_len - 0.072 * k, -0.014 * k));
                anc.fem_med_condyle[si] = f_frame.toWorld(p_kn_l.add(f_ctx.w_lat.mul(-kw * 0.56)).add(f_ctx.w_up.mul(0.022 * k)).add(f_ctx.w_ant.mul(-0.030 * k)));
                anc.fem_lat_condyle[si] = f_frame.toWorld(p_kn_l.add(f_ctx.w_lat.mul(kw * 0.56)).add(f_ctx.w_up.mul(0.022 * k)).add(f_ctx.w_ant.mul(-0.028 * k)));
                anc.fem_med_epi[si] = f_frame.toWorld(p_kn_l.add(f_ctx.w_lat.mul(-kw * 1.00)).add(f_ctx.w_up.mul(0.018 * k)).add(f_ctx.w_ant.mul(-0.004 * k)));
                anc.fem_lat_epi[si] = f_frame.toWorld(p_kn_l.add(f_ctx.w_lat.mul(kw * 0.96)).add(f_ctx.w_up.mul(0.018 * k)).add(f_ctx.w_ant.mul(-0.004 * k)));
                const y_sh0 = 0.020 * k;
                const y_sh1 = femur_len - 0.016 * k;
                for (0..6) |fi| {
                    // 0 = proximal (top of shaft) -> 5 = distal (above condyles)
                    const ts = 0.88 - 0.70 * (@as(f32, @floatFromInt(fi)) / 5.0);
                    const sin_t = @sin(ts * std.math.pi);
                    const scx = (-0.0018 * k) * sin_t + (0.0045 * k) * bs.smoothstep(0.78, 1.0, ts);
                    const scz = (-0.0025 * k) * (1.0 - ts) + (-0.0030 * k) * ts + (0.0132 * k) * sin_t;
                    const py = lerpF(y_sh0, y_sh1, ts);
                    anc.fem_shaft[si][fi] = f_frame.toWorld(Vec3.init(scx, py, scz + 0.012 * k * rob));
                    anc.linea_aspera[si][fi] = f_frame.toWorld(Vec3.init(scx, py, scz - 0.016 * k * rob));
                }
            }
        }

        // --- 2. PATELLA ---
        {
            const pat_origin = pat_b.add(Vec3.init(0, 0.0055 * k, 0.0015 * k));
            const p_frame = LocalFrame.make(atlas, b_sh, pat_origin, Vec3.init(0, 1, 0), Vec3.init(0, 0, 1), side);
            const pw = sp.knee_r * 0.43;
            const ph = sp.knee_r * 0.45;
            const pt = sp.knee_r * 0.19;
            const p_ctx: PatellaCtx = .{ .pw = pw, .ph = ph, .pt = pt };

            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                Vec3.init(-pw * 1.28, -ph * 1.28, -pt * 1.35),
                Vec3.init(pw * 1.28, ph * 1.28, pt * 1.35),
                16,
                18,
                12,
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
                anc.patella_center[si] = p_frame.toWorld(Vec3.init(0, 0, pt * 0.85));
                anc.patella_sup[si] = p_frame.toWorld(Vec3.init(0, ph * 0.92, pt * 0.45));
                anc.patella_inf[si] = p_frame.toWorld(Vec3.init(0, -ph * 0.96, pt * 0.40));
                anc.patella_med[si] = p_frame.toWorld(Vec3.init(-pw * 0.92, 0.002 * k, pt * 0.35));
                anc.patella_lat[si] = p_frame.toWorld(Vec3.init(pw * 0.92, 0.002 * k, pt * 0.35));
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

            const bound_x = @max(kw * 1.24, sp.ankle_rx * 1.15);
            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                Vec3.init(-bound_x, -0.014 * k, -0.040 * k),
                Vec3.init(bound_x, shin_len + 0.008 * k, @max(sp.knee_r * 0.74, 0.040 * k)),
                24,
                64,
                22,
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
                const y_plat = shin_len - 0.0130 * k;
                const tub_c = Vec3.init(0.001 * k, t_ctx.p_tub.y, @max(t_ctx.p_tub.z * 0.78, sp.knee_r * 0.44) + 0.008 * k);
                anc.tibial_tub[si] = t_frame.toWorld(tub_c);
                // Gerdy's Tubercle on anterolateral tibial condyle (exact IT Band insertion!)
                anc.gerdy_tub[si] = t_frame.toWorld(Vec3.init(kw * 0.88, y_plat - 0.016 * k, 0.014 * k));
                // Pes Anserinus on anteromedial proximal tibia (sartorius + gracilis + semitendinosus!)
                anc.pes_anserinus[si] = t_frame.toWorld(Vec3.init(-kw * 0.62, t_ctx.p_tub.y - 0.006 * k, 0.008 * k));
                // Posteromedial tibial condyle (semimembranosus!)
                anc.tibial_med_condyle_post[si] = t_frame.toWorld(Vec3.init(-kw * 0.62, y_plat - 0.014 * k, -0.022 * k));
                anc.med_malleolus[si] = t_frame.toWorld(Vec3.init(-sp.ankle_rx * 0.69, -0.0032 * k, 0.0050 * k));
                anc.malleolar_sulcus_med[si] = t_frame.toWorld(Vec3.init(-sp.ankle_rx * 0.68, 0.0020 * k, -0.0068 * k));
                // Soleal line oblique posterior ridge
                anc.soleal_line[si][0] = t_frame.toWorld(Vec3.init(0.011 * k, y_plat - 0.044 * k, -0.015 * k));
                anc.soleal_line[si][1] = t_frame.toWorld(Vec3.init(0.002 * k, y_plat - 0.078 * k, -0.013 * k));
                anc.soleal_line[si][2] = t_frame.toWorld(Vec3.init(-0.008 * k, y_plat - 0.112 * k, -0.012 * k));
                // Anterior tibial crest & anterolateral tibialis anterior face (proximal -> distal)
                const y0 = 0.028 * k;
                const y1 = y_plat - 0.042 * k;
                for (0..5) |ti| {
                    const tf = 0.90 - 0.78 * (@as(f32, @floatFromInt(ti)) / 4.0);
                    const py = lerpF(y0, y1, tf);
                    anc.tibia_crest[si][ti] = t_frame.toWorld(Vec3.init(0.002 * k, py, 0.017 * k * rob));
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
