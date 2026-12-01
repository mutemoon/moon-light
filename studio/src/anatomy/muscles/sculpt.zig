//! First-Principles Biomechanical Myology Sculpting Engine (`muscle_sculpt.zig`).
//!
//! Replaces low-res elliptical sausages with museum-grade anatomical pure-quad musculature:
//!   1. Physiological Hypertrophy / Atrophy / Gravity Ptosis Model (`MuscleBioProfile`, Ward 2009 / Holzbaur 2007 / Narici 2010):
//!      - Asymmetric unilateral outward belly hypertrophy (inner bone-facing wall stays locked; outer wall bulges & squares off!).
//!      - True sarcopenia / atrophy: free surface flattens/concaves, muscle narrows exposing bone crests & intermuscular grooves,
//!        MTJ recedes slightly toward mid-belly revealing crisp pale tendons.
//!      - Tendon cross-sections stay locked to `bone_robustness` (~5% drift across 0.55..1.55 muscle_mass!).
//!      - Joint-flexion volume conservation `sqrt(L_rest / L_posed)` applies ONLY to muscle bellies, never tendons!
//!   2. Four First-Principles Sculpting Primitives (100% watertight pure-quads, auto-tagged `AnatPart`, auto-snapped to L1 bone cortex):
//!      - `addSculptedMuscle`: 16-26 station x 12-16 radial asymmetric fusiform / unipennate / bipennate / multipennate muscles.
//!      - `addMuscleSheet`: Dual-curve closed-solid fan/sheet muscles (pectoralis w/ 180-deg twist, trapezius, latissimus, obliques, glutes, deltoid, temporalis).
//!      - `addSegmentedMuscle`: Multi-intersection strap muscle (rectus abdominis w/ 3 oblique tendinous intersections!).
//!      - `addAponeurosisSheet` & `addRetinaculum`: Pearlescent collagen aponeuroses (thoracolumbar fascia, IT band, linea alba, horseshoe triceps, patellar ligament) & wrist/ankle retinacula.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const bvh_mod = @import("../bvh.zig");
const ba = @import("../anchors.zig");
const trace_mod = @import("../trace.zig");

pub const Vec3 = math.Vec3;
pub const CharSpec = spec.CharSpec;
pub const AnatPart = spec.AnatPart;
pub const Region = spec.Region;
pub const QuadMesh = qm.QuadMesh;
pub const AnatomyScene = sys.AnatomyScene;
pub const LandmarkAtlas = ansur.LandmarkAtlas;
pub const OsteoAnchors = ba.OsteoAnchors;
pub const BoneCortexSnapper = ba.BoneCortexSnapper;
pub const LayerSurface = bvh_mod.PartBarrierBvh;
pub const AttachmentAudit = ba.AttachmentAudit;
pub const TendonKind = ba.TendonKind;

/// Evaluates a piecewise-linear profile curve `vals` at normalized coordinate `u in [0, 1]`.
pub fn evalProfileCurve(vals: []const f32, u: f32) f32 {
    if (vals.len == 0) return 0.0;
    if (vals.len == 1) return vals[0];
    const f = clamp01(u) * @as(f32, @floatFromInt(vals.len - 1));
    const idx: usize = @min(@as(usize, @intFromFloat(@floor(f))), vals.len - 2);
    const t = f - @as(f32, @floatFromInt(idx));
    return lerp(vals[idx], vals[idx + 1], t);
}

/// Maps `PennationType` to shader fiber flow channel `v_color.g`.
pub fn pennationShaderVal(p: PennationType) f32 {
    return switch (p) {
        .fusiform => 0.0,
        .unipennate => 0.33,
        .bipennate => 0.66,
        .multipennate => 1.0,
    };
}

/// Deterministic organic color hue diversity (`0.0 = deep wine -> 0.5 = museum crimson -> 1.0 = warm salmon`)
/// derived from muscle name hash when no explicit `color_tone` is provided, preventing uniform plastic look!
pub fn defaultMuscleTone(name: []const u8) f32 {
    const h = std.hash.Wyhash.hash(0xA4A701, name);
    const u = @as(f32, @floatFromInt(h & 0xFF)) / 255.0;
    return 0.28 + 0.56 * u;
}

pub inline fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0.0, 1.0);
}

pub inline fn smoothstep(e0: f32, e1: f32, x: f32) f32 {
    const d = e1 - e0;
    if (@abs(d) < 1e-6) return if (x >= e1) 1.0 else 0.0;
    const t = clamp01((x - e0) / d);
    return t * t * (3.0 - 2.0 * t);
}

pub inline fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

pub inline fn lerpV(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.mul(1.0 - t).add(b.mul(t));
}

pub inline fn vecLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

pub inline fn safeNorm(v: Vec3, fallback: Vec3) Vec3 {
    const l2 = v.dot(v);
    return if (l2 > 1e-12) v.mul(1.0 / @sqrt(l2)) else fallback;
}

/// Computes exact physiological joint-bend volume conservation factor `sqrt(L_rest / L_posed)`!
/// Apply ONLY to muscle belly cross-section (handled automatically by `evalBioState`).
pub fn computeVolRatio(o_bind: Vec3, i_bind: Vec3, o_posed: Vec3, i_posed: Vec3) f32 {
    const l0 = @max(vecLen(i_bind.sub(o_bind)), 0.025);
    const l1 = @max(vecLen(i_posed.sub(o_posed)), 0.025);
    return @sqrt(std.math.clamp(l0 / l1, 0.78, 1.36));
}

// =============================================================================
// 1. BIOMECHANICAL HYPERTROPHY / ATROPHY / PTOSIS PROFILE (Ward 2009 / Narici 2010)
// =============================================================================

pub const MuscleBioProfile = struct {
    /// Sensitivity of belly cross-section to `sp.muscle_mass` (e.g., pec 1.30, delt/lat/arm 1.25, quad 1.22,
    /// gastroc 1.15, abs/forearm 0.85, scm 0.45, masseter/temporalis 0.35, aponeurosis 0.04).
    pcsa_gain: f32 = 1.0,
    /// Tendon sensitivity to `sp.muscle_mass` (locked near 0.05 -> < 8% change across 0.55..1.55!).
    tendon_mass_gain: f32 = 0.05,
    /// Sexual dimorphism hypertrophy sensitivity on `sp.sex`
    sex_gain: f32 = 0.16,
    /// Atrophy mid-belly concavity factor (0 = convex tube, 0.3..0.6 = broad sheet hollows when sarcopenic!)
    concave_factor: f32 = 0.0,
    /// Gravity ptosis susceptibility under aged `sp.skin_laxity > 0.25` (triceps long head, lower glute, lower pec)
    ptosis_gain: f32 = 0.0,
    /// Stylized anime slight volume sleekening (keeps silhouette delicate without losing anatomical reads)
    anime_soften: f32 = 0.10,
};

pub const BioState = struct {
    k: f32, // stature scale `sp.height / 1.629`
    delta: f32, // effective hypertrophy (+) / atrophy (-) index
    tendon_scale: f32, // bone-locked tendon width/thickness scale (nearly invariant to muscle_mass!)
    outward_scale: f32, // free-surface outward bulge scale (strong hypertrophy & atrophy response!)
    inward_scale: f32, // bone-facing inner wall thickness scale (locked on hypertrophy!)
    width_scale: f32, // transverse width scale (expands on hypertrophy, narrows on atrophy exposing grooves!)
    squareness: f32, // superellipse exponent: 2.0 normal -> 2.65 sculpted athletic facets, 1.65 atrophied flat
    concavity: f32, // mid-belly free-surface dimpling under atrophy (0 when delta >= 0)
    mtj_shrink: f32, // shifts MTJ slightly inward during atrophy so pale tendons look longer & sharper
    ptosis_y: f32, // downward gravity drape offset in meters when `sp.skin_laxity > 0.25`
};

pub fn evalBioState(sp: CharSpec, prof: MuscleBioProfile, vol_ratio: f32) BioState {
    return evalBioStateRegion(sp, prof, vol_ratio, 1.0);
}

