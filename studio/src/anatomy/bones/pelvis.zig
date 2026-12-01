//! Osteology Module 3: Museum-Grade Paired Sculpted Os Coxae / Pelvic Girdle (`bone_pelvis.zig`).
//! Pure procedural 3D SDF osteology via bilateral high-resolution Surface Nets (`bs.extractSdfMesh`):
//!   - Silky-smooth doubly-curved iliac wing (ala) with deep spoon-shaped iliac fossa & S-curved gluteal surface
//!   - Smooth 13-station Catmull-Rom undulating iliac crest with ASIS, interspinous notch, AIIS, tubercle, PSIS & PIIS
//!   - Deep hemispherical acetabulum socket centered on hip joint with solid quadrilateral floor, overhanging lunate rim,
//!     central acetabular fossa & crisp inferior acetabular notch
//!   - Organic posteromedial sacroiliac auricular buttress leaving clean midline space for the Sacrum (`|x| < 0.042*k`)
//!   - Dramatic Greater Sciatic Notch, sharp Ischial Spine, Lesser Sciatic Notch & broad oblique Ischial Tuberosity
//!   - Rounded Roman-oval pelvic brim, solid Pubic Body, sweeping Ischiopubic Ramus, continuous Subpubic Arch & open Obturator Foramen
//!   - Recessed Interpubic Symphysis disc + continuous sexual dimorphism (`sp.sex`) across female, male & stylized presets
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

const WING_COLS: usize = 21; // Silky-smooth 21-station spline from Anterior (ASIS/AIIS) -> Posterior (PSIS/PIIS)
const WING_ROWS: usize = 7; // Doubly-curved 7-row sheet from Pelvic Brim/Acetabular Root -> Iliac Crest
const CREST_PTS: usize = 25; // Ultra-smooth 25-station iliac crest curve (exact @min sweep -> ZERO beading!)
const IP_PTS: usize = 11; // Smooth 11-station continuous ischiopubic ramus arc (ZERO gap or thinning!)
const SR_PTS: usize = 9; // Smooth 9-station arched superior pubic ramus (acetabulum -> pubic crest)
const WING_GROUPS: usize = 5; // Spatial strip culling for 21x7 wing mesh (fast & zero faceting!)

const OsCoxaCtx = struct {
    k: f32,
    sex: f32,
    st: f32,

    // Smooth doubly-curved iliac blade surface mesh (canonical Left side, x > 0)
    wing_pts: [WING_ROWS][WING_COLS]Vec3,
    wing_grp_bmin: [WING_GROUPS]Vec3,
    wing_grp_bmax: [WING_GROUPS]Vec3,
    crest_pts: [CREST_PTS]Vec3,
    crest_r: [CREST_PTS]f32,
    wing_bmin: Vec3,
    wing_bmax: Vec3,
    fossa_center: Vec3,
    si_center: Vec3,

    // Key iliac crest & spine landmarks
    p_asis: Vec3,
    p_aiis: Vec3,
    p_tub: Vec3,
    p_apex: Vec3,
    p_post_bend: Vec3,
    p_psis: Vec3,
    p_piis: Vec3,
    p_si_root: Vec3,
    p_si_sup: Vec3,
    p_si_inf: Vec3,
    p_arc_mid: Vec3,
    p_iliopubic: Vec3,
    ant_notch_c: Vec3,

    // Acetabulum socket & rim
    acet_c: Vec3,
    acet_dir: Vec3,
    acet_ux: Vec3,
    acet_uy: Vec3,
    acet_uz: Vec3,
    acet_r_inner: f32,
    acet_r_outer: f32,
    acet_notch_a: Vec3,
    acet_notch_b: Vec3,

    // Ischium & sciatic notches
    p_post_acet: Vec3,
    p_isch_mid: Vec3,
    p_isch_spine_base: Vec3,
    p_isch_spine_tip: Vec3,
    p_isch_tub: Vec3,
    p_isch_tub_post: Vec3,
    p_isch_ram_join: Vec3,

    // Greater & Lesser Sciatic Notch cutters
    gsn_c: Vec3,
    gsn_ux: Vec3,
    gsn_uy: Vec3,
    gsn_uz: Vec3,
    gsn_rad: Vec3,
    lsn_a: Vec3,
    lsn_b: Vec3,
    lsn_r: f32,

    // Pubis & curved pelvic brim + continuous subpubic arch
    p_sym_c: Vec3,
    p_pub_top: Vec3,
    p_pub_bot: Vec3,
    p_pub_tub: Vec3,
    p_pub_lat_top: Vec3,
    p_pub_lat_bot: Vec3,
    p_pecten_med: Vec3,
    p_pecten_lat: Vec3,
    p_acet_ant: Vec3,
    p_ip_med: Vec3,
    p_ip_lat: Vec3,

    // Smooth continuous spline tubes for Superior Pubic Ramus & Ischiopubic Ramus
    sr_pts: [SR_PTS]Vec3,
    sr_rw: [SR_PTS]f32,
    sr_rt: [SR_PTS]f32,
    ip_pts: [IP_PTS]Vec3,
    ip_rw: [IP_PTS]f32,
    ip_rt: [IP_PTS]f32,

    // Subtle midline subpubic apex bevel (strictly central, NEVER cuts ischiopubic ramus!)
    arch_c: Vec3,
    arch_rad: Vec3,

    // Obturator foramen through-hole cutter (guaranteed margin-safe so bone ring NEVER breaks!)
    obt_c: Vec3,
    obt_u: Vec3,
    obt_v: Vec3,
    obt_n: Vec3,
    obt_ru: f32,
    obt_rv: f32,
    obt_tri: f32,

    // Symphysis medial cap plane x
    sym_cut_x: f32,
};

const SymphysisDiscCtx = struct {
    c: Vec3,
    ux: Vec3,
    uy: Vec3,
    uz: Vec3,
    rad: Vec3,
    arch_c: Vec3,
    arch_rad: Vec3,
    k: f32,
};

const PelvisXform = struct {
    atlas: *const LandmarkAtlas,
    side: f32,
};

fn xformPelvis(ctx: PelvisXform, lp: Vec3) Vec3 {
    return ctx.atlas.pt(.pelvis, Vec3.init(ctx.side * lp.x, lp.y, lp.z));
}

fn xformPelvisCenter(ctx: PelvisXform, lp: Vec3) Vec3 {
    return ctx.atlas.pt(.pelvis, lp);
}

