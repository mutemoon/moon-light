//! Osteology Module 2: Museum-Grade Parametric Human Thorax & Axial Skeleton (`bone_thorax.zig`).
//! Generates 100% procedurally from ANSUR II landmarks & `bone_sculpt.zig`:
//!   1) 24 Distinct Articulated Vertebrae (C1 Atlas ring, C2 Axis with odontoid dens, C3-C6 bifid,
//!      C7 vertebra prominens, T1-T12 heart-shaped bodies + swept transverse processes + overlapping
//!      roof-tile spinous blades, L1-L5 massive waisted kidney bodies + wing transverse + hatchet spines),
//!      each with a genuine open vertebral foramen & physiological S-curve pitch.
//!   2) Curved Shield-Shaped Triangular Sacrum & Segmented Coccyx (promontory, sacral alae, auricular
//!      margins, superior articular processes, median/lateral crests, 4 pairs of carved sacral foramina,
//!      sacral hiatus + cornua, and anteriorly curving coccyx).
//!   3) 3-Part Sculpted Sternum (pentagonal manubrium with jugular & clavicular notches, Angle of Louis,
//!      gladiolus with sternebral lines & scalloped lateral costal notches, pointed xiphoid process).
//!   4) 12 Pairs of Helically Curved Sculpted Ribs (head, neck, tubercle contacting thoracic transverse
//!      process, posterior costal angle, downward oblique flat blade with inferior costal groove,
//!      costochondral junction, true sternal insertions 1-7, sweeping costal arch 8-10, floating 11-12).
//!   5) Invisible bone collision proxies (`b_vertebral_column`, `b_spinous_processes`, `b_sacrum`,
//!      `b_sternum`, 12 pairs of `b_rib`) for exact L5 skin shrink-wrapping.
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

inline fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

inline fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0.0, 1.0);
}

inline fn vecLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

inline fn hermite(p0: f32, m0: f32, p1: f32, m1: f32, t: f32) f32 {
    const t2 = t * t;
    const t3 = t2 * t;
    return (2.0 * t3 - 3.0 * t2 + 1.0) * p0 +
        (t3 - 2.0 * t2 + t) * m0 +
        (-2.0 * t3 + 3.0 * t2) * p1 +
        (t3 - t2) * m1;
}

// =============================================================================
// 1. VERTEBRA ANATOMICAL PARAMETERS & PER-LEVEL SDF SCULPTOR (C1..L5)
// =============================================================================

const VertLevel = struct {
    idx: usize, // 0..6 = C1..C7, 7..18 = T1..T12, 19..23 = L1..L5
    pos: Vec3, // bind-space center of vertebral body
    ux: Vec3, // left (+X)
    uy: Vec3, // superior (tangent along spinal S-curve)
    uz: Vec3, // anterior (perpendicular to spinal tangent)
    bone: Bone,
    body_rx: f32,
    body_hy: f32,
    body_rz: f32,
    canal_rx: f32,
    canal_rz: f32,
    tp_x: f32, // lateral reach of transverse process tip
    tp_y: f32, // vertical offset of transverse process tip
    tp_z: f32, // anteroposterior offset of transverse process tip
    tp_rad: f32,
    sp_len_z: f32, // posterior reach of spinous tip from lamina junction
    sp_drop_y: f32, // inferior slope of spinous tip
    sp_w: f32, // half-width (lateral) of spinous blade
    sp_h: f32, // half-height (sagittal) of spinous blade
    k: f32,
    male_bone: f32,
};

const VertXform = struct {
    atlas: *const LandmarkAtlas,
    v: VertLevel,

    fn map(self: VertXform, lp: Vec3) Vec3 {
        const bp = self.v.pos
            .add(self.v.ux.mul(lp.x))
            .add(self.v.uy.mul(lp.y))
            .add(self.v.uz.mul(lp.z));
        return self.atlas.pt(self.v.bone, bp);
    }
};