pub fn evalBioStateRegion(sp: CharSpec, prof: MuscleBioProfile, vol_ratio: f32, region_gain: f32) BioState {
    const mp = sp.muscle_params;
    const k = sp.height / 1.629;
    const bone_rob = (1.0 + 0.10 * sp.sex) * (1.0 - 0.08 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const eff_mass = sp.muscle_mass * std.math.clamp(region_gain, 0.45, 1.75) * (1.0 + prof.sex_gain * sp.sex) * (1.0 - prof.anime_soften * sp.stylize_anime);
    const delta = (eff_mass - 1.0) * prof.pcsa_gain;
    const vr = std.math.clamp(vol_ratio, 0.80, 1.32);

    const mass_dev = std.math.clamp(sp.muscle_mass - 1.0, -0.55, 0.85);
    const tendon_scale = bone_rob * (1.0 + mass_dev * prof.tendon_mass_gain) * std.math.clamp(mp.tendon_scale, 0.65, 1.45);

    const bulge_m = std.math.clamp(mp.belly_bulge, 0.50, 1.65);
    const width_m = std.math.clamp(mp.belly_width, 0.65, 1.45);

    const outward_scale = (if (delta >= 0.0)
        (1.0 + 0.95 * delta) * vr
    else
        @max(0.26, 1.0 + 1.15 * delta) * vr) * bulge_m;

    const inward_scale = if (delta >= 0.0)
        1.0
    else
        @max(0.68, 1.0 + 0.30 * delta);

    const width_scale = (if (delta >= 0.0)
        (1.0 + 0.38 * delta) * (0.55 + 0.45 * vr)
    else
        @max(0.60, 1.0 + 0.42 * delta)) * width_m;

    const def_bias = (std.math.clamp(mp.definition, 0.0, 1.0) - 0.50) * 0.70;
    const base_sq = if (delta >= 0.0)
        2.0 + 0.65 * clamp01(delta / 0.80)
    else
        2.0 - 0.32 * clamp01(-delta / 0.55);
    const squareness = std.math.clamp(base_sq + def_bias, 1.50, 2.95);

    const concavity = if (delta < 0.0)
        prof.concave_factor * clamp01(-delta / 0.55)
    else
        0.0;

    const mtj_shrink = (if (delta < 0.0)
        clamp01(-delta / 0.55) * 0.085
    else
        -clamp01(delta / 0.75) * 0.032) + std.math.clamp(mp.tendon_bias, -0.14, 0.16);

    const ptosis_y = if (sp.skin_laxity > 0.25)
        -prof.ptosis_gain * (sp.skin_laxity - 0.25) * 0.018 * k
    else
        0.0;

    return .{
        .k = k,
        .delta = delta,
        .tendon_scale = tendon_scale,
        .outward_scale = outward_scale,
        .inward_scale = inward_scale,
        .width_scale = width_scale,
        .squareness = squareness,
        .concavity = concavity,
        .mtj_shrink = mtj_shrink,
        .ptosis_y = ptosis_y,
    };
}

/// Asymmetric skewed smooth bell envelope peaking at `peak_t` in (0, 1) with zero endpoints.
fn skewedBellyEnv(u: f32, peak_t: f32) f32 {
    if (u <= 0.0 or u >= 1.0) return 0.0;
    const pk = std.math.clamp(peak_t, 0.14, 0.86);
    const s = if (u < pk)
        0.5 * (u / pk)
    else
        0.5 + 0.5 * ((u - pk) / (1.0 - pk));
    const wave = @sin(s * std.math.pi);
    return std.math.pow(f32, @max(wave, 0.0), 0.78);
}

inline fn signedPow(x: f32, e: f32) f32 {
    const ax = @abs(x);
    if (ax < 1e-6) return 0.0;
    const p = std.math.pow(f32, ax, e);
    return if (x < 0.0) -p else p;
}

/// Evaluates a smooth Catmull-Rom curve through `ctrl[0..n]` at `t` in `[0, 1]`.
pub fn evalPolylineCatmull(ctrl: []const Vec3, t_in: f32) Vec3 {
    const n = ctrl.len;
    if (n == 0) return .{};
    if (n == 1) return ctrl[0];
    const t = clamp01(t_in);
    if (n == 2) return lerpV(ctrl[0], ctrl[1], t);

    const scaled = t * @as(f32, @floatFromInt(n - 1));
    const idx1: usize = @min(@as(usize, @intFromFloat(@floor(scaled))), n - 2);
    const u = scaled - @as(f32, @floatFromInt(idx1));
    const idx0 = if (idx1 > 0) idx1 - 1 else 0;
    const idx2 = idx1 + 1;
    const idx3 = @min(idx1 + 2, n - 1);

    const p0 = ctrl[idx0];
    const p1 = ctrl[idx1];
    const p2 = ctrl[idx2];
    const p3 = ctrl[idx3];
    const uu = u * u;
    const uuu = uu * u;

    const c0 = p1.mul(2.0);
    const c1 = p2.sub(p0).mul(u);
    const c2 = p0.mul(2.0).sub(p1.mul(5.0)).add(p2.mul(4.0)).sub(p3).mul(uu);
    const c3 = p3.sub(p0).add(p1.mul(3.0)).sub(p2.mul(3.0)).mul(uuu);
    return c0.add(c1).add(c2).add(c3).mul(0.5);
}

/// Arc-length resamples `in_pts` into `out_pts`.
pub fn resampleCurve(in_pts: []const Vec3, out_pts: []Vec3) void {
    std.debug.assert(in_pts.len >= 2 and out_pts.len >= 2);
    const m = out_pts.len;
    // Dense arc-length table (64 samples)
    const S: usize = 64;
    var dense: [S]Vec3 = undefined;
    var cum: [S]f32 = undefined;
    dense[0] = evalPolylineCatmull(in_pts, 0.0);
    cum[0] = 0.0;
    for (1..S) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(S - 1));
        dense[i] = evalPolylineCatmull(in_pts, t);
        cum[i] = cum[i - 1] + vecLen(dense[i].sub(dense[i - 1]));
    }
    const total = cum[S - 1];
    if (total < 1e-6) {
        for (out_pts) |*p| p.* = in_pts[0];
        return;
    }
    out_pts[0] = dense[0];
    out_pts[m - 1] = dense[S - 1];
    var cursor: usize = 0;
    for (1..m - 1) |i| {
        const target = total * (@as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(m - 1)));
        while (cursor + 2 < S and cum[cursor + 1] < target) : (cursor += 1) {}
        const seg = @max(cum[cursor + 1] - cum[cursor], 1e-7);
        const f = clamp01((target - cum[cursor]) / seg);
        out_pts[i] = lerpV(dense[cursor], dense[cursor + 1], f);
    }
}

// =============================================================================
// 2. MUSCLE BUILDER CONTEXT & PRIMITIVE DESCRIPTORS
// =============================================================================

pub const PennationType = enum {
    fusiform,
    unipennate,
    bipennate,
    multipennate,
};

pub const SculptedMuscleDesc = struct {
    name: []const u8,
    origin: Vec3,
    insert: Vec3,
    waypoints: []const Vec3 = &.{},
    outward_hint: Vec3,
    origin_part: u16,
    insert_part: u16,
    wrap_part: u16,
    part0: AnatPart,
    part1: ?AnatPart = null,
    snap_origin: bool = true,
    snap_insert: bool = true,
    wrap_bone: bool = true,
    origin_outward_mm: f32 = 0.25,
    insert_outward_mm: f32 = 0.25,
    bone_clearance_mm: f32 = 1.6,
    /// Tendon half-widths at origin & insertion (bone-scaled inside builder; specify in reference 1.629m meters!)
    tendon_r0: f32,
    tendon_r1: f32,
    /// Tendon flattening ratio (thickness / width) at origin & insertion (e.g. 0.45 for flat strap tendon, 0.90 for cord)
    tendon_flat0: f32 = 0.65,
    tendon_flat1: f32 = 0.65,
    /// Belly transverse half-width (meters at k=1), outward bulge height (+v), bone-facing inner thickness (-v)
    belly_w: f32,
    belly_h_out: f32,
    belly_h_in: f32,
    /// Proximal and distal MTJ transition stations in [0, 1] + feather blend width
    t_mtj0: f32 = 0.14,
    t_mtj1: f32 = 0.80,
    mtj_feather: f32 = 0.10,
    /// Skewed V-shape modulation on distal MTJ (positive = tendon extends higher along center/back, like Achilles!)
    mtj_v_skew: f32 = 0.05,
    /// Belly peak position along belly span (0.50 centered, 0.30 proximal forearm/gastroc, 0.78 distal VMO teardrop!)
    peak_t: f32 = 0.50,
    pennation: PennationType = .fusiform,
    lobe_grooves: u8 = 0,
    n_stations: usize = 20,
    n_radial: usize = 14,
    bio: MuscleBioProfile = .{},
    vol_ratio: f32 = 1.0,
    /// Optional: record distal/main tendon diameter (2 * r) for tendon-invariance automated test!
    record_tendon: ?TendonKind = null,
    /// Emit invisible low-cost proxy strand into `AnatomyScene` for smooth L5 TissueGrid fascia blending
    emit_proxy: bool = true,
    /// Optional underlying deep-muscle BVH surface so superficial strap/long muscles glide flush over deep bellies!
    drape_surface: ?*const LayerSurface = null,
    drape_clearance_mm: f32 = 1.4,
    /// Compartment contact flattening on +u (`flatten_left`) and -u (`flatten_right`) flanks (`0..0.55`)!
    flatten_left: f32 = 0.0,
    flatten_right: f32 = 0.0,
    /// Helical axial twist from origin (t=0) to insertion (t=1) in degrees (e.g., Achilles 90-deg spiral!)
    twist_deg: f32 = 0.0,
    /// Optional muscle hue diversity (0=deep wine, 0.5=museum crimson, 1=warm salmon) & translucent epimysium veil
    color_tone: ?f32 = null,
    epimysium: f32 = 0.0,
    shader_pennation: ?f32 = null,
};

pub const MuscleSheetDesc = struct {
    name: []const u8,
    origin_curve: []const Vec3,
    insert_curve: []const Vec3,
    mid_curve: ?[]const Vec3 = null,
    mid_bias: Vec3 = .{},
    outward_hint: Vec3,
    origin_part: u16,
    insert_part: u16,
    wrap_part: u16,
    part0: AnatPart,
    part1: ?AnatPart = null,
    snap_origin: bool = true,
    snap_insert: bool = true,
    wrap_bone: bool = true,
    origin_outward_mm: f32 = 0.25,
    insert_outward_mm: f32 = 0.25,
    bone_clearance_mm: f32 = 1.5,
    /// Reference (k=1) outward belly bulge thickness, bone-facing thickness, and perimeter feathered edge thickness
    thickness_out: f32,
    thickness_in: f32,
    edge_thick: f32 = 0.0014,
    /// MTJ positions along v (0=origin -> 1=insertion)
    t_mtj0: f32 = 0.08,
    t_mtj1: f32 = 0.86,
    mtj_feather: f32 = 0.10,
    /// Optional center-u boost on proximal MTJ (e.g. +0.16 creates trapezius C7 diamond aponeurosis!)
    mtj0_center_boost: f32 = 0.0,
    /// Optional center-u boost on distal MTJ (e.g. +0.15 creates horseshoe aponeurosis!)
    mtj1_center_boost: f32 = 0.0,
    /// Optional exact custom anatomical MTJ curves sampled across u in [0,1] (overrides t_mtj0/1 when provided!)
    mtj0_u_curve: ?[]const f32 = null,
    mtj1_u_curve: ?[]const f32 = null,
    /// Optional custom thickness multiplier curve across u in [0,1] (for unified multi-region sheets like Trapezius!)
    thick_u_curve: ?[]const f32 = null,
    /// Iconic Pectoralis Major 180-deg insertion twist: lower fibers tuck deep & superior behind upper fibers!
    twist_180_insert: bool = false,
    peak_v: f32 = 0.48,
    fascicle_grooves: u8 = 3,
    nu: usize = 12,
    nv: usize = 16,
    bio: MuscleBioProfile = .{},
    vol_ratio: f32 = 1.0,
    emit_proxy: bool = true,
    /// Optional underlying deep-muscle BVH surface for zero-penetration, zero-gap layer-over-layer draping!
    drape_surface: ?*const LayerSurface = null,
    drape_clearance_mm: f32 = 1.5,
    pin_drape_v0: bool = true,
    pin_drape_v1: bool = true,
    color_tone: ?f32 = null,
    epimysium: f32 = 0.0,
    shader_pennation: f32 = 1.0,
};

pub const SegmentedMuscleDesc = struct {
    name: []const u8,
    origin_curve: []const Vec3,
    insert_curve: []const Vec3,
    mid_curve: ?[]const Vec3 = null,
    outward_hint: Vec3,
    origin_part: u16,
    insert_part: u16,
    wrap_part: u16,
    part0: AnatPart,
    part1: ?AnatPart = null,
    snap_origin: bool = true,
    snap_insert: bool = true,
    wrap_bone: bool = true,
    bone_clearance_mm: f32 = 1.8,
    thickness_out: f32,
    thickness_in: f32,
    edge_thick: f32 = 0.0015,
    /// Normalized v-positions of the 3 oblique tendinous intersections (e.g. {0.20, 0.42, 0.64})
    band_vs: [3]f32 = .{ 0.21, 0.43, 0.65 },
    /// Oblique tilt across width u (gives natural non-mechanical slight slant!)
    band_tilt: f32 = 0.035,
    band_half_w: f32 = 0.042,
    t_mtj0: f32 = 0.06,
    t_mtj1: f32 = 0.86,
    nu: usize = 8,
    nv: usize = 24,
    bio: MuscleBioProfile = .{},
    emit_proxy: bool = true,
    color_tone: ?f32 = null,
    epimysium: f32 = 0.08,
};