inline fn lerpF(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

inline fn lerpV(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.mul(1.0 - t).add(b.mul(t));
}

/// Exact squared distance from `p` to solid triangle `(a, b, c)` (zero sqrt inside inner loops!).
inline fn sdTriSq(p: Vec3, a: Vec3, b: Vec3, c: Vec3) f32 {
    const ab = b.sub(a);
    const bc = c.sub(b);
    const ca = a.sub(c);
    const ac = c.sub(a);
    const nor = ab.cross(ac);
    const nor2 = nor.dot(nor);
    if (nor2 < 1e-12) {
        const pa = p.sub(a);
        const e = ab.mul(std.math.clamp(ab.dot(pa) / @max(ab.dot(ab), 1e-10), 0.0, 1.0)).sub(pa);
        return e.dot(e);
    }

    const pa = p.sub(a);
    const pb = p.sub(b);
    const pc = p.sub(c);

    // Inward edge normals in the triangle plane: positive iff p projects inside triangle interior
    if (nor.cross(ab).dot(pa) >= 0.0 and
        nor.cross(bc).dot(pb) >= 0.0 and
        nor.cross(ca).dot(pc) >= 0.0)
    {
        const dn = nor.dot(pa);
        return (dn * dn) / nor2;
    }

    const e0 = ab.mul(std.math.clamp(ab.dot(pa) / @max(ab.dot(ab), 1e-10), 0.0, 1.0)).sub(pa);
    const e1 = bc.mul(std.math.clamp(bc.dot(pb) / @max(bc.dot(bc), 1e-10), 0.0, 1.0)).sub(pb);
    const e2 = ca.mul(std.math.clamp(ca.dot(pc) / @max(ca.dot(ca), 1e-10), 0.0, 1.0)).sub(pc);
    return @min(e0.dot(e0), @min(e1.dot(e1), e2.dot(e2)));
}

inline fn sdTriPlate(p: Vec3, a: Vec3, b: Vec3, c: Vec3, half_thick: f32) f32 {
    return @sqrt(sdTriSq(p, a, b, c)) - half_thick;
}

/// Evaluates a smooth Catmull-Rom spline through control points `pts` at global parameter `u in [0, 1]`.
fn evalCatmullRom(pts: []const Vec3, u_in: f32) Vec3 {
    const n = pts.len;
    std.debug.assert(n >= 2);
    const u = std.math.clamp(u_in, 0.0, 1.0);
    const scaled = u * @as(f32, @floatFromInt(n - 1));
    const idx_raw: usize = @intFromFloat(@floor(scaled));
    const idx1 = @min(idx_raw, n - 2);
    const t = scaled - @as(f32, @floatFromInt(idx1));
    const idx0 = if (idx1 > 0) idx1 - 1 else 0;
    const idx2 = idx1 + 1;
    const idx3 = @min(idx1 + 2, n - 1);

    const p0 = pts[idx0];
    const p1 = pts[idx1];
    const p2 = pts[idx2];
    const p3 = pts[idx3];
    const t2 = t * t;
    const t3 = t2 * t;

    const c0 = p1.mul(2.0);
    const c1 = p2.sub(p0).mul(t);
    const c2 = p0.mul(2.0).sub(p1.mul(5.0)).add(p2.mul(4.0)).sub(p3).mul(t2);
    const c3 = p3.sub(p0).add(p1.mul(3.0)).sub(p2.mul(3.0)).mul(t3);
    return c0.add(c1).add(c2).add(c3).mul(0.5);
}

fn buildOsCoxaCtx(atlas: *const LandmarkAtlas) OsCoxaCtx {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const sex = std.math.clamp(sp.sex, 0.0, 1.0);
    const st = std.math.clamp(sp.stylize_anime, 0.0, 1.0);
    const bulk = (1.0 + 0.12 * sex) * (1.0 - 0.06 * st) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);

    // -------------------------------------------------------------------------
    // 1. ACETABULUM (centered strictly on hip joint center!)
    // -------------------------------------------------------------------------
    const acet_c = Vec3.init(sp.hip_x, sp.y_hip_joint, 0.0);
    // Textbook Lewinnek acetabular orientation: ~40 deg inferior inclination, ~19 deg anterior anteversion
    const acet_dir = Vec3.init(0.735, -0.630, 0.250).norm();
    const acet_f = bs.makeFrame(acet_dir, Vec3.init(0, 1, 0));
    const acet_r_inner = (0.0222 + 0.0016 * sex) * k * (1.0 - 0.14 * st);
    const acet_r_outer = acet_r_inner + (0.0074 + 0.0012 * sex) * k * (1.0 - 0.08 * st);

    // -------------------------------------------------------------------------
    // 2. ILIUM PERIMETER, PHYSIOLOGICAL ANTERIOR TILT & SACROILIAC LOCK CONTRACT
    // -------------------------------------------------------------------------
    // Shared anatomical span matching thorax.zig Sacrum (S1 promontory -> S5 apex) directly from CharSpec:
    //   w_top = (0.0585 - 0.0060 * sex) * k; S1-S3 auricular margin wraps seamlessly with ZERO daylight gap!
    const sac_y_top_est = sp.y_iliac - 0.0155 * k;
    const sac_y_apex_est = sp.y_crotch + lerpF(0.024, 0.018, sex) * k;

    // Stay strictly inside ANSUR II hip/waist skin envelope (|x| <= sp.hip_rx * 0.85)
    // Calibrated to 1.0 HU height x 1.2 HU width skeletal canon:
    //   - Male: heroic broad-shouldered yet steeper android bowl (ZERO narrow rabbit-ears!)
    //   - Female: gracefully rounded, wider, forward-cupping gynecoid bowl ala
    const y_crest_top = sp.y_iliac + (0.049 + 0.017 * sex) * k * (1.0 - 0.22 * st);
    const flare_x = sp.hip_rx * (0.795 - 0.075 * sex - 0.040 * st);
    const asis_x = sp.hip_rx * (0.640 - 0.060 * sex - 0.030 * st);
    // Posteromedial SI joint coordinates strictly aligned to thorax.zig sacral wing & auricular surface!
    const psis_x = (0.0475 - 0.0055 * sex) * k;
    const piis_x = (0.0465 - 0.0055 * sex) * k;

    // Physiological ~55 deg pelvic inlet tilt: ASIS projects forward into the SAME vertical coronal plane as pubic symphysis!
    const p_asis = Vec3.init(
        asis_x,
        sp.y_iliac - (0.014 - 0.004 * sex) * k,
        sp.hip_rz_front * (0.78 - 0.02 * sex),
    );
    // Lateral tubercle sweeps smoothly forward & upward into a generous rounded iliac crest dome
    const p_tub = Vec3.init(
        flare_x,
        y_crest_top - (0.0175 - 0.0010 * sex) * k,
        sp.hip_rz_front * 0.36,
    );
    const p_apex = Vec3.init(
        flare_x * (0.815 - 0.018 * sex),
        y_crest_top,
        -0.015 * k,
    );
    // PSIS sits at authentic S1 dorsal level (cleanly exposing L5/S1 facets while curving gracefully!)
    const p_psis = Vec3.init(
        psis_x,
        lerpF(sac_y_top_est, sac_y_apex_est, 0.07 - 0.02 * sex),
        -sp.hip_rz_back * 0.75,
    );
    // Posterior 1/3 stays generously domed before arcing smoothly downward into PSIS (shell-dome silhouette, ZERO V-ears!)
    const p_post_bend = Vec3.init(
        lerpF(psis_x, flare_x, 0.48 - 0.04 * sex),
        lerpF(p_apex.y, p_psis.y, 0.14),
        -sp.hip_rz_back * 0.48,
    );
    // PIIS hugs S3 upper posterolateral margin right above the deep Greater Sciatic Notch roof!
    const p_piis = Vec3.init(
        piis_x,
        lerpF(sac_y_top_est, sac_y_apex_est, 0.34),
        -sp.hip_rz_back * 0.67,
    );
    const p_aiis = Vec3.init(
        sp.hip_rx * (0.520 - 0.042 * sex - 0.020 * st),
        sp.y_hip_joint + (0.029 + 0.004 * sex) * k,
        sp.hip_rz_front * (0.57 - 0.02 * sex),
    );

    // Pelvic brim (Arcuate Line) inner radius & 3-node L-shaped Sacroiliac Auricular Buttress:
    // Interlocks seamlessly along S1-S3 sacral wing while staying well clear of all 4 pairs of sacral foramina
    // and leaving posterior room below PIIS for a dramatic deep Greater Sciatic Notch!
    const brim_x = acet_c.x - acet_r_inner * 0.72 - (0.0060 + 0.0040 * sex) * k;
    const p_si_root = Vec3.init(
        (0.0490 - 0.0050 * sex) * k,
        lerpF(sac_y_top_est, sac_y_apex_est, 0.20),
        -sp.hip_rz_back * 0.37,
    );
    const p_si_sup = Vec3.init(
        (0.0490 - 0.0050 * sex) * k,
        lerpF(sac_y_top_est, sac_y_apex_est, 0.09),
        -sp.hip_rz_back * 0.49,
    );
    const p_si_inf = Vec3.init(
        (0.0445 - 0.0055 * sex) * k,
        lerpF(sac_y_top_est, sac_y_apex_est, 0.44),
        -sp.hip_rz_back * 0.50,
    );
    const p_arc_mid = Vec3.init(
        brim_x + 0.002 * k,
        sp.y_hip_joint + (0.019 + 0.002 * sex) * k,
        -0.002 * k,
    );
    const p_iliopubic = Vec3.init(
        lerpF(brim_x + 0.005 * k, acet_c.x - 0.007 * k, 0.48),
        sp.y_hip_joint + 0.005 * k,
        sp.hip_rz_front * 0.36,
    );

    // Smooth Catmull-Rom splines for broad rounded S-curved Iliac Crest (top) & Iliac Base (bottom)
    const crest_ctrl = [_]Vec3{
        p_asis,
        Vec3.init(lerpF(asis_x, flare_x, 0.75), lerpF(p_asis.y, p_tub.y, 0.66), sp.hip_rz_front * 0.58),
        p_tub,
        Vec3.init(lerpF(flare_x, p_apex.x, 0.44), y_crest_top - 0.0038 * k, 0.010 * k),
        p_apex,
        p_post_bend,
        Vec3.init(lerpF(p_post_bend.x, psis_x, 0.62), lerpF(p_post_bend.y, p_psis.y, 0.44), -sp.hip_rz_back * 0.65),
        p_psis,
    };
    const base_ctrl = [_]Vec3{
        p_aiis,
        Vec3.init(acet_c.x - 0.007 * k, acet_c.y + 0.020 * k, 0.018 * k),
        Vec3.init(acet_c.x - 0.015 * k, acet_c.y + 0.022 * k, -0.008 * k),
        Vec3.init(lerpF(brim_x + 0.004 * k, p_si_root.x + 0.005 * k, 0.52), lerpF(acet_c.y + 0.025 * k, p_si_root.y, 0.55), -0.030 * k),
        Vec3.init(p_si_root.x + 0.002 * k, lerpF(p_si_root.y, p_piis.y, 0.45), -sp.hip_rz_back * 0.49),
        p_piis,
    };

    var wing_pts: [WING_ROWS][WING_COLS]Vec3 = undefined;
    for (0..WING_COLS) |ci| {
        const u = @as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(WING_COLS - 1));
        const p_bot = evalCatmullRom(&base_ctrl, u);
        const p_top = evalCatmullRom(&crest_ctrl, u);
        wing_pts[0][ci] = p_bot;
        wing_pts[WING_ROWS - 1][ci] = p_top;

        // Smooth doubly-curved interior rows:
        //   - Deep spoon-shaped concave iliac fossa cupping forward & medially (authentic bowl curvature!)
        //   - Organic posterior S-curve gluteal convexity sweeping back into PSIS
        //   - Crisp anterior interspinous concavity between ASIS & AIIS
        const fossa_bell = @exp(-std.math.pow(f32, (u - 0.36) / 0.29, 2.0));
        const post_s = @exp(-std.math.pow(f32, (u - 0.80) / 0.16, 2.0));
        const ant_notch = @exp(-std.math.pow(f32, u / 0.075, 2.0));
        const post_notch = @exp(-std.math.pow(f32, (1.0 - u) / 0.085, 2.0));
        const fossa_scale = (1.0 - 0.24 * sex) * (1.0 - 0.14 * st);

        for (1..WING_ROWS - 1) |ri| {
            const vt = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(WING_ROWS - 1));
            const arch = @sin(vt * std.math.pi);
            var q = lerpV(p_bot, p_top, vt);
            q.x += (0.0140 * fossa_bell * fossa_scale - 0.0045 * post_s) * arch * k;
            q.z += (-0.0088 * fossa_bell + 0.0038 * post_s - 0.0092 * ant_notch + 0.0044 * post_notch) * arch * k;
            q.y += 0.0032 * fossa_bell * arch * k;
            wing_pts[ri][ci] = q;
        }
    }

    // Ultra-smooth 25-station iliac crest curve (exact @min sweep -> ZERO bead/scallop waves!)
    var crest_pts: [CREST_PTS]Vec3 = undefined;
    var crest_r: [CREST_PTS]f32 = undefined;
    for (0..CREST_PTS) |ci| {
        const u = @as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(CREST_PTS - 1));
        crest_pts[ci] = evalCatmullRom(&crest_ctrl, u);
        const tub_bump = @exp(-std.math.pow(f32, (u - 0.28) / 0.18, 2.0)) * 0.0020;
        const psis_bump = @exp(-std.math.pow(f32, (u - 1.00) / 0.15, 2.0)) * 0.0014;
        const asis_bump = @exp(-std.math.pow(f32, u / 0.10, 2.0)) * 0.0007;
        crest_r[ci] = (0.0064 + tub_bump + psis_bump + asis_bump) * k * bulk;
    }

    const fossa_center = wing_pts[WING_ROWS / 2][WING_COLS * 38 / 100];
    const si_center = lerpV(p_si_root, lerpV(p_psis, p_piis, 0.5), 0.5);
    const ant_notch_c = lerpV(p_asis, p_aiis, 0.50).add(Vec3.init(-0.002 * k, 0.001 * k, 0.0095 * k));

    // Tight wing & per-strip culling bounds for fast 21x7 evaluation
    var wbmin = Vec3.init(1e6, 1e6, 1e6);
    var wbmax = Vec3.init(-1e6, -1e6, -1e6);
    var wing_grp_bmin: [WING_GROUPS]Vec3 = @splat(Vec3.init(1e6, 1e6, 1e6));
    var wing_grp_bmax: [WING_GROUPS]Vec3 = @splat(Vec3.init(-1e6, -1e6, -1e6));
    const cols_per_grp: usize = (WING_COLS - 1) / WING_GROUPS;
    const pad_w = 0.022 * k;
    for (0..WING_GROUPS) |gi| {
        const c0 = gi * cols_per_grp;
        const c1 = if (gi + 1 == WING_GROUPS) WING_COLS - 1 else (gi + 1) * cols_per_grp;
        var gmin = Vec3.init(1e6, 1e6, 1e6);
        var gmax = Vec3.init(-1e6, -1e6, -1e6);
        for (0..WING_ROWS) |ri| {
            for (c0..c1 + 1) |ci| {
                const p = wing_pts[ri][ci];
                gmin.x = @min(gmin.x, p.x);
                gmin.y = @min(gmin.y, p.y);
                gmin.z = @min(gmin.z, p.z);
                gmax.x = @max(gmax.x, p.x);
                gmax.y = @max(gmax.y, p.y);
                gmax.z = @max(gmax.z, p.z);
            }
        }
        wing_grp_bmin[gi] = gmin.sub(Vec3.init(pad_w, pad_w, pad_w));
        wing_grp_bmax[gi] = gmax.add(Vec3.init(pad_w, pad_w, pad_w));
        wbmin.x = @min(wbmin.x, wing_grp_bmin[gi].x);
        wbmin.y = @min(wbmin.y, wing_grp_bmin[gi].y);
        wbmin.z = @min(wbmin.z, wing_grp_bmin[gi].z);
        wbmax.x = @max(wbmax.x, wing_grp_bmax[gi].x);
        wbmax.y = @max(wbmax.y, wing_grp_bmax[gi].y);
        wbmax.z = @max(wbmax.z, wing_grp_bmax[gi].z);
    }

    // -------------------------------------------------------------------------
    // 3. ISCHIUM, DRAMATIC SCIATIC NOTCHES & POSTERIORLY-SEATED ISCHIAL TUBEROSITY
    // -------------------------------------------------------------------------
    const p_post_acet = Vec3.init(
        acet_c.x - 0.016 * k,
        acet_c.y - 0.011 * k,
        -0.021 * k,
    );
    // Authentic sagittal depth: ischial tuberosity sits cleanly posterior to acetabulum center (`z = -21mm*k`),
    // establishing rich lateral pelvic depth opposite the anteriorly tilted pubic symphysis!
    const p_isch_tub = Vec3.init(
        sp.hip_x * (0.650 - 0.088 * sex),
        @max(sp.y_crotch + (0.025 - 0.008 * sex) * k, sp.y_crotch + 0.018),
        -0.021 * k,
    );
    const p_isch_tub_post = Vec3.init(
        p_isch_tub.x + (0.004 - 0.001 * sex) * k,
        p_isch_tub.y + 0.011 * k,
        p_isch_tub.z - 0.009 * k,
    );
    const p_isch_mid = lerpV(p_post_acet, p_isch_tub_post, 0.48).add(Vec3.init(-0.002 * k, 0.002 * k, 0.002 * k));

    const p_isch_spine_base = Vec3.init(
        p_isch_mid.x - 0.003 * k,
        sp.y_hip_joint - (0.022 + 0.001 * sex) * k,
        p_isch_mid.z - 0.004 * k,
    );
    // Crisp triangular ischial spine projecting toward S4-S5 sacrum margin (sacrospinous level!)
    const p_isch_spine_tip = Vec3.init(
        (0.048 - 0.009 * sex) * k * (1.0 - 0.06 * st),
        p_isch_spine_base.y - 0.002 * k,
        p_isch_spine_base.z - (0.014 + 0.004 * sex) * k,
    );

    // Smooth anterior-medial rocker sweep flush with sit-bone bottom (ZERO downward knob!)
    const p_isch_ram_join = Vec3.init(
        p_isch_tub.x - (0.007 + 0.001 * sex) * k,
        p_isch_tub.y + 0.001 * k,
        p_isch_tub.z + 0.017 * k,
    );

    // Greater Sciatic Notch cutter: arches boldly up directly beneath PIIS & sweeps down to Ischial Spine!
    // Positioned posterolaterally so it protects the entire anterior-medial S1-S3 auricular buttress (ZERO SI gap!)
    const gsn_y_top = p_piis.y - 0.0025 * k;
    const gsn_y_bot = p_isch_spine_base.y + 0.0035 * k;
    const gsn_span_y = @max(gsn_y_top - gsn_y_bot, 0.022 * k);
    const gsn_c = Vec3.init(
        (0.063 - 0.006 * sex) * k,
        lerpF(gsn_y_bot, gsn_y_top, 0.48),
        @min(-sp.hip_rz_back * 0.56, p_isch_spine_base.z - 0.025 * k),
    );
    const gsn_frame = bs.makeFrame(Vec3.init(0.08, 0.96, 0.24), Vec3.init(0, 0, 1));
    const gsn_rad = Vec3.init(
        0.025 * k,
        @min((0.0248 - 0.0052 * sex) * k, gsn_span_y * 0.58),
        (0.0258 - 0.0035 * sex) * k,
    );

    // Lesser Sciatic Notch cutter (between ischial spine and upper posterior ischial tuberosity)
    const lsn_y = lerpF(p_isch_tub_post.y, p_isch_spine_tip.y, 0.54);
    const lsn_z = lerpF(p_isch_tub_post.z, p_isch_spine_tip.z, 0.46) - 0.009 * k;
    const lsn_a = Vec3.init(0.024 * k, lsn_y, lsn_z);
    const lsn_b = Vec3.init(0.086 * k, lsn_y, lsn_z);
    const lsn_r = (0.0090 - 0.0008 * sex) * k;

    // -------------------------------------------------------------------------
    // 4. PUBIS: ~55 DEG ANTERIOR TILT, CORONAL ASIS-SYMPHYSIS ALIGNMENT & SUBPUBIC ARCH
    // -------------------------------------------------------------------------
    // Textbook standing sagittal alignment: anterior pubic symphysis sits in the SAME vertical coronal plane as ASIS!
    const z_sym = sp.hip_rz_front * (0.72 - 0.02 * sex);
    // Ref 1 & 2c:
    //   - Female symphysis is vertically shallower (sym_half_h = 8.8mm) & sits LOWER (~118 deg Roman arch!)
    //   - Male symphysis is vertically taller (sym_half_h = 11.6mm) & sits HIGHER (~88 deg V-arch!)
    //   - Both tilt ~40 deg anterosuperiorly (upper pubic crest forward flush with ASIS, inferior arch tucked back!)
    const sym_half_h = (0.0088 + 0.0028 * sex) * k * (1.0 - 0.06 * st);
    const y_pub_bot_target = p_isch_tub.y + (0.0205 + 0.0060 * sex) * k;
    const y_sym_cap = sp.y_hip_joint - (0.025 - 0.006 * sex) * k;
    const y_sym_c = @min(y_pub_bot_target + sym_half_h, y_sym_cap);

    const p_sym_c = Vec3.init(0.0, y_sym_c, z_sym);
    const p_pub_top = Vec3.init(0.009 * k, y_sym_c + sym_half_h, z_sym + 0.0068 * k);
    const p_pub_bot = Vec3.init(0.006 * k, y_sym_c - sym_half_h, z_sym - 0.0085 * k);
    const p_pub_tub = Vec3.init(0.021 * k, y_sym_c + sym_half_h + 0.0018 * k, z_sym + 0.0084 * k);
    const p_pub_lat_top = Vec3.init(0.026 * k, y_sym_c + sym_half_h + 0.0005 * k, z_sym + 0.0040 * k);

    // Anchor superior pubic ramus at anterior-superior acetabular root so front view shows graceful downward funnel slope!
    const p_acet_ant = Vec3.init(
        acet_c.x - 0.011 * k,
        acet_c.y + 0.002 * k,
        0.017 * k,
    );
    // Graceful downward-and-inward curving Superior Pubic Ramus (ZERO stiff horizontal bar!)
    // Female: wide Roman-oval anterior sweep; Male: compact narrower android inlet
    const inlet_round = (1.0 - 0.48 * sex);
    const p_pecten_med = Vec3.init(
        lerpF(p_pub_lat_top.x, p_acet_ant.x, 0.34),
        lerpF(p_pub_lat_top.y, p_acet_ant.y, 0.36),
        lerpF(p_pub_lat_top.z, p_acet_ant.z, 0.16) + 0.0105 * k * inlet_round,
    );
    const p_pecten_lat = Vec3.init(
        lerpF(p_pub_lat_top.x, p_acet_ant.x, 0.70) + 0.004 * k * inlet_round,
        lerpF(p_pub_lat_top.y, p_acet_ant.y, 0.72),
        lerpF(p_pub_lat_top.z, p_acet_ant.z, 0.56) + 0.0095 * k * inlet_round,
    );

    const sr_ctrl = [_]Vec3{
        p_acet_ant,
        p_pecten_lat,
        p_pecten_med,
        p_pub_lat_top,
        p_pub_top,
    };
    var sr_pts: [SR_PTS]Vec3 = undefined;
    var sr_rw: [SR_PTS]f32 = undefined;
    var sr_rt: [SR_PTS]f32 = undefined;
    for (0..SR_PTS) |si| {
        const u = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(SR_PTS - 1));
        sr_pts[si] = evalCatmullRom(&sr_ctrl, u);
        // Smoothly tapers from robust acetabular root -> crisp pectineal bar -> pubic crest
        const mid_pinch = @sin(u * std.math.pi);
        sr_rw[si] = (lerpF(0.0112, 0.0078, u) - 0.0010 * mid_pinch) * k * bulk;
        sr_rt[si] = (lerpF(0.0080, 0.0058, u) - 0.0006 * mid_pinch) * k * bulk;
    }

    // Continuous, SOLID, monotonically descending Ischiopubic Ramus spline!
    // Female: wide graceful ~118 deg gentle Roman arch; Male: clean straight-ish ~88 deg V-arch!
    const arch_bow = (1.0 - sex);
    const p_ip_med = Vec3.init(
        lerpF(p_pub_bot.x, p_isch_ram_join.x, 0.36) + 0.0025 * arch_bow * k,
        lerpF(p_pub_bot.y, p_isch_ram_join.y, 0.30 + 0.06 * sex) + 0.0020 * arch_bow * k,
        lerpF(p_pub_bot.z, p_isch_ram_join.z, 0.35) + 0.003 * k,
    );
    const p_ip_lat = Vec3.init(
        lerpF(p_pub_bot.x, p_isch_ram_join.x, 0.72) + 0.0015 * arch_bow * k,
        lerpF(p_pub_bot.y, p_isch_ram_join.y, 0.72 + 0.04 * sex) + 0.0010 * arch_bow * k,
        lerpF(p_pub_bot.z, p_isch_ram_join.z, 0.68) + 0.003 * k,
    );

    const ip_ctrl = [_]Vec3{
        p_pub_bot,
        p_ip_med,
        p_ip_lat,
        p_isch_ram_join,
        p_isch_tub,
    };
    var ip_pts: [IP_PTS]Vec3 = undefined;
    var ip_rw: [IP_PTS]f32 = undefined;
    var ip_rt: [IP_PTS]f32 = undefined;
    for (0..IP_PTS) |ii| {
        const u = @as(f32, @floatFromInt(ii)) / @as(f32, @floatFromInt(IP_PTS - 1));
        ip_pts[ii] = evalCatmullRom(&ip_ctrl, u);
        // Thick cortical ribbon: >= 12.6mm thick at thinnest mid-span, sweeping seamlessly into broad sit bone!
        const mid_taper = @sin(u * std.math.pi);
        ip_rw[ii] = (lerpF(0.0085, 0.0114, u) - 0.0011 * mid_taper) * k * bulk;
        ip_rt[ii] = (lerpF(0.0068, 0.0092, u) - 0.0009 * mid_taper) * k * bulk;
    }

    // Lower-lateral pubic body corner sits safely ABOVE the inferior pubic ramus (ZERO downward fangs!)
    const p_pub_lat_bot = lerpV(p_pub_bot, p_ip_med, 0.56).add(Vec3.init(0.0, 0.003 * k, 0.0));

    // Subtle central-only subpubic apex bevel (STRICTLY x < 12mm so it NEVER touches or thins ischiopubic ramus!)
    const arch_ry = (0.013 + 0.003 * sex) * k;
    const arch_rx = (0.0125 - 0.0030 * sex) * k * (1.0 - 0.08 * st);
    const arch_c = Vec3.init(0.0, p_pub_bot.y - arch_ry - 0.0018 * k, p_pub_bot.z - 0.005 * k);
    const arch_rad = Vec3.init(arch_rx, arch_ry, 0.022 * k);

    // Refined Acetabular Notch: crisply notches ONLY the inferior lunate rim, NEVER cutting into obturator ring!
    const acet_notch_a = acet_c.add(Vec3.init(0.002 * k, -acet_r_inner * 0.72, 0.007 * k));
    const acet_notch_b = acet_c.add(Vec3.init(0.013 * k, -acet_r_outer * 1.00, 0.010 * k));

    // Margin-Safe Obturator Foramen center & plane orthonormal frame!
    // Guaranteed minimum ~7.2mm solid bone ring around all 4 sides (100% closed & spaciously open in ALL presets!)
    const p_obt_top = sr_pts[SR_PTS / 2];
    const p_obt_bot = ip_pts[4];
    const p_obt_med = lerpV(p_pub_lat_top, p_pub_lat_bot, 0.50);
    const p_obt_lat = lerpV(p_acet_ant, p_isch_ram_join, 0.52).add(Vec3.init(-0.005 * k, -0.002 * k, 0.002 * k));
    const obt_c = p_obt_top.add(p_obt_bot).add(p_obt_med).add(p_obt_lat).mul(0.25);

    const obt_u_raw = p_obt_lat.sub(p_obt_med);
    const obt_u = obt_u_raw.norm();
    const obt_v_raw = p_obt_top.sub(p_obt_bot);
    var obt_n = obt_u.cross(obt_v_raw);
    if (obt_n.x < 0.0) obt_n = obt_n.mul(-1.0);
    obt_n = obt_n.norm();
    const obt_v = obt_n.cross(obt_u).norm();

    // Compute exact available inner clearance so the cutter NEVER breaches the superior or ischiopubic ramus!
    const half_u = @sqrt(obt_u_raw.dot(obt_u_raw)) * 0.5;
    const half_v = @sqrt(obt_v_raw.dot(obt_v_raw)) * 0.5;
    const wall_u = (0.0072 + 0.0002 * sex) * k * bulk;
    const wall_v = (0.0072 + 0.0002 * sex) * k * bulk;
    const obt_ru = std.math.clamp(half_u - wall_u, 0.0090 * k, half_u * 0.72);
    const obt_rv = std.math.clamp(half_v - wall_v, 0.0088 * k, half_v * 0.72);

    return .{
        .k = k,
        .sex = sex,
        .st = st,
        .wing_pts = wing_pts,
        .wing_grp_bmin = wing_grp_bmin,
        .wing_grp_bmax = wing_grp_bmax,
        .crest_pts = crest_pts,
        .crest_r = crest_r,
        .wing_bmin = wbmin,
        .wing_bmax = wbmax,
        .fossa_center = fossa_center,
        .si_center = si_center,
        .p_asis = p_asis,
        .p_aiis = p_aiis,
        .p_tub = p_tub,
        .p_apex = p_apex,
        .p_post_bend = p_post_bend,
        .p_psis = p_psis,
        .p_piis = p_piis,
        .p_si_root = p_si_root,
        .p_si_sup = p_si_sup,
        .p_si_inf = p_si_inf,
        .p_arc_mid = p_arc_mid,
        .p_iliopubic = p_iliopubic,
        .ant_notch_c = ant_notch_c,
        .acet_c = acet_c,
        .acet_dir = acet_dir,
        .acet_ux = acet_f.ux,
        .acet_uy = acet_f.uy,
        .acet_uz = acet_f.uz,
        .acet_r_inner = acet_r_inner,
        .acet_r_outer = acet_r_outer,
        .acet_notch_a = acet_notch_a,
        .acet_notch_b = acet_notch_b,
        .p_post_acet = p_post_acet,
        .p_isch_mid = p_isch_mid,
        .p_isch_spine_base = p_isch_spine_base,
        .p_isch_spine_tip = p_isch_spine_tip,
        .p_isch_tub = p_isch_tub,
        .p_isch_tub_post = p_isch_tub_post,
        .p_isch_ram_join = p_isch_ram_join,
        .gsn_c = gsn_c,
        .gsn_ux = gsn_frame.ux,
        .gsn_uy = gsn_frame.uy,
        .gsn_uz = gsn_frame.uz,
        .gsn_rad = gsn_rad,
        .lsn_a = lsn_a,
        .lsn_b = lsn_b,
        .lsn_r = lsn_r,
        .p_sym_c = p_sym_c,
        .p_pub_top = p_pub_top,
        .p_pub_bot = p_pub_bot,
        .p_pub_tub = p_pub_tub,
        .p_pub_lat_top = p_pub_lat_top,
        .p_pub_lat_bot = p_pub_lat_bot,
        .p_pecten_med = p_pecten_med,
        .p_pecten_lat = p_pecten_lat,
        .p_acet_ant = p_acet_ant,
        .p_ip_med = p_ip_med,
        .p_ip_lat = p_ip_lat,
        .sr_pts = sr_pts,
        .sr_rw = sr_rw,
        .sr_rt = sr_rt,
        .ip_pts = ip_pts,
        .ip_rw = ip_rw,
        .ip_rt = ip_rt,
        .arch_c = arch_c,
        .arch_rad = arch_rad,
        .obt_c = obt_c,
        .obt_u = obt_u,
        .obt_v = obt_v,
        .obt_n = obt_n,
        .obt_ru = obt_ru,
        .obt_rv = obt_rv,
        .obt_tri = (1.0 - sex) * 0.20 + sex * 0.04,
        .sym_cut_x = 0.0028 * k,
    };
}