fn evalVertebraSdf(v: VertLevel, p: Vec3) f32 {
    const k = v.k;
    const ax = @abs(p.x);
    const ps = Vec3.init(ax, p.y, p.z);

    // -------------------------------------------------------------------------
    // Special Case 0: C1 ATLAS — Open oval bony ring, NO vertebral body!
    // -------------------------------------------------------------------------
    if (v.idx == 0) {
        const lm_x = 0.0140 * k * v.male_bone;
        const ant_z = 0.0115 * k;
        const post_z = -0.0175 * k;
        const arch_r = 0.0034 * k * v.male_bone;

        // Lateral masses (thick oval pillars articulating with occipital condyles & C2)
        var d = bs.sdEllipsoid(ps, Vec3.init(lm_x, 0.0, 0.001 * k), Vec3.init(0.0058 * k, 0.0060 * k, 0.0076 * k));
        // Concave superior articular facets for occipital condyles
        const occ_cut = bs.sdEllipsoid(ps, Vec3.init(lm_x, 0.0076 * k, 0.0015 * k), Vec3.init(0.0046 * k, 0.0032 * k, 0.0068 * k));
        d = bs.sdSub(d, occ_cut, 0.0012 * k);

        // Anterior arch bridging lateral masses + anterior tubercle
        const ant_arch = bs.sdCapsule(ps, Vec3.init(0.0, 0.0, ant_z), Vec3.init(lm_x * 0.92, 0.0, 0.0045 * k), arch_r);
        const ant_tub = bs.sdSphere(p, Vec3.init(0.0, 0.0, ant_z + 0.0022 * k), 0.0036 * k);
        d = bs.smin(d, ant_arch, 0.0022 * k);
        d = bs.smin(d, ant_tub, 0.0018 * k);

        // Posterior arch curving back to posterior tubercle
        const post_mid = Vec3.init(lm_x * 0.85, 0.0, -0.0095 * k);
        const post_a = bs.sdCapsule(ps, Vec3.init(lm_x * 0.94, 0.0, -0.002 * k), post_mid, arch_r * 0.95);
        const post_b = bs.sdCapsule(ps, post_mid, Vec3.init(0.0, 0.0, post_z), arch_r * 0.92);
        const post_tub = bs.sdSphere(p, Vec3.init(0.0, -0.0005 * k, post_z - 0.0025 * k), 0.0034 * k);
        d = bs.smin(d, post_a, 0.0020 * k);
        d = bs.smin(d, post_b, 0.0020 * k);
        d = bs.smin(d, post_tub, 0.0016 * k);

        // Wide bilateral C1 transverse processes
        const tp = bs.sdRoundCone(ps, Vec3.init(lm_x + 0.002 * k, 0.0, 0.0), Vec3.init(v.tp_x, -0.001 * k, -0.001 * k), 0.0046 * k, 0.0034 * k);
        d = bs.smin(d, tp, 0.0020 * k);

        // Crisp open central vertebral foramen (houses odontoid dens anteriorly + spinal cord posteriorly)
        const canal = bs.sdEllipsoid(p, Vec3.init(0.0, 0.0, -0.0025 * k), Vec3.init(0.0112 * k, 0.040 * k, 0.0122 * k));
        d = bs.sdSub(d, canal, 0.0010 * k);
        return d;
    }

    // -------------------------------------------------------------------------
    // Standard Sculpted Vertebra (C2 Axis through L5 Lumbar)
    // -------------------------------------------------------------------------
    const is_cerv = v.idx < 7;
    const is_thor = v.idx >= 7 and v.idx < 19;
    const is_lumb = v.idx >= 19;

    // 1. WAISTED VERTEBRAL BODY (Flat endplates + flared rims + kidney/heart cross-section!)
    const hy = v.body_hy;
    const y_norm = std.math.clamp(p.y / @max(hy, 0.002), -1.0, 1.0);
    // Spool/hourglass concavity around mid-body height (flared cortical endplate rims!)
    const waist_fac: f32 = if (is_lumb) 0.18 else if (is_thor) 0.13 else 0.09;
    const waist_in = (1.0 - y_norm * y_norm) * waist_fac * v.body_rx;

    const brx = @max(v.body_rx - waist_in, 0.004 * k);
    const brz = @max(v.body_rz - waist_in * 0.85, 0.004 * k);

    // Base elliptical cylinder bounded cleanly by superior & inferior endplates
    const cyl_rad = bs.sdEllipsoid(Vec3.init(p.x, 0.0, p.z), Vec3{}, Vec3.init(brx, 0.10, brz));
    const endplates = @abs(p.y) - hy;
    var body = bs.smax(cyl_rad, endplates, 0.0020 * k);

    if (is_thor) {
        // Subtle anterior heart-shaped keel on thoracic vertebral bodies
        const ant_keel = bs.sdEllipsoid(
            p,
            Vec3.init(0.0, 0.0, v.body_rz * 0.42),
            Vec3.init(brx * 0.66, hy * 0.96, brz * 0.68),
        );
        body = bs.smin(body, ant_keel, 0.0030 * k);
    }
    if (is_lumb or is_cerv) {
        // Authentic posterior kidney indentation where anterior spinal canal hugs the body
        const kid_cut = bs.sdEllipsoid(
            p,
            Vec3.init(0.0, 0.0, -v.body_rz * 1.15),
            Vec3.init(v.canal_rx * 0.82, hy * 1.5, v.body_rz * 0.42),
        );
        body = bs.sdSub(body, kid_cut, 0.0020 * k);
    }

    // Subtle superior & inferior endplate dimples (epiphyseal ring ridge around rim)
    const end_dimple_r = v.body_rx * 0.62;
    const top_dimp = bs.sdEllipsoid(p, Vec3.init(0.0, hy + 0.0022 * k, 0.0), Vec3.init(end_dimple_r, 0.0032 * k, v.body_rz * 0.60));
    const bot_dimp = bs.sdEllipsoid(p, Vec3.init(0.0, -hy - 0.0022 * k, 0.0), Vec3.init(end_dimple_r, 0.0032 * k, v.body_rz * 0.60));
    body = bs.sdSub(body, @min(top_dimp, bot_dimp), 0.0014 * k);

    var d = body;

    // Special Feature on C2 Axis: Odontoid Process (Dens) projecting upward into C1!
    if (v.idx == 1) {
        const dens = bs.sdRoundCone(
            p,
            Vec3.init(0.0, hy * 0.4, 0.0015 * k),
            Vec3.init(0.0, hy + 0.0125 * k, 0.0020 * k),
            0.0044 * k * v.male_bone,
            0.0030 * k * v.male_bone,
        );
        d = bs.smin(d, dens, 0.0022 * k);
    }

    // 2. NEURAL ARCH: Paired Pedicles + Swept Laminae enclosing the Vertebral Foramen!
    const canal_z = -v.body_rz - v.canal_rz * 0.92;
    const ped_x = v.canal_rx + (if (is_lumb) @as(f32, 0.0038) else 0.0030) * k;
    const ped_y = hy * 0.28; // Pedicles arise from upper half of body -> real inferior vertebral notch!
    const ped_r = (if (is_lumb) @as(f32, 0.0046) else if (is_thor) @as(f32, 0.0038) else 0.0032) * k * v.male_bone;

    const ped_start = Vec3.init(v.body_rx * 0.64, ped_y, -v.body_rz * 0.55);
    const ped_end = Vec3.init(ped_x, ped_y * 0.7, canal_z - v.canal_rz * 0.15);
    const pedicle = bs.sdRoundCone(ps, ped_start, ped_end, ped_r * 1.05, ped_r * 0.96);
    d = bs.smin(d, pedicle, 0.0024 * k);

    const lam_junc = Vec3.init(0.0, -hy * 0.18, canal_z - v.canal_rz * 1.18);
    const lam_thick = (if (is_lumb) @as(f32, 0.0038) else if (is_thor) @as(f32, 0.0034) else 0.0030) * k * v.male_bone;
    const lam_tall = (if (is_lumb) @as(f32, 0.0085) else if (is_thor) @as(f32, 0.0072) else 0.0052) * k;
    const lamina = bs.sdFlatCapsule(
        ps,
        Vec3.init(ped_x, ped_y * 0.2, canal_z - v.canal_rz * 0.22),
        lam_junc,
        Vec3.init(0.0, 0.0, 1.0),
        lam_tall,
        lam_tall * 0.92,
        lam_thick,
        lam_thick,
    );
    d = bs.smin(d, lamina, 0.0024 * k);

    // 3. SUPERIOR & INFERIOR ARTICULAR PROCESSES (Zygapophyseal Pillars!)
    const art_x = ped_x * 0.94;
    const art_z = canal_z - v.canal_rz * 0.25;
    const art_h = (if (is_lumb) hy * 1.25 else if (is_thor) hy * 1.10 else hy * 0.95);
    const art_r = (if (is_lumb) @as(f32, 0.0044) else if (is_thor) @as(f32, 0.0036) else 0.0034) * k * v.male_bone;
    const sup_art = bs.sdRoundCone(
        ps,
        Vec3.init(art_x, ped_y, art_z),
        Vec3.init(art_x * (if (is_lumb) @as(f32, 1.04) else 0.98), art_h, art_z - 0.0015 * k),
        art_r,
        art_r * 0.78,
    );
    const inf_art = bs.sdRoundCone(
        ps,
        Vec3.init(art_x * 0.86, -hy * 0.20, art_z - 0.0025 * k),
        Vec3.init(art_x * (if (is_lumb) @as(f32, 0.76) else 0.86), -art_h * 1.05, art_z - 0.0035 * k),
        art_r * 0.92,
        art_r * 0.74,
    );
    d = bs.smin(d, sup_art, 0.0020 * k);
    d = bs.smin(d, inf_art, 0.0020 * k);

    // 4. BILATERAL TRANSVERSE PROCESSES (Cervical short, Thoracic swept back w/ club, Lumbar flat wings!)
    const tp_root = Vec3.init(ped_x * 0.92, ped_y * 0.5, art_z + (if (is_cerv) @as(f32, 0.004) * k else 0.0));
    const tp_tip = Vec3.init(v.tp_x, v.tp_y, v.tp_z);
    if (is_lumb) {
        // Broad flat wing-like lumbar costal/transverse processes
        const tp_wing = bs.sdFlatCapsule(
            ps,
            tp_root,
            tp_tip,
            Vec3.init(0.0, 0.0, 1.0),
            v.tp_rad * 1.45,
            v.tp_rad * 1.10,
            v.tp_rad * 0.65,
            v.tp_rad * 0.52,
        );
        d = bs.smin(d, tp_wing, 0.0024 * k);
    } else if (is_thor) {
        // Swept-back thoracic transverse process with bulbous costal facet club tip!
        const tp_bar = bs.sdRoundCone(ps, tp_root, tp_tip, v.tp_rad * 1.05, v.tp_rad * 0.92);
        const tp_club = bs.sdSphere(ps, tp_tip, v.tp_rad * 1.15);
        d = bs.smin(d, bs.smin(tp_bar, tp_club, 0.0018 * k), 0.0022 * k);
    } else {
        // Cervical transverse process with subtle anterior/posterior tubercles
        const tp_c = bs.sdRoundCone(ps, Vec3.init(v.body_rx * 0.78, 0.0, -0.001 * k), tp_tip, v.tp_rad * 1.1, v.tp_rad * 0.82);
        d = bs.smin(d, tp_c, 0.0020 * k);
        // Subtle foramen transversarium notch
        const ft_cut = bs.sdEllipsoid(ps, Vec3.init(v.body_rx * 0.96, 0.0, -0.002 * k), Vec3.init(0.0026 * k, 0.020 * k, 0.0026 * k));
        d = bs.sdSub(d, ft_cut, 0.0008 * k);
    }

    // 5. SPINOUS PROCESS (Bifid C2-C6, Prominent C7, Overlapping Roof-Tile T1-T12, Square Hatchet L1-L5!)
    const sp_base = lam_junc;
    const sp_tip = Vec3.init(0.0, lam_junc.y - v.sp_drop_y, lam_junc.z - v.sp_len_z);

    if (v.idx >= 1 and v.idx <= 5) {
        // Cervical C2-C6: short bifid (forked) spinous process!
        const fork_x = if (v.idx == 1) 0.0038 * k else 0.0030 * k;
        const sp_prong = bs.sdRoundCone(
            ps,
            sp_base,
            Vec3.init(fork_x, sp_tip.y, sp_tip.z),
            v.sp_w * 1.05,
            v.sp_w * 0.68,
        );
        d = bs.smin(d, sp_prong, 0.0020 * k);
    } else if (v.idx == 6) {
        // C7 Vertebra Prominens: long, prominent, non-bifid spinous process with knobbed tip!
        const sp_c7 = bs.sdRoundCone(p, sp_base, sp_tip, v.sp_w * 1.15, v.sp_w * 0.92);
        const sp_knob = bs.sdSphere(p, sp_tip, v.sp_w * 1.18);
        d = bs.smin(d, bs.smin(sp_c7, sp_knob, 0.0016 * k), 0.0022 * k);
    } else if (is_thor) {
        // Thoracic T1-T12: steeply downward-sloping triangular roof-tile blade!
        const sp_blade = bs.sdFlatCapsule(
            p,
            sp_base,
            sp_tip,
            Vec3.init(1.0, 0.0, 0.0),
            v.sp_h * 1.10,
            v.sp_h * 0.62,
            v.sp_w * 1.05,
            v.sp_w * 0.72,
        );
        const sp_knob = bs.sdEllipsoid(p, sp_tip, Vec3.init(v.sp_w * 0.95, v.sp_h * 0.72, v.sp_h * 0.72));
        d = bs.smin(d, bs.smin(sp_blade, sp_knob, 0.0018 * k), 0.0024 * k);
    } else {
        // Lumbar L1-L5: sculpted broad horizontal hatchet blade with organic beveled posterior crest!
        const mid_sp = sp_base.add(sp_tip).mul(0.5);
        const sp_len = vecLen(sp_base.sub(sp_tip));
        const blade = bs.sdFlatCapsule(
            p,
            Vec3.init(0.0, sp_base.y - 0.0005 * k, sp_base.z),
            Vec3.init(0.0, sp_tip.y - 0.0010 * k, sp_tip.z + 0.002 * k),
            Vec3.init(1.0, 0.0, 0.0),
            v.sp_h * 0.96,
            v.sp_h * 1.08,
            v.sp_w * 0.72,
            v.sp_w * 0.78,
        );
        // Slightly thickened, softly rounded posterior-inferior spinous crest
        const post_rim = bs.sdRoundCone(
            p,
            Vec3.init(0.0, sp_tip.y + v.sp_h * 0.58, sp_tip.z + 0.0015 * k),
            Vec3.init(0.0, sp_tip.y - v.sp_h * 0.68, sp_tip.z - 0.0008 * k),
            v.sp_w * 0.85,
            v.sp_w * 1.10,
        );
        const core_fill = bs.sdEllipsoid(
            p,
            Vec3.init(0.0, mid_sp.y - 0.001 * k, mid_sp.z),
            Vec3.init(v.sp_w * 0.74, v.sp_h * 0.95, sp_len * 0.52),
        );
        d = bs.smin(d, bs.smin(bs.smin(blade, core_fill, 0.0020 * k), post_rim, 0.0022 * k), 0.0026 * k);
    }

    // 6. GENUINE OPEN VERTEBRAL FORAMEN (Carved cleanly through neural arch!)
    const canal_cut = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, 0.0, canal_z),
        Vec3.init(v.canal_rx, 0.060 * k, v.canal_rz),
    );
    d = bs.sdSub(d, canal_cut, 0.0012 * k);

    return d;
}

// =============================================================================
// 2. CURVED TRIANGULAR SACRUM & SEGMENTED COCCYX SDF (Pelvis-Local Space)
// =============================================================================

const SacrumCtx = struct {
    y_top: f32,
    y_apex: f32,
    z_top: f32,
    z_mid: f32,
    z_apex: f32,
    w_top: f32, // half-width at sacral alae
    k: f32,
    male_bone: f32,

    /// Sagittal centerline Z of the sacrum body from u=0 (S1 promontory) to u=1 (S5 apex) and >1 (coccyx)
    fn curveZ(self: SacrumCtx, u: f32) f32 {
        if (u <= 1.0) {
            // Concave anteriorly / convex posteriorly quadratic Bezier arc
            const om = 1.0 - u;
            return om * om * self.z_top + 2.0 * om * u * self.z_mid + u * u * self.z_apex;
        } else {
            // Coccyx gently continues curving anteriorly
            const cu = u - 1.0;
            const dz_end = 2.0 * (self.z_apex - self.z_mid);
            return self.z_apex + dz_end * cu + 0.012 * self.k * cu * cu;
        }
    }

    fn curveY(self: SacrumCtx, u: f32) f32 {
        return self.y_top + (self.y_apex - self.y_top) * u;
    }

    fn halfWidth(self: SacrumCtx, u: f32) f32 {
        const uc = clamp01(u);
        // Authentic organic sacral contour:
        // Broad rounded S1-S2 auricular shoulder (u=0.10..0.44), crisp inferolateral inward step
        // at S3-S4 (u~0.58), tapering smoothly down to narrow S5 apex!
        const top_round = 1.0 - 0.14 * @exp(-std.math.pow(f32, uc / 0.09, 2.0));
        const aur_shoulder = 0.09 * @exp(-std.math.pow(f32, (uc - 0.24) / 0.18, 2.0));
        const inf_step = 0.055 * @exp(-std.math.pow(f32, (uc - 0.68) / 0.14, 2.0));
        const base = 1.0 - 0.80 * std.math.pow(f32, uc, 1.08);
        return self.w_top * (base * top_round + aur_shoulder - inf_step * 0.45);
    }

    /// Organic superior margin height: S1 promontory is highest at midline, sloping gently down across sacral alae!
    fn topYAtX(self: SacrumCtx, ax: f32) f32 {
        const xf = clamp01(ax / @max(self.w_top, 0.01));
        // Rounded central S1 base + downward-sloping wing alae (eliminates flat horizontal cut!)
        return self.y_top - 0.0115 * self.k * std.math.pow(f32, xf, 1.65);
    }
};

const PelvisXform = struct {
    atlas: *const LandmarkAtlas,
    fn map(self: PelvisXform, lp: Vec3) Vec3 {
        return self.atlas.pt(.pelvis, lp);
    }
};