pub const AponeurosisSheetDesc = struct {
    name: []const u8,
    origin_curve: []const Vec3,
    insert_curve: []const Vec3,
    mid_curve: ?[]const Vec3 = null,
    mid_bias: Vec3 = .{},
    outward_hint: Vec3,
    origin_part: u16,
    insert_part: u16,
    wrap_part: u16,
    part0: AnatPart,
    part1: ?AnatPart = null,
    snap_origin: bool = true,
    snap_insert: bool = true,
    wrap_bone: bool = true,
    origin_outward_mm: f32 = 0.25,
    insert_outward_mm: f32 = 0.25,
    bone_clearance_mm: f32 = 1.4,
    thickness: f32 = 0.0024,
    nu: usize = 8,
    nv: usize = 12,
    record_tendon: ?TendonKind = null,
    /// Optional underlying muscle BVH surface so superficial fascia (IT band, Triceps Horseshoe) hugs flush!
    drape_surface: ?*const LayerSurface = null,
    drape_clearance_mm: f32 = 1.0,
    pin_drape_v0: bool = true,
    pin_drape_v1: bool = true,
    /// When true, pulls floating fascia inward onto deep muscles on atrophy as well as pushing outward on hypertrophy!
    drape_shrinkwrap: bool = false,
};

pub const RetinaculumDesc = struct {
    name: []const u8,
    /// Ordered arc/band curve wrapping around dorsal/volar wrist or anterior ankle!
    arc_curve: []const Vec3,
    /// Band axis direction (along forearm/shin axis, sets strip height `band_width`)
    axis_dir: Vec3,
    outward_hint: Vec3,
    wrap_part: u16,
    part0: AnatPart,
    part1: ?AnatPart = null,
    band_width: f32 = 0.018,
    thickness: f32 = 0.0018,
    clearance_mm: f32 = 2.6,
    nu: usize = 12,
    nv: usize = 4,
};