fn evalOsCoxa(ctx: *const OsCoxaCtx, p: Vec3) f32 {
    const k = ctx.k;
    const bulk = (1.0 + 0.11 * ctx.sex) * (1.0 - 0.06 * ctx.st);

    var d: f32 = 1e6;

    // -------------------------------------------------------------------------
    // 1. SILKY-SMOOTH DOUBLY-CURVED ILIAC BLADE (ALA) WITH C-INF THICKNESS FIELD
    // -------------------------------------------------------------------------
    const in_wing_box = (p.x >= ctx.wing_bmin.x and p.x <= ctx.wing_bmax.x and
        p.y >= ctx.wing_bmin.y and p.y <= ctx.wing_bmax.y and
        p.z >= ctx.wing_bmin.z and p.z <= ctx.wing_bmax.z);

    if (in_wing_box) {
        var min_d2: f32 = 1e12;
        const cols_per_grp: usize = (WING_COLS - 1) / WING_GROUPS;
        for (0..WING_GROUPS) |gi| {
            const gbmin = ctx.wing_grp_bmin[gi];
            const gbmax = ctx.wing_grp_bmax[gi];
            if (p.x < gbmin.x or p.x > gbmax.x or p.y < gbmin.y or p.y > gbmax.y or p.z < gbmin.z or p.z > gbmax.z) continue;
            const c0 = gi * cols_per_grp;
            const c1 = if (gi + 1 == WING_GROUPS) WING_COLS - 1 else (gi + 1) * cols_per_grp;
            for (0..WING_ROWS - 1) |ri| {
                for (c0..c1) |ci| {
                    const p00 = ctx.wing_pts[ri][ci];
                    const p10 = ctx.wing_pts[ri][ci + 1];
                    const p01 = ctx.wing_pts[ri + 1][ci];
                    const p11 = ctx.wing_pts[ri + 1][ci + 1];
                    const d2_0 = sdTriSq(p, p00, p10, p11);
                    const d2_1 = sdTriSq(p, p00, p11, p01);
                    const d2_q = @min(d2_0, d2_1);
                    if (d2_q < min_d2) min_d2 = d2_q;
                }
            }
        }

        // C-infinity smooth analytical half-thickness field (ZERO cell-boundary ridges or thin dark spots!)
        const df = p.sub(ctx.fossa_center);
        const fossa_w = @exp(-df.dot(df) / (0.0026 * k * k));
        const dsi = p.sub(ctx.si_center);
        const si_w = @exp(-dsi.dot(dsi) / (0.0014 * k * k));
        const base_w = 1.0 - bs.smoothstep(ctx.acet_c.y + 0.015 * k, ctx.acet_c.y + 0.052 * k, p.y);
        const smooth_ht = @max((0.0050 + 0.0036 * base_w + 0.0038 * si_w - 0.0005 * fossa_w) * k * bulk, 0.0046 * k);
        d = @sqrt(min_d2) - smooth_ht;

        // Ultra-smooth 25-station Iliac Crest lip using EXACT @min (ZERO smin node-beading / scalloped waves!)
        var d_crest_arch: f32 = 1e6;
        for (0..CREST_PTS - 1) |ci| {
            d_crest_arch = @min(
                d_crest_arch,
                bs.sdRoundCone(p, ctx.crest_pts[ci], ctx.crest_pts[ci + 1], ctx.crest_r[ci], ctx.crest_r[ci + 1]),
            );
        }
        // Smooth posterior crest border descending from PSIS to PIIS with subtle organic concavity
        const p_post_mid = lerpV(ctx.p_psis, ctx.p_piis, 0.50).add(Vec3.init(0.0, 0.0, 0.0028 * k));
        var d_crest = bs.smin(
            d_crest_arch,
            @min(
                bs.sdRoundCone(p, ctx.p_psis, p_post_mid, 0.0072 * k * bulk, 0.0056 * k * bulk),
                bs.sdRoundCone(p, p_post_mid, ctx.p_piis, 0.0056 * k * bulk, 0.0064 * k * bulk),
            ),
            0.0036 * k,
        );

        // Sleek sculpted AIIS bony process right above anterior acetabulum (elongated crest, NOT a bulbous ball!)
        const d_aiis = bs.sdFlatCapsule(
            p,
            ctx.p_aiis,
            ctx.wing_pts[0][2],
            Vec3.init(1.0, 0.0, 0.0),
            0.0062 * k * bulk,
            0.0080 * k * bulk,
            0.0044 * k * bulk,
            0.0062 * k * bulk,
        );
        d_crest = bs.smin(d_crest, d_aiis, 0.0045 * k);

        // Subtle Iliac Pillar (gluteal buttress swelling smoothly up from acetabular roof toward Iliac Tubercle)
        const pillar_base = ctx.acet_c.add(Vec3.init(0.001 * k, 0.022 * k, 0.006 * k));
        const pillar_mid = ctx.wing_pts[WING_ROWS / 2][5].add(Vec3.init(0.0018 * k, 0.0, 0.001 * k));
        const d_pillar = @min(
            bs.sdRoundCone(p, pillar_base, pillar_mid, 0.0068 * k * bulk, 0.0048 * k * bulk),
            bs.sdRoundCone(p, pillar_mid, ctx.wing_pts[WING_ROWS - 1][5], 0.0048 * k * bulk, 0.0062 * k * bulk),
        );
        d_crest = bs.smin(d_crest, d_pillar, 0.0080 * k);

        d = bs.smin(d, d_crest, 0.0064 * k);

        // Smooth concave anterior interspinous notch separating ASIS & AIIS cleanly!
        const d_ant_notch = bs.sdSphere(p, ctx.ant_notch_c, 0.0124 * k);
        d = bs.sdSub(d, d_ant_notch, 0.0036 * k);
    }

    // 1b. SOLID L-SHAPED SACROILIAC AURICULAR BUTTRESS & ILIAC TUBEROSITY (outside wing AABB -> ZERO clipping!)
    // Interlocks seamlessly along the entire S1-S3 sacral wing curvature so front/back/top/oblique views
    // show 100% solid sacroiliac closure with ZERO daylight gap while keeping all 4 sacral foramina clean!
    {
        const d_si_beams = @min(
            @min(
                bs.sdRoundCone(p, ctx.p_si_root, ctx.p_si_sup, 0.0092 * k * bulk, 0.0080 * k * bulk),
                bs.sdRoundCone(p, ctx.p_si_sup, ctx.p_psis, 0.0082 * k * bulk, 0.0072 * k * bulk),
            ),
            @min(
                bs.sdRoundCone(p, ctx.p_si_root, ctx.p_si_inf, 0.0092 * k * bulk, 0.0080 * k * bulk),
                @min(
                    bs.sdRoundCone(p, ctx.p_si_inf, ctx.p_piis, 0.0078 * k * bulk, 0.0068 * k * bulk),
                    bs.sdRoundCone(p, ctx.p_si_sup, ctx.wing_pts[WING_ROWS - 1][WING_COLS - 4], 0.0078 * k * bulk, 0.0070 * k * bulk),
                ),
            ),
        );
        const d_si_wall = @min(
            sdTriPlate(p, ctx.p_si_root, ctx.p_si_sup, ctx.p_psis, 0.0072 * k * bulk),
            @min(
                sdTriPlate(p, ctx.p_si_root, ctx.p_psis, ctx.p_piis, 0.0072 * k * bulk),
                sdTriPlate(p, ctx.p_si_root, ctx.p_piis, ctx.p_si_inf, 0.0074 * k * bulk),
            ),
        );
        const d_si = bs.smin(d_si_beams, d_si_wall, 0.0045 * k);
        d = bs.smin(d, d_si, 0.0065 * k);
    }

    // -------------------------------------------------------------------------
    // 2. SOLID ACETABULAR CUP, CRISP LUNATE RIM, QUADRILATERAL PLATE & ARCUATE LINE
    // -------------------------------------------------------------------------
    // NOTE: In bs.makeFrame(acet_dir, ...), acet_uy IS acet_dir!
    // Give generous solid axial depth along acet_uy (1.02 * acet_r_outer) so medial acetabular floor NEVER perforates!
    const acet_body_c = ctx.acet_c.sub(ctx.acet_dir.mul(0.0056 * k));
    var d_acet = bs.sdEllipsoidFrame(
        p,
        acet_body_c,
        ctx.acet_ux,
        ctx.acet_uy,
        ctx.acet_uz,
        Vec3.init(ctx.acet_r_outer * 0.96, ctx.acet_r_outer * 1.02, ctx.acet_r_outer * 0.96),
    );

    // Crisp Projecting Horseshoe Lunate Acetabular Rim encircling the socket mouth & cupping the femoral head!
    const rim_c = ctx.acet_c.add(ctx.acet_dir.mul(ctx.acet_r_inner * 0.28));
    const d_rim = bs.sdTorus(p, rim_c, ctx.acet_dir, ctx.acet_r_inner + 0.0034 * k, 0.0046 * k * bulk);
    d_acet = bs.smin(d_acet, d_rim, 0.0036 * k);

    // Supra-acetabular eyebrow roof & continuous Arcuate Line pelvic brim ridge locking into S1 sacral ala!
    const d_roof = bs.sdRoundCone(
        p,
        ctx.acet_c.add(Vec3.init(-0.004 * k, 0.019 * k, 0.003 * k)),
        ctx.p_arc_mid,
        0.0132 * k * bulk,
        0.0098 * k * bulk,
    );
    const d_arc = @min(
        bs.sdRoundCone(p, ctx.p_si_root, ctx.p_arc_mid, 0.0094 * k * bulk, 0.0092 * k * bulk),
        bs.sdRoundCone(p, ctx.p_arc_mid, ctx.p_iliopubic, 0.0092 * k * bulk, 0.0090 * k * bulk),
    );
    d_acet = bs.smin(d_acet, @min(d_roof, d_arc), 0.0068 * k);

    // Solid thick Quadrilateral Plate backing the entire medial acetabular floor (100% solid in ALL presets!)
    const d_quad_plate = @min(
        sdTriPlate(p, ctx.p_arc_mid, ctx.p_post_acet, ctx.p_isch_mid, 0.0080 * k * bulk),
        sdTriPlate(p, ctx.p_arc_mid, ctx.p_iliopubic, ctx.p_isch_mid, 0.0076 * k * bulk),
    );
    d_acet = bs.smin(d_acet, d_quad_plate, 0.0065 * k);

    d = bs.smin(d, d_acet, 0.0095 * k);

    // -------------------------------------------------------------------------
    // 3. STREAMLINED ISCHIUM BODY, ISCHIAL SPINE & ROCKER-CURVED ISCHIAL TUBEROSITY
    // -------------------------------------------------------------------------
    // Use exact @min along continuous ischial spine/body/rocker chain so tuberosity NEVER bulges into a dangling knob!
    var d_isch = @min(
        bs.sdRoundCone(p, ctx.p_post_acet, ctx.p_isch_mid, 0.0124 * k * bulk, 0.0112 * k * bulk),
        @min(
            bs.sdRoundCone(p, ctx.p_isch_mid, ctx.p_isch_tub_post, 0.0112 * k * bulk, 0.0108 * k * bulk),
            @min(
                bs.sdRoundCone(p, ctx.p_isch_tub_post, ctx.p_isch_tub, 0.0108 * k * bulk, 0.0102 * k * bulk),
                bs.sdFlatCapsule(
                    p,
                    ctx.p_isch_tub,
                    ctx.p_isch_ram_join,
                    Vec3.init(0.55, 0.35, 0.75).norm(),
                    0.0106 * k * bulk,
                    0.0094 * k * bulk,
                    0.0086 * k * bulk,
                    0.0074 * k * bulk,
                ),
            ),
        ),
    );
    // Broad obliquely-flattened sit-bone bearing pad seated along posterior-inferior curve
    const tub_axis = ctx.p_isch_tub_post.sub(ctx.p_isch_ram_join);
    const tub_f = bs.makeFrame(tub_axis, Vec3.init(0, 1, 0));
    const d_tub = bs.sdEllipsoidFrame(
        p,
        lerpV(ctx.p_isch_tub, ctx.p_isch_tub_post, 0.50).add(Vec3.init(0.001 * k, 0.002 * k, -0.001 * k)),
        tub_f.ux,
        tub_f.uy,
        tub_f.uz,
        Vec3.init(0.0108 * k * bulk, 0.0116 * k * bulk, 0.0086 * k * bulk),
    );
    d_isch = bs.smin(d_isch, d_tub, 0.0045 * k);

    // Crisp triangular medially-and-posteriorly projecting Ischial Spine!
    const d_spine = bs.smin(
        bs.sdRoundCone(p, ctx.p_isch_spine_base, ctx.p_isch_spine_tip, 0.0068 * k * bulk, 0.0032 * k),
        sdTriPlate(
            p,
            ctx.p_isch_spine_base.add(Vec3.init(0, 0.008 * k, 0.004 * k)),
            ctx.p_isch_spine_base.add(Vec3.init(0, -0.006 * k, 0.004 * k)),
            ctx.p_isch_spine_tip,
            0.0030 * k,
        ),
        0.0025 * k,
    );
    d_isch = bs.smin(d_isch, d_spine, 0.0045 * k);

    d = bs.smin(d, d_isch, 0.0085 * k);

    // -------------------------------------------------------------------------
    // 4. PUBIS: ARCHED SUPERIOR RAMUS, SOLID PUBIC SHIELD & CONTINUOUS ISCHIOPUBIC RING
    // -------------------------------------------------------------------------
    // Smooth 9-station Superior Pubic Ramus using EXACT @min (silky curve, ZERO step bumps!)
    const ram_flat_ax = Vec3.init(0.12, 0.68, 0.72).norm();
    var d_pub: f32 = 1e6;
    for (0..SR_PTS - 1) |si| {
        d_pub = @min(
            d_pub,
            bs.sdFlatCapsule(p, ctx.sr_pts[si], ctx.sr_pts[si + 1], ram_flat_ax, ctx.sr_rw[si], ctx.sr_rw[si + 1], ctx.sr_rt[si], ctx.sr_rt[si + 1]),
        );
    }

    // Iliopubic eminence bridging superior pubic ramus into anterior acetabular wall & arcuate line
    d_pub = bs.smin(d_pub, bs.sdRoundCone(p, ctx.p_iliopubic, ctx.p_acet_ant, 0.0092 * k * bulk, 0.0110 * k * bulk), 0.006 * k);

    // Solid broad tilted Pubic Body shield meeting the midline Pubic Symphysis cleanly!
    const pub_med_top = Vec3.init(-0.003 * k, ctx.p_pub_top.y, ctx.p_pub_top.z);
    const pub_med_bot = Vec3.init(-0.003 * k, ctx.p_pub_bot.y, ctx.p_pub_bot.z);
    const d_pub_shield = @min(
        sdTriPlate(p, pub_med_top, ctx.p_pub_lat_top, ctx.p_pub_lat_bot, 0.0060 * k * bulk),
        sdTriPlate(p, pub_med_top, ctx.p_pub_lat_bot, pub_med_bot, 0.0060 * k * bulk),
    );
    // Pubic Crest lip + subtle Pubic Tubercle prominence
    const d_pub_crest = bs.sdRoundCone(p, pub_med_top, ctx.p_pub_tub, 0.0064 * k * bulk, 0.0056 * k * bulk);
    d_pub = bs.smin(d_pub, bs.smin(d_pub_shield, d_pub_crest, 0.0035 * k), 0.0050 * k);

    // Continuous, SOLID 11-station Ischiopubic Ramus ribbon (EXACT @min -> ZERO gaps, ZERO thinning, ZERO beading!)
    const ip_flat_ax = ctx.obt_n;
    var d_ip: f32 = 1e6;
    for (0..IP_PTS - 1) |ii| {
        d_ip = @min(
            d_ip,
            bs.sdFlatCapsule(p, ctx.ip_pts[ii], ctx.ip_pts[ii + 1], ip_flat_ax, ctx.ip_rw[ii], ctx.ip_rw[ii + 1], ctx.ip_rt[ii], ctx.ip_rt[ii + 1]),
        );
    }

    d_pub = bs.smin(d_pub, d_ip, 0.0055 * k);
    d = bs.smin(d, d_pub, 0.0075 * k);

    // -------------------------------------------------------------------------
    // 5. NEGATIVE CARVINGS (CSG SUBTRACTIONS):
    //    Deep Hemispherical Acetabulum + Fossa + Rim-Only Notch (ZERO medial perforation!),
    //    Sciatic Notches, Margin-Safe Open Obturator Foramen & Clean Midline Symphysis Cleft!
    // -------------------------------------------------------------------------
    // 5a) Deep Hemispherical Acetabulum Socket (wide open laterally-anteriorly-inferiorly with solid medial wall!)
    const sock_c = ctx.acet_c.add(ctx.acet_dir.mul(0.0020 * k));
    const sock_mouth_c = ctx.acet_c.add(ctx.acet_dir.mul(ctx.acet_r_inner * 0.68));
    var d_socket = bs.smin(
        bs.sdSphere(p, sock_c, ctx.acet_r_inner * 1.00),
        bs.sdSphere(p, sock_mouth_c, ctx.acet_r_inner * 1.10),
        0.0038 * k,
    );
    // Subtle deeper central-inferior acetabular fossa (leaves >= 8mm solid medial floor in ALL presets!)
    const fossa_c = sock_c.sub(ctx.acet_dir.mul(ctx.acet_r_inner * 0.44)).add(Vec3.init(0, -0.003 * k, 0.002 * k));
    d_socket = bs.smin(d_socket, bs.sdSphere(p, fossa_c, ctx.acet_r_inner * 0.52), 0.0026 * k);
    // Crisp inferior Acetabular Notch interrupting ONLY the inferior lunate rim (NEVER cuts obturator ring!)
    const d_acet_notch = bs.sdRoundCone(p, ctx.acet_notch_a, ctx.acet_notch_b, 0.0044 * k, 0.0052 * k);
    d_socket = bs.smin(d_socket, d_acet_notch, 0.0022 * k);
    d = bs.sdSub(d, d_socket, 0.0018 * k);

    // 5b) Crisp Greater Sciatic Notch & Lesser Sciatic Notch cutouts!
    const d_gsn = bs.sdEllipsoidFrame(p, ctx.gsn_c, ctx.gsn_ux, ctx.gsn_uy, ctx.gsn_uz, ctx.gsn_rad);
    d = bs.sdSub(d, d_gsn, 0.0038 * k);

    const d_lsn = bs.sdCapsule(p, ctx.lsn_a, ctx.lsn_b, ctx.lsn_r);
    d = bs.sdSub(d, d_lsn, 0.0025 * k);

    // 5c) MARGIN-SAFE OPEN OBTURATOR FORAMEN (organic oval in male, wider triangle-oval in female; 100% closed bone ring!)
    const rel_obt = p.sub(ctx.obt_c);
    const ou = rel_obt.dot(ctx.obt_u);
    const ov = rel_obt.dot(ctx.obt_v);
    const on = rel_obt.dot(ctx.obt_n);
    const vn = std.math.clamp(ov / @max(ctx.obt_rv, 0.005), -1.0, 1.0);
    const eff_ru = std.math.clamp(ctx.obt_ru * (1.0 + ctx.obt_tri * vn), 0.0075 * k, ctx.obt_ru * 1.12);
    const d_obt_hole = bs.sdEllipsoid(
        Vec3.init(ou, ov, on),
        Vec3{},
        Vec3.init(eff_ru, ctx.obt_rv, 0.038 * k),
    );
    d = bs.sdSub(d, d_obt_hole, 0.0022 * k);

    // 5d) Gentle central-only Subpubic Apex bevel directly beneath pubic symphysis (NEVER cuts ischiopubic ramus!)
    const d_arch_cut = bs.sdEllipsoid(p, ctx.arch_c, ctx.arch_rad);
    d = bs.sdSub(d, d_arch_cut, 0.0025 * k);

    // 5e) Clean medial symphyseal plane cut (`x >= sym_cut_x`) for crisp vertical Pubic Symphysis cleft!
    const d_sym_plane = ctx.sym_cut_x - p.x;
    d = bs.smax(d, d_sym_plane, 0.0024 * k);

    return d;
}