fn evalSacrumSdf(c: SacrumCtx, p: Vec3) f32 {
    const k = c.k;
    const ax = @abs(p.x);
    const h = @max(c.y_top - c.y_apex, 0.04);
    const u_raw = (c.y_top - p.y) / h;
    const u = clamp01(u_raw);

    const z_cur = c.curveZ(u);
    const w_cur = c.halfWidth(u);
    const dz = p.z - z_cur;

    // Thickness tapers from thick S1 base (~13mm half-thick) to thin S5 blade (~4.5mm half-thick)
    // and thins slightly laterally toward sacral wings/auricular edges
    const lat_frac = clamp01(ax / @max(w_cur, 0.004));
    const base_th = lerp(0.0125 * k, 0.0046 * k, std.math.pow(f32, u, 0.85)) * c.male_bone;
    const half_th = base_th * (1.0 - 0.28 * lat_frac * lat_frac);

    // Subtle transverse anterior curvature (bowl-shaped pelvic surface!)
    const bowl_z = 0.0072 * k * (1.0 - u * 0.65) * lat_frac * lat_frac;
    const dz_bowl = dz - bowl_z;

    // Core curved shield-shaped organic sacral plate with sloped superior wing profile!
    const y_top_local = c.topYAtX(ax);
    const d_x = ax - w_cur;
    const d_y = @max(p.y - y_top_local, c.y_apex - p.y);
    const d_z = @abs(dz_bowl) - half_th;
    const qx = @max(d_x, 0.0);
    const qy = @max(d_y, 0.0);
    const qz = @max(d_z, 0.0);
    var d = @sqrt(qx * qx + qy * qy + qz * qz) + @min(@max(d_x, @max(d_y, d_z)), 0.0) - 0.0026 * k;

    // 1. Prominent Sacral Promontory (S1 anterior oval vertebral endplate tilted forward toward L5!)
    const prom = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, c.y_top - 0.0045 * k, c.z_top + 0.0075 * k),
        Vec3.init(0.0245 * k * c.male_bone, 0.0085 * k, 0.0145 * k),
    );
    d = bs.smin(d, prom, 0.0038 * k);

    // 2. Sculpted Sloping Sacral Alae (Wings) + Thickened Ear-Shaped Auricular Margins (SI Joint!)
    const ps = Vec3.init(ax, p.y, p.z);
    const ala = bs.sdEllipsoid(
        ps,
        Vec3.init(c.w_top * 0.64, c.y_top - 0.0135 * k, c.curveZ(0.12) + 0.0025 * k),
        Vec3.init(c.w_top * 0.36, 0.0115 * k, 0.0125 * k),
    );
    d = bs.smin(d, ala, 0.0042 * k);

    // Auricular articular rim along upper lateral margin (S1-S2 SI joint!)
    const aur_a = Vec3.init(c.halfWidth(0.16) - 0.003 * k, c.curveY(0.16), c.curveZ(0.16) + 0.003 * k);
    const aur_b = Vec3.init(c.halfWidth(0.46) - 0.003 * k, c.curveY(0.46), c.curveZ(0.46) + 0.001 * k);
    const aur_rim = bs.sdRoundCone(ps, aur_a, aur_b, 0.0086 * k, 0.0064 * k);
    d = bs.smin(d, aur_rim, 0.0032 * k);

    // 3. Paired Superior Articular Processes of S1 (rising like bony ears to interlock with L5!)
    const s1_art = bs.sdRoundCone(
        ps,
        Vec3.init(0.0175 * k, c.y_top - 0.005 * k, c.z_top - 0.010 * k),
        Vec3.init(0.0205 * k, c.y_top + 0.0125 * k, c.z_top - 0.012 * k),
        0.0054 * k,
        0.0040 * k,
    );
    d = bs.smin(d, s1_art, 0.0026 * k);

    // 4. Continuous Undulating Dorsal Median Sacral Crest (fused spinous ridge S1-S4!)
    const crest_us = [4]f32{ 0.16, 0.34, 0.52, 0.69 };
    var prev_cp = Vec3.init(0.0, c.curveY(0.12), c.curveZ(0.12) - 0.0135 * k);
    for (crest_us, 0..) |cu, ci| {
        const cy = c.curveY(cu);
        const cz = c.curveZ(cu) - lerp(0.0145 * k, 0.0096 * k, cu);
        const cp = Vec3.init(0.0, cy, cz);
        const cr = lerp(0.0054 * k, 0.0038 * k, @as(f32, @floatFromInt(ci)) / 3.0);
        // Connecting dorsal ridge spine between fused tubercles
        const link = bs.sdFlatCapsule(p, prev_cp, cp, Vec3.init(1.0, 0.0, 0.0), cr * 0.90, cr * 0.85, cr * 0.52, cr * 0.48);
        const knob = bs.sdEllipsoid(p, cp, Vec3.init(cr * 0.68, cr * 1.35, cr * 1.25));
        d = bs.smin(d, bs.smin(link, knob, 0.0018 * k), 0.0024 * k);
        prev_cp = cp;
    }

    // Paired Intermediate & Lateral Sacral Crests + Sacral Cornua framing the sacral hiatus
    const inter_crest = bs.sdRoundCone(
        ps,
        Vec3.init(0.0125 * k, c.curveY(0.18), c.curveZ(0.18) - 0.0115 * k),
        Vec3.init(0.0085 * k, c.curveY(0.74), c.curveZ(0.74) - 0.0078 * k),
        0.0032 * k,
        0.0026 * k,
    );
    const cornu = bs.sdRoundCone(
        ps,
        Vec3.init(0.0082 * k, c.curveY(0.74), c.curveZ(0.74) - 0.0074 * k),
        Vec3.init(0.0064 * k, c.curveY(0.98), c.curveZ(0.98) - 0.0062 * k),
        0.0034 * k,
        0.0028 * k,
    );
    d = bs.smin(d, inter_crest, 0.0022 * k);
    d = bs.smin(d, cornu, 0.0020 * k);

    // Subtle Anterior Transverse Fusion Lines (4 subtle raised bands on the concave pelvic face)
    const tr_us = [4]f32{ 0.22, 0.42, 0.60, 0.77 };
    for (tr_us) |tu| {
        const ty = c.curveY(tu);
        const tz = c.curveZ(tu) + lerp(0.0112 * k, 0.0056 * k, tu);
        const tw = c.halfWidth(tu) * 0.44;
        const band = bs.sdCapsule(p, Vec3.init(-tw, ty, tz), Vec3.init(tw, ty, tz), 0.0020 * k);
        d = bs.smin(d, band, 0.0018 * k);
    }

    // 5. FOUR PAIRS OF GRADUATED CARVED SACRAL FORAMINA (Pelvic + Dorsal openings!)
    const f_us = [4]f32{ 0.22, 0.41, 0.59, 0.76 };
    const f_xs = [4]f32{ 0.0225, 0.0195, 0.0160, 0.0125 };
    const f_rs = [4]f32{ 0.0054, 0.0047, 0.0040, 0.0033 };
    for (0..4) |fi| {
        const fu = f_us[fi];
        const fy = c.curveY(fu);
        const fz = c.curveZ(fu);
        const fx = f_xs[fi] * k;
        const fr = f_rs[fi] * k;
        // Deep anteroposterior foramen tunnel carving crisp dark anatomical holes!
        const hole = bs.sdEllipsoid(
            ps,
            Vec3.init(fx, fy, fz),
            Vec3.init(fr * 1.08, fr * 0.92, 0.026 * k),
        );
        d = bs.sdSub(d, hole, 0.0014 * k);
    }

    // 6. Sacral Canal opening at top posterior + Deep Inverted-U Sacral Hiatus at bottom posterior!
    const top_canal = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, c.y_top + 0.002 * k, c.z_top - 0.011 * k),
        Vec3.init(0.0102 * k, 0.013 * k, 0.0070 * k),
    );
    d = bs.sdSub(d, top_canal, 0.0015 * k);

    const hiatus = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, c.curveY(0.89), c.curveZ(0.89) - 0.0085 * k),
        Vec3.init(0.0058 * k, 0.0145 * k, 0.0068 * k),
    );
    d = bs.sdSub(d, hiatus, 0.0012 * k);

    // 7. ARTICULATED SEGMENTED COCCYX (Watertight tapered curved tail Co1-Co4 with Co1 wings & anterior J-curve!)
    const coc_a = Vec3.init(0.0, c.curveY(0.95), c.curveZ(0.95));
    const coc_m = Vec3.init(0.0, c.curveY(1.12), c.curveZ(1.12));
    const coc_b = Vec3.init(0.0, c.curveY(1.27), c.curveZ(1.27));
    const coc_core1 = bs.sdFlatCapsule(p, coc_a, coc_m, Vec3.init(0.0, 0.0, 1.0), 0.0085 * k, 0.0052 * k, 0.0038 * k, 0.0029 * k);
    const coc_core2 = bs.sdFlatCapsule(p, coc_m, coc_b, Vec3.init(0.0, 0.0, 1.0), 0.0052 * k, 0.0024 * k, 0.0029 * k, 0.0018 * k);
    d = bs.smin(d, bs.smin(coc_core1, coc_core2, 0.0018 * k), 0.0018 * k);

    // Subtle beaded segmental rings along Co1-Co4 (100% fused to curved core — ZERO floating gaps!)
    const coc_us = [4]f32{ 1.04, 1.11, 1.18, 1.25 };
    const coc_ws = [4]f32{ 0.0118, 0.0080, 0.0054, 0.0032 };
    const coc_hs = [4]f32{ 0.0044, 0.0037, 0.0032, 0.0027 };
    const coc_zs = [4]f32{ 0.0044, 0.0036, 0.0030, 0.0023 };
    for (0..4) |ci| {
        const cu = coc_us[ci];
        const seg = bs.sdEllipsoid(
            p,
            Vec3.init(0.0, c.curveY(cu), c.curveZ(cu)),
            Vec3.init(coc_ws[ci] * k, coc_hs[ci] * k, coc_zs[ci] * k),
        );
        d = bs.smin(d, seg, 0.0014 * k);
    }
    // Co1 coccygeal cornua reaching smoothly up into sacral cornua
    const c_cornu = bs.sdCapsule(
        ps,
        Vec3.init(0.0062 * k, c.curveY(1.04), c.curveZ(1.04) - 0.0032 * k),
        Vec3.init(0.0060 * k, c.curveY(0.96), c.curveZ(0.96) - 0.0048 * k),
        0.0023 * k,
    );
    d = bs.smin(d, c_cornu, 0.0014 * k);

    return d;
}

// =============================================================================
// 3. SCULPTED 3-PART STERNUM SDF (Manubrium + Angle of Louis + Gladiolus + Xiphoid)
// =============================================================================