pub const MuscleBuilder = struct {
    mesh: *QuadMesh,
    scene: *AnatomyScene,
    atlas: *const LandmarkAtlas,
    anchors: *const OsteoAnchors,
    snapper: *const BoneCortexSnapper,
    audit: *AttachmentAudit,
    trace: ?*trace_mod.SculptTrace = null,
    region: trace_mod.MuscleRegionId = .head_neck,
    muscle_count: usize = 0,

    pub fn regionGain(self: *const MuscleBuilder) f32 {
        const mp = self.atlas.sp.muscle_params;
        return switch (self.region) {
            .head_neck => mp.region_head_neck,
            .torso_front, .torso_back => mp.region_torso,
            .arm => mp.region_arm,
            .leg => mp.region_leg,
        };
    }

    /// Snapshots all deep muscles built so far in this region into a fast BVH (~1-2ms) so superficial muscles
    /// and aponeuroses (Trapezius, Latissimus+TLF, IT Band, Sartorius, Triceps Horseshoe) drape directly onto
    /// the TRUE outer surface of deep bellies with ZERO magic offsets, ZERO breakthrough, and ZERO air gaps!
    pub fn captureLayerSurface(self: *const MuscleBuilder) !LayerSurface {
        if (self.snapper.host_api) |api| {
            return try LayerSurface.buildSingleHost(self.mesh.gpa, self.mesh, .muscle, api, self.snapper.host_ctx);
        }
        return try LayerSurface.buildSingle(self.mesh.gpa, self.mesh, .muscle);
    }

    pub fn drapePointOverSurface(
        surf: *const LayerSurface,
        part_mask: u16,
        p: Vec3,
        out_hint: Vec3,
        clearance_mm: f32,
        shrinkwrap: bool,
    ) Vec3 {
        const clr = clearance_mm * 0.001;
        const dir = safeNorm(out_hint, Vec3.init(0, 0, 1));
        var out_p = p;
        // 1. Outermost-surface ray hit along `[-26mm, +44mm]` resolves EVERY deep sheet & hypertrophied belly!
        const hit = surf.queryOutermostSurfaceHit(part_mask, out_p, dir, 0.026, 0.044);
        if (hit.found) {
            const delta = hit.signed_t + clr;
            if (delta > 0.0) {
                out_p = out_p.add(dir.mul(@min(delta, 0.044)));
            } else if (shrinkwrap and delta < -0.0005) {
                // Pull floating fascia smoothly inward onto atrophied muscle surface!
                out_p = out_p.add(dir.mul(@max(delta, -0.024)));
            }
        }
        // 2. Local closest-point grazing clearance prevents lateral flank pinch without digging into valleys!
        const prox = surf.queryParts(part_mask, out_p, dir, 0.014);
        if (prox.soft.found and prox.soft.signed_dist < clr and prox.soft.normal.dot(dir) > 0.20) {
            const pn = safeNorm(prox.soft.normal.mul(0.65).add(dir.mul(0.35)), dir);
            const target = prox.soft.closest.add(pn.mul(clr));
            const req = target.sub(out_p).dot(pn);
            if (req > 0.0) out_p = out_p.add(pn.mul(@min(req, 0.014)));
        }
        return out_p;
    }

    pub fn drapeCurveOverSurface(
        surf: *const LayerSurface,
        part_mask: u16,
        pts: []Vec3,
        clearance_mm: f32,
        out_hint: Vec3,
        iters: usize,
    ) void {
        if (pts.len < 3) return;
        const n = pts.len;
        for (0..iters) |it| {
            for (1..n - 1) |i| {
                pts[i] = drapePointOverSurface(surf, part_mask, pts[i], out_hint, clearance_mm, false);
            }
            if (it + 1 < iters) {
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

    pub fn drapeGridOverSurface(
        surf: *const LayerSurface,
        part_mask: u16,
        grid: *[33][29]Vec3,
        nu: usize,
        nv: usize,
        clearance_mm: f32,
        out_hint: Vec3,
        pin_v0: bool,
        pin_v1: bool,
        shrinkwrap: bool,
        iters: usize,
    ) void {
        const v_start: usize = if (pin_v0) 1 else 0;
        const v_end: usize = if (pin_v1) nv else nv + 1;
        var tmp: [33][29]Vec3 = undefined;
        for (0..iters) |it| {
            for (0..nu + 1) |iu| {
                for (v_start..v_end) |iv| {
                    // Use smooth local vertex-grid normal blended with out_hint so curved flanks drape cleanly!
                    const du = grid[@min(iu + 1, nu)][iv].sub(grid[if (iu > 0) iu - 1 else 0][iv]);
                    const dv = grid[iu][@min(iv + 1, nv)].sub(grid[iu][if (iv > 0) iv - 1 else 0]);
                    var ln = du.cross(dv);
                    if (ln.dot(out_hint) < 0.0) ln = ln.mul(-1.0);
                    const ray_dir = if (ln.dot(ln) > 1e-10)
                        safeNorm(ln.norm().mul(0.35).add(out_hint.mul(0.65)), out_hint)
                    else
                        out_hint;
                    grid[iu][iv] = drapePointOverSurface(surf, part_mask, grid[iu][iv], ray_dir, clearance_mm, shrinkwrap);
                }
            }
            if (it + 1 < iters) {
                for (0..nu + 1) |iu| {
                    for (0..nv + 1) |iv| tmp[iu][iv] = grid[iu][iv];
                }
                for (0..nu + 1) |iu| {
                    for (v_start..v_end) |iv| {
                        var sum = Vec3{};
                        var cnt: f32 = 0.0;
                        if (iu > 0) {
                            sum = sum.add(tmp[iu - 1][iv]);
                            cnt += 1.0;
                        }
                        if (iu < nu) {
                            sum = sum.add(tmp[iu + 1][iv]);
                            cnt += 1.0;
                        }
                        if (iv > 0) {
                            sum = sum.add(tmp[iu][iv - 1]);
                            cnt += 1.0;
                        }
                        if (iv < nv) {
                            sum = sum.add(tmp[iu][iv + 1]);
                            cnt += 1.0;
                        }
                        if (cnt > 0.5) {
                            grid[iu][iv] = tmp[iu][iv].mul(0.62).add(sum.mul(0.38 / cnt));
                        }
                    }
                }
            }
        }
    }

    inline fn clearanceMm(self: *const MuscleBuilder, base_mm: f32) f32 {
        const scale = std.math.clamp(self.atlas.sp.muscle_params.bone_clearance_mm / 1.6, 0.12, 3.6);
        return base_mm * scale;
    }

    fn recordTrace(
        self: *MuscleBuilder,
        name: []const u8,
        q_start: u32,
        raw_o: Vec3,
        snap_o: Vec3,
        raw_i: Vec3,
        snap_i: Vec3,
        spine_in: []const Vec3,
        origin_part: u16,
        insert_part: u16,
    ) !void {
        const tr = self.trace orelse return;
        const q_end: u32 = @intCast(self.mesh.quads.items.len);
        var mt: trace_mod.MuscleTrace = .{
            .name = name,
            .region = self.region,
            .quad_start = q_start,
            .quad_count = q_end - q_start,
            .raw_origin = raw_o,
            .snapped_origin = snap_o,
            .raw_insert = raw_i,
            .snapped_insert = snap_i,
            .snap_shift_mm = 0.5 * (vecLen(snap_o.sub(raw_o)) + vecLen(snap_i.sub(raw_i))) * 1000.0,
            .bone_gap_mm = 0.5 * (self.snapper.measureGapMm(snap_o, origin_part) + self.snapper.measureGapMm(snap_i, insert_part)),
        };
        const n_out = @min(trace_mod.MAX_SPINE_SAMPLES, spine_in.len);
        mt.spine_n = @intCast(n_out);
        if (n_out >= 2) {
            for (0..n_out) |si| {
                const idx = (si * (spine_in.len - 1)) / (n_out - 1);
                mt.spine[si] = spine_in[idx];
            }
        }
        try tr.muscles.append(tr.gpa, mt);
    }

    /// Stamps vertices with spatially-accurate anatomical part IDs so cross-joint muscles
    /// (pectoralis, latissimus, glutes, sartorius, upper trapezius) NEVER pollute adjacent limb BVHs
    /// below the armpit crease or groin crease while staying 100% continuous right across the joint!
    pub fn stampNewVerts(self: *MuscleBuilder, start_v: usize, p0: AnatPart, p1_opt: ?AnatPart) void {
        const id0: u8 = @intFromEnum(p0);
        const p1 = p1_opt orelse p0;
        const id1: u8 = @intFromEnum(p1);
        if (id0 == id1) {
            for (self.mesh.verts.items[start_v..]) |*v| {
                v.bones[0] = id0;
                v.bones[1] = id0;
            }
            return;
        }
        const sp = self.atlas.sp;
        const is_torso_arm = (p0 == .torso and (p1 == .arm_l or p1 == .arm_r)) or
            (p1 == .torso and (p0 == .arm_l or p0 == .arm_r));
        const is_torso_leg = (p0 == .torso and (p1 == .leg_l or p1 == .leg_r)) or
            (p1 == .torso and (p0 == .leg_l or p0 == .leg_r));
        const is_hn_torso = (p0 == .head_neck and p1 == .torso) or (p0 == .torso and p1 == .head_neck);

        for (self.mesh.verts.items[start_v..]) |*v| {
            const p = v.pos;
            if (is_torso_arm) {
                const arm_id = if (p0 == .torso) id1 else id0;
                const torso_id: u8 = @intFromEnum(AnatPart.torso);
                // Strictly below armpit crease & medial of outer rib wall -> torso ONLY (zero armpit webbing!)
                const above_axilla = (p.y > sp.y_axilla + 0.012);
                const in_arm = if (above_axilla)
                    (@abs(p.x) > sp.chest_rx * 0.88)
                else
                    (@abs(p.x) > sp.chest_rx * 1.08);
                const in_torso = (@abs(p.x) < sp.shoulder_x * 1.05);
                if (in_arm and in_torso) {
                    v.bones[0] = torso_id;
                    v.bones[1] = arm_id;
                } else if (in_arm) {
                    v.bones[0] = arm_id;
                    v.bones[1] = arm_id;
                } else {
                    v.bones[0] = torso_id;
                    v.bones[1] = torso_id;
                }
            } else if (is_torso_leg) {
                const leg_id = if (p0 == .torso) id1 else id0;
                const torso_id: u8 = @intFromEnum(AnatPart.torso);
                if (p.y > sp.y_iliac + 0.020) {
                    v.bones[0] = torso_id;
                    v.bones[1] = torso_id;
                } else if (p.y < sp.y_crotch - 0.025) {
                    v.bones[0] = leg_id;
                    v.bones[1] = leg_id;
                } else {
                    v.bones[0] = torso_id;
                    v.bones[1] = leg_id;
                }
            } else if (is_hn_torso) {
                const hn_id: u8 = @intFromEnum(AnatPart.head_neck);
                const torso_id: u8 = @intFromEnum(AnatPart.torso);
                if (p.y > sp.y_chin - 0.005) {
                    v.bones[0] = hn_id;
                    v.bones[1] = hn_id;
                } else if (p.y < sp.y_clavicle - 0.045) {
                    v.bones[0] = torso_id;
                    v.bones[1] = torso_id;
                } else {
                    v.bones[0] = hn_id;
                    v.bones[1] = torso_id;
                }
            } else {
                v.bones[0] = id0;
                v.bones[1] = id1;
            }
        }
    }

    fn addInvisibleProxy(
        self: *MuscleBuilder,
        name: []const u8,
        pts_in: []const Vec3,
        ru_in: []const f32,
        rv_in: []const f32,
        up_hint: Vec3,
        p0: AnatPart,
        p1_opt: ?AnatPart,
    ) !void {
        // Exact 10-part Triangle BVH (`skin_bvh.PartBarrierBvh`) indexes EVERY rendered L2 muscle quad directly!
        // Skipping cylindrical SDF proxies eliminates cross-axis cylinder artifacts on necks/armpits AND speeds up L5 skin wrap 8x!
        _ = self;
        _ = name;
        _ = pts_in;
        _ = ru_in;
        _ = rv_in;
        _ = up_hint;
        _ = p0;
        _ = p1_opt;
    }

    // =========================================================================
    // PRIMITIVE 1: `addSculptedMuscle` (Fusiform / Pennate Sculpted Belly + Tendons)
    // =========================================================================
    pub fn addSculptedMuscle(self: *MuscleBuilder, d: SculptedMuscleDesc) !void {
        const sp = self.atlas.sp;
        const mp = sp.muscle_params;
        const bio = evalBioStateRegion(sp, d.bio, d.vol_ratio, self.regionGain());
        const k = bio.k;
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));
        const q_start: u32 = @intCast(self.mesh.quads.items.len);
        const do_snap = mp.snap_to_bone;

        // 1. Lock origin & insertion strictly onto true L1 bone cortex!
        const p_orig = if (d.snap_origin and do_snap)
            self.snapper.snapToCortex(d.origin, d.origin_part, d.origin_outward_mm, out_hint)
        else
            d.origin;
        const p_ins = if (d.snap_insert and do_snap)
            self.snapper.snapToCortex(d.insert, d.insert_part, d.insert_outward_mm, out_hint)
        else
            d.insert;

        if (d.snap_origin) self.audit.recordPoint(self.snapper, d.name, p_orig, d.origin_part);
        if (d.snap_insert) self.audit.recordPoint(self.snapper, d.name, p_ins, d.insert_part);

        // 2. Build smooth trajectory + wrap interior over convex bones + apply geriatric ptosis!
        var ctrl: [8]Vec3 = undefined;
        var n_ctrl: usize = 0;
        ctrl[n_ctrl] = p_orig;
        n_ctrl += 1;
        const max_wp = @min(d.waypoints.len, 6);
        for (0..max_wp) |wi| {
            ctrl[n_ctrl] = d.waypoints[wi];
            n_ctrl += 1;
        }
        ctrl[n_ctrl] = p_ins;
        n_ctrl += 1;

        const n_st = std.math.clamp(d.n_stations, 10, 36);
        const n_rad_raw = std.math.clamp(d.n_radial, 8, 20);
        const nr = n_rad_raw - (n_rad_raw % 2); // guarantee even for pure-quad caps

        var spine: [36]Vec3 = undefined;
        resampleCurve(ctrl[0..n_ctrl], spine[0..n_st]);

        // Apply subtle gravitational ptosis in mid-belly when aged laxity is high
        if (@abs(bio.ptosis_y) > 1e-5) {
            for (1..n_st - 1) |i| {
                const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n_st - 1));
                spine[i].y += bio.ptosis_y * @sin(t * std.math.pi);
            }
        }

        if (d.wrap_bone and do_snap) {
            self.snapper.wrapCurveOverBone(spine[0..n_st], d.wrap_part, self.clearanceMm(d.bone_clearance_mm), out_hint, 3);
        }
        if (d.drape_surface) |dsurf| {
            drapeCurveOverSurface(dsurf, d.wrap_part, spine[0..n_st], d.drape_clearance_mm, out_hint, 3);
        }
        // Effective MTJ bounds shift slightly inward on atrophy (longer sharp pale tendons!)
        const t_mtj0 = std.math.clamp(d.t_mtj0 + bio.mtj_shrink, 0.03, 0.42);
        const t_mtj1 = std.math.clamp(d.t_mtj1 - bio.mtj_shrink, t_mtj0 + 0.16, 0.96);
        const belly_span = @max(t_mtj1 - t_mtj0, 0.15);

        // Tendon widths locked strictly to `bone_robustness * tendon_scale` (almost invariant to muscle_mass!)
        const tr0 = d.tendon_r0 * k * bio.tendon_scale;
        const tr1 = d.tendon_r1 * k * bio.tendon_scale;
        if (d.record_tendon) |tk| {
            const ref_w_mm = 2.0 * @max(tr0, tr1) * 1000.0;
            self.audit.recordTendonWidth(tk, ref_w_mm);
        }

        const bw = d.belly_w * k * bio.width_scale;
        const bh_out = d.belly_h_out * k * bio.outward_scale;
        const bh_in = d.belly_h_in * k * bio.inward_scale;
        const exp_p = 2.0 / bio.squareness;
        const tone = d.color_tone orelse defaultMuscleTone(d.name);
        const pen_sh = d.shader_pennation orelse pennationShaderVal(d.pennation);
        const twist_rad = d.twist_deg * std.math.pi / 180.0;
        const flat_l = std.math.clamp(d.flatten_left, 0.0, 0.58);
        const flat_r = std.math.clamp(d.flatten_right, 0.0, 0.58);

        const v_start = self.mesh.verts.items.len;
        // `nr + 1` vertices per ring duplicates the seam vertex with uv.x = 1.0 so procedural fascicle fibers
        // NEVER stretch backwards across the wrap quad!
        var rings: [36][21]u32 = undefined;
        var prev_v = Vec3{};

        for (0..n_st) |i| {
            const tan = if (i == 0)
                safeNorm(spine[1].sub(spine[0]), Vec3.init(0, -1, 0))
            else if (i == n_st - 1)
                safeNorm(spine[i].sub(spine[i - 1]), Vec3.init(0, -1, 0))
            else
                safeNorm(spine[i + 1].sub(spine[i - 1]), Vec3.init(0, -1, 0));

            // Keep +v_ax pointing toward free-surface `outward_hint` (no unwanted twist!)
            var v_ax = out_hint.sub(tan.mul(out_hint.dot(tan)));
            if (v_ax.dot(v_ax) < 1e-5) {
                v_ax = if (i > 0) prev_v.sub(tan.mul(prev_v.dot(tan))) else Vec3.init(0, 0, 1);
                if (v_ax.dot(v_ax) < 1e-5) {
                    const alt = if (@abs(tan.z) < 0.9) Vec3.init(0, 0, 1) else Vec3.init(1, 0, 0);
                    v_ax = alt.sub(tan.mul(alt.dot(tan)));
                }
            }
            v_ax = v_ax.norm();
            if (i > 0 and v_ax.dot(prev_v) < 0.0) v_ax = v_ax.mul(-1.0);
            prev_v = v_ax;
            var u_ax = safeNorm(v_ax.cross(tan), Vec3.init(1, 0, 0));

            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n_st - 1));
            // Optional physiological helical twist (e.g., Achilles tendon 90-deg spiral, brachioradialis wrap!)
            if (@abs(twist_rad) > 1e-4) {
                const ang = twist_rad * smoothstep(0.08, 0.94, t);
                const ca = @cos(ang);
                const sa = @sin(ang);
                const nu_ax = u_ax.mul(ca).add(v_ax.mul(sa));
                const nv_ax = v_ax.mul(ca).sub(u_ax.mul(sa));
                u_ax = nu_ax;
                v_ax = nv_ax;
            }
            const bt = clamp01((t - t_mtj0) / belly_span);
            const env = skewedBellyEnv(bt, d.peak_t);
            // Smooth end-taper for tendon footprint attachment
            const end_taper = 0.72 + 0.28 * smoothstep(0.0, 0.08, t) * smoothstep(1.0, 0.92, t);

            const t_rad_u = lerp(tr0, tr1, t) * end_taper;
            const t_flat = lerp(d.tendon_flat0, d.tendon_flat1, t);
            const t_rad_v = t_rad_u * t_flat;

            const cur_w = lerp(t_rad_u, @max(bw, t_rad_u), env);
            const cur_h_out = lerp(t_rad_v, @max(bh_out, t_rad_v), env);
            const cur_h_in = lerp(t_rad_v * 0.85, @max(bh_in, t_rad_v * 0.85), env);

            // Offset centerline gently outward along +v_ax in the belly so inner wall hugs bone without piercing!
            const belly_shift = (cur_h_out - cur_h_in) * 0.22 * env;
            const center = spine[i].add(v_ax.mul(belly_shift));

            const feather = @max(d.mtj_feather, 0.04);

            for (0..nr + 1) |ri| {
                const u_ring = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(nr));
                // Place UV wrap seam hidden on bone-facing underside (`st = -1`), centering free-surface crest at `u = 0.50`!
                const theta = if (ri == nr) -0.5 * std.math.pi else (u_ring - 0.25) * std.math.tau;
                const ct = @cos(theta);
                const st = @sin(theta);

                // Superellipse sculpting: flat bone-facing underside, sculpted faceted free surface on hypertrophy!
                const sx = signedPow(ct, exp_p);
                const sy_raw = signedPow(st, exp_p);

                var local_u = sx * cur_w;
                var local_v = if (st >= 0.0) sy_raw * cur_h_out else sy_raw * cur_h_in;

                // Fascial compartment contact flattening: packs neighboring bellies into crisp polygonal facets!
                var contact_ao: f32 = 1.0;
                if (flat_l > 1e-4 and ct > 0.15) {
                    const fw = smoothstep(0.15, 0.92, ct) * env;
                    local_u *= (1.0 - flat_l * fw);
                    contact_ao -= 0.22 * flat_l * fw;
                }
                if (flat_r > 1e-4 and ct < -0.15) {
                    const fw = smoothstep(0.15, 0.92, -ct) * env;
                    local_u *= (1.0 - flat_r * fw);
                    contact_ao -= 0.22 * flat_r * fw;
                }

                // Atrophy free-surface flattening / slight hollowing
                if (st > 0.15 and bio.concavity > 0.01 and env > 0.1) {
                    const mid_focus = (1.0 - ct * ct) * st * env;
                    local_v -= cur_h_out * bio.concavity * 0.38 * mid_focus;
                }

                // Pennation & fascicle groove micro-relief on free surface (`st > 0`)
                var groove_ao: f32 = contact_ao;
                const f_rel = std.math.clamp(mp.fascicle_relief, 0.0, 2.0);
                if (st > 0.0 and env > 0.08 and f_rel > 1e-4) {
                    switch (d.pennation) {
                        .fusiform => {},
                        .unipennate => {
                            // Subtle oblique ridge along +u side
                            const ridge = 0.08 * f_rel * @sin(theta * 2.0 + t * 2.4) * st * env;
                            local_v += cur_h_out * ridge;
                        },
                        .bipennate => {
                            // Central longitudinal raphe sulcus (like rectus femoris!)
                            const center_dip = @exp(-ct * ct * 14.0) * st * env;
                            local_v -= cur_h_out * 0.12 * f_rel * center_dip;
                            groove_ao -= 0.16 * f_rel * center_dip;
                        },
                        .multipennate => {
                            const wave = @abs(@sin(ct * std.math.pi * 2.0));
                            local_v += cur_h_out * 0.07 * f_rel * (wave - 0.5) * st * env;
                            groove_ao -= 0.12 * f_rel * (1.0 - wave) * st * env;
                        },
                    }
                    if (d.lobe_grooves > 0) {
                        const gf = @as(f32, @floatFromInt(d.lobe_grooves));
                        const g = @abs(@sin(ct * std.math.pi * gf));
                        local_v -= cur_h_out * 0.075 * f_rel * (1.0 - g) * st * env;
                        groove_ao -= 0.14 * f_rel * (1.0 - g) * st * env;
                    }
                }

                // Intermuscular boundary sulcus AO: darker along lateral flanks & underside, bright along sculpted crest!
                const ao_def = 0.72 + 0.56 * std.math.clamp(mp.definition, 0.0, 1.0);
                const flank_ao = 1.0 - (0.38 * ao_def) * (ct * ct) - 0.22 * @max(-st, 0.0);
                groove_ao = std.math.clamp(groove_ao * flank_ao, 0.34, 1.0);

                // Continuous feathered MTJ factor (0.0 = crimson muscle belly -> 1.0 = pearlescent white tendon!)
                // Slight V-skew pushes distal tendon aponeurosis slightly up the outer/posterior face (like Achilles!)
                const skew = d.mtj_v_skew * (0.5 - 0.5 * st);
                const m0 = 1.0 - smoothstep(t_mtj0 - feather * 0.5, t_mtj0 + feather * 0.65, t + skew * 0.4);
                const m1 = smoothstep(t_mtj1 - feather * 0.65, t_mtj1 + feather * 0.5, t + skew);
                const mtj = clamp01(@max(m0, m1));

                // Avoid shrinking local_u to zero
                if (@abs(local_u) < 1e-6) local_u = 0.0;

                const pos = center.add(u_ax.mul(local_u)).add(v_ax.mul(local_v));
                rings[i][ri] = try self.mesh.addVert(.{
                    .pos = pos,
                    .uv = .{ u_ring, t },
                    .outline_w = 0.0009,
                    .spec = groove_ao,
                    .extra = mtj,
                    .weights = .{ tone, pen_sh, d.epimysium, 0.0 },
                });
            }
        }

        // Bridge all station rings using seamless UV-unwrapped open strip (`nr + 1` vertices: `u = 0.0 -> 1.0`!)
        for (0..n_st - 1) |i| {
            try self.mesh.bridgeOpen(rings[i][0 .. nr + 1], rings[i + 1][0 .. nr + 1], .muscle);
        }

        // Rounded pure-quad end caps tucked flush into bone cortex!
        const tan0 = safeNorm(spine[1].sub(spine[0]), Vec3.init(0, -1, 0));
        const tan1 = safeNorm(spine[n_st - 1].sub(spine[n_st - 2]), Vec3.init(0, -1, 0));
        const mtj_cap0: f32 = if (t_mtj0 > 0.03) 1.0 else 0.0;
        const mtj_cap1: f32 = if (t_mtj1 < 0.97) 1.0 else 0.0;
        const c0 = try self.mesh.addVert(.{
            .pos = spine[0].sub(tan0.mul(@min(tr0 * 0.35, 0.0025))),
            .uv = .{ 0.5, 0.0 },
            .outline_w = 0.0007,
            .spec = 0.72,
            .extra = mtj_cap0,
            .weights = .{ tone, pen_sh, d.epimysium, 0.0 },
        });
        const c1 = try self.mesh.addVert(.{
            .pos = spine[n_st - 1].add(tan1.mul(@min(tr1 * 0.35, 0.0025))),
            .uv = .{ 0.5, 1.0 },
            .outline_w = 0.0007,
            .spec = 0.72,
            .extra = mtj_cap1,
            .weights = .{ tone, pen_sh, d.epimysium, 0.0 },
        });
        var rk: usize = 0;
        while (rk + 1 < nr) : (rk += 2) {
            const rk2 = rk + 2;
            _ = try self.mesh.addQuad(.{ .v = .{ c0, rings[0][rk2], rings[0][rk + 1], rings[0][rk] }, .region = .muscle });
            _ = try self.mesh.addQuad(.{ .v = .{ c1, rings[n_st - 1][rk], rings[n_st - 1][rk + 1], rings[n_st - 1][rk2] }, .region = .muscle });
        }

        self.stampNewVerts(v_start, d.part0, d.part1);
        self.muscle_count += 1;
        try self.recordTrace(d.name, q_start, d.origin, p_orig, d.insert, p_ins, spine[0..n_st], d.origin_part, d.insert_part);

        if (d.emit_proxy) {
            const N_P: usize = 7;
            var p_pts: [N_P]Vec3 = undefined;
            var p_ru: [N_P]f32 = undefined;
            var p_rv: [N_P]f32 = undefined;
            for (0..N_P) |pi| {
                const si = (pi * (n_st - 1)) / (N_P - 1);
                const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(n_st - 1));
                const bt = clamp01((t - t_mtj0) / belly_span);
                const env = skewedBellyEnv(bt, d.peak_t);
                p_pts[pi] = spine[si];
                p_ru[pi] = lerp(tr0, bw, env) * 0.90;
                p_rv[pi] = lerp(tr0 * d.tendon_flat0, (bh_out + bh_in) * 0.5, env) * 0.90;
            }
            try self.addInvisibleProxy(d.name, &p_pts, &p_ru, &p_rv, out_hint, d.part0, d.part1);
        }
    }

    // =========================================================================
    // PRIMITIVE 2: `addMuscleSheet` (Broad Fan / Sheet Muscle + Optional 180-deg Twist!)
    // =========================================================================
    pub fn addMuscleSheet(self: *MuscleBuilder, d: MuscleSheetDesc) !void {
        const sp = self.atlas.sp;
        const mp = sp.muscle_params;
        const bio = evalBioStateRegion(sp, d.bio, d.vol_ratio, self.regionGain());
        const k = bio.k;
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));
        const q_start: u32 = @intCast(self.mesh.quads.items.len);
        const do_snap = mp.snap_to_bone;

        const nu = std.math.clamp(d.nu, 4, 32);
        const nv = std.math.clamp(d.nv, 6, 28);

        var orig_s: [33]Vec3 = undefined;
        var ins_s: [33]Vec3 = undefined;
        var mid_s: [33]Vec3 = undefined;
        resampleCurve(d.origin_curve, orig_s[0 .. nu + 1]);
        resampleCurve(d.insert_curve, ins_s[0 .. nu + 1]);
        const raw_o_mid = orig_s[nu / 2];
        const raw_i_mid = ins_s[nu / 2];
        const has_mid = d.mid_curve != null;
        if (d.mid_curve) |mc| resampleCurve(mc, mid_s[0 .. nu + 1]);

        // Snap every sampled origin & insertion station cleanly onto bone cortex + audit!
        for (0..nu + 1) |iu| {
            if (d.snap_origin) {
                if (do_snap) orig_s[iu] = self.snapper.snapToCortex(orig_s[iu], d.origin_part, d.origin_outward_mm, out_hint);
                if (iu == 0 or iu == nu / 2 or iu == nu) {
                    self.audit.recordPoint(self.snapper, d.name, orig_s[iu], d.origin_part);
                }
            }
            if (d.snap_insert) {
                if (do_snap) ins_s[iu] = self.snapper.snapToCortex(ins_s[iu], d.insert_part, d.insert_outward_mm, out_hint);
                if (iu == 0 or iu == nu / 2 or iu == nu) {
                    self.audit.recordPoint(self.snapper, d.name, ins_s[iu], d.insert_part);
                }
            }
        }

        // Build (nu+1) x (nv+1) mid-surface fiber grid & wrap every fiber over convex bones + deep muscles!
        var grid: [33][29]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const p0 = orig_s[iu];
            // Non-self-intersecting 3D U-fold insertion for Pectoralis Major:
            // Upper fibers stay anterior; lower fibers sweep outward at the axillary fold then curl deep & superior!
            const p1 = if (d.twist_180_insert) blk: {
                const fold_u = smoothstep(0.55, 1.0, uf);
                const base_ins = ins_s[iu];
                const up_ins = ins_s[0];
                break :blk lerpV(base_ins, up_ins, fold_u * 0.72).sub(out_hint.mul(fold_u * 0.0085 * k));
            } else ins_s[iu];
            const pm = if (has_mid)
                mid_s[iu].add(d.mid_bias)
            else
                lerpV(p0, p1, 0.5).add(d.mid_bias);

            var fiber: [29]Vec3 = undefined;
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const om = 1.0 - vf;
                // Quadratic Bezier through p0 -> pm -> p1
                var p = p0.mul(om * om).add(pm.mul(2.0 * om * vf)).add(p1.mul(vf * vf));
                // Apply subtle gravitational ptosis on inferior/mid section if lax
                if (@abs(bio.ptosis_y) > 1e-5) {
                    p.y += bio.ptosis_y * @sin(vf * std.math.pi) * (0.4 + 0.6 * uf);
                }
                // Rounded anterior axillary fold lip along lateral lower border before deep tuck
                if (d.twist_180_insert and vf > 0.35 and vf < 0.96) {
                    const tw_env = @sin(clamp01((vf - 0.35) / 0.61) * std.math.pi);
                    const roll_lip = @exp(-std.math.pow(f32, (uf - 0.72) / 0.18, 2.0)) * 0.0055 * k * tw_env;
                    const deep_tuck = smoothstep(0.76, 1.0, uf) * 0.0095 * k * tw_env;
                    p = p.add(out_hint.mul(roll_lip - deep_tuck));
                }
                fiber[iv] = p;
            }
            if (d.wrap_bone and do_snap) {
                self.snapper.wrapCurveOverBone(fiber[0 .. nv + 1], d.wrap_part, self.clearanceMm(d.bone_clearance_mm), out_hint, 3);
            }
            for (0..nv + 1) |iv| grid[iu][iv] = fiber[iv];
        }
        if (d.drape_surface) |dsurf| {
            drapeGridOverSurface(dsurf, d.wrap_part, &grid, nu, nv, d.drape_clearance_mm, out_hint, d.pin_drape_v0, d.pin_drape_v1, false, 4);
            // Enforce bone clearance AFTER smoothing so bare bony prominences (e.g. superior scapular angle) never pierce!
            if (d.wrap_bone and do_snap) {
                for (0..nu + 1) |iu| {
                    var fiber: [29]Vec3 = undefined;
                    for (0..nv + 1) |iv| fiber[iv] = grid[iu][iv];
                    self.snapper.wrapCurveOverBone(fiber[0 .. nv + 1], d.wrap_part, self.clearanceMm(d.bone_clearance_mm), out_hint, 2);
                    for (0..nv + 1) |iv| grid[iu][iv] = fiber[iv];
                }
            }
        }

        // Compute consistent outward surface normals at every grid point
        var nrms: [33][29]Vec3 = undefined;
        var flip_winding = false;
        {
            const cu = nu / 2;
            const cv = nv / 2;
            const du = grid[@min(cu + 1, nu)][cv].sub(grid[if (cu > 0) cu - 1 else 0][cv]);
            const dv = grid[cu][@min(cv + 1, nv)].sub(grid[cu][if (cv > 0) cv - 1 else 0]);
            const cr = du.cross(dv);
            if (cr.dot(out_hint) < 0.0) flip_winding = true;
        }
        for (0..nu + 1) |iu| {
            for (0..nv + 1) |iv| {
                const du = grid[@min(iu + 1, nu)][iv].sub(grid[if (iu > 0) iu - 1 else 0][iv]);
                const dv = grid[iu][@min(iv + 1, nv)].sub(grid[iu][if (iv > 0) iv - 1 else 0]);
                var n = if (flip_winding) dv.cross(du) else du.cross(dv);
                if (n.dot(n) < 1e-10) {
                    n = out_hint;
                } else {
                    n = n.norm();
                    if (!d.twist_180_insert and n.dot(out_hint) < -0.35) {
                        n = safeNorm(n.mul(-0.3).add(out_hint), out_hint);
                    }
                }
                nrms[iu][iv] = n;
            }
        }

        const t_out_base = d.thickness_out * k * bio.outward_scale;
        const t_in_base = d.thickness_in * k * bio.inward_scale;
        const t_edge = @max(d.edge_thick * k * bio.tendon_scale, 0.0008);
        const feather = @max(d.mtj_feather, 0.04);
        const tone = d.color_tone orelse defaultMuscleTone(d.name);

        const v_start = self.mesh.verts.items.len;
        var top_id: [33][29]u32 = undefined;
        var bot_id: [33][29]u32 = undefined;

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            // Smooth transverse fullness (beveled edges -> crisp intermuscular borders; athletic squareness raises plateau!)
            const u_sin = @sin(uf * std.math.pi);
            const u_exp = lerp(0.55, 0.36, clamp01((bio.squareness - 1.65) / 1.0));
            const u_env = std.math.pow(f32, @max(u_sin, 0.0), u_exp);
            const thick_u = if (d.thick_u_curve) |tc| std.math.clamp(evalProfileCurve(tc, uf), 0.12, 1.8) else 1.0;

            const u_center_bell = @exp(-std.math.pow(f32, (uf - 0.5) / 0.24, 2.0));
            const base_m0 = if (d.mtj0_u_curve) |mc0| evalProfileCurve(mc0, uf) else (d.t_mtj0 + d.mtj0_center_boost * u_center_bell);
            const base_m1 = if (d.mtj1_u_curve) |mc1| evalProfileCurve(mc1, uf) else (d.t_mtj1 - d.mtj1_center_boost * u_center_bell);
            const t_mtj0 = std.math.clamp(base_m0 + bio.mtj_shrink, 0.02, 0.72);
            const t_mtj1 = std.math.clamp(base_m1 - bio.mtj_shrink, @min(t_mtj0 + 0.08, 0.96), 0.98);
            const bspan = @max(t_mtj1 - t_mtj0, 0.12);

            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const bt = clamp01((vf - t_mtj0) / bspan);
                const v_env = skewedBellyEnv(bt, d.peak_v);
                const full_env = u_env * v_env * thick_u;

                // Continuous feathered MTJ
                const m0 = 1.0 - smoothstep(t_mtj0 - feather * 0.5, t_mtj0 + feather * 0.65, vf);
                const m1 = smoothstep(t_mtj1 - feather * 0.65, t_mtj1 + feather * 0.5, vf);
                const mtj = clamp01(@max(m0, m1));

                var h_out = lerp(t_edge * 0.65, t_out_base, full_env * (1.0 - 0.72 * mtj));
                const h_in = lerp(t_edge * 0.35, t_in_base, full_env * (1.0 - 0.65 * mtj));

                // Bold axillary anterior fold lip on twisted pectoralis lower border
                if (d.twist_180_insert and uf > 0.65 and vf > 0.35 and vf < 0.88) {
                    const fold_bulge = smoothstep(0.65, 0.92, uf) * @sin(clamp01((vf - 0.35) / 0.53) * std.math.pi);
                    h_out += t_out_base * 0.22 * fold_bulge;
                }

                // Atrophy broad-sheet concavity (realistic sunken chest / sunken temple when muscle_mass < 0.75!)
                if (bio.concavity > 0.01 and full_env > 0.15) {
                    const dimple = @sin(uf * std.math.pi) * @sin(bt * std.math.pi);
                    h_out = @max(t_edge * 0.45, h_out - t_out_base * bio.concavity * 0.48 * dimple);
                }

                // Sculpted fascicle grooves running along fiber flow (u-modulated!)
                var groove_ao: f32 = 1.0;
                const f_rel = std.math.clamp(mp.fascicle_relief, 0.0, 2.0);
                if (d.fascicle_grooves > 0 and full_env > 0.10 and mtj < 0.75 and f_rel > 1e-4) {
                    const gf = @as(f32, @floatFromInt(d.fascicle_grooves));
                    const w = @abs(@sin(uf * std.math.pi * gf));
                    const g_str = (1.0 - w) * full_env * (1.0 - mtj) * f_rel;
                    h_out = @max(t_edge * 0.45, h_out - t_out_base * 0.11 * g_str);
                    groove_ao -= 0.14 * g_str;
                }

                // Crisp perimeter border AO so sheet boundaries read like sculpted écorché layers
                const edge_prox = 1.0 - smoothstep(0.0, 0.18, @min(uf, 1.0 - uf)) * smoothstep(0.0, 0.12, @min(vf, 1.0 - vf));
                const ao_top = std.math.clamp(groove_ao * (1.0 - 0.34 * edge_prox), 0.44, 1.0);
                const ao_bot: f32 = 0.54;

                const n = nrms[iu][iv];
                const p_mid = grid[iu][iv];
                top_id[iu][iv] = try self.mesh.addVert(.{
                    .pos = p_mid.add(n.mul(h_out)),
                    .uv = .{ uf, vf },
                    .outline_w = 0.0009,
                    .spec = ao_top,
                    .extra = mtj,
                    .weights = .{ tone, d.shader_pennation, d.epimysium, 0.0 },
                });
                bot_id[iu][iv] = try self.mesh.addVert(.{
                    .pos = p_mid.sub(n.mul(h_in)),
                    .uv = .{ uf, vf },
                    .outline_w = 0.0007,
                    .spec = ao_bot,
                    .extra = mtj,
                    .weights = .{ tone, d.shader_pennation, d.epimysium, 0.0 },
                });
            }
        }

        try self.emitClosedSheetQuads(nu, nv, &top_id, &bot_id, flip_winding, .muscle);
        self.stampNewVerts(v_start, d.part0, d.part1);
        self.muscle_count += 1;
        {
            const cu = nu / 2;
            var mid_sp: [29]Vec3 = undefined;
            for (0..nv + 1) |iv| mid_sp[iv] = grid[cu][iv];
            try self.recordTrace(d.name, q_start, raw_o_mid, orig_s[cu], raw_i_mid, ins_s[cu], mid_sp[0 .. nv + 1], d.origin_part, d.insert_part);
        }

        if (d.emit_proxy) {
            // Emit 2 lightweight invisible strands covering the sheet for smooth TissueGrid fascia support
            const row_ids = [2]usize{ nu / 3, (nu * 2) / 3 };
            for (row_ids) |ri| {
                const N_P: usize = 7;
                var p_pts: [N_P]Vec3 = undefined;
                var p_ru: [N_P]f32 = undefined;
                var p_rv: [N_P]f32 = undefined;
                for (0..N_P) |pi| {
                    const iv = (pi * nv) / (N_P - 1);
                    p_pts[pi] = grid[ri][iv];
                    const span_w = vecLen(grid[nu][iv].sub(grid[0][iv])) * 0.28;
                    p_ru[pi] = @max(span_w, 0.008 * k);
                    p_rv[pi] = @max((t_out_base + t_in_base) * 0.55, 0.004 * k);
                }
                try self.addInvisibleProxy(d.name, &p_pts, &p_ru, &p_rv, out_hint, d.part0, d.part1);
            }
        }
    }

    // =========================================================================
    // PRIMITIVE 3: `addSegmentedMuscle` (Rectus Abdominis w/ 3 Tendinous Intersections!)
    // =========================================================================
    pub fn addSegmentedMuscle(self: *MuscleBuilder, d: SegmentedMuscleDesc) !void {
        const sp = self.atlas.sp;
        const mp = sp.muscle_params;
        const bio = evalBioStateRegion(sp, d.bio, 1.0, self.regionGain());
        const k = bio.k;
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));
        const q_start: u32 = @intCast(self.mesh.quads.items.len);
        const do_snap = mp.snap_to_bone;

        const nu = std.math.clamp(d.nu, 4, 24);
        const nv = std.math.clamp(d.nv, 14, 28);

        var orig_s: [33]Vec3 = undefined;
        var ins_s: [33]Vec3 = undefined;
        var mid_s: [33]Vec3 = undefined;
        resampleCurve(d.origin_curve, orig_s[0 .. nu + 1]);
        resampleCurve(d.insert_curve, ins_s[0 .. nu + 1]);
        const raw_o_mid = orig_s[nu / 2];
        const raw_i_mid = ins_s[nu / 2];
        const has_mid = d.mid_curve != null;
        if (d.mid_curve) |mc| resampleCurve(mc, mid_s[0 .. nu + 1]);

        for (0..nu + 1) |iu| {
            if (d.snap_origin) {
                if (do_snap) orig_s[iu] = self.snapper.snapToCortex(orig_s[iu], d.origin_part, 0.25, out_hint);
                if (iu == 0 or iu == nu) self.audit.recordPoint(self.snapper, d.name, orig_s[iu], d.origin_part);
            }
            if (d.snap_insert) {
                if (do_snap) ins_s[iu] = self.snapper.snapToCortex(ins_s[iu], d.insert_part, 0.25, out_hint);
                if (iu == 0 or iu == nu) self.audit.recordPoint(self.snapper, d.name, ins_s[iu], d.insert_part);
            }
        }

        var grid: [33][29]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            const p0 = orig_s[iu];
            const p1 = ins_s[iu];
            const pm = if (has_mid) mid_s[iu] else lerpV(p0, p1, 0.5);
            var fiber: [29]Vec3 = undefined;
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const om = 1.0 - vf;
                fiber[iv] = p0.mul(om * om).add(pm.mul(2.0 * om * vf)).add(p1.mul(vf * vf));
            }
            if (d.wrap_bone and do_snap) {
                self.snapper.wrapCurveOverBone(fiber[0 .. nv + 1], d.wrap_part, self.clearanceMm(d.bone_clearance_mm), out_hint, 3);
            }
            for (0..nv + 1) |iv| grid[iu][iv] = fiber[iv];
        }

        var flip_winding = false;
        {
            const cu = nu / 2;
            const cv = nv / 2;
            const du = grid[@min(cu + 1, nu)][cv].sub(grid[if (cu > 0) cu - 1 else 0][cv]);
            const dv = grid[cu][@min(cv + 1, nv)].sub(grid[cu][if (cv > 0) cv - 1 else 0]);
            if (du.cross(dv).dot(out_hint) < 0.0) flip_winding = true;
        }
        var nrms: [33][29]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            for (0..nv + 1) |iv| {
                const du = grid[@min(iu + 1, nu)][iv].sub(grid[if (iu > 0) iu - 1 else 0][iv]);
                const dv = grid[iu][@min(iv + 1, nv)].sub(grid[iu][if (iv > 0) iv - 1 else 0]);
                var n = if (flip_winding) dv.cross(du) else du.cross(dv);
                n = if (n.dot(n) > 1e-10) n.norm() else out_hint;
                if (n.dot(out_hint) < -0.25) n = safeNorm(n.mul(-0.3).add(out_hint), out_hint);
                nrms[iu][iv] = n;
            }
        }

        const t_out_base = d.thickness_out * k * bio.outward_scale;
        const t_in_base = d.thickness_in * k * bio.inward_scale;
        const t_edge = @max(d.edge_thick * k * bio.tendon_scale, 0.0010);
        // Sculpted athletic block definition grows with hypertrophy and flattens smoothly on atrophy!
        const ab_relief = clamp01(0.45 + 0.75 * (bio.delta + 0.25));
        const tone = d.color_tone orelse 0.48;

        const v_start = self.mesh.verts.items.len;
        var top_id: [33][29]u32 = undefined;
        var bot_id: [33][29]u32 = undefined;

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const u_env = std.math.pow(f32, @max(@sin(uf * std.math.pi), 0.0), 0.42);
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));

                // Evaluate proximity to the 3 slightly-oblique pearlescent tendinous intersections!
                var band_hit: f32 = 0.0;
                for (d.band_vs, 0..) |bv, bi| {
                    // Subtle organic non-mechanical slant (slightly steeper on middle/lower bands)
                    const tilt = d.band_tilt * (0.85 + 0.15 * @as(f32, @floatFromInt(bi)));
                    const v_center = bv + (uf - 0.5) * tilt;
                    const dist = @abs(vf - v_center) / @max(d.band_half_w, 0.015);
                    if (dist < 1.5) {
                        const bell = @exp(-dist * dist * 1.85);
                        if (bell > band_hit) band_hit = bell;
                    }
                }

                // Lower tapering below umbilicus (v > 0.68 tapers gracefully toward pubic crest!)
                const v_env = smoothstep(0.0, 0.10, vf) * smoothstep(1.0, 0.84, vf) * (1.0 - 0.18 * smoothstep(0.68, 0.92, vf));
                // Carve crisp beveled abdominal packs between tendinous bands
                const pack_cut = 1.0 - 0.58 * band_hit * ab_relief;
                var h_out = lerp(t_edge * 0.6, t_out_base, u_env * v_env * pack_cut);
                const h_in = lerp(t_edge * 0.4, t_in_base, u_env * v_env);
                if (bio.concavity > 0.01) {
                    h_out = @max(t_edge * 0.5, h_out * (1.0 - 0.30 * bio.concavity));
                }

                // Continuous MTJ: white tendinous intersections + proximal/distal tendons!
                const m0 = 1.0 - smoothstep(d.t_mtj0 - 0.03, d.t_mtj0 + 0.05, vf);
                const m1 = smoothstep(d.t_mtj1 - 0.06, d.t_mtj1 + 0.05, vf);
                const mtj = clamp01(@max(@max(m0, m1), band_hit * 0.86));

                const edge_prox = 1.0 - smoothstep(0.0, 0.22, @min(uf, 1.0 - uf));
                const ao_top = std.math.clamp((1.0 - 0.32 * edge_prox) * (1.0 - 0.26 * band_hit * ab_relief), 0.44, 1.0);

                const n = nrms[iu][iv];
                const p_mid = grid[iu][iv];
                top_id[iu][iv] = try self.mesh.addVert(.{
                    .pos = p_mid.add(n.mul(h_out)),
                    .uv = .{ uf, vf },
                    .outline_w = 0.0009,
                    .spec = ao_top,
                    .extra = mtj,
                    .weights = .{ tone, 0.0, d.epimysium, 0.0 },
                });
                bot_id[iu][iv] = try self.mesh.addVert(.{
                    .pos = p_mid.sub(n.mul(h_in)),
                    .uv = .{ uf, vf },
                    .outline_w = 0.0007,
                    .spec = 0.54,
                    .extra = mtj,
                    .weights = .{ tone, 0.0, d.epimysium, 0.0 },
                });
            }
        }

        try self.emitClosedSheetQuads(nu, nv, &top_id, &bot_id, flip_winding, .muscle);
        self.stampNewVerts(v_start, d.part0, d.part1);
        self.muscle_count += 1;
        {
            const cu = nu / 2;
            var mid_sp: [29]Vec3 = undefined;
            for (0..nv + 1) |iv| mid_sp[iv] = grid[cu][iv];
            try self.recordTrace(d.name, q_start, raw_o_mid, orig_s[cu], raw_i_mid, ins_s[cu], mid_sp[0 .. nv + 1], d.origin_part, d.insert_part);
        }

        if (d.emit_proxy) {
            const N_P: usize = 7;
            var p_pts: [N_P]Vec3 = undefined;
            var p_ru: [N_P]f32 = undefined;
            var p_rv: [N_P]f32 = undefined;
            const mid_u = nu / 2;
            for (0..N_P) |pi| {
                const iv = (pi * nv) / (N_P - 1);
                p_pts[pi] = grid[mid_u][iv];
                p_ru[pi] = @max(vecLen(grid[nu][iv].sub(grid[0][iv])) * 0.48, 0.010 * k);
                p_rv[pi] = @max((t_out_base + t_in_base) * 0.55, 0.005 * k);
            }
            try self.addInvisibleProxy(d.name, &p_pts, &p_ru, &p_rv, out_hint, d.part0, d.part1);
        }
    }

    // =========================================================================
    // PRIMITIVE 4A: `addAponeurosisSheet` (Pure Pearlescent Tendon / Fascia Sheet)
    // =========================================================================
    pub fn addAponeurosisSheet(self: *MuscleBuilder, d: AponeurosisSheetDesc) !void {
        const sp = self.atlas.sp;
        const do_snap = sp.muscle_params.snap_to_bone;
        // Aponeurosis & fascia thickness/width are bone-locked (tendon_mass_gain = 0.04!)
        const bio = evalBioState(sp, .{ .pcsa_gain = 0.04, .tendon_mass_gain = 0.04, .sex_gain = 0.08, .anime_soften = 0.06 }, 1.0);
        const k = bio.k;
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));

        const nu = std.math.clamp(d.nu, 3, 28);
        const nv = std.math.clamp(d.nv, 4, 28);

        var orig_s: [33]Vec3 = undefined;
        var ins_s: [33]Vec3 = undefined;
        var mid_s: [33]Vec3 = undefined;
        resampleCurve(d.origin_curve, orig_s[0 .. nu + 1]);
        resampleCurve(d.insert_curve, ins_s[0 .. nu + 1]);
        const has_mid = d.mid_curve != null;
        if (d.mid_curve) |mc| resampleCurve(mc, mid_s[0 .. nu + 1]);

        for (0..nu + 1) |iu| {
            if (d.snap_origin) {
                if (do_snap) orig_s[iu] = self.snapper.snapToCortex(orig_s[iu], d.origin_part, d.origin_outward_mm, out_hint);
                if (iu == 0 or iu == nu) self.audit.recordPoint(self.snapper, d.name, orig_s[iu], d.origin_part);
            }
            if (d.snap_insert) {
                if (do_snap) ins_s[iu] = self.snapper.snapToCortex(ins_s[iu], d.insert_part, d.insert_outward_mm, out_hint);
                if (iu == 0 or iu == nu) self.audit.recordPoint(self.snapper, d.name, ins_s[iu], d.insert_part);
            }
        }

        if (d.record_tendon) |tk| {
            const w_mid = 0.5 * (vecLen(orig_s[nu].sub(orig_s[0])) + vecLen(ins_s[nu].sub(ins_s[0]))) * 1000.0;
            self.audit.recordTendonWidth(tk, w_mid);
        }

        var grid: [33][29]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            const p0 = orig_s[iu];
            const p1 = ins_s[iu];
            const pm = if (has_mid) mid_s[iu].add(d.mid_bias) else lerpV(p0, p1, 0.5).add(d.mid_bias);
            var fiber: [29]Vec3 = undefined;
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const om = 1.0 - vf;
                fiber[iv] = p0.mul(om * om).add(pm.mul(2.0 * om * vf)).add(p1.mul(vf * vf));
            }
            if (d.wrap_bone and do_snap) {
                self.snapper.wrapCurveOverBone(fiber[0 .. nv + 1], d.wrap_part, self.clearanceMm(d.bone_clearance_mm), out_hint, 3);
            }
            for (0..nv + 1) |iv| grid[iu][iv] = fiber[iv];
        }
        if (d.drape_surface) |dsurf| {
            drapeGridOverSurface(dsurf, d.wrap_part, &grid, nu, nv, d.drape_clearance_mm, out_hint, d.pin_drape_v0, d.pin_drape_v1, d.drape_shrinkwrap, 4);
            if (d.wrap_bone and do_snap) {
                for (0..nu + 1) |iu| {
                    var fiber: [29]Vec3 = undefined;
                    for (0..nv + 1) |iv| fiber[iv] = grid[iu][iv];
                    self.snapper.wrapCurveOverBone(fiber[0 .. nv + 1], d.wrap_part, self.clearanceMm(d.bone_clearance_mm), out_hint, 2);
                    for (0..nv + 1) |iv| grid[iu][iv] = fiber[iv];
                }
            }
        }

        var flip_winding = false;
        {
            const cu = nu / 2;
            const cv = nv / 2;
            const du = grid[@min(cu + 1, nu)][cv].sub(grid[if (cu > 0) cu - 1 else 0][cv]);
            const dv = grid[cu][@min(cv + 1, nv)].sub(grid[cu][if (cv > 0) cv - 1 else 0]);
            if (du.cross(dv).dot(out_hint) < 0.0) flip_winding = true;
        }
        var nrms: [33][29]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            for (0..nv + 1) |iv| {
                const du = grid[@min(iu + 1, nu)][iv].sub(grid[if (iu > 0) iu - 1 else 0][iv]);
                const dv = grid[iu][@min(iv + 1, nv)].sub(grid[iu][if (iv > 0) iv - 1 else 0]);
                var n = if (flip_winding) dv.cross(du) else du.cross(dv);
                n = if (n.dot(n) > 1e-10) n.norm() else out_hint;
                if (n.dot(out_hint) < -0.25) n = safeNorm(n.mul(-0.3).add(out_hint), out_hint);
                nrms[iu][iv] = n;
            }
        }

        const half_t = @max(d.thickness * 0.5 * k * bio.tendon_scale, 0.0006);
        const v_start = self.mesh.verts.items.len;
        var top_id: [33][29]u32 = undefined;
        var bot_id: [33][29]u32 = undefined;

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const edge_taper = 0.55 + 0.45 * @sin(uf * std.math.pi);
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const n = nrms[iu][iv];
                const p_mid = grid[iu][iv];
                const ht = half_t * edge_taper;
                const ao = 0.78 + 0.22 * @sin(uf * std.math.pi);
                top_id[iu][iv] = try self.mesh.addVert(.{
                    .pos = p_mid.add(n.mul(ht)),
                    .uv = .{ uf, vf },
                    .outline_w = 0.0007,
                    .spec = ao,
                    .extra = 1.0,
                    .weights = .{ 0.5, 0.0, 0.0, 0.0 },
                });
                bot_id[iu][iv] = try self.mesh.addVert(.{
                    .pos = p_mid.sub(n.mul(ht * 0.65)),
                    .uv = .{ uf, vf },
                    .outline_w = 0.0006,
                    .spec = 0.62,
                    .extra = 1.0,
                    .weights = .{ 0.5, 0.0, 0.0, 0.0 },
                });
            }
        }

        try self.emitClosedSheetQuads(nu, nv, &top_id, &bot_id, flip_winding, .tendon);
        self.stampNewVerts(v_start, d.part0, d.part1);
    }

    // =========================================================================
    // PRIMITIVE 4B: `addRetinaculum` (Twist-Free Orthogonal Darboux Ribbon!)
    // =========================================================================
    pub fn addRetinaculum(self: *MuscleBuilder, d: RetinaculumDesc) !void {
        const sp = self.atlas.sp;
        const bio = evalBioState(sp, .{ .pcsa_gain = 0.03, .tendon_mass_gain = 0.03, .sex_gain = 0.08, .anime_soften = 0.08 }, 1.0);
        const k = bio.k;
        const ax = safeNorm(d.axis_dir, Vec3.init(0, 1, 0));
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));
        const half_w = d.band_width * 0.5 * k * bio.tendon_scale;

        // 1. Resample & wrap a SINGLE centerline curve so `row0` and `row1` can NEVER cross over or invert winding!
        const nu = std.math.clamp(d.nu, 6, 18);
        const nv = std.math.clamp(d.nv, 2, 6);
        var center: [33]Vec3 = undefined;
        resampleCurve(d.arc_curve, center[0 .. nu + 1]);

        center[0] = self.snapper.snapToCortex(center[0], d.wrap_part, 0.25, null);
        center[nu] = self.snapper.snapToCortex(center[nu], d.wrap_part, 0.25, null);
        self.snapper.wrapCurveOverBone(center[0 .. nu + 1], d.wrap_part, d.clearance_mm, out_hint, 4);

        // Smoothly feather periosteal attachment ends (`uf -> 0` and `uf -> 1`) down to 0.30mm cortex clearance
        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const arch_w = smoothstep(0.0, 0.26, @min(uf, 1.0 - uf));
            if (arch_w < 0.999) {
                const cp = self.snapper.snapToCortex(center[iu], d.wrap_part, 0.30, null);
                center[iu] = lerpV(cp, center[iu], arch_w);
            }
        }
        // Light centerline fairing keeps tangent `du` C1-smooth everywhere
        {
            var prev = center[0];
            for (1..nu) |iu| {
                const cur = center[iu];
                center[iu] = cur.mul(0.72).add(prev.add(center[iu + 1]).mul(0.14));
                prev = cur;
            }
        }

        // 2. Build strictly right-handed Darboux frame `(tang, binorm, n_surf)` at each station `iu`!
        var n_station: [33]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            const bhit = self.snapper.bvh.queryBoneNearest(d.wrap_part, center[iu], null, 0.045);
            var n_raw = if (bhit.found)
                safeNorm(bhit.normal.mul(0.65).add(out_hint.mul(0.35)), out_hint)
            else
                out_hint;
            if (n_raw.dot(out_hint) < -0.20) n_raw = out_hint;
            n_station[iu] = n_raw;
        }
        for (0..2) |_| {
            var prev_n = n_station[0];
            for (1..nu) |iu| {
                const cur_n = n_station[iu];
                n_station[iu] = safeNorm(cur_n.mul(0.60).add(prev_n.add(n_station[iu + 1]).mul(0.20)), cur_n);
                prev_n = cur_n;
            }
        }

        var grid: [33][29]Vec3 = undefined;
        var nrms: [33][29]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const tang = safeNorm(
                center[@min(iu + 1, nu)].sub(center[if (iu > 0) iu - 1 else 0]),
                Vec3.init(1, 0, 0),
            );
            var n_u = n_station[iu];
            n_u = safeNorm(n_u.sub(tang.mul(n_u.dot(tang))), out_hint);
            // Project `ax` orthogonal to `tang` & `n_u` so ribbon width never collapses or twists!
            var binorm = ax.sub(tang.mul(ax.dot(tang)));
            if (binorm.dot(binorm) < 1e-6) binorm = tang.cross(n_u);
            binorm = safeNorm(binorm, Vec3.init(0, 1, 0));
            n_u = safeNorm(tang.cross(binorm), n_u);
            if (n_u.dot(n_station[iu]) < 0.0) n_u = n_u.mul(-1.0);

            const w_taper = 0.72 + 0.28 * @sin(uf * std.math.pi);
            const hw = half_w * w_taper;
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const s = (vf - 0.5) * 2.0 * hw;
                // Push wide band edges gently outside bone cortex if needed without twisting!
                var pt = center[iu].add(binorm.mul(s));
                pt = self.snapper.pushOutsideBone(pt, d.wrap_part, 0.25, n_u);
                grid[iu][iv] = pt;
                nrms[iu][iv] = n_u;
            }
        }

        var flip_winding = false;
        {
            const cu = nu / 2;
            const cv = nv / 2;
            const du = grid[@min(cu + 1, nu)][cv].sub(grid[if (cu > 0) cu - 1 else 0][cv]);
            const dv = grid[cu][@min(cv + 1, nv)].sub(grid[cu][if (cv > 0) cv - 1 else 0]);
            if (du.cross(dv).dot(nrms[cu][cv]) < 0.0) flip_winding = true;
        }

        const ht = @max(d.thickness * 0.5 * k * bio.tendon_scale, 0.0005);
        const v_start = self.mesh.verts.items.len;
        var top_id: [33][29]u32 = undefined;
        var bot_id: [33][29]u32 = undefined;

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const end_taper = 0.28 + 0.72 * @sin(uf * std.math.pi);
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const n = nrms[iu][iv];
                const p_mid = grid[iu][iv];
                const bevel = (0.58 + 0.42 * @sin(vf * std.math.pi)) * end_taper;
                top_id[iu][iv] = try self.mesh.addVert(.{
                    .pos = p_mid.add(n.mul(ht * bevel)),
                    .uv = .{ vf, uf }, // fibers run transversely across the wrist/ankle band!
                    .outline_w = 0.0006,
                    .spec = 0.85,
                    .extra = 1.0,
                    .weights = .{ 0.5, 0.0, 0.0, 0.0 },
                });
                bot_id[iu][iv] = try self.mesh.addVert(.{
                    .pos = p_mid.sub(n.mul(ht * 0.55 * bevel)),
                    .uv = .{ vf, uf },
                    .outline_w = 0.0005,
                    .spec = 0.62,
                    .extra = 1.0,
                    .weights = .{ 0.5, 0.0, 0.0, 0.0 },
                });
            }
        }

        try self.emitClosedSheetQuads(nu, nv, &top_id, &bot_id, flip_winding, .tendon);
        self.stampNewVerts(v_start, d.part0, d.part1);
    }

    /// Emits 100% watertight, outward-CCW top surface, bottom surface, and all 4 perimeter edge strips!
    fn emitClosedSheetQuads(
        self: *MuscleBuilder,
        nu: usize,
        nv: usize,
        top_id: *const [33][29]u32,
        bot_id: *const [33][29]u32,
        flip: bool,
        reg: Region,
    ) !void {
        const pushQ = struct {
            fn run(m: *QuadMesh, q: [4]u32, rev: bool, r: Region) !void {
                _ = try m.addQuad(.{
                    .v = if (rev) .{ q[0], q[3], q[2], q[1] } else q,
                    .region = r,
                });
            }
        }.run;

        // Top & bottom faces
        for (0..nu) |iu| {
            for (0..nv) |iv| {
                try pushQ(self.mesh, .{ top_id[iu][iv], top_id[iu + 1][iv], top_id[iu + 1][iv + 1], top_id[iu][iv + 1] }, flip, reg);
                try pushQ(self.mesh, .{ bot_id[iu][iv], bot_id[iu][iv + 1], bot_id[iu + 1][iv + 1], bot_id[iu + 1][iv] }, flip, reg);
            }
        }
        // Origin edge (iv = 0) & insertion edge (iv = nv)
        for (0..nu) |iu| {
            try pushQ(self.mesh, .{ top_id[iu + 1][0], top_id[iu][0], bot_id[iu][0], bot_id[iu + 1][0] }, flip, reg);
            try pushQ(self.mesh, .{ top_id[iu][nv], top_id[iu + 1][nv], bot_id[iu + 1][nv], bot_id[iu][nv] }, flip, reg);
        }
        // Left edge (iu = 0) & right edge (iu = nu)
        for (0..nv) |iv| {
            try pushQ(self.mesh, .{ top_id[0][iv], top_id[0][iv + 1], bot_id[0][iv + 1], bot_id[0][iv] }, flip, reg);
            try pushQ(self.mesh, .{ top_id[nu][iv + 1], top_id[nu][iv], bot_id[nu][iv], bot_id[nu][iv + 1] }, flip, reg);
        }
    }
};