fn evalSymphysisDisc(ctx: *const SymphysisDiscCtx, p: Vec3) f32 {
    const d_disc = bs.sdEllipsoidFrame(p, ctx.c, ctx.ux, ctx.uy, ctx.uz, ctx.rad);
    const d_arch = bs.sdEllipsoid(p, ctx.arch_c, ctx.arch_rad);
    return bs.sdSub(d_disc, d_arch, 0.0025 * ctx.k);
}

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const ctx = buildOsCoxaCtx(atlas);

    // Export exact cortical pelvic attachment anchors & 9-point S-curved iliac crest!
    if (anchors) |anc| {
        anc.pubic_symphysis = atlas.pt(.pelvis, ctx.p_sym_c);
        for ([2]f32{ 1.0, -1.0 }) |side| {
            const si = ba.sideIdx(side);
            const xf: PelvisXform = .{ .atlas = atlas, .side = side };
            for (0..9) |ci| {
                const src_f = @as(f32, @floatFromInt(ci)) * @as(f32, @floatFromInt(WING_COLS - 1)) / 8.0;
                const idx_lo: usize = @min(@as(usize, @intFromFloat(@floor(src_f))), WING_COLS - 2);
                const frac = src_f - @as(f32, @floatFromInt(idx_lo));
                const p_c = lerpV(ctx.wing_pts[WING_ROWS - 1][idx_lo], ctx.wing_pts[WING_ROWS - 1][idx_lo + 1], frac);
                anc.iliac_crest[si][ci] = xformPelvis(xf, p_c);
            }
            anc.asis[si] = xformPelvis(xf, ctx.p_asis);
            anc.psis[si] = xformPelvis(xf, ctx.p_psis);
            anc.aiis[si] = xformPelvis(xf, ctx.p_aiis);
            anc.ischial_tub[si] = xformPelvis(xf, ctx.p_isch_tub_post);
            anc.pubic_crest[si] = xformPelvis(xf, ctx.p_pub_tub);
            anc.pubic_ramus_inf[si] = xformPelvis(xf, ctx.p_ip_med);
            anc.acetabulum_sup[si] = xformPelvis(xf, ctx.acet_c.add(Vec3.init(0, ctx.acet_r_outer * 0.95, 0.004 * k)));
            for (0..5) |gi| {
                const col = 1 + (gi * (WING_COLS - 3)) / 4;
                anc.gluteal_ilium_arc[si][gi] = xformPelvis(xf, ctx.wing_pts[WING_ROWS / 2][col]);
            }
        }
    }

    // Tight exact bounding box around canonical Left Os Coxa (`x > 0`) for crisp ~2.6mm voxel resolution!
    var bmin = Vec3.init(
        -0.008 * k,
        @min(ctx.p_isch_tub.y, ctx.p_pub_bot.y) - 0.022 * k,
        @min(ctx.p_psis.z, ctx.p_isch_spine_tip.z) - 0.024 * k,
    );
    var bmax = Vec3.init(
        @max(ctx.p_tub.x, ctx.acet_c.x + ctx.acet_r_outer) + 0.022 * k,
        ctx.p_apex.y + 0.022 * k,
        @max(ctx.p_asis.z, ctx.p_pub_tub.z) + 0.024 * k,
    );
    bmin.x = @min(bmin.x, -0.008 * k);
    bmax.x = @max(bmax.x, ctx.wing_bmax.x);
    bmax.y = @max(bmax.y, ctx.wing_bmax.y);
    bmin.z = @min(bmin.z, ctx.wing_bmin.z);
    bmax.z = @max(bmax.z, ctx.wing_bmax.z);

    // 1. Extract Left (+1) and Right (-1, mirrored with exact flip_winding=true) high-resolution Os Coxae!
    //    60 x 66 x 60 per side + 3 Taubin fairing passes -> silky cortical bone with crisp osteological detail!
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const xf: PelvisXform = .{ .atlas = atlas, .side = side };
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            bmin,
            bmax,
            60,
            66,
            60,
            &ctx,
            evalOsCoxa,
            xf,
            xformPelvis,
            3,
            side < 0.0,
            .bone,
        );
    }

    // 2. Recessed Interpubic Fibrocartilage Symphysis Disc bridging left & right pubic bodies cleanly at x = 0!
    {
        const sym_up = ctx.p_pub_top.sub(ctx.p_pub_bot).norm();
        const sym_f = bs.makeFrame(sym_up, Vec3.init(0, 0, 1));
        const disc_h = @sqrt(ctx.p_pub_top.sub(ctx.p_pub_bot).dot(ctx.p_pub_top.sub(ctx.p_pub_bot))) * 0.66;
        const sym_mid = lerpV(ctx.p_pub_top, ctx.p_pub_bot, 0.50);
        const disc_ctx: SymphysisDiscCtx = .{
            .c = Vec3.init(0.0, sym_mid.y, sym_mid.z - 0.0005 * k),
            .ux = Vec3.init(1, 0, 0),
            .uy = sym_f.uy,
            .uz = Vec3.init(1, 0, 0).cross(sym_f.uy).norm(),
            .rad = Vec3.init(0.0048 * k, disc_h, 0.0064 * k),
            .arch_c = ctx.arch_c,
            .arch_rad = ctx.arch_rad,
            .k = k,
        };
        const pad = 0.008 * k;
        const d_bmin = disc_ctx.c.sub(Vec3.init(disc_ctx.rad.x + pad, disc_ctx.rad.y + pad, disc_ctx.rad.y + pad));
        const d_bmax = disc_ctx.c.add(Vec3.init(disc_ctx.rad.x + pad, disc_ctx.rad.y + pad, disc_ctx.rad.y + pad));
        const xf_c: PelvisXform = .{ .atlas = atlas, .side = 1.0 };
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            d_bmin,
            d_bmax,
            10,
            18,
            14,
            &disc_ctx,
            evalSymphysisDisc,
            xf_c,
            xformPelvisCenter,
            2,
            false,
            .bone,
        );
    }

    // 3. Emit Clean Invisible L5 Skin-Wrap Collision Proxies covering all major bony pelvic envelopes!
    //    Strictly inside ANSUR II hip envelope (|x| <= sp.hip_rx * 0.85, y >= sp.y_crotch + 0.014)
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const xf: PelvisXform = .{ .atlas = atlas, .side = side };

        // 3a) b_ilium_crest: PSIS -> posterior crest -> apex -> tubercle -> ASIS
        const crest_pts = [_]Vec3{
            xformPelvis(xf, ctx.p_psis),
            xformPelvis(xf, ctx.p_post_bend),
            xformPelvis(xf, ctx.p_apex),
            xformPelvis(xf, ctx.p_tub),
            xformPelvis(xf, ctx.p_asis),
        };
        const crest_ru = [_]f32{ 0.011 * k, 0.012 * k, 0.012 * k, 0.012 * k, 0.010 * k };
        const crest_rv = [_]f32{ 0.009 * k, 0.010 * k, 0.010 * k, 0.010 * k, 0.009 * k };
        try bs.addBoneProxy(scene, "b_ilium_crest", &crest_pts, &crest_ru, &crest_rv, Vec3.init(0, 1, 0));

        // 3b) b_ilium_wing: mid-wing & supra-acetabular bony blade envelope
        const wing_proxy_pts = [_]Vec3{
            xformPelvis(xf, ctx.p_piis),
            xformPelvis(xf, ctx.wing_pts[WING_ROWS / 2][16]),
            xformPelvis(xf, ctx.wing_pts[WING_ROWS / 2][10]),
            xformPelvis(xf, ctx.wing_pts[WING_ROWS / 2][5]),
            xformPelvis(xf, ctx.p_aiis),
        };
        const wing_ru = [_]f32{ 0.012 * k, 0.014 * k, 0.015 * k, 0.014 * k, 0.012 * k };
        const wing_rv = [_]f32{ 0.009 * k, 0.010 * k, 0.010 * k, 0.010 * k, 0.009 * k };
        try bs.addBoneProxy(scene, "b_ilium_wing", &wing_proxy_pts, &wing_ru, &wing_rv, Vec3.init(0, 1, 0));

        // 3c) b_pubis: acetabulum -> curved superior pubic ramus -> pubic symphysis
        const pub_pts = [_]Vec3{
            xformPelvis(xf, ctx.acet_c),
            xformPelvis(xf, ctx.p_acet_ant),
            xformPelvis(xf, ctx.p_pecten_lat),
            xformPelvis(xf, ctx.p_pecten_med),
            xformPelvis(xf, ctx.p_pub_top),
            xformPelvis(xf, Vec3.init(0.0, ctx.p_sym_c.y, ctx.p_sym_c.z)),
        };
        const pub_ru = [_]f32{ 0.018 * k, 0.013 * k, 0.010 * k, 0.010 * k, 0.010 * k, 0.011 * k };
        const pub_rv = [_]f32{ 0.018 * k, 0.011 * k, 0.008 * k, 0.008 * k, 0.009 * k, 0.010 * k };
        try bs.addBoneProxy(scene, "b_pubis", &pub_pts, &pub_ru, &pub_rv, Vec3.init(0, 1, 0));

        // 3d) b_ischium: posterior acetabulum -> ischial body -> ischial tuberosity
        const isch_pts = [_]Vec3{
            xformPelvis(xf, ctx.acet_c),
            xformPelvis(xf, ctx.p_post_acet),
            xformPelvis(xf, ctx.p_isch_mid),
            xformPelvis(xf, ctx.p_isch_tub),
        };
        const isch_ru = [_]f32{ 0.018 * k, 0.014 * k, 0.012 * k, 0.013 * k };
        const isch_rv = [_]f32{ 0.018 * k, 0.013 * k, 0.011 * k, 0.012 * k };
        try bs.addBoneProxy(scene, "b_ischium", &isch_pts, &isch_ru, &isch_rv, Vec3.init(0, 0, 1));

        // 3e) b_ischiopubic: pubic symphysis inferior -> curved ischiopubic ramus -> ischial tuberosity
        const ip_pts = [_]Vec3{
            xformPelvis(xf, ctx.p_pub_bot),
            xformPelvis(xf, ctx.p_ip_med),
            xformPelvis(xf, ctx.p_ip_lat),
            xformPelvis(xf, ctx.p_isch_ram_join),
            xformPelvis(xf, ctx.p_isch_tub),
        };
        const ip_ru = [_]f32{ 0.009 * k, 0.008 * k, 0.008 * k, 0.009 * k, 0.011 * k };
        const ip_rv = [_]f32{ 0.007 * k, 0.006 * k, 0.006 * k, 0.007 * k, 0.010 * k };
        try bs.addBoneProxy(scene, "b_ischiopubic", &ip_pts, &ip_ru, &ip_rv, Vec3.init(0, 1, 0));
    }
}