const SternumCtx = struct {
    y_top: f32, // superior peaks of clavicular margins
    y_louis: f32, // Angle of Louis (manubriosternal junction, Rib 2)
    y_xiph_base: f32, // xiphisternal junction (Rib 7)
    y_xiph_tip: f32, // inferior apex of xiphoid process
    z_top: f32, // anterior-center Z at manubrium top
    z_louis: f32, // prominent anterior Z at Angle of Louis
    z_mid: f32, // center Z at mid gladiolus
    z_xiph_base: f32, // center Z at xiphisternal joint
    z_xiph_tip: f32, // recessed Z at xiphoid tip
    notch_y: [7]f32, // exact costal notch Y positions for Ribs 1..7
    notch_x: [7]f32, // exact costal notch half-widths for Ribs 1..7
    notch_z: [7]f32, // exact costal notch Z positions for Ribs 1..7
    k: f32,
    male_bone: f32,

    fn evalZ(self: SternumCtx, y: f32) f32 {
        if (y >= self.y_louis) {
            const t = clamp01((self.y_top - y) / @max(self.y_top - self.y_louis, 0.01));
            return lerp(self.z_top, self.z_louis, t);
        } else if (y >= self.y_xiph_base) {
            const t = clamp01((self.y_louis - y) / @max(self.y_louis - self.y_xiph_base, 0.02));
            // Gently anteriorly convex gladiolus arc
            const om = 1.0 - t;
            return om * om * self.z_louis + 2.0 * om * t * (self.z_mid + 0.002 * self.k) + t * t * self.z_xiph_base;
        } else {
            const t = clamp01((self.y_xiph_base - y) / @max(self.y_xiph_base - self.y_xiph_tip, 0.01));
            return lerp(self.z_xiph_base - 0.002 * self.k, self.z_xiph_tip, t);
        }
    }

    fn halfWidth(self: SternumCtx, y: f32) f32 {
        const s = self.k * self.male_bone;
        if (y >= self.y_louis) {
            // Broad hexagonal/pentagonal manubrium: pronounced clavicular shoulders tapering sharply to Angle of Louis!
            const t = clamp01((self.y_top - y) / @max(self.y_top - self.y_louis, 0.01));
            if (t < 0.28) {
                return lerp(0.0255 * s, 0.0325 * s, t / 0.28);
            } else {
                const t2 = (t - 0.28) / 0.72;
                return lerp(0.0325 * s, 0.0168 * s, std.math.pow(f32, t2, 0.88));
            }
        } else if (y >= self.y_xiph_base) {
            // Broad flat gladiolus: waist at Rib 2, widens distinctly at Rib 4-5, narrows neatly into xiphisternal joint!
            const t = clamp01((self.y_louis - y) / @max(self.y_louis - self.y_xiph_base, 0.02));
            const swell = 0.0068 * s * @sin(std.math.pow(f32, t, 0.80) * std.math.pi);
            const base = lerp(0.0168 * s, 0.0128 * s, t);
            return base + swell;
        } else {
            // Crisp slender xiphoid process with subtle neck constriction at xiphisternal joint!
            const t = clamp01((self.y_xiph_base - y) / @max(self.y_xiph_base - self.y_xiph_tip, 0.01));
            const neck_pinch = 1.0 - 0.14 * @exp(-std.math.pow(f32, (t - 0.14) / 0.16, 2.0));
            return lerp(0.0082 * s, 0.0020 * s, std.math.pow(f32, t, 0.85)) * neck_pinch;
        }
    }
};

const ChestXform = struct {
    atlas: *const LandmarkAtlas,
    fn map(self: ChestXform, lp: Vec3) Vec3 {
        return self.atlas.pt(.chest, lp);
    }
};

fn evalSternumSdf(c: SternumCtx, p: Vec3) f32 {
    const k = c.k;
    const ax = @abs(p.x);
    const ps = Vec3.init(ax, p.y, p.z);

    // 1. MANUBRIUM (Broad pentagonal upper plate tilted ~20 deg posteriorly!)
    const y_m = std.math.clamp(p.y, c.y_louis, c.y_top);
    const zm = c.evalZ(y_m);
    const wm = c.halfWidth(y_m);
    const tm = 0.0054 * k * (1.0 - 0.14 * clamp01(ax / @max(wm, 0.004)));
    var d_man = blk: {
        const dx = ax - wm;
        const dy = @max(p.y - c.y_top, c.y_louis - p.y);
        const dz = @abs(p.z - zm) - tm;
        const ox = @max(dx, 0.0);
        const oy = @max(dy, 0.0);
        const oz = @max(dz, 0.0);
        break :blk @sqrt(ox * ox + oy * oy + oz * oz) + @min(@max(dx, @max(dy, dz)), 0.0) - 0.0016 * k;
    };

    // Deep, crisp concave Suprasternal (Jugular) Notch at top center!
    const jug_cut = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, c.y_top + 0.0036 * k, c.z_top),
        Vec3.init(0.0125 * k * c.male_bone, 0.0125 * k, 0.028 * k),
    );
    d_man = bs.sdSub(d_man, jug_cut, 0.0015 * k);

    // Bilateral oblique Clavicular Notches at superolateral manubrium corners!
    const clav_cut = bs.sdEllipsoid(
        ps,
        Vec3.init(0.0235 * k * c.male_bone, c.y_top + 0.0030 * k, c.z_top + 0.0005 * k),
        Vec3.init(0.0092 * k, 0.0072 * k, 0.022 * k),
    );
    d_man = bs.sdSub(d_man, clav_cut, 0.0014 * k);

    // 2. BODY OF STERNUM (GLADIOLUS) — Flatter, wider cortical plate with sternebral lines!
    const y_b = std.math.clamp(p.y, c.y_xiph_base, c.y_louis);
    const zb = c.evalZ(y_b);
    const wb = c.halfWidth(y_b);
    const tb = 0.0040 * k * (1.0 - 0.14 * clamp01(ax / @max(wb, 0.004)));
    var d_body = blk: {
        const dx = ax - wb;
        const dy = @max(p.y - c.y_louis, c.y_xiph_base - p.y);
        const dz = @abs(p.z - zb) - tb;
        const ox = @max(dx, 0.0);
        const oy = @max(dy, 0.0);
        const oz = @max(dz, 0.0);
        break :blk @sqrt(ox * ox + oy * oy + oz * oz) + @min(@max(dx, @max(dy, dz)), 0.0) - 0.0014 * k;
    };

    // Crisp transverse sternebral fusion lines (subtle anterior grooves + micro-ridges between sternebrae)
    for (2..5) |ri| {
        const ry = c.notch_y[ri];
        const rz = c.evalZ(ry) + tb + 0.0008 * k;
        const rw = c.halfWidth(ry) * 0.78;
        const ridge = bs.sdCapsule(p, Vec3.init(-rw, ry, rz), Vec3.init(rw, ry, rz), 0.0014 * k);
        d_body = bs.smin(d_body, ridge, 0.0012 * k);
        const groove = bs.sdCapsule(p, Vec3.init(-rw * 0.92, ry + 0.0024 * k, rz + 0.0014 * k), Vec3.init(rw * 0.92, ry + 0.0024 * k, rz + 0.0014 * k), 0.0014 * k);
        d_body = bs.sdSub(d_body, groove, 0.0008 * k);
    }

    // Join Manubrium & Gladiolus with a crisp visible Angle of Louis ridge + distinct manubriosternal joint seam!
    var d = bs.smin(d_man, d_body, 0.0014 * k);
    const louis_ridge = bs.sdCapsule(
        p,
        Vec3.init(-0.0155 * k * c.male_bone, c.y_louis, c.z_louis + 0.0048 * k),
        Vec3.init(0.0155 * k * c.male_bone, c.y_louis, c.z_louis + 0.0048 * k),
        0.0023 * k,
    );
    d = bs.smin(d, louis_ridge, 0.0015 * k);
    const louis_seam = bs.sdCapsule(
        p,
        Vec3.init(-0.0165 * k * c.male_bone, c.y_louis + 0.0028 * k, c.z_louis + 0.0066 * k),
        Vec3.init(0.0165 * k * c.male_bone, c.y_louis + 0.0028 * k, c.z_louis + 0.0066 * k),
        0.0018 * k,
    );
    d = bs.sdSub(d, louis_seam, 0.0008 * k);

    // 3. XIPHOID PROCESS (Thin flat spear-pointed inferior blade, stepped posteriorly with xiphisternal seam!)
    const y_x = std.math.clamp(p.y, c.y_xiph_tip, c.y_xiph_base);
    const zx = c.evalZ(y_x);
    const wx = c.halfWidth(y_x);
    const tx = 0.0022 * k;
    const d_xiph = blk: {
        const dx = ax - wx;
        const dy = @max(p.y - (c.y_xiph_base + 0.002 * k), c.y_xiph_tip - p.y);
        const dz = @abs(p.z - zx) - tx;
        const ox = @max(dx, 0.0);
        const oy = @max(dy, 0.0);
        const oz = @max(dz, 0.0);
        break :blk @sqrt(ox * ox + oy * oy + oz * oz) + @min(@max(dx, @max(dy, dz)), 0.0) - 0.0010 * k;
    };
    d = bs.smin(d, d_xiph, 0.0010 * k);
    const xiph_seam = bs.sdCapsule(
        p,
        Vec3.init(-0.011 * k * c.male_bone, c.y_xiph_base, c.z_xiph_base + 0.0052 * k),
        Vec3.init(0.011 * k * c.male_bone, c.y_xiph_base, c.z_xiph_base + 0.0052 * k),
        0.0017 * k,
    );
    d = bs.sdSub(d, xiph_seam, 0.0008 * k);

    // 4. SCALLOPED LATERAL COSTAL NOTCHES FOR RIBS 1..7 (Carved crisply into lateral sternal edges!)
    for (0..7) |ri| {
        const ny = c.notch_y[ri];
        const nx_edge = c.notch_x[ri] + 0.0022 * k;
        const nz = c.notch_z[ri];
        const nr = (if (ri == 0) @as(f32, 0.0056) else 0.0048) * k;
        const notch = bs.sdEllipsoid(ps, Vec3.init(nx_edge, ny, nz), Vec3.init(nr * 1.10, nr * 0.96, 0.018 * k));
        d = bs.sdSub(d, notch, 0.0010 * k);
    }

    return d;
}

// =============================================================================
// 4. ANATOMICAL RIB CROSS-SECTION & COSTAL GROOVE PROFILE (`addSculptedTube`)
// =============================================================================

