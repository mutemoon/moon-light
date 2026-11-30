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

const WING_COLS: usize = 13; // Ultra-smooth 13-station spline from Anterior (ASIS/AIIS) -> Posterior (PSIS/PIIS)
const WING_ROWS: usize = 5; // Smooth 5-row doubly-curved sheet from Pelvic Brim/Acetabular Root -> Iliac Crest

const OsCoxaCtx = struct {
    k: f32,
    sex: f32,
    st: f32,

    // Smooth doubly-curved iliac blade surface mesh (canonical Left side, x > 0)
    wing_pts: [WING_ROWS][WING_COLS]Vec3,
    crest_r: [WING_COLS]f32,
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

    // Pubis & curved pelvic brim + subpubic arch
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

    // Subpubic arch smooth cutter centered on midline
    arch_c: Vec3,
    arch_rad: Vec3,

    // Obturator foramen through-hole cutter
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
    // Textbook acetabular orientation: ~36 deg inferior inclination, ~18 deg anterior anteversion
    const acet_dir = Vec3.init(0.766, -0.588, 0.258).norm();
    const acet_f = bs.makeFrame(acet_dir, Vec3.init(0, 1, 0));
    const acet_r_inner = (0.0226 + 0.0018 * sex) * k * (1.0 - 0.14 * st);
    const acet_r_outer = acet_r_inner + (0.0086 + 0.0014 * sex) * k * (1.0 - 0.08 * st);

    // -------------------------------------------------------------------------
    // 2. ILIUM PERIMETER & GRACEFUL ROUNDED DOME S-CURVED ILIAC CREST
    // -------------------------------------------------------------------------
    // Stay strictly inside ANSUR II hip/waist skin envelope (|x| <= sp.hip_rx * 0.86)
    const y_crest_top = sp.y_iliac + (0.039 + 0.017 * sex) * k * (1.0 - 0.36 * st);

    // Female: gracefully rounded wide butterfly wing; Male: taller, steeper, narrower wing
    const flare_x = sp.hip_rx * (0.785 - 0.072 * sex - 0.042 * st);
    const asis_x = sp.hip_rx * (0.640 - 0.058 * sex - 0.030 * st);
    // Organic sacroiliac margin sits naturally at x >= 0.052*k so medial surface clears Sacrum (|x| < 0.042*k) cleanly!
    const psis_x = (0.052 - 0.002 * sex) * k;

    const p_asis = Vec3.init(
        asis_x,
        sp.y_iliac - (0.010 - 0.006 * sex) * k,
        sp.hip_rz_front * (0.70 - 0.03 * sex),
    );
    const p_tub = Vec3.init(
        flare_x,
        y_crest_top - 0.014 * k,
        sp.hip_rz_front * 0.30,
    );
    const p_apex = Vec3.init(
        flare_x * 0.90,
        y_crest_top,
        -0.014 * k,
    );
    const p_post_bend = Vec3.init(
        sp.hip_rx * (0.58 - 0.050 * sex),
        y_crest_top - 0.006 * k,
        -sp.hip_rz_back * 0.44,
    );
    const p_psis = Vec3.init(
        psis_x,
        sp.y_iliac + (0.008 + 0.012 * sex) * k,
        -sp.hip_rz_back * 0.68,
    );
    const p_piis = Vec3.init(
        psis_x + 0.001 * k,
        sp.y_hip_joint + (0.028 + 0.007 * sex) * k,
        -sp.hip_rz_back * 0.62,
    );
    const p_aiis = Vec3.init(
        sp.hip_rx * (0.53 - 0.040 * sex - 0.02 * st),
        sp.y_hip_joint + (0.029 + 0.004 * sex) * k,
        sp.hip_rz_front * 0.44,
    );

    // Pelvic brim (Arcuate Line) inner radius: broad transverse oval in female, narrower heart in male
    const brim_x = acet_c.x - acet_r_inner * 0.72 - (0.0082 + 0.0010 * sex) * k;
    const p_si_root = Vec3.init(
        (0.052 - 0.003 * sex) * k,
        sp.y_hip_joint + (0.033 + 0.006 * sex) * k,
        -sp.hip_rz_back * 0.36,
    );
    const p_arc_mid = Vec3.init(
        brim_x + 0.002 * k,
        sp.y_hip_joint + 0.020 * k,
        -0.003 * k,
    );
    const p_iliopubic = Vec3.init(
        lerpF(brim_x + 0.005 * k, acet_c.x - 0.007 * k, 0.48),
        sp.y_hip_joint + 0.006 * k,
        sp.hip_rz_front * 0.32,
    );

    // Smooth Catmull-Rom splines for rounded arched Iliac Crest (top) & Iliac Base (bottom)
    const crest_ctrl = [_]Vec3{
        p_asis,
        Vec3.init(lerpF(asis_x, flare_x, 0.72), lerpF(p_asis.y, p_tub.y, 0.56), sp.hip_rz_front * 0.52),
        p_tub,
        Vec3.init(flare_x * 0.96, y_crest_top - 0.003 * k, 0.008 * k),
        p_apex,
        p_post_bend,
        Vec3.init(lerpF(p_post_bend.x, psis_x, 0.60), lerpF(p_post_bend.y, p_psis.y, 0.46), -sp.hip_rz_back * 0.60),
        p_psis,
    };
    const base_ctrl = [_]Vec3{
        p_aiis,
        Vec3.init(acet_c.x - 0.007 * k, acet_c.y + 0.020 * k, 0.017 * k),
        Vec3.init(acet_c.x - 0.015 * k, acet_c.y + 0.023 * k, -0.008 * k),
        Vec3.init(lerpF(brim_x + 0.006 * k, p_si_root.x + 0.008 * k, 0.50), acet_c.y + 0.029 * k, -0.028 * k),
        Vec3.init(p_si_root.x + 0.004 * k, p_si_root.y + 0.005 * k, -sp.hip_rz_back * 0.48),
        p_piis,
    };

    var wing_pts: [WING_ROWS][WING_COLS]Vec3 = undefined;
    var crest_r: [WING_COLS]f32 = undefined;

    for (0..WING_COLS) |ci| {
        const u = @as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(WING_COLS - 1));
        const p_bot = evalCatmullRom(&base_ctrl, u);
        const p_top = evalCatmullRom(&crest_ctrl, u);
        wing_pts[0][ci] = p_bot;
        wing_pts[WING_ROWS - 1][ci] = p_top;

        // Smooth continuous iliac crest lip thickness: bold at tubercle & PSIS, sleek continuous arch in between!
        const tub_bump = @exp(-std.math.pow(f32, (u - 0.27) / 0.16, 2.0)) * 0.0020;
        const psis_bump = @exp(-std.math.pow(f32, (u - 1.00) / 0.16, 2.0)) * 0.0016;
        const asis_bump = @exp(-std.math.pow(f32, u / 0.10, 2.0)) * 0.0007;
        crest_r[ci] = (0.0062 + tub_bump + psis_bump + asis_bump) * k * bulk;

        // Smooth doubly-curved interior rows (row 1, 2, 3):
        //   - Deep graceful spoon-shaped concave iliac fossa facing anteromedially
        //   - Gentle reverse S-curve posteriorly on the gluteal surface
        //   - Crisp anterior interspinous concavity between ASIS & AIIS
        const fossa_bell = @exp(-std.math.pow(f32, (u - 0.37) / 0.25, 2.0));
        const post_s = @exp(-std.math.pow(f32, (u - 0.80) / 0.16, 2.0));
        const ant_notch = @exp(-std.math.pow(f32, u / 0.08, 2.0));
        const post_notch = @exp(-std.math.pow(f32, (1.0 - u) / 0.09, 2.0));
        const fossa_scale = (1.0 - 0.20 * sex) * (1.0 - 0.14 * st);

        for (1..WING_ROWS - 1) |ri| {
            const vt = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(WING_ROWS - 1));
            const arch = @sin(vt * std.math.pi);
            var q = lerpV(p_bot, p_top, vt);
            q.x += (0.0145 * fossa_bell * fossa_scale - 0.0036 * post_s) * arch * k;
            q.z += (-0.0085 * fossa_bell + 0.0032 * post_s - 0.0095 * ant_notch + 0.0045 * post_notch) * arch * k;
            q.y += 0.0038 * fossa_bell * arch * k;
            wing_pts[ri][ci] = q;
        }
    }

    const fossa_center = wing_pts[2][5];
    const si_center = lerpV(p_si_root, lerpV(p_psis, p_piis, 0.5), 0.5);
    const ant_notch_c = lerpV(p_asis, p_aiis, 0.52).add(Vec3.init(0.0, 0.0, 0.007 * k));

    // Tight wing culling bounds
    var wbmin = Vec3.init(1e6, 1e6, 1e6);
    var wbmax = Vec3.init(-1e6, -1e6, -1e6);
    for (0..WING_ROWS) |ri| {
        for (0..WING_COLS) |ci| {
            const p = wing_pts[ri][ci];
            wbmin.x = @min(wbmin.x, p.x);
            wbmin.y = @min(wbmin.y, p.y);
            wbmin.z = @min(wbmin.z, p.z);
            wbmax.x = @max(wbmax.x, p.x);
            wbmax.y = @max(wbmax.y, p.y);
            wbmax.z = @max(wbmax.z, p.z);
        }
    }
    const pad_w = 0.022 * k;
    wbmin = wbmin.sub(Vec3.init(pad_w, pad_w, pad_w));
    wbmax = wbmax.add(Vec3.init(pad_w, pad_w, pad_w));

    // -------------------------------------------------------------------------
    // 3. ISCHIUM, DRAMATIC SCIATIC NOTCHES & BROAD INTEGRATED ISCHIAL TUBEROSITY
    // -------------------------------------------------------------------------
    const p_post_acet = Vec3.init(
        acet_c.x - 0.017 * k,
        acet_c.y - 0.010 * k,
        -0.018 * k,
    );
    // Broad sit-bone mass sitting cleanly at y >= y_crotch + 0.014, tangent to ischiopubic ramus (ZERO dangling peg!)
    const p_isch_tub = Vec3.init(
        sp.hip_x * (0.60 - 0.088 * sex),
        @max(sp.y_crotch + (0.026 - 0.002 * sex) * k, sp.y_crotch + 0.024),
        -0.021 * k,
    );
    const p_isch_tub_post = Vec3.init(
        p_isch_tub.x + 0.005 * k,
        p_isch_tub.y + 0.011 * k,
        p_isch_tub.z - 0.009 * k,
    );
    const p_isch_mid = lerpV(p_post_acet, p_isch_tub_post, 0.48).add(Vec3.init(-0.004 * k, 0.002 * k, 0.001 * k));

    const p_isch_spine_base = Vec3.init(
        p_isch_mid.x - 0.004 * k,
        sp.y_hip_joint - (0.024 + 0.001 * sex) * k,
        p_isch_mid.z - 0.005 * k,
    );
    // Prominent sharp ischial spine readable in Lateral, Back & 3/4 views for BOTH female and male!
    const p_isch_spine_tip = Vec3.init(
        (0.048 - 0.007 * sex) * k * (1.0 - 0.08 * st),
        p_isch_spine_base.y - 0.002 * k,
        p_isch_spine_base.z - (0.017 + 0.004 * sex) * k,
    );

    const p_isch_ram_join = Vec3.init(
        p_isch_tub.x - 0.009 * k,
        p_isch_tub.y + 0.001 * k,
        p_isch_tub.z + 0.017 * k,
    );

    // Greater Sciatic Notch cutter: strictly posterior to acetabulum wall in ALL presets (Female, Male & Genshin!)
    // Female: wide open ~80 deg arch; Male: crisp narrow deep ~55 deg J-hook with ZERO acetabular perforation!
    const gsn_c = Vec3.init(
        (0.053 - 0.003 * sex) * k,
        lerpF(p_isch_spine_base.y + 0.002 * k, p_piis.y, 0.48),
        @min(-sp.hip_rz_back * 0.52, -0.055 * k),
    );
    const gsn_frame = bs.makeFrame(Vec3.init(0.12, 0.95, 0.28), Vec3.init(0, 0, 1));
    const gsn_rad = Vec3.init(
        0.032 * k,
        (0.0240 - 0.0058 * sex) * k,
        (0.0245 - 0.0040 * sex) * k,
    );

    // Lesser Sciatic Notch cutter (between ischial spine and upper posterior ischial tuberosity)
    const lsn_y = lerpF(p_isch_tub_post.y, p_isch_spine_tip.y, 0.52);
    const lsn_z = lerpF(p_isch_tub_post.z, p_isch_spine_tip.z, 0.48) - 0.010 * k;
    const lsn_a = Vec3.init(0.024 * k, lsn_y, lsn_z);
    const lsn_b = Vec3.init(0.084 * k, lsn_y, lsn_z);
    const lsn_r = (0.0096 - 0.0008 * sex) * k;

    // -------------------------------------------------------------------------
    // 4. PUBIS, ROUNDED ROMAN-OVAL PELVIC BRIM & FANG-FREE CONTINUOUS SUBPUBIC ARCH
    // -------------------------------------------------------------------------
    const z_sym = sp.hip_rz_front * 0.65;
    // Female symphysis is vertically shallower (broad ~105 deg arch); Male symphysis sits higher & taller (~70 deg inverted-V!)
    const sym_half_h = (0.0138 + 0.0028 * sex) * k * (1.0 - 0.06 * st);
    const y_sym_min = p_isch_tub.y + sym_half_h + (0.013 + 0.004 * sex) * k;
    const y_sym_c = @max(sp.y_hip_joint - (0.030 - 0.009 * sex) * k, y_sym_min);

    const p_sym_c = Vec3.init(0.0, y_sym_c, z_sym);
    const p_pub_top = Vec3.init(0.010 * k, y_sym_c + sym_half_h, z_sym + 0.005 * k);
    const p_pub_bot = Vec3.init(0.006 * k, y_sym_c - sym_half_h, z_sym - 0.007 * k);
    const p_pub_tub = Vec3.init(0.022 * k, y_sym_c + sym_half_h + 0.002 * k, z_sym + 0.006 * k);
    const p_pub_lat_top = Vec3.init(0.026 * k, y_sym_c + sym_half_h - 0.001 * k, z_sym + 0.001 * k);

    const p_acet_ant = Vec3.init(
        acet_c.x - 0.012 * k,
        acet_c.y - 0.004 * k,
        0.016 * k,
    );
    // Sweeping convex anterior curve along Superior Pubic Ramus -> textbook Roman oval inlet!
    const inlet_round = (1.0 - 0.42 * sex);
    const p_pecten_med = Vec3.init(
        lerpF(p_pub_lat_top.x, p_acet_ant.x, 0.34),
        lerpF(p_pub_lat_top.y, p_acet_ant.y, 0.38) + 0.001 * k,
        lerpF(p_pub_lat_top.z, p_acet_ant.z, 0.18) + 0.009 * k * inlet_round,
    );
    const p_pecten_lat = Vec3.init(
        lerpF(p_pub_lat_top.x, p_acet_ant.x, 0.72) + 0.004 * k * inlet_round,
        lerpF(p_pub_lat_top.y, p_acet_ant.y, 0.74) + 0.002 * k,
        lerpF(p_pub_lat_top.z, p_acet_ant.z, 0.58) + 0.009 * k * inlet_round,
    );

    // Monotonically descending curved Ischiopubic Ramus (ZERO downward fangs in either sex!):
    // Female: wide graceful ~105 deg Roman arch; Male: steep narrow ~72 deg inverted-V!
    const p_ip_med = Vec3.init(
        lerpF(p_pub_bot.x, p_isch_ram_join.x, 0.35) + (0.003 - 0.004 * sex) * k,
        lerpF(p_pub_bot.y, p_isch_ram_join.y, 0.45 + 0.10 * sex),
        lerpF(p_pub_bot.z, p_isch_ram_join.z, 0.34) + 0.002 * k,
    );
    const p_ip_lat = Vec3.init(
        lerpF(p_pub_bot.x, p_isch_ram_join.x, 0.70) + (0.002 - 0.004 * sex) * k,
        lerpF(p_pub_bot.y, p_isch_ram_join.y, 0.80 + 0.06 * sex),
        lerpF(p_pub_bot.z, p_isch_ram_join.z, 0.68) + 0.002 * k,
    );

    // Anchor lower-lateral pubic body corner strictly ON the descending inferior pubic ramus (fang-free!)
    const p_pub_lat_bot = lerpV(p_pub_bot, p_ip_med, 0.62).add(Vec3.init(0.0, 0.002 * k, 0.0));

    // Smooth Subpubic Arch cutter centered on midline:
    // Female: wide smooth ~105 deg Roman arch; Male: narrower acute ~72 deg inverted-V arch!
    const arch_ry = (0.022 + 0.004 * sex) * k;
    const arch_rx = (0.029 - 0.011 * sex) * k * (1.0 - 0.10 * st);
    const arch_c = Vec3.init(0.0, p_pub_bot.y - arch_ry + (0.0028 - 0.0012 * sex) * k, z_sym - 0.012 * k);
    const arch_rad = Vec3.init(arch_rx, arch_ry, 0.036 * k);

    // Acetabular notch (crisp inferior break in lunate rim facing down toward obturator groove)
    const acet_notch_a = acet_c.add(Vec3.init(-0.002 * k, -acet_r_inner * 0.66, 0.009 * k));
    const acet_notch_b = acet_c.add(Vec3.init(0.019 * k, -acet_r_inner * 1.44, 0.017 * k));

    // Obturator Foramen center & plane orthonormal frame!
    const p_obt_top = lerpV(p_pecten_med, p_pecten_lat, 0.48);
    const p_obt_bot = lerpV(p_ip_med, p_ip_lat, 0.50);
    const p_obt_med = lerpV(p_pub_lat_top, p_pub_lat_bot, 0.50);
    const p_obt_lat = lerpV(p_acet_ant, p_isch_ram_join, 0.52).add(Vec3.init(-0.006 * k, -0.003 * k, 0.001 * k));
    const obt_c = p_obt_top.add(p_obt_bot).add(p_obt_med).add(p_obt_lat).mul(0.25);

    const obt_u_raw = p_obt_lat.sub(p_obt_med);
    const obt_u = obt_u_raw.norm();
    const obt_v_raw = p_obt_top.sub(p_obt_bot);
    var obt_n = obt_u.cross(obt_v_raw);
    if (obt_n.x < 0.0) obt_n = obt_n.mul(-1.0);
    obt_n = obt_n.norm();
    const obt_v = obt_n.cross(obt_u).norm();

    // Generous, unmistakable, museum-grade open Obturator Foramen!
    const span_u = @sqrt(obt_u_raw.dot(obt_u_raw)) * 0.5;
    const span_v = @sqrt(obt_v_raw.dot(obt_v_raw)) * 0.5;
    const obt_ru = @max(span_u * (0.78 + 0.04 * (1.0 - sex)), 0.0140 * k);
    const obt_rv = @max(span_v * (0.74 + 0.04 * sex), 0.0130 * k);

    return .{
        .k = k,
        .sex = sex,
        .st = st,
        .wing_pts = wing_pts,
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
        .arch_c = arch_c,
        .arch_rad = arch_rad,
        .obt_c = obt_c,
        .obt_u = obt_u,
        .obt_v = obt_v,
        .obt_n = obt_n,
        .obt_ru = obt_ru,
        .obt_rv = obt_rv,
        .obt_tri = (1.0 - sex) * 0.16 + sex * 0.05,
        .sym_cut_x = 0.0017 * k,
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
        for (0..WING_ROWS - 1) |ri| {
            for (0..WING_COLS - 1) |ci| {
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

        // C-infinity smooth analytical half-thickness field (ZERO cell-boundary ridges or faceting!)
        const df = p.sub(ctx.fossa_center);
        const fossa_w = @exp(-df.dot(df) / (0.0022 * k * k));
        const dsi = p.sub(ctx.si_center);
        const si_w = @exp(-dsi.dot(dsi) / (0.0014 * k * k));
        const base_w = 1.0 - bs.smoothstep(ctx.acet_c.y + 0.015 * k, ctx.acet_c.y + 0.052 * k, p.y);
        const smooth_ht = @max((0.0046 + 0.0038 * base_w + 0.0040 * si_w - 0.0009 * fossa_w) * k * bulk, 0.0038 * k);
        d = @sqrt(min_d2) - smooth_ht;

        // Smooth continuous thickened Iliac Crest lip capping the entire 13-station upper spline!
        var d_crest: f32 = 1e6;
        for (0..WING_COLS - 1) |ci| {
            d_crest = bs.smin(
                d_crest,
                bs.sdRoundCone(p, ctx.wing_pts[WING_ROWS - 1][ci], ctx.wing_pts[WING_ROWS - 1][ci + 1], ctx.crest_r[ci], ctx.crest_r[ci + 1]),
                0.0038 * k,
            );
        }
        // Smooth posterior crest border descending from PSIS to PIIS
        d_crest = bs.smin(d_crest, bs.sdRoundCone(p, ctx.p_psis, ctx.p_piis, 0.0076 * k * bulk, 0.0070 * k * bulk), 0.0040 * k);

        // Distinct AIIS process right above anterior acetabulum
        d_crest = bs.smin(d_crest, bs.sdRoundCone(p, ctx.p_aiis, ctx.wing_pts[0][1], 0.0070 * k * bulk, 0.0092 * k * bulk), 0.0050 * k);

        // Subtle Iliac Pillar (gluteal buttress swelling gently up from acetabular roof toward Iliac Tubercle)
        const pillar_base = ctx.acet_c.add(Vec3.init(0.001 * k, 0.022 * k, 0.006 * k));
        const pillar_mid = ctx.wing_pts[2][3].add(Vec3.init(0.002 * k, 0.0, 0.001 * k));
        d_crest = bs.smin(d_crest, bs.sdRoundCone(p, pillar_base, pillar_mid, 0.0072 * k * bulk, 0.0052 * k * bulk), 0.0085 * k);
        d_crest = bs.smin(d_crest, bs.sdRoundCone(p, pillar_mid, ctx.wing_pts[WING_ROWS - 1][3], 0.0052 * k * bulk, 0.0068 * k * bulk), 0.0085 * k);

        // Organic Sacroiliac Auricular Buttress (thickened posteromedial L-shaped iliac tuberosity facing Sacrum!)
        const d_si = bs.smin(
            bs.sdRoundCone(p, ctx.p_si_root, ctx.p_piis, 0.0092 * k * bulk, 0.0076 * k * bulk),
            bs.sdRoundCone(p, ctx.p_si_root, ctx.wing_pts[WING_ROWS - 1][WING_COLS - 2], 0.0090 * k * bulk, 0.0080 * k * bulk),
            0.006 * k,
        );
        d_crest = bs.smin(d_crest, d_si, 0.007 * k);

        d = bs.smin(d, d_crest, 0.0065 * k);

        // Smooth concave anterior interspinous notch separating ASIS & AIIS cleanly!
        const d_ant_notch = bs.sdSphere(p, ctx.ant_notch_c, 0.0110 * k);
        d = bs.sdSub(d, d_ant_notch, 0.0040 * k);
    }

    // -------------------------------------------------------------------------
    // 2. SOLID ACETABULAR CUP, OVERHANGING LUNATE RIM, QUADRILATERAL PLATE & ARCUATE LINE
    // -------------------------------------------------------------------------
    // NOTE: In bs.makeFrame(acet_dir, ...), acet_uy IS acet_dir!
    // Give generous solid axial depth along acet_uy (1.02 * acet_r_outer) so medial acetabular floor NEVER perforates!
    const acet_body_c = ctx.acet_c.sub(ctx.acet_dir.mul(0.0062 * k));
    var d_acet = bs.sdEllipsoidFrame(
        p,
        acet_body_c,
        ctx.acet_ux,
        ctx.acet_uy,
        ctx.acet_uz,
        Vec3.init(ctx.acet_r_outer * 0.98, ctx.acet_r_outer * 1.02, ctx.acet_r_outer * 0.98),
    );

    // Projecting Horseshoe Lunate Acetabular Rim encircling the socket mouth
    const rim_c = ctx.acet_c.add(ctx.acet_dir.mul(ctx.acet_r_inner * 0.30));
    const d_rim = bs.sdTorus(p, rim_c, ctx.acet_dir, ctx.acet_r_inner + 0.0040 * k, 0.0055 * k * bulk);
    d_acet = bs.smin(d_acet, d_rim, 0.0042 * k);

    // Supra-acetabular roof & continuous Arcuate Line pelvic brim ridge
    const d_roof = bs.sdRoundCone(
        p,
        ctx.acet_c.add(Vec3.init(-0.005 * k, 0.018 * k, 0.004 * k)),
        ctx.p_arc_mid,
        0.0135 * k * bulk,
        0.0098 * k * bulk,
    );
    const d_arc1 = bs.sdRoundCone(p, ctx.p_si_root, ctx.p_arc_mid, 0.0094 * k * bulk, 0.0094 * k * bulk);
    const d_arc2 = bs.sdRoundCone(p, ctx.p_arc_mid, ctx.p_iliopubic, 0.0094 * k * bulk, 0.0092 * k * bulk);
    d_acet = bs.smin(d_acet, @min(d_roof, bs.smin(d_arc1, d_arc2, 0.005 * k)), 0.007 * k);

    // Solid thick Quadrilateral Plate backing the entire medial acetabular floor (100% solid in Female, Male & Genshin!)
    const d_quad_plate = @min(
        sdTriPlate(p, ctx.p_arc_mid, ctx.p_post_acet, ctx.p_isch_mid, 0.0078 * k * bulk),
        sdTriPlate(p, ctx.p_arc_mid, ctx.p_iliopubic, ctx.p_isch_mid, 0.0074 * k * bulk),
    );
    d_acet = bs.smin(d_acet, d_quad_plate, 0.0065 * k);

    d = bs.smin(d, d_acet, 0.0095 * k);

    // -------------------------------------------------------------------------
    // 3. STREAMLINED ISCHIUM BODY, ISCHIAL SPINE & BROAD INTEGRATED ISCHIAL TUBEROSITY
    // -------------------------------------------------------------------------
    var d_isch = bs.sdRoundCone(p, ctx.p_post_acet, ctx.p_isch_mid, 0.0120 * k * bulk, 0.0102 * k * bulk);
    d_isch = bs.smin(d_isch, bs.sdRoundCone(p, ctx.p_isch_mid, ctx.p_isch_tub_post, 0.0102 * k * bulk, 0.0105 * k * bulk), 0.0055 * k);

    // Broad, obliquely-faceted sit-bone crescent sweeping seamlessly into the ischial ramus (ZERO dangling peg!)
    const d_isch_curve = bs.sdFlatCapsule(
        p,
        ctx.p_isch_tub_post,
        ctx.p_isch_ram_join,
        Vec3.init(0.65, 0.28, 0.70).norm(),
        0.0124 * k * bulk,
        0.0094 * k * bulk,
        0.0092 * k * bulk,
        0.0068 * k * bulk,
    );
    const tub_axis = ctx.p_isch_tub_post.sub(ctx.p_isch_ram_join);
    const tub_f = bs.makeFrame(tub_axis, Vec3.init(0, 1, 0));
    const d_tub = bs.sdEllipsoidFrame(
        p,
        lerpV(ctx.p_isch_tub, ctx.p_isch_tub_post, 0.42).add(Vec3.init(0.0, 0.002 * k, 0.0)),
        tub_f.ux,
        tub_f.uy,
        tub_f.uz,
        Vec3.init(0.0112 * k * bulk, 0.0160 * k * bulk, 0.0095 * k * bulk),
    );
    d_isch = bs.smin(d_isch, bs.smin(d_isch_curve, d_tub, 0.0065 * k), 0.0070 * k);

    // Sharp triangular medially-and-posteriorly projecting Ischial Spine!
    const d_spine = bs.smin(
        bs.sdRoundCone(p, ctx.p_isch_spine_base, ctx.p_isch_spine_tip, 0.0068 * k * bulk, 0.0026 * k),
        sdTriPlate(
            p,
            ctx.p_isch_spine_base.add(Vec3.init(0, 0.007 * k, 0.004 * k)),
            ctx.p_isch_spine_base.add(Vec3.init(0, -0.006 * k, 0.004 * k)),
            ctx.p_isch_spine_tip,
            0.0028 * k,
        ),
        0.0025 * k,
    );
    d_isch = bs.smin(d_isch, d_spine, 0.0045 * k);

    d = bs.smin(d, d_isch, 0.0085 * k);

    // -------------------------------------------------------------------------
    // 4. PUBIS: CURVED SUPERIOR RAMUS, SOLID PUBIC SHIELD & SWEEPING ISCHIOPUBIC ARCH
    // -------------------------------------------------------------------------
    const ram_flat_ax = Vec3.init(0.12, 0.68, 0.72).norm();
    const d_sr1 = bs.sdFlatCapsule(p, ctx.p_acet_ant, ctx.p_pecten_lat, ram_flat_ax, 0.0110 * k * bulk, 0.0084 * k * bulk, 0.0080 * k * bulk, 0.0056 * k * bulk);
    const d_sr2 = bs.sdFlatCapsule(p, ctx.p_pecten_lat, ctx.p_pecten_med, ram_flat_ax, 0.0084 * k * bulk, 0.0078 * k * bulk, 0.0056 * k * bulk, 0.0052 * k * bulk);
    const d_sr3 = bs.sdFlatCapsule(p, ctx.p_pecten_med, ctx.p_pub_top, ram_flat_ax, 0.0078 * k * bulk, 0.0082 * k * bulk, 0.0052 * k * bulk, 0.0056 * k * bulk);
    var d_pub = bs.smin(bs.smin(d_sr1, d_sr2, 0.0045 * k), d_sr3, 0.0045 * k);

    // Iliopubic eminence bridging superior pubic ramus into anterior acetabular wall & arcuate line
    d_pub = bs.smin(d_pub, bs.sdRoundCone(p, ctx.p_iliopubic, ctx.p_acet_ant, 0.0092 * k * bulk, 0.0108 * k * bulk), 0.006 * k);

    // Solid broad tilted Pubic Body shield meeting the midline Pubic Symphysis cleanly!
    const pub_med_top = Vec3.init(-0.003 * k, ctx.p_pub_top.y, ctx.p_pub_top.z);
    const pub_med_bot = Vec3.init(-0.003 * k, ctx.p_pub_bot.y, ctx.p_pub_bot.z);
    const d_pub_shield = @min(
        sdTriPlate(p, pub_med_top, ctx.p_pub_lat_top, ctx.p_pub_lat_bot, 0.0058 * k * bulk),
        sdTriPlate(p, pub_med_top, ctx.p_pub_lat_bot, pub_med_bot, 0.0058 * k * bulk),
    );
    // Pubic Crest lip + subtle Pubic Tubercle prominence
    const d_pub_crest = bs.sdRoundCone(p, pub_med_top, ctx.p_pub_tub, 0.0064 * k * bulk, 0.0058 * k * bulk);
    d_pub = bs.smin(d_pub, bs.smin(d_pub_shield, d_pub_crest, 0.0035 * k), 0.0055 * k);

    // Sleek flattened ribbon-like Ischiopubic Ramus sweeping seamlessly into Subpubic Arch & Ischial Tuberosity
    const ip_flat_ax = ctx.obt_n;
    const d_ip1 = bs.sdFlatCapsule(p, ctx.p_pub_bot, ctx.p_ip_med, ip_flat_ax, 0.0080 * k * bulk, 0.0068 * k * bulk, 0.0050 * k * bulk, 0.0044 * k * bulk);
    const d_ip2 = bs.sdFlatCapsule(p, ctx.p_ip_med, ctx.p_ip_lat, ip_flat_ax, 0.0068 * k * bulk, 0.0074 * k * bulk, 0.0044 * k * bulk, 0.0046 * k * bulk);
    const d_ip3 = bs.sdFlatCapsule(p, ctx.p_ip_lat, ctx.p_isch_ram_join, ip_flat_ax, 0.0074 * k * bulk, 0.0090 * k * bulk, 0.0046 * k * bulk, 0.0062 * k * bulk);
    const d_ip = bs.smin(bs.smin(d_ip1, d_ip2, 0.005 * k), d_ip3, 0.005 * k);

    d_pub = bs.smin(d_pub, d_ip, 0.0065 * k);
    d = bs.smin(d, d_pub, 0.0080 * k);

    // -------------------------------------------------------------------------
    // 5. NEGATIVE CARVINGS (CSG SUBTRACTIONS):
    //    Deep Hemispherical Acetabulum + Fossa + Notch (ZERO medial perforation!),
    //    Sciatic Notches, Open Obturator Foramen, Continuous Subpubic Arch & Symphysis Cleft!
    // -------------------------------------------------------------------------
    // 5a) Deep Hemispherical Acetabulum Socket (wide open laterally-anteriorly-inferiorly with solid medial wall!)
    const sock_c = ctx.acet_c.add(ctx.acet_dir.mul(0.0022 * k));
    const sock_mouth_c = ctx.acet_c.add(ctx.acet_dir.mul(ctx.acet_r_inner * 0.65));
    var d_socket = bs.smin(
        bs.sdSphere(p, sock_c, ctx.acet_r_inner * 1.00),
        bs.sdSphere(p, sock_mouth_c, ctx.acet_r_inner * 1.08),
        0.004 * k,
    );
    // Subtle deeper central-inferior acetabular fossa (leaves >= 8mm solid medial floor in ALL presets!)
    const fossa_c = sock_c.sub(ctx.acet_dir.mul(ctx.acet_r_inner * 0.46)).add(Vec3.init(0, -0.003 * k, 0.002 * k));
    d_socket = bs.smin(d_socket, bs.sdSphere(p, fossa_c, ctx.acet_r_inner * 0.54), 0.0028 * k);
    // Crisp inferior Acetabular Notch interrupting the lower margin of the lunate rim!
    const d_acet_notch = bs.sdRoundCone(p, ctx.acet_notch_a, ctx.acet_notch_b, 0.0064 * k, 0.0078 * k);
    d_socket = bs.smin(d_socket, d_acet_notch, 0.0030 * k);
    d = bs.sdSub(d, d_socket, 0.0020 * k);

    // 5b) Crisp Greater Sciatic Notch & Lesser Sciatic Notch cutouts!
    const d_gsn = bs.sdEllipsoidFrame(p, ctx.gsn_c, ctx.gsn_ux, ctx.gsn_uy, ctx.gsn_uz, ctx.gsn_rad);
    d = bs.sdSub(d, d_gsn, 0.0038 * k);

    const d_lsn = bs.sdCapsule(p, ctx.lsn_a, ctx.lsn_b, ctx.lsn_r);
    d = bs.sdSub(d, d_lsn, 0.0025 * k);

    // 5c) GENUINE SPACIOUS OPEN OBTURATOR FORAMEN HOLE (organic oval-triangle!)
    const rel_obt = p.sub(ctx.obt_c);
    const ou = rel_obt.dot(ctx.obt_u);
    const ov = rel_obt.dot(ctx.obt_v);
    const on = rel_obt.dot(ctx.obt_n);
    const vn = std.math.clamp(ov / @max(ctx.obt_rv, 0.005), -1.0, 1.0);
    const eff_ru = @max(ctx.obt_ru * (1.0 + ctx.obt_tri * vn), 0.010 * k);
    const d_obt_hole = bs.sdEllipsoid(
        Vec3.init(ou, ov, on),
        Vec3{},
        Vec3.init(eff_ru, ctx.obt_rv, 0.058 * k),
    );
    d = bs.sdSub(d, d_obt_hole, 0.0028 * k);

    // 5d) Smooth continuous Subpubic Arch carve underneath pubic symphysis
    const d_arch_cut = bs.sdEllipsoid(p, ctx.arch_c, ctx.arch_rad);
    d = bs.sdSub(d, d_arch_cut, 0.0035 * k);

    // 5e) Clean medial symphyseal plane cut (`x >= sym_cut_x`) for crisp vertical Pubic Symphysis cleft!
    const d_sym_plane = ctx.sym_cut_x - p.x;
    d = bs.smax(d, d_sym_plane, 0.0026 * k);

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
                anc.gluteal_ilium_arc[si][gi] = xformPelvis(xf, ctx.wing_pts[2][col]);
            }
        }
    }

    // Tight exact bounding box around canonical Left Os Coxa (`x > 0`) for ultra-crisp ~3.0mm voxel resolution!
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
    //    54 x 60 x 56 per side + 4 Taubin fairing passes -> silky cortical bone with crisp osteological detail!
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const xf: PelvisXform = .{ .atlas = atlas, .side = side };
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            bmin,
            bmax,
            54,
            60,
            56,
            &ctx,
            evalOsCoxa,
            xf,
            xformPelvis,
            4,
            side < 0.0,
            .bone,
        );
    }

    // 2. Recessed Interpubic Fibrocartilage Symphysis Disc bridging left & right pubic bodies cleanly at x = 0!
    {
        const sym_up = ctx.p_pub_top.sub(ctx.p_pub_bot).norm();
        const sym_f = bs.makeFrame(sym_up, Vec3.init(0, 0, 1));
        const disc_h = @sqrt(ctx.p_pub_top.sub(ctx.p_pub_bot).dot(ctx.p_pub_top.sub(ctx.p_pub_bot))) * 0.48;
        const disc_ctx: SymphysisDiscCtx = .{
            .c = Vec3.init(0.0, ctx.p_sym_c.y, ctx.p_sym_c.z - 0.0010 * k),
            .ux = Vec3.init(1, 0, 0),
            .uy = sym_f.uy,
            .uz = Vec3.init(1, 0, 0).cross(sym_f.uy).norm(),
            .rad = Vec3.init(0.0048 * k, disc_h, 0.0050 * k),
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
            xformPelvis(xf, ctx.wing_pts[2][10]),
            xformPelvis(xf, ctx.wing_pts[2][6]),
            xformPelvis(xf, ctx.wing_pts[2][3]),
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