const RibProfCtx = struct {
    rib_idx: usize, // 0..11 (Rib 1..12)
    side: f32, // +1 left, -1 right
    k: f32,
    male_bone: f32,

    fn profile(self: RibProfCtx, t: f32, theta: f32) [2]f32 {
        const k = self.k * (0.94 + 0.12 * (self.male_bone - 1.0) * 7.0);
        const c = @cos(theta);
        const s = @sin(theta);
        const is_floating = self.rib_idx >= 10;

        // Recall `addSculptedTube`: u_ax * side = OUTWARD (external), v_ax = SUPERIOR (+Y).
        // Therefore `out_c = c * side` is +1 on external surface and -1 on internal pleural surface.
        const out_c = c * self.side;

        if (self.rib_idx == 0) {
            // RIB 1: Classic flat HORIZONTAL ribbon (broad superoinferiorly-flattened C-ring!)
            var r_horiz = 0.0064 * k;
            var r_vert = 0.0027 * k;
            // Head -> neck -> tubercle modulation
            if (t < 0.08) {
                const f = 1.0 - t / 0.08;
                r_horiz = lerp(0.0050 * k, 0.0054 * k, f);
                r_vert = lerp(0.0030 * k, 0.0042 * k, f);
            } else if (t < 0.22) {
                const tub = @exp(-std.math.pow(f32, (t - 0.15) / 0.045, 2.0));
                r_horiz += 0.0016 * k * tub;
                r_vert += 0.0008 * k * tub;
            } else if (t > 0.72) {
                // Costal cartilage slightly rounder into manubrium
                const ct = clamp01((t - 0.72) / 0.28);
                r_horiz = lerp(r_horiz, 0.0048 * k, ct);
                r_vert = lerp(r_vert, 0.0044 * k, ct);
            }
            return .{ c * r_horiz, s * r_vert };
        }

        // RIBS 2..12: Broad flat curved vertical ribbon with head, neck, tubercle, costal groove, cartilage!
        var r_thin = (if (is_floating) @as(f32, 0.0023) else 0.0027) * k;
        var r_tall = (if (is_floating) @as(f32, 0.0054) else if (self.rib_idx == 1) @as(f32, 0.0062) else 0.0074) * k;

        // Broadest osteological blades along mid-thoracic ribs (Ribs 4..8)
        if (self.rib_idx >= 3 and self.rib_idx <= 7) {
            r_tall *= 1.10;
        }

        // Longitudinal osteological modulation along the rib arc:
        var u_shift: f32 = 0.0;
        if (t < 0.07) {
            // Rounded vertebral head
            const hf = 1.0 - t / 0.07;
            r_thin = lerp(r_thin * 1.15, 0.0045 * k, hf);
            r_tall = lerp(r_tall * 0.76, 0.0052 * k, hf);
        } else if (t < 0.14) {
            // Pinched anatomical neck
            const nf = @sin(((t - 0.07) / 0.07) * std.math.pi);
            r_thin = lerp(r_thin * 1.10, 0.0029 * k, nf);
            r_tall = lerp(r_tall * 0.78, r_tall * 0.70, nf);
        } else if (!is_floating and t < 0.23) {
            // Posterior tubercle bump contacting transverse process!
            const tub = @exp(-std.math.pow(f32, (t - 0.165) / 0.032, 2.0));
            r_thin += 0.0016 * k * tub;
            r_tall += 0.0010 * k * tub;
            u_shift = self.side * 0.0014 * k * tub;
        } else if (!is_floating and t > 0.66) {
            // Subtle costochondral junction collar around t=0.71, then full-bodied smooth costal cartilage!
            const ccj = @exp(-std.math.pow(f32, (t - 0.71) / 0.035, 2.0));
            const ct = clamp01((t - 0.71) / 0.29);
            r_thin = lerp(r_thin, 0.0034 * k, ct) + 0.0005 * k * ccj;
            r_tall = lerp(r_tall, 0.0054 * k, ct) + 0.0005 * k * ccj;
            if (self.rib_idx >= 7) {
                // False ribs 8..10 keep substantial smooth costal arch ribbon width as they merge!
                r_thin *= lerp(1.0, 0.88, ct * ct);
                r_tall *= lerp(1.0, 0.86, ct * ct);
            }
        } else if (is_floating and t > 0.62) {
            // Floating ribs 11..12 end in authentic softly rounded blunt spatula tips (NOT needle points!)
            const ft = clamp01((t - 0.62) / 0.38);
            r_thin *= lerp(1.0, 0.78, ft);
            r_tall *= lerp(1.0, 0.72, ft);
        }

        // Cross-sectional osteology:
        // - Flat-convex outer ribbon face, rounded superior border, sharper inferior crest
        // - Indented COSTAL GROOVE along lower-inner pleural quadrant (out_c < 0, s < 0)!
        // Slightly squircle-flattened vertical blade for authentic ribbon readability!
        const squircle = 1.0 + 0.10 * (c * c) * (s * s);
        var ru = c * r_thin * squircle;
        const rv = s * r_tall * squircle;

        // Flatten/indent internal lower costal groove along bony shaft (t in 0.20..0.70)
        if (t > 0.20 and t < 0.70 and out_c < 0.0 and s < 0.0) {
            const shaft_w = bs.smoothstep(0.20, 0.30, t) * (1.0 - bs.smoothstep(0.62, 0.70, t));
            const groove = (-out_c) * (-s) * shaft_w;
            ru += self.side * (0.0017 * k * groove); // push internal wall outward into a crisp concave groove!
        }
        // Sharper inferior crest lip
        if (s < -0.3) {
            ru *= 0.78;
        }

        // Anatomical rib twist: Rib 2 tilts ~38 deg from horizontal, Ribs 3-10 evert slightly ~14 deg
        const twist_rad: f32 = if (self.rib_idx == 1)
            -self.side * 0.58
        else
            -self.side * (0.18 + 0.02 * @as(f32, @floatFromInt(self.rib_idx)));
        const ct_w = @cos(twist_rad);
        const st_w = @sin(twist_rad);
        const u_rot = ru * ct_w - rv * st_w + u_shift;
        const v_rot = ru * st_w + rv * ct_w;

        return .{ u_rot, v_rot };
    }
};

// =============================================================================
// 5. MAIN THORAX BUILDER
// =============================================================================

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const male_bone = (1.0 + 0.14 * sp.sex) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);

    // -------------------------------------------------------------------------
    // STEP 1: Compute Physiological Spinal S-Curve & All 24 Vertebral Frames (C1..L5)
    // -------------------------------------------------------------------------
    const y_c1 = sp.y_chin + 0.026;
    const y_t1 = sp.y_clavicle + (0.022 - 0.012 * sp.stylize_anime) * k; // T1 tucked cleanly beneath anime collarbone!
    const y_t12 = sp.y_waist + 0.048 * k;
    const y_l5 = sp.y_iliac + 0.004 * k; // L5 inferior endplate right above sacral promontory (y_iliac - 0.010)!

    var vert_pos: [24]Vec3 = undefined;
    var verts: [24]VertLevel = undefined;

    // Z-curve keypoints (true physiological cervical lordosis -> deep thoracic kyphosis -> lumbar lordosis)
    // True CT-cross-section sagittal S-curve (vertebral bodies sit in the middle-back of the torso so
    // spinous tips + posterior rib angles + scapula + back muscles ALL fit cleanly inside ANSUR II skin!):
    const z_c1: f32 = -0.016 * k;
    const z_c4: f32 = 0.004 * k; // real anterior cervical lordosis behind trachea
    const z_t1: f32 = -0.004 * k; // keeps C7 vertebra prominens inside neck-base skin!
    const z_t7: f32 = -sp.chest_rz * 0.24; // true CT thoracic kyphosis depth (~25mm inside back skin!)
    const z_t12: f32 = sp.lumbar_curve * 0.35 - sp.waist_rz * 0.05; // smooth thoracolumbar inflection
    const z_l3: f32 = sp.lumbar_curve + sp.waist_rz * 0.14; // true anterior lumbar lordosis behind navel!
    const z_l5: f32 = sp.lumbar_curve * 0.20 - sp.hip_rz_back * 0.22; // transitions cleanly into sacral promontory!

    for (0..24) |i| {
        var y: f32 = 0.0;
        var z: f32 = 0.0;

        if (i < 7) {
            // C1..C7 (i = 0..6)
            const t = @as(f32, @floatFromInt(i)) / 7.0;
            // Slightly shorter pitch at C1-C2, progressive down to C7
            const t_y = 0.88 * t + 0.12 * t * t;
            y = lerp(y_c1, y_t1, t_y);
            if (i <= 3) {
                const tc = @as(f32, @floatFromInt(i)) / 3.0;
                z = hermite(z_c1, 0.008 * k, z_c4, 0.0, tc);
            } else {
                const tc = @as(f32, @floatFromInt(i - 3)) / 4.0;
                z = hermite(z_c4, 0.0, z_t1, -0.022 * k, tc);
            }
        } else if (i < 19) {
            // T1..T12 (i = 7..18)
            const ti = i - 7;
            const t = @as(f32, @floatFromInt(ti)) / 11.0;
            // Progressive thoracic body height growth from T1 (smaller) to T12 (taller!)
            const t_y = 0.80 * t + 0.20 * t * t;
            y = lerp(y_t1, y_t12, t_y);
            if (ti <= 6) {
                // T1..T7 curving posteriorly to thoracic kyphosis peak
                const tt = @as(f32, @floatFromInt(ti)) / 6.0;
                z = hermite(z_t1, -0.024 * k, z_t7, 0.0, tt);
            } else {
                // T7..T12 curving forward toward thoracolumbar junction
                const tt = @as(f32, @floatFromInt(ti - 6)) / 5.0;
                z = hermite(z_t7, 0.0, z_t12, 0.024 * k, tt);
            }
        } else {
            // L1..L5 (i = 19..23)
            const li = i - 19;
            const t = @as(f32, @floatFromInt(li + 1)) / 5.0;
            y = lerp(y_t12, y_l5, t);
            if (li <= 2) {
                // T12 -> L3 anterior lumbar lordosis bow
                const tl = @as(f32, @floatFromInt(li + 1)) / 3.0;
                z = hermite(z_t12, 0.018 * k, z_l3, 0.0, tl);
            } else {
                // L3 -> L5 sloping posteriorly to meet sacral promontory
                const tl = @as(f32, @floatFromInt(li - 2)) / 2.0;
                z = hermite(z_l3, 0.0, z_l5, -0.024 * k, tl);
            }
        }
        vert_pos[i] = Vec3.init(0.0, y, z);
    }

    // Build orthonormal tangent frame & anatomical osteometry for each of the 24 levels
    var thor_tp_tip_l: [12]Vec3 = undefined;

    for (0..24) |i| {
        const up_raw = if (i == 0)
            vert_pos[0].sub(vert_pos[1])
        else if (i == 23)
            // L5 pitches slightly more posteriorly for authentic lumbosacral angle
            vert_pos[22].sub(vert_pos[23]).add(Vec3.init(0.0, 0.0, 0.004 * k))
        else
            vert_pos[i - 1].sub(vert_pos[i + 1]);

        const uy = up_raw.norm();
        const ux = Vec3.init(1.0, 0.0, 0.0);
        const uz = ux.cross(uy).norm(); // anterior (+Z)

        // Inter-level spacing at this vertebra so vertebral body height leaves crisp intervertebral disc gap!
        const pitch = if (i == 0)
            vecLen(vert_pos[0].sub(vert_pos[1]))
        else if (i == 23)
            vecLen(vert_pos[22].sub(vert_pos[23]))
        else
            0.5 * (vecLen(vert_pos[i - 1].sub(vert_pos[i])) + vecLen(vert_pos[i].sub(vert_pos[i + 1])));

        const bone: Bone = if (i < 7)
            .neck
        else if (i < 14)
            .chest
        else if (i < 19)
            .spine_mid
        else
            .spine_low;

        var v: VertLevel = .{
            .idx = i,
            .pos = vert_pos[i],
            .ux = ux,
            .uy = uy,
            .uz = uz,
            .bone = bone,
            .body_rx = 0,
            .body_hy = 0,
            .body_rz = 0,
            .canal_rx = 0,
            .canal_rz = 0,
            .tp_x = 0,
            .tp_y = 0,
            .tp_z = 0,
            .tp_rad = 0,
            .sp_len_z = 0,
            .sp_drop_y = 0,
            .sp_w = 0,
            .sp_h = 0,
            .k = k,
            .male_bone = male_bone,
        };

        if (i < 7) {
            const ct = @as(f32, @floatFromInt(i)) / 6.0;
            // Scale cervical osteometry proportionally to `neck_rx` / `neck_rz` so C1..C7 transverse & spinous
            // processes stay cleanly inside both real human and slender stylized anime neck cylinders!
            const neck_lat_k = std.math.clamp(sp.neck_rx / (0.0405 * k), 0.72, 1.18);
            const neck_ap_k = std.math.clamp(sp.neck_rz / (0.0435 * k), 0.74, 1.18);
            v.body_rx = lerp(0.0102, 0.0142, ct) * k * neck_lat_k;
            v.body_rz = lerp(0.0082, 0.0108, ct) * k * neck_ap_k;
            v.body_hy = @min(pitch * 0.37, 0.0056 * k);
            v.canal_rx = lerp(0.0100, 0.0092, ct) * k * (0.85 + 0.15 * neck_lat_k);
            v.canal_rz = lerp(0.0082, 0.0074, ct) * k * (0.85 + 0.15 * neck_ap_k);
            v.tp_x = (if (i == 0) @as(f32, 0.0255) else if (i == 6) @as(f32, 0.0250) else lerp(0.0195, 0.0225, ct)) * k * neck_lat_k;
            v.tp_y = -0.001 * k;
            v.tp_z = (if (i == 6) @as(f32, -0.0055) else -0.0020) * k * neck_ap_k;
            v.tp_rad = 0.0031 * k * neck_lat_k;
            v.sp_len_z = (if (i == 6) @as(f32, 0.0215) else if (i == 1) @as(f32, 0.0120) else lerp(0.0095, 0.0130, ct)) * k * neck_ap_k;
            v.sp_drop_y = (if (i == 6) @as(f32, 0.0045) else 0.0028) * k;
            v.sp_w = (if (i == 6) @as(f32, 0.0034) else 0.0027) * k * neck_lat_k;
            v.sp_h = 0.0033 * k;
        } else if (i < 19) {
            const tt = @as(f32, @floatFromInt(i - 7)) / 11.0;
            const ti = i - 7;
            v.body_rx = lerp(0.0148, 0.0218, tt) * k * male_bone;
            v.body_rz = lerp(0.0115, 0.0168, tt) * k * male_bone;
            // ~74% of pitch is vertebral body, ~26% is crisp intervertebral disc gap!
            v.body_hy = pitch * 0.375;
            v.canal_rx = 0.0084 * k;
            v.canal_rz = 0.0078 * k;

            // Thoracic transverse processes sweep strongly posteriorly to meet rib tubercles (shorter on T11-T12)
            const arch_bulge = @sin(tt * std.math.pi);
            const t_tp_scale: f32 = if (ti == 11) 0.58 else if (ti == 10) 0.76 else (1.0 + 0.14 * arch_bulge);
            v.tp_x = 0.0295 * t_tp_scale * k * male_bone;
            v.tp_y = lerp(0.0035, 0.0015, tt) * k;
            v.tp_z = -(v.body_rz + v.canal_rz * 1.45 + 0.0055 * (1.0 - 0.35 * tt) * k);
            v.tp_rad = (if (ti >= 10) @as(f32, 0.0036) else 0.0043) * k * male_bone;

            // Dramatic overlapping roof-tile downward slope peaks across T4..T9 (scaled cleanly to AP depth!)
            const ap_k = @min(k, sp.chest_rz / 0.092);
            const shingle = @exp(-std.math.pow(f32, (tt - 0.48) / 0.30, 2.0));
            v.sp_len_z = (0.0175 + 0.0085 * shingle) * ap_k * male_bone;
            v.sp_drop_y = (0.008 + 0.0215 * shingle) * k;
            if (ti >= 10) {
                // T11-T12 transition toward broad lumbar spinous shape
                v.sp_drop_y *= 0.42;
                v.sp_len_z *= 0.88;
            }
            v.sp_w = lerp(0.0029, 0.0036, tt) * k * male_bone;
            v.sp_h = lerp(0.0042, 0.0064, tt) * k;

            // Record exact bind-space left transverse process tip so Ribs 1..12 contact it cleanly!
            const tp_local = Vec3.init(v.tp_x, v.tp_y, v.tp_z);
            thor_tp_tip_l[ti] = v.pos.add(ux.mul(tp_local.x)).add(uy.mul(tp_local.y)).add(uz.mul(tp_local.z));
        } else {
            // Lumbar L1..L5 (massive kidney bodies, wing transverse processes, broad square hatchet spines!)
            const lt = @as(f32, @floatFromInt(i - 19)) / 4.0;
            const li = i - 19;
            v.body_rx = lerp(0.0228, 0.0272, lt) * k * male_bone;
            v.body_rz = lerp(0.0172, 0.0198, lt) * k * male_bone;
            // ~70% body, ~30% thick lumbar intervertebral disc space!
            v.body_hy = pitch * 0.355;
            v.canal_rx = lerp(0.0094, 0.0108, lt) * k;
            v.canal_rz = 0.0082 * k;
            // L3 has the widest wing-like lumbar transverse processes!
            const wing_w = [5]f32{ 0.034, 0.038, 0.043, 0.039, 0.037 };
            v.tp_x = wing_w[li] * k * male_bone;
            v.tp_y = 0.0015 * k;
            v.tp_z = -(v.body_rz + v.canal_rz * 0.95);
            v.tp_rad = (if (li == 4) @as(f32, 0.0052) else 0.0042) * k * male_bone;
            v.sp_len_z = lerp(0.0225, 0.0188, lt) * k * male_bone;
            v.sp_drop_y = lerp(0.0032, 0.0020, lt) * k;
            v.sp_w = 0.0036 * k * male_bone;
            v.sp_h = lerp(0.0078, 0.0068, lt) * k;
        }

        verts[i] = v;

        // Extract crisp individual vertebra pure-quad mesh via local Surface Nets!
        const pad = 0.0065 * k;
        const max_x = @max(v.tp_x, v.body_rx) + pad;
        const max_y = (if (i == 1) v.body_hy + 0.016 * k else v.body_hy * 1.45) + pad;
        const min_y = -@max(v.body_hy * 1.45, v.sp_drop_y + v.sp_h + 0.004 * k) - pad;
        const max_z = v.body_rz + pad;
        const min_z = -(v.body_rz + v.canal_rz * 2.2 + v.sp_len_z + 0.006 * k) - pad;

        const nx: usize = if (i < 7) 19 else if (i < 19) 20 else 22;
        const ny: usize = if (i < 7) 13 else if (i < 19) 16 else 15;
        const nz: usize = if (i < 7) 19 else if (i < 19) 20 else 22;

        const v_vert_start = mesh.verts.items.len;
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-max_x, min_y, min_z),
            Vec3.init(max_x, max_y, max_z),
            nx,
            ny,
            nz,
            v,
            evalVertebraSdf,
            VertXform{ .atlas = atlas, .v = v },
            VertXform.map,
            2,
            false,
            .bone,
        );
        const v_pid: u8 = @intFromEnum(if (i < 7) spec.AnatPart.head_neck else spec.AnatPart.torso);
        for (mesh.verts.items[v_vert_start..]) |*mv| {
            mv.bones[0] = v_pid;
            mv.bones[1] = v_pid;
        }

        // Export exact vertebral body, spinous tip, and bilateral transverse process tips!
        if (anchors) |anc| {
            anc.vert_body[i] = atlas.pt(v.bone, v.pos);
            const sp_local = if (i == 0)
                Vec3.init(0.0, -0.0005 * k, -0.020 * k)
            else
                Vec3.init(0.0, -v.sp_drop_y, -(v.body_rz + v.canal_rz * 2.0 + v.sp_len_z));
            const sp_bind = v.pos.add(v.uy.mul(sp_local.y)).add(v.uz.mul(sp_local.z));
            anc.spinous[i] = atlas.pt(v.bone, sp_bind);
            for ([2]f32{ 1.0, -1.0 }) |side| {
                const si = ba.sideIdx(side);
                const tp_bind = v.pos.add(v.ux.mul(side * v.tp_x)).add(v.uy.mul(v.tp_y)).add(v.uz.mul(v.tp_z));
                anc.transverse[si][i] = atlas.pt(v.bone, tp_bind);
            }
        }
    }

    // -------------------------------------------------------------------------
    // STEP 2: Curved Triangular Sacrum & Segmented Coccyx (Pelvis-Local SDF)
    // -------------------------------------------------------------------------
    const sex_sac_w = 1.04 - 0.06 * sp.sex; // Female sacrum is slightly broader relative to stature
    const sac_ctx = SacrumCtx{
        .y_top = sp.y_iliac - 0.010,
        .y_apex = sp.y_crotch + 0.022,
        .z_top = -sp.hip_rz_back * 0.30, // aligns seamlessly with L5 lumbosacral promontory!
        .z_mid = -sp.hip_rz_back * 0.56, // wedges cleanly into pelvic SI joint while staying inside gluteal skin!
        .z_apex = -sp.hip_rz_back * 0.42,
        .w_top = 0.053 * k * sex_sac_w,
        .k = k,
        .male_bone = male_bone,
    };

    const sac_pad = 0.010 * k;
    const sac_bmin = Vec3.init(
        -(sac_ctx.w_top + sac_pad),
        sac_ctx.curveY(1.40) - sac_pad,
        sac_ctx.z_mid - 0.026 * k,
    );
    const sac_bmax = Vec3.init(
        sac_ctx.w_top + sac_pad,
        sac_ctx.y_top + 0.020 * k,
        @max(sac_ctx.z_top, sac_ctx.curveZ(1.34)) + 0.028 * k,
    );

    try bs.extractSdfMesh(
        mesh.gpa,
        mesh,
        sac_bmin,
        sac_bmax,
        32,
        38,
        22,
        sac_ctx,
        evalSacrumSdf,
        PelvisXform{ .atlas = atlas },
        PelvisXform.map,
        2,
        false,
        .bone,
    );

    // -------------------------------------------------------------------------
    // STEP 3: Sculpted 3-Part Sternum (Manubrium + Angle of Louis + Gladiolus + Xiphoid)
    // -------------------------------------------------------------------------
    const torso_h = @max(sp.y_clavicle - sp.y_underbust, 0.14);
    const st_y_top = sp.y_clavicle - 0.004; // exact match to clavicle_med.y!
    const st_y_louis = st_y_top - torso_h * 0.22;
    const st_y_xiph_base = st_y_top - torso_h * 0.72;
    const st_y_xiph_tip = st_y_top - torso_h * 0.88;

    const st_z_top = sp.chest_rz * 0.68; // ~20 deg posterior tilt of manubrium!
    const st_z_louis = sp.chest_rz * 0.845; // unmistakable anterior Angle of Louis ridge!
    const st_z_mid = sp.chest_rz * 0.870; // matches sternal_mid!
    const st_z_xiph_base = sp.chest_rz * 0.840;
    const st_z_xiph_tip = sp.chest_rz * 0.785;

    var st_ctx = SternumCtx{
        .y_top = st_y_top,
        .y_louis = st_y_louis,
        .y_xiph_base = st_y_xiph_base,
        .y_xiph_tip = st_y_xiph_tip,
        .z_top = st_z_top,
        .z_louis = st_z_louis,
        .z_mid = st_z_mid,
        .z_xiph_base = st_z_xiph_base,
        .z_xiph_tip = st_z_xiph_tip,
        .notch_y = undefined,
        .notch_x = undefined,
        .notch_z = undefined,
        .k = k,
        .male_bone = male_bone,
    };

    // Exact anatomical vertical placement of the 7 sternocostal notches:
    // Rib 1: upper-lateral manubrium; Rib 2: right at Angle of Louis; Ribs 3..6: along gladiolus;
    // Rib 7: xiphisternal junction!
    const body_h = st_y_louis - st_y_xiph_base;
    const notch_ys = [7]f32{
        lerp(st_y_top, st_y_louis, 0.34), // Rib 1
        st_y_louis, // Rib 2 (Angle of Louis!)
        st_y_louis - body_h * 0.25, // Rib 3
        st_y_louis - body_h * 0.50, // Rib 4
        st_y_louis - body_h * 0.73, // Rib 5
        st_y_louis - body_h * 0.90, // Rib 6
        st_y_xiph_base + 0.002 * k, // Rib 7 (xiphisternal junction!)
    };
    for (0..7) |ri| {
        st_ctx.notch_y[ri] = notch_ys[ri];
        st_ctx.notch_x[ri] = st_ctx.halfWidth(notch_ys[ri]);
        st_ctx.notch_z[ri] = st_ctx.evalZ(notch_ys[ri]);
    }

    const st_pad = 0.008 * k;
    const st_bmin = Vec3.init(-0.036 * k * male_bone - st_pad, st_y_xiph_tip - st_pad, st_z_top - 0.016 * k);
    const st_bmax = Vec3.init(0.036 * k * male_bone + st_pad, st_y_top + 0.010 * k, st_z_mid + 0.018 * k);

    try bs.extractSdfMesh(
        mesh.gpa,
        mesh,
        st_bmin,
        st_bmax,
        24,
        48,
        16,
        st_ctx,
        evalSternumSdf,
        ChestXform{ .atlas = atlas },
        ChestXform.map,
        2,
        false,
        .bone,
    );

    // -------------------------------------------------------------------------
    // STEP 4: 12 Pairs of Anatomically Sculpted Helical Ribs (Rib 1..12)
    // -------------------------------------------------------------------------
    // Store bind-space left rib paths so False Ribs 8..10 merge cleanly into the preceding costal cartilage!
    const N_FULL: usize = 20;
    const N_FLOAT: usize = 14;
    var left_rib_bind: [10][N_FULL]Vec3 = undefined;

    // Lateral half-widths per rib (egg-shaped thoracic cage scaling cleanly between chest_rx & waist_rx;
    // slightly narrower on stylized anime slender ribcages so lateral ribs never breach armpit hollow!)
    const rib_w_k = 1.0 - 0.14 * sp.stylize_anime;
    const rib_rx = [12]f32{
        sp.chest_rx * 0.47 * rib_w_k, // Rib 1: narrow thoracic inlet tucked under clavicle
        sp.chest_rx * 0.65 * rib_w_k, // Rib 2
        sp.chest_rx * 0.77 * rib_w_k, // Rib 3
        sp.chest_rx * 0.84 * rib_w_k, // Rib 4
        sp.chest_rx * 0.875 * rib_w_k, // Rib 5
        sp.chest_rx * 0.89 * rib_w_k, // Rib 6 (broadest lateral dome)
        lerp(sp.chest_rx * 0.88, sp.waist_rx * 0.90, 0.25) * rib_w_k, // Rib 7
        lerp(sp.chest_rx * 0.85, sp.waist_rx * 0.89, 0.48) * rib_w_k, // Rib 8 (false rib)
        lerp(sp.chest_rx * 0.80, sp.waist_rx * 0.87, 0.68) * rib_w_k, // Rib 9 (false rib)
        lerp(sp.chest_rx * 0.73, sp.waist_rx * 0.83, 0.84) * rib_w_k, // Rib 10 (false rib)
        sp.waist_rx * 0.70 * rib_w_k, // Rib 11 (floating)
        sp.waist_rx * 0.52 * rib_w_k, // Rib 12 (floating)
    };

    // Anterior Z bulge of ribcage wall per rib
    const rib_ant_z = [12]f32{
        st_z_top * 0.98,
        st_z_louis * 0.99,
        sp.chest_rz * 0.88,
        sp.chest_rz * 0.92,
        sp.chest_rz * 0.93,
        sp.chest_rz * 0.92,
        sp.chest_rz * 0.89,
        lerp(sp.chest_rz * 0.86, sp.waist_rz * 0.90, 0.28),
        lerp(sp.chest_rz * 0.82, sp.waist_rz * 0.86, 0.50),
        lerp(sp.chest_rz * 0.78, sp.waist_rz * 0.82, 0.70),
        sp.waist_rz * 0.14,
        -sp.waist_rz * 0.20,
    };

    // Posterior bulge behind thoracic transverse process (creates deep dorsal paravertebral sulcus!)
    const rib_post_extra = [12]f32{
        0.004, 0.011, 0.015, 0.018, 0.020, 0.020,
        0.019, 0.017, 0.014, 0.011, 0.007, 0.004,
    };

    // Mid-lateral downward drop below vertebral head (authentic downward oblique slope without hockey-stick kink!)
    const rib_lat_drop = [12]f32{
        0.020, 0.032, 0.042, 0.050, 0.057, 0.062,
        0.066, 0.068, 0.066, 0.058, 0.036, 0.020,
    };

    for (0..12) |r| {
        const v_idx = 7 + r; // T1..T12
        const v = verts[v_idx];
        const tp_l = thor_tp_tip_l[r];
        const is_floating = r >= 10;
        const n_st: usize = if (is_floating) N_FLOAT else N_FULL;

        // Precompute bind-space curve on Left (+X) side, then mirror cleanly to Right (-X)
        var bind_pts_l: [N_FULL]Vec3 = undefined;

        // Exact posterior anchor (head at posterolateral vertebral body)
        const p_head = Vec3.init(v.body_rx * 0.84, v.pos.y - 0.001 * k, v.pos.z - v.body_rz * 0.12);

        if (!is_floating) {
            // Determine exact anterior target (sternal notch for Ribs 1..7, seamless fused costal arch for Ribs 8..10!)
            const p_end: Vec3 = if (r < 7)
                // Plug 2mm cleanly inside carved sternal costal notch!
                Vec3.init(st_ctx.notch_x[r] - 0.0020 * k, st_ctx.notch_y[r], st_ctx.notch_z[r])
            else if (r == 7)
                // Rib 8 cartilage fuses solidly onto inferior border of Rib 7 cartilage (ZERO air gap!)
                left_rib_bind[6][16].add(Vec3.init(0.001 * k, -0.0026 * k, 0.0))
            else if (r == 8)
                // Rib 9 cartilage fuses solidly onto inferior border of Rib 8 cartilage
                left_rib_bind[7][16].add(Vec3.init(0.001 * k, -0.0026 * k, 0.0))
            else
                // Rib 10 cartilage fuses solidly onto inferior border of Rib 9 cartilage
                left_rib_bind[8][15].add(Vec3.init(0.001 * k, -0.0026 * k, 0.0));

            // Exact tubercle anchor (for Rib 1 keep smoothly on planar thoracic-inlet tilt — NO shoulder-kink!)
            const p_tub = if (r == 0)
                Vec3.init(tp_l.x + 0.001 * k, lerp(p_head.y, p_end.y, 0.12), tp_l.z + 0.004 * k)
            else
                Vec3.init(tp_l.x + 0.0015 * k, tp_l.y, tp_l.z + 0.0032 * k);

            // Posterior costal angle (most posterior sweep of rib)
            const p_angle = Vec3.init(
                @max(p_tub.x + 0.011 * k, rib_rx[r] * 0.58),
                if (r == 0) lerp(p_head.y, p_end.y, 0.28) else v.pos.y - rib_lat_drop[r] * 0.22 * k,
                tp_l.z - rib_post_extra[r] * k,
            );

            // Smooth anatomical vertical profile:
            // Rib 1: strictly monotonic planar ~25 deg downward-tilted flat oval C-collar!
            // Rib 2: monotonic smooth downward slope straight into Angle of Louis!
            // Ribs 3..5: gentle anterolateral dip then smooth rise into gladiolus notches.
            // Ribs 6..10: sweeping, even-spaced parabolic Subcostal Arch framing the xiphoid!
            const y_nadir = if (r == 0)
                lerp(p_head.y, p_end.y, 0.80)
            else if (r == 1)
                lerp(p_head.y, p_end.y, 0.86)
            else if (r < 5)
                @min(p_head.y - rib_lat_drop[r] * k, p_end.y - 0.008 * k)
            else if (r < 7)
                @min(p_head.y - rib_lat_drop[r] * k, p_end.y - (if (r == 5) @as(f32, 0.022) else 0.038) * k)
            else
                left_rib_bind[r - 1][13].y - (if (r == 7) @as(f32, 0.018) else if (r == 8) @as(f32, 0.016) else 0.014) * k;

            const z_mid_lat = lerp(p_angle.z, rib_ant_z[r], 0.52);
            const x_ccj = if (r == 0)
                lerp(rib_rx[r] * 0.80, p_end.x, 0.42)
            else if (r >= 6)
                lerp(rib_rx[r] * 0.80, p_end.x, 0.24)
            else
                lerp(rib_rx[r] * 0.72, p_end.x, 0.30);
            const z_ccj = if (r >= 6)
                lerp(z_mid_lat, p_end.z, 0.70)
            else
                lerp(rib_ant_z[r] * 0.96, p_end.z, 0.38);

            const y_lat_dome = if (r == 0)
                lerp(p_head.y, p_end.y, 0.54)
            else if (r == 1)
                lerp(p_head.y, p_end.y, 0.50)
            else
                lerp(p_angle.y, y_nadir, 0.68);

            // Smooth 6-control-point Catmull-Rom / Hermite trajectory through exact osteological landmarks:
            const ctrl = [6]Vec3{
                p_head,
                p_tub,
                p_angle,
                Vec3.init(rib_rx[r], y_lat_dome, z_mid_lat),
                Vec3.init(x_ccj, y_nadir, z_ccj),
                p_end,
            };
            const kt = if (r >= 6)
                [6]f32{ 0.0, 0.13, 0.26, 0.48, 0.68, 1.0 }
            else
                [6]f32{ 0.0, 0.14, 0.28, 0.52, 0.74, 1.0 };

            // Compute C1 Catmull-Rom tangents in parameter space
            var tang: [6]Vec3 = undefined;
            for (0..6) |ci| {
                if (ci == 0) {
                    tang[ci] = ctrl[1].sub(ctrl[0]).mul(1.0 / (kt[1] - kt[0]));
                } else if (ci == 5) {
                    tang[ci] = ctrl[5].sub(ctrl[4]).mul(1.0 / (kt[5] - kt[4]));
                } else {
                    tang[ci] = ctrl[ci + 1].sub(ctrl[ci - 1]).mul(1.0 / (kt[ci + 1] - kt[ci - 1]));
                }
            }
            // For False Ribs 8..10, align the terminal tangent smoothly parallel to the costal margin above!
            if (r >= 7) {
                const ref_idx: usize = if (r == 7) 16 else if (r == 8) 16 else 15;
                const parent_dir = left_rib_bind[r - 1][ref_idx + 1].sub(left_rib_bind[r - 1][ref_idx - 1]).norm();
                const end_spd = vecLen(tang[5]);
                tang[5] = tang[5].mul(0.35).add(parent_dir.mul(end_spd * 0.65));
            } else if (r >= 5) {
                tang[5] = tang[5].mul(0.90);
            }

            for (0..N_FULL) |si| {
                const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(N_FULL - 1));
                var seg: usize = 0;
                while (seg < 4 and t > kt[seg + 1]) : (seg += 1) {}
                const h_seg = kt[seg + 1] - kt[seg];
                const u = clamp01((t - kt[seg]) / h_seg);
                const pa = ctrl[seg];
                const pb = ctrl[seg + 1];
                const ma = tang[seg].mul(h_seg);
                const mb = tang[seg + 1].mul(h_seg);
                bind_pts_l[si] = Vec3.init(
                    hermite(pa.x, ma.x, pb.x, mb.x, u),
                    hermite(pa.y, ma.y, pb.y, mb.y, u),
                    hermite(pa.z, ma.z, pb.z, mb.z, u),
                );
            }
            left_rib_bind[r] = bind_pts_l;
        } else {
            // FLOATING RIBS 11 & 12: Crisp, shorter curved posterior-lateral arcs ending in tapered free tips!
            const arc_end_z = rib_ant_z[r];
            const tip_x = if (r == 10) rib_rx[r] * 0.94 else rib_rx[r] * 0.98;
            const ctrl_f = [4]Vec3{
                p_head,
                Vec3.init(rib_rx[r] * 0.46, v.pos.y - rib_lat_drop[r] * 0.20 * k, p_head.z - (if (r == 10) @as(f32, 0.020) else 0.015) * k),
                Vec3.init(rib_rx[r] * 0.92, v.pos.y - rib_lat_drop[r] * 0.62 * k, lerp(p_head.z - 0.016 * k, arc_end_z, 0.52)),
                Vec3.init(tip_x, v.pos.y - rib_lat_drop[r] * 0.96 * k, arc_end_z),
            };
            const ktf = [4]f32{ 0.0, 0.30, 0.70, 1.0 };
            var tang_f: [4]Vec3 = undefined;
            for (0..4) |ci| {
                if (ci == 0) {
                    tang_f[ci] = ctrl_f[1].sub(ctrl_f[0]).mul(1.0 / (ktf[1] - ktf[0]));
                } else if (ci == 3) {
                    tang_f[ci] = ctrl_f[3].sub(ctrl_f[2]).mul(1.0 / (ktf[3] - ktf[2]));
                } else {
                    tang_f[ci] = ctrl_f[ci + 1].sub(ctrl_f[ci - 1]).mul(1.0 / (ktf[ci + 1] - ktf[ci - 1]));
                }
            }
            for (0..N_FLOAT) |si| {
                const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(N_FLOAT - 1));
                var seg: usize = 0;
                while (seg < 2 and t > ktf[seg + 1]) : (seg += 1) {}
                const h_seg = ktf[seg + 1] - ktf[seg];
                const u = clamp01((t - ktf[seg]) / h_seg);
                const pa = ctrl_f[seg];
                const pb = ctrl_f[seg + 1];
                const ma = tang_f[seg].mul(h_seg);
                const mb = tang_f[seg + 1].mul(h_seg);
                bind_pts_l[si] = Vec3.init(
                    hermite(pa.x, ma.x, pb.x, mb.x, u),
                    hermite(pa.y, ma.y, pb.y, mb.y, u),
                    hermite(pa.z, ma.z, pb.z, mb.z, u),
                );
            }
        }

        // Emit BOTH Left (+1) and Right (-1) sculpted ribs + collision proxies!
        const r_segs: usize = if (is_floating) 10 else 12;
        for ([2]f32{ 1.0, -1.0 }) |side| {
            var posed_pts: [N_FULL]Vec3 = undefined;
            for (0..n_st) |si| {
                const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(n_st - 1));
                const bp = Vec3.init(bind_pts_l[si].x * side, bind_pts_l[si].y, bind_pts_l[si].z);
                // Smooth bone-weight transition from vertebral bone posteriorly to chest bone anteriorly!
                posed_pts[si] = if (v.bone == .chest or is_floating)
                    atlas.pt(v.bone, bp)
                else
                    atlas.pt2(v.bone, 1.0 - t, .chest, t, bp);
            }

            const prof_ctx = RibProfCtx{
                .rib_idx = r,
                .side = side,
                .k = k,
                .male_bone = male_bone,
            };
            try bs.addSculptedTube(
                mesh,
                posed_pts[0..n_st],
                Vec3.init(0.0, 1.0, 0.0),
                r_segs,
                prof_ctx,
                RibProfCtx.profile,
                .bone,
            );

            // Emit clean subsampled invisible rib collision proxy (<= 10 stations) for L5 skin wrap
            const N_PRX: usize = 8;
            var prx_pts: [N_PRX]Vec3 = undefined;
            var prx_ru: [N_PRX]f32 = undefined;
            var prx_rv: [N_PRX]f32 = undefined;
            for (0..N_PRX) |pi| {
                const src_i = (pi * (n_st - 1)) / (N_PRX - 1);
                prx_pts[pi] = posed_pts[src_i];
                prx_ru[pi] = (if (r == 0) @as(f32, 0.0052) else 0.0032) * k;
                prx_rv[pi] = (if (r == 0) @as(f32, 0.0032) else 0.0064) * k;
            }
            try bs.addBoneProxy(scene, "b_rib", &prx_pts, &prx_ru, &prx_rv, Vec3.init(0.0, 1.0, 0.0));

            // Export exact ribcage attachment curves (posterior angle, lateral flank, anterior costal cartilages, costal arch)
            if (anchors) |anc| {
                const si = ba.sideIdx(side);
                if (!is_floating) {
                    anc.rib_post_angle[si][r] = posed_pts[5]; // posterior costal angle
                    if (r >= 1 and r <= 8) anc.rib_lat[si][r - 1] = posed_pts[10]; // ribs 2..9 lateral flank
                    if (r < 6) anc.rib_ant_mid[si][r] = posed_pts[16]; // ribs 1..6 anterior costal cartilage
                    if (r >= 4 and r <= 8) anc.costal_arch[si][r - 4] = posed_pts[15]; // ribs 5..9 anterior-inferior costal arch
                    if (r == 9) anc.rib_10_12_tip[si][0] = posed_pts[12]; // rib 10 lower lateral
                } else {
                    anc.rib_post_angle[si][r] = posed_pts[4];
                    anc.rib_10_12_tip[si][r - 9] = posed_pts[n_st - 1]; // ribs 11 & 12 free tips
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // STEP 5: Invisible Skin-Wrap Collision Proxies (Spine, Spinous Ridge, Sacrum, Sternum)
    // -------------------------------------------------------------------------
    {
        const N_SP: usize = 12;
        var col_pts: [N_SP]Vec3 = undefined;
        var col_ru: [N_SP]f32 = undefined;
        var col_rv: [N_SP]f32 = undefined;
        var spn_pts: [N_SP]Vec3 = undefined;
        var spn_ru: [N_SP]f32 = undefined;
        var spn_rv: [N_SP]f32 = undefined;

        for (0..N_SP) |pi| {
            // Map pi = 0..11 from L5 (idx 23) up to C1 (idx 0)
            const vi: usize = 23 - (pi * 23) / (N_SP - 1);
            const v = verts[vi];
            col_pts[pi] = atlas.pt(v.bone, v.pos);
            col_ru[pi] = v.body_rx;
            col_rv[pi] = v.body_rz;

            const sp_local = Vec3.init(0.0, -v.sp_drop_y, -(v.body_rz + v.canal_rz * 2.0 + v.sp_len_z));
            const sp_bind = v.pos.add(v.uy.mul(sp_local.y)).add(v.uz.mul(sp_local.z));
            spn_pts[pi] = atlas.pt(v.bone, sp_bind);
            spn_ru[pi] = 0.0065 * k * male_bone;
            spn_rv[pi] = 0.0090 * k * male_bone;
        }
        try bs.addBoneProxy(scene, "b_vertebral_column", &col_pts, &col_ru, &col_rv, Vec3.init(0, 0, 1));
        try bs.addBoneProxy(scene, "b_spinous_processes", &spn_pts, &spn_ru, &spn_rv, Vec3.init(0, 0, 1));
    }

    // Sacrum & Coccyx collision proxy
    {
        const N_SAC: usize = 6;
        var sac_pts: [N_SAC]Vec3 = undefined;
        var sac_ru: [N_SAC]f32 = undefined;
        var sac_rv: [N_SAC]f32 = undefined;
        for (0..N_SAC) |si| {
            const u = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(N_SAC - 1)) * 1.25;
            sac_pts[si] = atlas.pt(.pelvis, Vec3.init(0.0, sac_ctx.curveY(u), sac_ctx.curveZ(u)));
            sac_ru[si] = if (u <= 1.0) sac_ctx.halfWidth(u) else 0.006 * k;
            sac_rv[si] = lerp(0.013 * k, 0.004 * k, clamp01(u));
        }
        try bs.addBoneProxy(scene, "b_sacrum", &sac_pts, &sac_ru, &sac_rv, Vec3.init(0, 0, 1));
    }

    // Sternum collision proxy
    {
        const N_ST: usize = 6;
        var st_pts: [N_ST]Vec3 = undefined;
        var st_ru: [N_ST]f32 = undefined;
        var st_rv: [N_ST]f32 = undefined;
        for (0..N_ST) |si| {
            const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(N_ST - 1));
            const y = lerp(st_y_top, st_y_xiph_tip, t);
            st_pts[si] = atlas.pt(.chest, Vec3.init(0.0, y, st_ctx.evalZ(y)));
            st_ru[si] = st_ctx.halfWidth(y);
            st_rv[si] = lerp(0.006 * k, 0.003 * k, t);
        }
        try bs.addBoneProxy(scene, "b_sternum", &st_pts, &st_ru, &st_rv, Vec3.init(0, 0, 1));

        // Export exact Sacrum & Sternum curves to OsteoAnchors!
        if (anchors) |anc| {
            for (0..4) |si| {
                const u = @as(f32, @floatFromInt(si)) / 3.0 * 0.92;
                const sy = sac_ctx.curveY(u);
                const sz = sac_ctx.curveZ(u) - 0.008 * k;
                anc.sacrum_crest[si] = atlas.pt(.pelvis, Vec3.init(0.0, sy, sz));
                const sw = sac_ctx.halfWidth(u) * 0.85;
                anc.sacrum_lat[0][si] = atlas.pt(.pelvis, Vec3.init(sw, sy, sz + 0.004 * k));
                anc.sacrum_lat[1][si] = atlas.pt(.pelvis, Vec3.init(-sw, sy, sz + 0.004 * k));
            }
            for (0..6) |si| {
                const t = @as(f32, @floatFromInt(si)) / 5.0;
                const y = lerp(st_y_top, st_y_xiph_tip, t);
                const sz = st_ctx.evalZ(y) + 0.005 * k;
                const hw = st_ctx.halfWidth(y) * 0.85;
                anc.sternum_line[si] = atlas.pt(.chest, Vec3.init(0.0, y, sz));
                anc.sternum_edge[0][si] = atlas.pt(.chest, Vec3.init(hw, y, sz));
                anc.sternum_edge[1][si] = atlas.pt(.chest, Vec3.init(-hw, y, sz));
            }
        }
    }
}
